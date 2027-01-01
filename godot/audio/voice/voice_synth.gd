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
## Part des cris d'un genre qui portent son accident.
const ACCIDENT_ODDS := 0.45
## Durée maximale (s) du cri d'un chasseur.
const HUNT_SPAN := 2.2
## Saturation d'un train de clics : sa crête isolée le laisserait 8 dB sous les autres voix.
const CLICK_DRIVE := 5.5
const CLICK_TOP_HZ := 5500.0
## Fondamentale (Hz) sous laquelle une gorge reçoit des harmoniques de présence.
const LOW_VOICE := 110.0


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
	if not body.figure.is_empty():
		gesture.merge(body.figure["voice"], true)
		syllables = Gestures.figured(body.figure["notes"], syllables, now)
	if emotion == "call" and body.call_notes == 1:
		syllables.resize(1)
	var tuned: bool = gesture.has("notes")
	if mark.has("score") and not tuned:
		syllables = Gestures.scored(mark.score, syllables, size_scale, now)
	syllables = Gestures.shape(syllables, emotion, body)
	if mark.has("pitch"):
		gesture.rough = float(gesture.rough) + float(mark.rough)
		for syllable: Dictionary in syllables:
			var pitch: PackedFloat32Array = syllable.pitch
			for p in pitch.size():
				pitch[p] *= float(mark.pitch)
			syllable.pitch = pitch
			var open: PackedFloat32Array = syllable.open
			for p in open.size():
				open[p] *= float(mark.open)
			syllable.open = open
	if body.ceiling_hz > 0.0:
		_hold_under(syllables, body.ceiling_hz / body.base_pitch())
	var source: int = body.source if tuned else int(mark.get("source", body.source))
	var prelude: float = mark.get("prelude", 0.0)
	for syllable: Dictionary in syllables:
		syllable.at = float(syllable.at) + prelude
	var ring := TAIL + (0.45 if body.sac else 0.0)
	if not mark.is_empty() and not tuned:
		_fit(syllables, prelude, HUNT_SPAN - ring)
	var last: Dictionary = syllables[-1]
	var seconds := float(last.at) + float(last.length) + ring
	var frames := int(seconds * RATE)
	var voiced := PackedFloat32Array()
	voiced.resize(frames)
	var openness := PackedFloat32Array()
	openness.resize(frames / BLOCK + 1)
	for syllable: Dictionary in syllables:
		var first := int(float(syllable.at) * RATE)
		var count := mini(int(float(syllable.length) * RATE), frames - first)
		for b in range(first / BLOCK, mini((first + count) / BLOCK + 1, openness.size())):
			var x := float(b * BLOCK - first) / count
			openness[b] = Gestures.sample(syllable.open, x) * body.mouth
		match source:
			Body.Source.STRIDULATION:
				_stridulate(voiced, first, count, syllable, body, gesture, who.seed, now)
			Body.Source.CLICKS:
				_click(voiced, first, count, syllable, body, gesture, now)
			_:
				_phonate(voiced, first, count, syllable, body, gesture, source, now)
		if layer == &"twin":
			# Une seconde gorge, une quarte et demie plus haut, au contour retourné.
			var other := syllable.duplicate()
			# Mouvement contraire : elle descend quand la première monte.
			var turned: PackedFloat32Array = syllable.pitch.duplicate()
			for p in turned.size():
				turned[p] = 1.42 * maxf(2.0 * float(mark.centre) - turned[p], 0.4)
			other.pitch = turned
			var late := mini(first + int(0.05 * RATE), frames - 1)
			_phonate(voiced, late, mini(count, frames - late), other, body, gesture, source, now)
	var out := _tract(voiced, openness, body, source, float(mark.get("formants", 1.0)), who)
	if body.sac:
		_add_sac(out, voiced, body, who)
	if (
		body.base_pitch() * float(mark.get("pitch", 1.0)) < LOW_VOICE
		and source == Body.Source.FOLDS
	):
		_presence(out, now)
	var band: Array = mark.get("band", [0.0, 0.0])
	var reach := clampf(pow(body.mass_kg / 40.0, -0.2), 0.6, 1.6)
	var band_low: float = band[0]
	var band_high: float = band[1]
	if band_low > 0.0:
		_cut(out, band_low * reach, true)
	if band_high > 0.0:
		_cut(out, band_high * reach, false)
	# Grelottement, puis pulsation du genre.
	if body.cold > 0.0:
		_pulse(out, 11.0, 0.7 * body.cold)
	if mark.has("am_hz"):
		_pulse(out, mark.am_hz, mark.am_depth)
	# Tirage à part : un cri sans accident reste exactement le même.
	var odd := RandomNumberGenerator.new()
	odd.seed = hash("accident|%d" % now.seed)
	var slip := not tuned and not mark.is_empty() and odd.randf() < ACCIDENT_ODDS
	match layer:
		&"roll":
			_roll(out, syllables, body, slip)
		&"growl":
			_chest(out, voiced, body.base_pitch() * float(mark.pitch))
		&"whistle":
			_whistle(out, body, now, slip)
		&"knocks":
			_knocks(out, body, now)
		&"hoot":
			_hoot(out, syllables, body)
	if slip:
		_accident(out, StringName(body.genre), syllables, body, odd)
	if source == Body.Source.CLICKS:
		var top := _peak(out)
		for n in out.size():
			out[n] = tanh(CLICK_DRIVE * out[n] / top)
		# La saturation carre les clics : on rabote leurs fronts.
		_cut(out, CLICK_TOP_HZ, false)
	return out


