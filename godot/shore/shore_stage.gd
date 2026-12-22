extends Node3D
## L'âge de la créature : la première nuit sur la rive (spec 008, version minimale). Le paysage,
## la météo, le corps et le son existent ailleurs ; ici on les fait vivre ensemble. Les règles
## sont dans `core_sim::shore` : on lui dit où sont les corps, elle répond, on montre.
##
## Arguments : `--autoplay` (pilote), `--haste` (abrège le jour), `--hour=N` (0 départ,
## 1 crépuscule, 2 nuit), `--prowl` (chasseuse tout près), `--sky=clear|rain|snow|storm|thunder|fog`.

signal opened
signal saved
signal ended(won: bool, title: String, lead: String, rows: Array)
signal counted(what: String)
signal spoke(words: String, danger: bool)
signal shot_wanted(title: String, wait: float)

const BroodView := preload("res://shore/brood_view.gd")
const Climate := preload("res://weather/climate.gd")
const Controls := preload("res://shore/controls.gd")
const Creature := preload("res://locomotion/creature.gd")
const DayLight := preload("res://shore/day_light.gd")
const Den := preload("res://shore/den.gd")
const FlightPilot := preload("res://shore/flight_pilot.gd")
const Hud := preload("res://shore/shore_hud.gd")
const Land := preload("res://shore/landscape_stage.gd")
const Lines := preload("res://shore/shore_lines.gd")
const Looks := preload("res://creature/scripts/skin_presets.gd")
const Pilot := preload("res://shore/shore_pilot.gd")
const Underwater := preload("res://shore/underwater.gd")
const AirFeel := preload("res://shore/air_feel.gd")
const NightSky := preload("res://shore/night_sky.gd")
const Snow := preload("res://snow/snow.gd")
const AMBIENCE := preload("res://audio/ambience/world_ambience.tscn")

## Noms du climat, dans l'ordre de `sites.gd`.
const CLIMATES := {
	&"low_streets": "rues_basses",
	&"meltwater_pool": "mare_de_fonte",
	&"red_pit": "fosse_rouge",
	&"chimneys": "cheminees",
	&"brine": "saumure",
	&"sunken_marsh": "marais_affaisse",
	&"white_lagoon": "lagon_blanc",
	&"iridescent_slick": "nappe_irisee",
	&"two_water_lake": "lac_deux_eaux",
}
## Tailles des corps, comme `samples.rs` : la peau suit.
## Échelle des motifs de peau, par plan de corps (éventail, dalle, échasses, chapelet), puis de la
## chasseuse : celles des corps dans `creature_mesh::families`.
const HEIR_SIZES: Array[float] = [1.0, 0.44, 0.42, 0.62]
const HUNTER_SIZE := 0.52
## Somme des tailles d'organites de la cellule de départ (`presets::player`), en 255es.
const CHOKE_EVERY := 2.0
const SUNRISE_SECONDS := 7.0
const STARTING := {"beater": 152.0, "retort": 94.0, "garner": 72.0, "ember": 54.0}
## Ordre des sortes d'organites (`OrganelleKind`).
const KINDS: Array[String] = ["beater", "retort", "garner", "ember"]
## Après un heurt contre un arbre, le même ne ralentit pas deux fois de suite.
const BUMP_AGAIN := 0.8
## Secondes sans toucher au regard avant que la vue se recale derrière un corps en vol.
const LOOK_HOLD := 1.2
const START_Z := 1.0
## L'heure du soleil aux quatre repères de la règle.
const SUN_HOURS: Array[float] = [15.0, 18.5, 20.0, 30.0]
## Été : la première nuit reste vivable partout.
const DAY := 195.0
## Le joueur reste ambre d'un âge à l'autre : la robe garde la teinte de la cellule.
const COAT := {
	"color_base": Color(0.47, 0.335, 0.115),
	"color_mark": Color(0.16, 0.095, 0.040),
	"color_belly": Color(0.74, 0.56, 0.32),
}
const AIM_SPEED := 2.6
const MOUSE_SPEED := 0.0028
const PRESS := 0.35
const LINE_SECONDS := 4.5
const SAVE_EVERY := 45.0
const CAUSES := [
	"La chasseuse t'a rattrapée. Elle avertit toujours avant de charger.",
	"La faim t'a prise. Les plantes mûres bordent toute la rive.",
	"La soif t'a prise. La rivière n'est jamais loin.",
	"Le froid t'a prise. Un gîte aurait gardé ta chaleur.",
	"À bout de souffle, tu as coulé.",
	"L'Affût t'a prise au bord de l'eau.",
	"L'Aplomb est tombé du ciel.",
	"La chute était trop haute pour ce corps.",
	"Le soleil t'a prise. L'ombre et l'eau rafraîchissent.",
	"La maladie t'a prise. Les pousses amères et le repos la soignent.",
]
## Taille des petits à côté de leur mère, et calque des corps de `shore_shine.gd`.
const YOUNG := 0.5
const BODIES := 1 << 10

## Partie à ouvrir ou à reprendre, et arguments du jeu : posés avant l'entrée dans l'arbre.
var state := {}
var options := {}
## Le guide parle ; coupé dans les options.
var talks := true

var land: Land
var den := Den.new()
var player := Creature.new()
var hunter := Creature.new()
## Dernier état rendu par la règle.
var now := {}

var _sim: RefCounted
var _place := {}
var _day := 1
var _light: DayLight
var _ambience: Node
var _hud := Hud.new()
var _pilot: Pilot
var _ready_to_play := false
var _start := Vector2.ZERO
var _lair := Vector2.ZERO
var _yaw := 0.0
var _pitch := -0.16
var _reach := 5.0
var _eye := Vector3.INF
var _trail := Vector3.INF
var _roll := 0.0
var _shake := 0.0
var _pad := false
var _wet := {}
var _plants := {}
var _air := {}
var _line_rank := 0
var _line_age := INF
var _line_times := {}
var _since_save := 0.0
## Part de vue de vol (0 au sol, 1 porté), part de vitesse, champ au repos.
var _soar := 0.0
var _rush := 0.0
var _fov := 0.0
var _looked := 99.0
var _span := 0.0
## Ce que le joueur a déjà fait en vol et dans l'eau, et la dernière leçon dite.
var _flapped := 0.0
var _glided := 0.0
var _stooped := false
var _dived := false
var _lesson := ""
var _water: Underwater
var _feel: AirFeel
var _bumped := 0.0
var _time := 0.0
## Prochain cri d'un corps qui se noie.
var _choke_at := 0.0
## Montée de l'aube après une nuit réussie, de 0 à 1.
var _sunrise := 0.0
var _finished := false
var _won := false
## La portée de cette nuit : ce que dit la règle, puis les corps, chacun sous un support réduit.
var _litter: Array = []
var _young: Array[Creature] = []
var _holders: Array[Node3D] = []
var _heir := -1
var _brooding := false
var _family := 0
var _genome := {}
var _was_up := false


