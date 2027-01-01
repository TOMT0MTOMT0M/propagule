extends "res://world/open_fallen_wood_runs.gd"
## Le décor de la preuve 048 (`open_herd_wood_proof.gd`) : la hêtraie, le joueur, la faune de ce
## monde, les ordres du pilote, les bois d'essai, et ce qu'un corps prend dans un bois.

const OpenHerds := preload("res://world/open_herds.gd")

const WALK := 2
const FLEE := 3
const THREATEN := 4
const CHARGE := 5
const HUNT := 6
## Caractères (`HerdSim.body`) : ceux qui attaquent (territoriale, chasseuse), et la sociable.
const FIERCE: Array[int] = [1, 2]
const SOCIABLE: Array[int] = [3]
const FEARFUL: Array[int] = [0]
## Rang d'une espèce dans la faune du jeu, de la plus légère à la plus lourde : aucune masse n'est
## écrite ici, la preuve suit la faune. Celle-ci suit la taille du joueur au départ (pour mille) :
## pour de très petites bêtes, un petit joueur.
const SMALLEST := 0.0
const MIDDLING := 0.5
const LARGEST := 1.0
const FAUNAS := [[500, SMALLEST], [1000, SMALLEST], [1000, MIDDLING], [1000, LARGEST]]
## Ce que la peau du tronc peut entrer dans un bois qui arrête (m).
const INTO := 0.05
## De combien chacun des deux fûts serre la bête (m).
const SQUEEZE := 0.08
## Une bête a tant de secondes pour passer ou renoncer, et reste arrêtée au plus tant.
const PATIENCE := 20.0
const STUCK := 3.0
## Réveils à voir.
const WAKES := 100
const CROWD := 24
## Le long tronc d'essai (m), ce qu'une bête peut y perdre en plus du détour (s), et le recul qui
## compte pour un changement de côté (m).
const LONG := 10.0
const LOST := 1.5
const TURNED := 0.4
## Temps laissé à une bête pour rejoindre les siennes (s). Plus court que les 35 s au bout
## desquelles un groupe change de coin (`mind.rs`, `STAY`) : il viendrait à elle sans qu'elle bouge.
const ALONE := 30.0
## Et celui où l'on regarde une sociable, sans la juger : sa curiosité, puis le retour (s).
const WATCHED := 60.0
## Elle part d'autant de fois la distance de rappel ; sa place, derrière le tronc (m).
const AWAY := 1.5
const NEST := 4.5
## Charges à voir, et temps laissé à chacune (s).
const CHARGES := 6
## Bout bouché : un corps qui va et vient dans tant de mètres ne s'en sort pas ; temps d'une fuite.
const PACING := 1.5
const FLIGHT := 40.0
const CHARGE_TIME := 40.0
const NEARBY := 5.8
## Banc de coût : images d'une prise (le joueur y fait un tour entier, toujours le même), groupes de
## quatre prises (sans, avec, avec, sans), premières images laissées de côté, pires images décrites.
const LAP := 314
const BLOCKS := 4
const WARM := 20
const WORST := 5


class Traces:
	extends Node

	func add_body(_body: Node3D) -> void:
		pass


var _herds: OpenHerds
var _hero: Creature
var _country: RefCounted
## Les ordres du pilote, par numéro de bête, et la place autour de laquelle on garde les autres.
var _orders := {}
var _spot := Vector2.INF
var _species := -1
var _turns := 0
## Fiches de bêtes écartées par `_command` qui menacent, chargent ou chassent pourtant.
var _elsewhere := 0
## Bêtes de la foule du banc de coût.
var _crowd := 0
## Où va la bête que mène le pilote, à la place d'un cap fixe ; `INF` : aucun but.
var _target := Vector2.INF
## Les morceaux du tronc d'essai, et le carré où chacun est.
var _laid: Array[Array] = []
## Ce que `_sweep` a retiré.
var _swept: Array[Array] = []
var _timbers_then: Array[Timber] = []
## Comparer, à chaque image, ce que la règle saute à ce qu'elle aurait fait (`_compare`).
var _comparing := false
var _seen_same := {"free": 0, "met": 0, "wrong": 0}
## Pourquoi le dernier appel n'a pas fait venir ses bêtes ; et la place qu'il faut entre le joueur
## et la bête pour qu'elle apparaisse (m).
var _absent := ""
var _room := 0.0


