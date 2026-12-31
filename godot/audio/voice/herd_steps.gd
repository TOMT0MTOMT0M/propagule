extends Node
## Les pas des troupeaux du monde ouvert (spec 024, règles 17 à 25). Un son par vrai contact d'un
## squelette (`rig.footfall`), aucun rythme inventé ici. Mêmes sons et même loi de masse que les pas
## du joueur, sur des lecteurs et des bus à part (`docs/son/pas-des-troupeaux.md`).
##   setup(ambience, surface)         une fois, après `add_child` : le nœud `world_ambience`, et la
##                                    famille de sol en un point (`surface.call(at) -> String`)
##   watch(id, body) ; forget(id)     une bête posée, une bête retirée
##   contact(id, at, mass_kg, effort) un contact ; `effort` de 0 (pas lent) à 1 (pleine course)
##   follow(delta, listener)          à chaque image, après les corps : c'est ici que tout sonne
##   moved(by) ; clear()              l'origine s'est rapprochée de `by` (m) ; voyage
##   make_way(kind, id, species)      une voix de troupeau part (`herd_voices.gd`, `voiced`)

## Un son vient de partir. `rolled` : plusieurs contacts fondus en un, `id` est le plus fort.
signal heard(id: int, at: Vector3, family: String, db: float, rolled: bool)

const Buses := preload("res://audio/sound_buses.gd")
const HerdVoices := preload("res://audio/voice/herd_voices.gd")
const Mix := preload("res://audio/ambience/ambience_mix.gd")
const RainCover := preload("res://audio/ambience/rain_cover.gd")
const Voices := preload("res://audio/ambience/ambience_voices.gd")
## Pour sa loi de masse et ses constantes : celles des pas du joueur, jamais recopiées.
const World := preload("res://audio/ambience/world_ambience.gd")

# --- Qui sonne ---
## Silence (s) après une pose, un recalage ou un changement de squelette : pas de pas fantôme.
const SETTLE_S := 0.5
## Places retenues par patte, pour reconnaître celle qui tressaute (huit pattes si on ne sait pas
## laquelle).
const SPOTS := 8
## Sous ce niveau (dB, au départ du lecteur) un contact est perdu dans l'air : il ne coûte rien.
const HUSH_DB := -52.0
## Secondes de plus demandées à une patte qui n'a pas sonné à son tour d'avant : au galop, ce sont
## les mêmes pattes qui battent la foulée, pas une sur deux au hasard.
const RELAY_S := 0.02

# --- Niveau ---
## Retrait (dB) sur la loi du joueur : à masse et distance égales, jamais plus forte que lui.
const BASE_DB := -2.0
## Ce que perd (dB) le pas le plus lent sur la pleine course : l'allure s'entend.
const SOFT_DB := -7.0
## Retrait (dB) de plus sur le coup sourd : quatre grosses bêtes au galop tenaient le limiteur.
const THUD_DB := -5.0
## Écart de niveau tiré à chaque pas (dB) ; son haut reste sous celui du joueur (`Mix.shot`).
const JITTER_DB := Vector2(-1.5, 1.0)
## Écart de hauteur tiré à chaque pas, comme pour le joueur, et écart fixe propre à chaque bête.
const JITTER_PITCH := 0.04
const OWN_PITCH := 0.03

# --- Distance et côté ---
## Plein niveau jusque-là (m) : à peu près la distance de la caméra au corps du joueur.
const NEAR_M := 6.0
## Masses (kg) où la portée est la plus courte des bêtes ordinaires, puis la plus longue.
const SPAN_KG := Vector2(30.0, 400.0)
## Portée (m) du frottement et du coup sourd à ces deux masses : le grave porte plus loin.
const SCUFF_REACH := Vector2(50.0, 80.0)
const THUD_REACH := Vector2(50.0, 120.0)
## Portée la plus courte (m) : une toute petite bête s'entend quand même à côté de soi.
const LEAST_REACH := 20.0
## Perte (dB) par décade de distance, plus douce que l'air libre (20) : un troupeau au pas à 30 m
## doit encore se deviner. Moins pour le grave.
const SCUFF_FALL_DB := 14.0
const THUD_FALL_DB := 10.0
## Coupure des aigus (Hz) au bout de la portée ; de près, celle des pas du joueur.
const FAR_HZ := 1200.0
## Part de cette coupure laissée au pas le plus lent : posée doucement, une patte claque moins.
const SOFT_TOP := 0.6
## Côté le plus marqué, de près puis de loin : jamais tout dans une seule oreille.
const PAN := Vector2(0.75, 0.45)

