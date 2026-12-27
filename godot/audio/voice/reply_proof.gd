extends SceneTree
## Preuve des réponses d'une bête, sans personne à l'écoute (`docs/son/voix-des-troupeaux.md`).
##   --headless -s res://audio/voice/reply_proof.gd -- --out=<dossier> [--before=<res://ancien.gd>]
## Rend les réponses en WAV (quatre masses, quatre tempéraments), rejoue les règles de priorité, et
## avec `--before` compare les quatre appels d'origine à ceux d'un ancien `herd_voices.gd`.
## `--only=render,same,order,bitten,scene` pour une partie ; `scene`, à part, demande
## `--fixed-fps 60` et enregistre `scene.wav` : les réponses dans le vrai son d'une prairie.
## Suite : `reply_measure.py <dossier>`.

const Herd := preload("res://audio/voice/herd_voices.gd")
const Render := preload("res://audio/voice/herd_render.gd")
const Synth := preload("res://audio/voice/voice_synth.gd")
const Form := preload("res://audio/voice/herd_form.gd")
const Reply := preload("res://audio/voice/gestures_reply.gd")

const MASSES: Array[int] = [4, 18, 60, 230]
const MOODS: Array[String] = ["craintive", "rude", "vive", "calme"]
## Autres espèces de 60 kg : le tempérament doit s'entendre malgré la forme de chacune.
const OTHERS := 8
## La scène : [seconde, tempérament, bête, réponse]. « wounded » et « tough » : la morsure passe par
## `bitten`, et la bête menace à l'image même.
const SCENE := [
	[1.5, 1, 0, Reply.HURT],
	[3.0, 1, 0, Reply.STRUGGLE],
	[4.5, 1, 0, Reply.REOPENED],
	[6.5, 1, 0, Reply.DEATH],
	[8.6, 1, 1, Reply.HUFF],
	[10.0, 1, 1, Reply.WAVER],
	[12.0, 3, 0, Reply.YIELD],
	[13.6, 1, 1, Reply.CHARGE],
	[16.6, 0, 0, Reply.HURT],
	[18.0, 3, 0, Reply.HURT],
	[19.4, 2, 0, Reply.HURT],
	[20.8, 0, 1, Reply.YIELD],
	[22.2, 2, 1, Reply.YIELD],
	[23.8, 1, 1, "wounded"],
	[26.4, 2, 0, "tough"],
	[28.6, 0, 0, ""],
]
const EAR := Transform3D(Basis(), Vector3(0.0, 2.0, 0.0))

var _options := {}
var _jobs: Array[Dictionary] = []
var _wrong: Array[String] = []
var _voices: Node
var _heard: Array[Dictionary] = []
var _places := {}
var _postures := {}
## Le temps des preuves est celui du son : l'horloge du pilote muet est lente.
var _clock: AudioEffectCapture
var _told := 0.0


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_run.call_deferred()


func _run() -> void:
	Engine.max_fps = 60
	_clock = AudioEffectCapture.new()
	AudioServer.add_bus_effect(0, _clock)
	DirAccess.make_dir_recursive_absolute(_options["out"])
	var only: String = _options.get("only", "render,same,order,bitten")
	if "render" in only:
		_render()
	if "same" in only and _options.has("before"):
		await _same(load(_options["before"]))
	if "order" in only:
		await _order()
	if "bitten" in only:
		await _bitten()
	if "scene" in only:
		await _scene()
	for line in _wrong:
		print("  WRONG %s" % line)
	print("REPLY-PROOF: %s" % ("PASS" if _wrong.is_empty() else "FAIL"))
	quit(0 if _wrong.is_empty() else 1)


func _expect(right: bool, what: String) -> void:
	print("  %s %s" % ["ok   " if right else "WRONG", what])
	if not right:
		_wrong.append(what)


static func _entry(mass: int, mood: int, own: int) -> Dictionary:
	return {"seed": own, "mass_g": mass * 1000, "legs": 4, "diet": 0, "temperament": mood}


# --- Rendre ---


