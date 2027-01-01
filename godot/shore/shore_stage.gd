extends Node3D
## L'âge de la créature : la première nuit sur la rive (spec 008, version minimale). Le paysage,
## la météo, le corps et le son existent ailleurs ; ici on les fait vivre ensemble. Les règles
## sont dans `core_sim::shore` : on lui dit où sont les corps, elle répond, on montre.
##
## Arguments : `--autoplay` (pilote), `--haste` (abrège le jour), `--hour=N` (0 départ,
## 1 crépuscule, 2 nuit), `--prowl` (chasseuse tout près),
## `--sky=clear|rain|snow|storm|thunder|fog`.

signal opened
signal saved
signal ended(won: bool, title: String, lead: String, rows: Array)
signal counted(what: String)
signal spoke(words: String, danger: bool)
signal shot_wanted(title: String, wait: float)
## Chargement de la rive : part faite (0 à 1) et libellé de l'étape en cours, pour le rideau.
signal loading_progress(ratio: float, label: String)

const TramePassage := preload("res://game/trame_passage.gd")
const Robe := preload("res://editor/trame_robe.gd")
const BroodView := preload("res://shore/brood_view.gd")
const ShoreCamera := preload("res://shore/shore_camera.gd")
const ShoreSenses := preload("res://shore/shore_senses.gd")
const Climate := preload("res://weather/climate.gd")
const Bindings := preload("res://ui/bindings.gd")
const Controls := preload("res://shore/controls.gd")
const Creature := preload("res://locomotion/creature.gd")
const DayLight := preload("res://shore/day_light.gd")
const Den := preload("res://shore/den.gd")
const FlightPilot := preload("res://shore/flight_pilot.gd")
const Land := preload("res://shore/landscape_stage.gd")
const Lines := preload("res://shore/shore_lines.gd")
const Looks := preload("res://creature/scripts/skin_presets.gd")
const Pilot := preload("res://shore/shore_pilot.gd")
const ShoreCast := preload("res://shore/shore_cast.gd")
const ShoreDeal := preload("res://shore/shore_deal.gd")
const ShoreWarm := preload("res://shore/shore_warm.gd")
const Underwater := preload("res://shore/underwater.gd")
const AirFeel := preload("res://shore/air_feel.gd")
const NightSky := preload("res://shore/night_sky.gd")
const Omens := preload("res://shore/shore_omens.gd")
const ShoreMeal := preload("res://shore/shore_meal.gd")
const OrphanDrive := preload("res://shore/orphan_drive.gd")
const ShoreGrass := preload("res://shore/shore_grass.gd")
const Critters := preload("res://shore/shore_critters.gd")
const Mounds := preload("res://shore/shore_mounds.gd")
const Feeding := preload("res://shore/shore_feeding.gd")
const Contact := preload("res://shore/shore_contact.gd")
const ShorePlaces := preload("res://shore/shore_places.gd")
const ObstacleWalk := preload("res://shore/obstacle_walk.gd")
## Avec `--haste`, combien de secondes attendre la chasseuse avant d'abréger le jour quand même.
const HASTE_PATIENCE := 100.0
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
## Secondes entre le tubercule sorti de terre et le premier coup de dents.
const CHEW_AFTER_DIG := 1.0
const SUNRISE_SECONDS := 7.0
const STARTING := {"beater": 152.0, "retort": 94.0, "garner": 72.0, "ember": 54.0}
## Ordre des sortes d'organites (`OrganelleKind`).
const KINDS: Array[String] = ["beater", "retort", "garner", "ember"]
## Après un heurt contre un arbre, le même ne ralentit pas deux fois de suite.
const BUMP_AGAIN := 0.8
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
## Ce qu'on attend au plus une portée, puis les peaux des petits, en ms.
const LITTER_LATEST := 30_000
## Repos avant de poser le premier petit, puis entre deux, en secondes.
const NEST_FIRST := 2.0
const NEST_GAP := 1.5

## Partie à ouvrir ou à reprendre, et arguments du jeu : posés avant l'entrée dans l'arbre.
var state := {}
var options := {}
## Le guide parle ; coupé dans les options.
var talks := true

var land: Land
## Les corps parmi les solides du décor.
var solids: ObstacleWalk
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
var _hud := KeyHud.new()
var _pilot: Pilot
var _ready_to_play := false
## Un chasseur a-t-il déjà prévenu dans cette partie ? Seul `--haste` s'en sert.
var _met := false
var _start := Vector2.ZERO
var _lair := Vector2.ZERO
var _camera: ShoreCamera
var _shake := 0.0
var _pad := false
var _wet := {}
var _plants := {}
var _air := {}
var _line_rank := 0
var _line_age := INF
var _line_times := {}
var _since_save := 0.0
## Piqué au stick : armé une fois l'avant et l'arrière relâchés en vol.
var _stick_pitch := false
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
var _nest_wait := NEST_FIRST
var _brooding := false
var _family := 0
var _genome := {}
var _was_up := false
## Sons du corps : ce qu'il faisait à l'image d'avant.
var _was_under := false
var _was_flying := false
var _was_tuck := 0.0
var _was_beat := 0.0
## Trempé par une nage, et couché : pour s'ébrouer et se poser une seule fois.
var _drenched := false
var _was_resting := false
## Les petits poussent encore.
var _laying := false
## La Donne de la partie, les corps de l'Affût et de l'Aplomb, leurs terrains.
var _deal := ShoreDeal.new()
var _cast: ShoreCast
var _grounds: Array = []
## Les plantes du jour, parmi celles du paysage.
var _today: Array = []
## La Donne s'applique-t-elle à la journée ouverte ? Pas à une nuit commencée sans elle.
var _dealt := false
var _omens: Omens
var _meal: ShoreMeal
var _watch: ShoreSenses
var _critters: Critters
var _mounds: Mounds
var _table: Feeding
var _contact := Contact.new()
## La journée ouverte a-t-elle des mottes ? Pas une nuit commencée avant elles.
var _mounded := false
## Données du matin, gardées entre deux étapes du chargement.
var _morning := {}
var _load_ratio := 0.0
var _load_label := ""