# --- Nombre ---
## Voix de pas à la fois : un galop seul en tient trois, au-delà l'oreille ne compte plus.
const SLOTS := 6
## Un contact plus fort d'autant (dB) prend la place du son le plus éteint : le proche d'abord.
const STEAL_DB := 10.0
## Vitesse (dB/s) à laquelle un pas déjà parti s'éteint de lui-même, pour savoir lequel céder.
const DECAY_DB_S := 80.0
## Lecteurs du roulement : deux grains se recouvrent, le troisième évite d'en couper un.
const ROLL_SLOTS := 3
## Secondes entre deux grains du roulement, tirées à chaque fois : une cadence fixe battrait.
const ROLL_EVERY := Vector2(0.07, 0.15)
## Un grain dépasse au plus d'autant (dB) le plus fort de ses contacts : une foule, pas un géant.
const ROLL_OVER_DB := 9.0
## Niveau (dB), coupure (Hz) et hauteur du roulement : plus sourd que les pas distincts.
const ROLL_DB := 0.0
const ROLL_HZ := 1500.0
const ROLL_PITCH := 0.85
## Mémoire (s) de la foule, et contacts équivalents au plus fort qu'elle admet sans retrait.
const CROWD_S := 0.5
const CROWD_FREE := 6.0
## Retrait (dB) par décade de contacts en plus : vingt bêtes ne couvrent ni cris ni joueur.
const CROWD_DB := 4.0

# --- Devant un cri ---
## Ce que les pas cèdent (dB) à un cri fort : il doit rester 6 dB au-dessus d'eux dans son médium.
const YIELD_DB := -6.0
## Les appels qui l'obtiennent. Le contact, au calme, n'a rien à couvrir : il ferait pomper les pas.
const URGENT: Array[String] = [
	HerdVoices.ALERT, HerdVoices.FLIGHT, HerdVoices.THREAT, "charge", "hurt", "reopened", "death"
]
## Secondes laissées à un cri, la menace comprise (1,5 s).
const CALL_S := 1.6
## Crête du bus des voix (dB), la plus haute depuis le début du cri, où ils cèdent peu, puis tout :
## un cri lointain ne creuse rien.
const CALL_DB := Vector2(-36.0, -22.0)
## Vitesses (dB/s) pour céder puis revenir : avant la première syllabe, puis sans pompage.
const YIELD_DB_S := 120.0
const RETURN_DB_S := 6.0

# --- Bus ---
const BUS := "WorldHerdStep%d"
const ROLL_BUS := "WorldHerdRoll%d"
## Leur sortie commune, vers l'air du monde : la nuit, l'eau et le danger y jouent comme sur les
## pas du joueur, mais son limiteur est à part du sien.
const ALL := &"WorldHerdSteps"
## Fondu (dB/s) des sons coupés par un voyage : assez vite pour se taire, assez peu pour ne pas
## claquer.
const RAMP_DB_S := 300.0
## Masses dont la loi reste calculée ; au-delà, on repart de zéro.
const LAWS := 64


## Une voix : son bus (coupure, côté), un lecteur pour le frottement et un pour le coup sourd.
class Slot:
	var scuff: AudioStreamPlayer
	var thud: AudioStreamPlayer
	var filter: AudioEffectLowPassFilter
	var pan: AudioEffectPanner
	var at := Vector3.ZERO
	var db := -80.0
	var since := 0.0
	var leaving := false
	## Coupure de près (Hz) et portée (m) de ce qui sonne.
	var top := 0.0
	var reach := 0.0

	func is_playing() -> bool:
		return scuff.playing or thud.playing


