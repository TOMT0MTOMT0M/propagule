extends RefCounted
## L'herbe couchée sous une carcasse et autour de celui qui la mange : sans elle, les brins cachent
## la morte et la plaie. Le moyen est celui des pas : la carte des traces (`landscape/trail.gd`,
## `body`). Elle relève l'herbe d'elle-même et oublie ce qui sort de sa fenêtre : on la recouche
## donc tant que le corps est là (`docs/systemes/mordre-et-manger.md`).

const Creature := preload("res://locomotion/creature.gd")

## Secondes entre deux passages, loin du joueur ; plus près que `CLOSE` (m), à chaque image : on
## verrait les brins se redresser puis retomber.
const AGAIN := 1.0
const CLOSE := 10.0
## Secondes que met l'herbe à se coucher : le corps tombe, ou le mangeur piétine.
const FALLS := 0.6
## Ce qu'un corps couche autour de lui : en demi-largeurs, plus le penchant des brins voisins (m).
const GIRTHS := 2.0
const BLADE := 0.25
## D'une tache à la suivante le long du corps, en rayons, et taches au plus.
const PACE := 0.55
const MOST := 8
## Autour du mangeur et de sa gueule, en hauteurs de hanche.
const STANDS := 0.75
const EATS := 1.2

## Les traces du sol ; nul si ce sol n'en garde pas.
var _trail: Node
## Carcasse -> secondes depuis qu'on couche l'herbe sous elle.
var _ages := {}
var _left := 0.0
var _due := false
var _bent := 0.0


func _init(land: Node) -> void:
	var trail: Variant = land.get("trail")
	if trail is Node and trail.has_method("body"):
		_trail = trail


## Une fois par image, avant les deux autres.
func follow(delta: float) -> void:
	_left -= delta
	_due = _left <= 0.0
	if _due:
		_left = AGAIN


## Sous ce corps qui tombe ou gît, de toute sa longueur. `near` : le joueur.
func under(id: int, dead: Creature, near: Vector2, delta: float) -> void:
	var laid := dead.lying_frame()
	if _trail == null or laid.is_empty():
		return
	# Déjà couché quand on l'a vu : son herbe l'est aussi.
	var age: float = _ages.get(id, FALLS if dead.is_settled() else 0.0)
	_ages[id] = age + delta
	var at := dead.motor.position
	if age > FALLS and not _due and at.distance_to(near) > CLOSE:
		return
	var girth: float = laid["girth"]
	var front: float = laid["front"]
	var back: float = laid["back"]
	front = maxf(front - girth, 0.0)
	back = maxf(back - girth, 0.0)
	var wide := girth * GIRTHS + BLADE
	var count := clampi(ceili((front + back) / (wide * PACE)) + 1, 1, MOST)
	var weight := smoothstep(0.0, FALLS, age + delta)
	for i in count:
		var along := lerpf(-back, front, (i + 0.5) / count)
		_lay(at + dead.motor.forward() * along, dead.motor.heading, wide, weight)


## Ce corps n'est plus là.
func forget(id: int) -> void:
	_ages.erase(id)


## Sous le mangeur arrêté et devant sa gueule. `eats` : il est à une carcasse.
func around(eater: Creature, eats: bool, delta: float) -> void:
	_bent = move_toward(_bent, 1.0, delta / FALLS) if eats else 0.0
	if _trail == null or not eats:
		return
	var hip: float = eater.plan.hip_height
	var mouth: Vector3 = eater.rig.mouth_at
	var able := eater.motor
	_lay(able.position, able.heading, hip * STANDS, _bent)
	_lay(Vector2(mouth.x, mouth.z), able.heading, hip * EATS + BLADE, _bent)


## `trail.gd` compte le cap depuis -Z, un corps depuis +Z.
func _lay(at: Vector2, heading: float, radius: float, weight: float) -> void:
	_trail.call("body", at, heading + PI, radius, weight)
