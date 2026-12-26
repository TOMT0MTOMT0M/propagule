extends Node3D
## Survivre dans le monde ouvert : ce nœud réunit la règle (`WildSim`, en Rust), l'affichage, les
## gestes, les plantes, le gîte, l'heure et la mort. Aucune règle ici
## (`docs/systemes/vivre-dans-le-monde.md`). Sans `WildSim`, il ne fait rien et le monde reste celui
## d'avant.
##
## `ShoreFeeding` (la bouche de la rive) lit ce nœud comme il lit la rive : `player`, `land`, `now`,
## `state`, `solids`, `_mounds`, `_ambience`, `_contact`, `_time`, `_say`.
##
## `--life=<dossier>` : pilote de preuve (`open_life_proof.gd`).

const Bindings := preload("res://ui/bindings.gd")
const Chips := preload("res://game/chips.gd")
const Creature := preload("res://locomotion/creature.gd")
const Den := preload("res://shore/den.gd")
const Fonts := preload("res://ui/fonts.gd")
const Mounds := preload("res://shore/shore_mounds.gd")
const OpenDen := preload("res://world/open_den.gd")
const OpenTable := preload("res://world/open_table.gd")
const Stage := preload("res://shore/shore_stage.gd")
const Undergrowth := preload("res://landscape/undergrowth.gd")
const Veil := preload("res://game/death_veil.gd")

const THEME := preload("res://ui/membrane_theme.tres")
const Proof := preload("res://world/open_life_proof.gd")
## Une sauvegarde dont la vie ne se lit plus est gardée à côté, sous ce nom.
const SPOILED := ".abimee"
## Une vie d'une autre planète (`open_world.gd`, `_on_this_planet`).
const MOVED := "Le monde a changé : tu repars de ton lieu de naissance."
const DESIGN_HEIGHT := 1080.0
## Rayon où les plantes existent, et au-delà duquel on les rend (m).
const SEEN := 90.0
const LOST := 130.0
## Plantes toutes semées à cette distance avant d'ouvrir (m).
const LAID := 45.0
## On ouvre sans les plantes qui manquent si aucune n'arrive pendant tant de temps (ms).
const PATIENCE := 5000
const ROOTS := 5
const FORMS := ["berry", "shoot", "cap"]
const SHAPES := 3
## Sous cette part, la soif montre l'eau ; à partir de cette heure, le soir montre le gîte.
const DRY := 0.45
const LATE := 0.75
## Sous cette part, l'eau se cherche chaque seconde : le repère est prêt avant d'être montré.
const THIRSTY := 0.5
const TOLD := 7.0
## Durée minimale d'une phrase quand une autre attend (s).
const LEAST := 2.0
## Allure tapie, en part de la marche ; attente avant de pouvoir se relever (s).
const LOW_PACE := 0.6
const FALLEN := 1.6
## Un corps reposé ailleurs touche le sol : pendant ce temps, ce choc n'est pas une chute (s).
const SETTLING := 1.5
## Un arbre à moins de tant met à couvert (m) : ni pluie ni soleil, et moins froid.
const SHADE := 2.4
const CAUSES := [
	"Une chasseuse t'a rattrapée.",
	"La faim t'a emportée. Des plantes poussent partout où le sol est vivant.",
	"La soif t'a emportée. Le repère bleu mène à l'eau douce la plus proche.",
	"Le froid t'a emportée. Un gîte garde la chaleur jusqu'à l'aube.",
	"À bout de souffle, tu as coulé.",
	"Une bête t'a prise au bord de l'eau.",
	"Une bête est tombée du ciel.",
	"La chute était trop haute pour ce corps.",
	"La chaleur t'a emportée. L'ombre et l'eau rafraîchissent.",
	"La maladie t'a emportée. Les pousses et le repos la soignent.",
	"Une bête t'a tuée.",
]


## Ce que la bouche demande au paysage de la rive, répondu avec les lacs du monde ouvert.
class Scene:
	extends Node3D

	var ground: Node3D
	var trail: Node
	var _land: Node3D
	var _lakes: Node3D

	func _init(land: Node3D, lakes: Node3D) -> void:
		_land = land
		_lakes = lakes
		ground = land.ground
		trail = land.trail

	func level_at(at: Vector2) -> float:
		return maxf(_land.water_level(at.y), _lakes.level_at(at))

	func depth_at(at: Vector2) -> float:
		return maxf(level_at(at) - ground.height(at.x, at.y), 0.0)


