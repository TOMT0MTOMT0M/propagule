extends Node
## Les voix des troupeaux du monde ouvert (spec 024, règles 10 à 15). Une voix par espèce, tirée
## de son corps et de sa graine, et quatre appels : contact, alerte, fuite, menace. Les postures
## décident, ce nœud n'invente aucune conduite (`docs/son/voix-des-troupeaux.md`).
##   setup(world_seed)                une fois, après `add_child`
##   species(numero, entry)           quand une espèce est prête : `HerdSim.body` (`seed`, `mass_g`,
##                                    `legs`, `habitat`, `recipe` ; facultatifs : `diet`,
##                                    `temperament`, et ce que rend `measures_of(plan)`)
##   follow(delta, orders, bodies, listener, night)   à chaque image : les fiches de `HerdSim.step`,
##                                    `bodies` : id -> place `Vector3` des bêtes posées et dessinées
##   moved(by)                        l'origine s'est rapprochée de `by` (m)
##   clear()                          voyage : tout le monde se tait sans clic
## Ce qu'une bête répond (`gestures_reply.gd`) ; le jeu dit l'issue, aucune conduite ne change :
##   bitten(by, on, issue)            une morsure, à l'instant du choc : `issue` est un numéro de
##                                    `Bite` ; `by` et `on` : numéros de bêtes (le joueur, ou
##                                    personne : tout autre nombre)
##   answer(id, issue, gap, wear)     le joueur s'est montré : &"yield", &"waver", &"charge" ;
##                                    `gap` de -2 à 2 (force de la bête), `wear` de 0 à 1
##   prepare_answers(numero)          calcule ces trois voix-là ; sans quoi la première manque
## Synthèse : `herd_render.gd`.

## Un appel décidé, puis un appel qui sonne (preuves).
signal called(kind: String, id: int)
signal voiced(kind: String, id: int, species: int)

## `core_sim::hunt::Outcome`, mêmes numéros.
enum Bite { MISSED, TOUGH, WOUNDED, KILLED, STRUGGLING }

const Body := preload("res://audio/voice/voice_body.gd")
const Synth := preload("res://audio/voice/voice_synth.gd")
const Form := preload("res://audio/voice/herd_form.gd")
const Reply := preload("res://audio/voice/gestures_reply.gd")
const Render := preload("res://audio/voice/herd_render.gd")
const Mix := preload("res://audio/ambience/ambience_mix.gd")
const Buses := preload("res://audio/sound_buses.gd")
const Conductor := preload("res://audio/music/conductor.gd")
const Members := preload("res://audio/voice/herd_members.gd")

## `core_sim::herds::Posture`.
const GRAZE := 0
const WATCH := Members.WATCH
const WALK := 2
const FLEE := Members.FLEE
const THREATEN := 4
const CHARGE := 5
## Une carcasse reste dans les fiches : elle ne compte plus dans son groupe.
const DOWN := 7
## `core_sim::fauna::Temperament` craintif : fuit ou ignore, même attaquée (`react`).
const FEARFUL := 0

