extends Node
## Ambiance et sons de la phase cellule. Le jeu pousse des valeurs et des événements ; ce nœud ne
## connaît aucune règle et ne rend aucune décision de jeu.
##
##   director.set_danger(0.7)          0 calme .. 1 menace au contact
##   director.set_player_size(0.3)     0 naissance .. 1 taille maximale de la phase
##   director.set_depth(0.5)           0 surface claire .. 1 obscurité
##   director.set_site(&"brine")       couleur d'eau du lieu de naissance (et sa profondeur)
##   director.set_effort(true, 0.0)    à chaque image : effort en cours, secondes d'attente
##   director.play_bite(2, 3)          sorte de nourriture (4 : proie), bouchées d'affilée
##   director.play_event("eat")        voir EVENTS ; "tier_up" et "death" sont mis en scène

signal bank_ready

const Bank := preload("res://audio/sound_bank.gd")
const Buses := preload("res://audio/sound_buses.gd")
const Voices := preload("res://audio/sound_voices.gd")

## variantes, bus, volume (dB), écart de hauteur au hasard (demi-tons), accordé à la tonique
const EVENTS := {
	"eat_crumb": [4, Buses.SFX, -13.0, 2.5, false],
	"eat_fiber": [4, Buses.SFX, -12.0, 2.0, false],
	"eat_drop": [4, Buses.SFX, -12.0, 2.5, false],
	"eat_pearl": [4, Buses.SFX, -8.0, 1.5, false],
	"eat_prey": [3, Buses.SFX, -6.0, 1.5, false],
	"grain": [6, Buses.SFX, -21.0, 5.0, false],
	"chain": [2, Buses.SFX, -17.0, 1.5, false],
	"divide": [2, Buses.SFX, -3.0, 1.0, false],
	"graze": [3, Buses.SFX, -5.0, 1.5, false],
	"effort": [3, Buses.SFX, -8.0, 1.2, false],
	"pant": [4, Buses.SFX, -17.0, 1.5, false],
	"draft_hover": [3, Buses.UI, -17.0, 1.0, false],
	"draft_pick": [0, Buses.UI, -5.0, 0.3, false],
	"rebirth": [0, Buses.SFX, -3.0, 0.0, false],
	"tier_up": [0, Buses.SFX, 0.0, 0.0, true],
	"hit": [2, Buses.SFX, -4.0, 1.5, false],
	"death": [0, Buses.SFX, -2.0, 0.0, true],
	"place_organelle": [0, Buses.SFX, -6.0, 0.0, true],
	"ui_hover": [0, Buses.UI, -20.0, 0.6, false],
	"ui_confirm": [0, Buses.UI, -12.0, 0.0, false],
}

## Accords en demi-tons depuis la tonique. Le tirage évite de répéter le même deux fois.
const CALM_CHORDS := [
	[0, 7, 14, 16, 23],
	[-3, 4, 12, 16, 19],
	[5, 12, 16, 21, 28],
	[-5, 2, 11, 14, 21],
	[2, 9, 14, 18, 21],
	[0, 7, 12, 19, 26],
]
const TENSE_CHORDS := [
	[0, 7, 13, 15, 20], [1, 8, 12, 17, 20], [0, 6, 12, 15, 23], [-4, 3, 11, 14, 18]
]
## Déplacement de la tonique à chaque palier ; la suite tourne sans s'éloigner.
const TIER_STEPS: Array[int] = [2, 3, -4, 2, 2, -5]
## Sortes de nourriture dans l'ordre du jeu, la proie en dernier.
const BITES: Array[String] = ["eat_crumb", "eat_fiber", "eat_drop", "eat_pearl", "eat_prey"]
## Série : nombre de bouchées à partir duquel la matière s'épaissit d'un cran.
const CHAIN_STEPS: Array[int] = [3, 6, 10]
## Ce qui ne s'efface jamais devant le danger, et de combien le reste recule (dB).
const ALERTS: Array[String] = ["hit", "graze", "death"]
const DANGER_DUCK := 7.0
## Couleur d'eau par site : profondeur, hauteur du fond, bulles, grésil, ouverture du filtre.
## Valeurs plus grandes pour "bulles" et "grésil" : plus d'événements.
const SITES := {
	&"low_streets": [0.35, 1.0, 1.0, 1.0, 0.9],
	&"meltwater_pool": [0.1, 1.08, 0.6, 1.8, 1.25],
	&"red_pit": [0.4, 0.93, 1.3, 0.7, 0.8],
	&"chimneys": [0.85, 0.82, 2.2, 1.2, 0.75],
	&"brine": [0.9, 0.78, 0.45, 1.6, 0.65],
	&"sunken_marsh": [0.5, 0.9, 1.7, 0.5, 0.7],
	&"white_lagoon": [0.1, 1.1, 0.8, 1.5, 1.3],
	&"iridescent_slick": [0.5, 0.9, 1.0, 0.6, 0.6],
	&"two_water_lake": [0.25, 0.97, 1.1, 0.9, 1.0],
}