## Une règle est coupée : la preuve doit échouer.
func _is_cut() -> bool:
	var asked := OS.get_cmdline_user_args()
	return "--cut=return" in asked or "--cut=beasts" in asked


## Écrit tout de suite : un essai arrêté au délai garde ce qu'il a vu.
func _check(what: String, good: bool) -> void:
	printerr("  %s  %s" % ["ok  " if good else "FAIL", what])
	if not good:
		_bad.append(what)


func _open() -> void:
	_land.trail = Traces.new()
	_land.river = _land._nothing
	var eye := Camera3D.new()
	root.add_child(eye)
	eye.position = Vector3(0.0, 500.0, 0.0)
	eye.make_current()
	_hero = await _body(800)

	_read_timbers()
	if not InputMap.has_action("creature_crouch"):
		InputMap.add_action("creature_crouch")
	_country = ClassDB.instantiate("CountrySim")
	_country.call("open", 1, PackedByteArray(), 1, false)
	_populate(1000)


## La faune d'un joueur de cette taille (pour mille) : celle d'un petit joueur est plus petite.
func _populate(size: int) -> void:
	if _herds != null:
		_herds.free()
	_herds = OpenHerds.new()
	root.add_child(_herds)
	var recipe := CreatureBody.resized(CreatureBody.sample(HERO), size)
	_herds.open(_land, _hero, _country, 1, SITE, recipe)
	_herds.witness = _command
	if "--cut=beasts" not in OS.get_cmdline_user_args():
		_herds.set("trunks", _trunks)


## Seules les bêtes du groupe posé ici restent ; le pilote récrit les ordres des siennes.
func _command(orders: Array[Dictionary]) -> void:
	if _crowd > 0:
		_forge(orders)
		return
	for k in range(orders.size() - 1, -1, -1):
		var order := orders[k]
		var at := _herds._to_local(order["at"])
		if order["species"] != _species or at.distance_to(_spot) > 60.0:
			_elsewhere += int(order["posture"] in [THREATEN, CHARGE, HUNT])
			orders.remove_at(k)
			continue
		var wanted: Dictionary = _orders.get(order["id"], {})
		order.merge(wanted, true)
		if _target != Vector2.INF and not wanted.is_empty() and _herds._beasts.has(order["id"]):
			var to: Vector2 = _target - _herds._beasts[order["id"]].body.motor.position
			order["heading"] = atan2(to.x, to.y)
			order["gaze"] = _herds._to_world(_target)


## Une image du monde ouvert, dans son ordre (`open_world.gd`, `_process`).
func _turn() -> void:
	_herds.part(FRAME, {}, _trunks)
	_trunks.follow(_hero, FRAME)
	_herds.step_aside(FRAME)
	_hero.advance(FRAME)
	_trunks.rest()
	if _comparing:
		_compare()
	_herds.follow(FRAME)
	_land.ground.follow(_hero.motor.position, Vector2.DOWN, 0.0)
	_turns += 1


## L'espèce de la faune à ce rang de masse, parmi celles de ces caractères (toutes, sans en donner).
## `bold` : une qui n'est pas plus faible que le joueur, et l'attaque donc. -1 : aucune.
func _pick(rank: float, natures: Array[int] = [], bold := false) -> int:
	var found: Array[Vector2i] = []
	for k: int in _herds._sim.call("species_count"):
		var entry: Dictionary = _herds._sim.call("body", k)
		if entry.is_empty() or (bold and int(entry["gap"]) < 0):
			continue
		if natures.is_empty() or int(entry["temperament"]) in natures:
			found.append(Vector2i(entry["mass_g"], k))
	if found.is_empty():
		return -1
	found.sort()
	var chosen := found[roundi(rank * (found.size() - 1))]
	printerr(
		(
			"  species %d, %.1f kg, of %d from %.1f to %.1f kg"
			% [chosen.y, chosen.x / 1000.0, found.size(), found[0].x / 1000.0, found[-1].x / 1000.0]
		)
	)
	return chosen.y


