extends RefCounted
## Manger une carcasse dans le monde ouvert (spec 054, morceau C) : la touche tenue, la gueule du
## joueur (`mouthful.gd`) descend là où il est, et la règle (`HerdSim`) dit quand elle prend, tire
## et cède. Ici : viser ou se taire, lâcher, les sons du repas, les plaies montrées, et ce qui les
## laisse voir : la caméra du repas (`open_bite_view.gd`) et l'herbe couchée (`trodden_grass.gd`).
## Aucune règle ni horloge (`docs/systemes/mordre-et-manger.md`).
##
## À chaque image : `drive` avant que le corps avance, puis `dine` après les bêtes. `_life` est
## `open_life.gd`. Seul ce script lit `HerdSim.ends()` : la liste se vide à la lecture.
## Les lignes des bêtes, il les rend à `herd_table.gd`, qui mène leur geste.

const BiteSound := preload("res://audio/ambience/bite_sound.gd")
const Creature := preload("res://locomotion/creature.gd")
const Mouthful := preload("res://locomotion/mouthful.gd")
const OpenBodies := preload("res://world/open_bodies.gd")
const Table := preload("res://shore/shore_feeding.gd")
const TroddenGrass := preload("res://world/trodden_grass.gd")

## La sorte de repas d'une carcasse dans `now.meal`, et le détail de l'événement « mangé ».
const FLESH := 6
## Rayon où demander à la règle la carcasse la plus proche (m) : elle dit elle-même si l'on y prend.
const AROUND := 3.0
## Recherches vaines et refus de suite avant de se taire jusqu'au relâchement de la touche.
const TRIES := 3
## Plus près que cela du corps mort (m), un petit pas de plus n'aide pas.
const BESIDE := 0.05

var _life: Node3D
var _meal: Mouthful
var _grass: TroddenGrass
## Un repas de chair est en cours : la tête descend, tire, mâche ou attend la bouchée suivante.
var _on := false
## Il a renoncé : l'invite se tait jusqu'au relâchement.
var _barren := false
var _failed := 0
## La carcasse où l'on prend d'ici, telle que la règle la dit ; vide sans elle.
var _near := {}
## La prise entendue, son dernier à-coup, et s'il reste un morceau cédé à avaler.
var _grip_no := 0
var _tug := -1
var _gave := false
## Ce que pesait la carcasse tenue (kg) : la fin d'une prise peut venir sans elle.
var _dead_kg := 0.0
## Les carcasses lues au dernier mouvement du compteur, et ce que chacune montre déjà :
## numéro -> [le corps, ses bouchées].
var _count := -1
var _rows: Array = []
var _shown := {}
## La morte que la caméra montre à cette image, et si un repas est en cours, touche tenue.
var _faced: Creature
var _eats := false
## La morte du repas, celle que la règle des corps connaît (-1 : aucune), et ce que le museau d'un
## corps sans cou doit passer par-dessus elle (m) : à cou, il se penche, et rien ne change.
var _eaten := -1
var _leans := -1
var _snout := 0.0


func _init(life: Node3D) -> void:
	_life = life
	_grass = TroddenGrass.new(life._world.land)
	wear()


## Le corps du joueur est neuf, ou changé.
func wear() -> void:
	var player: Creature = _life.player
	_on = false
	_near = {}
	_meal = Mouthful.new()
	_meal.setup(player, BiteSound.PLAYER)
	_snout = OpenBodies.measure(player).snout
	if not player.fed.is_connected(_on_fed):
		player.fed.connect(_on_fed)


func is_on() -> bool:
	return _on


## Touche tenue, la gueule y est ou y retourne : l'invite « Manger » n'a plus rien à dire.
func is_eating() -> bool:
	return _eats


## La règle propose la chair : la bouche ne cherche pas une plante à côté.
func is_offered() -> bool:
	return _life.now.get("target", 0) == Table.EAT and _life.now.get("meal", -1) == FLESH