## Une bête suivie : son corps, le squelette écouté, et l'heure où ses pas sonnent.
class Walker:
	var id := 0
	var body: Node3D
	var rig: RefCounted
	var quiet_until := 0.0


## Ce qui ne dépend que de la masse : `World.step_law` et `reach_of`.
class Law:
	var pitch: float
	var scuff: float
	var thud: float
	var reach: Vector2


var _ambience: Node
var _surface: Callable
var _rng := RandomNumberGenerator.new()
var _time := 0.0
## id -> Walker.
var _bodies := {}
## id -> {patte -> [Vector4(place, heure)]} : derniers contacts.
var _spots := {}
## id -> {times : heures des sons de la dernière seconde, led : patte -> a sonné à son tour}.
var _beats := {}
var _sweep_at := 0.0
## Ce qui reste d'un cri qui presse (s), et sa crête la plus haute.
var _call_left := 0.0
var _call_db := -80.0
## Faux quand les pas sont revenus à leur niveau et qu'aucun cri ne presse.
var _yielding := true
## Contacts de l'image, dans l'ordre où ils arrivent : {id, at, mass, effort, paw}.
var _queue: Array[Dictionary] = []
var _slots: Array[Slot] = []
var _roll_slots: Array[Slot] = []
## Les deux ensemble.
var _all_slots: Array[Slot] = []
## Faux quand aucune voix ne sonne ; quand aucune ne s'éteint en fondu.
var _sounding := false
var _leaving := false
## masse (kg) -> Law.
var _laws := {}
## Sol -> ses variantes, et le coup sourd, une fois que la banque les a rendus.
var _takes := {}
var _thud: AudioStreamWAV
## Pluie de l'image, part de distance laissée, et ce que l'averse couvre déjà (`RainCover`).
var _rain := 0.0
var _rain_share := 1.0
var _rain_given := 0.0
## Énergie des contacts pas encore fondus en un grain ; voir `_gather`.
var _roll := {}
var _roll_due := 0.0
## Énergie récente des contacts, et celle du plus fort.
var _crowd := 0.0
var _crowd_peak := 0.0
## id -> dernière variante jouée, bêtes suivies seulement ; et la dernière, toutes bêtes confondues.
var _last := {}
var _last_any := -1


func setup(ambience: Node, surface: Callable) -> void:
	_ambience = ambience
	_surface = surface
	_rng.seed = hash("herd steps")
	if not _slots.is_empty():
		return
	Mix.bus(ALL)
	var index := AudioServer.get_bus_index(ALL)
	AudioServer.set_bus_send(index, World.AIR)
	if AudioServer.get_bus_effect_count(index) < 2:
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = World.MOVE_CEILING_DB
		limiter.release = 0.1
		AudioServer.add_bus_effect(index, limiter)
	for i in SLOTS:
		_slots.append(_new_slot(StringName(BUS % i)))
	for i in ROLL_SLOTS:
		_roll_slots.append(_new_slot(StringName(ROLL_BUS % i)))
	_all_slots = _slots + _roll_slots


func _new_slot(bus: StringName) -> Slot:
	var slot := Slot.new()
	slot.filter = Mix.bus(bus)
	var index := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_send(index, ALL)
	if AudioServer.get_bus_effect_count(index) < 2:
		AudioServer.add_bus_effect(index, AudioEffectPanner.new())
	slot.pan = AudioServer.get_bus_effect(index, 1)
	slot.scuff = _new_player(bus)
	slot.thud = _new_player(bus)
	return slot