## Rien à déterrer, à noter ni à contourner pour l'instant : les appels de la rive sans effet.
class Idle:
	var held := false

	func tuber() -> Vector3:
		return Vector3.INF

	func bitten() -> void:
		pass

	func chewed(_part: float) -> void:
		pass

	func gone() -> void:
		pass

	func note(_what: StringName, _value: float) -> void:
		pass

	func blocks(_body: Creature, _spot: Vector2) -> bool:
		return false


## L'herbe absente (`--no-grass`) n'a pas de liste de matières vivantes.
class Bare:
	extends Node3D
	var living: Array[ShaderMaterial] = []


var player: Creature
var land: Scene
## Dernier état rendu par la règle ; vide sans partie.
var now := {}
var state := {}
var options := {}
var solids := Idle.new()
## Touche tenue par le pilote de preuve.
var held := false
## Codes des événements déjà vus, pour la preuve.
var heard := {}
## Appelé à chaque image avec la place et le couvert dits à la règle, pour la preuve.
var witness := Callable()

var _mounds := Idle.new()
var _contact := Idle.new()
var _ambience: Node
var _time := 0.0
var _world: Node3D
var _sim: RefCounted
var _place := {}
## Le but du repère (mm) et la hauteur du sol à cette place, lue une fois.
var _goal := Vector2i.MAX
var _goal_level := 0.0
var _den: OpenDen
var _site := {}
var _table: OpenTable
var _layer := CanvasLayer.new()
var _root := Control.new()
var _hud: Stage.KeyHud
var _notice := Chips.new([&"notice"] as Array[StringName], Control.SIZE_SHRINK_CENTER)
var _veil := Veil.new()
var _told_until := 0.0
var _queue: Array[String] = []
## Numéro de carré -> ses plantes ; numéro de plante -> nœud dessiné, et place dans le monde (mm).
var _squares := {}
var _wanted := PackedInt32Array()
var _plants := {}
var _places := {}
var _kinds := {}
var _meshes := {}
var _skins := {}
var _since_look := INF
var _water := Vector2i.ZERO
var _water_gap := INF
var _water_sought := false
var _dead_since := -1.0
## À dire sous le voile à une vie morte pendant que le monde changeait.
var _news := ""
var _rising := false
var _settled_at := SETTLING


## `home` : le lieu de naissance (mm) ; `kept` : la vie sauvée, en base64, ou vide.
func open(world: Node3D, home: Vector2i, kept: String) -> void:
	if not ClassDB.class_exists("WildSim"):
		push_warning("OPEN LIFE: WildSim is missing from the bridge, nothing to survive")
		return
	_world = world
	options = world.options
	player = world.player
	var source: RefCounted = world.land.ground.source
	var sim: RefCounted = ClassDB.instantiate("WildSim")
	_site = sim.call("den_site", source, home)
	_place = _body_told(world.get("build"))
	var bytes := Marshalls.base64_to_raw(kept) if not kept.is_empty() else PackedByteArray()
	# Une seule fois : la vie relue ensuite est déjà de cette planète.
	var moved: bool = world._moved > 0 and not bytes.is_empty()
	var sound: bool = sim.call("open", source, _place.merged({"moved": moved}), bytes)
	if not sim.call("is_open"):
		push_warning("OPEN LIFE: the life did not open, nothing to survive")
		return
	if not kept.is_empty() and (not sound or bytes.is_empty()):
		# Une vie illisible gardée plus tôt n'est jamais recouverte.
		var safe: bool = world._file.put_aside(SPOILED)
		var told := "kept in %s%s" % [world._save, SPOILED] if safe else "not kept"
		push_warning("OPEN LIFE: unreadable life, %s, a new one begins" % told)
	_sim = sim
	land = Scene.new(world.land, world._lakes)
	add_child(land)
	_ambience = world._sound.ambience()
	_table = OpenTable.new(self)
	_den = OpenDen.new(world.land, world._den)
	add_child(_den)
	_grow_forms()
	_show_layer()
	now = _sim.call("state")
	await _sow_around()
	_raise_den()
	world._light.runs = true
	_tell_day()
	var opening := "Mange, bois, et trouve ton gîte avant la nuit."
	if moved and sound:
		opening = MOVED
		_news = MOVED if now["over"] else ""
	_say_words(opening if kept.is_empty() else "Jour %d. %s" % [_sim.call("day"), opening])
	if options.has("life"):
		add_child(Proof.new(self, options["life"]))
	print("OPEN LIFE: open, day %d, den at %s" % [_sim.call("day"), _sim.call("den")])
	if moved and sound:
		print("OPEN LIFE: this life comes from planet %d, back to its birthplace" % world._moved)


