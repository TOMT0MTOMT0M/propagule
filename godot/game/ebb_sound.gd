extends Node
## Les sons de l'Étiage, faits par code : l'eau qui s'en va, le cœur, l'air qu'on tire, la
## toux, et la première inspiration.

const Buses := preload("res://audio/sound_buses.gd")
const RATE := 22050

var _drain := AudioStreamPlayer.new()
var _breath := AudioStreamPlayer.new()
var _heart := AudioStreamPlayer.new()
var _once := AudioStreamPlayer.new()
var _rng := RandomNumberGenerator.new()
var _next_beat := 0.0
var _clock := 0.0
## 0 calme, 1 l'eau presque partie : le cœur s'accélère.
var strain := 0.0


func _ready() -> void:
	Buses.ensure()
	_rng.seed = 4
	for player: AudioStreamPlayer in [_drain, _breath, _heart, _once]:
		player.bus = Buses.SFX
		add_child(player)
	_drain.stream = _noise(2.0, 0.06, true, func(t: float) -> float: return 0.7 + 0.3 * sin(t * 9.0))
	_drain.volume_db = -14.0
	_drain.play()
	_breath.stream = _noise(1.5, 0.22, true, func(_t: float) -> float: return 1.0)
	_breath.volume_db = -60.0
	_breath.play()
	_heart.stream = _thump()
	_heart.volume_db = -7.0


func _process(delta: float) -> void:
	_clock += delta
	if _clock >= _next_beat and strain >= 0.0:
		_heart.play()
		_next_beat = _clock + lerpf(1.15, 0.45, clampf(strain, 0.0, 1.0))


## `charge` de 0 à 1 tant qu'on inspire, négatif au repos.
func inhale(charge: float) -> void:
	_breath.volume_db = -60.0 if charge < 0.0 else lerpf(-24.0, -5.0, charge)
	_breath.pitch_scale = lerpf(0.5, 1.5, maxf(charge, 0.0))


func cough() -> void:
	_once.stream = _noise(
		0.55, 0.35, false, func(t: float) -> float: return exp(-t * 14.0) + exp(-absf(t - 0.22) * 22.0)
	)
	_once.volume_db = -6.0
	_once.play()


func drown() -> void:
	_once.stream = _tones([110.0, 82.0], 0.9, 1.6)
	_once.volume_db = -8.0
	_once.play()


## Le silence, puis un accord qui s'ouvre et un long souffle dehors.
func born() -> void:
	strain = -1.0
	create_tween().tween_property(_drain, "volume_db", -60.0, 0.5)
	inhale(-1.0)
	_once.stream = _tones([196.0, 293.66, 392.0, 493.88, 587.33], 3.6, 0.55)
	_once.volume_db = -3.0
	_once.play()
	_breath.stream = _noise(
		2.6, 0.12, false, func(t: float) -> float: return smoothstep(0.0, 0.5, t) * exp(-t * 1.1)
	)
	_breath.volume_db = -8.0
	_breath.pitch_scale = 1.0
	_breath.play()


func stop_all() -> void:
	create_tween().tween_property(_once, "volume_db", -60.0, 1.2)


func _wave(samples: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var made := AudioStreamWAV.new()
	made.format = AudioStreamWAV.FORMAT_16_BITS
	made.mix_rate = RATE
	made.data = bytes
	if loop:
		made.loop_mode = AudioStreamWAV.LOOP_FORWARD
		made.loop_end = samples.size()
	return made


func _noise(seconds: float, open: float, loop: bool, shape: Callable) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(int(seconds * RATE))
	var low := 0.0
	var lower := 0.0
	for i in samples.size():
		var white := _rng.randf_range(-1.0, 1.0)
		low += (white - low) * open
		lower += (low - lower) * open
		samples[i] = lower * 2.6 * float(shape.call(float(i) / RATE))
	return _wave(samples, loop)


func _thump() -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(int(0.42 * RATE))
	for i in samples.size():
		var t := float(i) / RATE
		var first := sin(TAU * 58.0 * t) * exp(-t * 22.0)
		var second := 0.0
		if t > 0.17:
			second = sin(TAU * 48.0 * (t - 0.17)) * exp(-(t - 0.17) * 26.0)
		samples[i] = (first + 0.7 * second) * 0.9
	return _wave(samples, false)


## Des notes qui entrent l'une après l'autre et s'éteignent.
func _tones(notes: Array, seconds: float, decay: float) -> AudioStreamWAV:
	var samples := PackedFloat32Array()
	samples.resize(int(seconds * RATE))
	for i in samples.size():
		var t := float(i) / RATE
		var sum := 0.0
		for n in notes.size():
			var since := t - n * 0.11
			if since > 0.0:
				var freq: float = notes[n]
				sum += (
					(sin(TAU * freq * since) + 0.3 * sin(TAU * freq * 2.003 * since))
					* minf(since * 6.0, 1.0)
					* exp(-since * decay)
				)
		samples[i] = sum * 0.22 * minf((seconds - t) * 3.0, 1.0)
	return _wave(samples, false)