const CONTACT := Render.CONTACT
const ALERT := Render.ALERT
const FLIGHT := Render.FLIGHT
const THREAT := Render.THREAT
## Ordre de calcul : ce qu'on risque d'entendre d'abord.
const KINDS: Array[String] = [ALERT, FLIGHT, CONTACT, THREAT]
const VARIANTS := {CONTACT: 4, ALERT: 3, FLIGHT: 4, THREAT: 2}
const PRIORITY := {CONTACT: 0, ALERT: 2, FLIGHT: 2, THREAT: 3}
## Distance (m) sous laquelle les voix de la morsure d'une espèce se calculent. Une bête ne répond
## qu'à 20 m au plus : le reste est le temps du calcul.
const PREPARE_M := 60.0
## Bêtes d'une même espèce qui répondent à la fois.
const ANSWERING_MOST := 2
## Une seconde morsure avant cette durée rouvre la plaie (`vitals::WOUND`).
const WOUND_S := 60.0
## Silence (s) entre le choc et la voix, pour laisser les mâchoires s'entendre : tuée, leur bruit
## tient 250 ms dans la bande de la voix ; blessée, la place est libre après 80 ms.
const AFTER_BITE_S := {
	Reply.HURT: 0.08,
	Reply.REOPENED: 0.08,
	Reply.STRUGGLE: 0.12,
	Reply.HUFF: 0.3,
	Reply.DEATH: 0.32,
}
## Une bête sortie des fiches garde sa place le temps de son dernier souffle.
const GONE_S := 3.0
## Une annonce (menace, charge) dont la gorge est prise attend, puis s'abandonne passé ce retard
## (s) : elle doit précéder le départ, 1,6 s après la posture.
const LATE_MOST_S := 1.0
## Fils qui calculent des voix à la fois, toutes espèces confondues.
const BUILDERS := 2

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
## numéro -> {seed, mass_kg, reach, body, form, temperament, kinds, bank}. `kinds` : les voix
## rendues ou demandées ; `bank` : {appel -> [AudioStreamWAV]}, partagé avec les fils, sous
## `_mutex`.
var _species := {}
## Espèces dont aucune bête n'a encore été à portée de morsure : numéro -> vrai.
var _far := {}
## Voix à calculer, {known, kind, turn}, et fils au travail : sous `_mutex` aussi.
var _jobs: Array[Dictionary] = []
var _builders := 0
var _mutex := Mutex.new()
var _tasks: Array[int] = []
var _cancelled := false
## id -> Beast.
var _beasts := {}
## Clé de groupe -> Crowd, et clé -> {contact_at : heure du prochain contact}.
var _crowds := {}
var _groups := {}
## Groupes de l'image, dans l'ordre où leur première bête vivante se présente.
var _awake: Array[Members.Crowd] = []
## Bêtes de l'image, dans l'ordre des fiches ; `_stale` : à relire en entier.
var _row: Array[Members.Beast] = []
var _stale := true
var _frame := 0
## Faux quand aucune voix ne sonne ni ne s'en va : rien à suivre.
var _sounding := false
## Appels à venir : {at, kind, id, group}.
var _queue: Array[Dictionary] = []
var _slots: Array[Dictionary] = []
## "espèce appel" -> dernière variante jouée.
var _last := {}
## Tirage à part, pour choisir la prise d'une réponse. Un appel ordinaire qu'une réponse fait taire
## ne tire pas la sienne : les tirages suivants en sont décalés.
var _reply_rng := RandomNumberGenerator.new()
## id -> instant de la dernière plaie ; id -> instant de la mort ; id -> Beast sortie des
## fiches.
var _wounds := {}
var _dead := {}
var _gone := {}


func setup(world_seed: int) -> void:
	_world_seed = world_seed
	_rng.seed = hash("herd voices %d" % world_seed)
	_reply_rng.seed = hash("herd replies %d" % world_seed)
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
			"soft": 0.0,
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
	_mutex.lock()
	_jobs = _jobs.filter(
		func(job: Dictionary) -> bool: return not is_same(job["known"], _species.get(number))
	)
	_mutex.unlock()
	var none: Array[String] = []
	_species[number] = {
		"seed": own,
		"mass_kg": mass,
		"reach": lerpf(REACH.x, REACH.y, big),
		"body": body,
		"form": Form.draw(own, body),
		"kinds": none,
		"temperament": int(entry.get("temperament", -1)),
		"bank": {},
	}
	_far[number] = true
	_want(number, kinds_of(entry))


## Les voix de `answer`, à demander quand le joueur peut se montrer à cette espèce.
func prepare_answers(number: int) -> void:
	_want(number, _replies(number, false))


## Les appels à préparer d'avance : une craintive ne menace jamais.
static func kinds_of(entry: Dictionary) -> Array[String]:
	var kinds := KINDS.duplicate()
	if int(entry.get("temperament", -1)) == FEARFUL:
		kinds.erase(THREAT)
	return kinds


## Les réponses d'un tempérament : une craintive ne menace ni ne charge jamais, même à moitié, et
## reste muette quand la morsure glisse sur elle.
static func replies_of(temperament: int) -> Array[String]:
	var kinds := Reply.KINDS.duplicate()
	if temperament == FEARFUL:
		for kind: String in [Reply.CHARGE, Reply.WAVER, Reply.HUFF]:
			kinds.erase(kind)
	return kinds


## Celles de la morsure, ou celles de `answer`.
func _replies(number: int, bite: bool) -> Array[String]:
	var kinds: Array[String] = []
	for kind in replies_of(_species[number]["temperament"]):
		if (kind in Reply.BITE_KINDS) == bite:
			kinds.append(kind)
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