var _bank := Bank.new()
var _is_ready := false
var _rng := RandomNumberGenerator.new()
var _loops := {}
var _voices := {}
var _pads: Array[Dictionary] = []
var _queue: Array[Dictionary] = []
var _clock := 0.0

var _danger := 0.0
var _size := 0.0
var _depth := 0.0
var _danger_goal := 0.0
var _size_goal := 0.0
var _depth_goal := 0.0

var _root := 0
var _drone_root := 0.0
var _tier_steps_taken := 0
var _chord: Array = CALM_CHORDS[0]
var _last_mote := 2
var _drift := {}
var _next_voice := 6.0
var _next_creak := 9.0
var _next_silence := 30.0
var _site: Array = [0.25, 1.0, 1.0, 1.0, 1.0]
var _bursting := false
var _longest_wait := 0.1
var _next_pant := 0.0
var _last_variant := {}

var _next_chord := 0.5
var _next_mote := 5.0
var _next_glow := 4.0
var _next_bubble := 1.0
var _next_crackle := 2.0
var _next_far := 14.0
var _next_pulse := 0.0

## Creux passager : 0 rien, 1 musique et eau presque éteintes. Remonte tout seul.
var _hush := 0.0
var _hush_goal := 0.0
var _hush_hold := 0.0
var _hush_recovery := 1.0


func _ready() -> void:
	_rng.randomize()
	Buses.ensure()
	for bus: StringName in [Buses.MUSIC, Buses.AMBIENCE, Buses.SFX, Buses.UI]:
		var player := AudioStreamPlayer.new()
		var polyphonic := AudioStreamPolyphonic.new()
		polyphonic.polyphony = 32 if bus == Buses.MUSIC else 16
		player.stream = polyphonic
		player.bus = bus
		add_child(player)
		player.play()
		_voices[bus] = player.get_stream_playback()
	_bank.start()


func _exit_tree() -> void:
	_voices.clear()
	for child in get_children():
		if child is AudioStreamPlayer:
			child.stop()
	_bank.cancel()


func set_danger(value: float) -> void:
	_danger_goal = clampf(value, 0.0, 1.0)


func set_player_size(value: float) -> void:
	_size_goal = clampf(value, 0.0, 1.0)


func set_depth(value: float) -> void:
	_depth_goal = clampf(value, 0.0, 1.0)


## Un site inconnu (départ direct en partie) garde l'eau claire par défaut.
func set_site(site: StringName) -> void:
	if not SITES.has(site):
		return
	_site = SITES[site]
	set_depth(_site[0])


## Poussée au départ de l'effort, puis essoufflement qui s'espace jusqu'à la récupération.
func set_effort(bursting: bool, wait: float) -> void:
	if bursting and not _bursting:
		play_event("effort")
		_longest_wait = 0.1
	_bursting = bursting
	if bursting or wait <= 0.0:
		_next_pant = _clock + 0.15
		return
	_longest_wait = maxf(_longest_wait, wait)
	var left := wait / _longest_wait
	if _clock >= _next_pant and left > 0.15:
		play_event("pant", left)
		_next_pant = _clock + lerpf(1.1, 0.5, left) * _rng.randf_range(0.85, 1.2)


## Une bouchée : sa matière, une poussière au hasard, et l'épaisseur de la série.
func play_bite(kind: int, streak := 1, strength := 1.0) -> void:
	play_event(BITES[clampi(kind, 0, BITES.size() - 1)], strength)
	play_event("grain", _rng.randf_range(0.4, 1.0))
	var level := -1
	for step in CHAIN_STEPS:
		if streak >= step:
			level += 1
	if level >= 0:
		play_event("chain", 0.6 + 0.2 * level, level)


func is_bank_ready() -> bool:
	return _is_ready