func _ready() -> void:
	Controls.ensure()
	Bindings.apply()
	_day = int(state.get("day", 1))
	_contact.trace = options.has("trace-senses")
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
	(
		_deal
		. open(
			int(state.get("seed", "1")),
			# Sans lieu (lancement direct), le paysage prend les Rues Basses : la Donne aussi.
			str(state.get("site", "")) if state.get("site", "") else "low_streets",
			int(state.get("temper", 1)),
			bool(state.get("welcome", false))
		)
	)
	_cast = ShoreCast.new()
	_watch = ShoreSenses.new(self, LINE_SECONDS)
	land = Land.new()
	land.deferred_build = true
	add_child(land)
	_cast.land = land
	add_child(_cast)
	var loader := BakeLoader.new()
	# À part des durées du chargeur du jeu, qui réécrit les siennes en finissant.
	loader.timings_path = "user://cache/timings_shore.json"
	add_child(loader)
	land.build_steps(loader)
	_add_steps(loader)
	loader.step_started.connect(_on_load_step)
	loader.progress.connect(_on_load_ratio)
	await loader.run()
	loader.queue_free()
	# Pas avant : derrière le rideau, l'heure et la chasseuse ne courent pas.
	_ready_to_play = true
	opened.emit()


func _on_load_step(_id: StringName, label: String) -> void:
	_load_label = label
	loading_progress.emit(_load_ratio, _load_label)


func _on_load_ratio(ratio: float) -> void:
	_load_ratio = ratio
	loading_progress.emit(_load_ratio, _load_label)


## La suite du paysage : un corps par étape, pour que le rideau ne gèle pas.
func _add_steps(loader: BakeLoader) -> void:
	loader.add_step(&"shore.draw_runner", "Une chasseuse naît", 3.0, _step_draw_runner)
	var beasts: Array = []
	if ClassDB.class_has_method("ShoreSim", "set_cast") and _deal.is_drawn():
		beasts = ShoreCast.wanted(_deal)
	for kind: int in beasts:
		loader.add_step(
			StringName("shore.draw_%d" % kind),
			"Une autre bête naît",
			3.0,
			_step_draw_beast.bind(kind)
		)
	loader.add_step(&"shore.settle", "Le sol prend forme", 2.0, _step_settle)
	loader.add_step(&"shore.den", "Un abri sur l'autre rive", 4.0, _step_den)
	loader.add_step(&"shore.sky_day", "Le temps se lève", 5.0, _step_sky)
	loader.add_step(&"shore.skins", "Les peaux poussent", 3.0, _step_skins)
	loader.add_step(&"shore.day", "La journée se prépare", 2.0, _step_day)
	loader.add_step(&"shore.body_player", "Ton corps s'éveille", 3.0, _step_player)
	loader.add_step(&"shore.body_runner", "Quelque chose bouge", 1.0, _step_hunter)
	for kind: int in beasts:
		loader.add_step(
			StringName("shore.body_%d" % kind), "Quelque chose bouge", 2.0, _step_beast.bind(kind)
		)
	loader.add_step(&"shore.night", "La nuit attend son heure", 9.0, _step_night)
	loader.add_step(&"shore.first_look", "Premier regard", 10.0, _step_first_look)
	loader.add_step(&"shore.warmup", "Les couleurs se fixent", 5.0, _step_warmup)


func _step_draw_runner() -> void:
	var prey := _look(5, HUNTER_SIZE)
	prey["organs"] = "hunter"
	# Sa voix : la même à chaque reprise de la partie, propre à son genre.
	hunter.species_seed = _deal.body_seed(0, hash("hunter|%s|runner" % state.get("seed", "1")))
	if _deal.is_drawn() and ClassDB.class_has_method("FaunaSim", "hide"):
		var hide: Dictionary = ClassDB.class_call_static("FaunaSim", "hide", hunter.species_seed)
		prey = Looks.dyed(prey, hide)
		prey["organs"] = "hunter"
	var top: float = player.body.capabilities()["sprint"]
	hunter.grow(ShoreCast.recipe(_deal, 0, "hunter", top), prey)


func _step_draw_beast(kind: int) -> void:
	_cast.grow(kind, _deal, _look, player.body.capabilities()["sprint"])


func _step_settle() -> void:
	# Sans calcul GPU (sans fenêtre), le paysage ne finit jamais : la rive non plus.
	while not land.is_built():
		await get_tree().process_frame
	var leg: float = player.body.capabilities()["leg_length"]
	land.settle(leg, leg * 2.1)


func _step_den() -> void:
	# Une image entre deux morceaux, pour le rideau.
	_water = Underwater.new(self)
	add_child(_water)
	await get_tree().process_frame
	_feel = AirFeel.new(self)
	add_child(_feel)
	await get_tree().process_frame
	add_child(den)
	den.settle(land)
	await get_tree().process_frame
	den.furnish(land)
	# Les pierres retirées pour le gîte ne doivent plus arrêter personne.
	land.drop_cleared()


func _step_sky() -> void:
	_set_weather()
	_light = DayLight.new(land)


func _step_skins() -> void:
	while not (player.is_grown() and hunter.is_grown() and _cast.is_grown()):
		await get_tree().process_frame
	# Les corps de collision n'existent pour les rayons qu'après un pas de physique.
	await get_tree().physics_frame
	await get_tree().physics_frame


func _step_night() -> void:
	add_child(NightSky.new(self))
	await get_tree().process_frame
	var snow := Snow.new(self)
	snow.dug.connect(_ambience.snow_dig)
	snow.thrown.connect(_ambience.snow_throw)
	add_child(snow)


