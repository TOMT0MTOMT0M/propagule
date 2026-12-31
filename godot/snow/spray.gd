extends MultiMeshInstance3D
## La neige en l'air : gerbes, poudre des ailes, paquets qui tombent du dos ou des branches.

const COUNT := 1400
## Nombres par grain dans le tampon : trois lignes de transformation (12), puis la donnée propre (4).
const STRIDE := 16

var _at := PackedVector3Array()
var _speed := PackedVector3Array()
var _age := PackedFloat32Array()
var _life := PackedFloat32Array()
var _size := PackedFloat32Array()
var _chunk := PackedByteArray()
var _floor := PackedFloat32Array()
## Ce que la carte graphique reçoit, en un seul envoi par image. Les cases jamais écrites restent à 0.
var _buffer := PackedFloat32Array()
var _next := 0
var _random := RandomNumberGenerator.new()


func _ready() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var material := ShaderMaterial.new()
	material.shader = preload("spray.gdshader")
	quad.material = material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = COUNT
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
	# Sans elle, le moteur recalcule la boîte des 1400 grains à chaque envoi.
	multimesh.custom_aabb = custom_aabb
	for array in [_at, _speed]:
		array.resize(COUNT)
	for array in [_age, _life, _size, _floor]:
		array.resize(COUNT)
	_chunk.resize(COUNT)
	_buffer.resize(COUNT * STRIDE)
	multimesh.buffer = _buffer


## `count` éclats autour de `at` (rayon `spread`), lancés à `push` avec une dispersion `speed`.
## `ground` : hauteur où les mottes s'arrêtent.
func burst(at: Vector3, ground: float, count: int, spread: float, push: Vector3, speed: float, size: float, chunk: bool, life: float) -> void:
	for k in count:
		var i := _next
		_next = (_next + 1) % COUNT
		var round := Vector3(_random.randfn(), _random.randfn() * 0.35, _random.randfn()).limit_length(2.0) * 0.5
		_at[i] = at + round * spread
		_speed[i] = push * _random.randf_range(0.5, 1.3) + round * speed + Vector3.UP * _random.randf() * speed * (0.9 if chunk else 0.3)
		_age[i] = 0.0
		_life[i] = life * _random.randf_range(0.6, 1.4)
		_size[i] = size * _random.randf_range(0.45, 1.5)
		_chunk[i] = 1 if chunk else 0
		_floor[i] = ground


func advance(delta: float, wind: Vector3) -> void:
	var moved := false
	for i in COUNT:
		if _age[i] >= _life[i]:
			continue
		_age[i] += delta
		var part := _age[i] / _life[i]
		var velocity := _speed[i]
		if _chunk[i] == 1:
			velocity.y -= 9.0 * delta
			velocity *= exp(-0.8 * delta)
		else:
			# La poudre freine vite et dérive avec le vent.
			velocity = velocity.lerp(wind * 0.35 + Vector3.DOWN * 0.25, 1.0 - exp(-2.6 * delta))
		_speed[i] = velocity
		var at := _at[i] + velocity * delta
		if at.y < _floor[i]:
			at.y = _floor[i]
			_speed[i] = Vector3.ZERO
			_age[i] = maxf(_age[i], _life[i] * 0.8)
		_at[i] = at
		var size := _size[i] * (1.0 if _chunk[i] == 1 else 0.7 + 1.6 * sqrt(part))
		if _age[i] >= _life[i]:
			size = 0.0
		var alpha := (1.0 - smoothstep(0.6, 1.0, part)) if _chunk[i] == 1 else 0.48 * (1.0 - part) * smoothstep(0.0, 0.12, part)
		var n := i * STRIDE
		_buffer[n] = size
		_buffer[n + 3] = at.x
		_buffer[n + 5] = size
		_buffer[n + 7] = at.y
		_buffer[n + 10] = size
		_buffer[n + 11] = at.z
		_buffer[n + 12] = _chunk[i]
		_buffer[n + 13] = alpha
		_buffer[n + 14] = float(i % 97) / 97.0
		moved = true
	if moved:
		multimesh.buffer = _buffer
