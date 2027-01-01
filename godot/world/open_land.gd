extends "res://shore/landscape_stage.gd"
## Le paysage du monde continu : la lumière, le ciel, la météo et la passe d'image de la rive, tels
## quels, sur le sol qui défile, l'herbe (`open_cover.gd`) et les bois (`landscape/trees/open_woods.gd`). Ni eau, ni
## pierres : leurs places sont tenues par `Nothing`, qui répond aux mêmes appels sans rien faire. Les lots suivants de la spec 017 les
## remplaceront un à un.

const OpenGround := preload("res://world/open_ground.gd")
const OpenCover := preload("res://world/open_cover.gd")
const Rebase := preload("res://world/rebase.gd")
const OpenWoods := preload("res://landscape/trees/open_woods.gd")
const TreeSpecies := preload("res://landscape/trees/species.gd")
const GroundBake := preload("res://landscape/gpu_bake.gd")
## Couches de la pile des matières : jusqu'au sable (11).
const MATS := 13
const STAGES_HERE := [
	[&"open.matter", "Les matières", 4.0, &"_stage_matter"],
	[&"open.ground", "Le relief", 11.0, &"_stage_ground"],
	[&"open.trees", "Les arbres", 14.0, &"_stage_trees"],
	[&"open.clouds", "Le ciel", 1.0, &"_stage_clouds"],
	[&"open.light", "La lumière", 2.0, &"_stage_water"],
	[&"open.weather", "Le temps qu'il fait", 4.0, &"_stage_weather"],
]


## Une part du décor que le ruban n'a pas encore.
class Nothing:
	extends Node3D

	var active := false
	var clear := 0.0
	var rise := 0.0
	var blockers: Array[Vector3] = []
	var obstacles := Obstacles.new()
	var _lods: Array = []

	func set_quality(..._rest: Array) -> void:
		pass

	func set_geometry(..._rest: Array) -> void:
		pass

	func set_scale_factor(..._rest: Array) -> void:
		pass

	func follow(_eye: Vector3) -> void:
		pass

	func advance(..._rest: Array) -> void:
		pass

	func body(..._rest: Array) -> void:
		pass

	func step(..._rest: Array) -> void:
		pass

	func burst(..._rest: Array) -> void:
		pass

	func warm(_warmup: Node) -> int:
		return 0

	func flow_at(_at: Vector3) -> Vector3:
		return Vector3.ZERO


## Les traces au sol de la rive. Leur carte se répète au pas de sa fenêtre : arrondi à une part
## entière du pas de recentrage, ce pas laisse chaque empreinte où elle est.
class OpenTrail:
	extends "res://landscape/trail.gd"

	const Soil := preload("res://world/soil.gd")
	## Fenêtre des traces (m) et côté de la carte (points) : 11,7 mm par point, et une piste qu'on suit
	## à 20 m derrière soi.
	const WIDEST := 48.0
	const MAP := 4096
	## Ligne de `Footprints.SOILS` pour chaque identifiant de `soil.gd`, dans l'ordre.
	const ROWS: Array[StringName] = [
		&"eau", &"sable", &"boue", &"vase", &"galets", &"galets", &"pierre", &"mousse",
		&"herbe", &"herbe", &"herbe", &"terre_seche", &"cendre", &"neige", &"pierre", &"mousse",
		&"herbe", &"mousse",
	]

	func _init() -> void:
		traces.res = MAP

	func advance(at: Vector2, _window: float, delta: float) -> void:
		var step := OpenGround.STEP
		super(at, step / roundf(step / WIDEST) / TRACES_SHARE, delta)

	## La matière d'une empreinte vient du type de sol, pas des sons de pas ; la terre nue d'un temps
	## sec est ferme.
	func soil_at(position: Vector3) -> StringName:
		var kind: int = get_parent().ground.soil.kind_at(Vector2(position.x, position.z))
		if kind == Soil.BARE_EARTH:
			var sky := _sky()
			if sky == null or sky.wetness < 0.15:
				return &"terre_seche"
		return ROWS[kind]


## Graine du monde, à poser avant `build_steps`.
var world_seed := 1
## Les bois ; `null` avec `--no-woods`.
var woods: OpenWoods
var _nothing := Nothing.new()


func _ready() -> void:
	add_child(_nothing)


func build_steps(loader: BakeLoader) -> void:
	for stage: Array in STAGES_HERE:
		loader.add_step(stage[0], stage[1], stage[2], _run_stage.bind(stage[3]))