func _render() -> void:
	for mass in MASSES:
		for mood in MOODS.size():
			for kind: String in Herd.replies_of(mood):
				for i: int in Reply.VARIANTS[kind]:
					_jobs.append({"mass": mass, "mood": mood, "own": mass, "kind": kind, "i": i})
		for kind: String in Herd.KINDS:
			_jobs.append({"mass": mass, "mood": -1, "own": mass, "kind": kind, "i": 0})
	for own in OTHERS:
		for mood in MOODS.size():
			for kind: String in [Reply.HURT, Reply.YIELD]:
				_jobs.append({"mass": 60, "mood": mood, "own": 900 + own, "kind": kind, "i": 0})
	for job in _jobs:
		job["samples"] = PackedFloat32Array()
	var group := WorkerThreadPool.add_group_task(_make, _jobs.size(), 6)
	WorkerThreadPool.wait_for_group_task_completion(group)
	for a in _jobs.size():
		var job: Dictionary = _jobs[a]
		if a > 0 and _jobs[a - 1]["kind"] == job["kind"] and job["i"] > 0:
			if job["samples"] == _jobs[a - 1]["samples"]:
				_wrong.append("two takes alike: %s %d" % [job["kind"], job["i"]])
	# Même graine, mêmes échantillons ; et le coût d'une espèce sur un seul fil.
	var from := Time.get_ticks_usec()
	var seconds := 0.0
	var bytes := 0
	var alike := true
	var apart := 0.0
	var broken := 0
	for job in _jobs.filter(func(j: Dictionary) -> bool: return j["own"] == 60 and j["mood"] == 1):
		var again := _samples(job)
		# Comparées telles qu'on les joue, puis en flottants.
		var twin: PackedByteArray = Synth.to_wav(job["samples"]).data
		alike = alike and Synth.to_wav(again).data == twin
		for n in mini(again.size(), job["samples"].size()):
			apart = maxf(apart, absf(again[n] - job["samples"][n]))
			broken += int(not is_finite(again[n]))
		seconds += float(again.size()) / Synth.RATE
		bytes += again.size() * 2
	var spent := (Time.get_ticks_usec() - from) / 1000.0
	_expect(
		alike, "same seed, same samples (floats apart by %s at most)" % String.num_scientific(apart)
	)
	_expect(broken == 0, "%d samples that are not numbers" % broken)
	print(
		"  COST one species: %.1f s, %d KB, %.0f ms on one thread" % [seconds, bytes / 1024, spent]
	)


func _make(index: int) -> void:
	var job: Dictionary = _jobs[index]
	job["samples"] = _samples(job)
	var path := String(_options["out"]).path_join(_name(job) + ".wav")
	Synth.to_wav(job["samples"]).save_to_wav(path)


static func _name(job: Dictionary) -> String:
	var mood: String = MOODS[job["mood"]] if job["mood"] >= 0 else "appel"
	return "%d_%d_%s_%s_%d" % [job["mass"], job["own"], mood, job["kind"], job["i"]]


static func _samples(job: Dictionary) -> PackedFloat32Array:
	var body: RefCounted = Herd.body_of(_entry(job["mass"], job["mood"], job["own"]))
	var form := Form.draw(job["own"], body)
	if job["mood"] < 0:
		return Render.render_call(body, form, job["kind"], job["i"])
	return Render.render_reply(body, form, job["mood"], job["kind"], job["i"])


# --- Rien n'a changé pour les quatre appels d'origine ---


