extends Node3D
## La planète d'une graine, de l'espace au sol : ses données, son maillage, son ciel et l'œil qui la
## regarde. Le satellite et l'écran « Où naître ? » la montrent tous les deux.
## Ordre : régler les propriétés, `open()`, puis à chaque image `read()` ; quand il rend `true`,
## régler `orbit` et appeler `show_planet()`.

const Orbit := preload("res://satellite/orbit.gd")
const PlanetData := preload("res://satellite/planet_data.gd")
const PlanetMesh := preload("res://satellite/planet_mesh.gd")
const GroundShader := preload("res://satellite/shaders/ground.gdshader")
const SkyShader := preload("res://satellite/shaders/sky.gdshader")
const GpuBake := preload("res://landscape/gpu_bake.gd")
## Les nuages s'effacent entre ces deux altitudes.
const CLOUDS := Vector2(3500.0, 9000.0)


## Prépare sur disque les matières et les feuilles du monde ouvert pendant que la planète se calcule : au
## premier lancement, elles figeaient l'entrée 6 à 8 s. Accroché à la racine : quitter l'écran ne l'attend
## pas, seule la fermeture du jeu l'attend.
class WorldMatters:
	extends Node

	const NAME := "WorldMatters"
	## Les demandes d'`open_land.gd` et de `landscape_proof.gd` : premier motif, couches, dossier,
	## couches lues. Si l'une change, celle d'ici ne sert plus à rien, sans autre dommage.
	## `least_mats` n'est pas touché : le nombre passe en argument, aucun fil ne se gêne.
	const WANTED := [
		[0, 13, 1024, "mat", [0, 2, 3, 4, 5, 7]], [16, 6, 1024, "leaf", [0, 1, 2, 3, 4, 5]]
	]

	var _thread := Thread.new()
	var _stop := false

	static func start(under: Node) -> void:
		if under.has_node(NAME) or RenderingServer.get_rendering_device() == null:
			return
		var node := WorldMatters.new()
		node.name = NAME
		node.process_mode = Node.PROCESS_MODE_ALWAYS
		under.add_child.call_deferred(node)

	func _ready() -> void:
		_thread.start(_bake, Thread.PRIORITY_LOW)

	func _process(_delta: float) -> void:
		if not _thread.is_alive():
			queue_free()

	func _exit_tree() -> void:
		_stop = true
		if _thread.is_started():
			_thread.wait_to_finish()

	func _bake() -> void:
		var bake := DiskBake.new()
		for one: Array in WANTED:
			if not _stop:
				bake.callv("texture_arrays", one)
		bake.dispose()


## Le même calcul, pour le disque seul : ce qui y est déjà ne se relit pas.
class DiskBake:
	extends GpuBake

	func _load_images(path: String, count: int, res: int) -> Array[Image]:
		var images: Array[Image] = []
		var file := FileAccess.open(path, FileAccess.READ)
		var size := Image.create_empty(res, res, true, Image.FORMAT_RGBA8).get_data().size()
		if is_instance_valid(file) and file.get_length() == size * count:
			for _i in count:
				images.append(Image.create_empty(1, 1, false, Image.FORMAT_RGBA8))
		return images


var orbit := Orbit.new()
var data := PlanetData.new()
var camera := Camera3D.new()
var clouds := 0.0
## Altitude des nuages (m) ; leur carte, si l'écran a la sienne (`globe/weather.gd`), et sa dérive (m).
var cloud_high := 820.0
var cloud_map: Texture2D
var cloud_drift := 0.0
## Exposition, et éclat des étoiles.
var film_gain := 1.75
var star_gain := 1.0
## Champ de vue, en degrés.
var fov := Orbit.FOV
## Lit le détail d'une image plusieurs fois plus grande (contrôle des étages fins).
var fineness := 1.0
## L'altitude suit le sol visé : INF aussitôt, sinon part rattrapée par seconde ; 0, elle part de la mer.
var floor_pace := INF
## Œil posé par l'appelant (film d'ouverture), dans le repère du point visé, à la place
## de celui d'`orbit`.
var free_eye := false
var eye := Transform3D.IDENTITY
## Décalage de l'œil vers la droite (m) : la planète glisse à gauche.
var aside := 0.0
## Vers le soleil, dans le repère de l'œil. Nul : le soleil suit `orbit.hour`.
var sun_from_eye := Vector3.ZERO
## Nuit éclairée par la lune et le vivant : 0 nuit vraie, 1 écran d'ouverture.
var moon := 0.0
## Lueur au sol : place (m, monde), rayon (m) et force.
var glow_spot := Vector2.ZERO
var glow_size := 1.0
var glow_power := 0.0

