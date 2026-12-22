extends RefCounted
## Synthèse source-filtre d'un cri. Source (cordes, syrinx à deux voix, stridulation ou clics),
## conduit vocal (résonateurs parallèles déduits de sa longueur), sac résonant, souffle et
## irrégularités. Déterministe pour (corps, émotion, numéro du cri). Code original.

const Body := preload("res://audio/voice/voice_body.gd")
const Gestures := preload("res://audio/voice/voice_gestures.gd")

const RATE := 32000
const BLOCK := 64
const TAIL := 0.12
const MAX_FORMANTS := 14


static func render(body: Body, emotion: String, index: int) -> PackedFloat32Array:
	var now := RandomNumberGenerator.new()
	now.seed = hash("call|%s|%s|%d" % [body.key(), emotion, index])
	var out: PackedFloat32Array
	if emotion == "brood":
		out = _cluster(body, now)
	elif emotion == "chosen":
		out = _raw(body.young_one(_seeded(body)), emotion, now)
	else:
		out = _raw(body, emotion, now)
	_finish(out, minf(float(Gestures.colored(emotion, body).level), 0.95))
	return out


static func _seeded(body: Body) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("young|%s" % body.key())
	return rng


## La portée : trois petits qui se répondent en grappe irrégulière.
static func _cluster(body: Body, now: RandomNumberGenerator) -> PackedFloat32Array:
	var litter := _seeded(body)
	var out := PackedFloat32Array()
	var at := 0.0
	for i in 3:
		var part := _raw(body.young_one(litter), "brood", now)
		var peak := 0.0001
		for v in part:
			peak = maxf(peak, absf(v))
		var gain := now.randf_range(0.5, 1.0) / peak
		var first := int(at * RATE)
		if out.size() < first + part.size():
			out.resize(first + part.size())
		for n in part.size():
			out[first + n] += part[n] * gain
		at += now.randf_range(0.14, 0.45)
	return out


## Un cri avant mise à niveau.
static func _raw(body: Body, emotion: String, now: RandomNumberGenerator) -> PackedFloat32Array:
	var who := RandomNumberGenerator.new()
	if body.timbre_seed != 0:
		who.seed = body.timbre_seed
	else:
		who.seed = hash("who|%d|%s" % [body.individual, body.label])
	var gesture := Gestures.colored(emotion, body)
	var mark := Body.hunter_trait(body.genre)
	var layer: StringName = mark.get("layer", &"")
	var size_scale := clampf(pow(body.mass_kg / 10.0, 0.11), 0.6, 1.7)
	var syllables: Array = Gestures.plan(emotion, size_scale, now)
	if emotion == "call" and body.call_notes == 1:
		syllables.resize(1)
	syllables = Gestures.shape(syllables, emotion, body)
	if mark.has("pitch"):
		gesture.rough = float(gesture.rough) + float(mark.rough)
		var longer := 0.0
		for syllable: Dictionary in syllables:
			syllable.at += longer
			longer += syllable.length * (float(mark.length) - 1.0)
			syllable.length *= float(mark.length)
			for p in syllable.pitch.size():
				syllable.pitch[p] *= float(mark.pitch)
			for p in syllable.open.size():
				syllable.open[p] *= float(mark.open)
	if layer == &"hiccup":
		syllables = _hiccup(syllables)
	var prelude: float = mark.get("prelude", 0.0)
	for syllable: Dictionary in syllables:
		syllable.at += prelude
	var last: Dictionary = syllables[-1]
	var seconds: float = last.at + last.length + TAIL + (0.45 if body.sac else 0.0)
	if layer == &"clicks":
		seconds += 0.2
	var frames := int(seconds * RATE)
	var voiced := PackedFloat32Array()
	voiced.resize(frames)
	var openness := PackedFloat32Array()
	openness.resize(frames / BLOCK + 1)
	for syllable: Dictionary in syllables:
		var first := int(syllable.at * RATE)
		var count := mini(int(syllable.length * RATE), frames - first)
		for b in range(first / BLOCK, mini((first + count) / BLOCK + 1, openness.size())):
			var x := float(b * BLOCK - first) / count
			openness[b] = Gestures.sample(syllable.open, x) * body.mouth
		match body.source:
			Body.Source.STRIDULATION:
				_stridulate(voiced, first, count, syllable, body, gesture, who.seed, now)
			Body.Source.CLICKS:
				_click(voiced, first, count, syllable, body, gesture, now)
			_:
				_phonate(voiced, first, count, syllable, body, gesture, now)
		if layer == &"twin":
			# Une seconde gorge, une quarte et demie plus haut, au contour retourné.
			var other := syllable.duplicate()
			# Mouvement contraire : elle descend quand la première monte.
			var turned: PackedFloat32Array = syllable.pitch.duplicate()
			for p in turned.size():
				turned[p] = 1.42 * maxf(2.0 * float(mark.centre) - turned[p], 0.4)
			other.pitch = turned
			var late := mini(first + int(0.05 * RATE), frames - 1)
			_phonate(voiced, late, mini(count, frames - late), other, body, gesture, now)
	var out := _tract(voiced, openness, body, who)
	if body.sac:
		_add_sac(out, voiced, body, who)
	# Grelottement, puis pulsation du genre.
	if body.cold > 0.0:
		_pulse(out, 11.0, 0.7 * body.cold)
	if mark.has("am_hz"):
		_pulse(out, mark.am_hz, mark.am_depth)
	var last_end: float = last.at + last.length
	match layer:
		&"growl":
			_chest(out, voiced, body.base_pitch() * float(mark.pitch))
		&"clicks":
			_roll(out, body, prelude, last_end, now)
		&"whistle":
			_whistle(out, body, now)
		&"knocks":
			_knocks(out, body, now)
	return out


