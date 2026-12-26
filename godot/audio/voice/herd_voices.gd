extends Node
## Les voix des troupeaux du monde ouvert (spec 024, règles 10 à 15). Une voix par espèce, tirée
## de son corps et de sa graine, et quatre appels : contact, alerte, fuite, menace. Les postures
## décident, ce nœud n'invente aucune conduite (`docs/son/voix-des-troupeaux.md`).
##   setup(world_seed)                une fois, après `add_child`
##   species(numero, entry)           quand sa peau commence à pousser : `HerdSim.body` (`seed`,
##                                    `mass_g`, `legs`, `habitat`, `recipe` ; facultatifs : `diet`,
##                                    `temperament`, et ce que rend `measures_of(plan)`)
##   follow(delta, orders, bodies, listener, night)   à chaque image : les fiches de `HerdSim.step`,
##                                    `bodies` : id -> place `Vector3` des bêtes posées et dessinées
##   moved(by)                        l'origine s'est rapprochée de `by` (m)
##   clear()                          voyage : tout le monde se tait sans clic

## Un appel décidé, puis un appel qui sonne (preuves).
signal called(kind: String, id: int)
signal voiced(kind: String, id: int, species: int)

const Body := preload("res://audio/voice/voice_body.gd")
const Synth := preload("res://audio/voice/voice_synth.gd")
const Form := preload("res://audio/voice/herd_form.gd")
const Mix := preload("res://audio/ambience/ambience_mix.gd")
const Buses := preload("res://audio/sound_buses.gd")
const Conductor := preload("res://audio/music/conductor.gd")

## `core_sim::herds::Posture`.
const GRAZE := 0
const WATCH := 1
const WALK := 2
const FLEE := 3
const THREATEN := 4
const CHARGE := 5
## `core_sim::fauna::Temperament` craintif : fuit ou ignore, même attaquée (`react`).
const FEARFUL := 0

const CONTACT := "contact"
const ALERT := "alert"
const FLIGHT := "flight"
const THREAT := "threat"
## Ordre de calcul : ce qu'on risque d'entendre d'abord.
const KINDS: Array[String] = [ALERT, FLIGHT, CONTACT, THREAT]
const VARIANTS := {CONTACT: 4, ALERT: 3, FLIGHT: 4, THREAT: 2}
const PRIORITY := {CONTACT: 0, ALERT: 2, FLIGHT: 2, THREAT: 3}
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
## `HerdSim.body.diet` (broute, petite proie, chasse, charogne, de tout) en part de chair.
const DIETS: Array[float] = [0.1, 0.35, 0.9, 0.75, 0.5]

const SLOTS := 4
const BUS := "WorldHerd%d"
## Portée (m) : ordinaire, et celle d'une très grosse bête (de 40 à 400 kg).
const REACH := Vector2(150.0, 250.0)
const NEAR_M := 6.0
## Perte (dB) par décade de distance.
const FALL_DB := 12.0
const CUTOFF := Vector2(8000.0, 1200.0)
const PAN := Vector2(0.75, 0.45)
const RAMP_DB_S := 300.0

const CONTACT_EVERY := Vector2(12.0, 40.0)
const NIGHT_SPACING := 2.5
const ANSWER_ODDS := 0.35
## Sans corps d'alerte dans `HerdSim` : voir `_attention`.
const LOOKOUT_M := 25.0
const LOOKOUT_SLACK_M := 0.7
const ONSET_S := 2.5
const ALERT_HOLD_S := 0.3
const ALERT_EVERY_S := 25.0
const ALERT_REARM_S := 6.0
const FLIGHT_REARM_S := 5.0
const THREAT_EVERY_S := 5.0
## Sans `group` dans les fiches : bêtes d'une espèce à moins de tant de mètres.
const GROUP_M := 40.0

var _rng := RandomNumberGenerator.new()
var _world_seed := 0
var _time := 0.0
## numéro -> {seed, mass_kg, reach, body, form, kinds} ; `kinds` : les appels rendus ou demandés.
var _species := {}
## numéro -> {appel -> [AudioStreamWAV]} ; partagé avec les fils, sous `_mutex`.
var _bank := {}
var _mutex := Mutex.new()
var _tasks: Array[int] = []
var _cancelled := false
var _beasts := {}
var _groups := {}
## Appels à venir : {at, kind, id, group}.
var _queue: Array[Dictionary] = []
var _slots: Array[Dictionary] = []
## "espèce appel" -> dernière variante jouée.
var _last := {}