var _mesh := PlanetMesh.new()
var _ground := ShaderMaterial.new()
var _sky := ShaderMaterial.new()
var _idle_turn := 0.0
## Image où la planète a commencé à se dessiner à vide ; -1 : fini.
var _warm_from := -1


## Lance le calcul de la planète et monte la scène. `false` : le pont ne sait pas la calculer.
func open(world_seed: int, crowns := 1.0, view_mode := 0) -> bool:
	_ground.shader = GroundShader
	_sky.shader = SkyShader
	_ground.set_shader_parameter("crowns", crowns)
	_ground.set_shader_parameter("view_mode", view_mode)
	var good: bool = data.open(world_seed)
	_build()
	if good and is_inside_tree():
		WorldMatters.start(get_tree().root)
	return good


## Rendue à la fin du nœud, pas à sa sortie de l'arbre : le globe passe sa planète au film.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_ground.shader = null
		_sky.shader = null
		data.close()


## Avance la lecture de la planète. `true` : elle peut se montrer.
func read() -> bool:
	if _warm_from >= 0 and Engine.get_frames_drawn() > _warm_from + 1:
		_mesh.visible = false
		_warm_from = -1
	if data.map == null:
		return false
	if not data.ready:
		if not data.read_map():
			return false
		orbit.floor_level = 0.0 if floor_pace == 0.0 else _shown_level(orbit.x, orbit.y)
	return true


func _build() -> void:
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = Color.BLACK
	air.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world := WorldEnvironment.new()
	world.environment = air
	add_child(world)
	camera.fov = fov
	camera.far = 5e5
	add_child(camera)
	camera.make_current()
	add_child(_mesh)
	_mesh.build(_ground)
	# Dessinée deux images à vide, toutes les mailles réduites à un point : la carte graphique prépare la
	# matière du sol pendant l'attente, pas quand la planète apparaît.
	for grid: MeshInstance3D in _mesh.get_children():
		grid.set_instance_shader_parameter("ring", Vector4(0.0, 0.0, 0.0, PlanetMesh.HALF))
	_warm_from = Engine.get_frames_drawn()
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var back := MeshInstance3D.new()
	back.mesh = quad
	back.material_override = _sky
	back.custom_aabb = AABB(Vector3.ONE * -2e5, Vector3.ONE * 4e5)
	add_child(back)


## Angle d'un pixel de l'image calculée.
func _pixel() -> float:
	var shown := get_viewport()
	var size: Vector2i = shown.get("size")
	var lines := size.y * shown.scaling_3d_scale
	return 2.0 * tan(deg_to_rad(fov * 0.5)) / lines / fineness


## Le ciel seul, qui tourne lentement, tant que la planète n'est pas là.
func show_stars(delta: float) -> void:
	_idle_turn += delta * 0.02
	var turned := Basis(Vector3.UP, _idle_turn) * Basis(Vector3.RIGHT, deg_to_rad(65.0))
	camera.global_transform = Transform3D(turned, Vector3.UP * 5e4)
	camera.near = 400.0
	_sky.set_shader_parameter("curve", 1.0 / Orbit.PLANET)
	_sky.set_shader_parameter("pixel_angle", _pixel())
	_sky.set_shader_parameter("sun_dir", Vector3.DOWN)
	_sky.set_shader_parameter("film_gain", film_gain)
	_sky.set_shader_parameter("star_gain", star_gain)