func _ready() -> void:
	Controls.ensure()
	_day = int(state.get("day", 1))
	if options.has("flight"):
		_pilot = FlightPilot.new()
	elif options.has("autoplay"):
		_pilot = Pilot.new()
	# Les peaux poussent dans des fils pendant que le paysage se construit.
	var cell := Marshalls.base64_to_raw(str(state.get("cell", "")))
	var family := CreatureBody.heir_family(cell)
	if options.has("family"):
		family = clampi(int(options["family"]), 0, 3)
	var recipe := CreatureBody.heir(cell)
	# Un petit choisi à l'aube a remplacé le corps venu de la cellule.
	var bred := Marshalls.base64_to_raw(str(state.get("body", "")))
	if options.has("family"):
		recipe = CreatureBody.sample(3 + family)
	elif not bred.is_empty():
		recipe = bred
		family = clampi(int(state.get("family", family)), 0, 3)
	_family = family
	_genome = _genes(cell)
	if not player.grow(recipe, _coat()):
		player.grow(CreatureBody.heir(cell), _coat())
	var prey := _look(5, HUNTER_SIZE)
	prey["organs"] = "hunter"
	hunter.grow(CreatureBody.hunter(), prey)
	land = Land.new()
	add_child(land)
	while not land.is_built():
		await get_tree().process_frame
	var leg: float = player.body.capabilities()["leg_length"]
	land.settle(leg, leg * 2.1)
	_water = Underwater.new(self)
	add_child(_water)
	_feel = AirFeel.new(self)
	add_child(_feel)
	add_child(den)
	den.build(land)
	_set_weather()
	_light = DayLight.new(land)
	while not (player.is_grown() and hunter.is_grown()):
		await get_tree().process_frame
	# Les corps de collision n'existent pour les rayons qu'après un pas de physique.
	await get_tree().physics_frame
	await get_tree().physics_frame
	_begin()
	add_child(NightSky.new(self))
	add_child(Snow.new(self))
	_reach = leg * 5.6
	_ready_to_play = true
	_advance(1.0 / 60.0)
	for i in 20:
		await get_tree().process_frame
	opened.emit()


func _exit_tree() -> void:
	_hud.queue_free()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Le paysage règle la vue à sa main ; l'eau et le globe la veulent neutre.
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	get_viewport().scaling_3d_scale = 1.0


## Accroche l'affichage à l'interface du jeu, à son échelle.
func wear(root: Control) -> void:
	root.add_child(_hud)
	root.move_child(_hud, 0)


func set_paused(on: bool) -> void:
	process_mode = PROCESS_MODE_DISABLED if on else PROCESS_MODE_INHERIT
	_hud.visible = not on
	var free := on or _pilot != null or not _ready_to_play
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if free else Input.MOUSE_MODE_CAPTURED


## Ce qu'il faut pour reprendre ici.
func snapshot() -> Dictionary:
	return {
		"age": "shore",
		"seed": str(state.get("seed", "1")),
		"site": str(state.get("site", "")),
		"cell": state.get("cell", ""),
		"day": _day + int(_won),
		"body": state.get("body", ""),
		"family": _family,
		"mercy": state.get("mercy", true),
		"hardy": state.get("hardy", false),
		"shore": Marshalls.raw_to_base64(_sim.save()) if _sim != null and not _finished else "",
	}


## Après une fin : un jour de plus si l'aube est venue, sinon la rive de départ.
func restart() -> void:
	_finished = false
	_won = false
	_sunrise = 0.0
	if _sim.retry():
		_put(player, _start, PI * 0.5)
		_say("again")
	else:
		_day += 1
		_adopt()
		_begin_day(PackedByteArray())
		_say("new_day")
	_put(hunter, _lair, 0.0)
	_eye = Vector3.INF
	_trail = Vector3.INF
	_face(player.motor.heading)


func nearest_plant(at: Vector2) -> Vector2:
	var best := at
	var gap := INF
	var bare: PackedInt32Array = _sim.bare()
	var spots: PackedVector2Array = _place["plants"]
	for i in spots.size():
		var far := at.distance_to(spots[i])
		if far < gap and not bare.has(i) and land.shore_gap(spots[i]) > 0.5:
			gap = far
			best = spots[i]
	return best


# --- La portée ---


## Les trois petits poussent dans des fils pendant que la mère dort.
func _lay() -> void:
	if not _young.is_empty():
		return
	var recipe := Marshalls.base64_to_raw(str(state.get("body", "")))
	if recipe.is_empty() or options.has("family"):
		var cell := Marshalls.base64_to_raw(str(state.get("cell", "")))
		recipe = CreatureBody.heir(cell)
		if options.has("family"):
			recipe = CreatureBody.sample(3 + _family)
	_litter = CreatureBody.litter(recipe, _sim.habits(), int(state.get("seed", "1")) + _day)
	for young: Dictionary in _litter:
		var small := Creature.new()
		small.grow(young["recipe"], _coat())
		_young.append(small)


## Le matin, devant le gîte : on regarde les trois, on en garde un.
func _brood() -> void:
	_lay()
	if _litter.is_empty():
		return
	for small in _young:
		while not small.is_grown():
			await get_tree().process_frame
	var side := den.mouth.orthogonal()
	land.clear_brush(den.place + den.mouth * 4.2, 3.4)
	var apart := maxf(player.plan.hip_height * YOUNG * 3.6, 1.5)
	for i in _young.size():
		var at := den.place + den.mouth * 4.2 + side * apart * (i - (_young.size() - 1) * 0.5)
		var holder := Node3D.new()
		# Réduit autour du point où il se tient : ses pieds restent au sol.
		var foot := Vector3(at.x, land.ground.height(at.x, at.y), at.y)
		holder.position = foot * (1.0 - YOUNG)
		holder.scale = Vector3.ONE * YOUNG
		add_child(holder)
		holder.add_child(_young[i])
		_young[i].setup(at, atan2(den.mouth.x, den.mouth.y) + 0.5)
		_lit(_young[i])
		_holders.append(holder)
	_brooding = true
	var view := BroodView.new(_litter, _young)
	if _pilot != null:
		view.alone = 6.0
		view.picked = _day % _litter.size()
	_hud.add_child(view)
	_hud._column.hide()
	shot_wanted.emit("12-portee", 3.0)
	_heir = await view.chosen
	_young[_heir].cry("content")
	state["body"] = Marshalls.raw_to_base64(_litter[_heir]["recipe"])
	print("SHORE: hatchling %d kept, nature %d" % [_heir, _litter[_heir]["nature"]])
	view.queue_free()
	await get_tree().create_timer(0.8, false).timeout


