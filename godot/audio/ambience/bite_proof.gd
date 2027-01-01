extends SceneTree
## La morsure hors ligne et dans le moteur (`docs/son/morsure.md`). Sans affichage :
##   godot --headless --path godot -s res://audio/ambience/bite_proof.gd -- --out=<dossier>
## Écrit chaque variante en WAV, `parts.json` (les couches de chaque cas : issues × masses, dehors
## et dedans, chutes), puis `extrait.wav`, une suite jouée par le vrai nœud et prise sur le maître,
## avec ses repères dans `extrait.json`. Mesure : `bite_measure.py <dossier>`.
## `--beds` : seulement les fonds de vent et d'averse du monde ouvert, avec leurs niveaux
## (`fonds.json`), pour dire si une issue en ressort. À faire une fois, dans le même dossier.
## La carcasse (spec 054) : ses cas vont dans `carcasse.json`. `--carcasse` : ce que fait
## le nœud quand un appel manque, s'arrête ou que plusieurs mangent, puis `carcasse.wav` et ses
## repères (`carcasse-extrait.json`), à la place de la suite des morsures.

const Bank := preload("res://audio/ambience/ambience_bank.gd")
const BiteSound := preload("res://audio/ambience/bite_sound.gd")
const Buses := preload("res://audio/sound_buses.gd")
const Recipes := preload("res://audio/ambience/bite_voices.gd")
const Voices := preload("res://audio/ambience/ambience_voices.gd")
const World := preload("res://audio/ambience/world_ambience.tscn")
const OpenSound := preload("res://audio/ambience/open_world_sound.gd")
const HerdSteps := preload("res://audio/voice/herd_steps.gd")

const MASSES: Array[float] = [4.0, 18.0, 60.0, 230.0]
const GROUNDS: Array[String] = ["herbe", "sable", "pierre", "eau"]
## Vent moyen (0 à 1), et ce qu'il fait des couches : les lois de `open_world_sound.goals` et de
## `world_ambience._process`, en forêt de feuillus et en prairie.
const WIND := 0.5
const ME := BiteSound.PLAYER
const IT := 12
## Places depuis l'oreille : devant nous, à notre droite, plus loin à gauche.
const AHEAD := Vector3(0.0, 0.0, -1.5)
const RIGHT := Vector3(1.5, 0.0, -0.5)
const FAR := Vector3(-9.0, 0.0, -9.0)

var _recorder := AudioEffectRecord.new()
## Le son mélangé sert d'horloge : une machine chargée ne décale rien.
var _tape := AudioEffectCapture.new()
var _marks: Array[Dictionary] = []
var _heard := 0
var _wind_bank := Bank.new()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var folder := "user://bite"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			folder = argument.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(folder.path_join("wav"))
	if "--beds" in OS.get_cmdline_user_args():
		await _beds(folder)
		Bank.shutdown()
		quit()
		return
	# Le vent du dernier passage : les longues boucles d'abord, la suite les attend.
	_wind_bank.start(_layers([_scenes()["vent, prairie"]]))
	Buses.ensure()
	AudioServer.add_bus_effect(0, _recorder)
	AudioServer.add_bus_effect(0, _tape)
	var world: Node = World.instantiate()
	world.wanted.assign(GROUNDS + BiteSound.MEAL)
	root.add_child(world)
	world.set_process(false)
	_render(folder)
	while not (world.is_bank_ready() and _wind_bank.is_complete()):
		await process_frame
	for name: String in world.sounds_of(GROUNDS + BiteSound.MEAL):
		world._bank.fetch(name).save_to_wav(folder.path_join("wav/%s.wav" % name))
	_write(folder.path_join("parts.json"), _cases())
	_write(folder.path_join("carcasse.json"), _eating_cases())
	if "--carcasse" in OS.get_cmdline_user_args():
		await _check_eating(world)
		await _extract(world, folder, _meal_plan(), "carcasse", "carcasse-extrait")
	else:
		await _extract(world, folder, _plan(), "extrait", "extrait")
	world.queue_free()
	await process_frame
	Bank.shutdown()
	quit()