## Baisse tout le contour d'un même rapport si son sommet passe `most` (le chant reste entier).
static func _hold_under(syllables: Array, most: float) -> void:
	var top := 0.0
	for syllable: Dictionary in syllables:
		for v: float in syllable.pitch:
			top = maxf(top, v)
	if top <= most:
		return
	for syllable: Dictionary in syllables:
		var pitch: PackedFloat32Array = syllable.pitch
		for p in pitch.size():
			pitch[p] *= most / top
		syllable.pitch = pitch


## Resserre les syllabes (après le prélude du genre) pour que le cri finisse avant `end` (s).
static func _fit(syllables: Array, prelude: float, end: float) -> void:
	var last: Dictionary = syllables[-1]
	var over := float(last.at) + float(last.length)
	if over <= end:
		return
	var keep := (end - prelude) / (over - prelude)
	for syllable: Dictionary in syllables:
		syllable.at = prelude + (float(syllable.at) - prelude) * keep
		syllable.length = float(syllable.length) * keep


## Corps voisé sous le roulement : un coup de gorge à chaque clic, qui monte avec lui. L'accident
## de la coureuse : les trois derniers sautent d'une sixte.
static func _roll(out: PackedFloat32Array, syllables: Array, body: Body, jump: bool) -> void:
	var gain := _peak(out) * 0.35
	var base := clampf(120.0 * pow(body.mass_kg / 40.0, -0.25) * body.tune, 80.0, 600.0)
	for i in syllables.size():
		var syllable: Dictionary = syllables[i]
		var last := i == syllables.size() - 1
		var hz := base * float(syllable.pitch[0]) / 1.5
		if jump and i >= syllables.size() - 3:
			hz *= 1.66
		var decay := 0.07 if last else 0.026
		var first := int(float(syllable.at) * RATE)
		var phase := 0.0
		for k in mini(int(decay * 5.0 * RATE), out.size() - first):
			var t := float(k) / RATE
			phase += TAU * hz * (1.0 - 0.1 * minf(t / (decay * 3.0), 1.0)) / RATE
			var v := sin(phase) + 0.2 * sin(2.0 * phase)
			var shape := minf(1.0, t / 0.003) * exp(-t / decay)
			out[first + k] += v * gain * float(syllable.level) * shape