static func _hiccup(syllables: Array) -> Array:
	var out := []
	var shift := 0.0
	for syllable: Dictionary in syllables:
		var at: float = syllable.at + shift
		var piece := maxf(syllable.length * 0.3, 0.07)
		for k in 3:
			var note := syllable.duplicate()
			note.at = at
			note.length = piece
			var pitch: PackedFloat32Array = syllable.pitch.duplicate()
			for p in pitch.size():
				pitch[p] *= 1.75 if k == 1 else 0.82
			note.pitch = pitch
			note.amp = PackedFloat32Array([0.2, 1.0, 0.7, 0.0])
			out.append(note)
			at += piece + 0.05
		shift += at - (syllable.at + shift) - syllable.length
	return out


static func _pulse(out: PackedFloat32Array, hz: float, depth: float) -> void:
	for n in out.size():
		var wave := 0.5 + 0.5 * cos(TAU * hz * n / RATE)
		out[n] *= 1.0 - depth * wave * wave


static func _peak(samples: PackedFloat32Array) -> float:
	var peak := 0.0001
	for v in samples:
		peak = maxf(peak, absf(v))
	return peak


## Choc résonant amorti, ajouté à l'instant `at`.
static func _strike(
	out: PackedFloat32Array,
	at: float,
	hz: float,
	decay: float,
	gain: float,
	now: RandomNumberGenerator
) -> void:
	var first := int(at * RATE)
	for k in mini(int(decay * 6.0 * RATE), out.size() - first):
		var t := float(k) / RATE
		var v := sin(TAU * hz * t) * exp(-t / decay)
		v += now.randf_range(-0.7, 0.7) * exp(-t / 0.0006)
		out[first + k] += v * gain * minf(1.0, k / 12.0)


## Poitrine : une résonance sur la fondamentale grave, que le conduit seul laisse passer à peine.
static func _chest(out: PackedFloat32Array, source: PackedFloat32Array, hz: float) -> void:
	var low := PackedFloat32Array()
	low.resize(out.size())
	var r := exp(-1.0 / (0.012 * RATE))
	var c1 := 2.0 * r * cos(TAU * maxf(hz, 45.0) / RATE)
	var y1 := 0.0
	var y2 := 0.0
	for n in source.size():
		var y := source[n] + c1 * y1 - r * r * y2
		y2 = y1
		y1 = y
		low[n] = y
	_pulse(low, 8.5, 0.92)
	var gain := 0.7 * _peak(out) / _peak(low)
	for n in out.size():
		out[n] += low[n] * gain


