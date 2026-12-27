extends Node
## Dormir loin de chez soi : ce que le dormeur entend (spec 026, règles 12 à 15). Le nœud ne fait
## que ce qui manque à `world_ambience` : il ralentit et approche le souffle, assourdit le monde, y
## pose de rares bruits proches et rend l'aube par le haut du spectre. Aucune règle, aucune note.
##   setup(ambience, graine)       une fois, après `add_child` : le nœud `world_ambience`
##   lie_down(kg, couvert, gîte)   le corps se couche ; couvert 0 (rien) à 1 (arbre)
##   set_night(avancement, froid)  0..1 chacun, à chaque image tant qu'on dort ; s'il s'arrête, on
##                                 se réveille seul
##   wake(sursaut)                 on cesse de dormir, quelle qu'en soit la raison ; vrai : une bête
##                                 a frappé, admis aussi pendant un réveil calme
##   quiet()                       mort, voyage : plus un souffle, le monde se rouvre en fondu
## Tant que `is_active()`, lui seul appelle `set_breath`.
## Page : `docs/son/nuit-dehors-et-pluie.md`.

## Un bruit proche vient de partir : le corps peut lever la tête de ce côté (-1 gauche, 1 droite).
signal stirred(pan: float)

enum State { OFF, ASLEEP, WAKING, FADING }

const Mix := preload("res://audio/ambience/ambience_mix.gd")
const Bank := preload("res://audio/ambience/ambience_bank.gd")

const AIR := &"World"
const RIVER := &"WorldRiver"
const BODY := &"WorldBody"
## Le bruit proche passe à côté du monde assourdi : c'est lui qui fait lever la tête.
const NEAR := &"WorldNightNear"
## Un bus par appel lointain de `world_ambience`.
const CALLS := "WorldFauna%d"
const EFFECT := "SleepMuffle"
const SOUNDS := {"lie_down": 3, "breath_in": 3, "breath_out": 3, "life_rustle": 4, "life_peep": 4}

# --- Le souffle ---
## Mammifères au repos : `262 × g^-0,26` souffles par minute ; endormi, 15 pour 19 (chiens).
const REST_PER_MIN := 262.0
const REST_POWER := -0.26
const ASLEEP := 15.0 / 19.0
## Le souffle attend que le corps soit posé (s), puis s'endort en tant de secondes.
const SETTLE_S := 2.2
const DROWSE_S := 9.0
## Profondeur (`set_breath`) couché, puis endormi dehors et au gîte.
const DEPTH_AWAKE := 0.3
const DEPTH_OUT := 0.5
const DEPTH_DEN := 0.6
## Le froid presse le souffle et le rend plus court.
const COLD_HASTE := 0.4
const COLD_DEPTH := -0.12

# --- Le monde assourdi : un plateau sur les aigus (dB, à partir de Hz) et un recul (dB) ---
const BARE := {"shelf": -4.0, "hz": 1100.0, "level": -1.0}
const TREE := {"shelf": -6.67, "hz": 900.0, "level": -2.0}
const DEN := {"shelf": -14.67, "hz": 450.0, "level": -7.0}
const MUFFLE_S := 2.5
## Appels lointains des bêtes, en plus du reste (dB) : crié au plein niveau sur un monde endormi,
## l'un d'eux passerait pour une alerte. Tenu jusqu'au réveil : l'aube ne les rend pas.
const CALLS_DB := -18.0
## Le plateau de Godot retire le double, en dB, de ce qu'on lui demande : mesuré au bruit blanc.
const SHELF_DEPTH := 2.0
## Part de la nuit où l'aube rend les aigus, puis le reste. Au gîte, elle n'en rend qu'un peu.
const DAWN_TOP := Vector2(0.74, 0.93)
const DAWN_REST := Vector2(0.88, 1.0)
const DAWN_IN_DEN := 0.35