## Le joueur se pose, puis un groupe s'éveille autour de `at` par la voie du jeu.
func _call_up(species: int, at: Vector2, count: int, hero: Vector2) -> Array:
	_orders.clear()
	_herds.clear()
	await _put(_hero, hero, Vector2.RIGHT)
	_hero.wish = Vector2.ZERO
	_hero.wish_speed = 0.0
	_species = species
	_spot = at
	_turn()
	_herds._sim.call("summon", species, _herds._to_world(at), count)
	_herds.at_once = 60.0
	_absent = ""
	var refused := 0
	var since := Time.get_ticks_msec()
	while Time.get_ticks_msec() - since < 60000:
		_turn()
		await process_frame
		var found := _herds._beasts.values().filter(
			func(beast: OpenHerds.Beast) -> bool:
				return beast.placed and not beast.unseen and not beast.downy
		)
		if found.size() >= count:
			return found
		# Une place refusée à un corps prêt le restera : on n'attend pas le délai.
		_absent = _why_absent(found.size(), count)
		refused = refused + 1 if _absent.begins_with("refused") else 0
		if refused > 120:
			return []
	return []


## Ce qui manque encore aux bêtes appelées ; `refused` quand le corps est prêt et sa place non.
func _why_absent(here: int, count: int) -> String:
	var growing := 0
	for beast: OpenHerds.Beast in _herds._beasts.values():
		if beast.placed:
			continue
		if not beast.body.is_grown():
			growing += 1
			continue
		if beast.told.is_empty():
			continue
		var at := _herds._to_local(beast.told["at"])
		var gap := _hero.motor.position.distance_to(at)
		if not _herds._bears(at):
			return "refused, the ground does not bear at %s" % at
		if not _herds._bodies.is_free(_hero, beast.body, at):
			return "refused, %.1f m from the player, %.1f needed" % [gap, _room_for(beast.body)]
		if not _herds._may_appear(beast.body, at):
			return "refused, in the player's sight"
		if Time.get_ticks_msec() < beast.barred:
			return "refused, no place clear of the wood near %s" % at
	if growing > 0:
		return "%d of %d came, %d skins still growing" % [here, count, growing]
	return "%d of %d came, %d told by the rule" % [here, count, _herds._beasts.size()]


## Pourquoi une bête qui a marché sans être vue ne se remontre pas.
func _why_hidden(beast: OpenHerds.Beast) -> String:
	var at := beast.body.motor.position
	if beast.downy:
		return "down still growing"
	if not _herds._bears(at):
		return "the ground does not bear"
	if not _herds._bodies.is_free(_hero, beast.body, at):
		return "against the player"
	if not _herds._may_appear(beast.body, at):
		return "in the player's sight"
	if not _trunks.clear_place(beast.body, at, beast.body.motor.heading).is_finite():
		return "no place clear of the wood"
	return "not asked again yet"


## `--trace` : où est ce corps par rapport à `mark`, toutes les `every` images.
func _trace(i: int, every: int, body: Creature, mark: Vector2, told := {}) -> void:
	if i % every != 0 or "--trace" not in OS.get_cmdline_user_args():
		return
	var at := body.motor.position - mark
	var wish := body.wish
	printerr(
		(
			"    %.1f s: %.2f %.2f, %.1f m/s, faces %.0f, wants %.1f m/s to %.0f, against %s, posture %s"
			% [
				i * FRAME,
				at.x,
				at.y,
				body.motor.speed,
				rad_to_deg(body.motor.heading),
				body.wish_speed,
				rad_to_deg(atan2(wish.x, wish.y)),
				_trunks.walk_of(body).by != null,
				told.get("posture", "-")
			]
		),
		_say_round(body)
	)


