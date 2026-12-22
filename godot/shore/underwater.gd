extends Node3D
## Sous la surface : air teinté et brume courte, rayons qui descendent, grains en suspension,
## bulles, image qui ondule, sons étouffés. Tout suit l'œil et se défait en ressortant.

const HAZE := Color(0.045, 0.20, 0.19)
const DEPTH_FOG := 0.13
const SHAFTS := 16
## Coupure du son sous l'eau, en hertz.
const MUFFLED := 650.0

const LENS := """
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float amount = 1.0;
void fragment() {
	vec2 uv = SCREEN_UV;
	uv += vec2(sin(uv.y * 19.0 + TIME * 1.7) + sin(uv.y * 43.0 - TIME * 2.3) * 0.4,
			cos(uv.x * 17.0 + TIME * 1.3)) * 0.0022 * amount;
	float edge = smoothstep(0.30, 0.82, length(SCREEN_UV - 0.5));
	vec3 seen = textureLod(screen, uv, edge * 2.2).rgb;
	seen *= mix(vec3(1.0), vec3(0.72, 0.98, 0.96), amount);
	seen = mix(seen, vec3(0.006, 0.050, 0.056), edge * 0.6 * amount);
	COLOR = vec4(seen, 1.0);
}
"""

const SHAFT := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform float power = 1.0;
varying vec3 at;
void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	float down = smoothstep(1.0, 0.1, UV.y) * smoothstep(0.0, 0.08, UV.y);
	float waver = 0.55 + 0.45 * sin(TIME * 0.9 + at.x * 2.1 + at.z * 1.7)
			* sin(TIME * 0.57 + at.z * 3.3);
	float near_ = smoothstep(0.3, 1.6, length(at - CAMERA_POSITION_WORLD));
	ALBEDO = vec3(0.35, 0.85, 0.75) * pow(across, 3.0) * down * waver * near_ * 0.05 * power;
}
"""

var under := false

var _shore: Node
var _layer := CanvasLayer.new()
var _lens := ShaderMaterial.new()
var _shaft := ShaderMaterial.new()
var _shafts: Array[MeshInstance3D] = []
var _motes: CPUParticles3D
var _bubbles: CPUParticles3D
var _kept := {}
var _muffle := AudioEffectLowPassFilter.new()
var _clock := 0.0


func _init(shore: Node) -> void:
	_shore = shore


func _ready() -> void:
	var lens := Shader.new()
	lens.code = LENS
	_lens.shader = lens
	var sheet := ColorRect.new()
	sheet.material = _lens
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.layer = -1
	_layer.visible = false
	_layer.add_child(sheet)
	add_child(_layer)
	var shaft := Shader.new()
	shaft.code = SHAFT
	_shaft.shader = shaft
	for i in SHAFTS:
		var quad := QuadMesh.new()
		quad.size = Vector2(0.5 + 0.7 * fposmod(i * 0.618, 1.0), 2.6)
		quad.center_offset = Vector3(0.0, -1.3, 0.0)
		quad.material = _shaft
		var ray := MeshInstance3D.new()
		ray.mesh = quad
		ray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ray.visible = false
		add_child(ray)
		_shafts.append(ray)
	_motes = _specks(160, 0.006, Color(0.6, 0.85, 0.75, 0.5), 6.0)
	_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_motes.emission_box_extents = Vector3(2.5, 0.8, 2.5)
	_motes.gravity = Vector3(0.0, -0.01, 0.0)
	_motes.initial_velocity_max = 0.05
	_motes.preprocess = 4.0
	_bubbles = _specks(70, 0.022, Color(0.75, 0.95, 1.0, 0.75), 1.4)
	_bubbles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_bubbles.emission_sphere_radius = 0.12
	_bubbles.gravity = Vector3(0.0, 0.7, 0.0)
	_bubbles.initial_velocity_max = 0.25
	_muffle.cutoff_hz = MUFFLED


func _exit_tree() -> void:
	_hush(false)


## Après la caméra, à chaque image.
func watch(_delta: float, night: float) -> void:
	_clock += _delta
	var land: Node3D = _shore.land
	var camera: Camera3D = land.walker.camera
	var eye := camera.global_position
	var flat := Vector2(eye.x, eye.z)
	var level: float = land.water_level(eye.z)
	var sunk: bool = eye.y < level and land.depth_at(flat) > 0.0
	if sunk != under:
		_switch(sunk)
	var player: Node3D = _shore.player
	var head: Vector3 = player.eye_point()
	var wet: bool = head.y < land.water_level(head.z) and player.motor.under
	_bubbles.emitting = wet
	_bubbles.global_position = head
	_motes.emitting = under
	_motes.visible = under
	if not under:
		return
	var air: Environment = land._environment
	var day := 1.0 - 0.9 * night
	air.fog_light_color = HAZE
	air.fog_light_energy = 1.0 * day
	air.fog_density = DEPTH_FOG
	air.fog_aerial_perspective = 0.0
	air.fog_sky_affect = 1.0
	air.volumetric_fog_enabled = false
	_shaft.set_shader_parameter("power", day)
	_motes.global_position = eye - camera.global_basis.z * 1.8
	var ahead := -camera.global_basis.z
	var yaw := atan2(ahead.x, ahead.z)
	for i in _shafts.size():
		# Une ronde de rayons fixes dans le monde, repris devant l'œil quand on les dépasse.
		var spread := Vector2(fposmod(i * 0.618, 1.0), fposmod(i * 0.414, 1.0)) * 7.0
		var cell := (flat + Vector2(ahead.x, ahead.z) * 3.0 - spread) / 7.0
		var spot := spread + cell.round() * 7.0
		var ray := _shafts[i]
		ray.global_position = Vector3(spot.x, level - 0.02, spot.y)
		ray.rotation = Vector3(0.0, yaw, 0.42 + 0.08 * sin(_clock * 0.3 + i))


func _switch(sunk: bool) -> void:
	under = sunk
	var air: Environment = _shore.land._environment
	if sunk:
		for key: String in ["fog_aerial_perspective", "fog_sky_affect", "volumetric_fog_enabled"]:
			_kept[key] = air.get(key)
	else:
		for key: String in _kept:
			air.set(key, _kept[key])
		# La météo reprend la brume et la lumière à l'image suivante.
		_shore._air = {}
	_layer.visible = sunk
	for ray in _shafts:
		ray.visible = sunk
	_hush(sunk)


func _hush(on: bool) -> void:
	var bus := 0
	for i in range(AudioServer.get_bus_effect_count(bus) - 1, -1, -1):
		if AudioServer.get_bus_effect(bus, i) == _muffle:
			AudioServer.remove_bus_effect(bus, i)
	if on:
		AudioServer.add_bus_effect(bus, _muffle)


func _specks(amount: int, size: float, tone: Color, life: float) -> CPUParticles3D:
	var dot := SphereMesh.new()
	dot.radius = size * 0.5
	dot.height = size
	dot.radial_segments = 6
	dot.rings = 3
	var skin := StandardMaterial3D.new()
	skin.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	skin.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	skin.albedo_color = tone
	dot.material = skin
	var cloud := CPUParticles3D.new()
	cloud.mesh = dot
	cloud.amount = amount
	cloud.lifetime = life
	cloud.local_coords = false
	cloud.spread = 180.0
	cloud.scale_amount_min = 0.3
	cloud.scale_amount_max = 1.2
	cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloud.emitting = false
	add_child(cloud)
	return cloud