## Vrai quand tous les appels attendus de ces espèces sont calculés.
func is_ready() -> bool:
	return _species.keys().all(func(number: int) -> bool: return _is_made(number, KINDS))


## Vrai quand les réponses demandées pour cette espèce sont calculées ; faux si aucune ne l'est.
func replies_ready(number: int) -> bool:
	var known: Dictionary = _species.get(number, {"kinds": []})
	var asked: bool = known["kinds"].any(func(kind: String) -> bool: return kind in Reply.KINDS)
	return asked and _is_made(number, Reply.KINDS)


## Parmi ces voix, celles qu'on a demandées sont-elles toutes là ?
func _is_made(number: int, among: Array[String]) -> bool:
	var known: Dictionary = _species[number]
	_mutex.lock()
	var made: bool = known["kinds"].all(
		func(kind: String) -> bool: return kind not in among or known["bank"].has(kind)
	)
	_mutex.unlock()
	return made


func follow(
	delta: float, orders: Array[Dictionary], bodies: Dictionary, listener: Transform3D, night: float
) -> void:
	var was := _time
	_time += delta
	for call in _queue:
		if call.has("after"):
			call["at"] = _time + call["after"]
			call.erase("after")
	if not _is_same(orders, bodies):
		_read(orders, bodies)
	_forget_old()
	_prepare_near(listener)
	for crowd in _awake:
		_watch_group(crowd, orders, _time - was, night)
	if _crowds.size() > _awake.size():
		for key: Variant in _crowds.keys():
			if _crowds[key].seen != _frame:
				_crowds.erase(key)
				_groups.erase(key)
	_speak(bodies, listener)
	_carry(delta, bodies, listener)


func moved(by: Vector3) -> void:
	for slot in _slots:
		slot["at"] -= by
		if not slot["next"].is_empty():
			slot["next"]["at"] -= by
	for beast: Members.Beast in _beasts.values() + _gone.values():
		beast.at -= by


## Voyage : les voix s'éteignent en fondu ; les espèces déjà calculées sont gardées.
func clear() -> void:
	_queue.clear()
	_groups.clear()
	_crowds.clear()
	_awake.clear()
	_stale = true
	_beasts.clear()
	_gone.clear()
	_wounds.clear()
	_dead.clear()
	_sounding = true
	for slot in _slots:
		slot["leaving"] = true
		slot["next"] = {}


## Une morsure. Rien pour le joueur ni pour une bête inconnue.
func bitten(by: int, on: int, issue: int) -> void:
	# Une gueule qui se ferme ne crie plus, sauf le dernier souffle.
	if not _dead.has(by):
		_silence(by)
	if issue == Bite.MISSED or _dead.has(on):
		return
	match issue:
		Bite.TOUGH:
			_reply(on, Reply.HUFF)
		Bite.STRUGGLING:
			_reply(on, Reply.STRUGGLE)
		Bite.WOUNDED:
			var again: bool = _time - float(_wounds.get(on, -INF)) < WOUND_S
			_wounds[on] = _time
			_silence(on)
			_reply(on, Reply.REOPENED if again else Reply.HURT)
		Bite.KILLED:
			_silence(on)
			_reply(on, Reply.DEATH)
			_dead[on] = _time
			_stale = true
			_wounds.erase(on)


## Ce que fait une bête quand le joueur se montre. À appeler au premier pas de l'annonce pour la
## charge : la voix tombe `Reply.CHARGE_END_S` plus tard, juste avant le départ.
func answer(id: int, issue: StringName, gap: int = 0, wear: float = 0.0) -> void:
	var kind := String(issue)
	if kind not in [Reply.YIELD, Reply.WAVER, Reply.CHARGE]:
		push_error("herd voices: unknown answer %s" % issue)
		return
	var soft := 0.0
	if kind != Reply.CHARGE:
		soft = Reply.GAP_DB * clampi(gap, -2, 2) + Reply.WEAR_DB * clampf(wear, 0.0, 1.0)
	_reply(id, kind, soft)