## Le détour qu'elle suit : ce qui reste jusqu'à son coin, de combien son cap s'en écarte, le temps
## compté contre un bois, et les bouts laissés.
func _say_round(body: Creature) -> String:
	var turn: OpenTrunks.Round = _trunks._rounds.get(body)
	if turn == null:
		return ""
	var mark := turn.far if turn.at_end else turn.near
	var to := mark - body.motor.position
	return (
		", round %s, corner %.1f m and %.0f degrees off, held %.2f s, %d ends left, waits %.1f s"
		% [
			turn.under_way,
			to.length(),
			rad_to_deg(angle_difference(body.motor.heading, atan2(to.x, to.y))),
			turn.held,
			turn.shut.size(),
			turn.wait
		]
	)


## Ce qu'il faut entre le joueur et ce corps pour qu'il apparaisse (`OpenBodies.is_free`).
func _room_for(body: Creature) -> float:
	var bodies := _herds._bodies
	return bodies._frame_of(_hero).reach() + bodies.measure(body).reach()


## Du même côté du tronc que le milieu des autres.
func _is_beside(body: Creature, others: Array, line: Line) -> bool:
	var sides := 0.0
	for beast: OpenHerds.Beast in others:
		if is_instance_valid(beast.body):
			sides += (beast.body.motor.position - line.at).dot(line.way)
	return sides * (body.motor.position - line.at).dot(line.way) > 0.0


## À quelle distance de sa place est ce corps (m). Après une alerte, la règle refait le coin du
## groupe sur la bête la plus au milieu (`mind.rs`, `inmost`).
func _gap_home(body: Creature, others: Array) -> float:
	var places: Array[Vector2] = []
	var middle := Vector2.ZERO
	for beast: OpenHerds.Beast in others:
		if is_instance_valid(beast.body):
			places.append(beast.body.motor.position)
			middle += places[-1]
	if places.is_empty():
		return INF
	middle = (middle + body.motor.position) / (places.size() + 1)
	var inmost := places[0]
	for at in places:
		if at.distance_to(middle) < inmost.distance_to(middle):
			inmost = at
	return body.motor.position.distance_to(inmost)


## Celle qui charge, assez loin du joueur pour qu'un bois tienne entre eux.
func _charging(found: Array) -> OpenHerds.Beast:
	for beast: OpenHerds.Beast in found:
		if not is_instance_valid(beast.body) or not beast.told.get("posture", 0) in [CHARGE, HUNT]:
			continue
		var gap: float = beast.body.motor.position.distance_to(_hero.motor.position)
		if gap > _room_for(beast.body) + 2.0:
			return beast
	return null


## La place entre ce point et la plus proche de ces bêtes (m).
func _gap_between(found: Array, at: Vector2) -> float:
	var least := INF
	for beast: OpenHerds.Beast in found:
		if is_instance_valid(beast.body):
			least = minf(least, beast.body.motor.position.distance_to(at))
	return least


## La distance (m) au-delà de laquelle une bête au calme regagne sa place parmi les siennes : la
## formule de la règle (`mind.rs`, `strayed` et `spacing`), avec la demi-longueur du corps debout.
func _recall(species: int) -> float:
	var recipe: PackedByteArray = _herds._sim.call("body", species)["recipe"]
	var drawn: Dictionary = ClassDB.class_call_static("FaunaSim", "outline", recipe, false)
	var half: float = float(drawn["length"]) * 0.5
	return 1.5 * (2.0 * half + 2.0) + 3.0


## Elle contourne d'avance ce bois, et non un autre plus loin.
func _goes_round(body: Creature, timber: Timber) -> bool:
	var turn: OpenTrunks.Round = _trunks._rounds.get(body)
	if turn == null or not turn.under_way:
		return false
	return turn.far.distance_to(timber.by(turn.far)) < _trunks.walk_of(body).girth + 1.0


# --- Bois d'essai et mesures ---


## La place dégagée la plus plate à moins de 60 m, que l'on traverse vers les x ; `room` : libre de
## part et d'autre.
func _open_line(body: Creature, wide: float, room: float) -> Line:
	var walk := _trunks.walk_of(body)
	var best: Line = null
	var least := INF
	for k in 1681:
		var line := Line.new()
		line.at = _home + Vector2(k % 41 - 20, k / 41 - 20) * 3.0
		line.way = Vector2.RIGHT
		line.wide = wide
		line.run = wide + walk.length + 1.5
		line.begin = line.at - line.way * line.run
		line.timber = Timber.new()
		if _block_at(line.at) == null or not _is_open(line, room, 0.16):
			continue
		var rough := _roughness(line, room)
		if rough < least:
			least = rough
			best = line
	return best


