extends RefCounted
## Les instruments : une note rendue d'avance, avec la petite pièce où elle sonne. Modèles
## physiques simples (corde pincée, corde frottée à guide d'onde, lames, bol, peau, goutte,
## souffle). Tout est calculé ; aucun échantillon enregistré.

const Motif := preload("res://audio/music/motif.gd")

const RATE := 32000
## Niveau de la fenêtre de 300 ms la plus forte d'une note seule (efficace).
const LOUD := 0.16
const PEAK := 0.7
## Place de chaque instrument, de -1 (gauche) à 1.
const PAN := {
	"harp": -0.25, "wood": 0.35, "glass": 0.45, "water": -0.1, "skin": 0.0, "bow": -0.35,
	"bow2": -0.35, "flute": 0.25,
}
## Instruments tenus : deux longueurs de note.
const HELD: Array[String] = ["bow", "bow2", "flute"]
const SHORT_HELD := 3.0
const LONG_HELD := 6.5
## Temps au-delà duquel une note tenue prend la version longue.
const LONG_BEATS := 4.0
## Notes d'archet qui reviennent le plus vite dans une même scène (`Score.RETURNING`) : elles
## ont un second coup d'archet, `bow2`, que l'horloge joue une fois sur deux.
const SECOND_STROKES: Array[String] = [
	"bow_50", "bow_52", "bow_57", "bow_62", "bow_64", "bow_69", "bow_71"
]
## Début muet d'une note d'archet, ôté (secondes).
const BOW_LEAD := 0.1
## Aide à l'attaque de l'archet : durée et gain au plus. Sous 130 Hz, une grosse corde garde une
## montée douce.
const HELP_SECONDS := 1.6
const HELP_MAX := 2.8
const LOW_STRING_HZ := 130.0
## Signatures des récompenses : moins de deux secondes, toutes tirées du motif.
## [instrument, secondes, demi-tons depuis le ré 4, niveau (dB)]
const SIGNATURES := {
	# Organite pris : le grand saut du motif, mi vers si, dans le verre.
	"sig_organelle": [["water", 0.0, 2, -4.0], ["glass", 0.14, 9, -3.0], ["glass", 0.14, 21, -12.0]],
	# Division : un ré, qui devient deux.
	"sig_division":
	[["water", 0.0, 0, -2.0], ["harp", 0.3, 0, -4.0], ["water", 0.3, 2, -5.0], ["water", 0.42, 9, -10.0]],
	# Dépôt de Strate : les quatre notes frappées vite, au bois, une octave plus haut.
	"sig_deposit":
	[["wood", 0.0, 12, -3.0], ["wood", 0.21, 14, -5.0], ["wood", 0.28, 21, -2.0], ["wood", 0.56, 19, -3.0],
	["glass", 0.56, 19, -16.0]],
	# Nuit passée : le saut, puis la résolution au ré aigu.
	"sig_night":
	[["harp", 0.0, 9, -2.0], ["harp", 0.18, 7, -4.0], ["harp", 0.42, 12, -1.0], ["harp", 0.42, -12, -8.0],
	["glass", 0.42, 24, -15.0]],
}
const SIGNATURE_SECONDS := 1.9


static func name_of(inst: String, midi: int, beats: float) -> String:
	var long := "_l" if inst in HELD and beats > LONG_BEATS else ""
	return "%s_%d%s" % [inst, midi, long]


static func second_stroke(name: String) -> String:
	return name.replace("bow_", "bow2_")


static func render(name: String) -> AudioStreamWAV:
	if SIGNATURES.has(name):
		return to_wav(_signature(name))
	var parts := name.split("_")
	return to_wav(note(parts[0], int(parts[1]), parts.size() > 2))


## Stéréo entrelacée.
static func note(inst: String, midi: int, long: bool) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s %d %s" % [inst, midi, long])
	var hz := Motif.hz(midi)
	var dry: PackedFloat32Array
	var wet := 0.16
	match inst:
		"harp":
			dry = _string(hz, rng)
		"bow":
			dry = _spoken_bow(hz, LONG_HELD if long else SHORT_HELD, rng, 5.1)
			wet = 0.2
		"bow2":
			dry = _spoken_bow(hz, LONG_HELD if long else SHORT_HELD, rng, 5.6)
			wet = 0.2
		"flute":
			dry = _flute(hz, LONG_HELD if long else SHORT_HELD, rng)
			wet = 0.24
		"wood":
			dry = _wood(hz, rng)
			wet = 0.13
		"glass":
			dry = _glass(hz, rng)
			wet = 0.3
		"water":
			dry = _water(hz, rng)
			wet = 0.3
		"skin":
			dry = _skin(hz, rng)
			wet = 0.14
	_level(dry)
	return _room(dry, PAN[inst], wet)


