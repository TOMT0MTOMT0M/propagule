extends SceneTree
## Preuves des voix des troupeaux, sans personne à l'écoute (`docs/son/voix-des-troupeaux.md`).
##   --headless -- --mode=calls --fauna=<x.json> --out=<dossier>   appels en WAV, même graine
##   --headless -- --mode=trace --fauna=<x.json> --trace=<x.jsonl> un vrai troupeau rejoué
##   --write-movie <x.avi> --fixed-fps 60 -- --mode=scene --fauna=<x.json> --marks=<x.json>
## `fauna` : {graine de partie: [espèces aux clés de `HerdSim.body`, plus `temperament`]}.

const Herd := preload("res://audio/voice/herd_voices.gd")
const Render := preload("res://audio/voice/herd_render.gd")
const Synth := preload("res://audio/voice/voice_synth.gd")
const Form := preload("res://audio/voice/herd_form.gd")

const FPS := 60
## Milieu du pré dans les traces (mm du monde).
const STAGE_MM := 5000000
## `Temperament` paisible : craintive ou sociable.
const PEACEFUL: Array[int] = [0, 3]

var _options := {}
var _voices: Node
var _marks: Array[Dictionary] = []
var _count := {}
var _now := 0.0


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_run.call_deferred()


func _run() -> void:
	var fauna := _fauna()
	match _options.get("mode", ""):
		"calls":
			_calls(fauna)
		"trace":
			await _trace(fauna)
		"scene":
			await _scene(fauna)
		_:
			printerr("herd_proof: --mode=calls|trace|scene")
			quit(1)


func _fauna() -> Dictionary:
	var read: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_options["fauna"]))
	for game: String in read:
		for entry: Dictionary in read[game]:
			entry["recipe"] = String(entry["recipe"]).hex_decode()
			entry["seed"] = String(entry["seed"]).to_int()
			for key: String in ["number", "mass_g", "legs", "diet", "temperament"]:
				entry[key] = int(entry[key])
	return read


## Les paisibles d'une partie, de la plus petite à la plus grosse.
static func _peaceful(game: Array) -> Array:
	var out := game.filter(func(e: Dictionary) -> bool: return e["temperament"] in PEACEFUL)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["mass_g"] < b["mass_g"])
	return out


static func _three(game: Array) -> Dictionary:
	var sorted := _peaceful(game)
	return {"petite": sorted[0], "moyenne": sorted[sorted.size() / 2], "grosse": sorted[-1]}