## Pose l'œil, demande les hauteurs qu'il lui faut, et dit tout aux shaders.
func show_planet(delta: float) -> void:
	var level := _shown_level(orbit.x, orbit.y)
	if is_inf(floor_pace):
		orbit.floor_level = level
	elif floor_pace > 0.0:
		orbit.floor_level = lerpf(orbit.floor_level, level, 1.0 - exp(-floor_pace * delta))
	var view := eye if free_eye else orbit.view()
	var below := orbit.under(view.origin)
	var least := _shown_level(below.x, clampf(below.y, 0.0, Orbit.DEPTH)) + 1.8
	var short := least - orbit.altitude_of(view.origin)
	if short > 0.0:
		view.origin.y += short
	var clearance := maxf(orbit.altitude_of(view.origin) - least + 1.8, 1.0)
	view.origin += view.basis.x * aside
	camera.global_transform = view
	camera.near = clampf(clearance * 0.05, 0.05, 400.0)
	var pixel := _pixel()
	data.follow(orbit.x, orbit.y, minf(orbit.high, clearance) * pixel)
	data.step(delta)
	_mesh.follow(orbit.x, orbit.y, minf(orbit.high, clearance))
	var sun := orbit.sun()
	if sun_from_eye != Vector3.ZERO:
		sun = (view.basis * sun_from_eye).normalized()
	var glow_away := glow_spot - Vector2(orbit.x, orbit.y)
	glow_away.x = wrapf(glow_away.x, -Orbit.WIDTH * 0.5, Orbit.WIDTH * 0.5)
	var values := {
		"curve": orbit.curve() if orbit.unroll() > 1e-4 else 0.0,
		"base_lat": deg_to_rad(orbit.latitude()) * orbit.unroll(),
		"target_at": Vector2(fposmod(orbit.x, Orbit.WIDTH), orbit.y),
		"pixel_angle": pixel,
		"height_keep": orbit.height_keep(),
		"world_ready": data.world_ready,
		"tier_first": data.tier_first,
		"sun_dir": sun,
		"moon": moon,
		"glow_at": Vector4(glow_away.x, glow_away.y, glow_size, glow_power),
		"air_scale": orbit.air_scale(),
		"cloud_amount": clouds * smoothstep(log(CLOUDS.x), log(CLOUDS.y), log(orbit.high)),
		"film_gain": film_gain,
		"star_gain": star_gain,
		"cloud_high": cloud_high,
		"cloud_masses": cloud_map != null,
		"cloud_map": cloud_map,
		"cloud_drift": cloud_drift,
		"crown_cell": Vector2i(posmod(floori(orbit.x / 6.0), 10752), floori(orbit.y / 6.0)),
		"crown_part": Vector2(fposmod(orbit.x / 6.0, 1.0), fposmod(orbit.y / 6.0, 1.0)),
	}
	var tiers := PackedVector2Array()
	var insides := PackedVector2Array()
	for tier in PlanetData.TIERS:
		var pitch := 0.375 * (1 << tier)
		var side := float(PlanetData.TILE * PlanetData.KEPT)
		tiers.append(Vector2(fposmod(orbit.x / pitch, side), fposmod(orbit.y / pitch, side)))
		var tile := float(PlanetData.TILE)
		insides.append(
			Vector2(fposmod(orbit.x / pitch, tile), fposmod(orbit.y / pitch, tile))
			+ Vector2.ONE * 2.0 * tile
		)
	values["tier_from"] = tiers
	values["tier_inside"] = insides
	var noises := PackedVector2Array()
	for turns in PlanetData.TURNS:
		var step := turns / Orbit.WIDTH
		noises.append(_inside_pattern(PlanetData.LEAN[noises.size()], step))
	values["noise_from"] = noises
	var matters := PackedVector2Array()
	for matter in PlanetData.MATTER:
		matters.append(_inside_pattern(Vector2(matter.x, matter.y), matter.z))
	values["matter_from"] = matters
	values.merge(data.textures)
	for name: String in values:
		_ground.set_shader_parameter(name, values[name])
		_sky.set_shader_parameter(name, values[name])
	_mesh.visible = true
	_warm_from = -1


## Ce que l'œil touche, à la hauteur où le maillage le pose.
func _shown_level(x: float, y: float) -> float:
	return data.surface(x, y) * orbit.height_keep()


## Place d'un point du sol dans l'espace.
func ground_spot(at: Vector2) -> Vector3:
	return orbit.place(at.x, at.y, _shown_level(at.x, at.y))


## 0 à l'horizon ou derrière, 1 bien en vue.
func facing(at: Vector2) -> float:
	var toward := (camera.global_position - ground_spot(at)).normalized()
	return smoothstep(0.05, 0.22, orbit.up_at(at.x, at.y).dot(toward))


## Place du point visé dans un motif tourné de `lean` et répété `pace` fois par mètre, en double précision.
func _inside_pattern(lean: Vector2, pace: float) -> Vector2:
	return Vector2(
		fposmod((orbit.x * lean.x - orbit.y * lean.y) * pace, 1.0),
		fposmod((orbit.x * lean.y + orbit.y * lean.x) * pace, 1.0)
	)
