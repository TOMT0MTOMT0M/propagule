extends Node3D
## Le monde continu, premier lot : un corps qui court sur un sol nu, sans chargement ni bord
## (spec 020, ADR 0005). Lancé par `--world=open`, à part du jeu : sa sauvegarde est `SAVE`, et rien
## de la rive n'est modifié. Le corps, sa caméra et la lumière sont ceux de la rive.
##
## Arguments après `--` : `--seed=1`, `--at=<x>,<y>` (place, en mètres dans le monde),
## `--ribbon=run|shots|check|walk|lake|trunk` (pilotes de preuve : `ribbon_pilot.gd`,
## `ribbon_walk.gd`, `ribbon_lake.gd`, `ribbon_trunk.gd`),
## `--quality=0..3`, `--no-woods` (sans arbres, pour comparer), `--no-herds` (sans bêtes),
## `--night-sky=off` (sans le ciel de nuit, pour comparer), `--clear-view=off` (feuilles entières devant
## le corps, pour comparer), `--no-music` (sans partition, `docs/son/musique.md`),
## `--clouds=move` (les nuages avancent ; sans elle, la voûte fixe : `docs/systemes/nuages.md`),
## `--weather=sec|pluie|neige|crue` (un temps d'essai figé, la règle se tait), `--rain-now` (arriver vingt
## secondes avant l'averse), `--rain=off` (il ne pleut jamais, comme avant),
## `--debug` (menu F1, `docs/systemes/debug-monde-ouvert.md` ; sa sauvegarde est à part).
##
## Venu d'une lignée (`game/open_door.gd`), le monde lit sa vie dans un fichier à elle : corps,
## robe, graine et lieu viennent de là, et la vie s'y écrit. `--autoplay` y finit le parcours.
##
## Au sol, la règle de pente et d'élan mène le corps (`docs/systemes/pentes.md`) : `_tread`.

const Bindings := preload("res://ui/bindings.gd")
const Conductor := preload("res://audio/music/conductor.gd")
const Controls := preload("res://shore/controls.gd")
const Creature := preload("res://locomotion/creature.gd")
const DayLight := preload("res://world/open_light.gd")
const Den := preload("res://shore/den.gd")
const Looks := preload("res://creature/scripts/skin_presets.gd")
const OpenHerds := preload("res://world/open_herds.gd")
const HerdWarmth := preload("res://world/herd_warmth.gd")
const OpenLand := preload("res://world/open_land.gd")
const OpenLife := preload("res://world/open_life.gd")
const OpenNight := preload("res://world/open_night.gd")
const OpenSave := preload("res://world/open_save.gd")
const OpenMoves := preload("res://world/open_moves.gd")
const OpenPause := preload("res://world/open_pause.gd")
const OpenStrate := preload("res://world/open_strate.gd")
const Rebase := preload("res://world/rebase.gd")
const SaveFile := preload("res://game/save_file.gd")
const RibbonPilot := preload("res://world/ribbon_pilot.gd")
const RibbonWalk := preload("res://world/ribbon_walk.gd")
const OpenCamera := preload("res://world/open_camera.gd")
const OpenAir := preload("res://world/open_air.gd")
const OpenSea := preload("res://world/open_sea.gd")
const OpenSky := preload("res://weather/open_sky.gd")
const OpenClouds := preload("res://weather/open_clouds.gd")
const OpenRain := preload("res://weather/open_rain.gd")
const OpenSound := preload("res://audio/ambience/open_world_sound.gd")
const Shelter := preload("res://landscape/shelter.gd")
const Soil := preload("res://world/soil.gd")
const OpenLakes := preload("res://world/open_lakes.gd")
const WaterStir := preload("res://landscape/water_stir.gd")
const RibbonLake := preload("res://world/ribbon_lake.gd")
const OpenTrunks := preload("res://world/open_trunks.gd")
const RibbonTrunk := preload("res://world/ribbon_trunk.gd")
const UnderWater := preload("res://landscape/under_water.gd")
const OpenDive := preload("res://world/open_dive.gd")

const SAVE := "user://partie-monde.sav"
## 4 : le monde et les vies sont à part (`open_save.gd`).
const SAVE_VERSION := 4
## La planète des vies qui ne disent pas la leur : la clé `planet` est née avec la suivante.
const UNMARKED_PLANET := 7
const SAVE_EVERY := 45.0
## L'âge écrit dans la vie d'une lignée.
const AGE := "world"
## Ce qu'une naissance porte toujours (`game/open_door.gd`, `settle`).
## Options qui jouent à la place du joueur ; `quality` : un contrôle en petite fenêtre, sans personne
## devant (`scripts/world-check.sh`).
const PILOTED: Array[String] = [
	"ribbon", "autoplay", "shots", "life", "debug-shots", "debug-keys", "quality"
]
const LOST := "La partie n'a pas pu être gardée."
const BIRTH: Array[String] = ["seed", "site", "cell", "born", "body", "trame"]
const GAME := "res://scenes/game.tscn"
const PASSAGE := "res://game/trame_passage.gd"
## Durée jouée ici par le parcours automatique (s).
const TOUR := 12.0
## Pose du sol par image pendant le chargement, personne ne court encore (µs).
const LOAD_BUDGET := 10000
const STEP := OpenLand.OpenGround.STEP
## Au-delà, l'origine se rapproche du joueur. Bien plus d'un demi-pas : pas d'aller-retour.
const LEASH := 1024.0
## Le lieu où l'on naît sans `--at=` ni sauvegarde ; sa place change avec la graine.
const HOME := "meltwater_pool"
## Le corps de la rive sans voiles : aucun calcul de tissu ne garde de place à part.
const FAMILY := 1
const NOWHERE := Vector2(1.0e7, 1.0e7)
## Attente entre deux lectures du temps qu'il fait (s), et saut de l'horloge au-delà duquel il se pose d'un
## coup (ms) : au gîte, elle avance de quatre secondes d'une lecture à l'autre.
const WEATHER_EVERY := 0.5
const WEATHER_LEAP := 20_000
## Attente la plus longue du premier ciel, derrière le rideau (ms).
const WEATHER_WAIT := 3000
## `--rain-now` : on arrive tant de secondes avant l'averse.
const RAIN_LEAD := 20
## Temps le plus long passé fermé, à l'ouverture comme en voyage (s) ; au-delà, `_give_up`. C'est la
## limite de toutes ces attentes. L'ouverture prend 40 à 55 s sur la machine de Tom.
const PATIENCE := 300.0
## De même pour une seule des étapes courtes, celles d'après la pose du sol : quelques secondes chacune.
const STAGE_PATIENCE := 90.0
## Une étape du chargement qui dure plus (ms) se dit au journal (`_tell_slow_stage`).
const SLOW_STAGE := 30000