func _reply(id: int, kind: String, soft: float = 0.0) -> void:
	var beast := _known(id)
	if beast == null or _dead.has(id) or not _species.has(beast.species):
		return
	if kind not in replies_of(_species[beast.species]["temperament"]):
		return
	# Deux gueules dans la même image : l'effort n'efface pas le cri de blessée.
	var lighter := (KINDS + Reply.KINDS).filter(
		func(other: String) -> bool: return _weight(other) <= _weight(kind)
	)
	_hush([id], lighter)
	# L'heure est posée par `follow`, une fois l'horloge à l'image du choc.
	var after: float = AFTER_BITE_S.get(kind, 0.0)
	_queue.append({"at": INF, "after": after, "kind": kind, "id": id, "soft": soft})
	called.emit(kind, id)


## Ce que cette bête disait s'éteint, et ce qu'elle allait dire est oublié.
func _silence(id: int) -> void:
	for slot in _slots:
		if not slot["next"].is_empty() and slot["next"]["id"] == id:
			slot["next"] = {}
		if slot["id"] == id and slot["player"].playing:
			slot["leaving"] = true
	_hush([id], KINDS + Reply.KINDS)


func _known(id: int) -> Members.Beast:
	return _beasts.get(id, _gone.get(id))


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


## Demande ces voix, une seule fois chacune.
func _want(number: int, kinds: Array[String]) -> void:
	_join_done()
	var known: Dictionary = _species[number]
	_mutex.lock()
	for kind in kinds:
		if kind not in known["kinds"]:
			known["kinds"].append(kind)
			_jobs.append({"known": known, "kind": kind, "turn": _turn(kind)})
	var more := clampi(_jobs.size(), 0, BUILDERS - _builders)
	_builders += more
	_mutex.unlock()
	for i in more:
		_tasks.append(WorkerThreadPool.add_task(_build, false, "herd voice"))


## Les appels d'origine de toutes les espèces d'abord, l'alerte en tête ; puis la morsure.
static func _turn(kind: String) -> int:
	return KINDS.find(kind) if kind in KINDS else KINDS.size() + Reply.KINDS.find(kind)


## Les voix de la morsure, dès qu'une bête de l'espèce est assez près.
func _prepare_near(listener: Transform3D) -> void:
	if _far.is_empty():
		return
	var ear := listener.origin
	for beast: Members.Beast in _beasts.values():
		if not beast.here or beast.posture == DOWN or not _far.has(beast.species):
			continue
		if ear.distance_to(beast.at) < PREPARE_M:
			_far.erase(beast.species)
			_want(beast.species, _replies(beast.species, true))


## Un fil : la voix la plus pressée, puis la suivante, jusqu'à la dernière.
func _build() -> void:
	while true:
		_mutex.lock()
		if _cancelled or _jobs.is_empty():
			_builders -= 1
			_mutex.unlock()
			return
		var first := 0
		for i in _jobs.size():
			if int(_jobs[i]["turn"]) < int(_jobs[first]["turn"]):
				first = i
		var job: Dictionary = _jobs.pop_at(first)
		_mutex.unlock()
		var made := _takes(job["known"], job["kind"])
		_mutex.lock()
		job["known"]["bank"][job["kind"]] = made
		_mutex.unlock()


func _takes(known: Dictionary, kind: String) -> Array[AudioStreamWAV]:
	var made: Array[AudioStreamWAV] = []
	var body: Body = known["body"]
	var form: Dictionary = known["form"]
	var replies := kind in Reply.KINDS
	for i: int in Reply.VARIANTS[kind] if replies else VARIANTS[kind]:
		if _cancelled:
			break
		var samples: PackedFloat32Array
		if replies:
			samples = Render.render_reply(body, form, known["temperament"], kind, i)
		else:
			samples = Render.render_call(body, form, kind, i)
		made.append(Synth.to_wav(samples))
	return made


# --- Ce que disent les fiches ---


## Vrai si ces fiches disent la même chose qu'à l'image d'avant : mêmes bêtes, dans le même ordre,
## mêmes groupes, postures et regards, mêmes corps. Seules les places ont pu changer, et elles sont
## relues ici. C'est le cas de presque toutes les images : les comptes des groupes tiennent alors.
func _is_same(orders: Array[Dictionary], bodies: Dictionary) -> bool:
	if _stale or orders.size() != _row.size():
		return false
	var i := 0
	for order in orders:
		var beast := _row[i]
		i += 1
		var id: int = order["id"]
		var at: Variant = bodies.get(id)
		if id != beast.id or order["posture"] != beast.posture or (at != null) != beast.here:
			return false
		if beast.here:
			beast.at = at
		var key: Variant = order.get("group")
		var wary: Variant = order.get("wary")
		if key != null and not is_same(key, beast.group) or wary != beast.wary:
			return false
		if wary == null and (order.get("gaze") != null) != beast.told:
			return false
	return true