# --- Corde pincée ---


## Karplus et Strong : un doigt de bruit feutré dans une boucle accordée, puis une caisse.
static func _string(hz: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var seconds := clampf(3.4 * pow(220.0 / hz, 0.3), 1.6, 4.2)
	var out := PackedFloat32Array()
	out.resize(int(seconds * RATE))
	# La boucle : ligne à retard, moyenne (un demi-échantillon de retard), passe-tout d'accord.
	var period := RATE / hz - 0.5
	var size := int(period - 0.2)
	var frac := period - size
	var tune := (1.0 - frac) / (1.0 + frac)
	var line := PackedFloat32Array()
	line.resize(size)
	var soft := 0.0
	var softer := 0.0
	var pluck := int(size * 0.22)
	var burst := PackedFloat32Array()
	burst.resize(size)
	for i in size:
		soft += 0.4 * (rng.randf_range(-1.0, 1.0) - soft)
		softer += 0.5 * (soft - softer)
		burst[i] = softer
	# Le point de pincement : il creuse un peigne dans le timbre.
	for i in size:
		line[i] = burst[i] - burst[(i + size - pluck) % size]
	var keep := pow(0.001, 1.0 / (hz * seconds * 1.05))
	var at := 0
	var last := 0.0
	var ap_in := 0.0
	var ap_out := 0.0
	for n in out.size():
		var here := line[at]
		var mean := (here + last) * 0.5 * keep
		last = here
		var tuned := tune * mean + ap_in - tune * ap_out
		ap_in = mean
		ap_out = tuned
		line[at] = tuned
		at = (at + 1) % size
		out[n] = here
	_body(out, [[196.0, 90.0, 0.5], [415.0, 140.0, 0.3]])
	# La pulpe du doigt, pas l'ongle.
	_dull(out, 4200.0)
	_edges(out, 0.002, 0.25)
	return out


# --- Corde frottée ---


## L'archet comme on le joue : le premier dixième de seconde, où la corde ne parle pas encore, est
## ôté, et le début est aidé jusqu'à ce que la note tienne. Laissée seule, une corde atteint la
## moitié de sa force entre 140 et 330 ms selon la note, et le motif boite.
static func _spoken_bow(
	hz: float, seconds: float, rng: RandomNumberGenerator, vibrato_hz: float
) -> PackedFloat32Array:
	var out := _bow(hz, seconds + BOW_LEAD, rng, vibrato_hz)
	for attempt in 4:
		if _on_its_note(out, hz):
			break
		out = _bow(hz, seconds + BOW_LEAD, rng, vibrato_hz)
	out = out.slice(int(BOW_LEAD * RATE))
	_help_speak(out, 0.35 if hz < LOW_STRING_HZ else 0.17)
	_edges(out, 0.02, 0.0)
	return out


## Une corde frottée peut sauter sur son troisième rang et y rester : on entend alors la quinte de
## l'octave (ré 3 sonne la 4). Vrai si l'un des deux premiers rangs porte la note, au milieu.
static func _on_its_note(out: PackedFloat32Array, hz: float) -> bool:
	var ranks: Array[float] = []
	var from := out.size() / 2
	for rank in range(1, 4):
		var step := TAU * hz * rank / RATE
		var re := 0.0
		var im := 0.0
		for n in int(0.25 * RATE):
			re += out[from + n] * cos(step * n)
			im += out[from + n] * sin(step * n)
		ranks.append(sqrt(re * re + im * im))
	return maxf(ranks[0], ranks[1]) > ranks[2] * 0.3


## Relève ce qui manque sous une montée de `rise` secondes, de 9 dB au plus. N'abaisse jamais rien,
## et ne touche plus à la note après `HELP_SECONDS`.
static func _help_speak(out: PackedFloat32Array, rise: float) -> void:
	var hop := RATE / 100
	var levels := PackedFloat32Array()
	for block in out.size() / hop:
		var sum := 0.0
		var from := maxi((block - 2) * hop, 0)
		var to := mini((block + 2) * hop, out.size())
		for n in range(from, to):
			sum += out[n] * out[n]
		levels.append(sqrt(sum / (to - from)))
	var steady := levels.slice(90, levels.size() - 90)
	steady.sort()
	var held := steady[steady.size() / 2] * 0.9
	var raw := PackedFloat32Array()
	for block in int(HELP_SECONDS * 100.0) + 1:
		var wanted := held * pow(minf(block / (rise * 100.0), 1.0), 1.5)
		var help := clampf(wanted / maxf(levels[block], 0.000001), 1.0, HELP_MAX)
		var leave := 1.0 - smoothstep(HELP_SECONDS - 0.3, HELP_SECONDS - 0.05, block / 100.0)
		raw.append(lerpf(1.0, help, leave))
	var gains := PackedFloat32Array()
	for block in raw.size():
		var sum := 0.0
		for near in range(-2, 3):
			sum += raw[clampi(block + near, 0, raw.size() - 1)]
		gains.append(sum / 5.0)
	for n in (gains.size() - 1) * hop:
		var block := n / hop
		out[n] *= lerpf(gains[block], gains[block + 1], float(n % hop) / hop)


## Archet à guide d'onde : deux bouts de corde, la friction qui accroche et lâche, la caisse.
static func _bow(
	hz: float, seconds: float, rng: RandomNumberGenerator, vibrato_hz := 5.1
) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(seconds * RATE))
	var total := RATE / hz
	var bridge := PackedFloat32Array()
	var neck := PackedFloat32Array()
	bridge.resize(2048)
	neck.resize(2048)
	var beta := 0.127
	var pole := 0.55
	var lowpass := 0.0
	var head := 0
	var vibrato := 0.0
	var wobble := 0.0
	var wobble_to := 0.0
	var bridge_len := 0.0
	var neck_len := 0.0
	var speed := 0.0
	var release := seconds - 0.7
	for n in out.size():
		var t := float(n) / RATE
		if n % 32 == 0:
			if n % 2560 == 0:
				wobble_to = rng.randf_range(-1.0, 1.0)
			wobble = lerpf(wobble, wobble_to, 0.08)
			# Le vibrato n'arrive qu'une fois la note posée, et il n'est pas régulier.
			vibrato = 0.0045 * smoothstep(0.35, 1.3, t) * sin(TAU * vibrato_hz * t + wobble * 1.5)
			var length := total * (1.0 - vibrato) - BOW_OFFSET
			bridge_len = length * beta
			neck_len = length - bridge_len
			var arc := smoothstep(0.0, 0.28, t) * (1.0 - smoothstep(release, seconds - 0.15, t))
			speed = (0.11 + 0.012 * wobble) * arc
		var from_bridge := _read(bridge, head, bridge_len)
		var from_neck := _read(neck, head, neck_len)
		lowpass = (1.0 - pole) * from_bridge + pole * lowpass
		var at_bridge := -0.95 * lowpass
		var at_nut := -from_neck
		var slip := speed - (at_bridge + at_nut) + rng.randf_range(-0.004, 0.004) * speed * 8.0
		var grip := minf(pow(absf(slip * 3.0) + 0.75, -4.0), 1.0)
		var push := slip * grip
		neck[head] = at_bridge + push
		bridge[head] = at_nut + push
		head = (head + 1) & 2047
		out[n] = from_bridge
	_body(out, [[280.0, 80.0, 1.4], [455.0, 110.0, 1.0], [700.0, 200.0, 0.5], [2600.0, 900.0, 0.35]])
	_dull(out, 3600.0)
	_edges(out, 0.01, 0.2)
	return out


