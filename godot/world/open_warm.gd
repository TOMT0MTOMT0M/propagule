extends Node
## Prépare le monde ouvert avant qu'on y entre (`docs/systemes/prechargement.md`) : la planète se
## calcule dans ses fils, et pendant ce temps les shaders et les matières se compilent dans une
## petite vue à part, jamais montrée. Aucun lieu n'est requis.
##
##     var warm := OpenWarm.new()   # au globe
##     add_child(warm)
##     warm.start(graine)
##     …
##     open_world.warm = warm       # avant `add_child(open_world)`
##
## Le nœud peut être libéré à tout moment. Il doit vivre jusqu'à l'ouverture du monde : un shader
## que plus rien ne tient perd ses pipelines.

const WeatherHook := preload("res://landscape/weather_hook.gd")
const LivingSkin := preload("res://creature/scripts/living_skin.gd")
const OpenCover := preload("res://world/open_cover.gd")
const OpenGround := preload("res://world/open_ground.gd")
const OpenShader := preload("res://world/open_shader.gd")
const Stock := preload("res://landscape/trees/tree_stock.gd")

## La chauffe des shaders tourne sans argument. Éteinte : elle n'a pas encore été vue à l'écran.
## `--warm` l'allume, `--no-warm` l'éteint ; la planète, elle, se calcule toujours.
const ON := false
## Budget qui dit qu'un écran d'attente est affiché (µs) : plus rien à ménager.
const HURRIED := 8000
## Budget ordinaire, pendant qu'on joue (µs).
const PLAYING := 1500
## Images laissées, pendant qu'on joue, entre deux exemplaires : le moteur compile dans ses fils ce
## qui vient d'entrer dans la vue, et l'exemplaire n'est dessiné qu'ensuite.
const REST := 24
const REST_HURRIED := 2
const VIEW := Vector2i(64, 64)
## Shaders posés sur un corps, sans maillage à eux ici : leur compilation est la part longue.
const WORN: Array[String] = [
	"res://creature/shaders/eye.gdshader",
	"res://creature/shaders/appendage.gdshader",
	"res://creature/shaders/sac.gdshader",
	"res://creature/shaders/veil.gdshader",
	"res://creature/shaders/wing.gdshader",
]
const WATERS: Array[String] = [
	"res://world/shaders/open_sea.gdshader", "res://world/shaders/open_lake.gdshader"
]

## Rythme demandé (µs par image) : au moins `HURRIED` sous un écran d'attente, moins pendant qu'on
## joue. Un seul exemplaire à la fois ; c'est l'écart entre deux qui change, une compilation ne se
## coupe pas.
var budget_usec := PLAYING
## Lieu donné par `settle_on`. Rien n'est encore préparé pour lui.
var site := ""

var _seed := 0
## Tient la planète de cette graine, commune à tout le jeu (`one_world.rs`).
var _planet: Object
var _view: SubViewport
var _camera: Camera3D
## Ce qui reste à montrer : appelables qui rendent un nœud.
var _queue: Array[Callable] = []
var _shown: Node3D
var _left := 0
var _kept: Array[Resource] = []


## Lance la planète et la chauffe. Rend la main aussitôt ; sans effet pour une graine déjà lancée.
func start(world_seed: int) -> void:
	if _planet != null and world_seed == _seed:
		return
	var first := _planet == null
	_seed = world_seed
	if ClassDB.class_exists("WorldGround"):
		_planet = ClassDB.instantiate("WorldGround")
		_planet.call("configure", world_seed)
	if not first or not is_on() or DisplayServer.get_name() == "headless":
		return
	WeatherHook.ensure()
	_queue = [_sea, _lake, _ground, _blades, _hide, _down]
	for path in WORN:
		_queue.append(_worn.bind(path))


static func is_on() -> bool:
	var asked := OS.get_cmdline_user_args()
	return "--warm" in asked or (ON and not "--no-warm" in asked)


## Le lieu choisi. Accepté dès maintenant ; le terrain et les premières bêtes restent à préparer.
func settle_on(place: String) -> void:
	site = place


## La planète est calculée.
func is_planet_ready() -> bool:
	return _planet != null and _planet.call("is_ready")


## Tout ce qui ne dépend pas du lieu est compilé.
func is_warm() -> bool:
	return _queue.is_empty() and _shown == null


func _process(_delta: float) -> void:
	if is_warm():
		if _view != null:
			_view.queue_free()
			_view = null
		return
	_left -= 1
	if _left > 0:
		return
	var hurried := budget_usec >= HURRIED
	if _shown != null:
		if not _shown.visible:
			# Compilé en fond pendant l'attente : maintenant, une image dessinée pour de vrai.
			_shown.visible = true
			_view.render_target_update_mode = SubViewport.UPDATE_ONCE
			_left = 2
			return
		_shown.queue_free()
		_shown = null
		return
	if _view == null:
		_open_view()
		return
	_shown = (_queue.pop_front() as Callable).call()
	if _shown == null:
		return
	_shown.visible = false
	_shown.position = Vector3(0.0, 0.0, -2.0)
	_view.add_child(_shown)
	_left = REST_HURRIED if hurried else REST


