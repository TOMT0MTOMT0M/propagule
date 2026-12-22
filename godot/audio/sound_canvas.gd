extends RefCounted
## Toile de synthèse hors ligne : deux primitives (oscillateur, bruit filtré) dont la hauteur et
## l'amplitude suivent des courbes calculées tous les BLOCK échantillons. Sert au chargement
## seulement, dans un fil de travail : rien n'est synthétisé pendant le jeu.

const BLOCK := 128

var rate: int
var frames: int
var left: PackedFloat32Array
var right: PackedFloat32Array
var rng := RandomNumberGenerator.new()


func _init(seconds: float, sample_rate: int, random_seed: int) -> void:
	rate = sample_rate
	frames = int(seconds * sample_rate)
	left.resize(frames)
	right.resize(frames)
	rng.seed = random_seed


## `freq` et `amp` : float, ou Callable(t: float) -> float avec t compté depuis `start`.
## `detune` écarte les deux oreilles (rapport de fréquence) pour élargir l'image.
func tone(
	start: float, length: float, freq: Variant, amp: Variant, pan := 0.0, detune := 0.0
) -> void:
	var gains := _pan_gains(pan)
	var phase := rng.randf() * TAU if detune != 0.0 else 0.0
	_osc(left, start, length, freq, amp, gains.x, 1.0 - detune, phase)
	_osc(right, start, length, freq, amp, gains.y, 1.0 + detune, phase * 1.7)


## Bruit blanc dans un filtre à variable d'état. `resonance` proche de 0 : filtre large ;
## proche de 1 : presque une note. `band` : passe-bande, sinon passe-bas.
func noise(
	start: float,
	length: float,
	cutoff: Variant,
	amp: Variant,
	resonance := 0.0,
	band := false,
	pan := 0.0
) -> void:
	var gains := _pan_gains(pan)
	_filtered_noise(left, start, length, cutoff, amp, gains.x, resonance, band)
	_filtered_noise(right, start, length, cutoff, amp, gains.y, resonance, band)


## Replie la fin sur le début (puissance constante) : la boucle devient sans couture.
## La toile raccourcit de `seconds`.
func fold_loop(seconds: float) -> void:
	var overlap := int(seconds * rate)
	frames -= overlap
	for i in overlap:
		var x := float(i) / overlap
		var fade_in := sqrt(x)
		var fade_out := sqrt(1.0 - x)
		left[i] = left[i] * fade_in + left[frames + i] * fade_out
		right[i] = right[i] * fade_in + right[frames + i] * fade_out
	left.resize(frames)
	right.resize(frames)


func to_stream(looped := false, peak := 0.85) -> AudioStreamWAV:
	var top := 0.0001
	for i in frames:
		top = maxf(top, maxf(absf(left[i]), absf(right[i])))
	var gain := peak * 32767.0 / top
	var edge := 0 if looped else int(0.004 * rate)
	var data := PackedByteArray()
	data.resize(frames * 4)
	for i in frames:
		var g := gain
		if i < edge:
			g *= float(i) / edge
		elif frames - i <= edge:
			g *= float(frames - 1 - i) / edge
		data.encode_s16(i * 4, int(left[i] * g))
		data.encode_s16(i * 4 + 2, int(right[i] * g))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = true
	stream.data = data
	if looped:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = frames
	return stream


static func _pan_gains(pan: float) -> Vector2:
	var angle := (clampf(pan, -1.0, 1.0) + 1.0) * PI / 4.0
	return Vector2(cos(angle), sin(angle))


static func _at(curve: Variant, t: float) -> float:
	return curve.call(t) if curve is Callable else float(curve)


func _osc(
	buffer: PackedFloat32Array,
	start: float,
	length: float,
	freq: Variant,
	amp: Variant,
	gain: float,
	ratio: float,
	phase: float
) -> void:
	var first := int(start * rate)
	var last := mini(first + int(length * rate), frames)
	var a := _at(amp, 0.0) * gain
	var i := first
	while i < last:
		var stop := mini(i + BLOCK, last)
		var t := float(stop - first) / rate
		var step := TAU * _at(freq, t) * ratio / rate
		var a_step := (_at(amp, t) * gain - a) / (stop - i)
		while i < stop:
			buffer[i] += sin(phase) * a
			phase += step
			a += a_step
			i += 1
		phase = fmod(phase, TAU)


func _filtered_noise(
	buffer: PackedFloat32Array,
	start: float,
	length: float,
	cutoff: Variant,
	amp: Variant,
	gain: float,
	resonance: float,
	band: bool
) -> void:
	var first := int(start * rate)
	var last := mini(first + int(length * rate), frames)
	var a := _at(amp, 0.0) * gain
	var damping := 2.0 * (1.0 - clampf(resonance, 0.0, 0.995))
	var low := 0.0
	var mid := 0.0
	var i := first
	while i < last:
		var stop := mini(i + BLOCK, last)
		var t := float(stop - first) / rate
		var f := 2.0 * sin(PI * minf(_at(cutoff, t) / rate, 0.16))
		var a_step := (_at(amp, t) * gain - a) / (stop - i)
		while i < stop:
			low += f * mid
			mid += f * (rng.randf() * 2.0 - 1.0 - low - damping * mid)
			buffer[i] += (mid if band else low) * a
			a += a_step
			i += 1