## Retard que la boucle ajoute elle-même (filtre du chevalet), en échantillons.
const BOW_OFFSET := 1.1


static func _read(line: PackedFloat32Array, head: int, delay: float) -> float:
	var whole := int(delay)
	var frac := delay - whole
	return lerpf(line[(head - whole) & 2047], line[(head - whole - 1) & 2047], frac)


# --- Souffle ---


## Un tuyau : la note et ses deux premiers rangs, portés par de l'air qu'on entend.
static func _flute(hz: float, seconds: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var frames := int(seconds * RATE)
	var out := PackedFloat32Array()
	var air := PackedFloat32Array()
	out.resize(frames)
	air.resize(frames)
	var phase := 0.0
	var amp := 0.0
	var pitch := 1.0
	var wobble := 0.0
	var wobble_to := 0.0
	var release := seconds - 0.8
	for n in frames:
		var t := float(n) / RATE
		if n % 32 == 0:
			if n % 3200 == 0:
				wobble_to = rng.randf_range(-1.0, 1.0)
			wobble = lerpf(wobble, wobble_to, 0.06)
			amp = smoothstep(0.0, 0.22, t) * (1.0 - smoothstep(release, seconds - 0.05, t))
			amp *= 1.0 + 0.12 * wobble + 0.05 * smoothstep(0.6, 1.5, t) * sin(TAU * 4.6 * t)
			# La note se cale en entrant : un peu basse à l'attaque.
			pitch = 1.0 - 0.012 * exp(-t / 0.09) + 0.0018 * wobble
		phase += TAU * hz * pitch / RATE
		var tone := sin(phase) + 0.16 * sin(2.0 * phase + 0.6) + 0.07 * sin(3.0 * phase)
		out[n] = tone * amp
		air[n] = rng.randf_range(-1.0, 1.0) * amp
	var breath := air.duplicate()
	_body(air, [[hz, hz * 0.03, 1.0], [hz * 2.0, hz * 0.06, 0.6], [hz * 3.0, hz * 0.12, 0.3]], 0.0)
	_dull(breath, 5000.0)
	# Le souffle d'attaque, plus fort au premier instant.
	for n in frames:
		var chiff := 1.0 + 3.0 * exp(-float(n) / (0.07 * RATE))
		out[n] += air[n] * 2.2 + breath[n] * 0.022 * chiff
	return out


# --- Frappés ---


## Lame de bois accordée : modes d'une barre creusée, et le coup du maillet.
static func _wood(hz: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(1.8 * RATE))
	_mode(out, hz, 0.34, 1.0)
	_mode(out, hz * 3.93, 0.06, 0.32)
	_mode(out, hz * 9.24, 0.018, 0.1)
	_knock(out, rng, 0.004, 0.22, 2600.0)
	_edges(out, 0.001, 0.2)
	return out


## Bol de verre : modes inharmoniques dont les deux premiers battent lentement.
static func _glass(hz: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(3.2 * RATE))
	_mode(out, hz, 0.9, 0.8)
	_mode(out, hz * 1.0021, 0.8, 0.45)
	_mode(out, hz * 2.32, 0.38, 0.28)
	_mode(out, hz * 4.25, 0.14, 0.12)
	_knock(out, rng, 0.0015, 0.08, 7000.0)
	_edges(out, 0.003, 0.6)
	return out


## Peau tendue : modes de membrane, la hauteur retombe après le coup.
static func _skin(hz: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(1.0 * RATE))
	for mode: Array in [[1.0, 0.2, 1.0], [1.59, 0.1, 0.5], [2.14, 0.07, 0.3], [2.65, 0.05, 0.18]]:
		_mode(out, hz * float(mode[0]), mode[1], mode[2], 0.1)
	_knock(out, rng, 0.012, 0.35, 900.0)
	_edges(out, 0.001, 0.15)
	return out


## Une goutte accordée : la bulle monte jusqu'à la note puis s'y tient en s'éteignant.
static func _water(hz: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(1.8 * RATE))
	var phase := 0.0
	for n in out.size():
		var t := float(n) / RATE
		var glide := 1.0 - 0.28 * exp(-t / 0.018)
		phase += TAU * hz * glide / RATE
		var env := (1.0 - exp(-t / 0.004)) * exp(-t / 0.34)
		out[n] = (sin(phase) + 0.12 * sin(2.0 * phase) * exp(-t / 0.08)) * env
	# La gouttelette qui retombe.
	var late := int(rng.randf_range(0.09, 0.13) * RATE)
	phase = 0.0
	for n in int(0.2 * RATE):
		var t := float(n) / RATE
		phase += TAU * hz * 2.0 * (1.0 + 0.6 * t / 0.2) / RATE
		out[late + n] += sin(phase) * 0.12 * (1.0 - exp(-t / 0.002)) * exp(-t / 0.03)
	_knock(out, rng, 0.002, 0.06, 4000.0)
	_edges(out, 0.001, 0.2)
	return out


# --- Outils ---


static func _mode(
	out: PackedFloat32Array, hz: float, decay: float, amp: float, drop := 0.0
) -> void:
	if hz > RATE * 0.45:
		return
	var phase := 0.0
	var env := amp
	var fall := exp(-1.0 / (decay * RATE))
	var bend := drop
	var relax := exp(-1.0 / (0.03 * RATE))
	for n in out.size():
		out[n] += sin(phase) * env
		phase += TAU * hz * (1.0 + bend) / RATE
		env *= fall
		bend *= relax


## Bref bruit d'impact.
static func _knock(
	out: PackedFloat32Array,
	rng: RandomNumberGenerator,
	decay: float,
	amp: float,
	cutoff: float
) -> void:
	var a := 1.0 - exp(-TAU * cutoff / RATE)
	var low := 0.0
	for n in mini(int(decay * 7.0 * RATE), out.size()):
		low += a * (rng.randf_range(-1.0, 1.0) - low)
		out[n] += low * amp * exp(-n / (decay * RATE))


## Résonances de caisse : passe-bande en parallèle, ajoutées au son direct (`dry`).
static func _body(out: PackedFloat32Array, modes: Array, dry := 1.0) -> void:
	var source := out.duplicate()
	for n in out.size():
		out[n] *= dry
	for mode: Array in modes:
		var w: float = TAU * minf(mode[0], RATE * 0.45) / RATE
		var alpha := sin(w) * float(mode[1]) / (2.0 * float(mode[0]))
		var b0 := alpha / (1.0 + alpha)
		var a1 := -2.0 * cos(w) / (1.0 + alpha)
		var a2 := (1.0 - alpha) / (1.0 + alpha)
		var gain: float = mode[2]
		var x1 := 0.0
		var x2 := 0.0
		var y1 := 0.0
		var y2 := 0.0
		for n in out.size():
			var x := source[n]
			var y := b0 * (x - x2) - a1 * y1 - a2 * y2
			x2 = x1
			x1 = x
			y2 = y1
			y1 = y
			out[n] += y * gain


static func _dull(out: PackedFloat32Array, cutoff: float) -> void:
	var a := 1.0 - exp(-TAU * cutoff / RATE)
	var low := 0.0
	var lower := 0.0
	for n in out.size():
		low += a * (out[n] - low)
		lower += a * (low - lower)
		out[n] = lower


## Fondus d'entrée et de sortie : aucun clic au bord d'une note.
static func _edges(out: PackedFloat32Array, rise: float, fall: float) -> void:
	var up := int(rise * RATE)
	var down := int(fall * RATE)
	for i in up:
		out[i] *= float(i) / up
	for i in down:
		out[out.size() - 1 - i] *= float(i) / down


## Toutes les notes au même volume ressenti, sans pointe au-dessus de PEAK.
static func _level(out: PackedFloat32Array) -> void:
	var window := int(0.3 * RATE)
	var loudest := 0.000001
	var sum := 0.0
	var peak := 0.000001
	for n in out.size():
		sum += out[n] * out[n]
		if n >= window:
			sum -= out[n - window] * out[n - window]
		loudest = maxf(loudest, sum / window)
		peak = maxf(peak, absf(out[n]))
	var gain := minf(LOUD / sqrt(loudest), PEAK / peak)
	for n in out.size():
		out[n] *= gain


## Une petite pièce aux parois inégales, différente à gauche et à droite.
static func _room(dry: PackedFloat32Array, pan: float, wet: float) -> PackedFloat32Array:
	var frames := dry.size() + int(0.9 * RATE)
	var out := PackedFloat32Array()
	out.resize(frames * 2)
	var angle := (pan + 1.0) * PI / 4.0
	var gains: Array[float] = [cos(angle) * 1.2, sin(angle) * 1.2]
	var combs := [[839, 1103, 1327, 1549], [883, 1063, 1381, 1493]]
	for side in 2:
		var mix := PackedFloat32Array()
		mix.resize(frames)
		for length: int in combs[side]:
			var line := PackedFloat32Array()
			line.resize(length)
			var at := 0
			var damp := 0.0
			for n in frames:
				var back := line[at]
				damp += 0.55 * (back - damp)
				line[at] = (dry[n] if n < dry.size() else 0.0) + damp * 0.76
				at = (at + 1) % length
				mix[n] += back * 0.25
		for length: int in [347 + side * 26, 113 + side * 14]:
			var line := PackedFloat32Array()
			line.resize(length)
			var at := 0
			for n in frames:
				var back := line[at]
				var x := mix[n] + back * 0.5
				line[at] = x
				mix[n] = back - x * 0.5
				at = (at + 1) % length
		var tail := int(0.3 * RATE)
		for n in frames:
			var v: float = mix[n] * wet
			if n < dry.size():
				v += dry[n] * gains[side]
			if frames - n <= tail:
				v *= float(frames - 1 - n) / tail
			out[n * 2 + side] = v
	return out


static func _signature(name: String) -> PackedFloat32Array:
	var frames := int(SIGNATURE_SECONDS * RATE)
	var out := PackedFloat32Array()
	out.resize(frames * 2)
	for part: Array in SIGNATURES[name]:
		var piece := note(part[0], Motif.TONIC + int(part[2]), false)
		var gain := db_to_linear(part[3])
		var first := int(float(part[1]) * RATE) * 2
		for i in mini(piece.size(), out.size() - first):
			out[first + i] += piece[i] * gain
	var tail := int(0.6 * RATE)
	for n in range(frames - tail, frames):
		var fade := float(frames - 1 - n) / tail
		out[n * 2] *= fade * fade
		out[n * 2 + 1] *= fade * fade
	return out


static func to_wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for n in samples.size():
		bytes.encode_s16(n * 2, int(clampf(samples[n], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = true
	wav.data = bytes
	return wav