## Met à jour chaque bête, et compte chaque groupe : `_awake`.
func _read(orders: Array[Dictionary], bodies: Dictionary) -> void:
	_frame += 1
	_awake.clear()
	_row.clear()
	_stale = false
	for order in orders:
		var id: int = order["id"]
		var posture: int = order["posture"]
		var beast: Members.Beast = _beasts.get(id)
		if beast == null:
			beast = Members.Beast.new(order)
			_beasts[id] = beast
		_row.append(beast)
		beast.seen = _frame
		var at: Variant = bodies.get(id)
		beast.here = at != null
		if beast.here:
			beast.at = at
			beast.placed = true
		var dead := _dead.has(id)
		var was := beast.posture
		if posture != was or beast.fresh:
			_turn_to(beast, posture, dead)
		beast.wary = order.get("wary")
		beast.told = order.get("gaze") != null
		var key: Variant = order.get("group")
		beast.group = _cluster(beast) if key == null else key
		if posture == DOWN or dead:
			beast.crowd = null
			# Tombée sans morsure annoncée : elle se tait aussi.
			if was != DOWN and not dead:
				_silence(id)
			continue
		_count(beast)
	_let_go()


## Une bête vivante de plus dans son groupe.
func _count(beast: Members.Beast) -> void:
	var crowd: Members.Crowd = _crowds.get(beast.group)
	if crowd == null:
		crowd = Members.Crowd.new()
		crowd.key = beast.group
		_crowds[crowd.key] = crowd
	if crowd.seen != _frame:
		crowd.restart(_frame)
		_awake.append(crowd)
	crowd.add(beast)


## Une posture neuve. Celle d'une bête inconnue l'est aussi : elle peut arriver en menaçant.
func _turn_to(beast: Members.Beast, posture: int, dead: bool) -> void:
	var pressed := not beast.fresh and _is_pressing(beast.posture)
	if posture != beast.posture:
		beast.since = _time
		beast.posture = posture
	beast.fresh = false
	if not _is_pressing(posture) or pressed or dead:
		return
	if _time - beast.threat_at > THREAT_EVERY_S:
		beast.threat_at = _time
		_call(0.0, THREAT, beast.id)


## Les bêtes sorties des fiches : gardées un moment si elles ont eu un corps.
func _let_go() -> void:
	for id: int in _beasts.keys():
		var beast: Members.Beast = _beasts[id]
		if beast.seen == _frame:
			continue
		if beast.placed:
			beast.left = _time
			_gone[id] = beast
		_beasts.erase(id)


## Départs, plaies et morts trop anciens.
func _forget_old() -> void:
	if not _gone.is_empty():
		for id: int in _gone.keys():
			if _time - float(_gone[id].left) > GONE_S:
				_gone.erase(id)
	if not _wounds.is_empty():
		for id: int in _wounds.keys():
			if _time - float(_wounds[id]) > WOUND_S:
				_wounds.erase(id)
	if not _dead.is_empty():
		for id: int in _dead.keys():
			var lies: bool = _beasts.has(id) and _beasts[id].posture == DOWN
			if _time - float(_dead[id]) > GONE_S and not lies:
				_dead.erase(id)
				_stale = true


## Sans `group` : rejoint le groupe d'une voisine de son espèce, et y reste.
func _cluster(beast: Members.Beast) -> Variant:
	if beast.group != null:
		return beast.group
	for near: Members.Beast in _beasts.values():
		if near == beast or near.group == null or near.species != beast.species:
			continue
		if not beast.here or near.at.distance_to(beast.at) < GROUP_M:
			return near.group
	return "alone %d" % beast.id


## La part du groupe qui fixe quelque chose. Avec `wary` dans les fiches, c'est dit : on compte.
## Sinon : au calme une tête au moins est levée et elles se relaient, chacune regarde alors à
## `LOOKOUT_M` devant elle, au hasard. Une alerte, elle, tourne les têtes vers le joueur. Sans aucun
## `gaze`, seules comptent les têtes levées à l'instant.
func _attention(crowd: Members.Crowd, orders: Array[Dictionary]) -> int:
	if crowd.minded or crowd.watching == 0:
		return crowd.wary
	var count := 0
	for order in orders:
		var beast: Members.Beast = _beasts[order["id"]]
		if beast.crowd != crowd or beast.posture != WATCH:
			continue
		var gaze: Variant = order.get("gaze")
		var at: Variant = order.get("at")
		if not crowd.told:
			count += int(_time - beast.since < ONSET_S)
		elif gaze != null and at != null:
			var far := Vector2(gaze - at).length() / 1000.0
			count += int(absf(far - LOOKOUT_M) > LOOKOUT_SLACK_M)
	return count


