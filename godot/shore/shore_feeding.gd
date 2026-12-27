extends RefCounted
## Manger et boire sur la rive : quel point la bouche vise et un son par geste. Aucune règle : la
## nourriture et l'eau sont comptées par la simulation à son rythme. Le geste, les petits pas et le
## renoncement sont ceux de la créature (`docs/systemes/creatures-manger-et-boire.md`).

const Motor := preload("res://locomotion/motor.gd")
const Place := preload("res://landscape/place.gd")
const Gesture := preload("res://locomotion/feeding.gd")

const EAT := 1
const DRINK := 2
## Régime qui mange la chair (`shore.rs`).
const OMNIVORE := 2
## Poussée du stick au-delà de laquelle le joueur reprend son corps.
const CALM := 0.3
## Allure quand la créature demande à être menée (`feed_step`), en part de la marche.
const STEP_PACE := 0.35
## Prises renoncées d'affilée avant d'attendre que le joueur relâche.
const MISSES := 2
## Points de la nourriture essayés par la bouche à chaque prise.
const TRIES := 96
## Écart maximal entre le point donné par `feed_spot` et la surface de la plante (m).
const ON_PLANT := 0.08
## Jusqu'où chercher l'eau devant soi (dixièmes de mètre) : la règle compte la rive à 1 m près.
const FAR_WATER := 30
## Hauteur maximale de la bouchée sur la plante (m).
const BITE_HIGH := 0.5
## Le museau entre un peu sous la surface (m).
const DIP := 0.02
## Pas plus profond que cela dans l'eau (m).
const WADE := 0.3

var _shore: Node
## Sorte en bouche ; vide hors repas.
var _kind: StringName = &""
var _at := Vector3.ZERO
var _spot := -1
var _tuber := false
var _gave_up := false
var _misses := 0
## Point d'où la créature vient de renoncer : on en vise un autre.
var _refused := Vector3.INF
var _open := false
## Le tubercule est dans la bouche ; nombre de mastications de la bouchée.
var _holding := false
var _chews := 0
## Heure de l'appui (ou du tubercule sorti), pour le délai de la première prise.
var _pressed := -1.0
var _sounded := false
var _first := false
## La règle a compté une bouchée ou une gorgée que le geste n'a pas encore fait entendre.
var _owed: StringName = &""


func _init(shore: Node) -> void:
	_shore = shore
	shore.player.fed.connect(_on_fed)


## Le corps sait-il tendre la bouche ? Sinon (pont sans `BodyRig.reach`), pas de signal.
func has_gesture() -> bool:
	var rust: RefCounted = _shore.player.rig.rust
	return rust == null or rust.has_method("reach")


## Une journée s'ouvre : rien en bouche.
func reset() -> void:
	_owed = &""
	_gave_up = false
	_misses = 0
	_refused = Vector3.INF
	_tuber = false
	_holding = false
	_release()


## La règle a compté une bouchée.
func ate() -> void:
	_counted(&"chew")


## La règle a compté une gorgée.
func drank() -> void:
	_counted(&"drink")


## Le tubercule est sorti : la bouche va le prendre, une fois. Sans geste, un seul bruit.
func take_tuber() -> void:
	if not has_gesture() or _shore._mounds.tuber() == Vector3.INF:
		_shore._mounds.held = false
		_shore._ambience.chew(&"tendre")
		return
	_release()
	_pressed = _shore._time
	_tuber = true
	_misses = 0
	_gave_up = false
	_at = Vector3.INF
	_shore._mounds.held = true
	_owed = &"chew"


## Plus de repas : la créature finit sa mastication et relève la tête.
func stop() -> void:
	_tuber = false
	_release()


## Après la poussée du joueur, avant que le corps avance.
func drive(_delta: float, acting: bool, push: Vector2) -> void:
	var able: RefCounted = _shore.player.motor
	if not acting:
		_gave_up = false
		_misses = 0
		_refused = Vector3.INF
		if not _tuber:
			_pressed = -1.0
	elif _pressed < 0.0:
		_pressed = _shore._time
	var free: bool = (
		push.length() < CALM
		and able.air == Motor.Air.GROUND
		and (not able.swimming or _drinks_afloat())
		and not able.under
		and _shore.now.get("mood", 0) != 4
	)
	if _tuber:
		# Le point visé suit le tubercule qui sort, puis se fige.
		if not _holding and _shore._mounds.tuber() != Vector3.INF:
			_at = _shore._mounds.tuber()
		if free and not _gave_up and (_holding or _shore._mounds.tuber() != Vector3.INF):
			_feed(&"tendre", _at, push)
		else:
			stop()
		return
	var target: int = _shore.now.get("target", 0)
	if not (free and acting and not _gave_up and (target == EAT or target == DRINK)):
		_release()
		return
	if target == DRINK:
		if _kind != &"eau":
			_spot = -1
			_at = _reachable_water(_water())
		if _at == Vector3.INF:
			_release()
		else:
			_feed(&"eau", _at, push)
		return
	var food := _food()
	if food.is_empty():
		_release()
		return
	# La visée tient tant que la même nourriture est devant : une cible qui glisse se rate.
	if food[0] != _spot or _kind == &"" or _kind == &"eau":
		_spot = food[0]
		_at = _aim(food[2], food[3])
	_feed(food[1], _at, push)