func setup(world_seed: int) -> void:
	_world_seed = world_seed
	_rng.seed = hash("herd voices %d" % world_seed)
	Buses.ensure()
	for i in SLOTS:
		var bus := StringName(BUS % i)
		var filter := Mix.bus(bus)
		var index := AudioServer.get_bus_index(bus)
		AudioServer.set_bus_send(index, Buses.VOICE)
		if AudioServer.get_bus_effect_count(index) < 2:
			AudioServer.add_bus_effect(index, AudioEffectPanner.new())
		var player := AudioStreamPlayer.new()
		player.bus = bus
		add_child(player)
		var slot := {
			"player": player,
			"filter": filter,
			"pan": AudioServer.get_bus_effect(index, 1),
			"id": -1,
			"kind": "",
			"species": -1,
			"at": Vector3.ZERO,
			"leaving": false,
			"next": {},
			"gain": 0.0,
		}
		_slots.append(slot)


## Prépare la voix d'une espèce : le calcul part sur un fil, rien n'attend.
func species(number: int, entry: Dictionary) -> void:
	if entry.is_empty():
		return
	var own := int(entry.get("seed", number))
	if _species.has(number) and _species[number]["seed"] == own:
		return
	var body := body_of(entry)
	var mass: float = body.mass_kg
	var big := clampf(log(mass / 40.0) / log(10.0), 0.0, 1.0)
	var kinds := kinds_of(entry)
	_species[number] = {
		"seed": own,
		"mass_kg": mass,
		"reach": lerpf(REACH.x, REACH.y, big),
		"body": body,
		"form": Form.draw(own, body),
		"kinds": kinds,
	}
	_mutex.lock()
	_bank[number] = {}
	_mutex.unlock()
	_start_build(number, kinds)


## Les appels à préparer d'avance : une craintive ne menace jamais.
static func kinds_of(entry: Dictionary) -> Array[String]:
	var kinds := KINDS.duplicate()
	if int(entry.get("temperament", -1)) == FEARFUL:
		kinds.erase(THREAT)
	return kinds


## Ce que la voix lit d'un squelette (`locomotion/body_plan.gd`). Ajouté à l'entrée d'une espèce,
## avec `diet`, il évite de relire sa recette.
static func measures_of(plan: RefCounted) -> Dictionary:
	var neck := 0.0
	for i: int in plan.neck:
		neck += plan.bones[i].length()
	return {
		"neck_m": neck,
		"head_m": plan.bones[plan.head].length(),
		"wings": not plan.wings.is_empty(),
	}


## La voix d'une espèce, lue sur son corps.
static func body_of(entry: Dictionary) -> Body:
	var legs := int(entry.get("legs", 4))
	var measures := {"mass_kg": float(entry.get("mass_g", 20000)) / 1000.0, "legs": legs}
	var eats := int(entry.get("diet", -1))
	var recipe: PackedByteArray = entry.get("recipe", PackedByteArray())
	if eats >= 0 and entry.has_all(["neck_m", "head_m", "wings"]):
		for key: String in ["neck_m", "head_m", "wings"]:
			measures[key] = entry[key]
	elif not recipe.is_empty() and ClassDB.class_exists("CreatureBody"):
		var made: Object = ClassDB.instantiate("CreatureBody")
		if made.call("load", recipe):
			measures.merge(measures_of(load("res://locomotion/body_plan.gd").read(made)))
			if eats < 0:
				var able: Dictionary = made.call("capabilities")
				eats = 0 if int(able.get("diet", 1)) == 1 else 4
	measures["diet"] = DIETS[eats] if eats >= 0 and eats < DIETS.size() else 0.3
	var own := int(entry.get("seed", 0))
	return Body.from_body(measures, own, 0)