## Ce que la règle doit savoir du corps et de son gîte. `build` : ce que la phase cellule a donné à la
## lignée, si le monde le porte ; il ne vaut que pour son corps.
func _body_told(build: Variant = null) -> Dictionary:
	var able: Dictionary = player.body.capabilities()
	var told := {
		"home": _site["at"],
		"walk": able.get("walk", player.motor.walk_speed),
		"cruise": able.get("cruise", player.motor.cruise_speed),
		"safe_fall": able.get("safe_fall", 0.0),
		"senses": able.get("senses", {}),
	}
	if build is Dictionary:
		for key: String in ["senses", "upkeep", "temper"]:
			if build.has(key):
				told[key] = build[key]
	return told


## Le corps vient d'être reposé ailleurs.
func settle() -> void:
	_settled_at = _time + SETTLING
	# Ce qui entourait l'ancienne place ne sert plus : on cherche dès l'image suivante.
	_wanted = PackedInt32Array()
	_since_look = INF


## Menu de debug : la même vie dans un autre corps, avec ses allures et sa bouche.
func wear(fresh: Creature) -> void:
	if _sim == null:
		return
	_table.stop()
	player = fresh
	_place = _body_told()
	_sim.call("open", _world.land.ground.source, _place, _sim.call("save"))
	_table = OpenTable.new(self)
	settle()
	# La règle relue ne connaît plus les plantes déjà dessinées.
	for square: int in _squares:
		_sim.call("plants", square)
	_refresh_plants()


## L'heure de la règle, de 0 à 3 ; 0 sans partie.
func hour() -> float:
	return now.get("hour", 0.0)


func is_resting() -> bool:
	return now.get("resting", false)


## La vie en base64, pour la sauvegarde du monde.
func saved() -> String:
	return Marshalls.raw_to_base64(_sim.call("save")) if _sim != null else ""


func acting() -> bool:
	return held or Input.is_action_pressed("creature_act")


## Après la poussée du joueur, avant que le corps avance.
func drive(delta: float) -> void:
	if _sim == null or now.is_empty():
		return
	if now["over"] or (now["resting"] and acting()):
		player.wish = Vector2.ZERO
		player.wish_speed = 0.0
		_table.stop()
		return
	# Dans l'eau, la touche plonge : elle ne ralentit pas.
	var wet := player.motor.swimming or player.motor.under
	if Input.is_action_pressed("creature_crouch") and not wet:
		player.wish_speed = minf(player.wish_speed, player.motor.walk_speed * LOW_PACE)
	player.wish_speed *= float(now.get("pace", 1.0))
	_table.drive(delta, acting(), player.wish)


## Une image, après le corps.
func follow(delta: float) -> void:
	if _sim == null:
		return
	_time += delta
	now = _sim.call("tick", _senses(), delta)
	if now.is_empty():
		return
	for event: Dictionary in _sim.call("events"):
		_hear(event)
	_since_look += delta
	if _since_look > 1.0:
		_since_look = 0.0
		_look_around()
	_sow_one()
	_den.follow(player.motor.position, _world._light.night)
	_show()
	var herds: Node3D = _world._herds
	herds.night = _world._light.night
	if herds._sim != null and herds._sim.has_method("set_prey"):
		var hurt: bool = now["wounded"] or now["limping"]
		herds._sim.call("set_prey", now["safe"], hurt, now["night"])
	if now["over"]:
		_lie(delta)


## L'origine a bougé.
func recentre() -> void:
	if _sim == null:
		return
	_table.stop()
	_den.recentre()
	_want(_wanted)
	# Une plante garde sa place dans le monde, donc sa hauteur : seul le repère a glissé.
	for id: int in _plants:
		var local := _den.to_local_place(_places[id])
		_plants[id].position = Vector3(local.x, _plants[id].position.y, local.y)


