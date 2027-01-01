extends SceneTree
## Preuves des pas des troupeaux (spec 024, règles 17 à 24), sans fenêtre et sans oreille. Puis
## `herd_steps_measure.py`, qui mélange et mesure.
##   --headless --fixed-fps 60 -- --mode=record --beasts=<x.json> --out=<contacts.json>
##       de vrais `Creature` marchent et fuient sur un sol plat : leurs `rig.footfall`, notés ;
##       refuse si une bête n'est pas posée par le pont (`BodyRig`), ou si sa fiche ne dit pas sa
##       marche (`stands_tall`, celle de `species.json`)
##   --headless -- --mode=measure --contacts=<contacts.json> --out=<dossier> [--only=a,b]
##   --headless -- --mode=extract --contacts=<contacts.json> --out=<dossier>
##   --headless -- --mode=player --out=<x.txt>
##       les pas du joueur sur la rive, même graine : à comparer d'une version à l'autre
##   --engine          enregistre aussi le vrai maître, pour comparer (`engine` dans la mesure)
##   --steps=<x.gd>    un autre `herd_steps.gd` (essais cassés exprès)
## Sans affichage, Godot ne sait pas filmer, et son pilote muet ne mixe que toutes les 93 ms : on
## relève donc à chaque image ce que joue chaque lecteur et ce que règle chaque bus, et le mélange
## se refait hors ligne.
## Le temps suit l'horloge : les garde-fous de `world_ambience` se règlent dessus.

const Creature := preload("res://locomotion/creature.gd")
const Looks := preload("res://creature/scripts/skin_presets.gd")
const Buses := preload("res://audio/sound_buses.gd")
const OpenSound := preload("res://audio/ambience/open_world_sound.gd")
const HerdVoices := preload("res://audio/voice/herd_voices.gd")
const Tap := preload("res://audio/voice/herd_steps_tap.gd")
const STEPS := "res://audio/voice/herd_steps.gd"

const FPS := Tap.FPS
const DELTA := 1.0 / FPS
## Vent d'un ciel clair à nuageux dans le jeu (2 à 3,5 m/s sur 20, `weather/director.gd`).
const WIND := 0.15
## Allure de fuite, en part de la pointe (`FLIGHT_PACE` de `core_sim::herds::mind`).
const FLIGHT_PACE := 0.95
## Images de mise en train, hors de la prise.
const WARMUP := 180
## nom : [bête, combien, allure, départ (x, z), étendue (x, z), secondes]
const TAKES := {
	"solo": ["solo", 1, "stroll", Vector2(-16.0, -7.0), Vector2.ZERO, 17.0],
	"walk": ["troupe", 8, "stroll", Vector2(-10.0, -25.0), Vector2(16.0, 7.0), 18.0],
	"flight": ["troupe", 12, "flee", Vector2(-50.0, -11.0), Vector2(16.0, 9.0), 14.0],
	"arc": ["troupe", 20, "flee", Vector2.ZERO, Vector2.ZERO, 14.0],
	"arc_short": ["courtes", 20, "flee", Vector2.ZERO, Vector2.ZERO, 14.0],
	"arc_six": ["six", 3, "flee", Vector2.ZERO, Vector2.ZERO, 10.0],
	"arc_big": ["gros", 20, "flee", Vector2.ZERO, Vector2.ZERO, 14.0],
	"calm": ["troupe", 8, "stroll", Vector2.ZERO, Vector2.ZERO, 14.0],
}
const ARC_M := 20.0
const MASSES: Array[float] = [30.0, 150.0, 600.0]
const FAR: Array[float] = [6.0, 12.0, 25.0, 50.0, 100.0, 120.0, 150.0]
## De la caméra au corps du joueur, dans le monde ouvert (m).
const CAMERA_M := 5.0

var _options := {}
var _world: Node
var _steps: Node
var _voices: Node
var _tap: Tap
var _surface := "herbe"
var _ear := Transform3D.IDENTITY
var _began := 0
var _frame := 0
var _late := 0
var _marks: Array = []
var _heard: Array = []
var _scenes := {}
var _recorder: AudioEffectRecord
var _next_id := 1000
var _walked := 0.0
## Un corps vide par bête, et celles que `watch` suit en ce moment.
var _bodies := {}
var _watched := {}
var _asked := 0


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_run.call_deferred()


func _run() -> void:
	match _options.get("mode", ""):
		"record":
			await _record()
		"measure":
			await _open()
			await _measure()
			await _close()
		"extract":
			await _open()
			await _extract()
			await _close()
		"player":
			await _player()
		_:
			printerr("herd_steps_proof: --mode=record|measure|extract|player")
			quit(1)