## Un appel prêt à jouer. Mêmes corps, forme, appel et numéro : mêmes échantillons.
static func render_call(
	body: Body, form: Dictionary, kind: String, index: int
) -> PackedFloat32Array:
	var voice: Body = body.copy()
	voice.ceiling_hz = CEILING_HZ[kind]
	voice.carrier_top = CARRIER_TOP_HZ
	voice.formant_scale *= Form.PLACES[form["place"]]
	voice.figure = Form.figure(form, kind, voice.mass_kg)
	# La seconde membrane d'une syrinx sonne au-dessus de la première.
	if voice.source == Body.Source.SYRINX:
		voice.ceiling_hz /= 1.4
	var base := voice.base_pitch()
	if base > KNEE_HZ:
		voice.tune *= KNEE_HZ * pow(base / KNEE_HZ, KNEE_POWER) / base
	var out := Synth.render(voice, "herd_" + kind, index)
	var before := 0.0
	for n in out.size():
		var x := out[n]
		out[n] = x - float(LIFT[kind]) * before
		before = x
	_fill_body(out)
	Synth._cut(out, TOP_HZ[kind], false)
	out = _trim(out)
	_level(out, LOUD_LUFS[kind])
	# Les fondus après le volume : l'arrondi des crêtes raidirait l'attaque.
	_fade(out, clampf(3.0 / voice.base_pitch(), FADE_IN_S, FADE_IN_MOST_S))
	return out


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


## Vrai quand tous les appels attendus de ces espèces sont calculés.
func is_ready() -> bool:
	_mutex.lock()
	var ready := _species.keys().all(
		func(number: int) -> bool:
			var kinds: Array[String] = _species[number]["kinds"]
			return kinds.all(func(kind: String) -> bool: return _bank[number].has(kind))
	)
	_mutex.unlock()
	return ready


func follow(
	delta: float, orders: Array[Dictionary], bodies: Dictionary, listener: Transform3D, night: float
) -> void:
	_time += delta
	var members := _read(orders, bodies)
	for key: Variant in members:
		_watch_group(key, members[key], bodies, night)
	for key: Variant in _groups.keys():
		if not members.has(key):
			_groups.erase(key)
	_speak(bodies, listener)
	_carry(delta, bodies, listener)


func moved(by: Vector3) -> void:
	for slot in _slots:
		slot["at"] -= by
	for beast: Dictionary in _beasts.values():
		beast["at"] -= by


## Voyage : les voix s'éteignent en fondu ; les espèces déjà calculées sont gardées.
func clear() -> void:
	_queue.clear()
	_groups.clear()
	_beasts.clear()
	for slot in _slots:
		slot["leaving"] = true
		slot["next"] = {}


## Voix qui sonnent, pour les preuves.
func voices() -> int:
	return _slots.filter(func(slot: Dictionary) -> bool: return slot["player"].playing).size()


func _exit_tree() -> void:
	_cancelled = true
	for task in _tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	_tasks.clear()


func _join_done() -> void:
	for i in range(_tasks.size() - 1, -1, -1):
		if WorkerThreadPool.is_task_completed(_tasks[i]):
			WorkerThreadPool.wait_for_task_completion(_tasks[i])
			_tasks.remove_at(i)


func _start_build(number: int, kinds: Array[String]) -> void:
	_join_done()
	var known: Dictionary = _species[number]
	# Une copie : `kinds` peut grandir pendant que le fil le parcourt.
	var work := _build.bind(number, known["body"], known["form"], kinds.duplicate())
	_tasks.append(WorkerThreadPool.add_task(work, false, "herd voice"))


func _build(number: int, body: Body, form: Dictionary, kinds: Array[String]) -> void:
	for kind in kinds:
		var made: Array[AudioStreamWAV] = []
		for i: int in VARIANTS[kind]:
			if _cancelled:
				return
			made.append(Synth.to_wav(render_call(body, form, kind, i)))
		_mutex.lock()
		_bank[number][kind] = made
		_mutex.unlock()


# --- Ce que disent les fiches ---