## Chaque variante, deux fois : même graine, mêmes échantillons. Va droit dans la banque tant que
## `ambience_voices.gd` ne connaît pas ces noms.
func _render(folder: String) -> void:
	var same := true
	for name in Recipes.names():
		var short := name.trim_prefix(Recipes.PREFIX)
		var stream := Recipes.render_bite(short, hash(name))
		same = same and stream.data == Recipes.render_bite(short, hash(name)).data
		var error := stream.save_to_wav(folder.path_join("wav/%s.wav" % name))
		if error != OK:
			print("BITE: %s -> %s" % [name, error_string(error)])
		Bank._streams[name] = stream
		Bank._queued[name] = true
	print("BITE: %d sounds, deterministic %s" % [Recipes.names().size(), same])


## Les fonds : couche et niveau, par lieu.
func _scenes() -> Dictionary:
	var air := 0.04 + 0.34 * pow(WIND, 1.4)
	var leaves: float = (0.07 + 0.93 * pow(WIND, 1.3)) * OpenSound.GAIN["feuilles"]
	var grass: float = (0.03 + 0.97 * pow(WIND, 1.4)) * OpenSound.GAIN["herbe"]
	var wood := {"wind": 0.25 * air, "ouvert-feuilles": leaves}
	var meadow := {"wind": 0.55 * air, "ouvert-herbe": grass}
	var rain := {"drizzle": 0.42, "downpour": 0.32}
	return {"vent, forêt": wood, "vent, prairie": meadow, "averse, prairie": meadow.merged(rain)}


static func _layers(scenes: Array) -> Array[String]:
	var layers: Array[String] = []
	for scene: Dictionary in scenes:
		for layer: String in scene:
			if layer not in layers:
				layers.append(layer)
	return layers


func _beds(folder: String) -> void:
	var layers := _layers(_scenes().values())
	var bank := Bank.new()
	bank.start(layers)
	while not bank.is_complete():
		await process_frame
	for layer in layers:
		bank.fetch(layer).save_to_wav(folder.path_join("wav/fond-%s_0.wav" % layer))
	_write(folder.path_join("fonds.json"), _scenes())
	print("BITE: %d beds" % layers.size())


func _cases() -> Array[Dictionary]:
	var cases: Array[Dictionary] = []
	for outcome in BiteSound.OUTCOMES:
		for kg in MASSES:
			for on_kg in MASSES:
				for hide: float in [0.0, 1.0]:
					var event := {"kind": outcome, "kg": kg, "on_kg": on_kg, "hide": hide}
					for inside: bool in [false, true]:
						var parts := BiteSound.parts_of(event, inside)
						cases.append(event.merged({"inside": inside, "parts": parts}))
	for kg in MASSES:
		var lunge := {"kind": &"lunge", "kg": kg, "on_kg": kg}
		cases.append(lunge.merged({"parts": BiteSound.parts_of(lunge)}))
		for ground in GROUNDS:
			for glide: float in [0.0, 5.0]:
				var event := {"kind": &"fall", "kg": kg, "on_kg": kg, "ground": ground}
				event["glide"] = glide
				cases.append(event.merged({"parts": BiteSound.parts_of(event)}))
	return cases


## Les cinq issues à la suite, deux fois ; les quatre qui se reçoivent ; trois masses qui tombent
## dans l'herbe, la plus lourde encore sur la pierre ; une charognarde ; et une prise dans le vent.
func _plan() -> Array[Array]:
	var plan: Array[Array] = []
	var at := 0.5
	for outcome: StringName in BiteSound.OUTCOMES + BiteSound.OUTCOMES:
		plan.append([at, "lunge", [ME, 18.0, AHEAD]])
		var on := BiteSound.NOBODY if outcome == BiteSound.MISSED else IT
		plan.append([at + 0.16, "bite", [outcome, ME, on, 18.0, 30.0, AHEAD, 0.8]])
		at += 1.2
	at += 0.6
	for outcome: StringName in BiteSound.OUTCOMES.slice(1):
		plan.append([at, "bite", [outcome, IT, ME, 60.0, 18.0, RIGHT, 0.9]])
		at += 1.3
	at += 0.6
	for body: Array in [[4.0, "herbe"], [60.0, "herbe"], [230.0, "herbe"], [230.0, "pierre"]]:
		plan.append([at, "fall", [IT, body[0], body[1], 5.0, AHEAD * 3.0]])
		at += 1.6
	at += 0.4
	plan.append([at, "bite", [BiteSound.WOUNDED, 3, IT, 60.0, 30.0, FAR, 1.0]])
	plan.append([at + 1.4, "mouthful", [3, 60.0, FAR]])
	plan.append([at + 2.8, "mouthful", [ME, 18.0, AHEAD]])
	at += 4.6
	# Le même coup dans un vent moyen, une bête de 60 kg qui marche à côté.
	plan.append([at, "wind", []])
	plan.append([at + 1.2, "contact", [IT, RIGHT * 2.0, 60.0, 0.4, 0]])
	plan.append([at + 1.3, "lunge", [ME, 18.0, AHEAD]])
	plan.append([at + 1.46, "bite", [BiteSound.WOUNDED, ME, IT, 18.0, 30.0, AHEAD, 0.8]])
	plan.append([at + 1.75, "contact", [IT, RIGHT * 2.0 + AHEAD * 0.5, 60.0, 0.4, 1]])
	plan.append([at + 3.0, "", []])
	return plan