func _same(before: Variant) -> void:
	var alike := 0
	var count := 0
	for own in [3, 11, 27, 60]:
		var entry := _entry([4, 18, 60, 230][count % 4], -1, own)
		entry["legs"] = [4, 2, 8, 0][count % 4]
		for kind: String in Herd.KINDS:
			var body: RefCounted = Herd.body_of(entry)
			var old_body: RefCounted = before.body_of(entry)
			var now := Render.render_call(body, Form.draw(own, body), kind, 1)
			var old: PackedFloat32Array = before.render_call(
				old_body, Form.draw(own, old_body), kind, 1
			)
			alike += int(now == old)
			count += 1
		count += 1
	_expect(alike == 16, "%d of 16 calls identical to before, sample for sample" % alike)
	# Et dix minutes de postures au hasard décident les mêmes cris, des mêmes bêtes.
	var told: Array = [[], []]
	var nodes: Array[Node] = [Herd.new(), before.new()]
	for n in 2:
		root.add_child(nodes[n])
		nodes[n].setup(5)
		for mood in 4:
			nodes[n].species(mood, _entry(60, mood, 40 + mood))
		var list: Array = told[n]
		nodes[n].called.connect(
			func(kind: String, id: int) -> void: list.append("%s %d" % [kind, id])
		)
	while not (nodes[0].is_ready() and nodes[1].is_ready()):
		OS.delay_msec(20)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var postures: Array[int] = []
	postures.resize(16)
	postures.fill(0)
	for step in 6000:
		var orders: Array[Dictionary] = []
		var bodies := {}
		for id in 16:
			if rng.randf() < 0.02:
				# Une craintive ne menace pas : son cri se calculerait à la demande, quand le fil peut.
				postures[id] = rng.randi_range(0, 3 if id < 4 else 5)
			var order := {"id": id, "group": id / 4, "species": id / 4, "posture": postures[id]}
			order["wary"] = postures[id] == Herd.WATCH
			orders.append(order)
			bodies[id] = Vector3(id * 4.0 - 32.0, 0.0, -20.0)
		for node in nodes:
			node.follow(0.1, orders, bodies, EAR, 0.0)
	_expect(told[0] == told[1], "ten minutes of postures: same %d calls as before" % told[0].size())
	for node in nodes:
		node.queue_free()
	await process_frame


# --- Qui parle ---