## Clics secs qui s'accélèrent avant la voix, puis trois qui ralentissent après.
static func _roll(
	out: PackedFloat32Array, body: Body, prelude: float, after: float, now: RandomNumberGenerator
) -> void:
	var gain := _peak(out) * 0.75
	var hz := clampf(5.0 * Body.SOUND_SPEED / (4.0 * body.tract_length()), 1100.0, 4200.0)
	var at := 0.012
	var gap := 0.085
	while at < prelude:
		_strike(out, at, hz, 0.004, gain * (0.5 + 0.5 * at / prelude), now)
		at += gap
		gap = maxf(gap * 0.8, 0.024)
	at = after + 0.03
	gap = 0.04
	for i in 3:
		_strike(out, at, hz * 0.92, 0.004, gain * (0.6 - 0.15 * i), now)
		at += gap
		gap *= 1.5


## Sifflement qui monte de plus d'une octave et chevauche l'attaque de la voix.
static func _whistle(out: PackedFloat32Array, body: Body, now: RandomNumberGenerator) -> void:
	var gain := _peak(out) * 0.42
	var low := clampf(2100.0 * pow(body.mass_kg, -0.15) * body.tune, 600.0, 2400.0)
	var count := mini(int(0.68 * RATE), out.size())
	var phase := 0.0
	var noise := 0.0
	for n in count:
		var x := float(n) / count
		var hz := low * pow(2.3, x * x * (3.0 - 2.0 * x)) * (1.0 + 0.012 * sin(TAU * 17.0 * x))
		phase += TAU * hz * (1.0 + 0.012 * now.randfn(0.0, 1.0)) / RATE
		noise += 0.3 * (now.randf_range(-1.0, 1.0) - noise)
		var v := sin(phase) + 0.12 * sin(phase * 2.0) + noise * 0.25
		out[n] += v * gain * pow(sin(PI * x), 0.7)


## Trois coups sourds dans la gorge avant la voix.
static func _knocks(out: PackedFloat32Array, body: Body, now: RandomNumberGenerator) -> void:
	var gain := _peak(out) * 0.9
	var hz := clampf(0.8 * Body.SOUND_SPEED / (4.0 * body.tract_length()), 90.0, 320.0)
	for i in 3:
		_strike(out, 0.015 + 0.16 * i, hz * (1.0 - 0.07 * i), 0.03, gain, now)


