extends RefCounted
## Traces au sol (`wx_track_map`) : on les creuse avec `stamp`, la neige ou le temps les recomblent.

const Globals := preload("globals.gd")
const RES := 768

var _data := PackedFloat32Array()
var _live: Dictionary = {}  # index -> vrai, pour ne parcourir que les cases creusées
var _texture: ImageTexture
var _frame := Vector3(0, 0, 64)
var _wait := 0.0
var _dirty := false


func setup(frame: Vector3) -> void:
	_frame = frame
	_data.resize(RES * RES)
	_texture = ImageTexture.create_from_image(_image())
	Globals.put(&"wx_track_map", _texture)


func _image() -> Image:
	return Image.create_from_data(RES, RES, false, Image.FORMAT_RF, _data.to_byte_array())


## Empreinte ovale de demi-axes `half` (m), orientée selon `heading`.
func stamp(at: Vector2, heading: float, half: Vector2, depth := 1.0) -> void:
	var step := _frame.z / RES
	var centre := (at - Vector2(_frame.x, _frame.y)) / step + Vector2.ONE * RES * 0.5
	var reach := ceili(maxf(half.x, half.y) / step) + 1
	for j in range(int(centre.y) - reach, int(centre.y) + reach + 1):
		for i in range(int(centre.x) - reach, int(centre.x) + reach + 1):
			if i < 0 or j < 0 or i >= RES or j >= RES:
				continue
			var local := (Vector2(i + 0.5, j + 0.5) - centre).rotated(-heading) * step
			var value := depth * smoothstep(1.25, 0.55, (local / half).length())
			var index := j * RES + i
			if value > _data[index]:
				_data[index] = value
				_live[index] = true
	_dirty = true


func refill(delta: float, rate: float) -> void:
	_wait += delta
	if _wait < 0.25:
		return
	if rate > 0.0 and not _live.is_empty():
		for index: int in _live.keys():
			_data[index] -= rate * _wait
			if _data[index] <= 0.0:
				_data[index] = 0.0
				_live.erase(index)
		_dirty = true
	_wait = 0.0
	if _dirty:
		_texture.update(_image())
		_dirty = false