## Posé par le menu (`game/open_door.gd`) : `seed`, `site`, `fresh` (une vie neuve), `menu` (on y
## retourne par la pause), `record` (le fichier d'une lignée). Les arguments de la ligne de commande
## passent devant, sauf devant ce fichier.
static var launch := {}
## Ce qui passe devant la ligne de commande au prochain chargement (changement de graine du debug).
static var again := {}
## Pourquoi ce monde vient de rendre la place au menu : `busy`, `newer`, `spoiled`, `blind`, `late`
## ou `bodiless`.
## Le menu le dit, puis l'oublie (`game/life_cards.gd`).
static var refusal: StringName = &""
## La version de la planète (`PLANET_VERSION`), lue du pont à la première demande ; 0 avant.
static var planet_now := 0

var land: OpenLand
var player := Creature.new()
var options := {}
## Prêt à courir.
var is_open := false
## Ce que la Trame a donné au corps, avec les clés de `WildSim.open` (`senses`, `upkeep`,
## `temper`) ; vide sans lignée. `open_life.gd` le lit.
var build := {}
## Un menu est ouvert (`show_menu`). Ce n'est pas « le monde attend » : un pays partagé
## continuerait derrière.
var in_menu := false
## Le monde attend (`set_paused`) ; la musique baisse en le lisant.
var paused := false
## Un joueur est devant : quitter la fenêtre met en pause. Faux pour un parcours automatique ou une
## preuve (`--script`), dont la fenêtre perd la main dès qu'une autre s'ouvre.
var watched := false
## Recentrages faits, et durée du plus long (µs).
var moves := 0
var move_cost := 0

## Le pays de cette partie (`open_save.gd`), que les bêtes et la vie lisent ; nul sans pont.
var country: RefCounted
var _camera: OpenCamera
var _herds := OpenHerds.new()
var _sea := OpenSea.new()
var _lakes: OpenLakes
## L'eau que les corps remuent (`docs/systemes/eau-qui-reagit.md`) ; nul avec `--water-stir=off` :
## tout se voit et sonne comme avant.
var _stir: WaterStir
## L'eau devant l'œil, quand il est dessous (`docs/systemes/sous-l-eau.md`).
var _under := UnderWater.new()
## La vue aux yeux de la créature, et le passage de la surface.
var _dive := OpenDive.new()
## Ce qui arrête le corps et l'œil ; nul devant un pilote qui veut un terrain nu.
var _trunks: OpenTrunks
var _den := Den.new()
var _light: DayLight
## Les nuages qui avancent (`docs/systemes/nuages.md`) ; nul sans `--clouds=move` : la voûte fixe.
var _clouds: OpenClouds
## Survivre ici : la faim, la nuit, le gîte (`docs/systemes/vivre-dans-le-monde.md`).
var _life := OpenLife.new()
## Voler et plonger : les commandes, les leçons, les sons.
var _moves := OpenMoves.new(self)
## Ce qu'on entend (`docs/son/monde-ouvert.md`), et l'attente avant de redemander où l'on est (s).
var _sound: OpenSound
var _hear_left := 0.0
## La pluie qui tombe (`docs/systemes/pluie-du-monde-ouvert.md`) ; nul avec `--rain=off`.
var _rain: OpenRain
## Le temps que dit la règle, vide si elle se tait ; l'attente avant de le relire ; l'heure de la lecture.
var _weather := {}
var _weather_left := 0.0
var _weather_at := 0
## Sans vie ouverte, `--rain-now` avance l'heure lue de tant (ms) ; -1 : ce n'est pas demandé, ou pas fait.
var _weather_lead := -1
var _rain_now := false
var _pilot: RibbonPilot
var _seed := 1
## Le lieu de naissance : les bêtes et le gîte en dépendent.
var _site := HOME
var _since_save := 0.0
var _time := 0.0
## Le menu de debug ; nul sans `--debug`, et rien n'en est alors chargé.
var _debug: CanvasLayer
## Le menu de pause ; nul devant un pilote et tant que le monde n'est pas ouvert.
var _pause: OpenPause
var _save := SAVE
## La vie de la lignée ; vide pour la vie sans lignée et les pilotes.
var _record := {}
var _file: SaveFile
## Une autre vie est à cette place, ou une qui ne se relit pas : la copier avant d'écrire celle-ci.
var _crowded := false
## La planète d'où vient cette vie si ce n'est plus celle-ci ; 0 sinon.
var _moved := 0
## La vie d'ici est tenue ailleurs : ce monde ne prendra jamais sa place, même rendue.
var _shut := false
## Ce que `WildSim` avait écrit : une vie qui ne s'ouvre pas ne l'efface pas.
var _old_life := ""
var _kept := OpenSave.new()
## Propre à cette vie : une version d'avant ne l'écrit pas, et sa vie se distingue ainsi de `.bak`.
var _id := ""
## La croix de la fenêtre a été retenue une fois : la seconde part, gardé ou non.
var _warned := false
## La dernière écriture a raté.
var _unkept := false
## Temps passé fermé depuis le début de l'ouverture ou du voyage (s).
var _shut_for := 0.0
## Étape du chargement en cours, quand elle a commencé (ms), si elle est déjà dite au journal, et le
## temps qu'il lui reste avant `_give_up` (s).
var _stage := ""
var _stage_from := 0
var _is_stage_told := false
var _stage_left := INF


func _ready() -> void:
	Controls.ensure()
	Bindings.apply()
	get_tree().auto_accept_quit = false
	options = launch
	launch = {}
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	if not again.is_empty():
		options.erase("at")
		options.merge(again, true)
		again = {}
	var led := func(one: String) -> bool: return options.has(one)
	watched = get_tree().get_script() == null and not PILOTED.any(led)
	if options.has("ribbon"):
		var kind: GDScript = {"walk": RibbonWalk, "lake": RibbonLake, "trunk": RibbonTrunk}.get(
			options["ribbon"], RibbonPilot
		)
		_pilot = kind.new(self, options["ribbon"])
		add_child(_pilot)
	if options.has("debug"):
		_save = load("res://world/debug/debug_menu.gd").SAVE
	var saved := {}
	_file = plain(_save)
	if options.has("record"):
		_open_record(options["record"])
		if _record.is_empty():
			push_error("OPEN WORLD: no life to read in " + _save)
			refusal = _held() if _file.locked else &"spoiled"
			get_tree().change_scene_to_file.call_deferred(GAME)
			return
		saved = _record
		for key: String in ["seed", "site"]:
			options[key] = _record[key]
	elif _pilot == null:
		# Un invité n'écrit rien chez lui (`VisitorBook`) : il ne prend pas le verrou.
		var guest := options.has("join")
		_shut = not guest and (not _file.hold() or _file.is_busy())
		if not options.has("fresh"):
			saved = _ours(_file.read())
			_shut = _shut or _file.locked and not guest
		if _shut and (watched or options.has("menu")):
			_leave_busy()
			return
	_moved = int(saved.get("moved", 0))
	_seed = int(options.get("seed", saved.get("seed", 1)))
	if _record.is_empty() and _pilot == null:
		_know(saved)
	_site = str(options.get("site", saved.get("site", HOME)))
	_grow_player()
	if player.has_failed:
		# L'arbre se pose encore : au bout de l'image, comme `_leave_busy`.
		_give_up.call_deferred(&"bodiless")
		return
	land = OpenLand.new()
	land.world_seed = _seed
	add_child(land)
	var loader := BakeLoader.new()
	loader.timings_path = "user://cache/timings_open.json"
	add_child(loader)
	land.build_steps(loader)
	_enter("the land")
	await loader.run()
	loader.queue_free()
	if land.is_blind():
		print("OPEN WORLD: no compute device or no WorldGround, nothing to draw")
		if not _record.is_empty() or options.has("menu"):
			_leave_blind()
		return
	await _wake(saved)
	# Rendu au menu en route, faute de corps : plus rien à mettre en pause.
	if _pilot == null and is_open:
		_add_pause()