# --- De vrais contacts ---


func _record() -> void:
	var beasts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_options["beasts"]))
	var floor := StaticBody3D.new()
	var plane := CollisionShape3D.new()
	plane.shape = WorldBoundaryShape3D.new()
	floor.add_child(plane)
	root.add_child(floor)
	await physics_frame
	await physics_frame
	var out := {}
	for take: String in TAKES:
		var spec: Array = TAKES[take]
		var entry: Dictionary = beasts[spec[0]]
		if not entry.has("stands_tall"):
			print("STEPS-RECORD: FAIL %s, no stands_tall for %s" % [take, spec[0]])
			quit(1)
			return
		out[take] = await _run_herd(take, entry, spec)
		if out[take].is_empty():
			print("STEPS-RECORD: FAIL %s, nothing written" % take)
			quit(1)
			return
	var file := FileAccess.open(_options["out"], FileAccess.WRITE)
	file.store_string(JSON.stringify(out))
	file.close()
	print("STEPS-RECORD: PASS -> %s" % _options["out"])
	quit()


func _run_herd(take: String, entry: Dictionary, spec: Array) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(take)
	var herd: Array[Creature] = []
	for i: int in spec[1]:
		var body := Creature.new()
		body.species_seed = String(entry["seed"]).to_int()
		body.stands_tall = entry["stands_tall"]
		body.links_hocks = true
		if not body.grow(String(entry["recipe"]).hex_decode(), Looks.walker(0)):
			printerr("herd_steps_proof: recipe refused")
			quit(1)
			return {}
		herd.append(body)
	while not herd.all(func(body: Creature) -> bool: return body.is_grown()):
		await process_frame
	var contacts: Array = []
	var frame := [0]
	for i in herd.size():
		var body := herd[i]
		var at: Vector2 = spec[3]
		if take.begins_with("arc") or take == "calm":
			# Toutes à la même distance de l'oreille, qui court avec elles.
			var angle := lerpf(-1.05, 1.05, (i + 0.5) / herd.size())
			at = Vector2(sin(angle), -cos(angle)) * ARC_M
		else:
			var wide: Vector2 = spec[4]
			var column := i % 4
			at += Vector2(column / 4.0 * wide.x, float(i / 4) / 3.0 * -wide.y)
			at += Vector2(rng.randf_range(-1.2, 1.2), rng.randf_range(-0.8, 0.8))
		root.add_child(body)
		body.setup(at, PI / 2)
		var top := body.motor.top_speed
		body.rig.footfall.connect(
			func(spot: Vector3, _n: Vector3, _yaw: float, _r: float) -> void:
				if frame[0] >= 0:
					contacts.append(
						[
							frame[0],
							i,
							spot.x,
							spot.y,
							spot.z,
							clampf(body.motor.speed / top, 0, 1),
							_paw_at(body.rig.feet, spot)
						]
					)
		)
	var places: Array = []
	var gait := {}
	var stroll := _stroll(herd[0])
	var top: float = herd[0].motor.top_speed
	var pace: float = stroll if spec[2] == "stroll" else FLIGHT_PACE * top
	var delta := 1.0 / FPS
	for n in WARMUP + int(spec[5] * FPS):
		await physics_frame
		frame[0] = n - WARMUP
		var spots: Array = []
		for i in herd.size():
			var body := herd[i]
			body.wish = Vector2(1.0, 0.0)
			body.wish_speed = pace * (1.0 + 0.03 * sin(i * 2.4 + n * delta * 0.5))
			body.advance(delta)
			spots.append(
				[snappedf(body.motor.position.x, 0.001), snappedf(body.motor.position.y, 0.001)]
			)
		if n >= WARMUP:
			places.append(spots)
			gait[herd[0].rig.gait.name()] = int(gait.get(herd[0].rig.gait.name(), 0)) + 1
	var mass: float = herd[0].motor.mass
	# Le jeu pose ses bêtes par le pont ; un corps qu'il refuse retombe sans bruit sur `rig.gd`.
	var bridged := 0
	for body in herd:
		bridged += int(body.rig.rust != null)
	print(
		(
			(
				"STEPS-RECORD: %s, %d x %.1f kg, top %.1f m/s, pace %.2f m/s, %s, %d contacts in %.0f s"
				% [take, herd.size(), mass, top, pace, gait, contacts.size(), spec[5]]
			)
			+ ", posed by the bridge %d, by rig.gd %d" % [bridged, herd.size() - bridged]
		)
	)
	for body in herd:
		body.queue_free()
	await process_frame
	if bridged < herd.size():
		return {}
	return {
		"mass": mass,
		"top": top,
		"pace": pace,
		"places": places,
		"contacts": contacts,
		"entry": entry
	}