## Chaque matière, chaque peau, chaque masse, chaque rang d'à-coup.
func _eating_cases() -> Array[Dictionary]:
	var cases: Array[Dictionary] = []
	for matter in BiteSound.MATTERS:
		for hide: float in [0.0, 1.0] if matter == BiteSound.HIDE else [0.0]:
			for kg in MASSES:
				for on_kg in MASSES:
					var base := {"matter": matter, "hide": hide, "kg": kg, "on_kg": on_kg}
					for kind: StringName in [&"grip", &"gave", &"let_go"]:
						if kind != &"gave" or matter != BiteSound.BONE:
							cases.append(base.merged({"kind": kind, "force": 0.6}))
					for tugs in range(1, 5):
						for index in tugs:
							var near := (index + 1.0) / tugs
							var tug := {"kind": &"tug", "near": near, "index": index, "tugs": tugs}
							cases.append(base.merged(tug))
	for kg in MASSES:
		var gulp := {"kind": &"gulp", "matter": BiteSound.FLESH, "hide": 0.0}
		cases.append(gulp.merged({"kg": kg, "on_kg": kg}))
	for case in cases:
		case["parts"] = BiteSound.parts_of(case)
	return cases


## Ce que le nœud doit tenir sans que personne l'écoute.
func _check_eating(world: Node) -> void:
	var sound := BiteSound.new()
	root.add_child(sound)
	sound.setup(world)
	var kinds: Array[StringName] = []
	sound.heard.connect(
		func(k: StringName, _b: int, _o: int, _a: Vector3, _d: float, _w: bool) -> void:
			kinds.append(k)
	)
	var wrong: Array[String] = []
	# Le dernier à-coup part, et plus rien ne vient : aucune déchirure, puis le silence.
	sound.grip(ME, 18.0, 60.0, AHEAD, BiteSound.HIDE)
	sound.tug(ME, 18.0, 60.0, AHEAD, BiteSound.HIDE, 1, 2)
	await _let_sound(sound, 0.9)
	if kinds != [&"grip", &"tug"] or sound._slots.any(sound._busy):
		wrong.append("call missing: %s" % [kinds])
	# Le joueur et une bête tirent ensemble ; le joueur est dérangé, la bête continue.
	sound.tug(ME, 18.0, 60.0, AHEAD, BiteSound.HIDE, 0, 2)
	sound.tug(IT, 60.0, 60.0, RIGHT, BiteSound.FLESH, 0, 1)
	await _let_sound(sound, 0.3)
	sound.hush(ME)
	await _let_sound(sound, 0.2)
	if _tugging(sound, ME) != 0 or _tugging(sound, IT) != 1:
		wrong.append("hush: %d then %d" % [_tugging(sound, ME), _tugging(sound, IT)])
	await _let_sound(sound, 0.6)
	# Cinq bêtes tirent, quatre voix ; la déchirure de la première prend sa propre voix.
	for id in range(1, 6):
		sound.tug(id, 60.0, 60.0, RIGHT, BiteSound.HIDE, 1, 2)
	await _let_sound(sound, 0.3)
	var own: Array = sound._own.filter(sound._busy)
	var herd: Array = sound._herd.filter(sound._busy)
	if not own.is_empty() or herd.size() != BiteSound.SLOTS:
		wrong.append("voices: %d own, %d herd" % [own.size(), herd.size()])
	kinds.clear()
	sound.gave(1, 60.0, 60.0, RIGHT, BiteSound.HIDE)
	await _let_sound(sound, 0.05)
	if kinds != [&"gave"] or _tugging(sound, 1) != 0 or _tugging(sound, 2) != 1:
		wrong.append("gave: %s" % [kinds])
	# L'os se ronge, sans déchirure.
	await _let_sound(sound, 0.9)
	kinds.clear()
	sound._last.clear()
	sound.gave(ME, 18.0, 60.0, AHEAD, BiteSound.BONE)
	await _let_sound(sound, 0.9)
	if kinds != [&"gave"] or sound._last.has("morsure-cede-chair"):
		wrong.append("bone torn: %s" % [kinds])
	# Prendre en route un à-coup presque fini n'en déborde pas.
	kinds.clear()
	sound.tug(ME, 18.0, 60.0, AHEAD, BiteSound.HIDE, 0, 1, 0.0, 700)
	await _let_sound(sound, 0.35)
	if kinds != [&"tug"] or sound._slots.any(sound._busy):
		wrong.append("late start: %s" % [kinds])
	# Une bouche en trou n'arrache rien : la prise, sans déchirure. Une autre, oui.
	kinds.clear()
	sound._last.clear()
	sound.gave(ME, 18.0, 60.0, AHEAD, BiteSound.FLESH, 0.0, 0)
	await _let_sound(sound, 0.1)
	if kinds != [&"gave"] or sound._last.has("morsure-cede-chair"):
		wrong.append("nothing torn: %s" % [kinds])
	sound.gave(ME, 18.0, 60.0, AHEAD, BiteSound.FLESH, 0.0, 40)
	await _let_sound(sound, 0.1)
	if not sound._last.has("morsure-cede-chair"):
		wrong.append("torn, but nothing tears")
	print("CARCASSE-NOEUD: %s" % ["PASS" if wrong.is_empty() else "ECHEC, %s" % [wrong]])
	sound.queue_free()