## Le corps de la lignée, avec sa robe ; sans lignée, celui d'essai.
func _grow_player() -> void:
	if not _record.is_empty():
		var cell := SaveFile.unpack(_record, "cell")
		var worn: Dictionary = _record["trame"].get("robe", {})
		var coat: Dictionary = load(PASSAGE).coat_of(cell, worn)
		if not player.grow(SaveFile.unpack(_record, "body"), coat):
			player.grow(CreatureBody.heir(cell), coat)
		return
	var look := Looks.walker(3 + FAMILY)
	for key: String in Looks.SIZES:
		if look["skin"].has(key):
			look["skin"][key] *= CreatureBody.heir_size(FAMILY)
	player.grow(CreatureBody.sample(3 + FAMILY), look)


## Retour au menu, qui le dit ; ouvert sans lui (`MONDE-OUVERT.cmd`), la carte vient seule, comme
## dans `_give_up`. Sans écran, personne ne la fermerait : le jeu se ferme, avec le code 1.
func _leave_busy() -> void:
	push_error("OPEN WORLD: another program holds " + _save)
	if options.has("menu"):
		refusal = _held()
		get_tree().change_scene_to_file.call_deferred(GAME)
	elif DisplayServer.get_name() == "headless":
		get_tree().quit(1)
	else:
		_refuse_alone(_held())


## Pourquoi ce fichier ne s'ouvre pas : il est tenu, ou d'une version plus récente du jeu.
func _held() -> StringName:
	return &"newer" if _file.newer else &"busy"


## Rien ne se dessinera. Sans écran, c'est la fin attendue d'un parcours ; sinon, retour au menu.
func _leave_blind() -> void:
	var expected := DisplayServer.get_name() == "headless" and ClassDB.class_exists("WorldGround")
	if options.has("autoplay") and expected:
		print("GAME: end of the tour")
		get_tree().quit()
		return
	push_error("OPEN WORLD: this machine cannot draw the open world")
	refusal = &"blind"
	get_tree().change_scene_to_file(GAME)


## Le corps naît sur un sol déjà là.
func _wake(saved: Dictionary) -> void:
	_enter("the relief")
	var ground := land.ground
	while not ground.source.call("is_ready"):
		await get_tree().process_frame
	var home: Vector2i = ground.source.call("home_mm", _site)
	land.plant(home)
	var at := Vector2(home) / 1000.0
	var heading := PI * 0.5
	# Un pont compilé avant la planète 8 ne connaît pas ce cap.
	if ground.source.has_method("home_heading"):
		heading = float(ground.source.call("home_heading", _site))
	_check_place(saved)
	if options.has("at"):
		var parts: PackedStringArray = options["at"].split(",")
		at = Vector2(float(parts[0]), float(parts[1]))
		heading = PI * 0.5
	elif saved.has("x_mm"):
		at = Vector2(float(saved["x_mm"]), float(saved["y_mm"])) / 1000.0
		heading = float(saved["heading"])
	if _pilot != null:
		if not options.has("at"):
			_pilot.find_line(ground.source)
			at = _pilot.start
		heading = atan2(_pilot.course.x, _pilot.course.y)
	land.anchor_at(Vector2i((at / STEP).round()))
	_lakes = OpenLakes.new(ground, [land._water, land._dome], land._cover)
	land.add_child(_lakes)
	var local := at - Vector2(ground.anchor) * STEP
	_open_country(saved)
	var born := CreatureBody.sample(3 + FAMILY)
	if not _record.is_empty():
		born = SaveFile.unpack(_record, "born")
	# Dès maintenant : les peaux poussent pendant que le sol se pose.
	var warmth := HerdWarmth.new()
	add_child(warmth)
	var at_mm := Vector2i((at * 1000.0).round())
	warmth.seek(player, ground.source, country, _site, born, _kept.species, local, at_mm)
	await _lay_around(local, heading)
	var leg: float = player.body.capabilities()["leg_length"]
	land.settle(leg, leg * 2.1)
	_enter("the skin of the player", STAGE_PATIENCE)
	while not player.is_grown():
		await get_tree().process_frame
	if player.has_failed:
		_give_up(&"bodiless")
		return
	_enter("two physics frames", STAGE_PATIENCE)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_den.place = NOWHERE
	_den.position = Vector3(NOWHERE.x, 0.0, NOWHERE.y)
	_camera = OpenCamera.new(land, _den)
	_camera.lakes = _lakes
	_sea.wear(land._water, land._dome)
	_sea.reach(land.ground)
	land.add_child(_sea)
	_sea.follow(local)
	if options.get("water-stir", "") != "off":
		_stir = WaterStir.new()
		_stir.level = _water_over
		add_child(_stir)
		_stir.splash.over_water()
		_lakes.wear(_stir)
		_sea.wear_stir(_stir)
	_under.setup(land, [land._water, _lakes._matter], _water_over, _water_kind)
	add_child(_under)
	_enter("the shaders under water", STAGE_PATIENCE)
	await _under.warm()
	_dive.setup(self)
	add_child(_dive)
	_camera.dive = _dive
	_enter("the shader of the dive", STAGE_PATIENCE)
	await _dive.warm()
	_enter("the shaders of the water", STAGE_PATIENCE)
	await _warm_waters()
	if options.get("rain", "") != "off":
		_rain = OpenRain.new()
		_rain.setup(land, _water_over)
		add_child(_rain)
		_enter("the shaders of the rain", STAGE_PATIENCE)
		await _rain.warm()
	add_child(player)
	_camera.fit(player)
	if saved.has("x_mm") and not options.has("at"):
		local = _moves.foothold(local)
	if land.woods != null and (_pilot == null or _pilot.solid):
		_trunks = OpenTrunks.new(land)
		add_child(_trunks)
		local = _trunks.free_place(player, local)
	player.setup(local, heading)
	_tread()
	land.trail.add_body(player)
	_camera.face(heading)
	_light = DayLight.new(land)
	_light.take_day()
	if options.get("night-sky", "") != "off":
		_light.sky = OpenSky.new(_seed, land._dome, _light)
		add_child(_light.sky)
	if OpenAir.wanted(options.get("country-air", "")):
		_light.country = OpenAir.new(land, ground.soil_maps.climate)
	ground.soil_maps.climate = PackedByteArray()
	if OpenClouds.wanted(options.get("clouds", "")):
		_clouds = OpenClouds.new(_seed, _light)
		_clouds.bind(land._dome)
		_clouds.bind(land._water)
	# Après `_on_weather`, qui rend au soleil sa pleine force : la lumière du jour repart de là.
	land.weather.changed.connect(func(_values: Dictionary) -> void: _light.take_day())
	if _rain != null:
		_rain.light = _light
	# Un tour à blanc : le premier recentrage n'aura pas à découvrir les propriétés.
	Rebase.new(Vector3.ZERO, Vector3.INF).apply(player)
	if _stir != null:
		_stir.add_body(player)
	_sound = OpenSound.new()
	_sound.water_heard = _stir != null
	add_child(_sound)
	_sound.setup(land.weather.sky, _seed)
	if _stir != null:
		_stir.touched.connect(_sound.water.touched)
	add_child(_moves)
	player.rig.footfall.connect(_on_step)
	add_child(_herds)
	if not _record.is_empty():
		var senses: Dictionary = player.body.capabilities().get("senses", {})
		build = load(PASSAGE).build_of(_record["trame"], senses)
		build["temper"] = int(_record.get("temper", 1))
	_herds.lakes = _lakes
	if _trunks != null:
		_trunks.lakes = _lakes
	_herds.stir = _stir
	_herds.trunks = _trunks
	_open_herds(born)
	_herds.steps.setup(_sound.ambience(), _ground_sound)
	add_child(_life)
	if _pilot == null:
		var same := int(saved.get("seed", _seed)) == _seed
		_old_life = str(saved.get("life", "")) if same else ""
		_enter("the plants around", STAGE_PATIENCE)
		await _life.open(self, home, _old_life)
		add_child(OpenStrate.new(self, _life))
		if not options.has("no-music"):
			add_child(Conductor.new(self, true))
	_rain_now = options.has("rain-now")
	_enter("the weather", STAGE_PATIENCE)
	await _meet_weather()
	if _clouds != null:
		_enter("the clouds", STAGE_PATIENCE)
		# L'heure et la course du soleil sont connues : la vie est ouverte.
		await _clouds.warm(_cloud_clock(), _cloud_eye())
	_enter("the first creature", STAGE_PATIENCE)
	await warmth.warm()
	warmth.queue_free()
	_enter("")
	is_open = true
	print("OPEN WORLD: open, top speed %.1f m/s" % player.motor.top_speed)
	if options.has("menu") and _pilot == null and not options.has("autoplay"):
		# Venu du jeu, comme sur la rive : la caméra tourne tout de suite.
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if not _record.is_empty() and options.has("autoplay"):
		_end_tour()
	if options.has("debug") and _pilot == null:
		_debug = load("res://world/debug/debug_menu.gd").new(self)
		add_child(_debug)