## Une seule image de jeu, pour que tout soit à sa place ; puis la vue se dessine, à l'arrêt.
func _step_first_look() -> void:
	_advance(1.0 / 60.0)
	for i in 20:
		await get_tree().process_frame


func _step_warmup(step: BakeStep) -> void:
	var warmup := ShaderWarmup.new()
	add_child(warmup)
	var total := ShoreWarm.collect(self, warmup) + int(land.warm_splash(warmup))
	step.set_total(total)
	var done := [0]
	warmup.progress.connect(
		func(now_done: int, _all: int) -> void:
			step.advance(now_done - done[0])
			done[0] = now_done
	)
	await warmup.run()
	print("SHORE: warmup %d pairs" % total)


func _exit_tree() -> void:
	_hud.queue_free()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Le paysage règle la vue à sa main ; l'eau et le globe la veulent neutre.
	VideoSettings.apply(get_viewport())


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
	var kept := {
		"age": "shore",
		"seed": str(state.get("seed", "1")),
		"site": str(state.get("site", "")),
		"cell": state.get("cell", ""),
		"day": _day + int(_won),
		"body": state.get("body", ""),
		"family": _family,
		"mercy": state.get("mercy", true),
		"hardy": state.get("hardy", false),
		"breathed": state.get("breathed", false),
		"shore": Marshalls.raw_to_base64(_sim.save()) if _sim != null and not _finished else "",
	}
	if _dealt:
		kept["deal"] = _deal.stamp()
	if _mounded:
		kept["mounds"] = true
	return kept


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
	_camera.face(player.motor.heading)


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
	if _laying or not _young.is_empty():
		return
	_laying = true
	var recipe := Marshalls.base64_to_raw(str(state.get("body", "")))
	if recipe.is_empty() or options.has("family"):
		var cell := Marshalls.base64_to_raw(str(state.get("cell", "")))
		recipe = CreatureBody.heir(cell)
		if options.has("family"):
			recipe = CreatureBody.sample(3 + _family)
	# Le fil vit dans `nest` : la rive quittée, il s'arrête avec lui.
	var nest := CreatureBody.new()
	nest.lay_litter(recipe, _sim.habits(), int(state.get("seed", "1")) + _day)
	var born: Variant = null
	var late := Time.get_ticks_msec() + LITTER_LATEST
	while born == null and Time.get_ticks_msec() < late:
		await get_tree().process_frame
		born = nest.litter_ready()
	# Rien n'est venu : pas de portée ce matin, la mère reste.
	_litter = born if born != null else []
	for young: Dictionary in _litter:
		var small := Creature.new()
		small.grow(young["recipe"], _coat())
		_young.append(small)
		# Une image entre deux petits : l'écran ne se fige pas.
		await get_tree().process_frame
	_laying = false


## Le matin, devant le gîte : on regarde les trois, on en garde un.
func _brood() -> void:
	_lay()
	while _laying:
		await get_tree().process_frame
	if _litter.is_empty():
		return
	# Au-delà, `_place_young` attend lui-même la peau.
	var late := Time.get_ticks_msec() + LITTER_LATEST
	for small in _young:
		# Posé pendant la nuit, il a déjà sa peau ; sinon, elle pousse peut-être encore.
		while not (small.is_inside_tree() or small.is_grown()) and Time.get_ticks_msec() < late:
			await get_tree().process_frame
	land.clear_brush(den.place + den.mouth * 4.2, 3.4)
	# Ceux que la nuit n'a pas eu le temps de préparer.
	while _holders.size() < _young.size():
		_place_young()
		await get_tree().process_frame
	for i in _young.size():
		_holders[i].show()
		_trace(_young[i])
	_brooding = true
	var view := BroodView.new(_litter, _young)
	if _pilot != null:
		view.alone = 6.0
		view.picked = _day % _litter.size()
	_hud.add_child(view)
	_hud._column.hide()
	shot_wanted.emit("12-portee", 3.0)
	# La portée appelle une fois, d'une seule gorge.
	_young[0].cry("brood")
	_heir = await view.chosen
	_young[_heir].cry("chosen")
	state["body"] = Marshalls.raw_to_base64(_litter[_heir]["recipe"])
	print("SHORE: hatchling %d kept, nature %d" % [_heir, _litter[_heir]["nature"]])
	view.queue_free()
	await get_tree().create_timer(0.8, false).timeout


## Pose le petit suivant sous son support, caché : `_brood` les montre ensemble à l'aube.
func _place_young() -> void:
	var i := _holders.size()
	var side := den.mouth.orthogonal()
	var apart := maxf(player.plan.hip_height * YOUNG * 3.6, 1.5)
	var at := den.place + den.mouth * 4.2 + side * apart * (i - (_young.size() - 1) * 0.5)
	at = land.free_near(at, player.plan.hip_height * YOUNG * 1.5)
	var holder := Node3D.new()
	# Réduit autour du point où il se tient : ses pieds restent au sol.
	var foot := Vector3(at.x, land.ground.height(at.x, at.y), at.y)
	holder.position = foot * (1.0 - YOUNG)
	holder.scale = Vector3.ONE * YOUNG
	# Un `setup` fige l'image 0,2 s : jamais plus d'un par image.
	holder.hide()
	add_child(holder)
	holder.add_child(_young[i])
	_young[i].setup(at, atan2(den.mouth.x, den.mouth.y) + 0.5)
	_lit(_young[i])
	_holders.append(holder)