func _watch_group(
	crowd: Members.Crowd, orders: Array[Dictionary], step: float, night: float
) -> void:
	var fleeing := crowd.fleeing > 0
	var attentive := _attention(crowd, orders)
	# Sans regard pour trancher, il faut tout le groupe.
	var most := (
		crowd.size > 1
		and attentive * 2 > (crowd.size if crowd.told or crowd.minded else crowd.size * 2 - 1)
	)
	if crowd.touch.is_empty():
		# Un groupe qui s'éveille déjà en alerte ou en fuite ne crie pas.
		crowd.alert_armed = not most
		crowd.flight_armed = not fleeing
		crowd.touch["contact_at"] = _time + _rng.randf_range(4.0, CONTACT_EVERY.y)
		_groups[crowd.key] = crowd.touch
		step = 0.0
	var due: bool = _time >= crowd.touch["contact_at"]
	# Au calme depuis longtemps, tout réarmé, rien à dire : l'ordinaire.
	if not (most or fleeing or due or crowd.held > 0.0):
		if crowd.alert_armed and crowd.flight_armed:
			return
	if fleeing:
		crowd.fled_at = _time
		if crowd.flight_armed and crowd.running > 0:
			_take_flight(crowd)
	elif _time - crowd.fled_at > FLIGHT_REARM_S:
		crowd.flight_armed = true
	# Alerte : une par groupe, sur la majorité, avec de la mémoire.
	crowd.held = crowd.held + step if most else 0.0
	crowd.loose = 0.0 if most else crowd.loose + step
	if crowd.loose > ALERT_REARM_S:
		crowd.alert_armed = true
	var calm := not fleeing and _time - crowd.fled_at > FLIGHT_REARM_S
	if most and crowd.held >= ALERT_HOLD_S and crowd.alert_armed:
		crowd.alert_armed = false
		if calm and _time - crowd.alert_at > ALERT_EVERY_S:
			var posed := crowd.posed(_row)
			if not posed.is_empty():
				crowd.alert_at = _time
				_call(0.0, ALERT, posed[_rng.randi_range(0, posed.size() - 1)])
	if due:
		_keep_touch(crowd, calm and not most, night)


## Le départ : une à trois voix, l'une après l'autre.
func _take_flight(crowd: Members.Crowd) -> void:
	var running := crowd.posed(_row).filter(
		func(id: int) -> bool: return _beasts[id].posture == FLEE
	)
	crowd.flight_armed = false
	_hush(crowd.ids(_row), [ALERT, CONTACT])
	var wait := 0.0
	for i in mini(clampi(1 + crowd.size / 3, 1, 3), running.size()):
		var pick: int = running.pop_at(_rng.randi_range(0, running.size() - 1))
		_call(wait, FLIGHT, pick)
		wait += _rng.randf_range(0.22, 0.5)