## Une vue à part, réglée comme celle du jeu : un pipeline dépend du format de l'image dessinée.
func _open_view() -> void:
	var host := get_viewport()
	_view = SubViewport.new()
	_view.size = VIEW
	_view.own_world_3d = true
	_view.msaa_3d = host.msaa_3d
	_view.use_taa = host.use_taa
	_view.scaling_3d_mode = host.scaling_3d_mode
	_view.scaling_3d_scale = host.scaling_3d_scale
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_camera = Camera3D.new()
	_view.add_child(_camera)
	_camera.make_current()
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	_view.add_child(sun)


# --- Un exemplaire de chaque chose ---


func _sea() -> Node3D:
	return _sheet(load(WATERS[0]))


func _lake() -> Node3D:
	return _sheet(load(WATERS[1]))


func _ground() -> Node3D:
	return _sheet(OpenShader.shared(OpenGround.TERRAIN, OpenGround.PATCH))


func _blades() -> Node3D:
	return _sheet(OpenShader.shared(OpenCover.BLADES, OpenCover.PATCH, OpenCover.OURS))


func _hide() -> Node3D:
	return _bodily(LivingSkin.SKIN, true)


func _down() -> Node3D:
	return _bodily(LivingSkin.DOWN, false)


func _worn(path: String) -> Node3D:
	return _bodily(load(path), true)


func _sheet(shader: Shader) -> Node3D:
	return _dressed(_triangle(false, false), shader)


## Un triangle au format de la peau (`living_skin.gd`, `_surface`) ou du duvet, tenu par un os.
func _bodily(shader: Shader, hide: bool) -> Node3D:
	var node := _dressed(_triangle(true, hide), shader)
	var skeleton := Skeleton3D.new()
	skeleton.add_bone("os_0")
	skeleton.add_child(node)
	node.skeleton = NodePath("..")
	node.skin = skeleton.create_skin_from_rest_transforms()
	return skeleton


func _dressed(mesh: ArrayMesh, shader: Shader) -> MeshInstance3D:
	var matter := ShaderMaterial.new()
	matter.shader = shader
	_kept.append(matter)
	_kept.append(mesh)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = matter
	node.extra_cull_margin = 100.0
	return node


static func _triangle(bodily: bool, hide: bool) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array(
		[Vector3.ZERO, Vector3(0.1, 0.0, 0.0), Vector3(0.0, 0.1, 0.0)]
	)
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_TEX_UV2] = PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	var format := 0
	if bodily:
		var three := PackedFloat32Array()
		three.resize(9)
		var four := PackedFloat32Array()
		four.resize(12)
		var bones := PackedInt32Array()
		bones.resize(12)
		var weights := four.duplicate()
		for i in 3:
			weights[i * 4] = 1.0
		arrays[Mesh.ARRAY_TEX_UV] = arrays[Mesh.ARRAY_TEX_UV2]
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		arrays[Mesh.ARRAY_CUSTOM0] = three if hide else four
		arrays[Mesh.ARRAY_CUSTOM1] = four if hide else three
		var rgb := Mesh.ARRAY_CUSTOM_RGB_FLOAT
		var rgba := Mesh.ARRAY_CUSTOM_RGBA_FLOAT
		format = (rgb if hide else rgba) << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
		format |= (rgba if hide else rgb) << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
		if hide:
			arrays[Mesh.ARRAY_CUSTOM2] = four
			arrays[Mesh.ARRAY_CUSTOM3] = four
			format |= rgba << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT
			format |= rgba << Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)
	return mesh


# --- Sous l'écran d'attente du monde ---


## Met en file ce que le monde construit saura dessiner, y compris ce qui est caché ou pas encore
## posé : les arbres proches, qui n'existent qu'autour du joueur. À lancer avec `ShaderWarmup.run`.
static func collect(land: Node3D, warmup: ShaderWarmup) -> void:
	warmup.add_tree(land)
	if land.woods == null:
		return
	var stock: Stock = land.woods.stock
	var seen := {}
	for row in stock.roles.size():
		for role in 3:
			var mesh: ArrayMesh = stock.rows[row].meshes[0 if role == Stock.ROLE_CLOSE else 1]
			for surface in mesh.get_surface_count():
				var matter: ShaderMaterial = stock.roles[row][role][surface]
				var key := [
					matter.shader, mesh.surface_get_format(surface), role == Stock.ROLE_SHADE
				]
				if not seen.has(key):
					seen[key] = true
					warmup.add(mesh, matter, {"shadows": role == Stock.ROLE_SHADE})