## Quatre espèces (une par tempérament), quatre bêtes chacune : la bête `mood * 10 + n`.
func _order() -> void:
	_told = _now() / 1000.0
	_voices = Herd.new()
	root.add_child(_voices)
	_voices.setup(9)
	for mood in 4:
		_voices.species(mood, _entry(60, mood, 70 + mood))
		_voices.prepare_answers(mood)
		for n in 4:
			_places[mood * 10 + n] = Vector3(mood * 5.0 - 8.0, 1.0, -8.0 - 2.0 * n)
			_postures[mood * 10 + n] = Herd.GRAZE
	_voices.voiced.connect(
		func(kind: String, id: int, _species: int) -> void:
			_heard.append({"kind": kind, "id": id, "at": _now()})
	)
	await _wait(0.1)
	while not range(4).all(func(mood: int) -> bool: return _voices.replies_ready(mood)):
		await _wait(0.1)

	var limp := 10
	var struck := _now()
	_voices.bitten(-1, limp, Herd.Bite.WOUNDED)
	# Elle s'enfuit au même instant : son cri de fuite ne passe pas devant.
	_postures[limp] = Herd.FLEE
	await _wait(0.6)
	_expect(_last(limp) == "hurt", "first wound: hurt")
	var cry := _heard.filter(func(h: Dictionary) -> bool: return h["kind"] == "hurt")
	var late: int = cry[0]["at"] - struck
	_expect(late >= 75 and late < 150, "the cry leaves %d ms after the blow" % late)
	# L'horloge du pilote muet est lente : le premier cri doit être fini.
	while _saying(limp) != "":
		await _wait(0.0)
	_voices.bitten(-1, limp, Herd.Bite.STRUGGLING)
	await _wait(1.6)
	_expect(_last(limp) == "struggle", "struggling: effort, no pain")
	_voices.bitten(-1, limp, Herd.Bite.WOUNDED)
	await _wait(0.3)
	_expect(_last(limp) == "reopened", "second wound within a minute: reopened")
	await _wait(1.0)
	_voices.bitten(-1, limp, Herd.Bite.KILLED)
	_places.erase(limp)
	_postures.erase(limp)
	await _wait(0.25)
	_expect(_last(limp) == "reopened" and _saying(limp) == "", "the blow is heard alone first")
	await _wait(0.45)
	_expect(_last(limp) == "death", "killed: last breath, its body already gone")
	_expect(_saying(limp) == "death", "the last breath is not cut")
	var before := _heard.size()
	_voices.bitten(-1, limp, Herd.Bite.KILLED)
	await _wait(0.2)
	_expect(_heard.size() == before, "death is told once")

	_voices.bitten(-1, 31, Herd.Bite.TOUGH)
	_voices.bitten(-1, 1, Herd.Bite.TOUGH)
	_voices.answer(2, &"charge")
	_voices.answer(3, &"waver")
	await _wait(0.6)
	_expect(_last(31) == "huff", "too strong: one breath")
	_expect(_last(1) + _last(2) + _last(3) == "", "fearful: no breath, no charge, no half threat")
	_voices.answer(2, &"yield")
	await _wait(1.5)
	_expect(_last(2) == "yield", "fearful: yields")

	for id: int in [20, 21, 22]:
		_voices.answer(id, &"waver")
	await _wait(0.1)
	_expect(_answering(2) == 2 and _last(22) == "", "three waver: two speak")
	_voices.bitten(-1, 22, Herd.Bite.WOUNDED)
	await _wait(0.35)
	_expect(_last(22) == "hurt" and _answering(2) == 2, "a bite takes the place of a waver")
	await _wait(1.2)

	_voices.answer(20, &"charge")
	_voices.answer(21, &"charge")
	await _wait(0.4)
	_voices.answer(23, &"yield")
	await _wait(0.1)
	_expect(_last(23) == "", "two charge: a third stays silent")
	_voices.bitten(-1, 23, Herd.Bite.WOUNDED)
	await _wait(0.2)
	_expect(_last(23) == "hurt", "two charge: a bitten third still cries")
	_expect(_saying(20) + _saying(21) == "chargecharge", "and no charge is cut")
	await _wait(1.6)

	# Seule, puis après un grondement qu'elle coupe : la charge finit à l'heure.
	for growl: bool in [false, true]:
		if growl:
			_postures[11] = Herd.THREATEN
			await _wait(0.5)
			_expect(_saying(11) == "threat", "posture alone: the old threat")
		_voices.answer(11, &"charge")
		var from := _now()
		while _saying(11) != "charge":
			await _wait(0.0)
		# L'horloge du pilote muet est lente : on compare la place dans le son au temps écoulé.
		var player: AudioStreamPlayer = _slot(11)["player"]
		var elapsed := (_now() - from) / 1000.0
		var ahead := player.get_playback_position() - elapsed
		_expect(
			absf(ahead) < 0.08 and player.pitch_scale == 1.0,
			"charge on time to %.3f s, started %.2f s after the call" % [ahead, elapsed]
		)
		_expect(absf(player.stream.get_length() - 1.54) < 0.001, "charge lasts 1.54 s")
		await _wait(2.2)
	var played: Array[int] = []
	var heard := {}
	var rng := RandomNumberGenerator.new()
	for i in 60:
		played.append(Reply.take(3 + i / 30, heard, "x%d" % (i / 30), rng))
	var fresh_takes := range(2, 60).all(
		func(i: int) -> bool:
			return i in [30, 31] or played[i] not in [played[i - 1], played[i - 2]]
	)
	_expect(fresh_takes, "never one of the last two takes")
	_voices.answer(30, &"yield", 0, 0.0)
	await _wait(0.1)
	var fresh: float = _slot(30)["soft"]
	await _wait(1.2)
	_voices.answer(30, &"yield", -2, 1.0)
	await _wait(0.1)
	_expect(fresh == 0.0 and _slot(30)["soft"] == -7.0, "worn out and weak: 7 dB softer")
	_voices.queue_free()
	await process_frame


