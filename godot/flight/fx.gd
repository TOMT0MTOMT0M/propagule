extends Node3D
## Ce qui donne la vitesse : traînées de bout d'aile, filets d'air, éclaboussures, bulles, son.

const Sim := preload("sim.gd")
const RATE := 22050.0

var _ribbons := ImmediateMesh.new()
var _trails: Array = [[], []]
var _motes: Array[Vector3] = []
var _drops: Array = []
var _random := RandomNumberGenerator.new()
var _player := AudioStreamPlayer.new()
var _playback: AudioStreamGeneratorPlayback
var _low := 0.0
var _low2 := 0.0
var _splash := 0.0
var _whoosh := 0.0
var _last_beat := 0.0
var _wind := 0.0


func _ready() -> void:
	_random.seed = 4
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var node := MeshInstance3D.new()
	node.mesh = _ribbons
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	for i in 260:
		_motes.append(Vector3(_random.randf(), _random.randf(), _random.randf()) * 30.0)
	var stream := AudioStreamGenerator.new()
	stream.mix_rate = RATE
	stream.buffer_length = 0.15
	_player.stream = stream
	add_child(_player)
	_player.play()
	_playback = _player.get_stream_playback()


func reset() -> void:
	_trails = [[], []]
	_drops.clear()


func splash(at: Vector3, size: float) -> void:
	_splash = maxf(_splash, clampf(size * 0.6, 0.15, 1.0))
	for i in int(90 * size):
		var v := Vector3(_random.randfn(), absf(_random.randfn()) * 2.2 + 1.0, _random.randfn()) * size
		_drops.append([at + Vector3(v.x, 0, v.z) * 0.1, v, _random.randf_range(0.5, 1.3), false])
	# Couronne qui s'élargit.
	for i in 48:
		var d := Vector3(cos(i / 48.0 * TAU), 0, sin(i / 48.0 * TAU))
		_drops.append([at + d * 0.3, d * size * 2.2 + Vector3(0, 0.6, 0), 0.8, false])


func bubbles(at: Vector3, count: int) -> void:
	for i in count:
		var off := Vector3(_random.randfn(), _random.randfn(), _random.randfn()) * 0.12
		_drops.append([at + off, off * 2.0, _random.randf_range(0.8, 2.0), true])


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ab: Color, cd: Color) -> void:
	for pair: Array in [[a, ab], [b, ab], [c, cd], [a, ab], [c, cd], [d, cd]]:
		_ribbons.surface_set_color(pair[1])
		_ribbons.surface_add_vertex(pair[0])