## `strength` 0..1 module le volume (grosse ou petite proie, choc léger ou fort).
## `level` : épaisseur, pour les sons rangés par crans ("chain").
func play_event(event: String, strength := 1.0, level := 0) -> void:
	if not EVENTS.has(event):
		push_warning("SoundDirector: unknown event '%s'" % event)
		return
	match event:
		"tier_up":
			_begin_tier()
		"death":
			_begin_hush(0.92, 3.5, 5.0)
			_release_pads()
			_next_chord = _clock + 5.0
		"hit":
			_begin_hush(0.45 * strength, 0.1, 0.9)
	var spec: Array = EVENTS[event]
	var sound := event
	if spec[0] > 0:
		sound = "%s_%d" % [event, level * int(spec[0]) + _pick(event, spec[0])]
	var pitch := _rng.randf_range(-spec[3], spec[3])
	if spec[4]:
		pitch += _root
	var db: float = spec[2] + linear_to_db(lerpf(0.35, 1.0, clampf(strength, 0.0, 1.0)))
	if not ALERTS.has(event):
		db -= DANGER_DUCK * _danger
	_play(sound, spec[1], db, pitch)


## Une variante au hasard, jamais deux fois de suite la même.
func _pick(event: String, count: int) -> int:
	var last: int = _last_variant.get(event, -1)
	var index := _rng.randi() % count
	if index == last:
		index = (index + 1 + _rng.randi() % (count - 1)) % count
	_last_variant[event] = index
	return index


func _process(delta: float) -> void:
	_clock += delta
	if not _is_ready:
		if not _bank.is_complete():
			return
		_start_loops()
	_danger = lerpf(_danger, _danger_goal, 1.0 - exp(-delta * 1.6))
	_size = lerpf(_size, _size_goal, 1.0 - exp(-delta * 0.5))
	_depth = lerpf(_depth, _depth_goal, 1.0 - exp(-delta * 0.7))
	_update_hush(delta)
	_update_mix(delta)
	_update_music()
	_update_life()
	_flush_queue()
	_fade_pads(delta)


func _start_loops() -> void:
	_is_ready = true
	for entry: Array in [
		["water_loop", Buses.AMBIENCE],
		["swell_loop", Buses.AMBIENCE],
		["root_loop", Buses.MUSIC],
		["dread_loop", Buses.MUSIC]
	]:
		var player := AudioStreamPlayer.new()
		player.stream = _bank.fetch(entry[0])
		player.bus = entry[1]
		player.volume_db = -80.0
		add_child(player)
		# Départ à un endroit au hasard : deux parties ne commencent pas pareil.
		player.play(_rng.randf() * player.stream.get_length())
		_loops[entry[0]] = player
	_next_chord += _clock
	_next_mote += _clock
	_next_glow += _clock
	_next_bubble += _clock
	_next_crackle += _clock
	_next_far += _clock
	_next_voice += _clock
	_next_creak += _clock
	_next_silence += _clock
	bank_ready.emit()


func _update_mix(delta: float) -> void:
	var breath := _wandering("breath", delta)
	var open := 1.0 - _hush
	Buses.ambience_filter.cutoff_hz = (
		lerpf(7000.0, 1300.0, sqrt(_depth)) * _site[4] * (1.0 + 0.2 * breath) * lerpf(0.25, 1.0, open)
	)
	var brightness := lerpf(6500.0, 2400.0, _depth) * lerpf(1.0, 0.6, _danger)
	Buses.music_filter.cutoff_hz = brightness * (1.0 + 0.25 * breath) * lerpf(0.08, 1.0, open)
	Buses.set_gain(Buses.MUSIC, linear_to_db(lerpf(0.06, 1.0, open)))
	Buses.set_gain(Buses.AMBIENCE, linear_to_db(lerpf(0.12, 1.0, open)) - 4.0 * _danger)

	_drone_root = move_toward(_drone_root, _root, delta * 6.0)
	var drone_pitch := pow(2.0, _drone_root / 12.0)
	_approach(_loops["water_loop"], -16.0 + 3.0 * breath, delta)
	_approach(_loops["swell_loop"], -19.0 + 5.0 * _wandering("swell", delta), delta)
	_loops["water_loop"].pitch_scale = _site[1] + 0.04 * _wandering("speed_a", delta)
	_loops["swell_loop"].pitch_scale = _site[1] + 0.09 * _wandering("speed_b", delta)
	_approach(_loops["root_loop"], lerpf(-23.0, -16.0, _size) + 3.0 * _depth, delta)
	_loops["root_loop"].pitch_scale = drone_pitch
	_approach(
		_loops["dread_loop"], -80.0 if _danger < 0.03 else linear_to_db(_danger) - 13.0, delta
	)
	_loops["dread_loop"].pitch_scale = drone_pitch * lerpf(1.0, 1.04, _danger)