func _lit(body: Creature) -> void:
	for part: VisualInstance3D in body.find_children("*", "VisualInstance3D", true, false):
		part.layers |= BODIES


## Le petit gardé, devenu grand, prend la place de sa mère.
func _adopt() -> void:
	_brooding = false
	_hud._column.show()
	if _heir >= 0:
		var mother := player
		player = _young[_heir]
		player.reparent(self, false)
		_wet.erase(mother)
		mother.queue_free()
		player.rig.footfall.connect(_on_step.bind(player))
		_reach = float(player.body.capabilities()["leg_length"]) * 5.6
		_span = player.span()
		_feel.queue_free()
		_feel = AirFeel.new(self)
		add_child(_feel)
	for holder in _holders:
		holder.queue_free()
	_holders.clear()
	_young.clear()
	_litter.clear()
	_heir = -1
	_put(player, _start, PI * 0.5)


# --- Mise en place ---


func _coat() -> Dictionary:
	var coat := _look(3 + _family, HEIR_SIZES[_family])
	coat["heritage"] = _genome
	if _family == 2:
		# Même plan de corps que la chasseuse : le pelage doré les distingue.
		coat["skin"].merge(COAT, true)
		coat["down_root"] = Color(0.20, 0.11, 0.035)
		coat["down_tip"] = Color(0.72, 0.54, 0.24)
	return coat


func _look(index: int, size: float) -> Dictionary:
	var look := Looks.walker(index)
	for key: String in Looks.SIZES:
		if look["skin"].has(key):
			look["skin"][key] *= size
	if look.has("down_length"):
		look["down_length"] *= size
	return look


## Ce que la cellule a gardé de chaque famille d'organites, 1 pour la cellule de départ.
## `--organs=battant,cornue,grenier,braise` force les forces (essais).
func _genes(cell: PackedByteArray) -> Dictionary:
	var sums := {}
	var bridge: RefCounted = ClassDB.instantiate("PropaguleBridge")
	for organelle: Dictionary in bridge.cell_organelles(cell):
		var kind: String = KINDS[organelle["kind"]]
		sums[kind] = sums.get(kind, 0.0) + float(organelle["size"]) * 255.0
	var genes := {}
	var forced := str(options.get("organs", "")).split(",", false)
	for i in KINDS.size():
		var kind := KINDS[i]
		genes[kind] = sums[kind] / STARTING[kind] if sums.has(kind) else 1.0
		if i < forced.size():
			genes[kind] = float(forced[i])
	print("SHORE: genes %s" % genes)
	return genes


func _begin() -> void:
	var ground: Node3D = land.ground
	_start = Vector2(ground.river_x(START_Z) + ground.river_half(START_Z) + 1.2, START_Z)
	_lair = Vector2(ground.river_x(48.0) + ground.river_half(48.0) + 22.0, 48.0)
	_lair = land.clear_of(_lair, 1.0)
	for body: Creature in [player, hunter]:
		add_child(body)
	player.rig.footfall.connect(_on_step.bind(player))
	hunter.rig.footfall.connect(_on_step.bind(hunter))
	for node in land.undergrowth.get_children():
		if node is MeshInstance3D:
			_plants[node.position] = node
	_ambience = AMBIENCE.instantiate()
	add_child(_ambience)
	_ambience.connect_weather(land.weather.sky)
	var saved := Marshalls.base64_to_raw(str(state.get("shore", "")))
	var sound := _begin_day(saved)
	if options.has("prowl"):
		_lair = _start + Vector2(5.0, 9.0)
		_sim.force_prowl()
		if _pilot != null:
			_pilot.bait = 30.0
	if options.has("hour"):
		_sim.force_hour(float(options["hour"]))
	var at := _start
	if not saved.is_empty() and sound and _sim.last_place().is_finite():
		at = _sim.last_place()
	# On sort de l'eau : dos à la rivière.
	player.setup(at, PI * 0.5)
	hunter.setup(_lair, 0.0)
	_face(player.motor.heading)
	_say("welcome" if saved.is_empty() else "resumed")
	print("SHORE: day %d, site %s, den %s, %d plants, resumed %s" % [
		_day, state.get("site", ""), den.place, _place["plants"].size(), not saved.is_empty() and sound
	])
	print("SHORE: heir %s" % player.body.capabilities())


func _begin_day(saved: PackedByteArray) -> bool:
	var spots := PackedVector2Array()
	var kinds := PackedByteArray()
	for entry: Array in land.undergrowth.edibles:
		spots.append(Vector2(entry[0].x, entry[0].z))
		kinds.append(entry[1])
	var warm: float = land.weather.sky.director.base_temperature()
	var cold := clampi(roundi(100.0 + (12.0 - warm) * 2.5), 70, 150) + 15 * (_day - 1)
	_place = {
		"seed": int(state.get("seed", "1")) + _day - 1,
		"den": den.place,
		"lair": _lair,
		"plants": spots,
		"kinds": kinds,
		"cold": cold,
		"day": _day,
		"mercy": state.get("mercy", true),
		"hardy": state.get("hardy", false),
	}
	var able := player.body.capabilities()
	_place.merge({"walk": able["walk"], "cruise": able["cruise"], "safe_fall": able["safe_fall"]})
	_sim = ClassDB.instantiate("ShoreSim")
	var sound: bool = _sim.begin(_place, saved)
	now = _sim.state()
	now["target"] = 0
	_show_bare()
	return sound


func _put(body: Creature, at: Vector2, heading: float) -> void:
	body.move_to(at, heading)