func _senses() -> Dictionary:
	var able := player.motor
	# Pas encore de météo dans le monde ouvert : ciel clair.
	var sky: Node = _world.land.weather.sky
	var air: RefCounted = sky.director.state if sky != null else null
	var cloud: float = air.cloud if air != null else 0.0
	var deep := land.depth_at(able.position)
	var fall: float = player.body.take_fall()
	var shade := false
	if _world._trunks != null:
		shade = _world._trunks.shelters(able.position, SHADE)
	elif _world.land.woods != null:
		shade = not _world.land.woods.obstacles(able.position, SHADE).is_empty()
	if witness.is_valid():
		witness.call(able.position, shade)
	return {
		"player": _world.place_mm(),
		"speed": able.speed,
		"running": able.speed > able.cruise_speed * 1.05,
		"airborne": able.air == Creature.Motor.Air.FLIGHT,
		"flying": able.flying,
		"crouching": Input.is_action_pressed("creature_crouch"),
		# En vol, l'eau survolée ne mouille ni ne cache.
		"depth": 0.0 if able.air == Creature.Motor.Air.FLIGHT else deep,
		"swimming": able.swimming,
		"winded": able.winded,
		"acting": acting(),
		"raining": air != null and air.rain > 0.25,
		"cover": shade,
		# L'eau amortit ; la terre, non.
		"fall": fall if deep < 0.3 and _time >= _settled_at else 0.0,
		"sun": (1.0 - clampf(cloud, 0.0, 1.0)) * (1.0 - _world._light.night),
	}


func _hear(event: Dictionary) -> void:
	var kind: int = event["type"]
	heard[kind] = heard.get(kind, 0) + 1
	match kind:
		0:
			_table.ate()
		1:
			_table.drank()
		5:
			_hud.hurt()
			player.cry("pain")
		6:
			_say_words("Le soir tombe. Rentre à ton gîte.")
		7:
			_say_words("La nuit est là. Au gîte, tiens %s pour dormir." % _key())
		8:
			if hour() >= 1.0:
				_say_words("À l'abri. Tiens %s pour dormir jusqu'à l'aube." % _key())
		9:
			_die(event["detail"], event["by"])
		10:
			_refresh_plants()
			_tell_day()
			_world._write()
			_say_words("Jour %d. Les plantes ont repoussé." % event["detail"])
		11:
			_say_words(_cause(event["detail"], event["by"]) + " Pour cette fois, tu te relèves.")
		12:
			_say_words("La chute t'a blessée. Mange, bois et repose-toi.")
		13:
			_say_words("Tu as trop chaud. Cherche l'ombre ou l'eau.")
		14:
			_say_words("Cette eau est sale : elle peut rendre malade.")
		15:
			_say_words("Tu es malade. Les pousses et le repos soignent.")
		16:
			_say_words("Tu es guérie.")
		19:
			_show_plant(event["detail"])
		20:
			_say_words("L'eau est salée : elle donne soif.")


func _key() -> String:
	return "%s ou %s" % [Bindings.key_name("creature_act"), Bindings.pad_name("creature_act")]


func _tell_day() -> void:
	_hud.day = _sim.call("day")
	var herds: RefCounted = _world._herds._sim
	if herds != null:
		herds.call("set_day", _sim.call("day"))


# --- Les coups et la mort ---


## Une bête vient de toucher (`open_herds.gd`).
func _on_struck(species: int, _id: int) -> void:
	_sim.call("strike", species, _beast(species).get("gap", 0))


func _beast(species: int) -> Dictionary:
	var herds: RefCounted = _world._herds._sim
	return herds.call("body", species) if herds != null and species >= 0 else {}


func _cause(cause: int, by: int) -> String:
	var beast := _beast(by)
	if beast.is_empty():
		return CAUSES[cause]
	var mass := roundi(beast["mass_g"] / 1000.0)
	var who: String = beast.get("name", "bête")
	return "Une %s t'a eue : %d pattes, %d kg." % [who, beast["legs"], mass]


func _die(cause: int, by: int) -> void:
	player.cry("pain")
	_table.stop()
	_queue.clear()
	_told_until = 0.0
	_dead_since = _time
	var told := _cause(cause, by) if _news.is_empty() else _cause(cause, by) + "\n" + _news
	_news = ""
	_veil.fall(told, "%s : te relever à ton gîte" % _key())
	_veil._title.text = "Morte au jour %d" % _sim.call("day")


func _lie(_delta: float) -> void:
	if _dead_since < 0.0:
		# Une partie relue après une mort.
		_die(now["cause"], now["killer"])
	if (
		_time - _dead_since > FALLEN
		and not _rising
		and Input.is_action_just_pressed("creature_act")
	):
		rise()


## Se relever au gîte ; le monde, lui, n'a pas reculé.
func rise() -> void:
	_rising = true
	if _sim.call("retry"):
		var way: float = _site["mouth"]
		await _world.travel(Vector2(_sim.call("den")) / 1000.0, PI * 0.5 - way)
		_raise_den()
	_dead_since = -1.0
	now = _sim.call("state")
	_since_look = INF
	_rising = false
	_veil.lift("De retour au gîte")
	_world._write()