## La nuit, tant que la mère dort au gîte, les corps de la portée se posent un à un, espacés.
## Nuit sautée ou trop courte : `_brood` fait le reste à l'aube.
func _nest(delta: float) -> void:
	if _finished or not now["resting"] or now["hour"] < 2.0:
		return
	if _laying or _holders.size() >= _young.size() or not _young[_holders.size()].is_grown():
		return
	_nest_wait -= delta
	if _nest_wait > 0.0:
		return
	_nest_wait = NEST_GAP
	_place_young()
	print("SHORE: young %d readied at night" % _holders.size())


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
		solids.forget(mother)
		if _traced():
			land.trail.remove_body(mother)
		mother.queue_free()
		player.rig.footfall.connect(_on_step.bind(player))
		_camera.fit(player)
		_was_flying = false
		_was_under = false
		_feel.queue_free()
		_feel = AirFeel.new(self)
		add_child(_feel)
	for holder in _holders:
		holder.queue_free()
	_holders.clear()
	_nest_wait = NEST_FIRST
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
	return Robe.apply(coat, Robe.of(state), HEIR_SIZES[_family])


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


func _step_day() -> void:
	var ground: Node3D = land.ground
	_start = Vector2(ground.river_x(START_Z) + ground.river_half(START_Z) + 1.2, START_Z)
	_start = land.free_near(_start, 0.6)
	_lair = Vector2(ground.river_x(48.0) + ground.river_half(48.0) + 22.0, 48.0)
	_lair = land.free_near(land.clear_of(_lair, 1.0), 1.0)
	solids = ObstacleWalk.new(land)
	add_child(solids)
	_cast.solids = solids
	_camera = ShoreCamera.new(land, den)
	for node in land.undergrowth.get_children():
		if node is MeshInstance3D:
			_plants[node.position] = node
	_ambience = AMBIENCE.instantiate()
	add_child(_ambience)
	_ambience.set_fauna_seed(int(state.get("seed", "1")))
	_ambience.connect_weather(land.weather.sky)
	_omens = Omens.new(self)
	add_child(_omens)
	_critters = Critters.new(self)
	add_child(_critters)
	_mounds = Mounds.new(self)
	add_child(_mounds)
	# Le repas s'affiche sur le HUD ; il suit ses propres images.
	_meal = ShoreMeal.new(self)
	_hud.add_child(_meal)
	_table = Feeding.new(self)


func _step_player() -> void:
	add_child(player)
	player.rig.footfall.connect(_on_step.bind(player))
	_trace(player)
	_camera.fit(player)
	var saved := Marshalls.base64_to_raw(str(state.get("shore", "")))
	# La journée se tire avec les allures du corps : avant de le poser.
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
	player.setup(solids.room_for(player, at), PI * 0.5)
	_morning = {"saved": saved, "sound": sound}


func _step_hunter() -> void:
	add_child(hunter)
	hunter.rig.footfall.connect(_on_step.bind(hunter))
	_trace(hunter)
	hunter.setup(_lair, 0.0)
	# La voix naît avec le corps, à son entrée dans l'arbre.
	if hunter._voice != null and hunter._voice.body != null:
		hunter._voice.set_genre(&"runner")
	_camera.face(player.motor.heading)
	var saved: PackedByteArray = _morning["saved"]
	_say("welcome" if saved.is_empty() else "resumed")
	print(
		(
			"SHORE: day %d, site %s, den %s, %d plants, resumed %s"
			% [
				_day,
				state.get("site", ""),
				den.place,
				_place["plants"].size(),
				not saved.is_empty() and _morning["sound"]
			]
		)
	)
	print("SHORE: heir %s" % player.body.capabilities())


func _step_beast(kind: int) -> void:
	if not _cast.kinds().has(kind):
		return
	_cast.set_up(kind, _lair)
	if kind == ShoreCast.AMBUSH:
		var beast := _cast.body_of(kind)
		beast.rig.footfall.connect(_on_step.bind(beast))
		_trace(beast)
	# La règle n'éveille que ce qui est dessiné.
	_give_cast()


func _begin_day(saved: PackedByteArray) -> bool:
	var able := player.body.capabilities()
	# Une nuit commencée sans la Donne (ancienne sauvegarde) finit avec ses plantes.
	_dealt = _deal.is_drawn() and (saved.is_empty() or state.has("deal"))
	var edibles: Array = land.undergrowth.edibles
	_today = edibles
	if _dealt:
		_today = _deal.pick_day(_day, edibles, _start, den.place, able["cruise"])
		_apply_weather()
	var spots := PackedVector2Array()
	var kinds := PackedByteArray()
	for entry: Array in _today:
		spots.append(Vector2(entry[0].x, entry[0].z))
		kinds.append(entry[1])
	var warm: float = land.weather.sky.director.base_temperature() + _deal.warmth()
	var cold := clampi(roundi(100.0 + (12.0 - warm) * 2.5), 70, 150) + 15 * (_day - 1)
	_place = {
		"seed": int(state.get("seed", "1")) + _day - 1,
		"den": den.place,
		"lair": _lair,
		"plants": spots,
		"kinds": kinds,
		"cold": cold,
		"day": _day,
		"temper": int(state.get("temper", 1)),
		"mercy": state.get("mercy", true),
		"hardy": state.get("hardy", false),
	}
	_place.merge({"walk": able["walk"], "cruise": able["cruise"], "safe_fall": able["safe_fall"]})
	# La règle refuse une sauvegarde au nombre de mottes différent : pas de mottes à une nuit
	# commencée sans elles.
	_mounded = saved.is_empty() or state.has("mounds")
	var mounds := PackedVector2Array()
	if _mounded:
		mounds = ShorePlaces.mounds(land, _place["seed"], _start, den.place)
		_place["mounds"] = mounds
		# Une terre soulevée est meuble : c'est la vitesse en sol tendre qui compte.
		_place["dig"] = able["dig_soft"]
	_sim = ClassDB.instantiate("ShoreSim")
	# Les cachettes de l'eau n'ont de sens que si l'Affût tiré a un corps à montrer.
	if _cast.kinds().has(ShoreCast.AMBUSH):
		_place["pools"] = ShoreDeal.pools(land)
	var sound: bool = _sim.begin(_place, saved)
	_give_cast()
	_omens.morning()
	# Le corps composé par la Trame, à redonner après chaque `begin` ; l'étoffe restante, le premier
	# matin seulement.
	var fresh := saved.is_empty() and _day == 1
	var apply := Callable(TramePassage, "apply")
	var given: Array = [_sim, state.get("trame", {}), able.get("senses", {}), fresh]
	# La carcasse du jour, dès que `trame_passage.gd` sait la recevoir.
	if apply.get_argument_count() > given.size():
		given.append(_omens.carrion_places())
	apply.callv(given)
	now = _sim.state()
	now["target"] = 0
	_show_bare()
	_meal.morning()
	_mounds.morning(mounds)
	_table.reset()
	_critters.morning()
	return sound