## Met à jour chaque bête et rend les groupes : clé -> ids.
func _read(orders: Array[Dictionary], bodies: Dictionary) -> Dictionary:
	var members := {}
	var seen := {}
	for order in orders:
		var id: int = order["id"]
		seen[id] = true
		var posture: int = order["posture"]
		var fresh := not _beasts.has(id)
		if fresh:
			_beasts[id] = {
				"posture": posture,
				"since": -INF,
				"threat_at": -INF,
				"species": int(order["species"]),
				"at": Vector3.ZERO,
				"group": null,
			}
		var beast: Dictionary = _beasts[id]
		var was: int = beast["posture"]
		if posture != was:
			beast["since"] = _time
		beast["posture"] = posture
		beast["seed"] = int(order.get("seed", id))
		beast["gaze"] = order.get("gaze")
		beast["mm"] = order.get("at")
		beast["wary"] = order.get("wary")
		if bodies.has(id):
			beast["at"] = bodies[id]
		var pressing := posture == THREATEN or posture == CHARGE
		var pressed := not fresh and (was == THREATEN or was == CHARGE)
		if pressing and not pressed and _time - beast["threat_at"] > THREAT_EVERY_S:
			beast["threat_at"] = _time
			_call(0.0, THREAT, id)
		var key: Variant = order.get("group")
		if key == null:
			key = _cluster(id, beast, bodies)
		beast["group"] = key
		if not members.has(key):
			members[key] = []
		members[key].append(id)
	for id: int in _beasts.keys():
		if not seen.has(id):
			_beasts.erase(id)
	return members


## Sans `group` : rejoint le groupe d'une voisine de son espèce, et y reste.
func _cluster(id: int, beast: Dictionary, bodies: Dictionary) -> Variant:
	if beast["group"] != null:
		return beast["group"]
	for other: int in _beasts:
		var near: Dictionary = _beasts[other]
		if other == id or near["group"] == null or near["species"] != beast["species"]:
			continue
		if not bodies.has(id) or near["at"].distance_to(beast["at"]) < GROUP_M:
			return near["group"]
	return "alone %d" % id


## La part du groupe qui fixe quelque chose. Avec `wary` dans les fiches, c'est dit : on compte.
## Sinon : Au calme une tête au moins est levée et elles se
## relaient : chacune regarde alors à `LOOKOUT_M` devant elle, au hasard. Une alerte, elle, tourne
## les têtes vers le joueur. Sans aucun `gaze`, seules comptent les têtes levées à l'instant.
func _attention(ids: Array) -> int:
	if ids.any(func(id: int) -> bool: return _beasts[id]["wary"] != null):
		return ids.filter(func(id: int) -> bool: return _beasts[id]["wary"] == true).size()
	var told := ids.any(func(id: int) -> bool: return _beasts[id]["gaze"] != null)
	var count := 0
	for id: int in ids:
		var beast: Dictionary = _beasts[id]
		if beast["posture"] != WATCH:
			continue
		if not told:
			count += int(_time - float(beast["since"]) < ONSET_S)
		elif beast["gaze"] != null and beast["mm"] != null:
			var far := Vector2(beast["gaze"] - beast["mm"]).length() / 1000.0
			count += int(absf(far - LOOKOUT_M) > LOOKOUT_SLACK_M)
	return count


