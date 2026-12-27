extends Node3D
## La pluie qui tombe dans le monde ouvert : les gouttes près de l'œil, les rideaux au loin
## (`docs/systemes/pluie-du-monde-ouvert.md`). Lit ce que `landscape/weather_hook.gd` montre, ne décide de rien.
## Vient de `renderer.gd`, le rendu de la rive, sans son directeur ni son ciel. Par temps sec, rien ne tourne.

const Globals := preload("res://weather/globals.gd")
const DROPS := preload("res://weather/shaders/open_rain.gdshader")
const HAZE := preload("res://weather/shaders/open_rain_haze.gdshader")
## Gouttes sous la pluie la plus forte, et leur boîte (m).
const NEAR := 26000
const NEAR_BOX := Vector3(14.0, 10.0, 14.0)
const FAR := 44000
const FAR_BOX := Vector3(48.0, 22.0, 48.0)
## Le même que dans `open_rain.gdshader`.
const LAP := 180.0
## Près du sol, le vent pousse moins qu'en l'air ; et la chute moyenne d'une goutte qui se voit (m/s).
const PUSH := 0.6
const FALL := 6.5
## Clarté d'une goutte et du lointain, en parts de l'air du paysage, de jour ; la nuit, exactement lui : elles
## ne luisent pas.
const DROP_GAIN := 1.9
const HAZE_GAIN := 2.3
## Ce qu'elles renvoient du soleil quand on lui fait face.
const DROP_GLARE := 0.22
const HAZE_GLARE := 0.05
## Au-delà, l'œil n'a pas couru, on l'a posé ailleurs (m/s).
const LEAP := 60.0
## Les couronnes finissent à peu près à cette hauteur au-dessus du sol (m).
const CROWN := 14.0

## La lumière du monde (`world/open_light.gd`), pour sa part de nuit ; nulle : le jour.
var light: Object
var drops: Array[MultiMeshInstance3D] = []
## Le voile : ce qu'il retire à l'image, puis ce qu'il y ajoute (`open_rain_haze.gdshader`).
var haze: Array[MeshInstance3D] = []

var _land: Node3D
## Niveau de l'eau au-dessus du sol à une place, `-INF` au sec.
var _water := Callable()
var _shelter := Vector4.ZERO
var _fallen := 0.0
var _drift := Vector2.ZERO
var _was := Vector3.INF
var _speed := Vector3.ZERO


func setup(land: Node3D, water: Callable) -> void:
	_land = land
	_water = water
	Globals.ensure()
	# Après la caméra du monde.
	process_priority = 1
	var quad := QuadMesh.new()
	drops = [_field(NEAR, NEAR_BOX, quad), _field(FAR, FAR_BOX, quad)]
	var screen := QuadMesh.new()
	screen.size = Vector2.ONE * 2.0
	var keeps := Shader.new()
	keeps.code = HAZE.code.replace("blend_add", "blend_mul").replace("shader_type spatial;", "shader_type spatial;\n#define KEEPS")
	for shader: Shader in [keeps, HAZE]:
		var node := MeshInstance3D.new()
		node.mesh = screen
		node.material_override = _matter(shader)
		# L'eau, puis le lointain dans cet ordre, puis les gouttes.
		node.material_override.render_priority = 2 + haze.size()
		haze.append(node)
		_place(node)


## Ici, pas dans `setup` : en entrant dans l'arbre, un nœud qui a `_process` se met à tourner.
func _ready() -> void:
	_land.weather.changed.connect(_on_changed)
	_on_changed(_land.weather.now)


## Les deux matières, compilées derrière le rideau du chargement.
func warm() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var warmup := ShaderWarmup.new()
	add_child(warmup)
	warmup.add_tree(self)
	await warmup.run()


## Le toit du gîte (centre x, z, rayon, hauteur) ; rayon nul : aucun.
func cover(shelter: Vector4) -> void:
	if shelter == _shelter:
		return
	_shelter = shelter
	for node in drops:
		node.material_override.set_shader_parameter(&"shelter", shelter)
	_land.ground.near_material.set_shader_parameter(&"shelter", shelter)