func _set_weather() -> void:
	var sky: Node3D = land.weather.sky
	var director: Node = sky.director
	director.day = DAY if director.latitude() >= 0.0 else fposmod(DAY + 182.0, 365.0)
	director._rng.seed = int(state.get("seed", "1")) + _day
	sky.set_site(CLIMATES.get(StringName(state.get("site", "")), "marais_affaisse"))
	director.day = DAY if director.latitude() >= 0.0 else fposmod(DAY + 182.0, 365.0)
	director.hour = SUN_HOURS[0]
	director.state.temperature = director.base_temperature()
	var kind: String = options.get("sky", "")
	if kind.is_empty():
		kind = Climate.pick(director.site, director.season(), director._rng)
	sky.force(kind, true)
	director.automatic = true
	director.minutes_per_second = 1.0
	print("SHORE: weather %s, %s, %.0f C" % [director.site, kind, director.state.temperature])


# --- Une image ---


func _process(delta: float) -> void:
	if _ready_to_play:
		_advance(minf(delta, 1.0 / 25.0))


func _advance(delta: float) -> void:
	_time += delta
	_drive_player(delta)
	_drive_hunter()
	_carry(player, delta)
	_carry(hunter, delta)
	if _brooding:
		for i in _young.size():
			_young[i].rig.look_target = land.walker.camera.global_position
			_young[i].advance(delta)
	if not _finished:
		now = _sim.tick(_senses(), delta)
		for event: Dictionary in _sim.events():
			_hear(event)
	_follow_weather()
	if _finished and _won:
		_sunrise = minf(_sunrise + delta / SUNRISE_SECONDS, 1.0)
	_light.apply(now["hour"], _sunrise)
	_move_camera(delta)
	_water.watch(delta, _light.night)
	_feel.follow(delta)
	_show(delta)
	_advise(delta)
	_since_save += delta
	if _since_save > SAVE_EVERY and now["mood"] < 3 and not _finished:
		_since_save = 0.0
		saved.emit()
	if options.has("haste") and not _finished:
		if _time > 24.0 and now["hour"] < 0.8:
			_sim.force_hour(0.8)
		elif now["sheltered"] and now["hour"] < 0.97:
			_sim.force_hour(0.97)


func _senses() -> Dictionary:
	var able := player.motor
	var up := able.air == Creature.Motor.Air.FLIGHT
	var leapt := up and not _was_up
	_was_up = up
	var fall: float = player.body.take_fall()
	var sky: RefCounted = land.weather.sky.director.state
	return {
		# L'eau amortit ; la terre, non.
		"fall": fall if land.depth_at(able.position) < 0.3 else 0.0,
		"leapt": leapt,
		"altitude": able.altitude,
		"under": able.under,
		"cover": land.tree_gap(able.position) < 2.4,
		"warmth": sky.temperature,
		"sun": (1.0 - clampf(sky.cloud, 0.0, 1.0)) * (1.0 - _light.night),
		"player": able.position,
		"speed": able.speed,
		"running": able.speed > able.cruise_speed * 1.05,
		"airborne": able.air == Creature.Motor.Air.FLIGHT,
		"crouching": _held("creature_crouch"),
		"depth": _depth(player),
		"swimming": able.swimming,
		"winded": able.winded,
		"at_water": land.shore_gap(able.position) < 1.0 or _depth(player) > 0.02,
		"acting": _acting(),
		"raining": land.weather.sky.director.state.rain > 0.25,
		"hunter": hunter.motor.position,
		"hunter_winded": hunter.motor.winded,
		"flying": able.flying,
		"bank": _nearest_bank(able.position),
	}


func _held(action: String) -> bool:
	return _pilot == null and Input.get_action_strength(action) > PRESS


func _acting() -> bool:
	return _pilot.act if _pilot != null else Input.is_action_pressed("creature_act")


func _drive_player(delta: float) -> void:
	var able := player.motor
	var push := Vector2.ZERO
	var fast := false
	if _finished:
		player.wish = Vector2.ZERO
		return
	if _pilot != null:
		_pilot.steer(self, delta)
		push = _pilot.wish
		fast = _pilot.run
		if _pilot.jump:
			player.jump()
		player.flap = _pilot.flap
		player.climb = _pilot.climb
		if _pilot is FlightPilot and _pilot.done:
			get_tree().quit()
		if push != Vector2.ZERO:
			var behind := atan2(-able.forward().x, -able.forward().y)
			_yaw = lerp_angle(_yaw, behind, 1.0 - exp(-1.6 * delta))
	else:
		var stick := Input.get_vector("swim_left", "swim_right", "swim_up", "swim_down")
		# Relatif à la caméra : pousser vers le haut éloigne la créature de l'écran.
		var ahead := Vector2(-sin(_yaw), -cos(_yaw))
		push = Vector2(cos(_yaw), -sin(_yaw)) * stick.x - ahead * stick.y
		fast = _held("creature_run")
		var look := Input.get_vector("look_left", "look_right", "look_up", "look_down")
		if look.length() > 0.2:
			_looked = 0.0
		_yaw -= look.x * look.length() * AIM_SPEED * delta
		_tilt(-look.y * look.length() * AIM_SPEED * 0.7 * delta)
		# Tenir « bondir » : ouvrir les voiles, battre, monter ; dans l'eau, remonter. « Se
		# baisser » pique en vol et plonge dans l'eau. Relâcher tout : planer.
		player.flap = _held("creature_jump")
		var sink := able.flying or able.swimming or able.under
		player.climb = float(player.flap) - float(sink and _held("creature_crouch"))
	var busy: bool = now["target"] != 0 and _acting() and push.length() < 0.3
	player.wish = Vector2.ZERO if busy else push.limit_length(1.0)
	var pace := lerpf(able.walk_speed, able.cruise_speed, 0.5)
	if fast:
		pace = able.top_speed
	elif _held("creature_crouch"):
		pace = able.walk_speed * 0.55
	player.wish_speed = pace * push.length() * float(now["pace"])
	player.rig.look_target = Vector3.INF
	if busy and now["target"] < 3:
		var spot := able.position + able.forward() * 0.6
		player.rig.look_target = Vector3(spot.x, land.ground.height(spot.x, spot.y), spot.y)