## La patte qui vient de se poser : la plus proche du contact.
static func _paw_at(feet: Array, at: Vector3) -> int:
	var best := -1
	var gap := INF
	for i in feet.size():
		var far: float = feet[i].spot.distance_squared_to(at)
		if far < gap:
			gap = far
			best = i
	return best


## Pas d'une bête au calme : `Build::stroll` de `core_sim::herds::mind`, recopié pour la prise.
static func _stroll(body: Creature) -> float:
	var leg: float = body.body.capabilities()["leg_length"]
	return minf(sqrt(0.2 * 9.81 * leg), 0.33 * body.motor.top_speed)


# --- La scène ---


func _open() -> void:
	seed(24)
	Buses.ensure()
	_scenes = JSON.parse_string(FileAccess.get_file_as_string(_options["contacts"]))
	for take: String in _scenes:
		var by := {}
		for contact: Array in _scenes[take]["contacts"]:
			var n := int(contact[0])
			if not by.has(n):
				by[n] = []
			by[n].append(contact)
		_scenes[take]["by"] = by
	_world = OpenSound.new()
	root.add_child(_world)
	_world.setup(null, 24)
	_voices = HerdVoices.new()
	root.add_child(_voices)
	_voices.setup(24)
	var number := 0
	for take: String in _scenes:
		var entry: Dictionary = _scenes[take]["entry"]
		if entry["recipe"] is String:
			entry["recipe"] = String(entry["recipe"]).hex_decode()
			entry["seed"] = String(entry["seed"]).to_int()
			for key: String in ["mass_g", "legs", "diet", "temperament"]:
				entry[key] = int(entry[key])
		# Un numéro par espèce, pas par prise.
		var known := -1
		for other: String in _scenes:
			var theirs: Dictionary = _scenes[other]
			if theirs.has("number") and theirs["entry"]["seed"] == entry["seed"]:
				known = theirs["number"]
		if known < 0:
			number += 1
			known = number
			_voices.species(known, entry)
		_scenes[take]["number"] = known
	var from := Time.get_ticks_msec()
	while not (_world.is_ready() and _voices.is_ready()):
		await process_frame
	print("STEPS: sounds ready in %d ms" % (Time.get_ticks_msec() - from))
	var shares := PackedFloat32Array()
	shares.resize(12)
	shares[5] = 1.0
	_world.hear({"biomes": shares})
	_world.trees(0.0, 0.04, 0.0)
	_world.ambience().set_wind_level(WIND)
	var script: GDScript = load(_options.get("steps", STEPS))
	_steps = script.new()
	root.add_child(_steps)
	_steps.setup(_world.ambience(), func(_at: Vector3) -> String: return _surface)
	# Comme `open_herds.gd` : un cri qui part, et les pas lui font place.
	if _steps.has_method("make_way"):
		_voices.voiced.connect(_steps.make_way)
	_steps.heard.connect(
		func(id: int, at: Vector3, family: String, db: float, rolled: bool) -> void:
			_heard.append([_frame, id, at.x, at.y, at.z, family, db, rolled])
	)
	_tap = Tap.new()
	_tap.folder = _options["out"]
	DirAccess.make_dir_recursive_absolute(_tap.folder)
	_ear.origin = Vector3(0.0, 2.0, 0.0)
	if _options.has("engine"):
		_recorder = AudioEffectRecord.new()
		AudioServer.add_bus_effect(0, _recorder)
		_recorder.set_recording_active(true)
	await process_frame
	_began = Time.get_ticks_usec()


func _close() -> void:
	var names := {}
	var ambience: Node = _world.ambience()
	var sounds: Array[String] = ["thud"]
	for family: String in ambience.Voices.SURFACES + ["ouvert-litiere", "ouvert-cailloutis"]:
		for i: int in ambience.STEP_VARIANTS:
			sounds.append("%s_%d" % [family, i])
	for sound in sounds:
		var stream: AudioStreamWAV = ambience._bank.fetch(sound)
		if stream != null:
			names[str(hash(stream.data))] = sound
	if _recorder != null:
		_recorder.set_recording_active(false)
		_recorder.get_recording().save_to_wav(_tap.folder.path_join("moteur.wav"))
	_tap.save(_marks, _heard, names)
	print(
		(
			"STEPS-TAP: PASS %d frames, %d late, %d plays, %d heard -> %s"
			% [_frame, _late, _tap.plays.size(), _heard.size(), _tap.folder]
		)
	)
	for body: Node in _bodies.values():
		body.free()
	quit()