func _feed(kind: StringName, at: Vector3, push: Vector2) -> void:
	var player: Node3D = _shore.player
	var able: RefCounted = player.motor
	if not _open:
		_open = true
		_sounded = false
		_first = false
		_note(&"meal_start", _shore._time)
	_kind = kind
	# Mains libres : un ordre de marche, même d'un stick qui dérive, arrête les pas du corps.
	player.wish = Vector2.ZERO
	player.feed(kind, at)
	# Trop loin pour ses petits pas (marche, eau profonde) : le corps demande à être mené.
	var step: Vector2 = player.feed_step()
	if step == Vector2.ZERO or push.length() > 0.1:
		return
	var ahead: float = step.dot(able.forward())
	# Reculer sans faire demi-tour : même cap, vitesse négative.
	var way: Vector2 = step if ahead > -0.3 else able.forward()
	var speed: float = able.walk_speed * STEP_PACE * (1.0 if ahead > -0.3 else -1.0)
	var land: Node3D = _shore.land
	var there: Vector2 = able.position + way * (0.2 if speed > 0.0 else -0.2)
	var deeper: bool = land.depth_at(there) > maxf(WADE, land.depth_at(able.position))
	if deeper or _shore.solids.blocks(player, there):
		return
	player.wish = way
	player.wish_speed = speed


## La créature a renoncé : la bouchée est ratée. On le dit, on vise ailleurs, et après `MISSES`
## essais la tête se relève jusqu'à ce que le joueur relâche.
func _missed(at: Vector3) -> void:
	_note(&"meal_miss", _shore._time)
	_shore._say("meal_far")
	_refused = at
	_spot = -1
	if _kind == &"eau":
		_kind = &""
	_misses += 1
	if _misses >= MISSES:
		_gave_up = true
		stop()


func _release() -> void:
	_shore._mounds.held = false
	if _kind != &"":
		_shore.player.stop_feeding()
		_kind = &""
	_open = false
	_spot = -1
	# Jamais de silence : ce que la règle a compté s'entend, geste abouti ou non.
	if _owed != &"":
		if not _sounded:
			_alone(_owed)
		_owed = &""


func _counted(what: StringName) -> void:
	if not has_gesture() or _gave_up:
		_alone(what)
	elif not _sounded:
		if not _open:
			_alone(what)
		else:
			_owed = what


## Le son unique d'avant le geste.
func _alone(what: StringName) -> void:
	_note(&"meal_alone", _shore._time)
	if what == &"drink":
		_shore._ambience.drink()
	else:
		_shore._ambience.chew(&"tendre")


func _on_fed(step: StringName, at: Vector3) -> void:
	var sound: Node = _shore._ambience
	var mass: float = _shore.player.motor.mass
	var feeding: RefCounted = _shore.player._feeding
	var kind: StringName = feeding._kind
	if step == &"miss":
		_missed(at)
		return
	_note(StringName("meal_" + step), _shore._time)
	if (
		not _first
		and (step == &"bite" or step == &"lap" or (kind == &"eau" and step == &"swallow"))
	):
		_first = true
		_note(&"meal_delay", _shore._time - _pressed)
	match step:
		&"bite":
			sound.bite(kind, mass)
			_sounded = true
			_misses = 0
			if _tuber:
				_holding = true
				_chews = 0
				_shore._mounds.bitten()
		&"chew":
			sound.chew(kind, mass)
			if _holding:
				# Compté à la première mastication ; `_cycles` compte celle qui finit.
				_chews = maxi(_chews, feeding._cycles)
				_shore._mounds.chewed(float(feeding._cycles - 1) / _chews)
		&"lap":
			sound.lap(mass)
			_sounded = true
			_shore.land.trail.ripple(Vector2(at.x, at.z), 0.05, -0.15)
		&"swallow":
			sound.swallow(mass)
			_sounded = true
			if _holding:
				_holding = false
				_shore._mounds.gone()
				stop()
		&"lift":
			if kind == &"eau":
				sound.drip_from_mouth(mass)
	if _sounded:
		_owed = &""


