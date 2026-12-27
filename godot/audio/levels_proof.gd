extends SceneTree
## Enregistre le maître, sans affichage, dans les scènes de la spec 030 (cellule, goutte, corps) :
##   godot --headless --fixed-fps 60 --path godot -s res://audio/levels_proof.gd --
##     --out=<dossier> [--only=eau,vie] [--sites=brine,red_pit] [--seed=1]
## Une prise par situation : `<situation>.wav` et ses repères `<situation>.json` ([seconde, nom]),
## à lire par `levels_measure.py`. `--fixed-fps 60` est obligatoire : le jeu avance alors au pas du
## son enregistré, une machine chargée ralentit la prise sans la déformer, et la même graine
## rejoue la même chose. Les prises `musique-*` jouent la vraie partition dans la cellule et gardent
## à part la musique et l'eau (`<prise>.musique.wav`, `<prise>.eau.wav`) : leur écart se lit par
## `levels_measure.py --gap`.

const Buses := preload("res://audio/sound_buses.gd")
const Conductor := preload("res://audio/music/conductor.gd")
const Director := preload("res://audio/sound_director.gd")
const Soundtrack := preload("res://audio/ambience/opening_soundtrack.gd")
const BENCH := "res://creature/build/build_proof.tscn"
## Chargé à la demande : il lui faut le pont, dont les autres prises se passent.
const BREATH := "res://editor/trame_breath.gd"
## Fin de l'étape des os sur `t` (`body_build.gd`, `EDGES`).
const BONES_END := 0.299
## Constructions d'affilée : une étape ne dure qu'une seconde, chaque passage part d'un autre
## endroit de sa boucle. On mesure leur moyenne.
const BUILDS := 6
const FPS := 60
## Site des prises du film.
const HOME := &"white_lagoon"
## Profondeur de `game.gd`, avant celle du site.
const DEPTH := 0.25
const SETTLE := 6.0
const WATER_SECONDS := 24.0
const LIFE_SECONDS := 24.0
const TAKES: Array[String] = [
	"eau",
	"vie",
	"evenements",
	"poursuite",
	"goutte",
	"construction",
	"musique-calme",
	"musique-danger",
	"musique-mort",
	"musique-signatures",
]
## Une vie abrégée : [seconde, sorte de bouchée, série] ou [seconde, événement, force]. Les
## rencontres serrées (proie, frôlement et effort ; palier, puis division) sont celles du film.
const LIFE := [
	[1.0, 0, 1],
	[1.6, 0, 2],
	[2.1, 1, 3],
	[4.0, 3, 1],
	[6.0, 4, 1],
	[6.2, "effort", 1.0],
	[6.4, "graze", 1.0],
	[7.1, 4, 2],
	[9.0, "tier_up", 1.0],
	[11.3, "divide", 1.0],
	[11.3, "draft_offer", 1.0],
	[14.0, "draft_hover", 1.0],
	[14.7, "draft_hover", 1.0],
	[15.7, "draft_pick", 1.0],
	[17.5, 2, 1],
	[18.0, 2, 2],
	[20.0, "hit", 0.7],
]
## Chaque événement seul, sur l'eau, et sa force en jeu.
const EACH := {
	"eat_crumb": 1.0,
	"eat_fiber": 1.0,
	"eat_drop": 1.0,
	"eat_pearl": 1.0,
	"eat_prey": 1.0,
	"effort": 1.0,
	"graze": 1.0,
	"hit": 0.7,
	"shell_clap": 0.7,
	"place_organelle": 1.0,
	"divide": 1.0,
	"draft_offer": 1.0,
	"draft_pick": 1.0,
	"rebirth": 1.0,
	"tier_up": 1.0,
	"death": 1.0,
}
const EACH_GAP := 4.0
## Fin des creux de silence du palier et de la mort.
const LONG_GAP := 9.0

var _folder := "user://levels"
var _seed := 1
var _tape: Tape