# --- Le gîte ---


## Le gîte se pose quand le sol est là, une seule fois.
func _raise_den() -> void:
	if _den.den.get_parent() == null:
		var local := _den.to_local_place(_site["at"])
		var ground: Node3D = land.ground
		if not ground._under(local.x, local.y).is_empty():
			_den.build(_site["at"], _site["mouth"])


# --- Les plantes ---


func _grow_forms() -> void:
	var maker := Undergrowth.new()
	maker._ground = land.ground
	var cover: Node3D = _world.land._cover
	var bare := Bare.new()
	maker._cover = cover if "living" in cover else bare
	maker._rng.seed = 7300
	for kind in FORMS.size():
		var made: Array[ArrayMesh] = []
		for i in SHAPES:
			made.append(maker._with_lods(maker._food(FORMS[kind], i)))
		_meshes[kind] = made
	var berry := maker._material(-1, 0.25, 0.15)
	berry.shader = load("res://props/plant.gdshader")
	berry.set_shader_parameter("bloom", 1.0)
	var cap := maker._material(-1, 0.0, 0.35)
	cap.shader = load("res://props/toadstool.gdshader")
	_skins = {0: berry, 1: maker._material(-1, 0.3, 0.45), 2: cap}
	_meshes[ROOTS] = [Mounds._tuft_mesh()] as Array[ArrayMesh]
	_meshes[&"heap"] = Mounds._heap_mesh()
	maker.free()
	bare.free()


func _look_around() -> void:
	_raise_den()
	var here: Vector2i = _world.place_mm()
	var seen: PackedInt32Array = _sim.call("squares", here, SEEN)
	if seen != _wanted:
		_want(seen)
	var near := {}
	for square: int in _sim.call("squares", here, LOST):
		near[square] = true
	for square: int in _squares.keys():
		if not near.has(square):
			for id: int in _squares[square]:
				_plants[id].queue_free()
				_plants.erase(id)
				_places.erase(id)
			_squares.erase(square)
	if _water_sought and now["thirst"] >= THIRSTY:
		return
	_water_sought = true
	var water: Dictionary = _sim.call("nearest_water", here, 4000.0)
	_water_gap = water.get("gap", INF)
	_water = water.get("at", Vector2i.ZERO)


## Les carrés à semer, du plus proche au plus lointain, dits au fil du pont. Le redire jette ce qu'il
## préparait.
func _want(squares: PackedInt32Array) -> void:
	_wanted = squares
	# Un pont d'avant le fil sème dans `plants`.
	if _sim.has_method("sow"):
		_sim.call("sow", squares)


## Dessine un carré au plus par image, quand le fil l'a semé. Vrai tant qu'il en manque : un carré qui
## tarde ne retient pas les suivants.
func _sow_one() -> bool:
	var late := false
	for square in _wanted:
		if _squares.has(square):
			continue
		var sown: Variant = _sim.call("plants", square)
		if sown == null:
			late = true
			continue
		var ids: Array[int] = []
		for plant: Dictionary in sown:
			var id: int = plant["id"]
			ids.append(id)
			_places[id] = plant["at"]
			_kinds[id] = plant["kind"]
			_plants[id] = _draw_plant(id, plant["kind"])
			_seat(id)
			_show_plant(id)
		_squares[square] = ids
		return true
	return late


func _sow_around() -> void:
	_look_around()
	var all := _wanted
	_want(_sim.call("squares", _world.place_mm(), LAID))
	var count := _squares.size()
	var since := Time.get_ticks_msec()
	while _sow_one():
		if _squares.size() > count:
			count = _squares.size()
			since = Time.get_ticks_msec()
		elif Time.get_ticks_msec() - since > PATIENCE:
			push_error("OPEN LIFE: some plants never came, opening without them")
			break
		await get_tree().process_frame
	_want(all)


func _draw_plant(id: int, kind: int) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var shapes: Array[ArrayMesh] = _meshes.get(kind, _meshes[1])
	node.mesh = shapes[id % shapes.size()]
	node.material_override = _skins.get(kind)
	node.rotation.y = fmod(id * 2.39996, TAU)
	node.scale = Vector3.ONE * (1.0 + 0.2 * sin(id * 1.7))
	node.visibility_range_end = LOST
	if kind == ROOTS:
		var heap := MeshInstance3D.new()
		heap.mesh = _meshes[&"heap"]
		heap.position.y = -0.12
		node.add_child(heap)
	add_child(node)
	return node


