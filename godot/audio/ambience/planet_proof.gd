extends SceneTree
## Preuves du son de la planète (spec 033). Puis `planet_measure.py`.
##   godot --headless --path godot -s res://audio/ambience/planet_proof.gd -- \
##     --mode=sites [--seed=1] --out=<x.json>     ce que la vraie planète donne à entendre à chacun
##                                                des lieux de naissance
##   godot --headless --fixed-fps 60 --path godot -s res://audio/ambience/planet_proof.gd -- \
##     --mode=<loin|pres|lieux> --out=<dossier> [--sources] [--places=<x.json>]
##                                                à pas fixe, plus vite que le temps réel : le nœud
##                                                décide, on note chaque bouffée image par image, et
##                                                la mesure refait le son
##   la même sans `--fixed-fps`, `--mode=<passages|extrait> --record`   le vrai mélange de Godot,
##                                                enregistré en temps réel : <mode>.wav
## `--draw=<n>` : la graine des tirages.

const Buses := preload("res://audio/sound_buses.gd")
const PlanetSound := preload("res://audio/ambience/planet_sound.gd")
const Opening := preload("res://audio/ambience/opening_soundtrack.gd")
const PlanetData := preload("res://satellite/planet_data.gd")

const HOME := 33370.0
const CLOSE := 11810.0
const LOWEST := 5650.0
## Lieux de rechange, sans `--places`.
const PLACES := {
	"mer": {"mer": 1.0, "herbe": 0.2},
	"glace": {"glace": 1.0},
	"sable": {"sable": 1.0},
	"aiguilles": {"aiguilles": 1.0},
	"feuilles": {"feuilles": 1.0},
	"dures": {"dures": 1.0},
	"herbe": {"herbe": 1.0},
	"roche": {"roche": 1.0},
	"lac": {"lac": 1.0},
}