## L'enregistreur : le jeu attend, à chaque image, que le son en soit au même point.
class Tape:
	extends RefCounted

	var marks: Array = []
	## Secondes de retard rattrapées en décalant l'horloge (chargements) ; 0 pour une prise saine.
	var slipped := 0.0
	var _record := AudioEffectRecord.new()
	var _clock := AudioEffectCapture.new()
	var _rate := AudioServer.get_mix_rate()
	var _heard := 0
	var _due := 0.0
	var _began := 0.0

	## Enregistreurs à part : nom -> [effet, bus lus, leur bus].
	var _taps := {}

	func _init() -> void:
		_clock.buffer_length = 4.0
		AudioServer.add_bus_effect(0, _record)
		AudioServer.add_bus_effect(0, _clock)

	## À appeler une fois par image.
	func pace() -> void:
		_due += _rate / FPS
		while _clock.get_pushed_frames() < _due:
			OS.delay_usec(400)
		_heard = _clock.get_pushed_frames()
		_clock.clear_buffer()
		var late := (_heard - _due) / _rate
		if late > 0.25:
			slipped += late
			_due = _heard

	## Garde à part ce que versent ces bus, volume compris. Un bus ne se déverse que dans un bus né
	## avant lui : celui-ci s'insère juste après `Game`. À appeler une fois les bus créés.
	func tap(name: String, buses: Array) -> void:
		if not _taps.has(name):
			AudioServer.add_bus(2)
			AudioServer.set_bus_name(2, "Tap_" + name)
			AudioServer.set_bus_send(2, Buses.GAME)
			var effect := AudioEffectRecord.new()
			AudioServer.add_bus_effect(2, effect)
			_taps[name] = effect
		for bus: StringName in buses:
			AudioServer.set_bus_send(AudioServer.get_bus_index(bus), "Tap_" + name)

	func start() -> void:
		marks = []
		slipped = 0.0
		_began = _due
		_record.set_recording_active(true)
		for name: String in _taps:
			_taps[name].set_recording_active(true)

	func mark(what: String) -> void:
		marks.append([snappedf((_due - _began) / _rate, 0.001), what])

	func stop(path: String) -> void:
		mark("end")
		_record.set_recording_active(false)
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		for name: String in _taps:
			_taps[name].set_recording_active(false)
			_taps[name].get_recording().save_to_wav("%s.%s.wav" % [path, name])
		var error := _record.get_recording().save_to_wav(path + ".wav")
		var file := FileAccess.open(path + ".json", FileAccess.WRITE)
		file.store_string(JSON.stringify(marks))
		print("LEVELS: %s %s, décalage %.2f s" % [error_string(error), path.get_file(), slipped])


func _initialize() -> void:
	_run.call_deferred()


func _process(_delta: float) -> bool:
	if _tape != null:
		_tape.pace()
	return false


func _run() -> void:
	var only := PackedStringArray()
	var sites := PackedStringArray()
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		match parts[0]:
			"out":
				_folder = parts[1]
			"only":
				only = parts[1].split(",")
			"sites":
				sites = parts[1].split(",")
			"seed":
				_seed = parts[1].to_int()
	if sites.is_empty():
		sites = PackedStringArray(Director.SITES.keys())
	Buses.ensure()
	_tape = Tape.new()
	for take in TAKES:
		if not only.is_empty() and take not in only:
			continue
		match take:
			"eau":
				for site in sites:
					await _water(site)
			"vie":
				await _life()
			"evenements":
				await _each()
			"poursuite":
				await _chase()
			"goutte":
				await _opening()
			"construction":
				var breath: GDScript = load(BREATH)
				var pace := [breath.BONES_SECONDS, breath.FLESH_SECONDS]
				await _build("construction", BUILDS, breath.FROM, pace)
				await _build("construction-lente", 1, 0.0, [6.0, 14.0])
			_:
				await _score(take)
	Director.shutdown()
	print("LEVELS: done")
	quit()


## Un directeur du jeu, graine posée, tenu comme `game.gd` le tient.
func _cell(host: Node, site: StringName) -> Node:
	var director := Director.new()
	director.set_depth(DEPTH)
	host.add_child(director)
	director.set_site(site)
	while not Director._bank.is_complete():
		await process_frame
	director._rng.seed = _seed
	seed(_seed)
	# Le jeu donne la réserve à chaque image : le pouls en dépend.
	var feed := func() -> void: director.set_energy(1.0)
	process_frame.connect(feed)
	director.tree_exiting.connect(func() -> void: process_frame.disconnect(feed))
	return director


func _open() -> Node:
	var host := Node.new()
	root.add_child(host)
	return host


func _close(host: Node, take: String) -> void:
	_tape.stop(_folder.path_join(take))
	host.queue_free()
	await _wait(1.0)


## Eau et pouls seuls : personne ne mange, rien ne menace.
func _water(site: StringName) -> void:
	var host := _open()
	await _cell(host, site)
	await _wait(SETTLE)
	_tape.start()
	await _wait(WATER_SECONDS)
	await _close(host, "eau-%s-g%d" % [site, _seed])


func _life() -> void:
	var host := _open()
	var director := await _cell(host, HOME)
	await _wait(SETTLE)
	_tape.start()
	var at := 0.0
	for step: Array in LIFE:
		await _wait(step[0] - at)
		at = step[0]
		if step[1] is int:
			_tape.mark("bite_%d" % step[1])
			director.play_bite(step[1], step[2])
		else:
			_tape.mark(step[1])
			director.play_event(step[1], step[2])
	await _wait(LIFE_SECONDS - at)
	await _close(host, "vie-g%d" % _seed)


func _each() -> void:
	var host := _open()
	var director := await _cell(host, HOME)
	await _wait(SETTLE)
	_tape.start()
	await _wait(2.0)
	for event: String in EACH:
		_tape.mark(event)
		director.play_event(event, EACH[event])
		await _wait(LONG_GAP if event in ["tier_up", "death"] else EACH_GAP)
	await _close(host, "evenements-g%d" % _seed)