## Les chasseurs de la partie, à redonner après chaque `begin`.
func _give_cast() -> void:
	if not _dealt or not _sim.has_method("set_cast"):
		return
	if _grounds.is_empty():
		_grounds = ShoreDeal.grounds(land)
	var ambush := _cast.is_drawn(ShoreCast.AMBUSH)
	var sky := _cast.is_drawn(ShoreCast.SKY)
	if not _sim.set_cast(_deal.cast(_grounds, ambush, sky)):
		push_error("SHORE: set_cast refused")


func _put(body: Creature, at: Vector2, heading: float) -> void:
	body.move_to(solids.room_for(body, at), heading)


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
	OrphanDrive.ensure(hunter)
	_carry(hunter, delta)
	_cast.drive(now.get("beasts", []), player, delta)
	solids.lay()
	_voice_wings()
	if _brooding:
		for i in _young.size():
			_young[i].rig.look_target = land.walker.camera.global_position
			_young[i].advance(delta)
	if not _finished:
		var grass := _grass_around()
		_sim.look(player.motor.forward(), grass)
		now = _sim.tick(_senses(), delta)
		_contact.note(&"grass", grass)
		_contact.tally(_time, "mood %d" % now["mood"])
		for event: Dictionary in _sim.events():
			_hear(event)
	_nest(delta)
	_follow_weather()
	if _finished and _won:
		_sunrise = minf(_sunrise + delta / SUNRISE_SECONDS, 1.0)
	_light.apply(now["hour"], _sunrise)
	den.daylight(_light.night)
	# Ce que le corps domine n'arrête pas l'œil : monté sur un bloc, la vue reste derrière lui.
	land.sight_floor = player.motor.height + player.plan.hip_height * ObstacleWalk.Rule.STRIDE
	_move_camera(delta)
	land.sight_floor = -INF
	_water.watch(delta, _light.night)
	_feel.follow(delta)
	_show(delta)
	_advise(delta)
	_since_save += delta
	if _since_save > SAVE_EVERY and now["mood"] < 3 and not _finished:
		_since_save = 0.0
		saved.emit()
	if options.has("haste") and not _finished:
		# Le jour n'est abrégé qu'une fois la chasseuse passée (ou trop attendue) : son répit du
		# premier matin dure 45 s, un parcours abrégé ne la croisait jamais.
		var seen := _met or _time > HASTE_PATIENCE
		if _time > 24.0 and seen and now["mood"] in [0, 5] and now["hour"] < 0.8:
			_sim.force_hour(0.8)
		elif now["sheltered"] and now["hour"] < 0.97:
			_sim.force_hour(0.97)


## L'herbe qui entoure le corps, pour la règle : rien en vol ni dans l'eau.
func _grass_around() -> float:
	var able := player.motor
	if able.air == Creature.Motor.Air.FLIGHT or able.swimming or able.under:
		return 0.0
	return Contact.grass_height(land, able.position)