# --- Les bruits proches ---
## Secondes avant le premier, puis entre deux ; plus rien après cette part de la nuit.
const NEAR_FIRST := Vector2(5.0, 8.0)
const NEAR_WAIT := Vector2(5.5, 9.0)
const NEAR_UNTIL := 0.75
## Une suite qui approche annoncerait une bête : chaque bruit est plus loin que le précédent.
const NEAR_STEP_DB := -2.0
## Dans une accalmie, sur un fond presque muet, il sonnerait comme un pas tout près.
const NEAR_LULL_DB := -4.0
## Le fond remonte en quelques secondes après une accalmie : le retrait dure autant.
const STILL_S := 3.0
const NEAR_DB := Vector2(-19.0, -15.0)
const NEAR_HZ := Vector2(2600.0, 4200.0)
## Tout petit, et monté en douceur (s) : jamais un coup.
const NEAR_PITCH := Vector2(1.05, 1.25)
const NEAR_RISE_S := 0.18
## Le dormeur retient son souffle, écoute, puis se rendort.
const HOLD_S := Vector2(1.1, 1.8)
## Premiers oiseaux de l'aube : attente (s) et niveau (dB).
const PEEP_WAIT := Vector2(1.1, 2.8)
const PEEP_DB := Vector2(-27.0, -21.0)
## Plus aigus que la petite bête de la vie proche : le haut du spectre revient le premier.
const PEEP_PITCH := Vector2(1.7, 2.2)
const FOUL_RAIN := 0.35
const FOUL_WIND := 0.75

# --- Le réveil ---
## Secondes pour que le monde revienne : à l'aube, en sursaut.
const OPEN_S := Vector2(0.7, 0.05)
## Souffle du réveil : [rythme × repos, profondeur, secondes avant de s'effacer].
const DAWN_BREATH := [0.9, 0.6, 5.0]
const START_BREATH := [3.2, 0.95, 5.0]
## Sans `set_night` depuis tant de secondes, plus personne ne nous fait dormir.
const LOST_S := 1.0
## Ce que le dormeur garde des accalmies de la nuit : entières, elles s'ajoutent à la sourdine et
## le monde s'éteint.
const LULL_SHARE := 0.3
## Quand tout s'arrête (s) : ce qui sonne encore s'éteint, et le monde se rouvre, sans à-coup.
const HUSH_S := 0.6
const FADE_S := 1.0

var _ambience: Node
var _bank := Bank.new()
var _rng := RandomNumberGenerator.new()
var _state := State.OFF
var _mass := 20.0
var _cover := 1.0
var _den := false
var _night := 0.0
var _cold := 0.0
var _time := 0.0
var _woke := START_BREATH
var _open_s := OPEN_S.x
var _next_near := 0.0
var _nears := 0
var _hold := 0.0
var _unfed := 0.0
var _still := 0.0
## Le long souffle du réveil calme reste à pousser.
var _sigh := false
var _rise: Tween
var _next_peep := 0.0
var _last := {}
## Recul du moment : plateau (dB), fréquence (Hz), niveau (dB).
var _shelf_db := 0.0
var _shelf_hz := 1000.0
var _level_db := 0.0
var _calls_db := 0.0
var _near_filter: AudioEffectLowPassFilter
var _near_pan: AudioEffectPanner


func setup(ambience: Node, random_seed := 0) -> void:
	_ambience = ambience
	_rng.seed = hash("night out %d" % random_seed)
	_near_filter = Mix.bus(NEAR)
	var index := AudioServer.get_bus_index(NEAR)
	AudioServer.set_bus_send(index, BODY)
	if AudioServer.get_bus_effect_count(index) < 2:
		AudioServer.add_bus_effect(index, AudioEffectPanner.new())
	_near_pan = AudioServer.get_bus_effect(index, 1)
	# La banque est partagée : le nœud de la rive trouvera ces sons sans changer sa liste.
	var names: Array[String] = []
	for family: String in SOUNDS:
		for i: int in SOUNDS[family]:
			names.append("%s_%d" % [family, i])
	_bank.start(names)


func is_ready() -> bool:
	return _bank.is_complete()


