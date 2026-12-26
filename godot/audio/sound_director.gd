extends Node
## Ambiance et sons de la phase cellule (la musique est à part : `music/conductor.gd`).
## Le jeu pousse des valeurs et des événements ; ce nœud ne
## connaît aucune règle et ne rend aucune décision de jeu.
##
##   director.set_danger(0.7)          0 calme .. 1 menace au contact
##   director.set_player_size(0.3)     0 naissance .. 1 taille maximale de la phase
##   director.set_depth(0.5)           0 surface claire .. 1 obscurité
##   director.set_site(&"brine")       couleur d'eau du lieu de naissance (et sa profondeur)
##   director.set_effort(true, 0.0)    à chaque image : effort en cours, secondes d'attente
##   director.set_energy(0.8)          à chaque image : réserve du joueur, le pouls la suit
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
	"shell_clap": [4, Buses.SFX, -7.0, 1.2, false],
	"pulse": [2, Buses.SFX, -19.0, 0.2, true],
	"draft_offer": [0, Buses.UI, -16.0, 0.3, false],
	"sigh": [0, Buses.SFX, -23.0, 1.0, false],
	"brush": [3, Buses.SFX, -23.0, 2.5, false],
	"ui_hover": [3, Buses.UI, -25.0, 0.0, false],
	"ui_accept": [3, Buses.UI, -15.0, 0.0, false],
	"ui_back": [3, Buses.UI, -16.0, 0.0, false],
}

## Déplacement de la tonique à chaque palier ; la suite tourne sans s'éloigner.
const TIER_STEPS: Array[int] = [2, 3, -4, 2, 2, -5]
## Sortes de nourriture dans l'ordre du jeu, la proie en dernier.
const BITES: Array[String] = ["eat_crumb", "eat_fiber", "eat_drop", "eat_pearl", "eat_prey"]
## Série : nombre de bouchées à partir duquel la matière s'épaissit d'un cran.
const CHAIN_STEPS: Array[int] = [3, 6, 10]
## Ce qui ne s'efface jamais devant le danger, et de combien le reste recule (dB).
## L'interface (bus Ui) ne recule pas non plus : un menu ne dépend pas du chasseur.
const ALERTS: Array[String] = ["hit", "graze", "death", "shell_clap", "pulse"]
## La tension monte par paliers : calme, présence, poursuite, au contact. Seuils de montée sur
## le danger reçu ; on ne redescend qu'un peu en dessous.
const TENSION_STEPS: Array[float] = [0.0, 0.35, 0.65, 1.0]
const TENSION_UP: Array[float] = [0.0, 0.08, 0.42, 0.78]
const TENSION_SLACK := 0.06
## Une poursuite s'arrête dans les règles au bout de 4 s : passé ce temps sans que la menace
## monte d'un palier, l'oreille s'habitue et la tension retombe.
const TIRE_AFTER := 4.0
const TIRE_FADE := 4.0
const TIRED_SHARE := 0.45
## Délai minimal entre deux frôlements (s).
const BRUSH_GAP := 1.0
const DANGER_DUCK := Buses.DANGER_DUCK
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

## Une seule banque pour toute la durée du jeu : le directeur est détruit à chaque changement
## d'âge, la banque (environ 19 Mo de sons) n'est lue qu'une fois.
static var _bank: Bank
var _is_ready := false
var _rng := RandomNumberGenerator.new()
var _loops := {}
var _voices := {}
var _clock := 0.0

var _danger := 0.0
var _size := 0.0
var _depth := 0.0
var _danger_goal := 0.0
var _size_goal := 0.0
var _depth_goal := 0.0

var _root := 0
var _tier_steps_taken := 0
var _drift := {}
var _next_voice := 6.0
var _next_creak := 9.0
var _next_silence := 30.0
var _site: Array = [0.25, 1.0, 1.0, 1.0, 1.0]
var _bursting := false
var _longest_wait := 0.1
var _next_pant := 0.0
var _last_variant := {}
var _panted := false
var _next_brush := 0.0

## Tension : palier entendu, plus haut palier de la poursuite en cours, durée de celle-ci.
var _step := 0
var _peak_step := 0
var _strain := 0.0
var _calm := 0.0