## Marche lente et sans période entre -1 et 1, une par nom.
func _wandering(key: String, delta: float) -> float:
	var state: Array = _drift.get(key, [0.0, 0.0, 0.0])
	state[2] -= delta
	if state[2] <= 0.0:
		state[1] = _rng.randf_range(-1.0, 1.0)
		state[2] = _rng.randf_range(2.0, 7.0)
	state[0] = lerpf(state[0], state[1], 1.0 - exp(-delta * 0.6))
	_drift[key] = state
	return state[0]


func _approach(player: AudioStreamPlayer, goal: float, delta: float) -> void:
	var gain := lerpf(db_to_linear(player.volume_db), db_to_linear(goal), 1.0 - exp(-delta * 1.5))
	player.volume_db = linear_to_db(maxf(gain, 0.0001))


# --- Musique ---


func _update_music() -> void:
	if _clock >= _next_chord:
		_spread_chord()
		_next_chord = (
			_clock
			+ lerpf(14.0, 20.0, _size) * lerpf(1.0, 0.6, _danger) * _rng.randf_range(0.6, 1.7)
		)
	if _clock >= _next_mote:
		if _hush < 0.3 and _rng.randf() > _danger:
			_sing_mote()
		_next_mote = _clock + _gap(6.5, 0.3, 20.0)
	if _clock >= _next_glow:
		if _rng.randf() < 0.1 + 0.5 * _depth:
			var note: int = _chord[_rng.randi_range(2, _chord.size() - 1)]
			_play(
				"glass",
				Buses.MUSIC,
				_rng.randf_range(-26.0, -19.0),
				_root + note - 12 * (_rng.randi() % 2)
			)
		_next_glow = _clock + _gap(7.0, 1.0, 22.0) * lerpf(1.5, 0.7, _depth)
	if _danger > 0.25 and _clock >= _next_pulse:
		_play("pulse", Buses.MUSIC, lerpf(-16.0, -7.0, _danger), _rng.randf_range(-0.4, 0.4))
		_next_pulse = _clock + lerpf(2.3, 0.82, _danger) * _rng.randf_range(0.82, 1.22)


func _spread_chord() -> void:
	var pool: Array = TENSE_CHORDS if _rng.randf() < smoothstep(0.2, 0.75, _danger) else CALM_CHORDS
	var pick: Array = pool[_rng.randi() % pool.size()]
	if pick == _chord:
		pick = pool[(pool.find(pick) + 1) % pool.size()]
	_chord = pick
	# Deux ou trois corps seulement : de la place entre eux, pas une nappe.
	var count := _rng.randi_range(1, 3)
	# Petit : voix claires et serrées. Grand : l'accord descend et s'étale.
	var register := 12 if _size < 0.35 else 0
	for i in count:
		var index: int = 0 if i == 0 else _rng.randi_range(1, _chord.size() - 1)
		var note: int = _chord[index] + (register if i > 0 else 0)
		var delay := 0.0 if i == 0 else _rng.randf_range(0.8, 7.0)
		_queue.append({at = _clock + delay, note = note, db = -14.0 - 2.0 * i})


func _sing_mote() -> void:
	# Marche au hasard sur les notes de l'accord présent : jamais de motif écrit.
	_last_mote = clampi(_last_mote + _rng.randi_range(-2, 2), 0, _chord.size() * 2 - 1)
	var note: int = _chord[_last_mote % _chord.size()] + 12 * (_last_mote / _chord.size())
	if _size > 0.6:
		note -= 12
	_play("mote", Buses.MUSIC, _rng.randf_range(-19.0, -12.0), _root + note)


func _flush_queue() -> void:
	for i in range(_queue.size() - 1, -1, -1):
		var item := _queue[i]
		if _clock < item.at:
			continue
		_queue.remove_at(i)
		var low: bool = item.note < 9
		var id := _play(
			"pad_low" if low else "pad_mid",
			Buses.MUSIC,
			item.db,
			_root + item.note - (0 if low else 12)
		)
		_pads.append({id = id, db = item.db, end = _clock + 20.0, fading = false})


func _release_pads() -> void:
	_queue.clear()
	for pad in _pads:
		pad.fading = true


func _fade_pads(delta: float) -> void:
	var playback: AudioStreamPlaybackPolyphonic = _voices[Buses.MUSIC]
	for i in range(_pads.size() - 1, -1, -1):
		var pad := _pads[i]
		if pad.fading:
			pad.db -= 24.0 * delta
			if playback.is_stream_playing(pad.id):
				playback.set_stream_volume(pad.id, pad.db)
			if pad.db < -60.0 and playback.is_stream_playing(pad.id):
				playback.stop_stream(pad.id)
		if _clock > pad.end or pad.db < -60.0:
			_pads.remove_at(i)