## Un accident bref, propre au genre : la guetteuse casse sur f0/2, l'éventail bat vers 30 Hz, la
## pilleuse déraille en rugosité chaotique, la rivale s'étrangle et reprend.
static func _accident(
	out: PackedFloat32Array,
	genre: StringName,
	syllables: Array,
	body: Body,
	odd: RandomNumberGenerator
) -> void:
	var known: StringName = Body.GENRE_ALIASES.get(genre, genre)
	var longest: Dictionary = syllables[0]
	for syllable: Dictionary in syllables:
		if float(syllable.length) > float(longest.length):
			longest = syllable
	var at := float(longest.at) + float(longest.length) * odd.randf_range(0.3, 0.5)
	var span := minf(0.28, float(longest.length) * 0.45)
	if known == &"raider":
		at = syllables[-2].at
		span = float(syllables[-1].at) + float(syllables[-1].length) - at
	elif known != &"ambush" and known != &"fan" and known != &"rival":
		return
	var f0: float = body.base_pitch() * float(Body.hunter_trait(known).get("pitch", 1.0))
	var first := int(at * RATE)
	var count := mini(int(span * RATE), out.size() - first)
	var edge := 0.012 * RATE
	var phase := 0.0
	var held := 0.0
	var goal := 0.0
	var hold := 0
	for k in count:
		var w := minf(1.0, minf(k, count - 1 - k) / edge)
		var factor := 1.0
		match known:
			&"ambush":
				phase += TAU * f0 * 0.5 / RATE
				factor = 1.0 + 0.95 * w * sin(phase)
			&"fan":
				var beat := 0.5 + 0.5 * cos(TAU * 30.0 * k / RATE)
				factor = 1.0 - 0.95 * w * beat * beat
			&"raider":
				if hold <= 0:
					hold = int(RATE / odd.randf_range(55.0, 160.0))
					goal = odd.randf_range(-1.0, 0.6)
				hold -= 1
				held += 0.08 * (goal - held)
				factor = 1.0 + w * (held - 0.2)
			&"rival":
				# Un trou net au milieu, puis la reprise plus forte.
				var x := float(k) / count
				factor = 1.0 - w * smoothstep(0.05, 0.15, x) * (1.0 - smoothstep(0.4, 0.48, x))
				if x > 0.48:
					factor *= 1.0 + 0.6 * w * smoothstep(0.48, 0.56, x)
		out[first + k] *= factor


static func _pulse(out: PackedFloat32Array, hz: float, depth: float) -> void:
	for n in out.size():
		var wave := 0.5 + 0.5 * cos(TAU * hz * n / RATE)
		out[n] *= 1.0 - depth * wave * wave


static func _peak(samples: PackedFloat32Array) -> float:
	var peak := 0.0001
	for v in samples:
		peak = maxf(peak, absf(v))
	return peak


## Passe-haut ou passe-bas à 24 dB par octave : le registre d'un genre (bec, lèvres, gorge).
static func _cut(out: PackedFloat32Array, hz: float, high: bool) -> void:
	var w := TAU * minf(hz, RATE * 0.45) / RATE
	var alpha := sin(w) / (2.0 * 0.707)
	var side := 1.0 + cos(w) if high else 1.0 - cos(w)
	var b0 := side * 0.5 / (1.0 + alpha)
	var b1 := (-side if high else side) / (1.0 + alpha)
	var a1 := -2.0 * cos(w) / (1.0 + alpha)
	var a2 := (1.0 - alpha) / (1.0 + alpha)
	for stage in 2:
		var x1 := 0.0
		var x2 := 0.0
		var y1 := 0.0
		var y2 := 0.0
		for n in out.size():
			var x := out[n]
			var y := b0 * (x + x2) + b1 * x1 - a1 * y1 - a2 * y2
			x2 = x1
			x1 = x
			y2 = y1
			y1 = y
			out[n] = y


static func _rms(samples: PackedFloat32Array) -> float:
	var sum := 0.0
	for v in samples:
		sum += v * v
	return sqrt(sum / maxi(samples.size(), 1))