## Une place gardée qui n'est nulle part (`OpenSave.is_somewhere`) s'oublie, et se dit. Comme pour une
## vie d'une autre planète (`_moved`), ce qui tient au lieu repart à neuf, la règle ramène au gîte de
## naissance, réveillé et sec, et l'ancien fichier est copié avant la première écriture.
func _check_place(saved: Dictionary) -> void:
	var told := {}
	for key in OpenSave.PLACE:
		if saved.has(key):
			told[key] = saved[key]
	if told.is_empty() or OpenSave.is_somewhere(told):
		return
	push_warning("OPEN WORLD: no such place in %s, back to the birthplace: %s" % [_save, told])
	for key: String in told:
		saved.erase(key)
	_moved = planet()
	_crowded = true


## Pose tout le sol autour d'une place du repère de Godot, sans compter le temps.
func _lay_around(local: Vector2, heading: float) -> void:
	_enter("the ground around")
	var ground := land.ground
	land.walker.camera.position = Vector3(local.x, 0.0, local.y)
	var from := Time.get_ticks_msec()
	ground.budget = LOAD_BUDGET
	# Deux images au moins : c'est `follow` qui s'aperçoit que le corps est ailleurs.
	var tries := 0
	while tries < 2 or not ground.is_whole() or ground.slabs_ready(local) < 9:
		ground.follow(local, Vector2(sin(heading), cos(heading)), 0.0)
		tries += 1
		await get_tree().process_frame
	ground.budget = ground.BUDGET
	_lakes.follow(local)
	while not _lakes.is_settled(local):
		await get_tree().process_frame
		_lakes.follow(local)
	await _grow_around(local)
	var at := local + Vector2(ground.anchor) * STEP
	print("OPEN WORLD: ground around %s in %d ms" % [at, Time.get_ticks_msec() - from])


## Tous les arbres des morceaux posés, avant que le joueur ne voie.
func _grow_around(local: Vector2) -> void:
	if land.woods == null:
		return
	land.woods.whole = true
	while true:
		land.woods.follow(Vector3(local.x, 0.0, local.y))
		if land.woods.is_settled():
			break
		await get_tree().process_frame
	land.woods.whole = false


## La mer, la gerbe et les nappes remuées, compilées derrière le rideau du chargement.
func _warm_waters() -> void:
	if DisplayServer.get_name() == "headless":
		return
	# Le nœud reste : un shader libéré perd ce qu'il a compilé.
	var warmup := ShaderWarmup.new()
	add_child(warmup)
	_sea.warm(warmup)
	if _stir != null:
		_stir.warm(warmup)
		_lakes.warm(warmup)
	await warmup.run()


## La règle de pente mène le corps, sur les hauteurs de ce sol. À redire quand l'origine bouge.
func _tread() -> void:
	if _pilot == null or _pilot.ruled:
		player.body.walk_on(land.ground.source, land.ground.anchor)


## Repose le corps, immobile et reposé, à une place du monde (m), une fois son sol posé.
func travel(at: Vector2, heading: float) -> void:
	is_open = false
	_shut_for = 0.0
	_dive.reset()
	_under.clear()
	_sound.quiet()
	if _stir != null:
		_stir.clear()
	_moves.settle()
	var by: Vector2i = Vector2i((at / STEP).round()) - land.ground.anchor
	if by != Vector2i.ZERO:
		shift_origin(by)
	var local := at - Vector2(land.ground.anchor) * STEP
	await _lay_around(local, heading)
	for i in 2:
		await get_tree().physics_frame
	if _trunks != null:
		local = _trunks.free_place(player, local)
	player.move_to(local, heading)
	_camera.snap()
	_camera.face(heading)
	_life.settle()
	_read_weather(true)
	is_open = true
	# Plus tard dans l'image : qui se relève est encore mort ici, et la mort n'admet pas de pause.
	_heed_window.call_deferred()


## Debug : met à la place du joueur un corps déjà bâti (`is_grown`).
func swap_body(fresh: Creature) -> void:
	_dive.reset()
	var at := player.motor.position
	var heading := player.motor.heading
	var old := player
	land.trail.remove_body(old)
	remove_child(old)
	old.queue_free()
	player = fresh
	add_child(player)
	player.setup(at, heading)
	_tread()
	var leg: float = player.body.capabilities()["leg_length"]
	land.settle(leg, leg * 2.1)
	_camera.fit(player)
	_camera.snap()
	land.trail.add_body(player)
	if _stir != null:
		_stir.remove_body(old)
		_stir.add_body(player)
	player.rig.footfall.connect(_on_step)
	_herds._hero = player
	_life.wear(player)
	_moves.settle()