static func _tugging(sound: Node, by: int) -> int:
	var count := 0
	for slot: Dictionary in sound._slots:
		if slot["by"] == by and slot["event"]["kind"] == &"tug" and sound._busy(slot):
			count += 1
	return count


func _let_sound(sound: Node, seconds: float) -> void:
	var began := _heard_s()
	var before := began
	while before - began < seconds:
		await process_frame
		var now := _heard_s()
		sound.follow(now - before, Transform3D.IDENTITY)
		before = now


## Une bouchée entière : la prise, ses à-coups à 0,9 s, puis ce que la règle répond.
static func _mouthful(
	at: float,
	by: int,
	kg: float,
	on_kg: float,
	spot: Vector3,
	matter: StringName,
	tugs: int,
	hide: float
) -> Array[Array]:
	var who := [by, kg, on_kg, spot, matter]
	var steps: Array[Array] = [[at, "grip", who + [hide]]]
	for index in tugs:
		steps.append([at + index * BiteSound.TUG_S, "tug", who + [index, tugs, hide]])
	var end := at + tugs * BiteSound.TUG_S
	if matter == BiteSound.BONE:
		steps.append([end, "let_go", who])
	else:
		steps.append([end, "gave", who + [hide]])
	return steps


## Petite, moyenne, grosse bête sur chaque matière, une prise dérangée, puis le vent.
func _meal_plan() -> Array[Array]:
	var plan: Array[Array] = []
	var at := 0.5
	var skin := BiteSound.HIDE
	var flesh := BiteSound.FLESH
	for kind: Array in [[skin, 2, 0.0], [skin, 3, 1.0], [flesh, 1, 0.0], [BiteSound.BONE, 1, 0.0]]:
		for kg: float in [4.0, 18.0, 230.0]:
			plan += _mouthful(at, ME, kg, 60.0, AHEAD, kind[0], kind[1], kind[2])
			at += kind[1] * BiteSound.TUG_S + 0.8
			if kind[0] == flesh:
				plan.append([at, "gulp", [ME, kg, AHEAD]])
				at += 0.9
		at += 0.5
	# Dérangé au milieu du second à-coup.
	var hurried := _mouthful(at, ME, 18.0, 60.0, AHEAD, skin, 2, 0.0)
	hurried[-1] = [at + 1.35, "let_go", [ME, 18.0, 60.0, AHEAD, skin]]
	plan += hurried
	at += 2.9
	plan.append([at, "wind", []])
	at += 1.5
	# Trois secondes au moins entre la fin d'une prise et la suivante du même mangeur (spec 054).
	# Nous ouvrons le flanc ; une bête de 60 kg, à droite, mange déjà une chair ouverte.
	var beast := RIGHT * 2.0
	plan += _mouthful(at, ME, 18.0, 60.0, AHEAD, skin, 2, 0.0)
	plan += _mouthful(at + 1.1, IT, 60.0, 60.0, beast, flesh, 1, 0.0)
	plan.append([at + 2.6, "chew", []])
	plan.append([at + 3.1, "chew", []])
	plan.append([at + 3.7, "gulp", [ME, 18.0, AHEAD]])
	plan.append([at + 4.2, "gulp", [IT, 60.0, beast]])
	plan += _mouthful(at + 5.2, ME, 18.0, 60.0, AHEAD, flesh, 1, 0.0)
	plan += _mouthful(at + 5.8, IT, 60.0, 60.0, beast, flesh, 1, 0.0)
	plan.append([at + 6.9, "chew", []])
	plan.append([at + 7.4, "chew", []])
	plan.append([at + 8.0, "gulp", [ME, 18.0, AHEAD]])
	plan += _mouthful(at + 9.2, ME, 18.0, 60.0, AHEAD, BiteSound.BONE, 1, 0.0)
	# Elle ouvre une peau épaisse ; nous revenons, elle nous dérange.
	plan += _mouthful(at + 10.2, IT, 60.0, 60.0, beast, skin, 3, 1.0)
	var chased := _mouthful(at + 13.4, ME, 18.0, 60.0, AHEAD, skin, 2, 0.0)
	chased[-1] = [at + 14.8, "let_go", [ME, 18.0, 60.0, AHEAD, skin]]
	plan += chased
	plan.append([at + 14.6, "gulp", [IT, 60.0, beast]])
	plan.append([at + 16.2, "", []])
	plan.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return plan