func _senses() -> Dictionary:
	var able := player.motor
	var up := able.air == Creature.Motor.Air.FLIGHT
	var leapt := up and not _was_up
	_was_up = up
	var fall: float = player.body.take_fall()
	# Garde-fou (retour de Tom, 22/12) : une chute comptée alors que le corps est passé sous le
	# relief est un défaut du sol, pas un saut. Elle ne blesse pas.
	if fall > 0.0 and able.height < land.ground.height(able.position.x, able.position.y) - 0.3:
		print("SHORE: fall under the relief ignored (%.1f)" % fall)
		fall = 0.0
	var sky: RefCounted = land.weather.sky.director.state
	return {
		# L'eau amortit ; la terre, non.
		"fall": fall if land.depth_at(able.position) < 0.3 else 0.0,
		"leapt": leapt,
		"altitude": able.altitude,
		"under": able.under,
		"cover": land.tree_gap(able.position) < 2.4,
		"warmth": sky.temperature + _deal.warmth(),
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
		_table.stop()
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
	else:
		var stick := Controls.stick(
			"swim_left", "swim_right", "swim_up", "swim_down", "dead_move", 1.2
		)
		# Relatif à la caméra : pousser vers le haut éloigne la créature de l'écran.
		var ahead := Vector2(-sin(_camera.yaw), -cos(_camera.yaw))
		push = Vector2(cos(_camera.yaw), -sin(_camera.yaw)) * stick.x - ahead * stick.y
		fast = _held("creature_run")
		_camera.look_pad(delta)
		_steer_height(stick.y)
		if _stick_pitch:
			# L'avant et l'arrière pilotent la hauteur : le corps, lui, garde son élan devant.
			push = Vector2(cos(_camera.yaw), -sin(_camera.yaw)) * stick.x + ahead * stick.length()
	var busy: bool = now["target"] != 0 and _acting() and push.length() < 0.3
	player.wish = Vector2.ZERO if busy else push.limit_length(1.0)
	var pace := lerpf(able.walk_speed, able.cruise_speed, 0.5)
	if fast:
		pace = able.top_speed
	elif _held("creature_crouch"):
		pace = able.walk_speed * 0.55
	player.wish_speed = pace * push.length() * float(now["pace"])
	player.rig.look_target = Vector3.INF
	if busy and now["target"] in [1, 2, 4]:
		var spot := able.position + able.forward() * 0.6
		player.rig.look_target = Vector3(spot.x, land.ground.height(spot.x, spot.y), spot.y)
	_table.drive(delta, _acting(), push)


## Tenir « bondir » : ouvrir les voiles, battre, monter ; dans l'eau, remonter. « Se baisser »
## pique en vol et plonge dans l'eau. Relâcher tout : planer.
func _steer_height(lean: float) -> void:
	var able := player.motor
	# Réglage « en vol, pousser en avant fait piquer » : sans retourner l'élan du décollage.
	if not able.flying or not Controls.option("invert_y_flight", false):
		_stick_pitch = false
	elif absf(lean) < 0.2:
		_stick_pitch = true
	player.flap = _held("creature_jump")
	var sink := able.flying or able.swimming or able.under
	var climb := float(player.flap) - float(sink and _held("creature_crouch"))
	player.climb = clampf(climb + (lean if _stick_pitch else 0.0), -1.0, 1.0)


## La règle dit l'humeur et le but ; les allures viennent du corps de la chasseuse.
func _drive_hunter() -> void:
	var able := hunter.motor
	var goal: Vector2 = now["goal"]
	var to := goal - able.position
	var paces := [able.walk_speed, 0.0, able.cruise_speed * 0.85, 0.0]
	paces.append_array([able.top_speed * float(now["fierce"]), 3.2])
	hunter.wish_speed = paces[now["mood"]]
	# Partie de loin, elle vient au trot : au pas, on ne la croiserait jamais.
	if now["mood"] == 0 and now.get("hunter_eager", false):
		hunter.wish_speed = able.cruise_speed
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
	var fall := Vector2(body.motor.speed, body.motor.rise).length()
	var deep := _depth(body)
	body.body.set_water(deep)
	# L'eau se donne aussi à un corps en vol : il peut s'y poser ou y plonger.
	var wet := land.depth_at(at) > 0.02
	body.water_level = land.water_level(at.y) if wet else -INF
	body.bed_level = land.ground.height(at.x, at.y) + solids.lift(body)
	var walk: ObstacleWalk.Walk = solids.guide(body, delta, body != player)
	if deep > 0.02:
		body.body.drift(land.current_at(at), delta)
	if body == player:
		var able := player.motor
		if able.air == Creature.Motor.Air.GROUND and not able.swimming:
			var matter := ObstacleWalk.Rule.matter(walk.by) if walk.by != null else &"pierre"
			_contact.rub(
				_ambience,
				walk.aim,
				walk.touched(),
				able.forward(),
				walk.speed,
				able.mass,
				delta,
				matter
			)
		else:
			_contact.lift()
	if body.motor.flying:
		_meet_trees(body, delta)
		_gusts(body)
	var aloft := body.motor.air == Creature.Motor.Air.FLIGHT
	var sinking := absf(body.motor.rise)
	body.advance(delta)
	var in_water := _depth(body) > 0.06
	var flew := body.motor.air == Creature.Motor.Air.FLIGHT
	var entered: bool = in_water and not _wet.get(body, false)
	var left: bool = not in_water and _wet.get(body, false) and flew
	if entered:
		var surface := Vector3(at.x, land.water_level(at.y), at.y)
		var force := clampf(body.motor.speed / 5.0, 0.1, 1.0)
		land.splash(surface, force)
		if body != player or not body.motor.under:
			_ambience.footstep("eau", body.motor.mass * (1.0 + 3.0 * force))
	elif left:
		land.splash(Vector3(at.x, land.water_level(at.y), at.y), 0.45)
		if body != player:
			_ambience.footstep("eau", body.motor.mass * 1.5)
	_wet[body] = in_water
	if body == player:
		_voice_water(left, fall)
		_voice_ground(aloft and not flew and not in_water, sinking)


## Ce que le corps fait à la terre ferme : le choc d'un atterrissage, puis s'ébrouer au sec.
func _voice_ground(touched: bool, sinking: float) -> void:
	var able := player.motor
	if touched:
		_ambience.land(able.mass, sinking)
	if able.swimming or able.under:
		_drenched = true
	elif _drenched and able.air == Creature.Motor.Air.GROUND and _depth(player) < 0.02:
		_drenched = false
		_ambience.shake(able.mass)
	if (
		able.air == Creature.Motor.Air.GROUND
		and not able.swimming
		and _ambience.has_method("brush")
		and ShoreGrass.tall(land, able.position)
	):
		_ambience.brush(able.speed)


## La surface passée : plongeon, sortie d'un bond, et la première inspiration de la partie.
func _voice_water(leapt_out: bool, speed: float) -> void:
	var under: bool = player.motor.under
	if under != _was_under or leapt_out:
		_ambience.dive(under, maxf(speed, absf(player.motor.rise)))
	if _was_under and not under and not state.get("breathed", false):
		_ambience.first_breath()
		state["breathed"] = true
	_was_under = under


## Les voiles : un son par battement, la toile qui claque, l'air d'un plané.
func _voice_wings() -> void:
	var able := player.motor
	var flying: bool = able.flying and not _finished
	var opened_sails := flying and not _was_flying
	var pulled_out := flying and _was_tuck > 0.5 and able.tuck <= 0.5
	if opened_sails or pulled_out:
		_ambience.wing(&"snap", clampf(able.airspeed / 12.0, 0.3, 1.0))
	elif flying and able.flap > 0.3 and able.beat < _was_beat - 0.5:
		_ambience.wing(&"beat", able.flap)
	var gliding := flying and able.flap < 0.2 and able.tuck < 0.3
	_ambience.set_glide(clampf(able.airspeed / 12.0, 0.2, 1.0) if gliding else 0.0)
	_was_flying = flying
	_was_tuck = able.tuck
	_was_beat = able.beat


## En vol : le relief arrête, les arbres se contournent de justesse ou se heurtent.
func _meet_trees(body: Creature, delta: float) -> void:
	var able := body.motor
	var at := able.position
	var under: float = land.ground.height(at.x, at.y) + solids.lift(body)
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
	return maxf(land.depth_at(body.motor.position) - solids.lift(body), 0.0)


func _on_step(at: Vector3, _normal: Vector3, yaw: float, radius: float, body: Creature) -> void:
	var flat := Vector2(at.x, at.z)
	var deep := land.depth_at(flat)
	var sky: RefCounted = land.weather.sky.director.state
	var surface := "herbe"
	if deep > 0.015:
		surface = "eau"
		land.trail.ripple(flat, maxf(radius * 1.6, 0.05), -0.55)
	elif _traced():
		# L'empreinte est écrite par le moteur de traces, qui sait aussi la matière.
		surface = String(land.trail.matter_at(at))
	else:
		# Le paysage compte le cap depuis -Z.
		land.trail.step(flat, yaw + PI, radius * 3.2)
		if sky.snow_depth > 0.02:
			surface = "neige"
		elif land.ground.sample(flat.x, flat.y).w > 0.5:
			surface = "pierre"
		elif sky.wetness > 0.5 or land.shore_gap(flat) < 1.2:
			surface = "boue"
	var away := 0.0 if body == player else flat.distance_to(player.motor.position)
	if away < 25.0:
		# Le point de pose : une patte qui tressaute sur place ne resonne pas.
		_ambience.footstep(surface, body.motor.mass / (1.0 + away * 0.4), -1.0, -1, at)
		_contact.note(&"step", away)


## Le moteur de traces du paysage est-il là ?
func _traced() -> bool:
	return land.trail != null and land.trail.has_method("add_body")


func _trace(body: Creature) -> void:
	if _traced():
		land.trail.add_body(body)


# --- Météo et image ---


## Le temps du matin selon la Donne du jour.
func _apply_weather() -> void:
	var sky: Node3D = land.weather.sky
	var director: Node = sky.director
	director._rng.seed = _deal.today["weather"]["seed"]
	var kind: String = options.get("sky", "")
	if kind.is_empty():
		kind = _deal.pick_weather(director)
	director.state.temperature = director.base_temperature() + _deal.warmth()
	sky.force(kind, true)
	if _ambience != null and _ambience.has_method("announce"):
		for event: StringName in ShoreDeal.SOUNDS.values():
			_ambience.announce(event, 0.0)
	print("SHORE: deal weather %s, %.0f C" % [kind, director.state.temperature])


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
		"wx_river": sky.river_rise + _omens.shift,
	}
	var moved := _air.is_empty()
	for key: String in values:
		moved = moved or absf(values[key] - _air[key]) > 0.02
	if moved:
		_air = values
		land._on_weather(values)
		_light.take_day()
	_ambience.set_water_distance(land.shore_gap(player.motor.position))
	# La nuit a ses bêtes : seule la chasse les fait taire.
	_ambience.animals = now["mood"] < 3
	_ambience.set_night(_light.night)