## Ce que le sol monte et descend sur cette place (m).
func _roughness(line: Line, room: float) -> float:
	var low := INF
	var high := -INF
	for along: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		for hand: float in [-1.0, 0.0, 1.0]:
			var p := line.at + line.way * line.run * along + line.way.orthogonal() * room * hand
			var level: float = _land.ground.height(p.x, p.y)
			low = minf(low, level)
			high = maxf(high, level)
	return high - low


## Le solide d'un fût debout, tel que la table le range.
func _post(at: Vector2, radius: float, high: float) -> WoodSolid:
	var solid := WoodSolid.new()
	solid.at = at
	solid.half = Vector2.ONE * radius * OpenTrunks.FLARE
	solid.reach = solid.half.x
	solid.base = _land.ground.height(at.x, at.y)
	solid.top = solid.base + high
	return solid


func _block_at(at: Vector2) -> Sower.Block:
	for index: Vector2i in _low._blocks:
		var away := at - _low._corner(index)
		if minf(away.x, away.y) >= 0.0 and maxf(away.x, away.y) < Understory.SIDE:
			return _low._blocks[index]
	return null


## Couche un tronc d'essai dans le sous-bois, comme le jeu range les siens : une file d'ovales qui
## se recouvrent, chacun à la hauteur de son sol. `thick` : sa demi-épaisseur, la moitié de sa
## hauteur sans elle. `_take_up` le retire.
func _lay_log(at: Vector2, turn: float, long: float, high: float, thick := 0.0) -> Timber:
	var timber := Timber.new()
	timber.title = &"trunk_laid"
	timber.at = at
	timber.way = Vector2.from_angle(turn)
	timber.half = long * 0.5
	var block := _block_at(at)
	var corner := Vector2.ZERO
	for index: Vector2i in _low._blocks:
		if _low._blocks[index] == block:
			corner = _low._corner(index)
	var count := ceili(long / Understory.PART)
	for k in count:
		var lump := Sower.Lump.new()
		var spot := at + timber.way * ((k + 0.5) / count - 0.5) * long
		var on := spot + timber.way * 0.5
		var off := spot - timber.way * 0.5
		lump.at = spot - corner
		lump.half = Vector2(Understory.PART, thick if thick > 0.0 else minf(high * 0.5, 0.4))
		lump.turn = turn
		lump.base = _land.ground.height(spot.x, spot.y)
		lump.top = lump.base + high
		lump.flat = 0.4
		lump.rise = _land.ground.height(on.x, on.y) - _land.ground.height(off.x, off.y)
		timber.solids.append(OpenTrunks.solid_of(spot, lump))
		_laid.append([block, lump])
	_put_down()
	return timber


## Les morceaux posés entrent dans leur carré, la table se relit.
func _put_down() -> void:
	for entry: Array in _laid:
		if not entry[0].lumps.has(entry[1]):
			entry[0].lumps.append(entry[1])
	_trunks._seen_at = Vector2.INF


func _take_up() -> void:
	for entry: Array in _laid:
		entry[0].lumps.erase(entry[1])
	_laid.clear()
	_trunks._seen_at = Vector2.INF


## Plus un arbre ni un bois semé : le tronc d'essai, seul, compte. `_unsweep` rend tout.
func _sweep() -> void:
	_clear_trees()
	_timbers_then = _timbers.duplicate()
	_timbers.clear()
	for block: Sower.Block in _low._blocks.values():
		_swept.append([block, block.lumps.duplicate()])
		block.lumps.clear()
	_trunks._seen_at = Vector2.INF


func _unsweep() -> void:
	_take_up()
	_woods.pool.buckets = _trees
	_timbers.assign(_timbers_then)
	for entry: Array in _swept:
		entry[0].lumps.assign(entry[1])
	_swept.clear()


