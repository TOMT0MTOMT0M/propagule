extends RefCounted
## La synthèse des voix d'un troupeau : un appel (`render_call`) ou une réponse (`render_reply`)
## en échantillons, amenés à leur volume. Sans état, tourne dans un fil. Qui parle et quand :
## `herd_voices.gd`.

const Body := preload("res://audio/voice/voice_body.gd")
const Synth := preload("res://audio/voice/voice_synth.gd")
const Form := preload("res://audio/voice/herd_form.gd")
const Reply := preload("res://audio/voice/gestures_reply.gd")

const CONTACT := "contact"
const ALERT := "alert"
const FLIGHT := "flight"
const THREAT := "threat"

## Volume visé de chaque appel (LUFS, blocs de 400 ms les plus forts), le même pour toutes les
## espèces : une grosse bête ne s'entend pas moins qu'une petite. Et la crête jamais dépassée.
const LOUD_LUFS := {CONTACT: -24.0, ALERT: -19.0, FLIGHT: -20.0, THREAT: -18.0}
const CREST_DB := -6.6
## Part d'énergie visée entre 120 et 800 Hz, là où une petite enceinte rend le corps d'une voix.
const BODY_BAND := Vector2(120.0, 800.0)
const BODY_SHARE := 0.6
## Fondamentale la plus haute (Hz), et coupure des aigus (Hz, 24 dB par octave).
const CEILING_HZ := {CONTACT: 750.0, ALERT: 1150.0, FLIGHT: 1150.0, THREAT: 330.0}
const TOP_HZ := {CONTACT: 2800.0, ALERT: 3200.0, FLIGHT: 3000.0, THREAT: 2600.0}
## Au-dessus de ce coude (Hz), la hauteur d'un petit corps se tasse au lieu de monter : les petites
## bêtes restent plus aiguës que les grosses sans devenir stridentes.
const KNEE_HZ := 420.0
const KNEE_POWER := 0.45
const CARRIER_TOP_HZ := 1500.0
## Relève des harmoniques avant la coupure : sans elle, un appel au calme n'est presque qu'une
## raie grave, proche d'un bourdon.
const LIFT := {CONTACT: 0.91, ALERT: 0.8, FLIGHT: 0.8, THREAT: 0.85}
## Fondu d'entrée (s), au moins ; une voix grave, faite d'impulsions espacées, en demande trois.
const FADE_IN_S := 0.042
const FADE_IN_MOST_S := 0.07
const FADE_OUT_S := 0.025


## Un appel prêt à jouer. Mêmes corps, forme, appel et numéro : mêmes échantillons.
static func render_call(
	body: Body, form: Dictionary, kind: String, index: int
) -> PackedFloat32Array:
	var voice: Body = body.copy()
	voice.ceiling_hz = CEILING_HZ[kind]
	voice.carrier_top = CARRIER_TOP_HZ
	voice.formant_scale *= Form.PLACES[form["place"]]
	voice.figure = Form.figure(form, kind, voice.mass_kg)
	_hold_register(voice)
	var out := Synth.render(voice, "herd_" + kind, index)
	_lift(out, LIFT[kind])
	_fill_body(out)
	Synth._cut(out, TOP_HZ[kind], false)
	out = _trim(out)
	_level(out, LOUD_LUFS[kind])
	# Les fondus après le volume : l'arrondi des crêtes raidirait l'attaque.
	_fade(out, clampf(3.0 / voice.base_pitch(), FADE_IN_S, FADE_IN_MOST_S))
	return out


static func _hold_register(voice: Body) -> void:
	# La seconde membrane d'une syrinx sonne au-dessus de la première.
	if voice.source == Body.Source.SYRINX:
		voice.ceiling_hz /= 1.4
	var base := voice.base_pitch()
	if base > KNEE_HZ:
		voice.tune *= KNEE_HZ * pow(base / KNEE_HZ, KNEE_POWER) / base