## Calme, puis chasseur au contact : frôlements et chocs.
func _chase() -> void:
	var host := _open()
	var director := await _cell(host, HOME)
	await _wait(SETTLE)
	_tape.start()
	await _wait(4.0)
	director.set_danger(1.0)
	_tape.mark("danger")
	await _wait(3.0)
	for event: String in ["graze", "hit", "graze", "hit"]:
		_tape.mark(event)
		director.play_event(event, 0.7 if event == "hit" else 1.0)
		await _wait(2.5)
	await _close(host, "poursuite-g%d" % _seed)


## Ce que le chef d'orchestre lit du jeu, dans la cellule.
class CellScreen:
	extends RefCounted
	var screen := &"play"


class CellWorld:
	extends Node
	signal happened(event: Dictionary)
	var me := {"tier": 3}
	var danger := 0.0


class CellGame:
	extends Node
	var _ui := CellScreen.new()
	var _passage: CanvasItem
	var _shore: Node
	var _stage: Node
	var _world := CellWorld.new()
	var _sound: Node
	var _progress: Node


## La musique de la cellule sur son eau, l'une et l'autre gardées à part.
func _score(take: String) -> void:
	var host := _open()
	var director := await _cell(host, HOME)
	var game := CellGame.new()
	game._sound = director
	game.add_child(game._world)
	host.add_child(game)
	var conductor := Conductor.new(game)
	host.add_child(conductor)
	while not conductor._bank.is_complete():
		await process_frame
	_tape.tap("musique", [&"Score"])
	_tape.tap("eau", [Buses.AMBIENCE])
	var threat := 1.0 if take == "musique-danger" else 0.0
	game._world.danger = threat
	director.set_danger(threat)
	# Les signatures sonnent sur une partition muette : sans elle, on ne mesure qu'elles.
	if take == "musique-signatures":
		conductor._silent = INF
	await _wait(SETTLE)
	_tape.start()
	_tape.mark(take)
	match take:
		"musique-calme":
			await _wait(24.0)
		"musique-danger":
			for i in 16:
				_tape.mark("tension %.2f" % director._danger)
				await _wait(1.0)
		"musique-mort":
			game._world.happened.emit({"type": Conductor.DIED})
			await _wait(12.0)
		"musique-signatures":
			for name: String in ["sig_organelle", "sig_division", "sig_deposit"]:
				conductor._sing({"name": name})
				await _wait(3.5)
	await _close(host, "%s-g%d" % [take, _seed])


## La fin de l'ouverture au pas du jeu, la cellule dans la goutte, puis la partie sans ses portes.
func _opening() -> void:
	var host := _open()
	await _cell(host, HOME)
	var stage := Clock.new()
	stage.time = 36.0
	host.add_child(stage)
	var track := Soundtrack.new()
	stage.add_child(track)
	while not track._bank.is_complete():
		await process_frame
	await _wait(2.0)
	_tape.start()
	stage.running = true
	for moment: Array in [[46.4, "plunge"], [50.0, "cell"], [57.4, "over"]]:
		while stage.time < moment[0]:
			await process_frame
		_tape.mark(moment[1])
	stage.queue_free()
	await _wait(14.0)
	await _close(host, "goutte-g%d" % _seed)


class Clock:
	extends Node
	var time := 0.0
	var running := false

	func _process(delta: float) -> void:
		if running:
			time += delta


## La vraie construction du corps (banc `build_proof`), menée comme la Trame : les os, une pause,
## puis la chair. `lente` : le pas des prises du film, où les couches montent moins haut.
func _build(take: String, times: int, from: float, seconds: Array) -> void:
	var bench: Node = (load(BENCH) as PackedScene).instantiate()
	root.add_child(bench)
	bench.set_process(false)
	var sound: Node = bench.get("_sound")
	var build: Node = bench.get("_build")
	while not (sound.is_ready() and build.is_ready()):
		await process_frame
	seed(_seed)
	sound.get("_mix").rng.seed = _seed
	build.auto = false
	build.stage_started.connect(func(stage: StringName) -> void: _tape.mark(stage))
	_tape.start()
	for i in times:
		# Le saut au départ fait un bruit de geste : hors des étapes mesurées.
		build.seek(from)
		await _wait(1.5)
		_tape.mark("bones")
		await _grow(build, BONES_END, seconds[0])
		await _wait(2.0)
		await _grow(build, 1.0, seconds[1])
		await _wait(1.0)
	await _close(bench, "%s-g%d" % [take, _seed])


func _grow(build: Node, goal: float, seconds: float) -> void:
	build.duration = seconds / (goal - build.t)
	while build.t < goal - 0.0001:
		build.advance(1.0 / FPS)
		await process_frame


func _wait(seconds: float) -> void:
	for i in roundi(seconds * FPS):
		await process_frame