## Cordes vocales ou syrinx : impulsions à fermeture brusque, réglées cycle par cycle.
static func _phonate(
	out: PackedFloat32Array,
	first: int,
	count: int,
	syllable: Dictionary,
	body: Body,
	gesture: Dictionary,
	now: RandomNumberGenerator
) -> void:
	var syrinx := body.source == Body.Source.SYRINX
	var base := body.base_pitch() * (1.0 + 0.09 * sin(float(body.individual) * 2.399))
	var lean := sin(float(body.individual)) + body.oblique
	var tuned: bool = gesture.has("notes")
	if tuned:
		# Le ré le plus proche de la voix de ce corps : le chant s'accorde à la musique.
		base = 73.416 * pow(2.0, roundf(log(base / 73.416) / log(2.0)))
	var rough := clampf(body.roughness + 0.35 * body.diet + float(gesture.rough), 0.0, 1.0)
	if tuned:
		rough *= 0.25
	var jitter := 0.008 + 0.075 * rough * rough
	var shimmer := 0.04 + 0.3 * rough
	var breath := 0.06 + float(gesture.breath) + 0.18 * rough
	var open_q := lerpf(0.72, 0.5, clampf(float(gesture.level) * 1.1 - 0.2, 0.0, 1.0))
	if syrinx:
		open_q = 0.62
	var second := 1.19 + 0.34 * fmod(float(body.individual) * 0.618, 1.0)
	if body.second_ratio > 0.0:
		second = body.second_ratio
	var shiver := 0.06 * body.cold
	var pulse_hz: float = gesture.pulse_hz
	var pulse_depth: float = gesture.pulse
	var phase := now.randf()
	var phase_b := now.randf()
	var cycle_pitch := 1.0
	var cycle_amp := 1.0
	var sub := 0.0
	var odd := false
	var wander := 0.0
	var wander_to := 0.0
	var pulse_phase := now.randf()
	var prev := 0.0
	var prev_b := 0.0
	var hz := base
	var amp := 0.0
	var am := 1.0
	var noise_low := 0.0
	for n in count:
		var x := float(n) / count
		if n % 32 == 0:
			if n % 640 == 0:
				wander_to = now.randf_range(-1.0, 1.0)
			wander = lerpf(wander, wander_to, 0.12)
			hz = (
				base
				* Gestures.sample(syllable.pitch, x)
				* (1.0 + wander * (0.004 if tuned else 0.02 + 0.06 * rough))
			)
			if shiver > 0.0:
				hz *= 1.0 + shiver * sin(TAU * 10.0 * (first + n) / RATE)
			amp = Gestures.sample(syllable.amp, x) * syllable.level
		var step := minf(hz * cycle_pitch, RATE * 0.22) / RATE
		phase += step
		if phase >= 1.0:
			phase -= floorf(phase)
			odd = not odd
			cycle_pitch = 1.0 + now.randfn(0.0, jitter)
			cycle_amp = maxf(0.15, 1.0 + now.randfn(0.0, shimmer))
			# Sous-harmoniques : des bouffées où un cycle sur deux diffère.
			if sub <= 0.0 and now.randf() < 0.035 * rough:
				sub = now.randf_range(0.5, 1.0)
			elif now.randf() < 0.05:
				sub = 0.0
			if odd and sub > 0.0:
				cycle_amp *= 1.0 - 0.75 * sub
				cycle_pitch *= 1.0 + 0.09 * sub
		# Débit glottique (montée lente, fermeture sèche), puis sa dérivée.
		var flow := 0.0
		if phase < open_q * 0.65:
			flow = 0.5 - 0.5 * cos(PI * phase / (open_q * 0.65))
		elif phase < open_q:
			flow = cos(PI * 0.5 * (phase - open_q * 0.65) / (open_q * 0.35))
		var v := (flow - prev) / maxf(step, 0.002) * 0.16 * cycle_amp
		prev = flow
		noise_low += 0.55 * (now.randf_range(-1.0, 1.0) - noise_low)
		v += noise_low * breath * (0.25 + flow) * 1.3
		if syrinx:
			# Seconde membrane : contour oblique, couplée à la première (biphonation).
			phase_b += step * second * (1.0 + 0.45 * (x - 0.5) * lean)
			phase_b -= floorf(phase_b)
			var flow_b := 0.0
			if phase_b < 0.6:
				flow_b = sin(PI * phase_b / 0.6)
				flow_b *= flow_b
			var w := (flow_b - prev_b) / maxf(step * second, 0.002) * 0.14
			prev_b = flow_b
			v = v * 0.75 + w * (0.5 + 0.5 * sin(PI * x)) + v * w * 0.9
		if pulse_depth > 0.0:
			if n % 32 == 0:
				pulse_phase += 32.0 * pulse_hz * (1.0 + 0.3 * wander) / RATE
				pulse_phase -= floorf(pulse_phase)
				am = 1.0 - pulse_depth * pow(0.5 + 0.5 * cos(TAU * pulse_phase), 2.0)
			v *= am
		out[first + n] += v * amp