func _extract(world: Node, folder: String, plan: Array[Array], wav: String, marks: String) -> void:
	var sound := BiteSound.new()
	root.add_child(sound)
	sound.setup(world)
	sound.heard.connect(
		func(_k: Variant, _b: int, _o: int, _a: Vector3, _d: float, _w: bool) -> void: _heard += 1
	)
	var herd := HerdSteps.new()
	root.add_child(herd)
	herd.setup(world, func(_at: Vector3) -> String: return "herbe")
	seed(7)
	_recorder.set_recording_active(true)
	var began := _heard_s()
	var before := began
	var worst := 0.0
	# Une image trop longue repousse la suite : l'élan ne tombe jamais sur l'issue.
	var slip := 0.0
	for step in plan:
		while _heard_s() - began < step[0] + slip:
			await process_frame
			var now := _heard_s()
			worst = maxf(worst, (now - before) * 1000.0)
			sound.follow(now - before, Transform3D.IDENTITY)
			herd.follow(now - before, Transform3D.IDENTITY)
			before = now
		slip = _heard_s() - began - step[0]
		match step[1]:
			"":
				continue
			"wind":
				_blow()
				continue
			"contact":
				herd.callv(step[1], step[2])
			"chew":
				# La mastication reste celle de la rive.
				world.chew(&"chair", 18.0)
			_:
				sound.callv(step[1], step[2])
		var at := snappedf(_heard_s() - began, 0.01)
		_marks.append({"at": at, "call": step[1], "what": str(step[2])})
	_recorder.set_recording_active(false)
	_recorder.get_recording().save_to_wav(folder.path_join(wav + ".wav"))
	_write(folder.path_join(marks + ".json"), _marks)
	# La bouchée du joueur passe par la rive : elle n'est pas dans `heard`.
	print("BITE: %d calls, %d heard, worst frame %.0f ms" % [_marks.size(), _heard, worst])
	print("BITE: missed %s" % [Bank.missed])
	sound.queue_free()
	herd.queue_free()


## Le vent de la prairie, monté en un tiers de seconde.
func _blow() -> void:
	var scene: Dictionary = _scenes()["vent, prairie"]
	for layer: String in scene:
		var player := AudioStreamPlayer.new()
		player.bus = &"World"
		player.stream = _wind_bank.fetch(layer)
		player.volume_db = -60.0
		root.add_child(player)
		player.play()
		create_tween().tween_property(player, "volume_db", linear_to_db(scene[layer]), 0.33)


## Secondes de son sorties du maître.
func _heard_s() -> float:
	_tape.clear_buffer()
	var frames := _tape.get_pushed_frames() + _tape.get_discarded_frames()
	return frames / AudioServer.get_mix_rate()


func _write(path: String, what: Variant) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(what))
	file.close()