func _watch_group(key: Variant, ids: Array, bodies: Dictionary, night: float) -> void:
	var fleeing := ids.filter(func(id: int) -> bool: return _beasts[id]["posture"] == FLEE)
	var attentive := _attention(ids)
	# Sans regard pour trancher, il faut tout le groupe.
	var told := ids.any(
		func(id: int) -> bool: return _beasts[id]["gaze"] != null or _beasts[id]["wary"] != null
	)
	var most: bool = ids.size() > 1 and attentive * 2 > (ids.size() if told else ids.size() * 2 - 1)
	if not _groups.has(key):
		# Un groupe qui s'éveille déjà en alerte ou en fuite ne crie pas.
		_groups[key] = {
			"alert_armed": not most,
			"alert_at": -INF,
			"held": 0.0,
			"loose": 0.0,
			"flight_armed": fleeing.is_empty(),
			"fled_at": -INF,
			"contact_at": _time + _rng.randf_range(4.0, CONTACT_EVERY.y),
			"was": _time,
		}
	var group: Dictionary = _groups[key]
	var step: float = _time - group["was"]
	group["was"] = _time
	var posed := ids.filter(func(id: int) -> bool: return bodies.has(id))
	if not fleeing.is_empty():
		group["fled_at"] = _time
		var running := fleeing.filter(func(id: int) -> bool: return bodies.has(id))
		if group["flight_armed"] and not running.is_empty():
			group["flight_armed"] = false
			_hush(ids, [ALERT, CONTACT])
			var wait := 0.0
			for i in mini(clampi(1 + ids.size() / 3, 1, 3), running.size()):
				var pick: int = running.pop_at(_rng.randi_range(0, running.size() - 1))
				_call(wait, FLIGHT, pick)
				wait += _rng.randf_range(0.22, 0.5)
	elif _time - float(group["fled_at"]) > FLIGHT_REARM_S:
		group["flight_armed"] = true
	# Alerte : une par groupe, sur la majorité, avec de la mémoire.
	group["held"] = group["held"] + step if most else 0.0
	group["loose"] = 0.0 if most else group["loose"] + step
	if group["loose"] > ALERT_REARM_S:
		group["alert_armed"] = true
	var calm: bool = fleeing.is_empty() and _time - float(group["fled_at"]) > FLIGHT_REARM_S
	if most and group["held"] >= ALERT_HOLD_S and group["alert_armed"]:
		group["alert_armed"] = false
		var fresh: bool = _time - float(group["alert_at"]) > ALERT_EVERY_S
		if calm and fresh and not posed.is_empty():
			group["alert_at"] = _time
			_call(0.0, ALERT, posed[_rng.randi_range(0, posed.size() - 1)])
	_keep_touch(group, ids, posed, calm and not most, night)


## Au calme, un contact de loin en loin, parfois une réponse.
func _keep_touch(group: Dictionary, ids: Array, posed: Array, calm: bool, night: float) -> void:
	if _time < float(group["contact_at"]):
		return
	var spacing := lerpf(1.0, NIGHT_SPACING, clampf(night, 0.0, 1.0))
	group["contact_at"] = _time + _rng.randf_range(CONTACT_EVERY.x, CONTACT_EVERY.y) * spacing
	var quiet := ids.all(func(id: int) -> bool: return _beasts[id]["posture"] <= WALK)
	if not calm or not quiet or posed.is_empty():
		return
	var first: int = posed[_rng.randi_range(0, posed.size() - 1)]
	_call(0.0, CONTACT, first)
	var others := posed.filter(func(id: int) -> bool: return id != first)
	if not others.is_empty() and _rng.randf() < ANSWER_ODDS:
		var answer: int = others[_rng.randi_range(0, others.size() - 1)]
		_call(_rng.randf_range(0.8, 1.9), CONTACT, answer)


func _call(wait: float, kind: String, id: int) -> void:
	_queue.append({"at": _time + wait, "kind": kind, "id": id})
	called.emit(kind, id)


func _hush(ids: Array, kinds: Array) -> void:
	_queue = _queue.filter(
		func(call: Dictionary) -> bool: return not (call["id"] in ids and call["kind"] in kinds)
	)


# --- Sonner ---


## Lance les appels dus, la menace d'abord.
func _speak(bodies: Dictionary, listener: Transform3D) -> void:
	var due := _queue.filter(func(call: Dictionary) -> bool: return call["at"] <= _time)
	if due.is_empty():
		return
	_queue = _queue.filter(func(call: Dictionary) -> bool: return call["at"] > _time)
	due.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool: return PRIORITY[a["kind"]] > PRIORITY[b["kind"]]
	)
	for call in due:
		var id: int = call["id"]
		if not _beasts.has(id) or not bodies.has(id):
			continue
		var number: int = _beasts[id]["species"]
		var at: Vector3 = bodies[id]
		if not _species.has(number) or listener.origin.distance_to(at) >= _species[number]["reach"]:
			continue
		var stream := _pick(number, call["kind"])
		if stream == null:
			continue
		var slot := _free_slot(PRIORITY[call["kind"]], id)
		if slot.is_empty():
			continue
		var next := {"stream": stream, "kind": call["kind"], "id": id, "species": number, "at": at}
		if slot["player"].playing:
			slot["leaving"] = true
			slot["next"] = next
		else:
			_start(slot, next, listener)
		Conductor.heard_call(call["kind"], listener.origin.distance_to(at))
		voiced.emit(call["kind"], id, number)


