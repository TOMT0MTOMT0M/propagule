extends RefCounted
## Toile de synthèse hors ligne, pensée comme de la matière : bruit filtré, chocs amortis (bulles,
## coques), frottements saccadés et grains dans des résonateurs. La hauteur et l'amplitude suivent
## des courbes calculées tous les BLOCK échantillons. Sert au chargement seulement, dans un fil de
## travail : rien n'est synthétisé pendant le jeu.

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


## Courbe aléatoire lisse entre `low` et `high`, un nouveau point environ tous les `step` s.
## Remplace les ondulations sinusoïdales : rien ne revient à période fixe.
func wander(length: float, step: float, low: float, high: float) -> Callable:
	var times := PackedFloat32Array([0.0])
	var values := PackedFloat32Array([rng.randf_range(low, high)])
	while times[times.size() - 1] < length:
		times.append(times[times.size() - 1] + step * rng.randf_range(0.4, 1.7))
		values.append(rng.randf_range(low, high))
	return func(t: float) -> float:
		var i := clampi(times.bsearch(t, false), 1, times.size() - 1)
		var x := smoothstep(times[i - 1], times[i], t)
		return lerpf(values[i - 1], values[i], x)


## Choc amorti : bulle (rise > 0, la hauteur monte), goutte ou mode d'une coque.
func ping(
	start: float, hz: float, decay: float, amp: float, pan := 0.0, rise := 0.0, attack := 0.0006
) -> void:
	var gains := _pan_gains(pan)
	var first := int(start * rate)
	var count := mini(int(decay * 6.0 * rate), frames - first)
	var fall := exp(-1.0 / (decay * rate))
	var soft := _attack_step(attack)
	var env := amp
	var onset := 0.0
	var phase := 0.0
	var step := TAU * hz / rate
	var grow := step * rise / (decay * 6.0 * rate)
	for n in count:
		onset += (1.0 - onset) * soft
		var v := sin(phase) * env * onset
		left[first + n] += v * gains.x
		right[first + n] += v * gains.y
		phase += step
		step += grow
		env *= fall


func _attack_step(attack: float) -> float:
	return 1.0 - exp(-1.0 / (attack * rate))


## Frottement saccadé (colle, glisse) : des impulsions irrégulières frappent des résonances
## inharmoniques. `speed` : impulsions par seconde. `modes` : [Hz, amortissement en s, niveau].
func grind(
	start: float,
	length: float,
	speed: Variant,
	amp: Variant,
	modes: Array,
	pan := 0.0,
	jitter := 0.6
) -> void:
	var gains := _pan_gains(pan)
	var first := int(start * rate)
	var count := mini(int(length * rate), frames - first)
	var hits := PackedFloat32Array()
	hits.resize(count)
	var t := 0.0
	while t < length:
		var at := int(t * rate)
		if at < count:
			var push := _at(amp, t) * rng.randf_range(0.25, 1.0)
			# Chaque accroche est une petite rafale, pas une impulsion propre.
			for n in mini(rng.randi_range(3, 24), count - at):
				hits[at + n] += (rng.randf() * 2.0 - 1.0) * push
		t += maxf(0.001, (1.0 + rng.randf_range(-jitter, jitter)) / _at(speed, t))
	for mode: Array in modes:
		var r := exp(-1.0 / (float(mode[1]) * rate))
		var w := TAU * float(mode[0]) * rng.randf_range(0.97, 1.03) / rate
		var c1 := 2.0 * r * cos(w)
		var c2 := -r * r
		var level := float(mode[2]) * sin(w) * 0.35
		var y1 := 0.0
		var y2 := 0.0
		for n in count:
			var y := hits[n] + c1 * y1 + c2 * y2
			y2 = y1
			y1 = y
			left[first + n] += y * level * gains.x
			right[first + n] += y * level * gains.y


## Grains de bruit dans un résonateur étroit dont la hauteur dérive : une matière qui chante
## sans jamais tracer de raie pure. `decay` : temps d'amortissement de la résonance.
func resonate(
	start: float, length: float, hz: Variant, decay: float, amp: Variant, pan := 0.0
) -> void:
	var gains := _pan_gains(pan)
	var first := int(start * rate)
	var last := mini(first + int(length * rate), frames)
	var r := exp(-1.0 / (decay * rate))
	var scale := sqrt(1.0 - r * r) * 0.5
	var y1 := 0.0
	var y2 := 0.0
	var grain := 0.0
	var grain_goal := 0.0
	var a := _at(amp, 0.0)
	var i := first
	while i < last:
		var stop := mini(i + BLOCK, last)
		var t := float(stop - first) / rate
		var w := TAU * _at(hz, t) * rng.randf_range(0.994, 1.006) / rate
		var c1 := 2.0 * r * cos(w)
		var c2 := -r * r
		var drive := scale * sin(w)
		var a_step := (_at(amp, t) - a) / (stop - i)
		if rng.randf() < 0.22:
			grain_goal = pow(rng.randf(), 3.0) * 2.5
		while i < stop:
			grain += (grain_goal - grain) * 0.004
			var y := (rng.randf() * 2.0 - 1.0) * grain * drive + c1 * y1 + c2 * y2
			y2 = y1
			y1 = y
			left[i] += y * a * gains.x
			right[i] += y * a * gains.y
			a += a_step
			i += 1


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


## `drive` : saturation douce (1 presque propre, 3 franchement sale). `hiss` : souffle.
func to_stream(looped := false, peak := 0.85, drive := 1.6, hiss := 0.0015) -> AudioStreamWAV:
	var top := 0.0001
	for i in frames:
		top = maxf(top, maxf(absf(left[i]), absf(right[i])))
	var shape := drive / top
	var gain := peak * 32767.0 / tanh(drive)
	var edge := 0 if looped else int(0.004 * rate)
	var data := PackedByteArray()
	data.resize(frames * 4)
	for i in frames:
		var g := gain
		var fade := 1.0
		if i < edge:
			fade = float(i) / edge
		elif frames - i <= edge:
			fade = float(frames - 1 - i) / edge
		g *= fade
		var noise_floor := (rng.randf() - 0.5) * hiss * 32767.0 * fade
		data.encode_s16(i * 4, clampi(int(tanh(left[i] * shape) * g + noise_floor), -32767, 32767))
		data.encode_s16(
			i * 4 + 2, clampi(int(tanh(right[i] * shape) * g + noise_floor), -32767, 32767)
		)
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
	# Au-delà de `sqrt(d² + 4) - d`, le filtre diverge près de Nyquist : on reste 10 % dessous.
	var ceiling := 0.9 * (sqrt(damping * damping + 4.0) - damping)
	var low := 0.0
	var mid := 0.0
	var i := first
	while i < last:
		var stop := mini(i + BLOCK, last)
		var t := float(stop - first) / rate
		var f := minf(2.0 * sin(PI * minf(_at(cutoff, t) / rate, 0.16)), ceiling)
		var a_step := (_at(amp, t) * gain - a) / (stop - i)
		while i < stop:
			low += f * mid
			mid += f * (rng.randf() * 2.0 - 1.0 - low - damping * mid)
			buffer[i] += (mid if band else low) * a
			a += a_step
			i += 1