## Grattoir sur une râpe : chaque dent heurte des résonances d'élytre, amorties, inharmoniques.
static func _stridulate(
	out: PackedFloat32Array,
	first: int,
	count: int,
	syllable: Dictionary,
	body: Body,
	gesture: Dictionary,
	who_seed: int,
	now: RandomNumberGenerator
) -> void:
	var carrier := 2600.0 * pow(body.mass_kg, -0.3) * (0.9 + 0.02 * (who_seed % 11))
	var teeth := carrier * 0.21
	var strokes := maxi(1, int(float(count) / RATE / 0.13))
	var stroke := float(count) / strokes
	var excite := PackedFloat32Array()
	excite.resize(count)
	var at := 0.0
	while at < count:
		var x := at / count
		var inside := fmod(at, stroke) / stroke
		# Aller de l'archet fort, retour court et faible, petit silence.
		var bow := sin(PI * inside / 0.66) if inside < 0.66 else 0.0
		if inside > 0.74 and inside < 0.96:
			bow = 0.35
		var hit: float = bow * Gestures.sample(syllable.amp, x) * syllable.level
		var i := int(at)
		for k in mini(12, count - i):
			excite[i + k] += (
				hit * now.randf_range(-1.0, 1.0) * exp(-k / 3.0) * now.randf_range(0.5, 1.4)
			)
		var rate := teeth * Gestures.sample(syllable.pitch, x) * (0.6 + 0.6 * bow)
		at += RATE / rate * (1.0 + now.randfn(0.0, 0.06 + 0.12 * body.roughness))
	var rough: float = gesture.rough
	for mode: Array in [
		[1.0, 0.0045, 1.0], [2.31, 0.002, 0.6], [3.87, 0.0012, 0.45], [0.47, 0.006, 0.4]
	]:
		var hz: float = minf(carrier * mode[0] * (1.0 + 0.12 * rough), RATE * 0.45)
		var r := exp(-1.0 / (mode[1] * RATE))
		var c1 := 2.0 * r * cos(TAU * hz / RATE)
		var c2 := -r * r
		var gain: float = mode[2] * (1.0 - r) * 4.0
		var y1 := 0.0
		var y2 := 0.0
		for n in count:
			var y := excite[n] * gain + c1 * y1 + c2 * y2
			y2 = y1
			y1 = y
			out[first + n] += y
	for n in count:
		out[first + n] += excite[n] * 0.06


## Train de clics : la « hauteur » est la cadence ; le conduit donne le timbre.
static func _click(
	out: PackedFloat32Array,
	first: int,
	count: int,
	syllable: Dictionary,
	body: Body,
	gesture: Dictionary,
	now: RandomNumberGenerator
) -> void:
	var rate := 34.0 * pow(body.mass_kg / 10.0, -0.2)
	var at := 0.0
	while at < count:
		var x := at / count
		var hit: float = (0.35 + 0.65 * Gestures.sample(syllable.amp, x)) * syllable.level
		hit *= now.randf_range(0.5, 1.0) * 5.0
		var i := first + int(at)
		var width := 0.00025 * RATE * now.randf_range(0.6, 1.8)
		for k in mini(int(width * 6.0), out.size() - i):
			var shape := exp(-k / width)
			out[i + k] += hit * shape * ((1.0 if k < 3 else 0.0) + now.randf_range(-0.6, 0.6))
		# Doublets de temps en temps, plus fréquents sous l'effet de la peur.
		if now.randf() < 0.08 + float(gesture.rough) * 0.4:
			at += RATE * now.randf_range(0.004, 0.009)
		else:
			var speed := rate * pow(Gestures.sample(syllable.pitch, x), 2.2)
			at += RATE / speed * (1.0 + now.randfn(0.0, 0.14))