## La règle dit l'humeur et le but ; les allures viennent du corps de la chasseuse.
func _drive_hunter() -> void:
	var able := hunter.motor
	var goal: Vector2 = now["goal"]
	var to := goal - able.position
	var paces := [able.walk_speed, 0.0, able.cruise_speed * 0.85, 0.0]
	paces.append_array([able.top_speed * float(now["fierce"]), 3.2])
	hunter.wish_speed = paces[now["mood"]]
	hunter.wish = to.normalized() if to.length() > 1.0 else Vector2.ZERO
	hunter.rig.look_target = Vector3.INF
	if now["mood"] in [1, 3, 4]:
		hunter.rig.look_target = player.eye_point()
	if now["mood"] == 3:
		# Elle se tourne vers sa proie avant de bondir : l'avertissement se lit de loin.
		hunter.wish = (player.motor.position - able.position).normalized()
		hunter.wish_speed = able.walk_speed * 0.25
	elif now["mood"] != 4 and hunter.wish != Vector2.ZERO:
		hunter.wish = _dry_way(able.position, hunter.wish)
	if _finished:
		hunter.wish = Vector2.ZERO


## Hors de la charge, elle longe l'eau profonde au lieu d'y entrer.
func _dry_way(at: Vector2, way: Vector2) -> Vector2:
	for turn: float in [0.0, 0.7, -0.7, 1.4, -1.4, 2.2, -2.2]:
		var tried := way.rotated(turn)
		if land.depth_at(at + tried * 3.0) < 0.35:
			return tried
	return -way


## Eau, courant, obstacles, puis le corps.
func _carry(body: Creature, delta: float) -> void:
	var at := body.motor.position
	var deep := _depth(body)
	body.body.set_water(deep)
	if deep > 0.02:
		body.body.drift(land.current_at(at), delta)
	# L'eau se donne aussi à un corps en vol : il peut s'y poser ou y plonger.
	var wet := land.depth_at(at) > 0.02
	body.water_level = land.water_level(at.y) if wet else -INF
	body.bed_level = land.ground.height(at.x, at.y)
	var airborne := body.motor.air == Creature.Motor.Air.FLIGHT
	var clear := land.clear_of(at, body.plan.hip_height * 0.4)
	if airborne and body.motor.altitude > 1.5:
		var limit: float = land.ground.NEAR_SIZE * 0.5 - 30.0
		clear = at.clamp(-Vector2.ONE * limit, Vector2.ONE * limit)
	if clear != at:
		body.body.shift_to(clear)
	if body.motor.flying:
		_meet_trees(body, delta)
		_gusts(body)
	body.advance(delta)
	var in_water := _depth(body) > 0.06
	if in_water and not _wet.get(body, false):
		var surface := Vector3(at.x, land.water_level(at.y), at.y)
		var force := clampf(body.motor.speed / 5.0, 0.1, 1.0)
		land.splash(surface, force)
		_ambience.footstep("eau", body.motor.mass * (1.0 + 3.0 * force))
	elif not in_water and _wet.get(body, false) and body.motor.air == Creature.Motor.Air.FLIGHT:
		land.splash(Vector3(at.x, land.water_level(at.y), at.y), 0.45)
		_ambience.footstep("eau", body.motor.mass * 1.5)
	_wet[body] = in_water


## En vol : le relief arrête, les arbres se contournent de justesse ou se heurtent.
func _meet_trees(body: Creature, delta: float) -> void:
	var able := body.motor
	var at := able.position
	var under: float = land.ground.height(at.x, at.y)
	if able.height < under - 0.05:
		body.body.bump(0.5, under)
	var here := Vector3(at.x, able.height + body.plan.hip_height * 0.6, at.y)
	var girth := body.plan.hip_height * 0.7
	var push := land.crown_push(here, girth)
	_bumped -= delta
	if push == Vector2.ZERO:
		# Un peu avant le choc, les voiles dévient d'elles-mêmes.
		var soon := able.forward() * able.airspeed * 0.45
		var coming := land.crown_push(here + Vector3(soon.x, able.rise * 0.45, soon.y), girth)
		if coming != Vector2.ZERO:
			var side := able.forward().orthogonal()
			side *= 1.0 if side.dot(coming) >= 0.0 else -1.0
			body.body.shift_to(at + side * minf(coming.length(), 1.5) * delta * 2.5)
		return
	body.body.shift_to(at + push)
	# De front, l'élan se perd ; en effleurant, à peine.
	var head_on := maxf(-able.forward().dot(push.normalized()), 0.0)
	if _bumped <= 0.0 and head_on > 0.25:
		_bumped = BUMP_AGAIN
		body.body.bump(1.0 - 0.6 * head_on, under)
		if options.has("autoplay"):
			print("SHORE: %5.1f s  bump %.2f at %.1f m" % [_time, head_on, able.altitude])
		if body == player:
			_shake = maxf(_shake, 0.35 + 0.4 * head_on)
			_ambience.footstep("herbe", able.mass * (1.0 + 2.0 * head_on))


## Pluie forte et vent : battre coûte plus cher, et l'air secoue.
func _gusts(body: Creature) -> void:
	var sky: RefCounted = land.weather.sky.director.state
	var wind := clampf((sky.wind_speed - 3.0) / 12.0, 0.0, 1.0)
	var rain := clampf((sky.rain - 0.3) / 0.5, 0.0, 1.0)
	body.body.set_burden(minf(rain * 0.6 + wind * 0.6, 1.0))
	var gust := sin(_time * 1.3) * 0.6 + sin(_time * 3.1 + 1.7) * 0.4
	body.body.set_updraft(wind * gust * 1.8 - rain * 0.35)


## Où la chasseuse guette un corps en vol : sur la berge la plus proche, un peu en retrait.
func _nearest_bank(at: Vector2) -> Vector2:
	var middle: float = land.ground.river_x(at.y)
	var side := signf(at.x - middle)
	side = side if side != 0.0 else 1.0
	return Vector2(middle + side * (land.ground.river_half(at.y) + 7.0), at.y)


func _depth(body: Creature) -> float:
	if body.motor.air == Creature.Motor.Air.FLIGHT:
		return 0.0
	return land.depth_at(body.motor.position)


func _on_step(at: Vector3, _normal: Vector3, yaw: float, radius: float, body: Creature) -> void:
	var flat := Vector2(at.x, at.z)
	var deep := land.depth_at(flat)
	var sky: RefCounted = land.weather.sky.director.state
	var surface := "herbe"
	if deep > 0.015:
		surface = "eau"
		land.trail.ripple(flat, maxf(radius * 1.6, 0.05), -0.55)
	else:
		# Le paysage compte le cap depuis -Z.
		land.trail.step(flat, yaw + PI, radius * 3.2)
		if sky.snow_depth > 0.02:
			surface = "neige"
		elif sky.wetness > 0.5 or land.shore_gap(flat) < 1.2:
			surface = "boue"
	var away := 0.0 if body == player else flat.distance_to(player.motor.position)
	if away < 25.0:
		_ambience.footstep(surface, body.motor.mass / (1.0 + away * 0.4))