func _tag(player: Node) -> String:
	if _steps.is_ancestor_of(player):
		return "herd"
	if _voices.is_ancestor_of(player):
		return "voice"
	return "player" if (player as AudioStreamPlayer).bus == &"WorldMoves" else "bed"


## Une image : le nœud suit l'oreille, le relevé passe après lui, l'horloge rattrape.
func _tick(follows := true) -> void:
	if follows:
		_steps.follow(DELTA, _ear)
	await process_frame
	_tap.take(self, _frame, _tag)
	_frame += 1
	var due := _began + int(_frame * DELTA * 1.0e6)
	if Time.get_ticks_usec() > due + 50000:
		# En retard : l'horloge du relevé attend, elle ne rattrape pas d'un bond.
		_late += 1
		_began += Time.get_ticks_usec() - due
	while Time.get_ticks_usec() < due:
		OS.delay_usec(200)


func _rest(seconds: float) -> void:
	for i in roundi(seconds * FPS):
		await _tick()


func _mark(name: String, from: int, more := {}) -> void:
	_marks.append({"name": name, "from": from, "to": _frame}.merged(more))


# --- Les mesures ---


func _measure() -> void:
	var only: PackedStringArray = _options.get("only", "").split(",", false)
	for part: String in [
		"bed",
		"pair",
		"range",
		"effort",
		"side",
		"variants",
		"spot",
		"crowd",
		"cries",
		"over",
		"yield",
		"pace",
		"heavy",
		"own",
		"links",
		"clear",
		"moved",
		"stop",
		"walk"
	]:
		if only.is_empty() or part in only:
			_surface = "herbe"
			_ear = Transform3D(Basis(), Vector3(0.0, 2.0, 0.0))
			await call("_m_" + part)
			await _rest(1.2)
			_clear()
			await _rest(0.5)


## Des contacts un à un, d'une bête qui avance : `metres` de l'oreille, vers `way`.
func _single(
	name: String,
	mass: float,
	effort: float,
	metres: float,
	count: int,
	every: float,
	way := Vector3.FORWARD,
	more := {}
) -> void:
	_next_id += 1
	var from := _frame
	for i in count:
		# Jamais deux fois la même place : la règle des pattes qui tressautent s'en mêlerait.
		_walked = fposmod(_walked + 3.708, 6.0)
		var beside := way.cross(Vector3.UP) * (_walked - 3.0)
		var at := _ear.origin + way * metres + beside * minf(metres / 12.0, 1.0)
		# Au sol, à `metres` de l'oreille.
		at.y = 0.0
		var flat := sqrt(maxf(metres * metres - _ear.origin.y * _ear.origin.y, 0.01))
		var level := Vector2(at.x - _ear.origin.x, at.z - _ear.origin.z).normalized() * flat
		at = Vector3(_ear.origin.x + level.x, 0.0, _ear.origin.z + level.y)
		_contact(_next_id, at, mass, effort)
		await _rest(every)
	_mark(name, from, {"every": every, "count": count, "mass": mass, "metres": metres}.merged(more))


## Un contact d'une bête suivie, comme en jeu : sans `watch`, elle n'a pas de mémoire à elle.
func _contact(id: int, at: Vector3, mass: float, effort: float, paw := -1) -> void:
	if not _watched.has(id):
		if not _bodies.has(id):
			_bodies[id] = Creature.new()
			root.add_child(_bodies[id])
		_steps.watch(id, _bodies[id])
		_watched[id] = true
	_steps.contact(id, at, mass, effort, paw)


func _clear() -> void:
	_steps.clear()
	_watched.clear()


func _own_step(mass: float, surface: String) -> void:
	_walked += 0.45
	_world.ambience().footstep(surface, mass, -1.0, -1, Vector3(_walked, 0.0, 0.0))


func _m_bed() -> void:
	var ambience: Node = _world.ambience()
	ambience.animals = false
	for held: String in ["_next_life", "_next_fly", "_next_ice", "_lull_due", "_lull_left"]:
		ambience.set(held, 1.0e9)
	ambience.set("_lull", 0.0)
	for wind: float in [WIND, 0.45]:
		ambience.set_wind_level(wind)
		await _rest(5.0)
		var from := _frame
		await _rest(8.0)
		_mark("bed_%.2f" % wind, from)
	ambience.set_wind_level(WIND)