## Au calme, un contact de loin en loin, parfois une réponse.
func _keep_touch(crowd: Members.Crowd, calm: bool, night: float) -> void:
	var spacing := lerpf(1.0, NIGHT_SPACING, clampf(night, 0.0, 1.0))
	crowd.touch["contact_at"] = _time + _rng.randf_range(CONTACT_EVERY.x, CONTACT_EVERY.y) * spacing
	var quiet := crowd.ids(_row).all(func(id: int) -> bool: return _beasts[id].posture <= WALK)
	var posed := crowd.posed(_row)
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
	if _queue.is_empty():
		return
	var due := _queue.filter(func(call: Dictionary) -> bool: return call["at"] <= _time)
	if due.is_empty():
		return
	_queue = _queue.filter(func(call: Dictionary) -> bool: return call["at"] > _time)
	due.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool: return _rank(a["kind"]) > _rank(b["kind"])
	)
	for i in due.size():
		var call: Dictionary = due[i]
		var id: int = call["id"]
		var kind: String = call["kind"]
		var beast := _known(id)
		if kind != Reply.DEATH and (_dead.has(id) or beast != null and beast.posture == DOWN):
			continue
		if _is_awaited(id, kind, _queue + due.slice(i + 1)):
			if _may_wait(call, beast):
				_queue.append(call)
			continue
		# Une bête tuée quitte les fiches : son dernier souffle sonne là où elle était.
		var last_breath: bool = kind == Reply.DEATH and beast != null and beast.placed
		if not last_breath and (not _beasts.has(id) or not bodies.has(id)):
			continue
		var number := beast.species
		var at: Vector3 = bodies.get(id, beast.at)
		if not _species.has(number) or listener.origin.distance_to(at) >= _species[number]["reach"]:
			continue
		var stream := _pick(number, kind)
		if stream == null:
			continue
		var slot := _reply_slot(kind, id, number) if kind in Reply.KINDS else _free_slot(kind, id)
		if slot.is_empty():
			continue
		var next := {"stream": stream, "kind": kind, "id": id, "species": number, "at": at}
		next["seed"] = beast.own
		next["soft"] = call.get("soft", 0.0)
		next["due"] = call["at"]
		if slot["player"].playing:
			slot["leaving"] = true
			slot["next"] = next
		else:
			_start(slot, next, listener)
		Conductor.heard_call(kind, listener.origin.distance_to(at))
		voiced.emit(kind, id, number)


## Une autre voix passe avant celle-ci dans la même gorge. Entre le choc et sa voix, une mordue ne
## dit rien d'autre ; une annonce laisse aussi finir ce qui sonne. `coming` : les appels à venir.
func _is_awaited(id: int, kind: String, coming: Array[Dictionary]) -> bool:
	var before := func(other: String) -> bool:
		return other in Reply.KINDS and (kind in KINDS or _weight(other) > _weight(kind))
	if coming.any(
		func(call: Dictionary) -> bool: return call["id"] == id and before.call(call["kind"])
	):
		return true
	if kind != THREAT and kind != Reply.CHARGE:
		return false
	return _slots.any(
		func(slot: Dictionary) -> bool:
			var next: Dictionary = slot["next"]
			if not next.is_empty() and next["id"] == id and before.call(next["kind"]):
				return true
			return slot["player"].playing and slot["id"] == id and before.call(slot["kind"])
	)


## Une annonce garde son heure et attend la fin d'une voix de morsure : sans elle, la bête mordue
## chargerait en silence. Le grondement tombe si la bête a changé d'avis.
func _may_wait(call: Dictionary, beast: Members.Beast) -> bool:
	if _time - float(call["at"]) > LATE_MOST_S or beast == null:
		return false
	return call["kind"] == Reply.CHARGE or call["kind"] == THREAT and _is_pressing(beast.posture)


static func _is_pressing(posture: int) -> bool:
	return posture == THREATEN or posture == CHARGE


## Une variante au hasard, jamais la précédente. Null tant que le calcul n'est pas fini. Un appel
## qu'on n'avait pas préparé part au calcul : il sonnera la fois suivante.
func _pick(number: int, kind: String) -> AudioStreamWAV:
	_mutex.lock()
	var made: Array = _species[number]["bank"].get(kind, [])
	_mutex.unlock()
	if made.is_empty():
		_want(number, [kind])
		return null
	var key := "%d %s" % [number, kind]
	if kind in Reply.KINDS:
		return made[Reply.take(made.size(), _last, key, _reply_rng)]
	var last: int = _last.get(key, -1)
	var index := _rng.randi_range(0, made.size() - (2 if last >= 0 else 1))
	if last >= 0 and index >= last:
		index += 1
	_last[key] = index
	return made[index]


static func _rank(kind: String) -> int:
	return Reply.PRIORITY[kind] if kind in Reply.KINDS else PRIORITY.get(kind, 0)


## Dans une même gorge : ce qui pèse plus coupe ce qui pèse moins.
static func _weight(kind: String) -> float:
	return Reply.THROAT.get(kind, _rank(kind))


## Ce que dit une voix, ou ce qu'elle dira une fois l'autre tue ; vide si elle est libre.
static func _held(slot: Dictionary) -> String:
	if not slot["next"].is_empty():
		return slot["next"]["kind"]
	return slot["kind"] if slot["player"].playing else ""