## L'origine a glissé : le motif reste où il était dans le monde.
func recentre(shift: Vector2) -> void:
	_drift -= shift
	_was -= Vector3(shift.x, 0.0, shift.y)


func _field(count: int, box: Vector3, quad: Mesh) -> MultiMeshInstance3D:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = quad
	multi.instance_count = count
	# D'un bloc : une place à la fois, il faudrait un appel au moteur par goutte.
	var one := PackedFloat32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0])
	var all := one.duplicate()
	while all.size() < count * one.size():
		all.append_array(all)
	all.resize(count * one.size())
	multi.buffer = all
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	var matter := _matter(DROPS)
	matter.render_priority = 4
	matter.set_shader_parameter(&"box", box)
	matter.set_shader_parameter(&"canopy_map", _land.ground.shade.canopy)
	node.material_override = matter
	_place(node)
	return node


func _matter(shader: Shader) -> ShaderMaterial:
	var matter := ShaderMaterial.new()
	matter.shader = shader
	return matter


func _place(node: GeometryInstance3D) -> void:
	node.custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(node)


func _on_changed(values: Dictionary) -> void:
	var falls: bool = values.wx_rain > 0.0
	visible = visible and falls
	set_process(falls)
	if not falls:
		_was = Vector3.INF


func _process(delta: float) -> void:
	var camera: Camera3D = _land.walker.camera
	var eye := camera.global_position
	var rain: float = _land.weather.now.wx_rain
	visible = rain > 0.0 and eye.y > float(_water.call(Vector2(eye.x, eye.z)))
	global_position = eye
	var breeze: Vector2 = _land.weather.wind * PUSH
	_fallen = fposmod(_fallen + delta, LAP)
	_drift += breeze * delta
	var speed := (eye - _was) / maxf(delta, 0.001) if _was.is_finite() else Vector3.ZERO
	if speed.length() > LEAP:
		speed = Vector3.ZERO
	_speed = _speed.lerp(speed, 1.0 - exp(-delta / 0.08))
	_was = eye
	if not visible:
		return
	var dark: float = light.night if light != null else 0.0
	var air: Environment = _land._environment
	var plain := _lit(air.fog_light_color, air.fog_light_energy)
	var sun: DirectionalLight3D = _land._sun
	var glare := _lit(sun.light_color, sun.light_energy) * (1.0 - dark)
	var toward := sun.global_basis.z
	var crown: float = _land.ground.height(eye.x, eye.z) + CROWN
	for node in drops:
		var matter: ShaderMaterial = node.material_override
		var box: Vector3 = matter.get_shader_parameter(&"box")
		node.multimesh.visible_instance_count = ceili(node.multimesh.instance_count * rain)
		matter.set_shader_parameter(&"fallen", _fallen)
		matter.set_shader_parameter(&"blown", _drift.posmod(box.x))
		matter.set_shader_parameter(&"breeze", breeze)
		matter.set_shader_parameter(&"eye_speed", _speed)
		matter.set_shader_parameter(&"drop_light", plain * lerpf(DROP_GAIN, 1.0, dark))
		matter.set_shader_parameter(&"glare", glare * DROP_GLARE)
		matter.set_shader_parameter(&"toward_sun", toward)
		matter.set_shader_parameter(&"crown", crown)
	var open_air: float = 1.0 - 0.8 * _land.ground.shade.canopy_at(Vector2(eye.x, eye.z))
	for node in haze:
		var far: ShaderMaterial = node.material_override
		far.set_shader_parameter(&"haze_light", plain * lerpf(HAZE_GAIN, 1.0, dark))
		far.set_shader_parameter(&"glare", glare * HAZE_GLARE)
		far.set_shader_parameter(&"toward_sun", toward)
		far.set_shader_parameter(&"drift", _drift)
		far.set_shader_parameter(&"lean", breeze / FALL)
		far.set_shader_parameter(&"open_air", open_air)


## Couleur et force d'une lampe, en lumière linéaire.
static func _lit(tone: Color, power: float) -> Vector3:
	var plain := tone.srgb_to_linear()
	return Vector3(plain.r, plain.g, plain.b) * power