func is_active() -> bool:
	return _state == State.ASLEEP or _state == State.WAKING


func lie_down(mass_kg: float, cover := 1.0, den := false) -> void:
	_mass = maxf(mass_kg, 0.05)
	_cover = clampf(cover, 0.0, 1.0)
	_den = den
	_state = State.ASLEEP
	_time = 0.0
	_night = 0.0
	_hold = 0.0
	_unfed = 0.0
	_nears = 0
	_next_near = _rng.randf_range(NEAR_FIRST.x, NEAR_FIRST.y)
	_next_peep = 0.0
	_ambience.breath_pitch = _ambience._heft_pitch(_mass)
	_ambience.lull_share = LULL_SHARE
	_ambience.set_breath(rest_rate(_mass), 0.0, 0.0)
	_ambience.lie_down(_mass)


func set_night(progress: float, cold: float) -> void:
	_unfed = 0.0
	_night = clampf(progress, 0.0, 1.0)
	_cold = clampf(cold, 0.0, 1.0)


func wake(startled := false) -> void:
	var again := startled and _state == State.WAKING and _woke == DAWN_BREATH
	if _state != State.ASLEEP and not again:
		return
	_state = State.WAKING
	_time = 0.0
	_hold = 0.0
	_woke = START_BREATH if startled else DAWN_BREATH
	_open_s = OPEN_S.y if startled else OPEN_S.x
	_sigh = not startled
	_rouse(0.0)
	if startled:
		_ambience.gasp()


func quiet() -> void:
	if not is_active():
		return
	_state = State.FADING
	_rest()
	if _rise != null:
		_rise.kill()
	var sounding := get_children()
	if is_instance_valid(_ambience._breather):
		sounding.append(_ambience._breather)
	for player in sounding:
		create_tween().tween_property(player, "volume_db", -60.0, HUSH_S)


func _exit_tree() -> void:
	_bank.cancel()
	_clear_effects()


## Souffles par seconde d'un corps éveillé au repos.
static func rest_rate(mass_kg: float) -> float:
	return REST_PER_MIN * pow(maxf(mass_kg, 0.05) * 1000.0, REST_POWER) / 60.0


## Ce que le sommeil retire au monde à cet instant de la nuit : plateau (dB), coupure (Hz),
## niveau (dB). Pure, pour la preuve.
static func muffle(night: float, cover: float, den: bool) -> Vector3:
	var top := smoothstep(DAWN_TOP.x, DAWN_TOP.y, night)
	var rest := smoothstep(DAWN_REST.x, DAWN_REST.y, night)
	if den:
		top *= DAWN_IN_DEN
		rest *= DAWN_IN_DEN
	var shelf: float = DEN["shelf"] if den else lerpf(BARE["shelf"], TREE["shelf"], cover)
	var hz: float = DEN["hz"] if den else lerpf(BARE["hz"], TREE["hz"], cover)
	var level: float = DEN["level"] if den else lerpf(BARE["level"], TREE["level"], cover)
	return Vector3(shelf * (1.0 - top), hz, level * (1.0 - rest))


func _process(delta: float) -> void:
	if _state == State.OFF:
		return
	_time += delta
	match _state:
		State.ASLEEP:
			# Une image très longue ne réveille personne.
			_unfed += minf(delta, 0.1)
			if _unfed > LOST_S:
				wake()
			else:
				_sleep(delta)
		State.WAKING:
			_rouse(delta)
		State.FADING:
			_apply_muffle(Vector3(0.0, _shelf_hz, 0.0), 1.0 - exp(-delta / FADE_S))
			if _is_open():
				_finish()