func _m_pair() -> void:
	if _options.has("engine"):
		# Contre le vrai moteur : les pas seuls, sans vent ni bêtes de fond.
		_world.ambience().set_wind_level(0.0)
		_world.set_process(false)
		_world.ambience().set_process(false)
		for player: AudioStreamPlayer in _world.find_children(
			"*", "AudioStreamPlayer", true, false
		):
			player.volume_db = -80.0
	for surface: String in ["herbe", "litiere"]:
		_surface = surface
		for mass in MASSES:
			var from := _frame
			for i in 8:
				_own_step(mass, surface)
				await _rest(0.4)
			var row := {"every": 0.4, "count": 8, "mass": mass}
			_mark("pair_own_%s_%d" % [surface, mass], from, row)
			for metres: float in [CAMERA_M, 2.5]:
				await _single(
					"pair_beast%s_%s_%d" % ["" if metres == CAMERA_M else "_near", surface, mass],
					mass,
					1.0,
					metres,
					8,
					0.4
				)


func _m_range() -> void:
	for mass in MASSES:
		for metres in FAR:
			await _single("range_%d_%d" % [mass, metres], mass, 1.0, metres, 6, 0.35)
			await _rest(0.2)


func _m_effort() -> void:
	for effort: float in [0.2, 0.6, 1.0]:
		await _single("effort_%.1f" % effort, 100.0, effort, 8.0, 10, 0.35)


func _m_side() -> void:
	await _single("side_left", 100.0, 1.0, 10.0, 5, 0.35, Vector3.LEFT)
	await _single("side_right", 100.0, 1.0, 10.0, 5, 0.35, Vector3.RIGHT)
	_ear.basis = Basis(Vector3.UP, PI)
	await _single("side_turned", 100.0, 1.0, 10.0, 5, 0.35, Vector3.LEFT)
	_ear.basis = Basis()


func _m_variants() -> void:
	for surface: String in ["herbe", "litiere"]:
		_surface = surface
		await _single("variants_%s" % surface, 150.0, 1.0, 8.0, 60, 0.12)
		await _rest(0.4)


## Une patte qui tressaute sur place, 15 fois par seconde, à deux centimètres près.
func _m_spot() -> void:
	var from := _frame
	_next_id += 1
	for i in 30:
		_contact(_next_id, Vector3(randf() * 0.02, 0.0, -6.0), 100.0, 0.3, 0)
		await _rest(4.0 / FPS)
	_mark("spot", from, {"count": 30})


## Rejoue une prise. `every` : une bête sur tant ; `at_frame(n)` est appelé à chaque image.
func _replay(
	take: String,
	seconds: float,
	every := 1,
	shift := Vector3.ZERO,
	first := 0,
	at_frame := Callable(),
	rides := true
) -> void:
	var scene: Dictionary = _scenes[take]
	var places: Array = scene["places"]
	var start := 0.0
	for spot: Array in places[first]:
		start += float(spot[0]) / places[first].size()
	for n in range(first, mini(first + roundi(seconds * FPS), places.size())):
		var sum := 0.0
		for spot: Array in places[n]:
			sum += float(spot[0]) / places[n].size()
		var moved_by: Vector3 = at_frame.call(n - first) if at_frame.is_valid() else Vector3.ZERO
		# L'oreille court avec le troupeau : la distance ne change pas.
		if rides:
			_ear.origin = Vector3(sum, 2.0, 0.0) + shift + moved_by
		for contact: Array in scene["by"].get(n, []):
			var id := int(contact[1])
			if id % every != every / 2:
				continue
			var at := Vector3(contact[2], contact[3], contact[4]) + moved_by
			_contact(id, at, scene["mass"], contact[5], int(contact[6]))
		await _tick()


func _m_crowd() -> void:
	for take: String in ["arc", "arc_short", "arc_big"]:
		for every: int in [5, 1]:
			var from := _frame
			await _replay(take, 6.0, every, Vector3.ZERO, 60)
			_mark("crowd_%s_%d" % [take, 20 / every], from)
			await _rest(1.0)


## Les cris d'alerte et de fuite de ces espèces, à la distance de leur troupeau.
func _m_cries() -> void:
	for take: String in ["arc", "arc_short", "arc_big"]:
		_ear.origin = Vector3(0.0, 2.0, 0.0)
		var orders: Array[Dictionary] = []
		var bodies := {}
		for i in 3:
			bodies[i] = Vector3(6.0 * (i - 1), 0.0, -19.0)
			orders.append(
				{
					"id": i,
					"group": 1,
					"species": _scenes[take]["number"],
					"seed": 1000 + i,
					"posture": HerdVoices.WALK,
					"at": Vector2i.ZERO
				}
			)
		for kind: String in ["alert", "flight"]:
			for i in 3:
				_voices.follow(DELTA, orders, bodies, _ear, 0.0)
				var from := _frame
				_voices._call(0.0, kind, i)
				for n in roundi(1.6 * FPS):
					_voices.follow(DELTA, orders, bodies, _ear, 0.0)
					await _tick()
				_mark("cry_%s_%s_%d" % [take, kind, i], from)
		_voices.clear()
		await _rest(0.5)