## La caméra cadre seule (`shore_camera.gd`) : on ne lui passe que le corps et l'état.
func _move_camera(delta: float) -> void:
	var beast := _cast.body_of(_cast.striking())
	var threat: Creature = beast if beast != null else hunter
	if threat != null and threat.plan != null:
		var at := threat.motor.position
		var tall: float = threat.plan.hip_height * 2.0
		_camera.peek_at(at, tall, now["mood"] in [3, 4] or beast != null)
	_camera.follow(delta, player, now["resting"], _brooding, _pilot != null, _time, _shake)
	_shake = maxf(_shake - delta * 1.8, 0.0)


func _show(_delta: float) -> void:
	_hud.show_state(now, player.motor.breath, player.motor.lungs)
	if now.get("drowning", 0.0) > 0.0 and _time >= _choke_at and not _finished:
		_choke_at = _time + CHOKE_EVERY
		player.cry("pain")
		_ambience.footstep("eau", 30.0)
	_breathe()
	if now["resting"] and not _was_resting:
		_ambience.lie_down(player.motor.mass)
	_was_resting = now["resting"]
	# Sans anneau à l'écran, le corps le dit déjà : il grelotte, halète, ses lueurs pâlissent.
	player.shiver = clampf((0.65 - now["heat"]) / 0.5, 0.0, 1.0)
	player.parched = clampf((0.6 - now["thirst"]) / 0.5, 0.0, 1.0)
	player.glow(clampf(now["hunger"] / 0.6, 0.2, 1.0))
	(
		player
		. set_voice_state(
			{
				"hunger": 1.0 - now["hunger"],
				"cold": 1.0 - now["heat"],
				"fatigue": 1.0 - player.motor.breath,
				"fear": 1.0 if now["mood"] in [3, 4] else 0.0,
			}
		)
	)
	_watch.show()
	var angle := INF
	var beast := _cast.body_of(_cast.striking())
	if (now["mood"] in [3, 4] or beast != null) and not _finished:
		var threat: Creature = beast if beast != null else hunter
		var way := (threat.motor.position - player.motor.position).normalized()
		var seen := _camera.seen_yaw()
		angle = Vector2(-sin(seen), -cos(seen)).angle_to(way)
	_hud.threaten(angle)
	if _ambience.has_method("set_tension"):
		_ambience.set_tension(0.0 if angle == INF else 1.0)