func _sleep(delta: float) -> void:
	_apply_muffle(muffle(_night, _cover, _den), 1.0 - exp(-delta / MUFFLE_S), CALLS_DB)
	_hold = maxf(_hold - delta, 0.0)
	if _time < SETTLE_S:
		return
	var deep := smoothstep(SETTLE_S, SETTLE_S + DROWSE_S, _time)
	var depth := lerpf(DEPTH_AWAKE, DEPTH_DEN if _den else DEPTH_OUT, deep) + COLD_DEPTH * _cold
	var rate := rest_rate(_mass) * lerpf(1.0, ASLEEP, deep) * (1.0 + COLD_HASTE * _cold)
	if not _den:
		# Avant le souffle : un bruit le retient dès cette image, sinon une inspiration partirait.
		_update_near(delta)
		_update_dawn(delta)
	_ambience.set_breath(rate, 0.0 if _hold > 0.0 else depth, _cold)


func _update_near(delta: float) -> void:
	var lulled: bool = _ambience._lull <= _ambience.LULL_DB
	_still = STILL_S if lulled else maxf(_still - delta, 0.0)
	_next_near -= delta
	if _next_near > 0.0 or _night > NEAR_UNTIL or not _lungs_empty():
		return
	_next_near = _rng.randf_range(NEAR_WAIT.x, NEAR_WAIT.y)
	if not _alive("life_rustle"):
		return
	var pan := _rng.randf_range(0.3, 0.7) * (1.0 if _rng.randf() < 0.5 else -1.0)
	var db := lerpf(NEAR_DB.x, NEAR_DB.y, _cover) + NEAR_STEP_DB * _nears
	if _still > 0.0:
		db += NEAR_LULL_DB
	var hz := lerpf(NEAR_HZ.x, NEAR_HZ.y, _cover) * pow(0.88, _nears)
	var pitch := _rng.randf_range(NEAR_PITCH.x, NEAR_PITCH.y)
	var player := _near("life_rustle", db, hz, pan, pitch)
	if player == null:
		return
	var full := player.volume_db
	player.volume_db = full - 24.0
	_rise = create_tween()
	_rise.tween_property(player, "volume_db", full, NEAR_RISE_S)
	_nears += 1
	_hold = _rng.randf_range(HOLD_S.x, HOLD_S.y)
	stirred.emit(pan)


## La pause après l'expiration : rien ne couvre le bruit, et le souffle retenu reprend là où il en
## était, par une inspiration.
func _lungs_empty() -> bool:
	return _ambience._breath_inward and not is_instance_valid(_ambience._breather)


## Les premiers petits oiseaux, un par un, avec les aigus qui reviennent.
func _update_dawn(delta: float) -> void:
	if _night < DAWN_TOP.x + 0.04:
		return
	_next_peep -= delta
	if _next_peep > 0.0:
		return
	_next_peep = _rng.randf_range(PEEP_WAIT.x, PEEP_WAIT.y)
	if not _alive("life_peep"):
		return
	var near := smoothstep(DAWN_TOP.x, 1.0, _night)
	var db := lerpf(PEEP_DB.x, PEEP_DB.y, near) + _rng.randf_range(-3.0, 0.0)
	_near(
		"life_peep",
		db,
		9000.0,
		_rng.randf_range(-0.8, 0.8),
		_rng.randf_range(PEEP_PITCH.x, PEEP_PITCH.y)
	)


## Une bête de cette sorte peut-elle sonner ici et maintenant ? La réponse est celle du monde.
func _alive(family: String) -> bool:
	if not _ambience.animals or float(_ambience.life_scale.get(family, 1.0)) <= 0.0:
		return false
	# Une bête nous a repérés : toute la petite vie se tait, et celle-ci avec elle.
	if maxf(_ambience._tension, _ambience._tension_goal) > _ambience.LIFE_TENSE:
		return false
	if _ambience._submerged >= 0.5 or _ambience._snow > _ambience.LIFE_SNOW:
		return false
	return float(_ambience.get("_rain")) < FOUL_RAIN and _ambience.wind_now() < FOUL_WIND


func _near(family: String, db: float, hz: float, pan: float, pitch: float) -> AudioStreamPlayer:
	var count: int = SOUNDS[family]
	var variant := (int(_last.get(family, -1)) + 1 + _rng.randi() % (count - 1)) % count
	_last[family] = variant
	_near_filter.cutoff_hz = hz
	_near_pan.pan = pan
	return Mix.shot(self, _bank.fetch("%s_%d" % [family, variant]), NEAR, db, pitch)