## Réserve du joueur, -1 tant que `set_energy` n'est pas appelé (pas de pouls).
var _energy := -1.0
var _energy_heard := 1.0
var _energy_fed := -10.0
var _next_beat := 0.0
var _alive := true

## Bouchées en série : 0 isolée, 1 rafale serrée.
var _series := 0.0
var _last_bite := -10.0
var _chain_level := -1

var _next_bubble := 1.0
var _next_crackle := 2.0
var _next_far := 14.0

## Creux passager : 0 rien, 1 eau presque éteinte. Remonte tout seul.
var _hush := 0.0
var _hush_goal := 0.0
var _hush_hold := 0.0
var _hush_recovery := 1.0


func _ready() -> void:
	_rng.randomize()
	Buses.ensure()
	for bus: StringName in [Buses.AMBIENCE, Buses.SFX, Buses.UI]:
		var player := AudioStreamPlayer.new()
		var polyphonic := AudioStreamPolyphonic.new()
		polyphonic.polyphony = 16
		player.stream = polyphonic
		player.bus = bus
		add_child(player)
		player.play()
		_voices[bus] = player.get_stream_playback()
	if _bank == null:
		_bank = Bank.new()
		_bank.start()


func _exit_tree() -> void:
	_voices.clear()
	for child in get_children():
		if child is AudioStreamPlayer:
			child.stop()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		shutdown()


## À appeler à la fermeture du jeu seulement : abandonne les sons pas encore fabriqués.
static func shutdown() -> void:
	if _bank != null:
		_bank.cancel()
		_bank = null


func set_danger(value: float) -> void:
	_danger_goal = clampf(value, 0.0, 1.0)


func set_player_size(value: float) -> void:
	_size_goal = clampf(value, 0.0, 1.0)


func set_depth(value: float) -> void:
	_depth_goal = clampf(value, 0.0, 1.0)


## Réserve du joueur, 0..1, à chaque image. Le pouls est lent et plein quand elle est haute,
## rapide, faible et irrégulier quand elle est basse ; le danger n'en change que le niveau.
## Sans appel depuis une demi-seconde (pause, menu), le pouls se tait.
func set_energy(value: float) -> void:
	if _energy < 0.0:
		_energy_heard = clampf(value, 0.0, 1.0)
	_energy = clampf(value, 0.0, 1.0)
	_energy_fed = _clock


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
	# L'effort est passé et la poche a fini de récupérer : un dernier souffle, très bas.
	if _panted and not bursting and wait <= 0.0:
		_panted = false
		play_event("sigh")
	if bursting or wait <= 0.0:
		_next_pant = _clock + 0.15
		return
	_longest_wait = maxf(_longest_wait, wait)
	var left := wait / _longest_wait
	if _clock >= _next_pant and left > 0.15:
		play_event("pant", left)
		_panted = true
		_next_pant = _clock + lerpf(1.35, 0.68, left) * _rng.randf_range(0.85, 1.2)


## Une bouchée : sa matière, une poussière au hasard, et l'épaisseur de la série.
## Des bouchées qui se suivent de près baissent et perdent leur poussière : pas de mitraillette.
func play_bite(kind: int, streak := 1, strength := 1.0) -> void:
	var since := _clock - _last_bite
	_last_bite = _clock
	_series = maxf(0.0, _series - since * 0.6)
	var crowd := _series
	_series = minf(1.0, _series + 0.3)
	var trim := -6.0 * crowd
	var bend := _rng.randf_range(-1.2, 1.2) * crowd
	_emit(BITES[clampi(kind, 0, BITES.size() - 1)], strength, 0, trim, bend)
	if since > 0.12 and _rng.randf() > 0.6 * crowd:
		_emit("grain", _rng.randf_range(0.4, 1.0), 0, trim - 2.0 * crowd)
	var level := -1
	for step in CHAIN_STEPS:
		if streak >= step:
			level += 1
	# La matière de série ne sonne qu'au passage d'un cran, puis une fois sur quatre.
	if level > _chain_level or (level >= 0 and streak % 4 == 0):
		_emit("chain", 0.6 + 0.2 * level, level, trim * 0.5)
	_chain_level = level


func is_bank_ready() -> bool:
	return _is_ready