# --- La pause ---


## Derrière le rideau : bâtir ces menus prend du temps.
func _add_pause() -> void:
	_pause = OpenPause.new(self)
	add_child(_pause)
	for child in get_children():
		if child is Conductor:
			# La musique baisse sans se couper.
			child.process_mode = PROCESS_MODE_ALWAYS
	_heed_window()


## La main est partie ailleurs pendant l'attente ou un voyage, quand rien ne l'écoutait : la pause.
func _heed_window() -> void:
	if watched and _pause != null and can_pause() and _is_left():
		_pause.show_pause()


func _is_left() -> bool:
	return not get_window().has_focus()


## Le menu peut s'ouvrir : ni pendant un voyage, ni sous le menu de debug, qu'Échap ferme d'abord.
func can_show_menu() -> bool:
	return is_open and (_debug == null or not _debug.is_menu_open())


## Le monde peut s'arrêter. La mort, elle, suit son cours derrière le menu.
func can_pause() -> bool:
	return can_show_menu() and _moves.can_act()


## Une commande que le menu a rendue muette, ou un menu ouvert : la mort n'écoute pas.
func hears(action: String) -> bool:
	return not in_menu and (_pause == null or not _pause.is_mute(action))


## Arrête ou relance l'arbre entier : heure, besoins, bêtes, corps, sons, compteur de sauvegarde.
## Le sol solide reste en place et tout compte en temps de jeu : rien ne se rattrape.
func set_paused(on: bool) -> void:
	paused = on
	get_tree().paused = on


## Un menu s'ouvre ou se ferme devant ce joueur, que le monde attende ou non : sa souris, son
## affichage. L'ouvrir garde la vie.
func show_menu(on: bool) -> void:
	in_menu = on
	_life._layer.visible = not on
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED
	if not on:
		return
	if not write_now():
		# Dit dans le menu, puis à la reprise, sans attendre la fin du message d'avant.
		_life._told_until = 0.0
		_pause.tell(LOST)


## Écrit la partie à la demande du joueur ; faux si elle n'a pas pu l'être.
func write_now() -> bool:
	var kept := _write()
	if kept:
		_since_save = 0.0
	return kept


func _exit_tree() -> void:
	get_tree().paused = false
	get_tree().auto_accept_quit = true
	# D'abord : la suite libère le corps, dont la sauvegarde lit la place.
	_write()
	if _den.get_parent() == null:
		_den.free()
	if not _life.is_inside_tree():
		_life.free()
	if _moves.get_parent() == null:
		_moves.free()
	if not _sea.is_inside_tree():
		_sea.free()
	if not _under.is_inside_tree():
		_under.free()
	if not _dive.is_inside_tree():
		_dive.free()
	if not player.is_inside_tree():
		player.free()
	if _herds.get_parent() == null:
		_herds.free()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _process(delta: float) -> void:
	if not is_open:
		_tell_slow_stage()
		_lose_patience(delta)
		return
	var step := minf(delta, 1.0 / 25.0)
	_time += step
	_recentre()
	if _debug != null and _debug.tools.flying():
		_dive.reset()
		_debug.tools.fly(step)
		if land.woods != null and land.woods.understory != null:
			land.woods.understory.clear_view(null, step)
		_look_under(step)
		_blow(Vector2.ZERO, delta)
		return
	_drive(step)
	_life.drive(step)
	_wade()
	if _pilot == null or _pilot.solid:
		_herds.part(step, _life.now, _trunks)
	if _trunks != null:
		_trunks.follow(player, step)
	_herds.step_aside(step)
	_moves.meet_ground(step)
	player.set_night(_light.night)
	_life.lunge(step)
	player.advance(step)
	_life.unlunge()
	if _trunks != null:
		_trunks.rest()
	if _debug != null:
		_debug.tools.hasten(step)
	_life.follow(step)
	_sound.danger(_life.danger())
	_moves.follow(step)
	_heed_weather(step)
	_light.day = _life.now.get("day", 1)
	if _light.country != null:
		_light.country.follow(Vector2(place_mm()) / 1000.0, step)
	_light.apply(_life.hour())
	_camera.follow(step, player, _life.is_denned(), false, _pilot != null, _time, 0.0)
	_life.jolt(land.walker.camera, step)
	_look_under(step)
	_blow(player.motor.forward() * player.motor.speed, delta)
	if land.woods != null:
		land.woods.follow(land.walker.camera.global_position)
		if land.woods.understory != null:
			# Aux yeux, aucun corps devant la vue : rien à écarter.
			var seen: Creature = null if _dive.hidden else player
			land.woods.understory.clear_view(seen, step)
	_herds.night = _light.night
	_herds.follow(step)
	_life.dine(step)
	OpenNight.hurry(self, step)
	if _stir != null:
		_stir.daylight = 1.0 - _light.night
		_stir.follow(player.motor.position, step)
		_sound.water.follow(step, land.walker.camera.global_transform, player)
	land.ground.follow(player.motor.position, player.motor.forward() * player.motor.speed, step)
	_listen(step)
	_sea.follow(player.motor.position)
	_lakes.follow(player.motor.position)
	_since_save += delta
	if _since_save > SAVE_EVERY:
		_since_save = 0.0
		_write()


## Une étape du chargement commence, `limit` secondes au plus ; sans nom : c'est fini.
func _enter(stage: String, limit := INF) -> void:
	_stage = stage
	_stage_from = Time.get_ticks_msec()
	_is_stage_told = false
	_stage_left = limit


## Au journal, une fois par étape : laquelle traîne, et si la fenêtre pouvait dessiner. Aucune ligne
## dans un monde fermé depuis plus longtemps : le fil principal est arrêté, ou le jeu a été coupé.
func _tell_slow_stage() -> void:
	var is_slow := Time.get_ticks_msec() - _stage_from >= SLOW_STAGE
	if _stage.is_empty() or _is_stage_told or not is_slow:
		return
	var drawn := DisplayServer.get_name() != "headless" and DisplayServer.window_can_draw()
	print("OPEN WORLD: still waiting for %s, the window can draw: %s" % [_stage, drawn])
	_is_stage_told = true


## Un monde fermé compte son temps ici, et non dans chaque attente : aucune n'échappe à la limite,
## même celle d'une fonction arrêtée par une erreur. Une image très longue compte peu (le moteur
## borne `delta`), une fenêtre réduite pas du tout, alors que le chargement y avance (mesuré le
## 01/01/2027) : resté bloqué là, il n'atteint pas la limite avant qu'elle se rouvre.
func _lose_patience(delta: float) -> void:
	var is_seen := DisplayServer.get_name() == "headless" or DisplayServer.window_can_draw()
	if _pilot != null or not is_seen:
		return
	_shut_for += delta
	_stage_left -= delta
	if _shut_for > PATIENCE or _stage_left < 0.0:
		_give_up(&"blind" if land != null and land.is_blind() else &"late")