# --- Météo et image ---


## Le temps qu'il fait change la lumière du paysage par petits pas.
func _follow_weather() -> void:
	var director: Node = land.weather.sky.director
	var hour: float = now["hour"]
	var mark := clampi(int(hour), 0, 2)
	director.hour = fposmod(lerpf(SUN_HOURS[mark], SUN_HOURS[mark + 1], hour - mark), 24.0)
	var sky: RefCounted = director.state
	var values := {
		"wx_cloud": sky.cloud,
		"wx_rain": sky.rain,
		"wx_snow": clampf(sky.snow_depth / 0.09, 0.0, 1.0),
		"wx_river": sky.river_rise,
	}
	var moved := _air.is_empty()
	for key: String in values:
		moved = moved or absf(values[key] - _air[key]) > 0.02
	if moved:
		_air = values
		land._on_weather(values)
		_light.take_day()
	_ambience.set_water_distance(land.shore_gap(player.motor.position))
	_ambience.animals = _light.night < 0.6 and now["mood"] < 3


func _face(heading: float) -> void:
	_yaw = heading + PI
	_pitch = -0.16


func _tilt(by: float) -> void:
	_pitch = clampf(_pitch + by, -1.1, 0.4)


func _move_camera(delta: float) -> void:
	var camera: Camera3D = land.walker.camera
	if _fov == 0.0:
		_fov = camera.fov
		_span = player.span()
	var able := player.motor
	var hip := player.plan.hip_height
	var body := player.position
	body.y = player.rig.pose[0].origin.y
	land.walker.global_position = Vector3(body.x, land.ground.height(body.x, body.z), body.z)
	_follow_flight(delta)
	var soar := smoothstep(0.0, 1.0, _soar)
	var ahead := Vector3(sin(able.heading), 0.0, cos(able.heading))
	var target := body + Vector3.UP * hip * 0.75 + ahead * soar * (1.5 + 2.0 * _rush)
	var turn := Basis.from_euler(Vector3(_pitch, _yaw, 0.0))
	# En vol, le recul se règle sur l'envergure et grandit avec la vitesse.
	var far := maxf(_reach * 1.6, _span * 1.15) + _span * 0.55 * _rush
	var reach := lerpf(_reach, far, soar)
	if able.under:
		reach = maxf(_reach * 1.15, _span * 0.6)
	var eye := target + turn * Vector3(0.25 * hip, 0.25 * hip + 0.12 * far * soar, reach)
	if _brooding:
		var mid := den.place + den.mouth * 4.2
		var out := mid + den.mouth * maxf(player.plan.hip_height * 4.6, 4.6)
		target = Vector3(mid.x, land.ground.height(mid.x, mid.y), mid.y)
		eye = Vector3(out.x, target.y + 1.25, out.y)
		# Les cartes tiennent le bas de l'image : la portée se tient au-dessus.
		target.y -= 0.55
		turn = Basis.looking_at(target - eye)
	elif now["resting"]:
		# On dort : la vue recule devant l'entrée et regarde la nuit passer.
		var out := den.place + den.mouth * 7.0 + den.mouth.orthogonal() * 2.5
		eye = Vector3(out.x, den.position.y + 1.7, out.y)
		target = den.position + Vector3.UP * 1.0
		turn = Basis.looking_at(target - eye)
	if able.under:
		eye = _sunk_eye(eye, target)
		turn = Basis.looking_at(target - eye)
	else:
		# Un talus entre l'œil et le corps : on monte au-dessus et on plonge le regard.
		var lift := _rise_over(target, eye)
		# Trop haut à monter : on se rapproche plutôt que de regarder le sol d'en haut.
		for k in 4:
			if lift <= 0.3 * eye.distance_to(target):
				break
			eye = target.lerp(eye, 0.75)
			lift = _rise_over(target, eye)
		if lift > 0.02:
			eye.y += lift
			turn = Basis.looking_at(target - eye)
		eye.y = maxf(eye.y, land.ground.height(eye.x, eye.z) + 0.25)
		eye.y = maxf(eye.y, land.water_level(eye.z) + 0.2)
	# Jamais au milieu d'un houppier : la vue se rapproche jusqu'à retrouver l'air libre.
	for k in 6:
		if land.crown_push(eye, 0.2) == Vector2.ZERO:
			break
		# Par-dessus d'abord : se coller au corps le ferait sortir du cadre.
		eye = eye.lerp(target, 0.12) + Vector3.UP * 0.35 * soar
	if not _eye.is_finite():
		_eye = eye
	# La vue suit la distance au corps plutôt que sa place : lancé, il ne sort pas du cadre.
	var rate := 2.0 if now["resting"] else lerpf(11.0, 5.0, soar)
	if _trail.is_finite():
		_eye += (body - _trail) * soar
	_trail = body
	_eye = _eye.lerp(eye, 1.0 - exp(-rate * delta))
	_cross_surface()
	_shake = maxf(_shake - delta * 1.8, 0.0)
	var jolt := Vector3(sin(_time * 71.0), sin(_time * 83.0), 0.0) * 0.05 * _shake * _shake
	var blend := 1.0 - exp(-(2.5 if now["resting"] else lerpf(20.0, 7.0, soar)) * delta)
	var basis_now := camera.global_basis.orthonormalized().slerp(turn, blend)
	# Un peu de gîte en virage ; l'horizon reste lisible.
	var roll := able.bank * 0.22 * soar if able.flying else 0.0
	_roll = lerpf(_roll, roll, 1.0 - exp(-4.0 * delta))
	basis_now = Basis.looking_at(-basis_now.z) * Basis(Vector3.BACK, _roll)
	camera.fov = _fov + soar * (4.0 + 14.0 * _rush)
	camera.global_transform = Transform3D(basis_now, _eye + turn * jolt)


## De combien lever l'œil pour voir le corps par-dessus le relief.
func _rise_over(target: Vector3, eye: Vector3) -> float:
	var lift := 0.0
	for part: float in [0.2, 0.4, 0.6, 0.8]:
		var spot := target.lerp(eye, part)
		var over: float = land.ground.height(spot.x, spot.z) + 0.15 - spot.y
		lift = maxf(lift, over / part)
	return lift