## Une voix très grave ne passe pas sur une petite enceinte : des harmoniques tirées de la voix
## elle-même et une rugosité battue irrégulièrement, sans monter la fondamentale.
static func _presence(out: PackedFloat32Array, now: RandomNumberGenerator) -> void:
	var peak := _peak(out)
	var rich := PackedFloat32Array()
	rich.resize(out.size())
	var beat := 0
	var period := 1
	var depth := 0.0
	for n in out.size():
		if beat >= period:
			beat = 0
			period = int(RATE / (34.0 * now.randf_range(0.7, 1.35)))
			depth = now.randf_range(0.45, 0.9)
		var x := out[n] / peak
		var gate := 1.0 - depth * float(beat) / period
		rich[n] = (tanh(5.0 * x) * 0.6 + absf(x)) * gate
		beat += 1
	_cut(rich, 190.0, true)
	_cut(rich, 1100.0, false)
	# Dosé sur l'énergie et non sur la crête : un sac grave écrase vite tout le reste.
	var gain := 0.9 * _rms(out) / maxf(_rms(rich), 0.0001)
	for n in out.size():
		out[n] += rich[n] * gain


## Gorge tenue sous la râpe : une note pleine par syllabe, grave puis haute. C'est le corps du
## hoquet, que les dents seules, brèves et pointues, ne portent pas au loin.
static func _hoot(out: PackedFloat32Array, syllables: Array, body: Body) -> void:
	var gain := _peak(out) * 0.36
	var base := clampf(340.0 * pow(body.mass_kg / 40.0, -0.25) * body.tune, 150.0, 900.0)
	for syllable: Dictionary in syllables:
		var first := int(float(syllable.at) * RATE)
		var count := mini(int(float(syllable.length) * RATE), out.size() - first)
		var phase := 0.0
		for k in count:
			var x := float(k) / count
			phase += TAU * base * Gestures.sample(syllable.pitch, x) / RATE
			var v := sin(phase) + 0.5 * sin(2.0 * phase) + 0.3 * sin(3.0 * phase)
			out[first + k] += v * gain * float(syllable.level) * Gestures.sample(syllable.amp, x)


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


## Bruit de chair frappée : une bouffée de souffle colorée autour de `hz`.
static func _thump(
	out: PackedFloat32Array,
	at: float,
	hz: float,
	decay: float,
	gain: float,
	now: RandomNumberGenerator
) -> void:
	var first := int(at * RATE)
	var f := 2.0 * sin(PI * minf(hz / RATE, 0.16))
	var low := 0.0
	var mid := 0.0
	for k in mini(int(decay * 6.0 * RATE), out.size() - first):
		low += f * mid
		mid += f * (now.randf_range(-1.0, 1.0) - low - 0.5 * mid)
		out[first + k] += mid * gain * exp(-k / (decay * RATE)) * minf(1.0, k / 40.0)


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