## Les cris de trois bêtes de la fuite, pendant qu'elle galope : ici les pas peuvent leur céder.
func _m_over() -> void:
	for take: String in ["arc", "arc_short", "arc_big"]:
		var from := _frame
		var kinds := {60: "alert", 190: "flight", 320: "flight"}
		var scene: Dictionary = _scenes[take]
		var cry := func(n: int) -> Vector3:
			var orders: Array[Dictionary] = []
			var bodies := {}
			for i in 20:
				var spot: Array = scene["places"][60 + n][i]
				bodies[i] = Vector3(spot[0], 0.0, spot[1])
				orders.append(
					{
						"id": i,
						"group": take,
						"species": scene["number"],
						"seed": 1000 + i,
						"posture": HerdVoices.WALK,
						"at": Vector2i.ZERO
					}
				)
			_voices.follow(DELTA, orders, bodies, _ear, 0.0)
			if kinds.has(n):
				_voices._call(0.0, kinds[n], 10)
				_mark("over_%s_%d" % [take, n], _frame, {"kind": kinds[n]})
			return Vector3.ZERO
		await _replay(take, 7.0, 1, Vector3.ZERO, 60, cry)
		_mark("over_" + take, from)
		_voices.clear()
		await _rest(1.0)


## Des contacts au calme, tout près, puis le même pas sans eux : les pas ne doivent pas céder.
func _m_yield() -> void:
	var scene: Dictionary = _scenes["calm"]
	for calls: bool in [true, false]:
		var from := _frame
		var talk := func(n: int) -> Vector3:
			var orders: Array[Dictionary] = []
			var bodies := {}
			for i: int in scene["places"][60 + n].size():
				var spot: Array = scene["places"][60 + n][i]
				bodies[i] = Vector3(spot[0], 0.0, spot[1])
				orders.append(
					{
						"id": i,
						"group": "calm",
						"species": scene["number"],
						"seed": 1000 + i,
						"posture": HerdVoices.WALK,
						"at": Vector2i.ZERO
					}
				)
			_voices.follow(DELTA, orders, bodies, _ear, 0.0)
			if calls and n % 90 == 20:
				_voices._call(0.0, "contact", 3 + n / 90 % 2)
				_mark("yield_call_%d" % (n / 90), _frame)
			return Vector3.ZERO
		await _replay("calm", 9.0, 1, Vector3(0.0, 0.0, -13.0), 60, talk)
		_mark("yield_%s" % ("with" if calls else "without"), from)
		_voices.clear()
		await _rest(1.0)


## Une seule bête, à la cadence de ses vrais contacts ; puis le joueur, un appel par contact du
## même enregistrement, comme `open_world.gd` l'appelle. L'oreille reste à cinq mètres.
func _m_pace() -> void:
	for take: String in ["solo", "calm", "arc_big", "arc", "arc_short", "arc_six"]:
		for surface: String in ["herbe", "litiere"] if take == "arc" else ["herbe"]:
			_surface = surface
			for own: bool in [true, false]:
				var from := _frame
				await _one(take, 8.0, _scenes[take]["mass"], own, CAMERA_M, 1)
				var more := {"count": _asked, "mass": _scenes[take]["mass"]}
				_mark("pace_%s_%s_%s" % ["own" if own else "beast", take, surface], from, more)
				_clear()
				await _rest(1.2)


## `herd` bêtes d'une prise, côte à côte au milieu de l'arc, vues de `metres` ; ou le joueur.
func _one(take: String, seconds: float, mass: float, own: bool, metres: float, herd: int) -> void:
	var scene: Dictionary = _scenes[take]
	var middle: int = scene["places"][0].size() / 2
	var among := range(maxi(middle - herd / 2, 0), maxi(middle - herd / 2, 0) + herd)
	_asked = 0
	for n in range(60, 60 + roundi(seconds * FPS)):
		var spot: Array = scene["places"][n][middle]
		_ear.origin = Vector3(spot[0], 2.0, float(spot[1]) + sqrt(metres * metres - 4.0))
		for contact: Array in scene["by"].get(n, []):
			if int(contact[1]) not in among:
				continue
			_asked += 1
			var at := Vector3(contact[2], contact[3], contact[4])
			if own:
				_world.ambience().footstep(_surface, mass, -1.0, -1, at)
			else:
				_contact(int(contact[1]), at, mass, contact[5], int(contact[6]))
		await _tick()