## Une variante au hasard, jamais la précédente. Null tant que le calcul n'est pas fini. Un appel
## qu'on n'avait pas préparé part au calcul : il sonnera la fois suivante.
func _pick(number: int, kind: String) -> AudioStreamWAV:
	_mutex.lock()
	var made: Array = _bank[number].get(kind, [])
	_mutex.unlock()
	if made.is_empty():
		var kinds: Array[String] = _species[number]["kinds"]
		if kind not in kinds:
			kinds.append(kind)
			_start_build(number, [kind])
		return null
	var key := "%d %s" % [number, kind]
	var last: int = _last.get(key, -1)
	var index := _rng.randi_range(0, made.size() - (2 if last >= 0 else 1))
	if last >= 0 and index >= last:
		index += 1
	_last[key] = index
	return made[index]


## Une voix libre, ou la moins prioritaire si l'appel passe devant ; vide sinon.
func _free_slot(rank: int, id: int) -> Dictionary:
	var found := {}
	var lowest := rank
	for slot in _slots:
		var held: String = slot["kind"]
		if not slot["next"].is_empty():
			held = slot["next"]["kind"]
		var busy: bool = slot["player"].playing or not slot["next"].is_empty()
		# Une bête n'a qu'une gorge.
		if busy and slot["id"] == id:
			return slot if PRIORITY.get(held, 0) < rank else {}
		if not busy:
			found = slot
			lowest = -1
		elif PRIORITY.get(held, 0) < lowest:
			found = slot
			lowest = PRIORITY[held]
	return found


func _start(slot: Dictionary, next: Dictionary, listener: Transform3D) -> void:
	for key: String in ["kind", "id", "species", "at"]:
		slot[key] = next[key]
	slot["leaving"] = false
	slot["next"] = {}
	var player: AudioStreamPlayer = slot["player"]
	player.stream = next["stream"]
	var own := posmod(hash(_beasts.get(next["id"], {}).get("seed", next["id"])), 1000)
	player.pitch_scale = 0.96 + 0.00008 * own
	_place(slot, listener, 1.0)
	player.volume_db = slot["gain"]
	player.play()


## Suit la bête, et mène chaque voix qui s'en va jusqu'au silence.
func _carry(delta: float, bodies: Dictionary, listener: Transform3D) -> void:
	for slot in _slots:
		var player: AudioStreamPlayer = slot["player"]
		var id: int = slot["id"]
		if player.playing and not slot["leaving"]:
			if bodies.has(id) and _beasts.has(id):
				slot["at"] = bodies[id]
			else:
				slot["leaving"] = true
			_place(slot, listener, 1.0 - exp(-delta * 10.0))
			player.volume_db = move_toward(player.volume_db, slot["gain"], RAMP_DB_S * delta)
		if slot["leaving"]:
			player.volume_db -= RAMP_DB_S * delta
			if not player.playing or player.volume_db < -60.0:
				player.stop()
				slot["leaving"] = false
				if not slot["next"].is_empty():
					_start(slot, slot["next"], listener)


## Plus faible et plus sourde au loin, du côté de la bête.
func _place(slot: Dictionary, listener: Transform3D, t: float) -> void:
	var reach: float = _species[slot["species"]]["reach"]
	var to: Vector3 = slot["at"] - listener.origin
	var far := clampf(to.length() / reach, 0.0, 1.0)
	slot["gain"] = level_db(to.length(), reach)
	var side := to.normalized().dot(listener.basis.x) if to.length() > 0.01 else 0.0
	var pan := side * lerpf(PAN.x, PAN.y, far) * smoothstep(1.0, 8.0, to.length())
	var cutoff: float = CUTOFF.x * pow(CUTOFF.y / CUTOFF.x, sqrt(far))
	var filter: AudioEffectLowPassFilter = slot["filter"]
	var panner: AudioEffectPanner = slot["pan"]
	filter.cutoff_hz = lerpf(filter.cutoff_hz, cutoff, t)
	panner.pan = lerpf(panner.pan, pan, t)


static func level_db(metres: float, reach: float) -> float:
	var fall := -FALL_DB * log(maxf(metres, NEAR_M) / NEAR_M) / log(10.0)
	var edge := 1.0 - smoothstep(0.55 * reach, reach, metres)
	return maxf(fall + linear_to_db(maxf(edge, 0.001)), -80.0)