func _new_player(bus: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = bus
	add_child(player)
	return player


## Une bête posée. Écoute son squelette une seule fois ; `move_to` en change et recopie le lien.
func watch(id: int, body: Node3D) -> void:
	forget(id)
	var walker := Walker.new()
	walker.id = id
	walker.body = body
	_bodies[id] = walker
	_listen(walker)


## Une bête retirée : plus aucun lien vers elle. Ses derniers sons finissent, ils ont eu lieu.
func forget(id: int) -> void:
	var walker: Walker = _bodies.get(id)
	if walker != null and is_instance_valid(walker.body):
		var rig: Variant = walker.body.get(&"rig")
		var link := _on_footfall.bind(id)
		if rig != null and rig.footfall.is_connected(link):
			rig.footfall.disconnect(link)
	_bodies.erase(id)
	_spots.erase(id)
	_beats.erase(id)
	_last.erase(id)
	_queue = _queue.filter(func(step: Dictionary) -> bool: return step["id"] != id)


## Un squelette neuf vient d'être posé ou recalé : il se tait un instant.
func _listen(walker: Walker) -> void:
	var rig: Variant = walker.body.get(&"rig")
	if rig == null or walker.rig == rig:
		return
	walker.rig = rig
	walker.quiet_until = _time + SETTLE_S
	_spots.erase(walker.id)
	var link := _on_footfall.bind(walker.id)
	if not rig.footfall.is_connected(link):
		rig.footfall.connect(link)


func _on_footfall(at: Vector3, _normal: Vector3, _yaw: float, _radius: float, id: int) -> void:
	var walker: Walker = _bodies.get(id)
	if walker == null or not is_instance_valid(walker.body):
		return
	# Changé dans l'image même.
	_listen(walker)
	var body := walker.body
	if _time < walker.quiet_until or not body.is_visible_in_tree():
		return
	var able: RefCounted = body.motor
	if able.air == body.Motor.Air.FLIGHT or able.flying or able.swimming or able.under:
		return
	contact(id, at, able.mass, able.speed / maxf(able.top_speed, 0.1), _paw_at(body.rig.feet, at))


## La patte qui vient de se poser : la plus proche du contact.
static func _paw_at(feet: Array, at: Vector3) -> int:
	var best := -1
	var gap := INF
	for i in feet.size():
		var far: float = feet[i].spot.distance_squared_to(at)
		if far < gap:
			gap = far
			best = i
	return best


## `paw` : son numéro dans le corps, si on le connaît.
func contact(id: int, at: Vector3, mass_kg: float, effort: float, paw := -1) -> void:
	if _ambience == null or not at.is_finite() or _twitches(id, paw, at):
		return
	var pace := clampf(effort, 0.0, 1.0)
	_queue.append({"id": id, "at": at, "mass": maxf(mass_kg, 0.05), "effort": pace, "paw": paw})


## Une patte qui se repose où elle était n'a pas fait un pas. Patte par patte : au pas, l'arrière se
## pose dans l'empreinte de l'avant, et c'est un vrai contact (un sur trois, mesuré).
func _twitches(id: int, paw: int, at: Vector3) -> bool:
	var spots: Array = _spots.get_or_add(id, {}).get_or_add(paw, [])
	for spot: Vector4 in spots:
		var fresh := _time - spot.w < World.STEP_SPOT_MEMORY_S
		if fresh and Vector3(spot.x, spot.y, spot.z).distance_to(at) < World.STEP_SAME_SPOT:
			return true
	if spots.size() >= SPOTS:
		spots.pop_front()
	spots.append(Vector4(at.x, at.y, at.z, _time))
	return false


func follow(delta: float, listener: Transform3D) -> void:
	_time += delta
	if _ambience == null:
		return
	for walker: Walker in _bodies.values():
		if is_instance_valid(walker.body) and walker.body.get(&"rig") != walker.rig:
			_listen(walker)
	if _rain != _ambience._rain:
		_rain = _ambience._rain
		_rain_share = RainCover.share_of(_rain)
		_rain_given = RainCover.given_of(_rain)
	var fade := exp(-delta / CROWD_S)
	_crowd *= fade
	_crowd_peak *= fade
	_sweep()
	_carry(listener)
	if not _queue.is_empty():
		_sound(listener)
	if not _roll.is_empty() and _time >= _roll_due:
		_roll_due = _time + _rng.randf_range(ROLL_EVERY.x, ROLL_EVERY.y)
		_sound_roll(listener)


## Hors de `follow` : pendant un voyage ou un arrêt des bêtes, plus personne ne l'appelle, et ce qui
## s'éteint doit s'éteindre quand même.
func _process(delta: float) -> void:
	if _ambience == null:
		return
	if _yielding:
		_give_way(delta)
	if not _leaving:
		return
	_leaving = false
	for slot in _all_slots:
		if not slot.leaving:
			continue
		for player: AudioStreamPlayer in [slot.scuff, slot.thud]:
			if player.playing:
				_leaving = true
				player.volume_db -= RAMP_DB_S * delta
				if player.volume_db < -70.0:
					player.stop()


## Oublie les contacts anciens des bêtes que personne ne suit (`contact` sans `watch`).
func _sweep() -> void:
	if _time < _sweep_at:
		return
	_sweep_at = _time + World.STEP_SPOT_MEMORY_S
	for id: int in _spots.keys():
		if _bodies.has(id):
			continue
		var stale := func(spots: Array) -> bool:
			return _time - spots[-1].w > World.STEP_SPOT_MEMORY_S
		if _spots[id].values().all(stale):
			_spots.erase(id)
			_beats.erase(id)


func moved(by: Vector3) -> void:
	for slot in _all_slots:
		slot.at -= by
	for step in _queue:
		step["at"] -= by
	for paws: Dictionary in _spots.values():
		for spots: Array in paws.values():
			for i in spots.size():
				spots[i] -= Vector4(by.x, by.y, by.z, 0.0)
	if not _roll.is_empty():
		_roll["at"] -= by * float(_roll["weight"])


## Voyage : plus personne à écouter, et ce qui sonne s'éteint en fondu.
func clear() -> void:
	for id: int in _bodies.keys():
		forget(id)
	_queue.clear()
	_spots.clear()
	_beats.clear()
	_last.clear()
	_roll = {}
	_crowd = 0.0
	_crowd_peak = 0.0
	_call_left = 0.0
	_leaving = true
	for slot in _all_slots:
		slot.leaving = true


# --- La loi ---


## Portée (m) du frottement (x) et du coup sourd (y).
static func reach_of(mass_kg: float) -> Vector2:
	var big := _log10(mass_kg / SPAN_KG.x) / _log10(SPAN_KG.y / SPAN_KG.x)
	if big <= 0.0:
		return Vector2.ONE * maxf(SCUFF_REACH.x * pow(mass_kg / SPAN_KG.x, 0.25), LEAST_REACH)
	big = minf(big, 1.0)
	return Vector2(lerpf(SCUFF_REACH.x, SCUFF_REACH.y, big), lerpf(THUD_REACH.x, THUD_REACH.y, big))


## Ce que la distance retire (dB) : nul de près, le silence au bout de la portée.
static func fall_db(metres: float, reach: float, per_decade: float) -> float:
	var edge := 1.0 - smoothstep(0.55 * reach, reach, metres)
	var fall := -per_decade * _log10(maxf(metres, NEAR_M) / NEAR_M)
	return fall + linear_to_db(maxf(edge, 0.0001))


## Niveaux (dB) du frottement (x) et du coup sourd (y) d'un contact à cette distance.
static func levels(mass_kg: float, effort: float, metres: float) -> Vector2:
	return _loud(_draw_law(mass_kg), effort, metres)


static func _loud(law: Law, effort: float, metres: float) -> Vector2:
	var soft := BASE_DB + SOFT_DB * (1.0 - effort)
	return Vector2(
		law.scuff + soft + fall_db(metres, law.reach.x, SCUFF_FALL_DB),
		law.thud + THUD_DB + soft + fall_db(metres, law.reach.y, THUD_FALL_DB)
	)


## `levels`, sous la pluie de l'image.
func _heard(law: Law, effort: float, metres: float) -> Vector2:
	var loud := _loud(law, effort, metres)
	if _rain_share >= 1.0:
		return loud
	var reach := law.reach
	return (
		loud
		+ Vector2(
			RainCover.gain_db(_rain_share, _rain_given, metres, reach.x, SCUFF_FALL_DB),
			RainCover.gain_db(_rain_share, _rain_given, metres, reach.y, THUD_FALL_DB)
		)
	)


static func _draw_law(mass_kg: float) -> Law:
	var drawn := World.step_law(mass_kg)
	var law := Law.new()
	law.pitch = drawn[0]
	law.scuff = drawn[1]
	law.thud = drawn[2]
	law.reach = reach_of(mass_kg)
	return law


## Une bête garde sa masse d'un pas à l'autre : sa loi ne se calcule qu'une fois.
func _law_of(mass_kg: float) -> Law:
	var law: Law = _laws.get(mass_kg)
	if law != null:
		return law
	if _laws.size() >= LAWS:
		_laws.clear()
	law = _draw_law(mass_kg)
	_laws[mass_kg] = law
	return law


static func _log10(value: float) -> float:
	return log(value) / log(10.0)


static func _energy(db: float) -> float:
	return pow(10.0, db / 10.0)


# --- Sonner ---


## Les contacts de l'image, du plus fort au plus faible : chacun sa voix, le reste au roulement.
func _sound(listener: Transform3D) -> void:
	var near: Array[Dictionary] = []
	for step in _queue:
		var away: float = listener.origin.distance_to(step["at"])
		var law := _law_of(step["mass"])
		# Au bout de la portée du grave, la plus longue, il ne reste rien à peser.
		if away >= law.reach.y:
			continue
		step["law"] = law
		if _weigh(step, _heard(law, step["effort"], away)) >= HUSH_DB:
			near.append(step)
	_queue.clear()
	if near.is_empty():
		return
	near.sort_custom(_louder)
	near = near.filter(_beat)
	if near.is_empty():
		return
	near.sort_custom(_louder)
	for step in near:
		_crowd += step["energy"]
		_crowd_peak = maxf(_crowd_peak, step["energy"])
	var held := -CROWD_DB * _log10(maxf(_crowd / _crowd_peak / CROWD_FREE, 1.0))
	for step in near:
		if held < 0.0:
			_weigh(step, step["loud"] + Vector2.ONE * held)
		var db: float = step["db"]
		var slot := _free_slot(db)
		if slot == null:
			_gather(step)
		else:
			_strike(slot, step, db, listener)


static func _louder(a: Dictionary, b: Dictionary) -> bool:
	return a["energy"] > b["energy"]


## Donne ses niveaux à un contact, et rend leur somme (dB).
static func _weigh(step: Dictionary, loud: Vector2) -> float:
	step["loud"] = loud
	var energy := _energy(loud.x) + _energy(loud.y)
	var db := 10.0 * _log10(energy)
	step["energy"] = energy
	step["db"] = db
	return db


## Les deux freins du joueur (`World.footstep`), bête par bête : les contacts trop serrés comptent
## pour un son, et au-delà de tant de sons dans la seconde chacun recule. Faux : déjà compté.
func _beat(step: Dictionary) -> bool:
	var beat: Dictionary = _beats.get_or_add(step["id"], {"times": [], "led": {}})
	var times: Array = beat["times"]
	var led: Dictionary = beat["led"]
	var paw: int = step["paw"]
	var least := World.STEP_GAP_MS / 1000.0
	if paw >= 0 and not led.get(paw, true):
		least += RELAY_S
	led[paw] = times.is_empty() or _time - times[-1] >= least
	if not led[paw]:
		return false
	while not times.is_empty() and _time - times[0] > 1.0:
		times.pop_front()
	times.append(_time)
	var extra := maxi(times.size() - World.STEP_CROWD, 0)
	if extra > 0:
		var brake := maxf(World.STEP_CROWD_DB * extra, World.STEP_CROWD_FLOOR_DB)
		_weigh(step, step["loud"] + Vector2.ONE * brake)
	return true


func _strike(slot: Slot, step: Dictionary, db: float, listener: Transform3D) -> void:
	var id: int = step["id"]
	var law: Law = step["law"]
	var own := 1.0 + OWN_PITCH * (posmod(hash(id), 201) / 100.0 - 1.0)
	slot.top = World.MOVE_TOP_HZ * lerpf(SOFT_TOP, 1.0, step["effort"])
	slot.reach = law.reach.y
	_play(slot, step, law.pitch * own, db, false, listener)


## Une voix libre, ou la plus éteinte si ce contact la domine ; nulle sinon.
func _free_slot(db: float) -> Slot:
	var found: Slot = null
	var lowest := db - STEAL_DB
	for slot in _slots:
		if not (slot.scuff.playing or slot.thud.playing):
			return slot
		var left := slot.db - DECAY_DB_S * (_time - slot.since)
		if left < lowest:
			lowest = left
			found = slot
	return found


## Un contact sans voix : son énergie, sa place et sa masse vont au prochain grain du roulement.
func _gather(step: Dictionary) -> void:
	var energy: float = step["energy"]
	if _roll.is_empty():
		_roll = {"sum": Vector2.ZERO, "at": Vector3.ZERO, "weight": 0.0, "mass": 0.0, "top": step}
		_roll["most"] = step["loud"]
	# Chaque part à part : la plus forte peut être une petite bête, sans coup sourd.
	_roll["most"] = step["loud"].max(_roll["most"])
	_roll["sum"] += Vector2(_energy(step["loud"].x), _energy(step["loud"].y))
	_roll["at"] += step["at"] * energy
	_roll["mass"] += log(step["mass"]) * energy
	_roll["weight"] += energy
	if step["energy"] > _roll["top"]["energy"]:
		_roll["top"] = step


## Un grain : l'énergie des contacts fondus, au milieu d'eux, à la hauteur de leur masse moyenne.
func _sound_roll(listener: Transform3D) -> void:
	var made := _roll
	_roll = {}
	var top: Dictionary = made["top"]
	var sum: Vector2 = made["sum"]
	var most: Vector2 = made["most"] + Vector2.ONE * ROLL_OVER_DB
	var loud := Vector2(
		minf(10.0 * _log10(sum.x + 1e-12), most.x), minf(10.0 * _log10(sum.y + 1e-12), most.y)
	)
	loud += Vector2.ONE * ROLL_DB
	var weight: float = made["weight"]
	var law := _draw_law(exp(float(made["mass"]) / weight))
	var step := {"id": top["id"], "at": made["at"] / weight, "loud": loud}
	var slot := _roll_slots[0]
	for other in _roll_slots:
		if not other.is_playing():
			slot = other
			break
		if other.since < slot.since:
			slot = other
	slot.top = ROLL_HZ
	slot.reach = law.reach.y
	var db := 10.0 * _log10(_energy(loud.x) + _energy(loud.y))
	_play(slot, step, law.pitch * ROLL_PITCH, db, true, listener)


## Muet tant que la banque n'a pas le son. `step` : {id, at, loud}.
func _play(
	slot: Slot, step: Dictionary, pitch: float, db: float, rolled: bool, listener: Transform3D
) -> void:
	var at: Vector3 = step["at"]
	var family := _family(at)
	var variant := _variant(step["id"])
	var scuff := _take_of(family, variant)
	var loud: Vector2 = step["loud"]
	var thud: AudioStreamWAV = null
	if loud.y > HUSH_DB:
		if _thud == null:
			_thud = _ambience._bank.fetch("thud")
		thud = _thud
	if scuff == null and thud == null:
		return
	slot.at = at
	slot.since = _time
	slot.leaving = false
	_sounding = true
	_place(slot, listener)
	var shift := _rng.randf_range(JITTER_DB.x, JITTER_DB.y)
	slot.db = db + shift
	var bent := pitch * _rng.randf_range(1.0 - JITTER_PITCH, 1.0 + JITTER_PITCH)
	bent = minf(bent, World.STEP_MAX_PITCH)
	_start(slot.scuff, scuff, loud.x + shift, bent)
	_start(slot.thud, thud, loud.y + shift, bent)
	heard.emit(step["id"], at, family, db + shift, rolled)


func _start(player: AudioStreamPlayer, stream: AudioStreamWAV, db: float, pitch: float) -> void:
	player.stop()
	if stream == null:
		return
	if player.stream != stream:
		player.stream = stream
	player.volume_db = db
	player.pitch_scale = pitch
	player.play()


## Le sol sous la patte, nommé comme dans la banque (même suite que `World.footstep`).
func _family(at: Vector3) -> String:
	var surface: String = _surface.call(at) if _surface.is_valid() else "herbe"
	surface = World.STEP_ALIASES.get(surface, surface)
	var extra: Dictionary = _ambience.extra_steps
	if not Voices.SURFACES.has(surface) and not extra.has(surface):
		surface = "herbe"
	if surface == "neige" and _ambience._snow_wet > 0.5:
		surface = "neige_mouillee"
	return extra.get(surface, surface)


## Redemandé à la banque tant qu'elle ne l'a pas : un son rendu, lui, ne change plus.
func _take_of(family: String, variant: int) -> AudioStreamWAV:
	var takes: Array = _takes.get_or_add(family, [])
	if takes.is_empty():
		takes.resize(World.STEP_VARIANTS)
	if takes[variant] == null:
		takes[variant] = _ambience._bank.fetch("%s_%d" % [family, variant])
	return takes[variant]


## Ni la dernière de cette bête, ni la dernière entendue.
func _variant(id: int) -> int:
	var own: int = _last.get(id, -1)
	var open: Array[int] = []
	for i: int in World.STEP_VARIANTS:
		if i != own and i != _last_any:
			open.append(i)
	_last_any = open[_rng.randi_range(0, open.size() - 1)]
	if _bodies.has(id):
		_last[id] = _last_any
	return _last_any


## Une voix de troupeau part : si elle presse, les pas lui cèdent le temps du cri.
func make_way(kind: String, _id: int, _species: int) -> void:
	if kind in URGENT:
		if _call_left <= 0.0:
			_call_db = -80.0
		_call_left = CALL_S
		_yielding = true


## Le genre du cri décide (`make_way`), ce qui sonne vraiment sur le bus des voix dose.
func _give_way(delta: float) -> void:
	var goal := 0.0
	if _call_left > 0.0:
		_call_left -= delta
		var voice := AudioServer.get_bus_index(Buses.VOICE)
		for loud: float in [
			AudioServer.get_bus_peak_volume_left_db(voice, 0),
			AudioServer.get_bus_peak_volume_right_db(voice, 0)
		]:
			_call_db = maxf(_call_db, loud)
		goal = YIELD_DB * smoothstep(CALL_DB.x, CALL_DB.y, _call_db)
	var index := AudioServer.get_bus_index(ALL)
	var now := AudioServer.get_bus_volume_db(index)
	var pace := YIELD_DB_S if goal < now else RETURN_DB_S
	var next := move_toward(now, goal, pace * delta)
	AudioServer.set_bus_volume_db(index, next)
	_yielding = _call_left > 0.0 or next != 0.0


## Le contact reste où il a eu lieu ; la caméra, elle, bouge et tourne.
func _carry(listener: Transform3D) -> void:
	if not _sounding:
		return
	_sounding = false
	for slot in _all_slots:
		if slot.scuff.playing or slot.thud.playing:
			_sounding = true
			_place(slot, listener)


## Plus sourd au loin, du côté du contact.
func _place(slot: Slot, listener: Transform3D) -> void:
	var to := slot.at - listener.origin
	var away := to.length()
	var far := clampf(away / slot.reach, 0.0, 1.0)
	var top := slot.top
	var wet := RainCover.kept(_rain_share, away, slot.reach)
	slot.filter.cutoff_hz = top * pow(minf(FAR_HZ / top, 1.0), far) * wet
	var side := to.dot(listener.basis.x.normalized()) / maxf(away, 0.01)
	slot.pan.pan = side * lerpf(PAN.x, PAN.y, far) * smoothstep(1.0, 8.0, away)