## Rend la place au menu, qui dit pourquoi. Fermé, le monde n'écrit rien : la partie reste telle
## qu'elle était, et pendant le voyage du relèvement c'est la mort, d'où l'on peut se relever encore.
func _give_up(why: StringName) -> void:
	var told := [why, _stage, _shut_for]
	push_error('OPEN WORLD: giving up, %s, at "%s", closed for %d s' % told)
	set_process(false)
	if options.has("menu") or not _record.is_empty():
		refusal = why
		get_tree().change_scene_to_file(GAME)
		return
	_refuse_alone(why)


## Venu de `--world=open` : le jeu rouvrirait ce monde aussitôt, sans fin. La carte vient seule, à
## la fin de l'image : pendant `_ready`, l'arbre se pose encore et ne la prendrait pas.
func _refuse_alone(why: StringName) -> void:
	set_process(false)
	load("res://game/life_cards.gd").refused_alone.call_deferred(get_tree(), why)
	queue_free()


## La règle dit-elle le temps ici ? Pas sous un temps d'essai, ni devant un pont d'avant.
func _has_weather() -> bool:
	return _rain != null and not options.has("weather") and land.ground.source.has_method("weather")


## Le temps du premier regard : posé d'un coup, avant que l'image se montre. Le ciel de la règle peut être
## prêt un peu après le sol : on l'attend, `WEATHER_WAIT` au plus ; plus tard, il se posera à sa première lecture.
func _meet_weather() -> void:
	var from := Time.get_ticks_msec()
	_read_weather(true)
	if not _has_weather():
		return
	while _weather.is_empty() and Time.get_ticks_msec() - from < WEATHER_WAIT:
		await (Engine.get_main_loop() as SceneTree).process_frame
		_read_weather(true)


## Une image du temps qu'il fait, avant la lumière. Lu deux fois par seconde, lissé à chaque image.
func _heed_weather(delta: float) -> void:
	_weather_left -= delta
	if _weather_left <= 0.0:
		_read_weather(false)
	if _has_weather() and not _weather.is_empty():
		land.weather.follow(_weather, delta)


## `at_once` : une arrivée. Une horloge qui recule (une mort) ou qui saute en est une aussi.
func _read_weather(at_once: bool) -> void:
	_weather_left = WEATHER_EVERY
	# D'abord : le toit vaut aussi pour un temps d'essai.
	_cover_den()
	if not _has_weather():
		return
	var now := _cloud_clock()
	var told := _told_weather(now)
	if told.is_empty():
		return
	var gone := now - _weather_at
	if at_once or _weather.is_empty() or gone < 0 or gone > WEATHER_LEAP:
		land.weather.follow(told, INF)
	_weather_at = now
	_weather = told


## La vie dit le temps de son heure, trêve du premier matin comprise ; sans elle (un pilote), le monde le
## dit pour l'heure que la lumière affiche. Vide tant que la carte n'est pas prête.
func _told_weather(now: int) -> Dictionary:
	var place := place_mm()
	var life: RefCounted = _life._sim
	if life != null and life.has_method("weather"):
		var here: Dictionary = life.call("weather", place)
		if not _rain_now or here.is_empty():
			return here
		_rain_now = false
		if here["rain"] > 0.0:
			return here
		life.call("weather_ahead", _lead_to(life.call("next_rain", place)))
		return life.call("weather", place)
	var source: Object = land.ground.source
	var at := _day_clock(now)
	if _rain_now:
		var here: Dictionary = source.call("weather", place, at.x, at.y)
		if here.is_empty():
			return here
		_rain_now = false
		_weather_lead = 0
		if here["rain"] <= 0.0:
			_weather_lead = _lead_to(source.call("next_rain", place, at.x, at.y)) * 1000
	if _weather_lead >= 0:
		# L'heure des pilotes est figée : l'averse avance avec le temps qui passe.
		at = _day_clock(now + _weather_lead + int(_time * 1000.0))
	return source.call("weather", place, at.x, at.y)


## Le jour et l'horloge de la règle (30 pas par seconde) à cette heure du monde (ms).
static func _day_clock(at_ms: int) -> Vector2i:
	return Vector2i(at_ms / OpenClouds.DAY_MS + 1, at_ms % OpenClouds.DAY_MS * 30 / 1000)


## `next_rain` ne compte pas l'averse en cours, et rend -1 s'il n'y en a pas avant deux jours. Une seule fois
## par partie : il coûte 1,9 ms (26 en debug).
func _lead_to(wait: int) -> int:
	print("OPEN WORLD: next rain in %d s" % wait)
	return maxi(wait - RAIN_LEAD, 0)


## Le sol reste sec sous le toit du gîte, et rien n'y tombe. À redire quand l'origine bouge.
func _cover_den() -> void:
	if _rain == null:
		return
	var at := _den.global_position if _den.is_inside_tree() else Vector3.ZERO
	var roof := Vector4(at.x, at.z, Shelter.COVER, at.y + float(Shelter.ROOF["roots"]))
	_rain.cover(roof if _den.is_inside_tree() else Vector4.ZERO)


## Le son : où l'on est deux fois par seconde, le corps à chaque image. Sans `heard` dans le pont,
## les arbres, le vent et les pas sonnent quand même.
func _listen(delta: float) -> void:
	_hear_left -= delta
	if _hear_left <= 0.0:
		_hear_left = 0.5
		var source: Object = land.ground.source
		if source.has_method("heard") and source.call("is_ready"):
			var place := place_mm()
			_sound.hear(source.call("heard", place.x, place.y))
		if land.woods != null:
			var leaves: Vector3 = land.woods.densities(player.motor.position)
			_sound.trees(leaves.x, leaves.y, leaves.z)
	var foot: Dictionary = player.body.footing()
	var sliding: bool = foot.get("sliding", false)
	var at := player.motor.position
	var under := Vector3(at.x, 0.0, at.y)
	(
		_sound
		. follow(
			delta,
			_camera.yaw,
			{
				"speed": player.motor.speed,
				"sliding": sliding,
				"slide_speed": (foot.get("slide", Vector2.ZERO) as Vector2).length(),
				"matter": _matter(under) if sliding else &"herbe",
				"mass": player.motor.mass,
				"night": _light.night,
			}
		)
	)


## Ce qu'on foule : l'eau, la neige, la cendre et la boue de pluie d'abord, puis le sol qui domine.
func _matter(at: Vector3) -> StringName:
	# Un sol sec rend `-INF`.
	if _stir != null and _water_over(Vector2(at.x, at.z)) - land.ground.height(at.x, at.z) > 0.02:
		return &"eau"
	var found: StringName = land.trail.matter_at(at)
	if found in [&"eau", &"neige", &"cendre"]:
		return found
	var under := Soil.step_sound(land.ground.soil.kind_at(Vector2(at.x, at.z)))
	return &"boue" if found == &"boue" and under == &"herbe" else under


## Chaque patte qui se pose.
func _on_step(at: Vector3, _normal: Vector3, _yaw: float, _radius: float) -> void:
	if is_open:
		_sound.step(_matter(at), player.motor.mass, -1.0, -1, at)