func _note(what: StringName, value: float) -> void:
	_shore._contact.note(what, value)


## Boit-on ici en nageant ? Pas sur la rive : sa règle demande d'avoir pied.
func _drinks_afloat() -> bool:
	return false


## Jusqu'à cette profondeur (m), il n'y a pas d'eau à boire.
func _film() -> float:
	return 0.02


## La nourriture que la règle sert ici, au plus près : [rang, sorte, centre, rayon, hauteur] ;
## vide : rien à voir.
func _food() -> Array:
	var here: Vector2 = _shore.player.motor.position
	var reach: float = _shore._sim.mouth_reach() + 0.05
	var bare: PackedInt32Array = _shore._sim.bare()
	var spots: PackedVector2Array = _shore._place["plants"]
	var best: Array = []
	var gap := reach
	for i in spots.size():
		var far := here.distance_to(spots[i])
		if far <= gap and not bare.has(i):
			var node: MeshInstance3D = _shore._plants.get(_shore._today[i][0])
			if node == null:
				continue
			gap = far
			var form: String = Place.get_value("food")[_shore._today[i][1]]
			best = [i, &"dur" if form == "mussel" else &"tendre", node.position, node]
	var senses: Dictionary = _shore.player.body.capabilities().get("senses", {})
	if senses.get("diet", 0) == OMNIVORE and not _shore.state.get("trame", {}).is_empty():
		var places: PackedVector2Array = _shore._omens.carrion_places()
		for i in places.size():
			var far := here.distance_to(places[i])
			if far <= reach and (best.is_empty() or far < gap):
				var ground: float = _shore.land.ground.height(places[i].x, places[i].y)
				best = [-2 - i, &"chair", Vector3(places[i].x, ground, places[i].y), null]
	return best


## La place naturelle de la bouche au sol, devant le corps.
func _ideal() -> Vector2:
	var able: RefCounted = _shore.player.motor
	return able.position + able.forward() * _reach_at()


## Jusqu'où devant le corps la bouche touche le sol (m).
func _reach_at() -> float:
	return _shore.player.rig.mouth_rest.z * 0.85


## Le point de la nourriture que la bouche peut prendre : sur la plante, le sommet de son maillage,
## sous `BITE_HIGH`, que la bouche approche le plus sans bouger les pieds. S'il reste hors
## d'atteinte, `feed_spot` désigne un point voisin ; la créature fait ensuite ses pas.
func _aim(centre: Vector3, node: MeshInstance3D) -> Vector3:
	var player: Node3D = _shore.player
	if node == null:
		return player.feed_spot(centre + Vector3.UP * 0.1)
	var top: float = minf(node.mesh.get_aabb().end.y * node.basis.get_scale().y, BITE_HIGH)
	var points: Array[Vector3] = []
	for vertex: Vector3 in node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var at: Vector3 = node.transform * vertex
		var high := at.y - centre.y
		if high >= top * 0.35 and high <= top and at.distance_to(_refused) > ON_PLANT:
			points.append(at)
	var best := centre + Vector3.UP * top * 0.5
	var gap := INF
	for i in range(0, points.size(), maxi(points.size() / TRIES, 1)):
		var far: float = player.rig.foresee(player.motor, points[i]).distance_to(points[i])
		if far < gap:
			gap = far
			best = points[i]
	if gap < 0.6 * Gesture.contact_of(player.plan.hip_height):
		return best
	var spot: Vector3 = player.feed_spot(best)
	for point in points:
		if point.distance_to(spot) < ON_PLANT:
			return point
	return best


## Le point d'eau que la bouche atteint, s'il est encore dans l'eau.
func _reachable_water(at: Vector3) -> Vector3:
	if at == Vector3.INF:
		return at
	var spot: Vector3 = _shore.player.feed_spot(at)
	return spot if _shore.land.depth_at(Vector2(spot.x, spot.z)) > _film() else at


## La surface de l'eau au bord, sous la bouche ou en allant vers la rivière ; `INF` : trop loin.
func _water() -> Vector3:
	var land: Node3D = _shore.land
	var at := _ideal()
	var to := Vector2(land.ground.river_x(at.y) - at.x, 0.0).normalized()
	for i in FAR_WATER:
		var spot := at + to * 0.1 * i
		if land.depth_at(spot) > _film():
			return Vector3(spot.x, land.water_level(spot.y) - DIP, spot.y)
	return Vector3.INF