func _seat(id: int) -> void:
	var at: Vector2i = _places[id]
	var local := _den.to_local_place(at)
	var level: float = land.ground.source.call("height_mm", at.x, at.y) / 1000.0
	var lift := 0.12 if _kinds[id] == ROOTS else 0.0
	_plants[id].position = Vector3(local.x, level + lift, local.y)


func _show_plant(id: int) -> void:
	if _plants.has(id):
		_plants[id].visible = _sim.call("bites_left", id) > 0


func _refresh_plants() -> void:
	for id: int in _plants:
		_show_plant(id)


## La plante la plus proche que la bouche atteint, comme `ShoreFeeding._food`.
func food_at_hand() -> Array:
	var here := player.motor.position
	var gap: float = _sim.call("mouth_reach") + 0.05
	var best: Array = []
	for id: int in _plants:
		var node: MeshInstance3D = _plants[id]
		var far := here.distance_to(Vector2(node.position.x, node.position.z))
		if node.visible and far <= gap:
			gap = far
			best = [id, &"tendre", node.position, node]
	return best


# --- L'écran ---


func _show_layer() -> void:
	Fonts.dress(THEME)
	_layer.layer = 19
	_root.theme = THEME
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_layer)
	_layer.add_child(_root)
	_hud = Stage.KeyHud.new()
	for part: Control in [_veil, _hud, _notice]:
		_root.add_child(part)
	_notice.steady()
	get_viewport().size_changed.connect(_fit)
	_fit()
	if _world._herds.has_signal("struck"):
		_world._herds.connect("struck", _on_struck)


func _fit() -> void:
	var size := get_viewport().get_visible_rect().size
	var part := size.y / DESIGN_HEIGHT
	_root.scale = Vector2.ONE * part
	_root.size = size / part


func _show() -> void:
	_hud.visible = not now["over"]
	_hud.show_state(now, player.motor.breath, player.motor.lungs)
	player.shiver = clampf((0.65 - now["heat"]) / 0.5, 0.0, 1.0)
	player.parched = clampf((0.6 - now["thirst"]) / 0.5, 0.0, 1.0)
	player.glow(clampf(now["hunger"] / 0.6, 0.2, 1.0))
	_point()
	if _time > _told_until:
		var words: String = _queue.pop_front() if not _queue.is_empty() else ""
		_notice.say(&"notice", words)
		if not words.is_empty():
			_told_until = _time + TOLD
	_notice.position = Vector2((_root.size.x - _notice.size.x) * 0.5, 34.0)


## Le repère : le gîte dès que le soir vient, sinon l'eau quand la soif monte.
func _point() -> void:
	var goal := Vector2i.ZERO
	var words := ""
	if hour() >= LATE and not now["sheltered"]:
		goal = _site["at"]
		words = "Gîte"
	elif now["thirst"] < DRY and is_finite(_water_gap) and now.get("target", 0) != 2:
		goal = _water
		words = "Eau"
	if words.is_empty():
		_hud.point(Vector2.INF, "")
		return
	var local := _den.to_local_place(goal)
	var gap := roundi(player.motor.position.distance_to(local))
	if goal != _goal:
		_goal = goal
		_goal_level = land.ground.source.call("height_mm", goal.x, goal.y) / 1000.0
	var spot := Vector3(local.x, _goal_level + 1.5, local.y)
	_hud.point(_on_screen(spot), "%s, %d m" % [words, gap])


## Hors champ, le repère glisse au bord de l'écran.
func _on_screen(at: Vector3) -> Vector2:
	var camera := get_viewport().get_camera_3d()
	var room := _root.size
	var spot := camera.unproject_position(at) / _root.scale
	if camera.is_position_behind(at):
		var side := camera.global_basis.x.dot(at - camera.global_position)
		spot = Vector2(room.x if side > 0.0 else 0.0, room.y * 0.45)
	return spot.clamp(Vector2(90.0, 120.0), room - Vector2(90.0, 210.0))


## La dernière nouvelle passe devant : une phrase en retard dirait la nuit en plein jour.
func _say_words(words: String) -> void:
	_queue = [words]
	_told_until = minf(_told_until, _time + LEAST)


## La bouche n'atteint pas : la seule phrase que `ShoreFeeding` demande.
func _say(_id: String) -> void:
	_say_words("Trop loin pour ta bouche : approche-toi encore.")