func _begin_tier() -> void:
	# La musique s'efface pendant l'étranglement et revient, transposée, quand l'accord s'ouvre.
	_root += TIER_STEPS[_tier_steps_taken % TIER_STEPS.size()]
	_tier_steps_taken += 1
	var release := Voices.TIER_RELEASE / pow(2.0, _root / 12.0)
	_release_pads()
	_begin_hush(0.9, release, 2.5)
	_chord = CALM_CHORDS[0]
	_next_chord = _clock + release + 3.5
	_next_mote = _clock + release + 4.5


# --- Vie de l'eau ---


func _update_life() -> void:
	# De temps en temps tout se tait : seul le fond reste, et le son suivant porte.
	if _clock >= _next_silence:
		var until := _clock + _rng.randf_range(3.0, 7.0)
		_next_bubble = maxf(_next_bubble, until)
		_next_crackle = maxf(_next_crackle, until)
		_next_voice = maxf(_next_voice, until)
		_next_creak = maxf(_next_creak, until)
		_next_mote = maxf(_next_mote, until)
		_next_silence = _clock + _rng.randf_range(22.0, 50.0)
	if _clock >= _next_bubble:
		_play(
			"bubble_%d" % (_rng.randi() % 6),
			Buses.AMBIENCE,
			_rng.randf_range(-27.0, -10.0),
			_rng.randf_range(-9.0, 4.0)
		)
		_next_bubble = _clock + _gap(3.0, 0.15, 11.0) / _site[2]
	if _clock >= _next_crackle:
		_play(
			"crackle_%d" % (_rng.randi() % 6),
			Buses.AMBIENCE,
			_rng.randf_range(-28.0, -13.0),
			_rng.randf_range(-5.0, 3.0)
		)
		_next_crackle = _clock + _gap(3.5, 0.2, 13.0) * lerpf(1.0, 1.6, _danger) / _site[3]
	if _clock >= _next_voice:
		_play(
			"voice_%d" % (_rng.randi() % 5),
			Buses.AMBIENCE,
			_rng.randf_range(-19.0, -9.0),
			_rng.randf_range(-6.0, 4.0)
		)
		_next_voice = _clock + _gap(11.0, 2.5, 30.0) * lerpf(1.0, 2.0, _danger)
	if _clock >= _next_creak:
		_play(
			"creak_%d" % (_rng.randi() % 4),
			Buses.AMBIENCE,
			_rng.randf_range(-24.0, -14.0) + 6.0 * _danger,
			_rng.randf_range(-7.0, 3.0)
		)
		_next_creak = _clock + _gap(14.0, 2.0, 34.0) * lerpf(1.0, 0.35, _danger)
	if _clock >= _next_far:
		_play(
			"far_%d" % (_rng.randi() % 2),
			Buses.AMBIENCE,
			lerpf(-24.0, -13.0, maxf(_depth, _danger)),
			_rng.randf_range(-5.0, 2.0)
		)
		_next_far = _clock + _rng.randf_range(16.0, 42.0) * lerpf(1.0, 0.6, _depth)


# --- Outils ---


## Attente tirée d'une loi exponentielle : des grappes et de longs vides, aucun rythme.
func _gap(mean: float, low: float, high: float) -> float:
	return clampf(-mean * log(maxf(_rng.randf(), 0.0001)), low, high)


func _begin_hush(depth: float, hold: float, recovery: float) -> void:
	_hush_goal = maxf(_hush, depth)
	_hush_hold = maxf(_hush_hold, hold)
	_hush_recovery = recovery


func _update_hush(delta: float) -> void:
	if _hush_hold > 0.0:
		_hush_hold -= delta
		_hush = move_toward(_hush, _hush_goal, delta * 5.0)
	else:
		_hush = move_toward(_hush, 0.0, delta / _hush_recovery)


func _play(sound: String, bus: StringName, db: float, semitones: float) -> int:
	var stream := _bank.fetch(sound)
	if stream == null:
		return AudioStreamPlaybackPolyphonic.INVALID_ID
	var playback: AudioStreamPlaybackPolyphonic = _voices[bus]
	# Aucune occurrence n'est identique : hauteur, durée et niveau bougent un peu.
	semitones += _rng.randf_range(-0.22, 0.22)
	db += _rng.randf_range(-1.5, 1.0)
	return playback.play_stream(
		stream, 0.0, db, pow(2.0, semitones / 12.0), AudioServer.PLAYBACK_TYPE_DEFAULT, bus
	)