## L'invite peut dire « Manger » : la tête aurait une place où descendre.
func is_ready() -> bool:
	if _barren or _meal.is_out_of_reach():
		return false
	return _on or not _near.is_empty()


## Après la poussée du joueur (`push`), avant que le corps avance.
func drive(acting: bool, push: Vector2) -> void:
	_lead(acting, push)
	_lean()


func _lead(acting: bool, push: Vector2) -> void:
	var player: Creature = _life.player
	var dead := _look()
	_eats = false
	_faced = null
	if dead != null and _life.offered() == Table.EAT:
		# La vue de la morsure reste, le repas la prendra de là ; un pas de côté ne la perd pas.
		if _life._bite != null:
			_life._bite.stay_by(_near["id"])
		if _is_calm(push):
			_faced = dead
			_life._world._camera.bite_view.watch_beast(dead)
	if _on and not player.is_feeding():
		_on = false
		if _meal.is_pulling():
			_let_go()
	if not acting:
		_barren = false
		_failed = 0
	if not acting or not _is_calm(push):
		if _meal.is_out_of_reach() and not _eats_otherwise():
			_meal.drop()
		drop()
		_life._world._camera.bite_view.end_meal()
		return
	var sim := _rule()
	# La touche reste tenue pendant une morsure : on descendra après.
	if sim == null or _life.is_biting():
		return
	if _meal.touches():
		_meal.grip(sim)
		# Rien n'est parti et aucune fin ne viendra.
		if not player.jaws_on_skin():
			_fail()
	elif dead != null and not _barren and _meal.wants_place():
		if sim.call("can_grip"):
			_seek(sim, dead)
	elif _on and not is_offered() and not _meal.is_pulling() and not player.jaws_full():
		# Partie ou vidée pendant la descente, ou ventre plein.
		drop()
	if _on:
		_walk(player.feed_step())
	elif dead != null and _failed > 0 and not _barren and player.jaws_free():
		_walk(_closer(dead))
	# Entre deux bouchées la gueule est libre un instant : la vue reste.
	if _on or (dead != null and not _barren):
		_eats = true
		# Deux mortes côte à côte : celle que la gueule tient, pas la plus proche du moment.
		_eaten = _meal._id if _on else _near["id"]
		_life._world._camera.bite_view.keep_meal()


## Lâche tout dans l'image. Sans repas de chair, rien : la gorgée ou la plante en cours continue.
func drop() -> void:
	_eats = false
	if _on:
		_on = false
		_let_go()
	_lean()


## Mort, corps changé, voyage : plus un bruit de ce repas.
func hush() -> void:
	_gave = false
	_life._world._sound.bites.hush(BiteSound.PLAYER)


## Après les bêtes, touche tenue ou non. Les plaies d'abord : la fin d'une prise lit la bouchée sur
## le corps.
func dine(delta: float) -> void:
	var sim := _rule()
	if sim == null or not sim.has_method("flesh_count"):
		return
	_show_wounds(sim)
	_lay_grass(delta)
	for row: Dictionary in sim.call("grips"):
		if row["eater"] == BiteSound.PLAYER:
			_hold(row)
	for row: Dictionary in sim.call("ends"):
		if row["eater"] == BiteSound.PLAYER:
			_end(row)
		else:
			_life._world._herds._table.end(row)
	_meal.show(delta)


# --- Viser, ou se taire ---


## Nulle sans faune.
func _rule() -> RefCounted:
	return _life._world._herds._sim


## Le corps couché où l'on prend d'ici ; nul s'il n'y en a pas, ou s'il tombe encore.
func _look() -> Creature:
	_near = {}
	var sim := _rule()
	if sim == null or not is_offered():
		return null
	var near: Dictionary = sim.call("nearest_flesh", AROUND)
	if not near.get("in_reach", false):
		return null
	var dead := _body_of(near["id"], near["day"])
	if dead != null:
		_near = near
	return dead