## Le souffle entendu suit l'effort, au rythme que le corps montre (`creature.gd`).
func _breathe() -> void:
	var able := player.motor
	var effort := clampf(able.speed / able.top_speed, 0.0, 1.0)
	if able.flying:
		effort = able.flap
	effort = maxf(effort, maxf(1.0 - able.breath, player.parched * 0.85))
	var rate := lerpf(1.6, 9.0, effort) / sqrt(player.plan.hip_height) / TAU
	_ambience.set_breath(rate, 0.12 + 0.88 * effort, player.shiver)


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
	var shown := {}
	for i in _today.size():
		shown[_today[i][0]] = not bare.has(i)
	for entry: Array in land.undergrowth.edibles:
		var node: Node3D = _plants.get(entry[0])
		if node != null:
			node.visible = shown.get(entry[0], false)


# --- Événements et guide ---


func _hear(event: Dictionary) -> void:
	match int(event["type"]):
		ShoreSim.ATE:
			_table.ate()
			_show_bare()
			_meal.heard(int(event["detail"]))
			shot_wanted.emit("08-manger", 0.1)
		ShoreSim.DUG:
			# Le tubercule sort d'abord (`unearth`), on le croque ensuite. Le relais meurt avec la scène.
			var later := create_tween()
			later.tween_interval(CHEW_AFTER_DIG)
			later.tween_callback(_chew_dug)
			_mounds.held = _table.has_gesture()
			_mounds.dug_now()
			_say("dug")
			shot_wanted.emit("08-creuser", 0.3)
		ShoreSim.DRANK:
			_table.drank()
			land.trail.ripple(player.motor.position, 0.12, -0.4)
			shot_wanted.emit("07-boire", 1.2)
		ShoreSim.WARNED:
			_met = true
			_cry_of(int(event["detail"]), "alert")
			_say(["warned", "warned_ambush", "warned_sky"][int(event["detail"])])
			_camera.peek(2.8)
			shot_wanted.emit("09-chasseuse", 1.3)
		ShoreSim.CHARGED:
			_cry_of(int(event["detail"]), "call")
			_say("charged")
			_camera.peek(2.2)
			shot_wanted.emit("09-charge", 1.0)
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
			_announce_tomorrow()
			_omens.dusk()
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


func _chew_dug() -> void:
	_table.take_tuber()
	_contact.note(&"chew_dug", _time)


func _cry_of(kind: int, emotion: String) -> void:
	var body: Creature = hunter if kind == 0 else _cast.body_of(kind)
	if body != null:
		body.cry(emotion)


## Ce que demain apporte s'entend dès le soir.
func _announce_tomorrow() -> void:
	var event := _deal.tomorrow_sound()
	if _dealt and event != &"" and _ambience.has_method("announce"):
		_ambience.announce(event, 0.5)


## La première mort de la partie, rattrapée : on repart sur place, et on sait pourquoi.
func _spare(cause: int) -> void:
	state["mercy"] = false
	player.cry("pain")
	_shake = 1.0
	_hud.hurt()
	if player.motor.swimming or player.motor.under:
		_put(player, _nearest_bank(player.motor.position), player.motor.heading)
		_camera.snap()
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
	var words := Lines.text(id, _pad)
	spoke.emit(words, line["rank"] == 3)
	if options.has("autoplay"):
		print("SHORE: %5.1f s  %s" % [_time, words])


## Le vol et la plongée, au moment où le geste sert : une ligne, et sa touche en bas.
func _coach(delta: float) -> String:
	var able := player.motor
	var flies := able.flight in ["Flap", "Hover", "Burst"]
	# Des voiles sans muscle : elles planent, elles ne battent pas.
	var sails := able.flight == "Glide"
	if able.flying:
		_flapped += delta * float(able.flap > 0.5)
		_glided += delta * float(able.flap < 0.2 and able.tuck < 0.3)
		_stooped = _stooped or able.tuck > 0.5
	_dived = _dived or able.under
	if able.under:
		return "under"
	if able.swimming:
		return "" if _dived else "dive"
	if not (flies or sails) or now["sheltered"]:
		return ""
	if able.flying:
		if able.breath < 0.25:
			return "spent"
		if land.weather.sky.director.state.rain > 0.5:
			return "foul"
		if flies and _flapped < 2.5:
			return "flap"
		if _glided < 2.5:
			return "glide"
		return "stoop" if not _stooped and able.altitude > 5.0 else ""
	return _first_flight(flies)


## Pas encore volé : le décollage, puis les ailes une fois en l'air.
func _first_flight(flies: bool) -> String:
	if _flapped > 0.0 or _glided > 0.0:
		return ""
	if player.motor.air == Creature.Motor.Air.FLIGHT:
		return "flap" if flies else "sail"
	if _time <= 5.0:
		return ""
	return "wings" if flies else "sail"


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
		["dig", now["target"] == 4],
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


## Quel périphérique parle : vu avant que l'interface ne garde l'appui pour elle.
func _input(event: InputEvent) -> void:
	var tilted := event is InputEventJoypadMotion and absf(event.axis_value) > 0.5
	if event is InputEventJoypadButton or tilted:
		_pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		_pad = false


func _unhandled_input(event: InputEvent) -> void:
	if not _ready_to_play or _pilot != null:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_camera.look_mouse(event.relative)
	elif event is InputEventMouseButton and event.pressed:
		var step := 0.0
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			step = 0.9
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			step = 1.1
		if step > 0.0:
			_camera.zoom(step)
	elif event.is_action_pressed("creature_jump") and not _finished:
		player.jump()
	elif event.is_action_pressed("creature_call"):
		player.cry("call")


## Les pastilles de l'affichage montrent les touches réassignées.
class KeyHud:
	extends "res://shore/shore_hud.gd"

	func _names(step: Array) -> Array:
		var action: String = Lines.CAPS.get(step[0], "")
		if action.is_empty():
			return step
		return [Bindings.key_name(action), Bindings.pad_name(action)]