func _stem(at: Vector2, radius: float) -> void:
	var world := at + Vector2(_land.ground.anchor) * STEP
	var key := Vector2i((world / 32.0).floor())
	var spot := world - Vector2(key) * 32.0
	var stems: PackedFloat32Array = _woods.pool.buckets.get(key, PackedFloat32Array())
	stems.append_array([spot.x, 0.0, spot.y, 0.0, 1.0, 0.0, 0.0, radius])
	_woods.pool.buckets[key] = stems


## Combien de temps un corps qui veut avancer reste sur place, à `room` près (m).
class Still:
	var body: Creature
	var room := 0.3
	var longest := 0.0
	var _since := 0.0
	var _mark := Vector2.ZERO

	func _init(whose: Creature, within := 0.3) -> void:
		body = whose
		room = within
		_mark = body.motor.position

	func follow(delta: float) -> void:
		_since += delta
		if body.wish_speed < 0.1 or body.wish == Vector2.ZERO:
			_since = 0.0
		if _since == 0.0 or body.motor.position.distance_to(_mark) > room:
			_mark = body.motor.position
			_since = 0.0
		longest = maxf(longest, _since)


## De combien la peau du tronc, ou celle du crâne, entre dans un bois qui arrête ce corps (m). Un
## bois que la règle dit entamé ne compte pas, mais seulement jusqu'à `HOLD` fois la limite :
## au-delà, la preuve ne la croit plus sur parole. `downhill` : sur une pente cherchée exprès, si.
func _into(body: Creature, solids: Array, skull: bool, downhill := false) -> float:
	var out := -INF
	var walk := _trunks.walk_of(body)
	var plan := body.plan
	for solid: Obstacles.Solid in solids:
		if solid.at.distance_to(body.motor.position) > solid.reach + walk.length + 1.0:
			continue
		var top: float = solid.top
		if solid is WoodSolid:
			top = solid.top_at(body.motor.position)
		# Un bois qu'elle enjambe : `_under` le mesure.
		var high := (top - body.motor.height) / (Rule.STRIDE * walk.hip)
		if high < 1.0 or ((downhill or high < OpenTrunks.HOLD) and _is_held(walk, solid)):
			continue
		for i: int in [plan.head] if skull else plan.trunk:
			var bone := plan.bones[i]
			var frame: Transform3D = body.rig.pose[i]
			var long := bone.head.distance_to(bone.tail)
			for k in 5:
				var p := frame.origin + frame.basis.y * long * k / 4.0
				var wide := lerpf(bone.radius_head, bone.radius_tail, k / 4.0)
				if p.y - wide < top:
					out = maxf(out, wide - Rule.edge(solid, Vector2(p.x, p.z)).z)
	return out


## Où ce corps est, vu du bois, quand il y entre le plus, et ce que la règle en mesure.
func _say_where(body: Creature, line: Line) -> String:
	var walk := _trunks.walk_of(body)
	var motor := body.motor
	var at := motor.position - line.at
	var rule := -INF
	for solid: WoodSolid in line.timber.solids:
		var one := OpenTrunks._deepest(
			walk, solid, motor.position, motor.forward(), walk.snout, walk.rump
		)
		rule = maxf(rule, one.z)
	return (
		" (at %.2f along, %.2f across, %.0f degrees off, turning %.1f, rule %.3f)"
		% [
			at.dot(line.timber.way),
			at.dot(line.way),
			rad_to_deg(motor.forward().angle_to(line.way)),
			motor.turn_rate,
			rule
		]
	)


## Vrai si la règle tient ce bois pour franchi. Ceux de la preuve sont des copies, sans numéro.
func _is_held(walk: OpenTrunks.Walk, solid: Obstacles.Solid) -> bool:
	return walk.solids.any(
		func(own: Obstacles.Solid) -> bool:
			return own.at.distance_to(solid.at) < 0.05 and walk.held.has(own.id)
	)