## La famille de sol d'un pas à cette place, pour les bêtes comme pour le joueur.
func _ground_sound(at: Vector3) -> String:
	return _sound.surface_of(_matter(at))


## L'eau sous le corps : il patauge, puis nage, comme sur la rive.
func _wade() -> void:
	var at := player.motor.position
	var level := maxf(land.water_level(at.y), _lakes.level_at(at))
	var deep := maxf(level - land.ground.height(at.x, at.y), 0.0)
	player.body.set_water(0.0 if player.motor.air == Creature.Motor.Air.FLIGHT else deep)
	player.water_level = level if deep > 0.02 else -INF
	player.bed_level = land.ground.height(at.x, at.y)


## L'eau devant l'œil : après la lumière et la caméra, dans la même image.
func _look_under(delta: float) -> void:
	var camera: Camera3D = land.walker.camera
	_under.follow(camera, player.global_position, delta, _light.night)
	_dive.paint(_light.night)
	if not _under.under:
		return
	var balls := PackedVector4Array([Vector4.ZERO])
	var panels := PackedVector3Array([Vector3.ZERO])
	if player.visible and not _dive.hidden and not player.rig.pose.is_empty():
		balls.clear()
		panels.clear()
		_lakes._stand_panel(player, camera.global_position, balls, panels)
	_under.show_body(balls[0], panels[0])


## Le niveau de l'eau à cette place, mer ou lac ; `-INF` là où le sol est au-dessus.
func _water_over(at: Vector2) -> float:
	var level := maxf(land.water_level(at.y), _lakes.level_at(at))
	return level if level > land.ground.height(at.x, at.y) else -INF


## La mer, un lac, ou une vasque : de l'eau douce hors de l'étendue de tout lac.
func _water_kind(at: Vector2) -> int:
	if _lakes.level_at(at) <= land.water_level(at.y):
		return UnderWater.Water.SEA
	for lake in _lakes.lakes:
		if lake.node != null and _lakes._gap(lake, at) <= 0.0:
			return UnderWater.Water.LAKE
	return UnderWater.Water.POOL


## Les nuages, après la lumière et la caméra, avant les lacs qui en recopient les réglages. `delta` entier :
## leur calcul se partage sur le temps qui passe vraiment.
func _blow(speed: Vector2, delta: float) -> void:
	if _clouds != null:
		_clouds.follow(_cloud_clock(), _cloud_eye(), speed, delta)


func _cloud_clock() -> int:
	return OpenClouds.clock_ms(_life.now.get("day", 1), _life.hour())


## L'œil, en mètres du monde.
func _cloud_eye() -> Vector2:
	var eye: Vector3 = land.walker.camera.global_position
	return Vector2(eye.x, eye.z) + Vector2(land.ground.anchor) * STEP


## Place du corps dans le monde, en millimètres entiers ; x croît sans fin vers l'est.
func place_mm() -> Vector2i:
	var at := player.motor.position
	var anchor: Vector2i = land.ground.anchor
	return anchor * int(STEP) * 1000 + Vector2i((at * 1000.0).round())


## Rapproche l'origine d'un nombre entier de pas, avant tout calcul de cette image.
func _recentre() -> void:
	var at := player.motor.position
	if maxf(absf(at.x), absf(at.y)) < LEASH:
		return
	var from := Time.get_ticks_usec()
	var by := Vector2i((at / STEP).round())
	shift_origin(by)
	moves += 1
	move_cost = maxi(move_cost, Time.get_ticks_usec() - from)


## Le même décalage pour tout ce qui a une place : le corps, sa caméra, le décor.
func shift_origin(by: Vector2i) -> void:
	var shift := Vector3(by.x, 0.0, by.y) * STEP
	var moved: Rebase = Rebase.carry(player, shift)
	moved.apply(_camera)
	_sound.moved(shift)
	if _stir != null:
		_stir.recentre(Vector2(shift.x, shift.z))
	land.recentre(by, moved)
	_herds.recentre(by)
	_lakes.place(player.motor.position)
	_life.recentre()
	if _rain != null:
		_rain.recentre(Vector2(shift.x, shift.z))
		_cover_den()
	if _trunks != null:
		_trunks.recentre()
	_tread()


func _drive(delta: float) -> void:
	if _pilot != null:
		_pilot.drive(delta)
		return
	var stick := Controls.stick("swim_left", "swim_right", "swim_up", "swim_down", "dead_move", 1.2)
	# Lâché, le corps court sur son élan ; se tapir le freine.
	var push := _moves.steer(stick, _camera.yaw)
	_camera.look_pad(delta)
	var able := player.motor
	var pace := lerpf(able.walk_speed, able.cruise_speed, 0.5)
	if Input.is_action_pressed("creature_run"):
		pace = able.top_speed
	player.wish = push.limit_length(1.0)
	player.wish_speed = pace * push.length()


func _unhandled_input(event: InputEvent) -> void:
	# Pendant la mort, le menu n'arrête pas le monde : la souris est au menu quand même.
	if in_menu:
		return
	if not is_open or _pilot != null or (_debug != null and _debug.is_menu_open()):
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_camera.look_mouse(event.relative)
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_camera.zoom(0.9)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_camera.zoom(1.1)
	elif event.is_action_pressed("creature_jump") and _moves.can_act():
		player.jump()


# --- Sauvegarde ---


## La vie gardée ; vide s'il n'y en a pas, ou si elle vient d'une version qu'on ne lit plus.
static func kept(path := SAVE) -> Dictionary:
	return _ours(plain(path).read())


static func _ours(read: Dictionary) -> Dictionary:
	var found := OpenSave.joined(read)
	var ours := found.has("seed") and int(found.get("version", 0)) == SAVE_VERSION
	return _on_this_planet(found) if ours else {}


static func planet() -> int:
	if planet_now == 0:
		var there := ClassDB.class_exists("PlanetMap")
		var map: RefCounted = ClassDB.instantiate("PlanetMap") if there else null
		planet_now = int(map.call("version")) if map != null else UNMARKED_PLANET
	return planet_now


## Une place d'une autre planète peut être au fond d'un lac : elle s'oublie, et `moved` dit de
## laquelle la vie vient (la règle oublie alors le gîte de la vie, et le pays ses plantes). Sans
## place, on reprend au lieu de naissance.
static func _on_this_planet(found: Dictionary) -> Dictionary:
	var before := int(found.get("planet", UNMARKED_PLANET))
	return found if before == planet() else OpenSave.moved(found, before)


## Le fichier d'une lignée : même forme qu'une partie, avec sa somme et sa copie d'avant.
static func book(path: String) -> SaveFile:
	var file := SaveFile.new(path, [AGE] as Array[String])
	file.version = SAVE_VERSION
	return file


## Celui de la vie sans lignée : la même forme ; il lit encore le JSON seul d'une version d'avant.
static func plain(path: String) -> SaveFile:
	var file := SaveFile.new(path)
	file.bare = true
	file.version = SAVE_VERSION
	return file