## Mordue, puis elle menace ; morte, elle ne compte plus ; et la file des calculs.
func _bitten() -> void:
	_told = _now() / 1000.0
	_heard.clear()
	_places = {}
	_postures = {}
	_voices = Herd.new()
	root.add_child(_voices)
	_voices.setup(9)
	_voices.voiced.connect(
		func(kind: String, id: int, _species: int) -> void:
			_heard.append({"kind": kind, "id": id, "at": _now()})
	)
	# Six espèces neuves, la première avec une bête tout près : tous les appels d'origine passent
	# avant les réponses, et deux fils au plus travaillent.
	_places[0] = Vector3(0.0, 1.0, -8.0)
	_postures[0] = Herd.GRAZE
	var most := [0]
	var early := [0]
	for number in 6:
		_voices.species(number, _entry(60, 1, 80 + number))
	var from := Time.get_ticks_msec()
	while not _voices.is_ready():
		await _wait(0.02)
		most[0] = maxi(most[0], _voices._builders)
		early[0] += int(_has_reply(0) and _voices._jobs.any(_is_old))
	print("  COST the 24 calls of six new species: %d ms" % (Time.get_ticks_msec() - from))
	_expect(most[0] == 2 and early[0] == 0, "two builders at most, every old call before a reply")
	while not _voices.replies_ready(0):
		await _wait(0.05)
	var kinds: Array[String] = _voices._species[0]["kinds"]
	_expect(
		Reply.CHARGE not in kinds and Reply.YIELD not in kinds and Reply.WAVER not in kinds,
		"near: only the voices of a bite are made"
	)
	_expect(not _voices.replies_ready(3), "far: none")

	# Un groupe de l'espèce 0, territoriale. Mordue et menaçante dans la même image.
	for n: int in range(1, 5):
		_places[n] = Vector3(2.0 * n, 1.0, -8.0)
		_postures[n] = Herd.GRAZE
	await _wait(0.1)
	# Aucun contact tiré au sort : seules les morsures parlent.
	_voices._groups[0]["contact_at"] = INF
	var cases := {
		1: [Herd.Bite.WOUNDED, "hurt,threat"],
		2: [Herd.Bite.TOUGH, "huff,threat"],
		3: [Herd.Bite.STRUGGLING, "struggle,threat"],
	}
	for id: int in cases:
		_heard.clear()
		var struck := _now()
		_voices.bitten(-1, id, cases[id][0])
		_postures[id] = Herd.THREATEN
		await _wait(1.3)
		var said := _said(id)
		var growl: int = _heard[-1]["at"] - struck
		_expect(said == cases[id][1], "bitten and threatening: %s, growl at %d ms" % [said, growl])
		_expect(_saying(id) == "threat", "and the growl is still sounding")
		_postures[id] = Herd.GRAZE
		await _wait(1.0)
	# Elle renonce avant la fin de son cri : pas de grondement.
	_heard.clear()
	await _wait(3.5)
	_voices.bitten(-1, 1, Herd.Bite.TOUGH)
	_postures[1] = Herd.THREATEN
	await _wait(0.2)
	_postures[1] = Herd.WALK
	await _wait(1.0)
	_expect(_said(1) == "huff", "she gives up threatening: no late growl")
	# Deux gueules dans la même image, dans les deux ordres.
	for order: Array in [
		[Herd.Bite.WOUNDED, Herd.Bite.STRUGGLING], [Herd.Bite.STRUGGLING, Herd.Bite.WOUNDED]
	]:
		_heard.clear()
		var id := 4 if order[0] == Herd.Bite.WOUNDED else 3
		for issue: int in order:
			_voices.bitten(-1, id, issue)
		await _wait(1.0)
		_expect(_said(id) == "hurt", "two mouths at once: %s" % _said(id))
	# Elle meurt gueule ouverte : son dernier souffle reste.
	_heard.clear()
	_voices.bitten(-1, 2, Herd.Bite.KILLED)
	_voices.bitten(2, 1, Herd.Bite.MISSED)
	_postures[2] = Herd.DOWN
	await _wait(0.6)
	_expect(_said(2) == "death", "killed with her mouth open: last breath")
	# L'origine change pendant un fondu : la voix suivante part du bon endroit.
	_voices.bitten(-1, 1, Herd.Bite.TOUGH)
	await _wait(0.4)
	var slot := _slot(1)
	slot["next"] = slot.duplicate()
	var stood: Vector3 = slot["next"]["at"]
	_voices.moved(Vector3(512.0, 0.0, 0.0))
	_expect(slot["next"]["at"] == stood - Vector3(512.0, 0.0, 0.0), "a waiting voice moves too")
	slot["next"] = {}
	_voices.moved(Vector3(-512.0, 0.0, 0.0))
	_voices.queue_free()
	_carcass()
	await process_frame