## `strength` 0..1 module le volume (grosse ou petite proie, choc léger ou fort).
## `level` : épaisseur, pour les sons rangés par crans ("chain").
func play_event(event: String, strength := 1.0, level := 0) -> void:
	_emit(event, strength, level)


## Un son brut de la banque sur un bus, à `db` et `semitones` : pour qui compose hors des
## événements (la progression). Rend l'identifiant de la voix jouée.
func play(sound: String, bus: StringName, db: float, semitones: float) -> int:
	return _play(sound, bus, db, semitones)


## `trim` (dB) et `bend` (demi-tons) : retouches internes d'une occurrence.
func _emit(event: String, strength: float, level: int, trim := 0.0, bend := 0.0) -> void:
	# Ancien nom encore employé par le jeu.
	if event == "ui_confirm":
		event = "ui_accept"
	if not EVENTS.has(event):
		push_warning("SoundDirector: unknown event '%s'" % event)
		return
	match event:
		"tier_up":
			_begin_tier()
		"death":
			_alive = false
			_begin_hush(0.92, 3.5, 5.0)
		"rebirth":
			_alive = true
		"hit":
			_begin_hush(0.45 * strength, 0.1, 1.3)
		"shell_clap":
			_begin_hush(0.25 * strength, 0.05, 0.8)
		"brush":
			if _clock < _next_brush:
				return
			_next_brush = _clock + BRUSH_GAP
	var spec: Array = EVENTS[event]
	var sound := event
	if spec[0] > 0:
		sound = "%s_%d" % [event, level * int(spec[0]) + _pick(event, spec[0])]
	var pitch := _rng.randf_range(-spec[3], spec[3]) + bend
	if spec[4]:
		pitch += _root
	var db: float = spec[2] + linear_to_db(lerpf(0.35, 1.0, clampf(strength, 0.0, 1.0)))
	db += Buses.CELL_EVENT_TRIM_DB.get(event, 0.0)
	if event.begins_with("draft_"):
		db += Buses.CELL_EVENTS_DB
	if spec[1] != Buses.UI and not ALERTS.has(event):
		db -= DANGER_DUCK * _danger
	_play(sound, spec[1], db + trim, pitch)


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
	if _bank == null:
		return
	if not _is_ready:
		if not _bank.is_complete():
			return
		_start_loops()
	_update_tension(delta)
	_size = lerpf(_size, _size_goal, 1.0 - exp(-delta * 0.5))
	_depth = lerpf(_depth, _depth_goal, 1.0 - exp(-delta * 0.7))
	_update_hush(delta)
	_update_mix(delta)
	_update_life()
	_update_pulse(delta)


## `_danger` est la tension entendue, pas la distance au chasseur : elle prend des paliers, et
## retombe quand la même poursuite s'éternise (le chasseur s'essouffle).
func _update_tension(delta: float) -> void:
	while _step < 3 and _danger_goal > TENSION_UP[_step + 1]:
		_step += 1
	while _step > 0 and _danger_goal < TENSION_UP[_step] - TENSION_SLACK:
		_step -= 1
	if _step > _peak_step:
		# La menace monte pour de bon : l'habitude repart presque de zéro.
		_peak_step = _step
		_strain = minf(_strain, TIRE_AFTER * 0.5)
	if _step == 0:
		_calm += delta
		_strain = move_toward(_strain, 0.0, delta * 2.0)
		if _calm > 1.5:
			_peak_step = 0
	else:
		_calm = 0.0
		_strain = minf(_strain + delta, TIRE_AFTER + TIRE_FADE)
	var tired := smoothstep(TIRE_AFTER, TIRE_AFTER + TIRE_FADE, _strain)
	var goal := TENSION_STEPS[_step] * lerpf(1.0, TIRED_SHARE, tired)
	var speed := 1.8 if goal > _danger else 0.8
	_danger = lerpf(_danger, goal, 1.0 - exp(-delta * speed))