## En vol, la vue se recale derrière le corps tant que le joueur ne regarde pas ailleurs.
func _follow_flight(delta: float) -> void:
	var able := player.motor
	var aloft := 1.0 if able.flying else (0.3 if able.air == Creature.Motor.Air.FLIGHT else 0.0)
	_soar = move_toward(_soar, aloft, delta * (1.1 if aloft > _soar else 0.7))
	var pace := clampf((maxf(able.airspeed, 0.0) - 6.0) / 8.0, 0.0, 1.0) if able.flying else 0.0
	_rush = lerpf(_rush, pace, 1.0 - exp(-2.0 * delta))
	_looked += delta
	var borne := able.flying or able.under
	if _looked < LOOK_HOLD and _pilot == null:
		return
	if borne:
		_yaw = lerp_angle(_yaw, able.heading + PI, 1.0 - exp(-2.2 * delta))
		var slope := -0.14 + clampf(able.rise * 0.04, -0.55, 0.12)
		if able.under:
			slope = -0.05 + able.pitch * 0.4
		_pitch = lerpf(_pitch, slope, 1.0 - exp(-1.8 * delta))
	elif _soar > 0.0:
		_pitch = lerpf(_pitch, -0.16, 1.0 - exp(-2.0 * delta))


## Œil sous la surface : dans le lit, entre le fond et l'eau.
func _sunk_eye(eye: Vector3, target: Vector3) -> Vector3:
	for k in 10:
		if land.depth_at(Vector2(eye.x, eye.z)) > 0.55:
			break
		eye = eye.lerp(Vector3(land.ground.river_x(eye.z), eye.y, eye.z), 0.35)
	var top := land.water_level(eye.z) - 0.2
	var bed: float = land.ground.height(eye.x, eye.z) + 0.18
	eye.y = clampf(minf(eye.y, target.y + 0.35), minf(bed, top), top)
	return eye


## La surface ne coupe jamais l'image : l'œil la franchit d'un coup.
func _cross_surface() -> void:
	var flat := Vector2(_eye.x, _eye.z)
	if land.depth_at(flat) <= 0.0:
		return
	var level := land.water_level(_eye.z)
	if absf(_eye.y - level) < 0.13:
		_eye.y = level + (-0.13 if player.motor.under else 0.13)


func _show(_delta: float) -> void:
	_hud.show_state(now, player.motor.breath, player.motor.lungs)
	if now.get("drowning", 0.0) > 0.0 and _time >= _choke_at and not _finished:
		_choke_at = _time + CHOKE_EVERY
		player.cry("pain")
		_ambience.footstep("eau", 30.0)
	# Sans anneau à l'écran, le corps le dit déjà : il grelotte, halète, ses lueurs pâlissent.
	player.shiver = clampf((0.65 - now["heat"]) / 0.5, 0.0, 1.0)
	player.parched = clampf((0.6 - now["thirst"]) / 0.5, 0.0, 1.0)
	player.glow(clampf(now["hunger"] / 0.6, 0.2, 1.0))
	var camera: Camera3D = land.walker.camera
	var gap := player.motor.position.distance_to(den.place)
	var wanted: bool = now["hour"] > 0.7 and not now["sheltered"] and gap > 3.0
	if not wanted or _finished:
		_hud.point(Vector2.INF, "")
	else:
		_hud.point(_on_screen(camera, den.position + Vector3.UP * 2.6), "Gîte  %d m" % roundi(gap))
	var angle := INF
	if now["mood"] in [3, 4] and not _finished:
		var way := (hunter.motor.position - player.motor.position).normalized()
		var ahead := Vector2(-sin(_yaw), -cos(_yaw))
		angle = ahead.angle_to(way)
	_hud.threaten(angle)


## Place d'un point du monde dans l'affichage ; hors champ, il glisse au bord de l'écran.
func _on_screen(camera: Camera3D, at: Vector3) -> Vector2:
	var room := _hud.size
	var zoom := get_viewport().get_visible_rect().size.y / room.y
	var spot := camera.unproject_position(at) / zoom
	if camera.is_position_behind(at):
		var side := camera.global_basis.x.dot(at - camera.global_position)
		spot = Vector2(room.x if side > 0.0 else 0.0, room.y * 0.45)
	return spot.clamp(Vector2(90.0, 120.0), room - Vector2(90.0, 210.0))


func _show_bare() -> void:
	var bare: PackedInt32Array = _sim.bare()
	var edibles: Array = land.undergrowth.edibles
	for i in edibles.size():
		var node: Node3D = _plants.get(edibles[i][0])
		if node != null:
			node.visible = not bare.has(i)


# --- Événements et guide ---


func _hear(event: Dictionary) -> void:
	match int(event["type"]):
		ShoreSim.ATE:
			_ambience.footstep("herbe", 6.0)
			_show_bare()
			shot_wanted.emit("08-manger", 0.1)
		ShoreSim.DRANK:
			_ambience.footstep("eau", 4.0)
			land.trail.ripple(player.motor.position, 0.12, -0.4)
			shot_wanted.emit("07-boire", 1.2)
		ShoreSim.WARNED:
			hunter.cry("alert")
			_say("warned")
			shot_wanted.emit("09-chasseuse", 0.9)
		ShoreSim.CHARGED:
			hunter.cry("call")
			_say("charged")
			shot_wanted.emit("09-charge", 0.8)
		ShoreSim.ESCAPED:
			_say("escaped")
			counted.emit("fled")
			saved.emit()
		ShoreSim.BITTEN:
			player.cry("pain")
			_shake = 1.0
			_hud.hurt()
			_say("bitten")
			shot_wanted.emit("09-morsure", 0.1)
		ShoreSim.DUSK:
			_say("dusk")
			saved.emit()
			shot_wanted.emit("10-crepuscule", 0.5)
		ShoreSim.NIGHT:
			_say("night")
			shot_wanted.emit("10-nuit", 1.0)
		ShoreSim.SHELTERED:
			player.cry("content")
			_lay()
			_say("sheltered")
			counted.emit("den")
			saved.emit()
			shot_wanted.emit("11-gite", 0.6)
		ShoreSim.SPARED:
			_spare(int(event["detail"]))
		ShoreSim.FELL:
			player.cry("pain")
			_shake = 1.0
			_hud.hurt()
			_say("fell")
		ShoreSim.SCORCHED:
			_say("scorched")
		ShoreSim.FOUL:
			_say("stale")
		ShoreSim.SICKENED:
			_say("sickened")
		ShoreSim.CURED:
			state["hardy"] = true
			_say("cured")
		ShoreSim.WASHED:
			_say("washed")
		ShoreSim.DIED:
			_finish(int(event["detail"]))
		ShoreSim.DAWN:
			_finish(-1)
	if options.has("autoplay"):
		print("SHORE: %5.1f s  event %d %d" % [_time, event["type"], event["detail"]])