func _rouse(delta: float) -> void:
	var left := 1.0 - clampf(_time / float(_woke[2]), 0.0, 1.0)
	# Un réveil calme ne rend pas d'un coup les appels lointains ; un coup reçu, si.
	var calls := 0.0 if _woke == START_BREATH else CALLS_DB * left
	_apply_muffle(Vector3(0.0, _shelf_hz, 0.0), 1.0 - exp(-delta / _open_s), calls)
	var rate := rest_rate(_mass) * lerpf(1.0, float(_woke[0]), left)
	_ambience.set_breath(rate, float(_woke[1]) * sqrt(left), _cold)
	if _sigh and _lungs_empty():
		# Sans attendre la fin de la pause : elle dure plus que ce réveil chez un gros corps.
		_ambience._breath_left = 0.0
		_sigh = false
	if left <= 0.0 and _is_open():
		_finish()
		_rest()


## À un demi-décibel près, retirer les effets ne s'entend pas.
func _is_open() -> bool:
	return minf(_shelf_db, minf(_level_db, _calls_db)) > -0.5


func _finish() -> void:
	_state = State.OFF
	_shelf_db = 0.0
	_level_db = 0.0
	_calls_db = 0.0
	_clear_effects()


## Rend au monde ce que le sommeil a changé : le souffle, muet et à sa hauteur, et les accalmies.
func _rest() -> void:
	_ambience.set_breath(rest_rate(_mass), 0.0, 0.0)
	_ambience.breath_pitch = 1.0
	_ambience.lull_share = 1.0


## Glisse vers `goal` ; les effets n'existent que pendant le sommeil : le jour reste intact.
func _apply_muffle(goal: Vector3, t: float, calls := 0.0) -> void:
	_shelf_db = lerpf(_shelf_db, goal.x, t)
	_shelf_hz = goal.y
	_level_db = lerpf(_level_db, goal.z, t)
	for bus: StringName in [AIR, RIVER]:
		var pair := _effects(AudioServer.get_bus_index(bus), true)
		pair[0].cutoff_hz = _shelf_hz
		pair[0].gain = db_to_linear(_shelf_db / SHELF_DEPTH)
		pair[1].volume_db = _level_db
	_calls_db = lerpf(_calls_db, calls, t)
	for index in _call_buses():
		_effects(index, true)[1].volume_db = _calls_db


static func _call_buses() -> Array[int]:
	var found: Array[int] = []
	while AudioServer.get_bus_index(CALLS % found.size()) != -1:
		found.append(AudioServer.get_bus_index(CALLS % found.size()))
	return found


## Le plateau et le recul d'un bus, retrouvés par leur nom : l'ordre des effets n'est pas à nous.
static func _effects(index: int, make: bool) -> Array[AudioEffect]:
	var found: Array[AudioEffect] = []
	if index == -1:
		return found
	for i in AudioServer.get_bus_effect_count(index):
		if AudioServer.get_bus_effect(index, i).resource_name == EFFECT:
			found.append(AudioServer.get_bus_effect(index, i))
	if found.is_empty() and make:
		var shelf := AudioEffectHighShelfFilter.new()
		shelf.resonance = 0.6
		found = [shelf, AudioEffectAmplify.new()]
		for effect in found:
			effect.resource_name = EFFECT
			AudioServer.add_bus_effect(index, effect)
	return found


static func _clear_effects() -> void:
	var buses := _call_buses()
	for bus: StringName in [AIR, RIVER]:
		if AudioServer.get_bus_index(bus) != -1:
			buses.append(AudioServer.get_bus_index(bus))
	for index in buses:
		for i in range(AudioServer.get_bus_effect_count(index) - 1, -1, -1):
			if AudioServer.get_bus_effect(index, i).resource_name == EFFECT:
				AudioServer.remove_bus_effect(index, i)