## Le pouls suit la réserve du joueur ; le danger n'en monte que le niveau.
func _update_pulse(delta: float) -> void:
	if _energy < 0.0 or not _alive or _clock - _energy_fed > 0.5:
		return
	_energy_heard = lerpf(_energy_heard, _energy, 1.0 - exp(-delta * 1.5))
	if _clock < _next_beat:
		return
	var full := smoothstep(0.15, 0.7, _energy_heard)
	var trim := lerpf(-4.0, 0.0, full) + 5.0 * _danger
	_emit("pulse", 1.0, 0 if full >= 0.5 else 1, trim, 3.0 * (1.0 - full))
	var uneven := lerpf(0.22, 0.03, full)
	var period := lerpf(0.8, 1.75, full) * _rng.randf_range(1.0 - uneven, 1.0 + uneven)
	# Presque à vide, un battement manque de temps en temps.
	if full < 0.2 and _rng.randf() < 0.12:
		period *= 1.8
	_next_beat = _clock + period


func _start_loops() -> void:
	_is_ready = true
	for entry: Array in [["water_loop", Buses.AMBIENCE], ["swell_loop", Buses.AMBIENCE]]:
		var player := AudioStreamPlayer.new()
		player.stream = _bank.fetch(entry[0])
		player.bus = entry[1]
		player.volume_db = -80.0
		add_child(player)
		# Départ à un endroit au hasard : deux parties ne commencent pas pareil.
		player.play(_rng.randf() * player.stream.get_length())
		_loops[entry[0]] = player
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
		lerpf(7000.0, 1300.0, sqrt(_depth))
		* _site[4]
		* (1.0 + 0.2 * breath)
		* lerpf(0.25, 1.0, open)
	)
	var db := linear_to_db(lerpf(0.12, 1.0, open))
	var level: float = Buses.LEVELS[Buses.AMBIENCE] + Buses.voice_duck_db
	Buses.set_gain(Buses.AMBIENCE, level + db + Buses.AMBIENCE_DANGER_DB * _danger)

	_approach(_loops["water_loop"], Buses.WATER_LOOP_DB + 3.0 * breath, delta)
	_approach(_loops["swell_loop"], Buses.SWELL_LOOP_DB + 5.0 * _wandering("swell", delta), delta)
	_loops["water_loop"].pitch_scale = _site[1] + 0.04 * _wandering("speed_a", delta)
	_loops["swell_loop"].pitch_scale = _site[1] + 0.09 * _wandering("speed_b", delta)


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


func _begin_tier() -> void:
	# La tonique change à chaque palier ; la musique la lit et transpose avec.
	_root += TIER_STEPS[_tier_steps_taken % TIER_STEPS.size()]
	_tier_steps_taken += 1
	_begin_hush(0.9, Voices.TIER_RELEASE / pow(2.0, _root / 12.0), 2.5)


# --- Vie de l'eau ---


func _update_life() -> void:
	# De temps en temps tout se tait : seul le fond reste, et le son suivant porte.
	if _clock >= _next_silence:
		var until := _clock + _rng.randf_range(3.0, 7.0)
		_next_bubble = maxf(_next_bubble, until)
		_next_crackle = maxf(_next_crackle, until)
		_next_voice = maxf(_next_voice, until)
		_next_creak = maxf(_next_creak, until)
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
		_next_voice = _clock + _gap(13.0, 3.0, 34.0) * lerpf(1.0, 2.0, _danger)
	if _clock >= _next_creak:
		_play(
			"creak_%d" % (_rng.randi() % 4),
			Buses.AMBIENCE,
			_rng.randf_range(-24.0, -14.0) + 4.0 * _danger,
			_rng.randf_range(-7.0, 3.0)
		)
		_next_creak = _clock + _gap(15.0, 2.5, 36.0) * lerpf(1.0, 0.5, _danger)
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
	var stream: AudioStreamWAV = _bank.fetch(sound) if _bank != null else null
	if stream == null:
		return AudioStreamPlaybackPolyphonic.INVALID_ID
	var playback: AudioStreamPlaybackPolyphonic = _voices[bus]
	if bus == Buses.SFX:
		db += Buses.CELL_EVENTS_DB
	# Aucune occurrence n'est identique : hauteur, durée et niveau bougent un peu.
	semitones += _rng.randf_range(-0.22, 0.22)
	db += _rng.randf_range(-1.5, 1.0)
	return playback.play_stream(
		stream, 0.0, db, pow(2.0, semitones / 12.0), AudioServer.PLAYBACK_TYPE_DEFAULT, bus
	)