## Conduit vocal : tube fermé à la source, F_n = (2n-1) c / 4L, déformé par individu et par la
## bouche. Résonateurs passe-bande en parallèle, coefficients recalculés tous les BLOCK.
static func _tract(
	source: PackedFloat32Array, openness: PackedFloat32Array, body: Body, who: RandomNumberGenerator
) -> PackedFloat32Array:
	var frames := source.size()
	var out := PackedFloat32Array()
	out.resize(frames)
	var quarter := Body.SOUND_SPEED / (4.0 * body.tract_length())
	var stridulates := body.source == Body.Source.STRIDULATION
	var direct := 1.0 if stridulates else 0.04
	for n in frames:
		out[n] = source[n] * direct
	if stridulates:
		return out
	var formants := 0
	for i in MAX_FORMANTS:
		var spread := who.randf_range(0.86, 1.15) * body.formant_scale
		var centre := quarter * (2 * i + 1) * spread
		if centre * 1.15 > RATE * 0.47:
			break
		formants += 1
		var gain := (1.0 / (1.0 + 0.28 * i)) * (1.0 if i % 2 == 0 else -1.0)
		# Un animal qui mange de la chair garde plus d'énergie dans le haut du spectre.
		gain *= lerpf(1.0, 1.0 + 0.12 * i, body.diet)
		var x1 := 0.0
		var x2 := 0.0
		var y1 := 0.0
		var y2 := 0.0
		for b in openness.size():
			var open := openness[b]
			var hz := centre
			if i == 0:
				hz *= lerpf(0.65, 1.45, open)
			elif i == 1:
				hz *= lerpf(0.9, 1.1, open)
			hz = clampf(hz, 40.0, RATE * 0.47)
			var width := 45.0 + hz * (0.075 + 0.07 * (1.0 - open))
			var w := TAU * hz / RATE
			var alpha := sin(w) * width / (2.0 * hz)
			var b0 := alpha / (1.0 + alpha)
			var a1 := -2.0 * cos(w) / (1.0 + alpha)
			var a2 := (1.0 - alpha) / (1.0 + alpha)
			# Bouche fermée : les formants hauts sont étouffés.
			var level := gain * (1.0 if i == 0 else lerpf(0.25, 1.0, open))
			for n in range(b * BLOCK, mini((b + 1) * BLOCK, frames)):
				var x := source[n]
				var y := b0 * (x - x2) - a1 * y1 - a2 * y2
				x2 = x1
				x1 = x
				y2 = y1
				y1 = y
				out[n] += y * level
	if formants == 0:
		for n in frames:
			out[n] = source[n]
	return out


## Sac résonant : membrane grave à longue traîne, qui gonfle avec du retard.
static func _add_sac(
	out: PackedFloat32Array, source: PackedFloat32Array, body: Body, who: RandomNumberGenerator
) -> void:
	var hz := 190.0 * pow(maxf(body.sac_litres, 0.05), -0.33) * who.randf_range(0.9, 1.1)
	for mode: Array in [[1.0, 0.09, 1.1], [1.58, 0.05, 0.6]]:
		var r := exp(-1.0 / (mode[1] * RATE))
		var c1: float = 2.0 * r * cos(TAU * hz * mode[0] / RATE)
		var c2 := -r * r
		var gain: float = mode[2] * (1.0 - r) * 3.0
		var y1 := 0.0
		var y2 := 0.0
		var swell := 0.0
		for n in out.size():
			swell += (absf(source[n]) - swell) * 0.0007
			var y := source[n] * gain * (0.4 + minf(swell * 3.0, 1.0)) + c1 * y1 + c2 * y2
			y2 = y1
			y1 = y
			out[n] += y


## Retrait du continu, saturation douce, niveau selon l'émotion, fondus.
static func _finish(out: PackedFloat32Array, level: float) -> void:
	var prev := 0.0
	var high := 0.0
	var peak := 0.0001
	for n in out.size():
		high = 0.995 * (high + out[n] - prev)
		prev = out[n]
		out[n] = high
		peak = maxf(peak, absf(high))
	var fade := int(0.004 * RATE)
	var end := out.size() - 1
	var target := level * 0.92
	for n in out.size():
		var v := out[n] / peak * 1.35
		v = v / (1.0 + absf(v) * 0.35) * (1.35 * 0.35 + 1.0) / 1.35
		out[n] = v * target * minf(1.0, float(mini(n, end - n)) / fade)


static func to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for n in samples.size():
		bytes.encode_s16(n * 2, int(clampf(samples[n], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	return wav