## La voix d'une réponse : deux bêtes d'une espèce au plus répondent à la fois, une plus pressante
## prend la place de la moins pressante. Une annonce de charge ne cède jamais à une autre bête : la
## mordue crie alors en plus des deux.
func _reply_slot(kind: String, id: int, number: int) -> Dictionary:
	var others := _slots.filter(
		func(slot: Dictionary) -> bool:
			var told: int = slot["species"] if slot["next"].is_empty() else slot["next"]["species"]
			var who: int = slot["id"] if slot["next"].is_empty() else slot["next"]["id"]
			return _held(slot) in Reply.KINDS and told == number and who != id
	)
	if others.size() >= ANSWERING_MOST:
		others.sort_custom(
			func(a: Dictionary, b: Dictionary) -> bool: return _rank(_held(a)) < _rank(_held(b))
		)
		var weakest: Dictionary = others[0]
		var least := _rank(_held(weakest))
		if least >= Reply.PRIORITY[Reply.CHARGE]:
			return _free_slot(kind, id) if _rank(kind) > Reply.PRIORITY[Reply.CHARGE] else {}
		if least >= _rank(kind):
			return {}
		if not _slots.any(
			func(slot: Dictionary) -> bool: return slot["id"] == id and _held(slot) != ""
		):
			return weakest
		# Déjà en train de crier : la réponse prend sa propre gorge, et l'autre bête se tait.
		var own := _free_slot(kind, id)
		if not own.is_empty():
			weakest["leaving"] = true
			weakest["next"] = {}
		return own
	return _free_slot(kind, id)


## Une voix libre, ou la moins prioritaire si l'appel passe devant ; vide sinon.
func _free_slot(kind: String, id: int) -> Dictionary:
	var rank := _rank(kind)
	var found := {}
	var lowest := rank
	for slot in _slots:
		var held: String = slot["kind"]
		if not slot["next"].is_empty():
			held = slot["next"]["kind"]
		var busy: bool = slot["player"].playing or not slot["next"].is_empty()
		# Une bête n'a qu'une gorge, même quand sa voix attend qu'une autre s'éteigne.
		if busy and (slot["id"] == id or slot["next"].get("id") == id):
			return slot if _weight(held) < _weight(kind) else {}
		if not busy:
			found = slot
			lowest = -1
		elif _rank(held) < lowest:
			found = slot
			lowest = _rank(held)
	return found


func _start(slot: Dictionary, next: Dictionary, listener: Transform3D) -> void:
	for key: String in ["kind", "id", "species", "at", "soft"]:
		slot[key] = next[key]
	slot["leaving"] = false
	slot["next"] = {}
	_sounding = true
	var player: AudioStreamPlayer = slot["player"]
	player.stream = next["stream"]
	var beast: Members.Beast = _beasts.get(next["id"])
	var own := posmod(hash(next["seed"] if beast == null else beast.own), 1000)
	player.pitch_scale = 0.96 + 0.00008 * own
	_place(slot, listener, 1.0)
	player.volume_db = slot["gain"]
	if next["kind"] != Reply.CHARGE:
		player.play()
		return
	# La charge finit à l'heure : jamais étirée, et prise en route si une autre voix l'a retardée.
	player.pitch_scale = 1.0
	var late: float = maxf(_time - float(next["due"]), 0.0)
	if late > 0.0:
		player.volume_db = -60.0
	player.play(minf(late, Reply.CHARGE_PEAK_S))


## Suit la bête, et mène chaque voix qui s'en va jusqu'au silence.
func _carry(delta: float, bodies: Dictionary, listener: Transform3D) -> void:
	if not _sounding:
		return
	_sounding = false
	for slot in _slots:
		var player: AudioStreamPlayer = slot["player"]
		var id: int = slot["id"]
		if player.playing and not slot["leaving"]:
			if bodies.has(id) and _beasts.has(id):
				slot["at"] = bodies[id]
			elif slot["kind"] != Reply.DEATH:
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
		_sounding = _sounding or player.playing or slot["leaving"]


## Plus faible et plus sourde au loin, du côté de la bête.
func _place(slot: Dictionary, listener: Transform3D, t: float) -> void:
	var reach: float = _species[slot["species"]]["reach"]
	var to: Vector3 = slot["at"] - listener.origin
	var far := clampf(to.length() / reach, 0.0, 1.0)
	slot["gain"] = level_db(to.length(), reach) + float(slot["soft"])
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