func _calls(fauna: Dictionary) -> void:
	var out: String = _options["out"]
	DirAccess.make_dir_recursive_absolute(out)
	var wanted := {}
	var three := _three(fauna["1"])
	for name: String in three:
		wanted[name] = three[name]
	# Dix autres, d'autres graines, de toutes les tailles.
	for i in 10:
		var sorted := _peaceful(fauna[str(i + 2)])
		wanted["autre%02d" % i] = sorted[(sorted.size() - 1) * i / 9]
	var same := true
	var meta := {}
	var spent := 0
	var seconds := 0.0
	for name: String in wanted:
		var entry: Dictionary = wanted[name]
		var body: RefCounted = Herd.body_of(entry)
		var form := Form.draw(entry["seed"], body)
		meta[name] = {
			"form": form,
			"mass_kg": entry["mass_g"] / 1000.0,
			"legs": entry["legs"],
			"diet": entry["diet"],
			"source": body.source,
			"base_hz": body.base_pitch(),
			"tract_m": body.tract_length(),
		}
		for kind: String in Herd.KINDS:
			for i: int in Herd.VARIANTS[kind]:
				var from := Time.get_ticks_usec()
				var samples := Render.render_call(body, form, kind, i)
				spent += Time.get_ticks_usec() - from
				seconds += float(samples.size()) / Synth.RATE
				if i == 0:
					same = (
						same and samples == Render.render_call(Herd.body_of(entry), form, kind, i)
					)
				Synth.to_wav(samples).save_to_wav(out.path_join("%s_%s_%d.wav" % [name, kind, i]))
		print("  %s %s" % [name, meta[name]])
	var file := FileAccess.open(out.path_join("especes.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(meta, "  "))
	print(
		(
			"HERD-CALLS: %s, same seed same samples, %.0f ms per second of sound"
			% ["PASS" if same else "FAIL", spent / 1000.0 / seconds]
		)
	)
	quit(0 if same else 1)


func _open(entry: Dictionary) -> void:
	_voices = Herd.new()
	root.add_child(_voices)
	_voices.setup(1)
	# Sans tempérament, les quatre appels sont prêts : la scène fait menacer une paisible.
	var untold := entry.duplicate()
	untold.erase("temperament")
	_voices.species(int(entry["number"]), untold)
	while not _voices.is_ready():
		OS.delay_msec(20)
	_voices.called.connect(
		func(kind: String, _id: int) -> void:
			_count[kind] = int(_count.get(kind, 0)) + 1
			_marks.append({"t": _now, "call": kind})
	)


## Rejoue les fiches d'un vrai troupeau (`core_sim::herds`) dans le nœud, au pas fixe de la trace.
func _trace(fauna: Dictionary) -> void:
	var entry: Dictionary = _three(fauna["1"])["moyenne"]
	_open(entry)
	var file := FileAccess.open(_options["trace"], FileAccess.READ)
	var was := 0.0
	var frames := 0
	while not file.eof_reached():
		var line := file.get_line()
		if line.is_empty():
			continue
		var frame: Dictionary = JSON.parse_string(line)
		var orders: Array[Dictionary] = []
		var bodies := {}
		for b: Array in frame["beasts"]:
			var id := int(b[0])
			var order := {
				"id": id,
				"posture": int(b[1]),
				"group": int(b[2]),
				"at": Vector2i(int(b[3]), int(b[4])),
				"species": int(entry["number"]),
				"seed": String(b[8]).to_int(),
				"strikes": false,
			}
			if b[5] != null and not _options.has("no-gaze"):
				order["gaze"] = Vector2i(int(b[5][0]), int(b[5][1]))
			# `wary`, comme le donnerait le jeu : la bête regarde la place du joueur.
			if _options.has("wary"):
				var player := Vector2(frame["player"][0], frame["player"][1])
				var seen := (
					Vector2(b[5][0] - STAGE_MM, b[5][1] - STAGE_MM) if b[5] != null else Vector2.INF
				)
				order["wary"] = seen.distance_to(player * 1000.0) < 3000.0
			orders.append(order)
			bodies[id] = Vector3(b[6], 0.0, b[7])
		_now = frame["t"]
		var ear := Transform3D(Basis(), Vector3(frame["player"][0], 2.0, frame["player"][1]))
		var before := _count.duplicate()
		_voices.follow(_now - was, orders, bodies, ear, 0.0)
		was = _now
		frames += 1
		for kind: String in _count:
			if kind != "contact" and _count[kind] != before.get(kind, 0):
				print("  %.1f s %s" % [_now, kind])
		if frames % 600 == 0:
			await process_frame
	print("HERD-TRACE: %s %.0f s calls %s" % [_options["trace"].get_file(), was, _count])
	quit(0)


# --- La scène de soixante secondes ---


func _scene(fauna: Dictionary) -> void:
	Engine.max_fps = FPS
	var entry: Dictionary = _three(fauna["1"])["moyenne"]
	var number := int(entry["number"])
	_open(entry)
	_voices.voiced.connect(
		func(kind: String, id: int, _species: int) -> void:
			_marks.append({"t": _now, "voice": kind, "id": id, "playing": _voices.voices()})
	)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var home: Array[Vector3] = []
	for i in 5:
		home.append(Vector3(8.0 + rng.randf_range(-7, 7), 0.0, -60.0 + rng.randf_range(-6, 6)))
	for i in 3:
		home.append(Vector3(-22.0 + rng.randf_range(-4, 4), 0.0, -48.0 + rng.randf_range(-4, 4)))
	var places := home.duplicate()
	var looking: Array[float] = []
	looking.resize(8)
	looking.fill(0.0)
	var start := Engine.get_process_frames()
	while _now < 64.0:
		await process_frame
		var delta := 1.0 / FPS
		_now = (Engine.get_process_frames() - start) * delta
		# On marche vers le troupeau de 8 s à 22 s : de 60 m à 30 m.
		var ear := Vector3(0.0, 2.0, -clampf((_now - 8.0) / 14.0, 0.0, 1.0) * 30.0)
		var orders: Array[Dictionary] = []
		var bodies := {}
		for i in 8:
			var group := 1 if i < 5 else 2
			var posture := 0
			var gaze := Vector3.INF
			looking[i] -= delta
			if looking[i] < -rng.randf_range(4.0, 14.0):
				looking[i] = rng.randf_range(2.5, 6.0)
			if looking[i] > 0.0:
				posture = 1
				gaze = places[i] + Vector3(25.0, 0.0, 0.0).rotated(Vector3.UP, i * 1.9)
			if group == 1 and _now >= 22.0 and _now < 26.0:
				posture = 1 if _now > 22.0 + 0.15 * i else posture
				gaze = ear
			elif group == 1 and _now >= 26.0 and _now < 33.0:
				posture = 3
				places[i] += Vector3(0.6, 0.0, -1.0).normalized() * 6.0 * delta
			elif group == 1 and _now >= 33.0 and _now < 37.0:
				posture = 1
				gaze = ear
			# Le second troupeau passe droit de l'herbe à la fuite : aucune alerte.
			elif group == 2 and _now >= 44.0 and _now < 50.0:
				posture = 3
				places[i] += Vector3(-1.0, 0.0, -0.6).normalized() * 6.0 * delta
			# La menace, hors ligne seulement : aucune espèce en jeu ne menace encore.
			if i == 0 and _now >= 54.0:
				places[0] = places[0].lerp(ear + Vector3(3.0, -2.0, -11.0), 1.0 - exp(-delta * 6.0))
				posture = 4 if _now >= 55.0 and _now < 56.6 else posture
				posture = 5 if _now >= 56.6 and _now < 59.0 else posture
			var order := {
				"id": i,
				"group": group,
				"species": number,
				"seed": 1000 + i,
				"posture": posture,
				"strikes": false,
				"at": Vector2i(roundi(places[i].x * 1000.0), roundi(places[i].z * 1000.0)),
			}
			if gaze.is_finite():
				order["gaze"] = Vector2i(roundi(gaze.x * 1000.0), roundi(gaze.z * 1000.0))
			orders.append(order)
			bodies[i] = places[i]
		_voices.follow(delta, orders, bodies, Transform3D(Basis(), ear), 0.0)
	var file := FileAccess.open(_options["marks"], FileAccess.WRITE)
	file.store_string(JSON.stringify(_marks, "  "))
	print("HERD-SCENE: PASS calls %s" % _count)
	_voices.queue_free()
	await process_frame
	quit(0)