## De combien la peau du tronc passe sous le dessus d'un bois, là où elle le surplombe (m) : ce
## qu'on voit entrer dans un bois enjambé.
func _under(body: Creature, solids: Array) -> float:
	var out := 0.0
	for solid: WoodSolid in solids:
		if solid.at.distance_to(body.motor.position) > solid.reach + 3.0:
			continue
		for i: int in body.plan.trunk:
			var bone := body.plan.bones[i]
			var frame: Transform3D = body.rig.pose[i]
			for k in 5:
				var p := frame.origin + frame.basis.y * bone.head.distance_to(bone.tail) * k / 4.0
				var wide := lerpf(bone.radius_head, bone.radius_tail, k / 4.0)
				var spot := Vector2(p.x, p.z)
				if Rule.edge(solid, spot).z < 0.0:
					out = maxf(out, solid.over(spot, _trunks._solids) - (p.y - wide))
	return out


## Tout le bois autour d'un point, tel qu'il est semé, sans passer par la table du joueur.
func _wood_by(at: Vector2, reach: float) -> Array:
	var out := []
	for trunk: Vector3 in _woods.obstacles(at, reach):
		var solid := WoodSolid.new()
		solid.at = Vector2(trunk.x, trunk.y)
		solid.half = Vector2.ONE * trunk.z * OpenTrunks.FLARE
		solid.reach = solid.half.x
		solid.base = _land.ground.height(trunk.x, trunk.y)
		solid.top = solid.base + trunk.z * OpenTrunks.TALL
		out.append(solid)
	var fallen: Dictionary = _low.obstacles(at, reach)
	for lump: RefCounted in fallen:
		out.append(OpenTrunks.solid_of(fallen[lump], lump))
	return out


## Ce que la règle verrait de ce pas : l'enfoncement, si elle touche, et les bois enjambés.
func _would_meet(walk: OpenTrunks.Walk, body: Creature, held: Dictionary, delta: float) -> Array:
	var motor := body.motor
	var heading := motor.heading + motor.turn_rate * delta
	var ahead := Vector2(sin(heading), cos(heading))
	var step := motor.speed * delta
	var kept := walk.held
	walk.held = held.duplicate()
	_trunks._for_beast = true
	var stops := _trunks._sort(walk, motor, motor.position, ahead, step)
	var deep := _trunks._worst(walk, stops, motor.position + ahead * step, ahead)
	_trunks._for_beast = false
	var over := walk.held.size()
	walk.held = kept
	return [deep if deep > -OpenTrunks.SKIN else -INF, over]


## Là où les arbres et les bois couchés sont les plus serrés, au sec.
func _densest() -> Vector2:
	var best := _home
	var most := -1
	for timber in _timbers:
		if timber.at.distance_to(_home) > 90.0 or _fall(timber.at).length() > 0.25:
			continue
		if _land.ground.height(timber.at.x, timber.at.y) < 1.5:
			continue
		var many := 0
		for other in _timbers:
			many += int(other.at.distance_to(timber.at) < 20.0)
		if many > most:
			most = many
			best = timber.at
	return best


func _fall(at: Vector2) -> Vector2:
	var ground := _land.ground
	return (
		Vector2(
			ground.height(at.x + 2.0, at.y) - ground.height(at.x - 2.0, at.y),
			ground.height(at.x, at.y + 2.0) - ground.height(at.x, at.y - 2.0)
		)
		/ 4.0
	)


## De combien un corps posé là, du museau à la croupe, entre dans un bois qu'il remarque (m).
func _stands_in(body: Creature, at: Vector2, heading: float) -> float:
	var walk := _trunks.walk_of(body)
	var ahead := Vector2(sin(heading), cos(heading))
	var out := -INF
	for solid: WoodSolid in _wood_by(at, walk.length + 4.0):
		if solid.top - solid.base < Rule.UNDERFOOT * walk.hip:
			continue
		for off: float in [0.0, walk.snout, walk.rump]:
			out = maxf(out, walk.girth - Rule.edge(solid, at + ahead * off).z)
	return out