## La première mort de la partie, rattrapée : on repart sur place, et on sait pourquoi.
func _spare(cause: int) -> void:
	state["mercy"] = false
	player.cry("pain")
	_shake = 1.0
	_hud.hurt()
	if player.motor.swimming or player.motor.under:
		_put(player, _nearest_bank(player.motor.position), player.motor.heading)
		_eye = Vector3.INF
		_trail = Vector3.INF
	_line_age = INF
	_say("spared")
	spoke.emit(CAUSES[cause] + " Pour cette fois, tu te relèves.", true)
	shot_wanted.emit("09-rattrapee", 0.6)
	saved.emit()


func _finish(cause: int) -> void:
	_finished = true
	_won = cause < 0
	if cause >= 0:
		player.cry("pain")
		_shake = 1.0
	# La mort se sauvegarde comme un retour à la rive : `restart` a tout de suite sa place.
	# Gagnée, la nuit s'achève sur l'aube qui monte avant le bilan.
	await get_tree().create_timer(SUNRISE_SECONDS if _won else 2.2, false).timeout
	var tally: Dictionary = _sim.tally()
	var rows := [
		["Jour", str(_day)],
		["Bouchées", str(tally["bites"])],
		["Gorgées", str(tally["drinks"])],
		["Chemin", "%d m" % roundi(tally["distance"])],
		["Fuites réussies", str(tally["escapes"])],
		["Blessures", str(tally["wounds"])],
	]
	if tally["deaths"] > 0:
		rows.append(["Morts", str(tally["deaths"])])
	if cause < 0:
		await _brood()
		if tally["wounds"] == 0 and tally["deaths"] == 0:
			counted.emit("clean_night")
		ended.emit(true, "L'aube", "La nuit est passée. Ta lignée tient la rive.", rows)
	else:
		ended.emit(false, "La lignée recule", CAUSES[cause], rows)


func _say(id: String) -> void:
	var line: Dictionary = Lines.LINES[id]
	var told: int = _line_times.get(id, 0)
	if not talks or told >= line.get("times", 1 << 30):
		return
	if _line_age < LINE_SECONDS and _line_rank > line["rank"]:
		return
	_line_times[id] = told + 1
	_line_rank = line["rank"]
	_line_age = 0.0
	var words: String = line["text"].format(Lines.KEYS[_pad])
	spoke.emit(words, line["rank"] == 3)
	if options.has("autoplay"):
		print("SHORE: %5.1f s  %s" % [_time, words])


## Le vol et la plongée, au moment où le geste sert : une ligne, et sa touche en bas.
func _coach(delta: float) -> String:
	var able := player.motor
	var flies := able.flight in ["Flap", "Hover", "Burst"]
	if able.flying:
		_flapped += delta * float(able.flap > 0.5)
		_glided += delta * float(able.flap < 0.2 and able.tuck < 0.3)
		_stooped = _stooped or able.tuck > 0.5
	_dived = _dived or able.under
	if able.under:
		return "under"
	if able.swimming:
		return "" if _dived else "dive"
	if not flies or now["sheltered"]:
		return ""
	if able.flying:
		if able.breath < 0.25:
			return "spent"
		if land.weather.sky.director.state.rain > 0.5:
			return "foul"
		if _flapped < 2.5:
			return "flap"
		if _glided < 2.5:
			return "glide"
		return "stoop" if not _stooped and able.altitude > 5.0 else ""
	if _flapped > 0.0:
		return ""
	if able.air == Creature.Motor.Air.FLIGHT:
		return "flap"
	return "wings" if _time > 5.0 else ""


## Un conseil à la fois, quand rien de plus pressé n'est affiché.
func _advise(delta: float) -> void:
	var before := _line_age
	_line_age += delta
	if before < LINE_SECONDS and _line_age >= LINE_SECONDS:
		spoke.emit("", false)
		_hud.coach("", _pad)
	if _finished:
		_hud.coach("", _pad)
		return
	var lesson := _coach(delta)
	if not lesson.is_empty() and lesson != _lesson and (_line_age > 1.2 or _line_rank < 2):
		_say(lesson)
		if _line_age == 0.0:
			_lesson = lesson
			_hud.coach(lesson, _pad)
	if _line_age < LINE_SECONDS + 1.5:
		return
	var hour: float = now["hour"]
	var checks := [
		["drown", player.motor.swimming and player.motor.winded],
		["unwashed", now["unwashed"] and _day > 1],
		["sick", now["sick"]],
		["cold", now["heat"] < 0.6 and not player.motor.swimming],
		["swim", player.motor.swimming],
		["current", _depth(player) > 0.2],
		["rest", now["target"] == 3 and hour >= 1.0 and not now["resting"]],
		["resting", now["resting"]],
		["early", now["sheltered"] and hour < 0.9],
		["thirsty", now["thirst"] < 0.25],
		["hungry", now["hunger"] < 0.25],
		["drink", now["target"] == 2],
		["eat", now["target"] == 1],
		["den", hour > 0.7 and not now["sheltered"]],
		["wet", now["wet"] and hour >= 1.0 and not now["sheltered"]],
		["run", _time > 20.0 and not now["sheltered"] and _flapped == 0.0],
		["crouch", _time > 45.0 and not now["sheltered"]],
	]
	for check: Array in checks:
		if check[1]:
			_say(check[0])
			if _line_age == 0.0:
				return


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		_pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		_pad = false
	if not _ready_to_play or _pilot != null:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_looked = 0.0
		_yaw -= event.relative.x * MOUSE_SPEED
		_tilt(-event.relative.y * MOUSE_SPEED * 0.8)
	elif event is InputEventMouseButton and event.pressed:
		var step := 0.0
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			step = 0.9
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			step = 1.1
		if step > 0.0:
			_reach = clampf(_reach * step, 1.6, 9.0)
	elif event.is_action_pressed("creature_jump") and not _finished:
		player.jump()
	elif event.is_action_pressed("creature_call"):
		player.cry("call")