## Aucun calcul graphique (sans fenêtre) : le monde ne se construira pas.
func is_blind() -> bool:
	return _blind


func _find_site() -> StringName:
	return Place.FALLBACK


## Les matières de la rive, et celles que seul le monde ouvert montre.
func _stage_matter(step: BakeStep) -> void:
	GroundBake.least_mats = MATS
	await super(step)
	GroundBake.least_mats = 0


func _stage_ground(_step: BakeStep) -> void:
	ground = OpenGround.new()
	add_child(ground)
	_blind = not ground.build(world_seed, _solids[0], _solids[1])
	if _blind:
		return
	trail = OpenTrail.new()
	add_child(trail)
	trail.bind(ground.near_material)
	_remains = _nothing
	_cover = _nothing
	if not "--no-grass" in OS.get_cmdline_user_args():
		_cover = OpenCover.new()
		add_child(_cover)
		_cover.build(ground, trail, _plants[0], _plants[1], null)
	_features = _nothing
	river = _nothing
	undergrowth = _nothing
	_splash = _nothing


## Les seize essences et leurs photographies ; le semis vient avec chaque morceau (`plant`).
func _stage_trees(step: BakeStep) -> void:
	if "--no-woods" in OS.get_cmdline_user_args():
		return
	TreeSpecies.plants(_plants[0], _plants[1])
	woods = OpenWoods.new()
	add_child(woods)
	woods.setup(ground, world_seed)
	var start := Time.get_ticks_msec()
	await woods.grow(step.set_total, step.advance)
	print("OPEN WORLD: trees ready in %d ms" % (Time.get_ticks_msec() - start))


## Les bois se sèment avec le sol, à partir de la prochaine demande. `home` : la naissance (mm).
func plant(home: Vector2i) -> void:
	if woods != null:
		ground.plant(woods, home)


## La voûte fixe adoucie, du même texte que les nuages en marche.
func _soft_clouds() -> bool:
	return true


## La brume en nappes suivait le lit de la rivière : elle attend l'eau.
func _light(clouds: ImageTexture) -> void:
	super(clouds)
	for child in get_children():
		if child is FogVolume:
			child.queue_free()


## `day_light.gd` et la météo écrivent dans cette matière ; la mer la porte (`open_sea.gd`).
func _add_water(_layers: Texture2DArray, _detail: Texture2DArray) -> void:
	_water = ShaderMaterial.new()
	if _sky_bake != null:
		_sky_bake.bind(_water)


func _stage_weather(_step: BakeStep) -> void:
	weather = WeatherHook.new()
	add_child(weather)
	weather.changed.connect(_on_weather)
	walker.process_mode = Node.PROCESS_MODE_INHERIT
	set_quality(_quality)
	set_creature_scale(layers.scale)
	weather.apply(_weather)
	print("OPEN WORLD: land ready %d ms, quality %s" % [_elapsed(), PROFILES[_quality].name])


func set_quality(index: int) -> void:
	super(index)
	# La variante n'a pas de fichier : `_tile_hex` ne la reconnaît pas.
	ground.near_material.set_shader_parameter("hex_tiling", _hex)
	if woods != null:
		woods.stock.tell_shade_map(_profile.shadow, _sun.directional_shadow_mode)


## À appeler une fois construit, comme sur la rive ; la collision vient du sol lui-même.
func settle(leg: float, length: float) -> void:
	walker.stand_aside()
	weather.set_process_unhandled_key_input(false)
	set_creature_scale(clampf(log(length / 0.06) / log(200.0), 0.0, 1.0))
	_float_depth = leg * HULL


## Pose l'origine avant que rien ne soit dessiné.
func anchor_at(anchor: Vector2i) -> void:
	if woods != null:
		woods.recentre(anchor - ground.anchor)
	ground.anchor = anchor


## Le décor suit l'origine : sol, collision, caméra, mise au point, flou de bougé. Le soleil n'a pas
## de place, et aucune particule n'existe encore ici.
func recentre(by: Vector2i, moved: Rebase) -> void:
	var shift := Vector3(by.x, 0.0, by.y) * OpenGround.STEP
	ground.recentre(by)
	if woods != null:
		woods.recentre(by)
	walker.global_position -= shift
	walker.camera.global_position -= shift
	moved.apply(_focus)
	moved.apply(trail)
	moved.apply(trail.traces)
	# L'objectif compare la vue à celle de l'image d'avant.
	_optics._before.origin -= shift
	_optics._subject_before -= shift