## Sifflement soufflé : le souffle part avant la note, qui monte en tremblant d'un quart de ton à
## peine, décroche une fois, reprend plus haut et s'éteint dans l'air.
## L'accident de la voix d'aplomb : la note saute d'une quinte un court instant.
static func _whistle(
	out: PackedFloat32Array, body: Body, now: RandomNumberGenerator, jump: bool
) -> void:
	var gain := _peak(out) * 0.8
	var low := clampf(2100.0 * pow(body.mass_kg, -0.15) * body.tune, 600.0, 2400.0)
	var count := mini(int(1.25 * RATE), out.size())
	var crack := now.randf_range(0.5, 0.62)
	var phase := 0.0
	var cents := 0.0
	var cents_to := 0.0
	var flutter := 1.0
	var air_low := 0.0
	var air_mid := 0.0
	var hz := low
	var rough := 0.0
	var rasp := 0.0
	var dark_a := 0.0
	var dark_b := 0.0
	for n in count:
		var x := float(n) / count
		if n % 480 == 0:
			cents_to = now.randf_range(-48.0, 48.0)
			flutter = now.randf_range(0.6, 1.0)
		if n % 32 == 0:
			cents = lerpf(cents, cents_to, 0.16)
			var rise := x / crack * 0.55 if x < crack else 0.68 + 0.32 * (x - crack) / (1.0 - crack)
			hz = low * pow(2.3, rise) * pow(2.0, (cents + now.randfn(0.0, 16.0)) / 1200.0)
			if jump and x > 0.74 and x < 0.83:
				hz *= 1.5
		phase += TAU * hz / RATE
		# Bruit autour de la note : le souffle que la note n'a pas pris.
		var f := 2.0 * sin(PI * minf(hz / RATE, 0.16))
		air_low += f * air_mid
		air_mid += f * (now.randf_range(-1.0, 1.0) - air_low - 0.3 * air_mid)
		# L'air qui passe fait trembler la force de la note, sans période.
		rough += 0.025 * (now.randf_range(-1.0, 1.0) - rough)
		rasp += 0.025 * (rough - rasp)
		# Décrochage : la note tombe presque, le souffle continue.
		var hole := 1.0 - 0.92 * exp(-pow((x - crack) / 0.028, 2.0))
		var voiced := smoothstep(0.04, 0.22, x) * hole * flutter
		var breath := 0.9 + 1.4 * exp(-x / 0.09)
		var note := (sin(phase) + 0.07 * sin(phase * 2.0)) * maxf(0.0, 1.0 + 9.0 * rasp)
		dark_a += 0.55 * (air_mid - dark_a)
		dark_b += 0.55 * (dark_a - dark_b)
		var v := note * voiced * 0.6 + dark_b * breath * 0.5
		# La force monte avec la note puis coupe court.
		var swell := 0.15 + 0.85 * x * x * sqrt(x)
		out[n] += v * gain * swell * minf(1.0, x / 0.02) * minf(1.0, (1.0 - x) / 0.07)


## Trois coups sourds et espacés dans la gorge avant la voix.
static func _knocks(out: PackedFloat32Array, body: Body, now: RandomNumberGenerator) -> void:
	var gain := _peak(out) * 0.8
	var throat := PackedFloat32Array()
	throat.resize(out.size())
	var hz := clampf(1.4 * Body.SOUND_SPEED / (4.0 * body.tract_length()), 180.0, 520.0)
	var at := 0.015
	for i in 3:
		var low := hz * (1.0 - 0.07 * i)
		_strike(throat, at, low, 0.085, gain * 0.75, now)
		_strike(throat, at, low * 2.32, 0.035, gain * 0.3, now)
		_thump(throat, at, low * 1.5, 0.075, gain * 1.1, now)
		at += 0.52 * now.randf_range(0.92, 1.08)
	# Un coup de gorge est mat : rien ne claque au-dessus de 2,5 kHz.
	_cut(throat, 2500.0, false)
	for n in out.size():
		out[n] += throat[n]