## Trois bêtes et une carcasse : l'alerte vient d'une vivante, et le groupe reparle au calme. Au
## pas de 0,1 s, sans attendre : seules les décisions comptent.
func _carcass() -> void:
	var told: Array[Dictionary] = []
	var node := Herd.new()
	root.add_child(node)
	node.setup(5)
	node.species(0, _entry(60, 3, 41))
	node.called.connect(func(kind: String, id: int) -> void: told.append({"kind": kind, "id": id}))
	var alarms := 0
	for step in 12000:
		# Une minute sur deux, les trois vivantes fixent le joueur pendant cinq secondes.
		var wary := step % 1200 < 50 and step > 600
		var orders: Array[Dictionary] = []
		var bodies := {}
		for id in 4:
			var posture := Herd.DOWN if id == 0 else Herd.WATCH if wary else Herd.GRAZE
			orders.append(
				{"id": id, "group": 0, "species": 0, "posture": posture, "wary": wary or id == 0}
			)
			bodies[id] = Vector3(id * 3.0, 0.0, -20.0)
		node.follow(0.1, orders, bodies, EAR, 0.0)
		alarms += int(step % 1200 == 0 and step > 600)
	var by_dead := told.filter(func(c: Dictionary) -> bool: return c["id"] == 0).size()
	var alerts := told.filter(func(c: Dictionary) -> bool: return c["kind"] == "alert").size()
	var contacts := told.filter(func(c: Dictionary) -> bool: return c["kind"] == "contact").size()
	_expect(by_dead == 0 and alerts == alarms, "a carcass says nothing, %d alerts" % alerts)
	_expect(contacts > 20, "her neighbours still talk: %d contacts in 20 minutes" % contacts)
	node.queue_free()


static func _is_old(job: Dictionary) -> bool:
	return job["kind"] in Herd.KINDS


func _has_reply(number: int) -> bool:
	var bank: Dictionary = _voices._species[number]["bank"]
	return Reply.KINDS.any(func(kind: String) -> bool: return bank.has(kind))


## Ce que cette bête a dit, dans l'ordre.
func _said(id: int) -> String:
	var kinds: Array[String] = []
	for told in _heard:
		if told["id"] == id:
			kinds.append(told["kind"])
	return ",".join(kinds)


func _wait(seconds: float) -> void:
	var left := seconds
	while true:
		await process_frame
		var delta := _now() / 1000.0 - _told
		_told += delta
		_clock.clear_buffer()
		left -= delta
		var orders: Array[Dictionary] = []
		for id: int in _postures:
			orders.append(
				{"id": id, "group": id / 10, "species": id / 10, "posture": _postures[id]}
			)
		_voices.follow(delta, orders, _places, EAR, 0.0)
		if left <= 0.0:
			return


## Millisecondes de son jouées.
func _now() -> float:
	var frames := _clock.get_pushed_frames() + _clock.get_discarded_frames()
	return 1000.0 * frames / AudioServer.get_mix_rate()


## La dernière réponse entendue de cette bête.
func _last(id: int) -> String:
	for i in range(_heard.size() - 1, -1, -1):
		if _heard[i]["id"] == id and _heard[i]["kind"] in Reply.KINDS:
			return _heard[i]["kind"]
	return ""


func _slot(id: int) -> Dictionary:
	for slot: Dictionary in _voices._slots:
		if slot["id"] == id and slot["player"].playing and not slot["leaving"]:
			return slot
	return {"kind": "", "soft": 0.0}


func _saying(id: int) -> String:
	return _slot(id)["kind"]


func _answering(species: int) -> int:
	var count := 0
	for slot: Dictionary in _voices._slots:
		var replying: bool = slot["kind"] in Reply.KINDS and slot["player"].playing
		count += int(replying and slot["species"] == species)
	return count


# --- Dans le vrai son du monde ouvert ---


