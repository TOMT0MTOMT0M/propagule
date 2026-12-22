extends Node3D
## Les petits plaisirs du vol : le vent qui siffle avec la vitesse, et dans un air chargé d'eau
## un fil pâle au bout de chaque voile.

const RATE := 22050
const TRAIL_POINTS := 14
const TRAIL_WIDTH := 0.008

var _shore: Node
var _wind := AudioStreamPlayer.new()
var _mesh := ImmediateMesh.new()
var _trails: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
var _tips: Array[int] = []
var _tip_local: Array[Vector3] = []
var _damp := 0.0


func _init(shore: Node) -> void:
	_shore = shore


func _ready() -> void:
	_wind.stream = _noise()
	_wind.volume_db = -60.0
	add_child(_wind)
	var skin := StandardMaterial3D.new()
	skin.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	skin.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	skin.vertex_color_use_as_albedo = true
	skin.cull_mode = BaseMaterial3D.CULL_DISABLED
	var lines := MeshInstance3D.new()
	lines.mesh = _mesh
	lines.material_override = skin
	lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lines)
	_find_tips()


func follow(delta: float) -> void:
	var player: Node3D = _shore.player
	var able = player.motor
	var speed: float = able.airspeed if able.flying else 0.0
	var rush := clampf((speed - 4.0) / 11.0, 0.0, 1.0)
	if _shore._water.under:
		rush = 0.0
	var wanted := linear_to_db(0.002 + 0.5 * rush * rush)
	_wind.volume_db = lerpf(_wind.volume_db, wanted, 1.0 - exp(-4.0 * delta))
	_wind.pitch_scale = 0.75 + 0.85 * rush
	if speed > 0.0 and not _wind.playing:
		_wind.play()
	elif _wind.playing and _wind.volume_db < -50.0:
		_wind.stop()
	var sky: RefCounted = _shore.land.weather.sky.director.state
	_damp = clampf(sky.rain * 2.0 + sky.fog * 1.5 + (sky.wetness - 0.3) * 0.8, 0.0, 1.0)
	_mesh.clear_surfaces()
	var drawn := rush * _damp
	for i in _tips.size():
		var line := _trails[i]
		if drawn > 0.02:
			line.append(player.rig.shown[_tips[i]] * _tip_local[i])
		while line.size() > TRAIL_POINTS or (drawn <= 0.02 and not line.is_empty()):
			line.remove_at(0)
		_trails[i] = line
		if line.size() > 2:
			_ribbon(line, drawn)


## Le bout du plus long rayon de chaque voile de devant.
func _find_tips() -> void:
	var plan: RefCounted = _shore.player.plan
	for wing in plan.wings:
		if wing.pair != 0:
			continue
		var best := -1
		var far := 0.0
		for chain in wing.rays:
			var last: int = chain[-1]
			var bone: RefCounted = plan.bones[last]
			var out := absf(bone.tail.x)
			if out > far:
				far = out
				best = last
		if best >= 0 and _tips.size() < 2:
			var tip: RefCounted = plan.bones[best]
			_tips.append(best)
			_tip_local.append(tip.rest.affine_inverse() * tip.tail)


func _ribbon(line: PackedVector3Array, strength: float) -> void:
	var camera: Camera3D = _shore.land.walker.camera
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in line.size():
		var next := line[mini(i + 1, line.size() - 1)]
		var back := line[maxi(i - 1, 0)]
		var side := (next - back).cross(camera.global_position - line[i]).normalized()
		var along := float(i) / (line.size() - 1)
		# Fin et net au bout de l'aile, il s'élargit en se défaisant.
		var wide := TRAIL_WIDTH * (1.6 - along)
		_mesh.surface_set_color(Color(0.92, 0.95, 1.0, 0.3 * along * along * strength))
		_mesh.surface_add_vertex(line[i] + side * wide)
		_mesh.surface_set_color(Color(0.92, 0.95, 1.0, 0.3 * along * along * strength))
		_mesh.surface_add_vertex(line[i] - side * wide)
	_mesh.surface_end()


## Un bruit adouci, en boucle : le sifflement de l'air.
func _noise() -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6200
	var bytes := PackedByteArray()
	var count := RATE * 2
	bytes.resize(count * 2)
	var low := 0.0
	var lower := 0.0
	for i in count:
		low += (rng.randf_range(-1.0, 1.0) - low) * 0.22
		lower += (low - lower) * 0.03
		bytes.encode_s16(i * 2, int(clampf((low - lower) * 1.6, -1.0, 1.0) * 30000.0))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = RATE
	out.data = bytes
	out.loop_mode = AudioStreamWAV.LOOP_FORWARD
	out.loop_end = count
	return out