## Le corps de cette morte-là, posé : le même numéro peut revenir un autre jour dans un autre corps.
func _body_of(id: int, day: int) -> Creature:
	var herds: Node3D = _life._world._herds
	var dead: Creature = herds.lying_body(id)
	if dead == null or not dead.is_settled():
		return null
	var told: Dictionary = herds.carcass(id)
	return dead if told.get("day", -1) == day else null


func _is_calm(push: Vector2) -> bool:
	var able: Creature.Motor = _life.player.motor
	var grounded := able.air == Creature.Motor.Air.GROUND
	return push.length() < Table.CALM and grounded and not able.swimming and not able.under


## La gueule est à une plante ou à l'eau.
func _eats_otherwise() -> bool:
	var player: Creature = _life.player
	return player.is_feeding() and player._feeding._kind != &"chair"


## Un essai par image. Faux n'est un échec que quand la gueule se repose d'avoir tout essayé.
func _seek(sim: RefCounted, dead: Creature) -> void:
	var player: Creature = _life.player
	if _meal.seek(dead, sim, _near["id"], _near["day"]):
		_on = true
		_life._world._camera.bite_view.eat_at(player._feed_at, dead)
	elif not _meal.wants_place() and player.jaws_free():
		_fail()


func _fail() -> void:
	_failed += 1
	_barren = _failed >= TRIES


## Vers le corps mort, pour chercher de plus près ; nul contre lui.
func _closer(dead: Creature) -> Vector2:
	var player: Creature = _life.player
	var mouth: Vector3 = player.rig.mouth_at
	var to := dead.feeding_point(mouth) - mouth
	var way := Vector2(to.x, to.z)
	if not way.is_finite() or way.length() < BESIDE:
		return Vector2.ZERO
	return way.normalized()


## Mains libres, le corps va où la gueule le demande, comme sur la rive (`shore_feeding.gd`,
## `_feed`) : à petits pas, à reculons sans demi-tour, jamais vers une eau plus profonde.
func _walk(step: Vector2) -> void:
	var player: Creature = _life.player
	var able := player.motor
	player.wish = Vector2.ZERO
	if step == Vector2.ZERO:
		return
	var forth := step.dot(able.forward()) > -0.3
	var way := step if forth else able.forward()
	var land: Node3D = _life.land
	var there := able.position + way * (0.2 if forth else -0.2)
	var deeper: bool = land.depth_at(there) > maxf(Table.WADE, land.depth_at(able.position))
	if deeper or _life.solids.blocks(player, there):
		return
	player.wish = way
	player.wish_speed = able.walk_speed * Table.STEP_PACE * (1.0 if forth else -1.0)


## La règle des corps laisse passer le museau d'une tête d'un bloc sur la morte qu'il mange, et sur
## elle seule ; le repas fini, elle l'en retire à petits pas.
func _lean() -> void:
	var on := _eaten if _on or _eats else -1
	if on < 0 and _leans < 0:
		return
	_leans = on
	var sim := _rule()
	if sim != null and sim.has_method("lean_over"):
		sim.call("lean_over", on, _snout)


func _let_go() -> void:
	_gave = false
	_meal.drop()
	var sim := _rule()
	if sim != null:
		sim.call("let_go")


# --- La prise ---


func _hold(row: Dictionary) -> void:
	var dead := _body_of(row["id"], row["day"])
	if dead == null:
		# Son corps n'est plus là : on ne tire pas sur du vide.
		_on = false
		_let_go()
		return
	_dead_kg = row["carcass_g"] / 1000.0
	var bites: BiteSound = _life._world._sound.bites
	var no: int = row["grip_no"]
	if no != _grip_no:
		_grip_no = no
		_tug = -1
		_failed = 0
		bites.grip(BiteSound.PLAYER, _mass(), _dead_kg, _mouth(), _matter(row), _hide(row))
	var tug: int = row["tug"]
	if tug != _tug:
		_tug = tug
		bites.tug(
			BiteSound.PLAYER,
			_mass(),
			_dead_kg,
			_mouth(),
			_matter(row),
			tug,
			row["tugs"],
			_hide(row),
			row["pull_pm"]
		)
	_meal.pull(dead, row)