## Une prairie de `open_world_sound.gd`, et quatre espèces de 60 kg à 7 m. L'image attend le son
## enregistré (même tour que `levels_proof.gd`) : une machine chargée ne déforme pas la prise.
func _scene() -> void:
	const FPS := 60
	_told = _now() / 1000.0
	Engine.max_fps = 0
	seed(24)
	var world: Node = load("res://audio/ambience/open_world_sound.gd").new()
	root.add_child(world)
	world.setup(null, 1)
	_voices = Herd.new()
	root.add_child(_voices)
	_voices.setup(9)
	_places = {}
	_postures = {}
	for mood in 4:
		_voices.species(mood, _entry(60, mood, 60))
		_voices.prepare_answers(mood)
		for n in 2:
			_places[mood * 10 + n] = Vector3(mood * 2.0 - 3.0, 1.0, -6.0 - n)
			_postures[mood * 10 + n] = Herd.GRAZE
	await _wait(0.1)
	while not (
		world.is_ready() and range(4).all(func(m: int) -> bool: return _voices.replies_ready(m))
	):
		OS.delay_msec(20)
		await process_frame
	var plain := PackedFloat32Array()
	plain.resize(12)
	plain[5] = 1.0
	var around := {
		"biomes": plain,
		"sea": INF,
		"sea_way": Vector2.ZERO,
		"river": INF,
		"river_way": Vector2.ZERO,
		"river_flow": 0.0,
		"altitude": 100.0,
		"ridge": 0.3,
	}
	world.hear(around)
	world.trees(0.0, 0.04, 0.0)
	world.ambience().set_wind_level(0.45)
	var record := AudioEffectRecord.new()
	var clock := AudioEffectCapture.new()
	AudioServer.add_bus_effect(0, record)
	AudioServer.add_bus_effect(0, clock)
	var body := {
		"speed": 0.0,
		"sliding": false,
		"slide_speed": 0.0,
		"matter": &"herbe",
		"mass": 20.0,
		"night": 0.0,
	}
	var due := float(clock.get_pushed_frames())
	var next := 0
	# Où tombent vraiment le choc et la voix dans la prise : le son avance par paquets.
	var mix := AudioServer.get_mix_rate()
	var began := [0]
	var struck := [0.0]
	_voices.voiced.connect(
		func(kind: String, _id: int, _species: int) -> void:
			var now: float = (clock.get_pushed_frames() - began[0]) / mix
			print("  MARK %s: blow at %.3f s, voice at %.3f s" % [kind, struck[0], now])
	)
	# Huit secondes pour que le vent s'installe, puis la prise.
	for frame in range(-8 * FPS, int(float(SCENE[-1][0]) * FPS)):
		if frame == 0:
			began[0] = clock.get_pushed_frames()
			record.set_recording_active(true)
		if frame >= int(float(SCENE[next][0]) * FPS):
			var cue: Array = SCENE[next]
			var id := int(cue[1]) * 10 + int(cue[2])
			struck[0] = (clock.get_pushed_frames() - began[0]) / mix
			if cue[3] in Reply.KINDS:
				_voices._reply(id, cue[3])
			else:
				_voices.bitten(
					-1, id, Herd.Bite.WOUNDED if cue[3] == "wounded" else Herd.Bite.TOUGH
				)
				_postures[id] = Herd.THREATEN
			next += 1
		# Sans contact tiré au sort : seules les réponses écrites sonnent.
		for group: Dictionary in _voices._groups.values():
			group["contact_at"] = INF
		world.follow(1.0 / FPS, 0.0, body)
		var orders: Array[Dictionary] = []
		for id: int in _postures:
			orders.append(
				{"id": id, "group": id / 10, "species": id / 10, "posture": _postures[id]}
			)
		_voices.follow(1.0 / FPS, orders, _places, EAR, 0.0)
		due += AudioServer.get_mix_rate() / FPS
		while clock.get_pushed_frames() < due:
			OS.delay_usec(400)
		clock.clear_buffer()
		await process_frame
	record.set_recording_active(false)
	var path := String(_options["out"]).path_join("scene.wav")
	_expect(record.get_recording().save_to_wav(path) == OK, "scene recorded")
	_voices.queue_free()
	world.queue_free()
	await process_frame