var _options := {"mode": "loin", "out": "user://planete"}
var _sound: Node
var _marks: Array = []
var _clock := 0.0
var _high := HOME
var _place := {}
var _named := false
var _called := true
## Chaque bouffée : son, entrée (s), hauteur, départ (s), puis niveau (dB) image par image.
var _trace := {}
var _recorder: AudioEffectRecord


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	if _options["mode"] == "sites":
		await _sites()
		quit()
		return
	seed(int(_options.get("draw", "33")))
	Buses.ensure()
	DirAccess.make_dir_recursive_absolute(_options["out"])
	_sound = PlanetSound.new()
	root.add_child(_sound)
	await _warm()
	if _options.has("record"):
		_recorder = AudioEffectRecord.new()
		AudioServer.add_bus_effect(0, _recorder)
		_recorder.set_recording_active(true)
	match _options["mode"]:
		"loin":
			await _hold("loin", float(_options.get("seconds", "150")))
		"pres":
			_high = LOWEST
			_place = PLACES["mer"]
			await _hold("pres", float(_options.get("seconds", "60")))
		"lieux":
			_high = CLOSE
			_named = true
			var places := PLACES
			if _options.has("places"):
				places = JSON.parse_string(FileAccess.get_file_as_string(_options["places"]))
			for name: String in places:
				_place = places[name]
				await _hold("lieu_" + name, float(_options.get("seconds", "40")))
		"passages":
			await _passages()
		"extrait":
			await _extract()
	var stem := "%s/%s%s" % [_options["out"], _options["mode"], _options.get("tag", "")]
	if _recorder != null:
		_recorder.set_recording_active(false)
		_recorder.get_recording().save_to_wav(stem + ".wav")
	var file := FileAccess.open(stem + ".json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"marks": _marks, "gusts": _trace.values()}))
	file.close()
	print("PLANETSOUND: %d marks, %d gusts -> %s" % [_marks.size(), _trace.size(), stem])
	_sound.queue_free()
	await process_frame
	PlanetSound.Bank.shutdown()
	quit()


## Les sons de la banque d'abord : la preuve porte sur le nœud, pas sur le premier calcul.
func _warm() -> void:
	var names: Array[String] = [PlanetSound.HIGH_AIR, PlanetSound.LOW_AIR]
	for matter: String in PlanetSound.MATTERS:
		names.append_array(PlanetSound.MATTERS[matter][0])
	if _options["mode"] == "passages":
		names.append_array(Opening.LAYERS.keys())
	var bank := PlanetSound.Bank.new()
	bank.start(names)
	while not bank.is_complete():
		OS.delay_msec(20)
		await _step()
	var bytes := 0
	for name in names:
		var stream := bank.fetch(name)
		bytes += stream.data.size()
		if _options.has("sources"):
			stream.save_to_wav("%s/source-%s.wav" % [_options["out"], name])
	print("PLANETSOUND: %d sounds, %.1f MB if all are heard" % [names.size(), bytes / 1048576.0])
	_clock = 0.0


func _step() -> float:
	await process_frame
	var delta := root.get_process_delta_time()
	_clock += delta
	for gust in _sound._gusts:
		var id: int = gust.player.get_instance_id()
		if not _trace.has(id):
			_trace[id] = {
				"sound": gust.sound,
				"matter": gust.matter,
				"entry": gust.entry,
				"pitch": gust.player.pitch_scale,
				"at": _clock,
				"times": [],
				"db": []
			}
		_trace[id]["times"].append(snappedf(_clock, 0.0001))
		_trace[id]["db"].append(snappedf(gust.player.volume_db, 0.01))
	return delta


func _feed() -> void:
	if _called:
		_sound.follow(_high, _place, _named)


func _hold(name: String, seconds: float) -> void:
	var from := _clock
	var until := _clock + seconds
	var most := 0
	while _clock < until:
		_feed()
		await _step()
		most = maxi(most, _sound._gusts.size())
	_mark(name, from, most)


func _mark(name: String, from: float, most := 0) -> void:
	_marks.append({"name": name, "from": from, "to": _clock, "players": most})


func _travel(name: String, to: float, seconds: float) -> void:
	var from := _clock
	var start := _high
	var begun := _clock
	while _clock < begun + seconds:
		_high = start * pow(to / start, smoothstep(0.0, 1.0, (_clock - begun) / seconds))
		_feed()
		await _step()
	_mark(name, from)


## Ce que la règle 4 demande : l'entrée, d'un lieu à l'autre, la sortie, puis la bande son du film.
func _passages() -> void:
	_high = LOWEST
	_place = PLACES["mer"]
	_named = true
	await _hold("entree", 9.0)
	_place = PLACES["sable"]
	await _hold("vers_sable", 9.0)
	_place = PLACES["feuilles"]
	await _hold("vers_feuilles", 9.0)
	_called = false
	await _hold("sortie", 2.0)
	# Le film : son horloge part derrière le rideau. `time` est lue sur le parent.
	var film := Film.new()
	root.add_child(film)
	film.add_child(Opening.new())
	var from := _clock
	while film.time < 26.0:
		film.time += await _step()
	_mark("film", from)
	film.queue_free()


func _extract() -> void:
	var real := {}
	if _options.has("places"):
		real = JSON.parse_string(FileAccess.get_file_as_string(_options["places"]))
	await _hold("loin", 12.0)
	_place = PLACES["mer"]
	await _travel("approche", LOWEST, 8.0)
	_high = CLOSE
	_named = true
	for name: String in str(_options.get("three", "mer,glace,sable")).split(","):
		_place = real.get(name, PLACES.get(name, {}))
		await _hold("lieu_" + name, 11.0)
	_called = false
	await _hold("depart", 2.0)


## Lit la vraie planète d'une graine, comme l'écran la lit, et dit ce qu'on y entendrait.
func _sites() -> void:
	var data := PlanetData.new()
	if not data.open(int(_options.get("seed", "1"))):
		print("PLANETSOUND: no planet")
		return
	while not data.read_map():
		await process_frame
	# Sans carte graphique, la lecture s'arrête avant la nature du sol.
	if data.ground_kind.is_empty():
		data.ground_kind = data.map.call("overview", 2)
	var out := {}
	for home: Dictionary in data.map.call("birthplaces"):
		var at := Vector2(home["at"]) / 1000.0
		var place := PlanetSound.read_place(data, at, PlanetSound.RING_NAMED)
		out[str(home["id"])] = place
		print("SITE %-18s %s %s" % [home["id"], PlanetSound.strongest(place), place])
	var file := FileAccess.open(_options["out"], FileAccess.WRITE)
	file.store_string(JSON.stringify(out, " "))
	file.close()
	data.close()
	print("PLANETSOUND: %d sites" % out.size())


class Film:
	extends Node
	var time := 0.0