## Pourquoi cette bête est dans un solide : ce que la règle savait à cette image.
func _say_inside(body: Creature, deep: float, turn: int, held: int, far: float) -> void:
	var walk := _trunks.walk_of(body)
	var pressed := 0
	# Le plus haut des bois que la règle dit entamés, au-dessus de ses pieds.
	var crossed := 0.0
	# Ce que les disques de la règle voient, eux.
	var discs := -INF
	for solid in walk.solids:
		for off: float in [0.0, walk.snout, walk.rump, walk.snout * 0.5, walk.rump * 0.5]:
			var at: Vector2 = body.motor.position + body.motor.forward() * off
			discs = maxf(discs, walk.girth - Rule.edge(solid, at).z)
		pressed += int(Rule.edge(solid, body.motor.position).z < walk.girth + 1.0)
		if solid is WoodSolid and walk.held.has(solid.id):
			crossed = maxf(crossed, solid.top_at(body.motor.position) - body.motor.height)
	printerr(
		(
			"INSIDE: turn %d, %.3f m, held for %d turns, %.1f m from the table, off the plan by %.3f m"
			% [turn, deep, held, far, walk.clear.distance_to(body.motor.position)]
		),
		(
			", %d solids by it, its discs %.3f m in, turning %.2f rad/s, %.1f m/s, meets %s"
			% [
				pressed,
				discs,
				body.motor.turn_rate,
				body.motor.speed,
				"nothing" if walk.by == null else str(walk.by.at)
			]
		),
		(
			", a wood she crosses is %.2f m over her feet for a limit of %.2f"
			% [crossed, Rule.STRIDE * walk.hip]
		)
	)


## Ce que le plus court tour par un bout ajoute au trajet droit (m).
func _detour(
	at: Vector2, side: Vector2, half: float, reach: float, begin: Vector2, goal: Vector2
) -> float:
	var best := INF
	var cross := side.orthogonal() * reach
	if (goal - begin).dot(cross) < 0.0:
		cross = -cross
	for hand: float in [1.0, -1.0]:
		var end := at + side * half * hand
		var path := begin.distance_to(end - cross) + reach * 2.0 + (end + cross).distance_to(goal)
		best = minf(best, path)
	return best - begin.distance_to(goal)


## Les fiches d'une foule que la règle ne connaît pas : chacune court, et change de cap en restant
## près du joueur.
func _forge(orders: Array[Dictionary]) -> void:
	orders.clear()
	for k in _crowd:
		var id := 900000001 + k
		var beast: OpenHerds.Beast = _herds._beasts.get(id)
		var at := _spot + Vector2.from_angle(k * 2.4) * (3.0 + k * 0.5)
		var heading := k * 1.7 + floorf(_turns / 90.0 + k * 0.3) * 2.1
		if beast != null and beast.placed:
			at = beast.body.motor.position
			var back := _hero.motor.position - at
			if back.length() > 15.0:
				heading = atan2(back.x, back.y)
		(
			orders
			. append(
				{
					"id": id,
					"group": 1,
					"species": _species,
					"seed": k + 1,
					"at": _herds._to_world(at),
					"heading": heading,
					# Comparées à la règle entière, elles s'arrêtent aussi, chacune à son tour.
					"pace": 0.0 if _comparing and (k + _turns / 180) % 4 == 0 else 0.7,
					"posture": FLEE,
					"strikes": false,
					"wary": false
				}
			)
		)


func _compare() -> void:
	for beast: OpenHerds.Beast in _herds._beasts.values():
		if not beast.placed or beast.unseen:
			continue
		var body := beast.body
		var at := body.motor.position
		var walk := _trunks.walk_of(body)
		if walk.motor != body.motor or at.distance_to(_trunks._seen_at) > OpenTrunks.AROUND:
			continue
		var held := walk.held.duplicate()
		var hand := walk.hand_left
		_trunks._for_beast = true
		var free := _trunks._is_free(body, FRAME)
		_trunks._for_beast = false
		var own := walk.solids
		# Par ce que `_is_free` a trié, comme en jeu ; puis par tout, relu sur-le-champ.
		var mine := _would_meet(walk, body, held, FRAME)
		_trunks._beside_of = null
		walk.solids = _trunks._solids.near(at, maxf(walk.snout, -walk.rump) + walk.girth + 5.0)
		var all := _would_meet(walk, body, held, FRAME)
		walk.solids = own
		walk.held = held
		walk.hand_left = hand
		_seen_same["free" if free else "met"] += 1
		_seen_same["wrong"] += int(mine != all or (free and all != [-INF, 0]))