static func _lift(out: PackedFloat32Array, share: float) -> void:
	var before := 0.0
	for n in out.size():
		var x := out[n]
		out[n] = x - share * before
		before = x


## Une réponse prête à jouer. Mêmes corps, forme, tempérament, appel et numéro : mêmes échantillons.
static func render_reply(
	body: Body, form: Dictionary, temperament: int, kind: String, index: int
) -> PackedFloat32Array:
	var voice: Body = body.copy()
	var out: PackedFloat32Array
	var own := hash("%s|%s|%d" % [kind, body.key(), index])
	if kind == Reply.HUFF:
		# Souffler ne demande que des poumons : ni voix, ni râpe, ni clics.
		out = Reply.breath(form, voice.mass_kg, temperament, index, own, Synth.RATE)
	else:
		voice.ceiling_hz = Reply.CEILING_HZ[kind]
		voice.carrier_top = CARRIER_TOP_HZ
		voice.formant_scale *= Form.PLACES[form["place"]]
		voice.figure = Reply.figure(form, kind, voice.mass_kg, temperament, index)
		if kind == Reply.CHARGE:
			voice.tempo = 1.0
		_hold_register(voice)
		out = Synth.render(voice, "herd_" + kind, index)
		_lift(out, Reply.LIFT)
	_fill_body(out)
	if kind == Reply.DEATH:
		Reply.expire(out, form, voice.mass_kg, own, Synth.RATE)
	elif kind != Reply.HUFF:
		Reply.enrich(out, Synth.RATE)
		Synth._cut(out, Reply.FLOOR_HZ, true)
	Synth._cut(out, Reply.TOP_HZ[kind], false)
	if kind == Reply.HURT:
		_brighten(out)
	out = _trim(out)
	if kind == Reply.CHARGE:
		out = Reply.climb(out, Synth.RATE)
	_level(out, Reply.LUFS[kind])
	var rise := Reply.HURT_RISE_S
	if kind != Reply.HURT:
		rise = clampf(3.0 / voice.base_pitch(), FADE_IN_S, FADE_IN_MOST_S)
	_fade(out, rise)
	return out


## Un cri de douleur garde son corps, et prend de l'éclat au-dessus (cloche à deux pôles).
static func _brighten(out: PackedFloat32Array) -> void:
	var above := out.duplicate()
	Synth._cut(above, 1000.0, true)
	var share := clampf(pow(Synth._rms(above) / maxf(Synth._rms(out), 1e-9), 2.0), 0.01, 0.99)
	var wanted := Reply.BRIGHT_SHARE / (1.0 - Reply.BRIGHT_SHARE)
	var gain := 10.0 * log(wanted * (1.0 - share) / share) / log(10.0)
	var amp := db_to_linear(0.5 * clampf(gain, 0.0, Reply.BRIGHT_MOST_DB))
	var w := TAU * Reply.BRIGHT_HZ / Synth.RATE
	var alpha := sin(w) / (2.0 * Reply.BRIGHT_Q)
	var a0 := 1.0 + alpha / amp
	var b0 := (1.0 + alpha * amp) / a0
	var turn := -2.0 * cos(w) / a0
	var b2 := (1.0 - alpha * amp) / a0
	var a2 := (1.0 - alpha / amp) / a0
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	for n in out.size():
		var x := out[n]
		var y := b0 * x + turn * (x1 - y1) + b2 * x2 - a2 * y2
		x2 = x1
		x1 = x
		y2 = y1
		y1 = y
		out[n] = y