## Cordes vocales ou syrinx : impulsions à fermeture brusque, réglées cycle par cycle.
static func _phonate(
	out: PackedFloat32Array,
	first: int,
	count: int,
	syllable: Dictionary,
	body: Body,
	gesture: Dictionary,
	source: int,
	now: RandomNumberGenerator
) -> void:
	var syrinx := source == Body.Source.SYRINX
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
			amp = Gestures.sample(syllable.amp, x) * float(syllable.level)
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
	if body.carrier_top > 0.0:
		carrier = minf(carrier, body.carrier_top)
	var teeth := carrier * 0.21
	var strokes := maxi(1, int(float(count) / RATE / 0.13))
	var stroke := float(count) / strokes
	var excite := PackedFloat32Array()
	excite.resize(count)
	# Deux dérives lentes et irrégulières, un point tous les 1024 échantillons.
	var bend := PackedFloat32Array()
	var pace := PackedFloat32Array()
	var b := 1.0
	var p := 1.0
	for i in count / 1024 + 2:
		b = clampf(lerpf(b, 1.0, 0.2) + now.randfn(0.0, 0.05), 0.86, 1.14)
		p = clampf(lerpf(p, 1.0, 0.2) + now.randfn(0.0, 0.1), 0.72, 1.3)
		bend.append(b)
		pace.append(p)
	var at := 0.0
	while at < count:
		var x := at / count
		var inside := fmod(at, stroke) / stroke
		# Aller de l'archet fort, retour court et faible, petit silence.
		var bow := sin(PI * inside / 0.66) if inside < 0.66 else 0.0
		if inside > 0.74 and inside < 0.96:
			bow = 0.35
		var hit := bow * Gestures.sample(syllable.amp, x) * float(syllable.level)
		var i := int(at)
		for k in mini(12, count - i):
			excite[i + k] += (
				hit * now.randf_range(-1.0, 1.0) * exp(-k / 3.0) * now.randf_range(0.8, 1.1)
			)
		var rate := teeth * Gestures.sample(syllable.pitch, x) * (0.6 + 0.6 * bow) * pace[i / 1024]
		at += RATE / rate * (1.0 + now.randfn(0.0, 0.06 + 0.12 * body.roughness))
		# Le grattoir accroche : un micro-arrêt.
		if now.randf() < 0.012:
			at += RATE * now.randf_range(0.012, 0.035)
	var rough: float = gesture.rough
	for mode: Array in [
		[1.0, 0.009, 1.0], [2.31, 0.004, 0.6], [3.87, 0.0022, 0.45], [0.47, 0.012, 0.4]
	]:
		var hz := minf(carrier * float(mode[0]) * (1.0 + 0.12 * rough), RATE * 0.45)
		var r := exp(-1.0 / (float(mode[1]) * RATE))
		var c1 := 2.0 * r * cos(TAU * hz / RATE)
		var c2 := -r * r
		var gain := float(mode[2]) * (1.0 - r) * 4.0
		var y1 := 0.0
		var y2 := 0.0
		for n in count:
			if n % 64 == 0:
				var k := n / 1024
				var drift := lerpf(bend[k], bend[k + 1], (n % 1024) / 1024.0)
				c1 = 2.0 * r * cos(TAU * minf(hz * drift, RATE * 0.45) / RATE)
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
		var hit := (0.35 + 0.65 * Gestures.sample(syllable.amp, x)) * float(syllable.level)
		hit *= now.randf_range(0.5, 1.0) * 5.0
		var i := first + int(at)
		var width := 0.0004 * RATE * now.randf_range(0.6, 1.8)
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
	source: PackedFloat32Array,
	openness: PackedFloat32Array,
	body: Body,
	kind: int,
	shift: float,
	who: RandomNumberGenerator
) -> PackedFloat32Array:
	var frames := source.size()
	var out := PackedFloat32Array()
	out.resize(frames)
	var quarter := Body.SOUND_SPEED / (4.0 * body.tract_length())
	var stridulates := kind == Body.Source.STRIDULATION
	# La peur raccourcit la gorge, la fatigue et le froid la relâchent ou la referment.
	shift *= (1.0 + 0.09 * body.fear) * (1.0 - 0.07 * body.fatigue) * (1.0 - 0.04 * body.cold)
	shift *= 1.0 + 0.04 * body.hunger
	var direct := 1.0 if stridulates else 0.04
	for n in frames:
		out[n] = source[n] * direct
	if stridulates:
		return out
	var formants := 0
	for i in MAX_FORMANTS:
		var spread := who.randf_range(0.86, 1.15) * body.formant_scale
		var centre := quarter * (2 * i + 1) * spread * shift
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
			else:
				hz *= lerpf(0.9, 1.08, open)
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
		var r := exp(-1.0 / (float(mode[1]) * RATE))
		var c1 := 2.0 * r * cos(TAU * hz * float(mode[0]) / RATE)
		var c2 := -r * r
		var gain := float(mode[2]) * (1.0 - r) * 3.0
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