func update(sim: Sim, tips: Array[Vector3], camera: Camera3D, dt: float) -> void:
	var b := sim.body
	var flying := sim.mode == Sim.AIR
	var fast := 0.0
	if flying and b.cruise_speed > 0.0:
		fast = clampf((sim.airspeed - b.cruise_speed * 1.1) / b.cruise_speed + (sim.load_factor - 1.3) * 0.7, 0.0, 1.0)
	var cam := camera.global_position
	_ribbons.clear_surfaces()
	_ribbons.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	# Triangle dégénéré : une surface vide serait une erreur.
	_quad(cam, cam, cam, cam, Color(0, 0, 0, 0), Color(0, 0, 0, 0))
	for i in 2:
		var trail: Array = _trails[i]
		trail.push_front([tips[i], fast])
		if trail.size() > 34:
			trail.pop_back()
		for k in trail.size() - 1:
			var p: Vector3 = trail[k][0]
			var q: Vector3 = trail[k + 1][0]
			var side := (q - p).cross(cam - p).normalized() * 0.018 * (1.0 + b.span_m * 0.3)
			var a0: float = float(trail[k][1]) * 0.55 * (1.0 - k / 34.0)
			var a1: float = float(trail[k + 1][1]) * 0.55 * (1.0 - (k + 1) / 34.0)
			_quad(p - side, p + side, q + side, q - side, Color(1, 1, 1, a0), Color(1, 1, 1, a1))
	# Poussières et graines dans l'air (ou particules dans l'eau) : le repère de vitesse.
	var under := cam.y < 0.0
	var rel := sim.vel
	var streak := 0.0 if under else clampf((rel.length() - 9.0) / 30.0, 0.0, 1.0)
	var right := camera.global_basis.x
	var up := camera.global_basis.y
	for i in _motes.size():
		var p := _motes[i]
		for axis in 3:
			p[axis] = cam[axis] - 15.0 + fposmod(p[axis] - cam[axis] + 15.0, 30.0)
		_motes[i] = p
		if (under and p.y > 0.0) or (not under and p.y < 0.3):
			continue
		var far := p.distance_to(cam)
		var alpha := clampf((far - 1.2) / 3.0, 0.0, 1.0) * clampf((15.0 - far) / 6.0, 0.0, 1.0)
		var size := 0.012 if under else 0.009
		var tone := Color(0.55, 0.85, 0.8, alpha * 0.5) if under else Color(1.0, 0.95, 0.8, alpha * (0.25 + 0.4 * streak))
		var tail := p - rel * 0.035 * streak
		var side := (p - tail).cross(cam - p).normalized() * size
		if streak > 0.05:
			_quad(tail, tail, p + side, p - side, Color(tone, 0.0), tone)
		else:
			_quad(p - right * size, p - up * size, p + right * size, p + up * size, tone, tone)
	var kept := []
	for drop: Array in _drops:
		var p: Vector3 = drop[0]
		var v: Vector3 = drop[1]
		var life: float = drop[2] - dt
		var bubble: bool = drop[3]
		if bubble:
			v = v * exp(-3.0 * dt) + Vector3.UP * 2.5 * dt
			if p.y > 0.0:
				life = 0.0
		else:
			v += Vector3.DOWN * 9.8 * dt
			if p.y < -0.05 and v.y < 0.0:
				life = 0.0
		p += v * dt
		if life <= 0.0:
			continue
		kept.append([p, v, life, bubble])
		var size := 0.016 if bubble else 0.035
		var tone := Color(0.75, 0.95, 1.0, 0.55) if bubble else Color(0.85, 0.93, 0.95, minf(life * 1.5, 0.85))
		var long := up * size if bubble else v * 0.018 + up * size
		_quad(p - right * size, p - long, p + right * size, p + long, tone, tone)
	_drops = kept
	_ribbons.surface_end()
	if sim.mode == Sim.WATER and sim.stroke > 0.9:
		bubbles(sim.pos - sim.basis().z * b.length_m * 0.4, 3)
	_sound(sim, under, dt)


## Vent synthétisé : plus fort et plus clair avec la vitesse, étouffé sous l'eau.
func _sound(sim: Sim, under: bool, dt: float) -> void:
	var beat := sin(sim.phase)
	if sim.flap > 0.3 and beat < 0.0 and _last_beat >= 0.0:
		_whoosh = 0.5 if sim.body.mass_kg < 1.0 else 0.9
	_last_beat = beat
	var speed := clampf(sim.airspeed / 36.0, 0.0, 1.0)
	_wind = lerpf(_wind, 0.04 + speed * speed * 0.9 + speed * 0.12, 1.0 - exp(-4.0 * dt))
	var cut := 0.04 + speed * 0.32
	var gain := _wind
	if under:
		cut = 0.012
		gain = 0.35 + clampf(sim.vel.length() * 0.06, 0.0, 0.4)
	if _playback == null:
		return
	var frames := _playback.get_frames_available()
	for i in frames:
		var noise := _random.randf_range(-1.0, 1.0)
		_low += (noise - _low) * cut
		_low2 += (noise - _low2) * 0.035
		var v := _low * gain * 0.9 + _low2 * (_whoosh * 1.8) + noise * _splash * 0.22 + _low * _splash * 0.6
		_playback.push_frame(Vector2.ONE * clampf(v, -0.9, 0.9))
		_whoosh *= 0.99955
		_splash *= 0.99985