## Remonte la bande du corps quand la voix n'y met pas assez : harmoniques tirées de la voix
## elle-même (la fondamentale reste grave), puis la bande renforcée.
static func _fill_body(out: PackedFloat32Array) -> void:
	for attempt in 2:
		var band := out.duplicate()
		Synth._cut(band, BODY_BAND.x * 1.15, true)
		Synth._cut(band, BODY_BAND.y * 0.85, false)
		var inside := pow(Synth._rms(band), 2.0)
		var whole := pow(Synth._rms(out), 2.0)
		var share := inside / maxf(whole, 1e-12)
		if share >= BODY_SHARE:
			return
		if share < 0.2 and attempt == 0:
			var peak := Synth._peak(out)
			var rich := out.duplicate()
			for n in rich.size():
				var x := rich[n] / peak
				rich[n] = tanh(6.0 * x) * 0.5 + absf(x)
			Synth._cut(rich, BODY_BAND.x * 1.15, true)
			Synth._cut(rich, BODY_BAND.y * 0.85, false)
			var add := sqrt(whole) / maxf(Synth._rms(rich), 1e-9)
			for n in out.size():
				out[n] += rich[n] * add
			continue
		var rest := maxf(whole - inside, 1e-12)
		var boost := sqrt(BODY_SHARE / (1.0 - BODY_SHARE) * rest / maxf(inside, 1e-12)) - 1.0
		for n in out.size():
			out[n] += band[n] * clampf(boost, 0.0, 8.0)
		return


## Coupe le blanc de tête, pour que le fondu d'entrée tombe sur le son.
static func _trim(samples: PackedFloat32Array) -> PackedFloat32Array:
	var loud := Synth._peak(samples)
	var first := 0
	while first < samples.size() - 1 and absf(samples[first]) < 0.02 * loud:
		first += 1
	return samples.slice(maxi(first - 1, 0))


static func _fade(out: PackedFloat32Array, seconds: float) -> void:
	var rise := int(seconds * Synth.RATE)
	var fall := int(FADE_OUT_S * Synth.RATE)
	var end := out.size() - 1
	for n in out.size():
		var edge := minf(1.0, float(n) / rise) * minf(1.0, float(end - n) / fall)
		out[n] *= edge * edge * (3.0 - 2.0 * edge)


## Amène au volume voulu ; ce qui passerait la crête est arrondi.
static func _level(out: PackedFloat32Array, target: float) -> void:
	var crest := db_to_linear(CREST_DB)
	var gain := db_to_linear(target - loudness(out))
	for n in out.size():
		out[n] = crest * tanh(out[n] * gain / crest)


## Volume BS.1770 sans porte du bloc de 400 ms le plus fort, filtres recalculés à 32 kHz.
static func loudness(samples: PackedFloat32Array) -> float:
	var y := samples.duplicate()
	_weigh_shelf(y)
	Synth._cut(y, 38.0, true)
	var size := int(0.4 * Synth.RATE)
	var sums := PackedFloat64Array([0.0])
	for v in y:
		sums.append(sums[-1] + v * v)
	var top := 0.0
	var at := 0
	while true:
		var stop := mini(at + size, y.size())
		top = maxf(top, (sums[stop] - sums[at]) / size)
		if stop >= y.size():
			break
		at += size / 4
	return -0.691 + 10.0 * log(top + 1e-12) / log(10.0)


## Plateau aigu de +4 dB au-dessus de 1,7 kHz (la tête de l'auditeur).
static func _weigh_shelf(y: PackedFloat32Array) -> void:
	var amp := pow(10.0, 4.0 / 40.0)
	var w := TAU * 1681.0 / Synth.RATE
	var alpha := sin(w) / sqrt(2.0)
	var root := 2.0 * sqrt(amp) * alpha
	var a0 := (amp + 1.0) - (amp - 1.0) * cos(w) + root
	var b0 := amp * ((amp + 1.0) + (amp - 1.0) * cos(w) + root) / a0
	var b1 := -2.0 * amp * ((amp - 1.0) + (amp + 1.0) * cos(w)) / a0
	var b2 := amp * ((amp + 1.0) + (amp - 1.0) * cos(w) - root) / a0
	var a1 := 2.0 * ((amp - 1.0) - (amp + 1.0) * cos(w)) / a0
	var a2 := ((amp + 1.0) - (amp - 1.0) * cos(w) - root) / a0
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	for n in y.size():
		var x := y[n]
		var v := b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
		x2 = x1
		x1 = x
		y2 = y1
		y1 = v
		y[n] = v