## De grosses bêtes au galop, à huit mètres : le limiteur doit rester un garde-fou.
func _m_heavy() -> void:
	for mass: float in [400.0, 555.0, 1200.0]:
		for herd: int in [0, 1, 4, 8, 20] if mass == 555.0 else [0, 1, 4]:
			var from := _frame
			await _one("arc_big", 5.0, mass, herd == 0, 8.0, maxi(herd, 1))
			_mark("heavy_%d_%d" % [mass, herd], from)
			_clear()
			await _rest(1.0)


## Le joueur galope sur la pierre, seul, puis au milieu de la fuite de vingt bêtes sur l'herbe.
func _m_own() -> void:
	for herd: bool in [false, true]:
		var from := _frame
		var asked := [0]
		var stride := func(n: int) -> Vector3:
			if n % 8 == 0:
				_own_step(20.0, "pierre")
				asked[0] += 1
			return Vector3.ZERO
		await _replay("arc_big", 6.0, 1 if herd else 1000, Vector3(0, 0, -12), 60, stride)
		_mark("own_%s" % ("herd" if herd else "alone"), from, {"asked": asked[0]})
		await _rest(0.8)


## De vrais `Creature` suivis par `watch`, dont on émet les pas à la main : lesquels sonnent ?
func _m_links() -> void:
	for case: String in [
		"settled", "fresh", "hidden", "swimming", "flying", "rebuilt", "forgotten", "cleared"
	]:
		_next_id += 1
		var body := Creature.new()
		root.add_child(body)
		body.motor.mass = 100.0
		body.motor.top_speed = 5.0
		body.motor.speed = 5.0
		_steps.watch(_next_id, body)
		await _rest(0.05 if case == "fresh" else 0.8)
		match case:
			"hidden":
				body.visible = false
			"swimming":
				body.motor.swimming = true
			"flying":
				body.motor.flying = true
			"rebuilt":
				# Comme `Creature.move_to` : un squelette neuf reprend les liens de l'ancien.
				var fresh := Creature.Rig.new()
				for link: Dictionary in body.rig.footfall.get_connections():
					fresh.footfall.connect(link["callable"])
				body.rig = fresh
			"forgotten":
				_steps.forget(_next_id)
			"cleared":
				_clear()
		var from := _frame
		# Plus espacés que `STEP_GAP_MS`, et finis avant `SETTLE_S`.
		for n in 25:
			if n % 5 == 0:
				var at := Vector3(n * 0.15, 0.0, -6.0)
				body.rig.footfall.emit(at, Vector3.UP, 0.0, 0.1)
			await _tick()
		_mark("links_" + case, from)
		await _rest(0.5)
		_steps.forget(_next_id)
		body.free()


func _m_clear() -> void:
	var from := _frame
	await _replay("arc_big", 3.0, 1, Vector3.ZERO, 60)
	var cut := _frame
	_clear()
	# Pendant un voyage, le monde n'appelle plus `follow` : le fondu doit finir quand même.
	for n in 90:
		await _tick(false)
	_mark("clear", from, {"cut": cut})


## Un recentrage en pleine fuite : tout le monde, oreille comprise, recule de 96 m d'un coup.
func _m_moved() -> void:
	var from := _frame
	var cut := [0]
	var jump := func(n: int) -> Vector3:
		if n < 180:
			return Vector3.ZERO
		if n == 180:
			cut[0] = _frame
			_steps.moved(Vector3(96.0, 0.0, 0.0))
		return Vector3(-96.0, 0.0, 0.0)
	await _replay("arc_big", 6.0, 1, Vector3.ZERO, 60, jump)
	_mark("moved", from, {"cut": cut[0]})


## La fuite cesse net, sans voyage : le roulement s'éteint avec elle.
func _m_stop() -> void:
	var from := _frame
	await _replay("arc", 3.0, 1, Vector3.ZERO, 60)
	var cut := _frame
	await _rest(2.0)
	_mark("stop", from, {"cut": cut})


## Huit bêtes au pas à trente mètres, sur le vent d'une prairie.
func _m_walk() -> void:
	_ear.origin = Vector3(0.0, 2.0, 2.0)
	var from := _frame
	await _replay("walk", 10.0, 1, Vector3.ZERO, 120, Callable(), false)
	_mark("walk", from)


# --- L'extrait ---