## La vie d'une lignée. D'une autre version, il en reste la naissance et les espèces, qui ont leur
## propre version : elle reprend au premier jour, à son lieu, avec son corps. Vide si elle ne se
## lit plus.
static func lineage_life(path: String) -> Dictionary:
	var found := OpenSave.joined(book(path).read())
	if not found.has_all(BIRTH):
		return {}
	if int(found.get("version", 0)) != SAVE_VERSION:
		OpenSave.reborn(found)
	return _on_this_planet(found)


## La vie d'une lignée, dans son fichier, tenue tant que ce monde est ouvert ; vide si un autre jeu
## la tient. Ce qui vient d'une autre version ou d'une autre planète sera copié avant la première
## écriture.
func _open_record(path: String) -> void:
	_save = path
	_file = book(path)
	if not _file.hold():
		_record = {}
		return
	_crowded = int(_file.read().get("version", SAVE_VERSION)) != SAVE_VERSION
	_record = lineage_life(path)
	_crowded = _crowded or _record.has("moved")


## Quelle vie sans lignée est-ce ? Le fichier, ou une copie d'avant, peut en porter une autre.
func _know(saved: Dictionary) -> void:
	_id = str(saved.get("id", ""))
	if _id.is_empty() or int(saved.get("seed", _seed)) != _seed:
		_id = "%d-%d" % [int(Time.get_unix_time_from_system()), randi()]
	_crowded = saved.has("moved")
	if not options.has("debug"):
		_crowded = _crowded or str(saved.get("id", "")) != _id
		for end: String in [SaveFile.COPY, SaveFile.OLD_COPY]:
			var spare := plain(_save + end).read()
			_crowded = _crowded or (not spare.is_empty() and str(spare.get("id", "")) != _id)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _may_leave():
		get_tree().quit()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_open:
		# Alt+Tab : la pause, ou au moins la souris, qu'un clic dans la fenêtre reprend.
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if watched and _pause != null and can_pause():
			_pause.show_pause()


## Avant de rendre la place au menu : la vie s'écrit. Si elle ne peut pas, on reste et le menu le
## dit, sauf si le bouton pressé annonçait un départ sans garder (`anyway`).
func _may_leave(anyway := false) -> bool:
	if _write() or anyway or _warned:
		return true
	_warned = true
	if in_menu:
		_pause.tell(LOST)
	elif _pause != null and can_show_menu():
		_pause.show_pause()
	return false


## Faux si la vie n'a pas pu être écrite ; celle d'avant est alors toujours là.
func _write() -> bool:
	# Le menu de debug change tout : il n'écrit pas dans la vie d'une lignée.
	if not is_open or _pilot != null or (_debug != null and not _record.is_empty()):
		return true
	var at := place_mm()
	var life := _life.saved()
	var told := _marked(life, {"x_mm": at.x, "y_mm": at.y, "heading": player.motor.heading})
	(
		told
		. merge(
			{
				"version": SAVE_VERSION,
				"seed": _record.get("seed", _seed),
				"site": _site,
				"life": _old_life if life.is_empty() else life,
			},
			true
		)
	)
	if _record.is_empty():
		told["id"] = _id
	return _keep(_kept.told(told, not life.is_empty(), _herds.kept()))


## Ce qu'une partie d'une autre graine garde n'est pas à celle-ci.
func _open_country(saved: Dictionary) -> void:
	var own := _pilot == null and int(saved.get("seed", _seed)) == _seed
	if not _kept.open(saved if own else {}, _seed, _moved > 0):
		spare_spoiled("country", "a new one begins on day %d" % _kept.day)
	country = _kept.country


## Les bêtes de cette partie, à l'allure que sa vie a choisie ; Vive sans lignée. Après `build` et
## `_open_country`.
func _open_herds(born: PackedByteArray) -> void:
	_herds.temper = build.get("temper", 1)
	_herds.open(land, player, country, _seed, _site, born, _kept.species)
	_heed_species()


## Ce que les troupeaux n'ont pas su relire se garde à côté avant d'être remplacé, et se dit.
func _heed_species() -> void:
	match _herds.recalled():
		OpenHerds.DAMAGED:
			spare_spoiled("species", "drawn again from the seed")
		OpenHerds.WORN:
			spare_spoiled("sheets of species %s" % [_herds.worn()], "drawn again from the seed")
		OpenHerds.NEWER:
			push_warning("OPEN WORLD: species of a newer game, left untouched; none is kept today")


## Copie la partie, dont un morceau ne se lit plus, et ses copies, avant d'écrire. Copie ratée :
## rien ne s'écrit tant qu'aucune ne réussit (`_keep`).
func spare_spoiled(what: String, then: String) -> void:
	var safe := (
		_file.put_aside(OpenLife.SPOILED) and _file.put_aside(OpenLife.SPOILED, SaveFile.COPY)
	)
	_crowded = _crowded or not safe
	var told := "kept in %s%s" % [_save, OpenLife.SPOILED] if safe else "no copy yet"
	push_warning("OPEN WORLD: unreadable %s, %s, %s" % [what, told, then])


## Ce que la vie d'une lignée emporte à chaque écriture, la planète et la place. Si la règle ne
## s'est pas ouverte (`life` vide), ses places n'ont pas été oubliées : la planète d'avant reste
## écrite, sans la place, qui est de celle-ci.
func _marked(life: String, place: Dictionary) -> Dictionary:
	var told := _record.duplicate()
	told.erase("moved")
	var closed := life.is_empty() and _moved > 0
	told["planet"] = _moved if closed else planet()
	if not closed:
		told.merge(place, true)
	return told


func _keep(told: Dictionary) -> bool:
	var clear := (
		not _crowded or (_file.put_aside() and _file.put_aside(SaveFile.ASIDE, SaveFile.COPY))
	)
	if _shut or not clear or not _file.write(OpenSave.parted(told)):
		push_error("OPEN WORLD: cannot write " + _save)
		_life._say_words(LOST)
		_unkept = true
		return false
	if _unkept:
		# Ce n'est plus vrai : la phrase ne se lit pas à la reprise.
		_life._queue.erase(LOST)
		_life._told_until = 0.0
	_unkept = false
	_crowded = false
	_warned = false
	return true


## Fin du parcours automatique : quelques pas ; avec `--shots`, un portrait, puis la suite
## d'`open_tour.gd` (plongée, recentrage, nuit) ; enfin la ligne attendue.
func _end_tour() -> void:
	await get_tree().create_timer(TOUR * 0.4).timeout
	Input.action_press("swim_up")
	await get_tree().create_timer(TOUR * 0.4).timeout
	Input.action_release("swim_up")
	await get_tree().create_timer(TOUR * 0.2).timeout
	if options.has("shots"):
		var name_shot := "13-monde-%s.png" % options.get("trame", "garder")
		await load(PASSAGE).portrait(self, str(options["shots"]).path_join(name_shot))
		if not options.has("trame"):
			var more: Node = load("res://world/open_tour.gd").new(self, str(options["shots"]))
			add_child(more)
			await more.run()
	print("GAME: end of the tour")
	get_tree().quit()