## Un refus ne s'entend pas : seule la tête se relève, et cherche à côté.
func _end(row: Dictionary) -> void:
	var bites: BiteSound = _life._world._sound.bites
	var refused: bool = row.get("refused", false)
	var gave: bool = row.get("gave", false)
	_dead_kg = row.get("carcass_g", _dead_kg * 1000.0) / 1000.0
	if refused:
		_fail()
	elif gave:
		_gave = true
		bites.gave(
			BiteSound.PLAYER,
			_mass(),
			_dead_kg,
			_mouth(),
			_matter(row),
			_hide(row),
			row.get("torn_mm", 0)
		)
	elif not _life.now.get("over", false):
		bites.let_go(BiteSound.PLAYER, _mass(), _dead_kg, _mouth(), _matter(row))
	_meal.end(row)


func _on_fed(step: StringName, _at: Vector3) -> void:
	var player: Creature = _life.player
	if player._feeding == null or player._feeding._kind != &"chair":
		return
	if step == &"chew":
		_life._ambience.chew(&"chair", _mass())
	elif step == &"swallow" and _gave:
		_gave = false
		_life._world._sound.bites.gulp(BiteSound.PLAYER, _mass(), _mouth())


func _mass() -> float:
	return _life.player.motor.mass


func _mouth() -> Vector3:
	return _life.player.rig.mouth_at


## Ce que les dents tiennent, pour le son.
func _matter(row: Dictionary) -> StringName:
	var layer: int = row.get("layer", 0)
	return BiteSound.MATTERS[clampi(layer, 0, BiteSound.MATTERS.size() - 1)]


## Un cuir épais, tant qu'on tire sur la peau.
func _hide(row: Dictionary) -> float:
	var thick: bool = row.get("thick", false)
	return 1.0 if thick and row.get("layer", 0) == 0 else 0.0


# --- Les plaies ---


## Chaque carcasse porte ce que la règle en a laissé, mangée par qui que ce soit. Un corps jamais vu
## arrive déjà entamé ; les autres perdent leur chair sous nos yeux.
func _show_wounds(sim: RefCounted) -> void:
	var count: int = sim.call("flesh_count")
	if count != _count:
		_count = count
		_rows = sim.call("carcasses")
		_forget_gone()
	for row: Dictionary in _rows:
		var id: int = row["id"]
		var dead := _body_of(id, row["day"])
		if dead == null:
			continue
		var told := [dead.get_instance_id(), row["count"]]
		var was: Array = _shown.get(id, [])
		if was == told:
			continue
		_shown[id] = told
		var bites: Array = row["bites"]
		if not bites.is_empty():
			dead.show_bites(row, was.is_empty() or was[0] != told[0])


## Dès que la bête s'abat, avant même qu'elle soit posée.
func _lay_grass(delta: float) -> void:
	var herds: Node3D = _life._world._herds
	var player: Creature = _life.player
	_grass.follow(delta)
	for row: Dictionary in _rows:
		var id: int = row["id"]
		var dead: Creature = herds.lying_body(id)
		if dead == null:
			_grass.forget(id)
		else:
			_grass.under(id, dead, player.motor.position, delta)
	_grass.around(player, _on, delta)
	_grass.between(player, _shown_beast(), delta)


## Le corps que la caméra d'épaule montre : la morte à manger, sinon la bête à mordre.
func _shown_beast() -> Creature:
	var prey: Creature = _life._bite.faced() if _life._bite != null else null
	if is_instance_valid(_faced):
		prey = _faced
	_faced = null
	return prey


func _forget_gone() -> void:
	var kept := {}
	for row: Dictionary in _rows:
		kept[row["id"]] = true
	for id: int in _shown.keys():
		if not kept.has(id):
			_shown.erase(id)
			_grass.forget(id)