func _extract() -> void:
	await _rest(5.0)
	var from := _frame
	await _rest(1.5)
	await _show("solo", Vector3(1.0, 0.0, 0.0), 15.0, {})
	await _rest(1.0)
	await _show("walk", Vector3.ZERO, 14.0, {120: "contact", 520: "contact"})
	await _rest(1.0)
	# Un cri à l'alerte, ceux du départ, puis un au passage : l'oreille juge s'ils se couvrent.
	var cries := {12: "alert", 90: "flight", 112: "flight", 330: "flight", 520: "flight"}
	await _show("flight", Vector3(14.0, 0.0, 5.0), 14.0, cries)
	_clear()
	_voices.clear()
	_surface = "litiere"
	_world.trees(0.05, 0.5, 0.0)
	await _rest(3.5)
	await _show("flight", Vector3(14.0, 0.0, 5.0), 14.0, cries)
	await _rest(2.0)
	_mark("extract", from)


## Une prise devant une oreille immobile, avec les cris aux images dites.
func _show(take: String, shift: Vector3, seconds: float, cries: Dictionary) -> void:
	var from := _frame
	var scene: Dictionary = _scenes[take]
	var fleeing := take == "flight"
	_ear = Transform3D(Basis(), Vector3(0.0, 2.0, 0.0))
	for n in mini(roundi(seconds * FPS), scene["places"].size()):
		var orders: Array[Dictionary] = []
		var bodies := {}
		for i: int in scene["places"][n].size():
			var spot: Array = scene["places"][n][i]
			bodies[i] = Vector3(spot[0], 0.0, spot[1]) + shift
			orders.append(
				{
					"id": i,
					"group": take,
					"species": scene["number"],
					"seed": 1000 + i,
					"posture": HerdVoices.FLEE if fleeing else HerdVoices.WALK,
					"at": Vector2i.ZERO
				}
			)
		_voices.follow(DELTA, orders, bodies, _ear, 0.0)
		if cries.has(n):
			_voices._call(0.0, cries[n], (n * 7) % bodies.size())
		for contact: Array in scene["by"].get(n, []):
			var at := Vector3(contact[2], contact[3], contact[4]) + shift
			_contact(int(contact[1]), at, scene["mass"], contact[5], int(contact[6]))
		await _tick()
	_mark("show_" + take + "_" + _surface, from)


# --- Le joueur, avant et après ---


## Quatre cents pas du joueur dans le nœud de la rive, tirés d'une même graine : pour chacun, ce que
## joue chaque lecteur créé. Deux fichiers égaux, c'est le même son.
func _player() -> void:
	Buses.ensure()
	var world: Node = load("res://audio/ambience/world_ambience.tscn").instantiate()
	root.add_child(world)
	world.set_process(false)
	while not world.is_bank_ready():
		await process_frame
	seed(18)
	var draw := RandomNumberGenerator.new()
	draw.seed = 81
	var surfaces: Array[String] = [
		"herbe",
		"sable",
		"pierre",
		"roche",
		"galets",
		"boue",
		"neige",
		"vase",
		"eau",
		"mousse",
		"inconnu"
	]
	var lines: PackedStringArray = []
	var made := []
	world.child_entered_tree.connect(func(node: Node) -> void: made.append(node))
	var due := Time.get_ticks_msec() + 500
	for i in 400:
		# Au large (180 ms), puis serré (105 ms) : le frein de foule s'entend aussi.
		# À l'heure dite, à la milliseconde : les garde-fous du joueur lisent l'horloge.
		due += 105 if i % 100 >= 60 else 180
		await process_frame
		while Time.get_ticks_msec() < due:
			OS.delay_usec(200)
		made.clear()
		var surface: String = surfaces[draw.randi() % surfaces.size()]
		var mass := exp(draw.randf_range(log(0.04), log(2000.0)))
		world.set_snow_wetness(1.0 if i % 7 == 0 else 0.0)
		match i % 3:
			0:
				world.footstep(surface, mass)
			1:
				world.footstep(surface, mass, draw.randf_range(0.2, 1.5), 100 + i % 4)
			2:
				world.footstep(surface, mass, -1.0, -1, Vector3(i * 0.3, 0.0, 0.0))
		var played := made.map(
			func(player: AudioStreamPlayer) -> String:
				return (
					"%d %s %.6f %.6f"
					% [
						hash((player.stream as AudioStreamWAV).data),
						player.bus,
						player.volume_db,
						player.pitch_scale
					]
				)
		)
		# Un pas en retard sur l'horloge ne doit rien changer aux suivants : places rendues, tirage
		# repris à zéro.
		for player: AudioStreamPlayer in made.duplicate():
			player.finished.emit()
		world._last_step = i % 4
		seed(i)
		lines.append("%d %s %.3f | %s" % [i, surface, mass, " ; ".join(played)])
	var file := FileAccess.open(_options["out"], FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()
	print("STEPS-PLAYER: PASS %d steps -> %s" % [lines.size(), _options["out"]])
	quit()
