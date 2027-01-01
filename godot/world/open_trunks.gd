extends "res://shore/obstacle_walk.gd"
## Les arbres et le bois mort du monde ouvert devant le corps, par la règle de la rive
## (`obstacle_walk.gd`). Les bois tiennent des milliers d'arbres : seuls ceux qui entourent le corps
## sont rangés dans les solides du paysage, que la caméra lit aussi (`clear_of`), avec les troncs
## couchés, les souches et les galettes du sous-bois (`open_understory.gd`), à leur vraie hauteur.
## Un corps qui en franchit un est soulevé (`wood_bearer.gd`).

const WoodBearer := preload("res://world/wood_bearer.gd")
const WoodSolid := preload("res://world/wood_solid.gd")

## Troncs connus autour du corps (m) : au-delà du plus long recul de la caméra.
const AROUND := 24.0
## La liste se refait après tant de mètres, ou de secondes : un bois peut arriver après le corps.
const EVERY := 4.0
const AGAIN := 1.0
## Le pied s'évase : part du rayon à 1 m du sol que le flanc rencontre.
const FLARE := 1.35
## Un tronc est au moins si haut, en rayons : aucun ne s'enjambe à moins d'être une baguette.
const TALL := 50.0
## Place laissée autour d'un corps qu'on pose, en hauteurs de hanche.
const ROOM := 1.6
## Troncs gardés à part pour `shelters` : de quoi courir `EVERY` et une image de plus sans relire.
const CLOSE := 8.0
## À moins de tant de la limite, l'arrondi des grandes places déciderait : on demande aux bois (m).
const DOUBT := 0.05
## Aucun bois couché dans le gîte ni devant son entrée, que le semis ne connaît pas : autour de son
## milieu, et le long de son entrée (longueur, demi-largeur ; m).
const DEN := 2.8
const DOOR := Vector2(5.0, 1.3)
## Une bête qui apparaît dans un bois cherche une place libre jusque-là, et la garde à tant (m).
const SEEK := 6.0
const GAP := 0.03
## Le tronc d'une bête qui marche se balance : sa peau sort d'autant du gabarit, en parts de sa
## demi-largeur.
const SWAY := 0.06
## Une bête encore enfoncée d'autant après son pas est serrée entre deux bois (m).
const WEDGED := 0.02
## Une bête relit ses solides quand il lui reste moins que cela, et un long pas, avant le bord de
## ceux qu'elle a lus (m).
const SPARE := 0.3
## Une bête lancée cherche un long tronc toutes les `LOOK` secondes, à `AHEAD` secondes de course.
## Plus court que `LONG` (m), il n'est pas à prévoir. Elle passe à `CLEAR` de son bout.
const LOOK := 0.25
const AHEAD := 1.3
const LONG := 2.0
const CLEAR := 0.2
## Un lourd corps lancé tourne large : il entame chaque coin tant de secondes de course d'avance.
const SWING := 0.35
## Retenue tant de secondes en tout contre un bois sans gagner sur son coin, elle laisse ce bout et
## prend aussitôt l'autre. Elle n'y revient pas de cette course, à `SAME` près (m). Les deux
## laissés, elle ne cherche plus avant `AFRESH` secondes : la règle des troupeaux l'écarte
## entre-temps.
const GIVE_UP := 0.7
const AFRESH := 2.0
const SAME := 1.0
## Gagner, c'est avancer vers ce coin à cette part de l'allure voulue.
const GAINS := 0.25
## À plus de tant d'un bois long, ses coins ne sont pas cherchés entre deux places (m).
const CORNERS := 0.2
## Places où mesurer un corps contre un bois long, en parts de son avant et de son arrière.
const FRONT: Array[float] = [0.0, 1.0, 0.0, 0.5, 0.0]
const BACK: Array[float] = [0.0, 0.0, 1.0, 0.0, 0.5]


## Le tour d'un long tronc : ses deux coins du bout choisi, vers où est ce bout, vers où est l'autre
## côté.
class Round:
	var near := Vector2.ZERO
	var far := Vector2.ZERO
	var out := Vector2.ZERO
	var across := Vector2.ZERO
	var under_way := false
	var at_end := false
	var wait := 0.0
	## Le tronc : son milieu, son sens, ses deux bouts depuis ce milieu, sa demi-épaisseur.
	var middle := Vector2.ZERO
	var axis := Vector2.RIGHT
	var ends := Vector2.ZERO
	var thick := 0.0
	## Ce qui reste jusqu'au coin visé, et le temps perdu contre un bois depuis ce choix (s).
	var left := INF
	var held := 0.0
	## Les coins qu'elle a laissés.
	var shut := PackedVector2Array()


## Réponses de `shelters` lues dans la liste, et demandées aux bois. Pour la preuve.
var from_list := 0
var from_woods := 0
## Recherches d'un long tronc (`_plan`). Pour la mesure.
var planned := 0
## Recherches d'une place libre (`clear_place`). Pour la preuve.
var sought := 0
## Le gîte (`place`, `mouth`), s'il y en a un.
var den: Node3D
## Les lacs et les vasques (`open_lakes.gd`) ; nul dans un banc : seule la mer compte alors.
var lakes: Node3D

## Ce qui est rangé -> son numéro dans les solides. Clé : la place d'un arbre (cm), ou le morceau de
## bois couché lui-même.
var _known := {}
## Tels que les bois les rendent, à moins de `CLOSE` de `_seen_at`, et l'état des bois d'alors.
var _close := PackedVector3Array()
var _woods_then := Vector2i.ZERO
var _seen_at := Vector2.INF
var _left := 0.0
## Rien n'est encore posé sous les pieds : au départ, ou après un recentrage.
var _bare := true
var _resting := false
var _bearer := WoodBearer.new()
## `guide` mène une bête : les surfaces à fouler ne sont que pour le joueur.
var _for_beast := false
var _rounds := {}
## Ce que `_is_free` a trouvé à portée du pas, et le corps dont c'est le pas : la règle ne relit pas
## toute la liste (`_sort_for_beast`, `_look_around`). `null` hors de `lead`.
var _beside: Array[Obstacles.Solid] = []
var _beside_of: Walk
## Repris d'un pas de bête à l'autre, au lieu d'en créer à chaque image : ce qui l'arrête, et la
## table `held` du pas d'avant.
var _stops: Array[Stop] = []
var _spare_stops: Array[Stop] = []
var _spare_held := {}
## La dernière place mesurée par `_worst` dans ce glissement (`_slide`), et sa réponse.
var _sliding := false
var _worst_at := Vector2.INF
var _worst_deep := -INF
## Ce que le dernier `look` a changé : la table d'avant, celle d'après, et la distance de `_seen_at`
## au plus proche des bois arrivés ou partis.
var _was := -1
var _now := -1
var _change := INF


func _ready() -> void:
	add_child(_bearer)
	den = get_parent().get("_den") as Node3D


## À chaque image, juste avant `advance`.
func follow(body: Creature, delta: float) -> void:
	_left -= delta
	var at := body.motor.position
	if _left <= 0.0 or at.distance_to(_seen_at) > EVERY:
		look(at)
	land.sight_floor = body.motor.height + body.plan.hip_height * Rule.STRIDE
	guide(body, delta)
	if _resting:
		_resting = false
		for tread: StaticBody3D in _treads.values():
			tread.collision_layer = 1
	lay()
	# D'un coup : un corps debout sur un tronc ne doit pas y retomber le temps que tout revienne.
	var laid := 0
	while _bare and laid < _treads.size():
		laid = _treads.size()
		lay()
	_bare = false
	_bear(body, delta)


## Une bête, juste avant qu'elle n'avance : la règle du joueur, au gabarit de son corps à elle. Elle
## longe d'elle-même ce qui l'arrête. À plus d'`AROUND` du dernier `look`, aucun bois n'est rangé :
## rien à lire. Le joueur s'en écarte de `EVERY` au plus : la règle vaut donc à moins de 20 m de
## lui.
## `rushing` : elle fuit, charge ou chasse, et prend d'avance le bout d'un long tronc. `prey` : qui
## elle charge ou chasse (`INF` : personne) ; un tronc qui ne l'en sépare pas ne se contourne pas.
func lead(body: Creature, delta: float, rushing := false, prey := Vector2.INF) -> void:
	var motor := body.motor
	if motor.position.distance_squared_to(_seen_at) > AROUND * AROUND:
		_rounds.erase(body)
		return
	_for_beast = true
	var began := Time.get_ticks_usec()
	if rushing:
		_go_round(body, delta, prey)
	elif _rounds.has(body):
		_rounds.erase(body)
	var wish := body.wish
	var skips := _is_free(body, delta)
	spent += Time.get_ticks_usec() - began
	if not skips:
		# Les petits pas du repas et d'une poussée (`Creature._feed_walk`) repartent de cette place.
		motor.position = guide(body, delta, true).start
		if body.wish_speed <= 0.0:
			# À l'arrêt, son cap dit qui elle regarde, pas où elle va : elle ne longe rien.
			body.wish = wish
	_beside_of = null
	_for_beast = false


func forget(body: Creature) -> void:
	super(body)
	_rounds.erase(body)


## Une bête lancée vers un long tronc qui l'arrête vise le bout qui allonge le moins sa course, puis
## le coin derrière lui. Elle garde ce choix jusque-là : sans cela, elle reprendrait son cap à
## chaque contact. Elle l'oublie si son ordre fait demi-tour, si le tronc ne la sépare plus de sa
## proie, ou si un bois l'y retient.
func _go_round(body: Creature, delta: float, prey: Vector2) -> void:
	var turn: Round = _rounds.get(body)
	if turn == null:
		turn = Round.new()
		# Un groupe entier ne cherche pas à la même image.
		turn.wait = LOOK * (_rounds.size() % 8) / 8.0
		_rounds[body] = turn
	turn.wait -= delta
	# À l'arrêt, elle fait face : son cap n'est pas un chemin.
	if body.wish_speed <= 0.0:
		return
	var walk := walk_of(body)
	var at := body.motor.position
	if not turn.under_way:
		if turn.wait > 0.0:
			return
		turn.wait = LOOK
		_plan(turn, walk, body, prey)
	if not turn.under_way:
		return
	if prey.is_finite() and not _bars(turn, at, prey, walk.girth):
		turn.under_way = false
		return
	var early := maxf(CLEAR * 3.0, body.motor.speed * SWING)
	if not turn.at_end:
		turn.at_end = (at - turn.near).dot(turn.out) > -CLEAR or at.distance_to(turn.near) < early
	var behind := (at - turn.far).dot(turn.across)
	if body.wish.dot(turn.across) < -0.2 or behind > -early * 0.5:
		turn.under_way = false
		return
	var mark := turn.far if turn.at_end else turn.near
	var left := at.distance_to(mark)
	if walk.by != null and turn.left - left < body.wish_speed * delta * GAINS:
		turn.held += delta
	turn.left = left
	if turn.held > GIVE_UP:
		turn.shut.append(turn.near)
		# L'autre bout tout de suite : sans but, son ordre la remettrait contre le tronc.
		var goal := prey
		if not prey.is_finite():
			goal = at + body.wish * (turn.thick + walk.girth + 3.0)
		if not _take_end(turn, at, goal, walk.girth + CLEAR):
			turn.wait = AFRESH
			return
		# Le côté pris contre le bois était celui du bout qu'elle laisse.
		walk.hand_left = 0.0
		mark = turn.near
	body.wish = at.direction_to(mark)


## Ce tronc est-il encore entre elle et sa proie ? Non s'il est derrière la proie, sous elle, ou si
## la droite qui y mène passe au large de ses bouts.
static func _bars(turn: Round, at: Vector2, prey: Vector2, girth: float) -> bool:
	var there := (prey - turn.middle).dot(turn.across)
	if there <= turn.thick:
		return false
	var here := (at - turn.middle).dot(turn.across)
	if here >= 0.0:
		# Elle passe le bout : c'est le coin du fond qui dit quand c'est fini.
		return true
	var along := (at.lerp(prey, here / (here - there)) - turn.middle).dot(turn.axis)
	if along > turn.ends.x and along < turn.ends.y:
		return true
	var tip := turn.middle + turn.axis * (turn.ends.x if along < 0.0 else turn.ends.y)
	var by := Geometry2D.get_closest_point_to_segment(tip, at, prey)
	return by.distance_to(tip) < turn.thick + girth


## Cherche le premier long tronc en travers, et par où le passer.
func _plan(turn: Round, walk: Walk, body: Creature, prey: Vector2) -> void:
	planned += 1
	var motor := body.motor
	var at := motor.position
	var way := body.wish
	var side := way.orthogonal()
	var far := walk.snout + clampf(maxf(motor.speed, body.wish_speed) * AHEAD, 1.5, 12.0)
	# Assez pour voir un tronc d'un bout à l'autre, où que sa course le croise.
	var whole := far * 0.5 + 9.0
	var low := Rule.STRIDE * walk.hip
	var first: WoodSolid = null
	# Tout ce que son passage touche est dans ce disque ; le reste du tronc ne se lit que s'il y en
	# a un.
	for solid in _solids.near(at + way * far * 0.5, far * 0.5 + walk.girth):
		if not solid is WoodSolid:
			continue
		var off := solid.at - at
		var deep := off.dot(way)
		if deep <= 0.0 or deep >= far or absf(off.dot(side)) > walk.girth + solid.reach:
			continue
		if Rule.edge(solid, at + way * deep).z > walk.girth:
			continue
		# Là où elle le touchera : d'un sol plus haut, le même bois s'enjambe peut-être.
		var meet := at + way * maxf(deep - walk.snout - walk.girth - solid.half.y, 0.0)
		var wood := solid as WoodSolid
		var ground: float = land.ground.height(meet.x, meet.y)
		if wood.top_at(meet) - ground >= low:
			far = deep
			first = wood
	# Presque dans son sens, glisser suffit.
	if first == null or absf(first.axis.dot(way)) > 0.9:
		return
	var across := first.axis.orthogonal()
	across *= signf(across.dot(way))
	if prey.is_finite() and (prey - first.at).dot(across) <= first.half.y:
		return
	# Un bout qu'elle enjambe n'est pas à contourner. Il se juge de loin, sur le sol où il repose.
	var ends := Vector2(-first.half.x, first.half.x)
	for solid in _solids.near(first.at, whole):
		if not solid is WoodSolid or solid.top - solid.base < low:
			continue
		var off := solid.at - first.at
		if absf(solid.axis.cross(first.axis)) > 0.05 or absf(off.dot(across)) > 0.5:
			continue
		var along := off.dot(first.axis)
		ends = Vector2(minf(ends.x, along - solid.half.x), maxf(ends.y, along + solid.half.x))
	if ends.y - ends.x < LONG:
		return
	turn.across = across
	turn.middle = first.at
	turn.axis = first.axis
	turn.ends = ends
	turn.thick = first.half.y
	if _take_end(
		turn, at, prey if prey.is_finite() else at + way * (far + 3.0), walk.girth + CLEAR
	):
		walk.hand_left = 0.0


## Vise le bout de ce tronc qui allonge le moins sa course, hors ceux qu'elle a laissés ; faux s'il
## n'en reste aucun. `wide` : de quoi passer, du bois à son milieu.
static func _take_end(turn: Round, at: Vector2, goal: Vector2, wide: float) -> bool:
	var aside := turn.across * (turn.thick + wide)
	var least := INF
	turn.under_way = false
	for end: float in [turn.ends.x - wide, turn.ends.y + wide]:
		var corner := turn.middle + turn.axis * end
		if _is_shut(turn, corner - aside):
			continue
		var path := at.distance_to(corner - aside) + (corner + aside).distance_to(goal)
		if path < least:
			least = path
			turn.near = corner - aside
			turn.far = corner + aside
			turn.out = turn.axis * signf(end)
	if is_inf(least):
		return false
	turn.left = INF
	turn.held = 0.0
	turn.at_end = false
	turn.under_way = true
	return true


static func _is_shut(turn: Round, corner: Vector2) -> bool:
	for left in turn.shut:
		if left.distance_to(corner) < SAME:
			return true
	return false


## Aucun solide à portée de ce pas : `guide` ne changerait rien, et laisserait `walk` tel qu'ici
## (`aim` et `clear`, que personne ne lit d'une bête, ne sont pas tenus).
func _is_free(body: Creature, delta: float) -> bool:
	var walk := walk_of(body)
	var motor := body.motor
	if walk.motor != motor:
		return false
	var at := motor.position
	_look_around(walk, body, at)
	var step := absf(motor.speed * delta)
	# La portée de `_sort_for_beast`, à un cheveu près.
	var near := maxf(walk.snout, -walk.rump) + walk.girth + step + 0.05 + TOUCH
	_beside.clear()
	for solid in walk.solids:
		var room := solid.reach + near
		if at.distance_squared_to(solid.at) <= room * room:
			_beside.append(solid)
	_beside_of = walk
	if not _beside.is_empty():
		return false
	var limit: float = land.ground.NEAR_SIZE * 0.5 - 30.0 - step - TOUCH
	if absf(at.x) > limit or absf(at.y) > limit:
		return false
	walk.by = null
	walk.climbing = false
	walk.held.clear()
	walk.speed = motor.speed
	walk.start = at
	walk.hand_left = maxf(walk.hand_left - delta, 0.0)
	return true


## La liste d'une bête ne sert qu'à trouver ce qui l'arrête, jamais à poser une surface : elle tient
## jusqu'à ce que le corps approche du bord de ce qu'elle a lu, et tant que les bois arrivés ou
## partis en sont loin. Le joueur garde sa propre règle.
func _look_around(walk: Walk, body: Creature, at: Vector2) -> void:
	if not _for_beast:
		super(walk, body, at)
		return
	if _beside_of == walk:
		# `_is_free` vient de le faire, à cette place.
		return
	var span := maxf(walk.snout, -walk.rump) + walk.girth
	if walk.revision == _was and _solids.revision == _now:
		if walk.looked.distance_to(_seen_at) + span + walk.room < _change:
			walk.revision = _now
	var speed := body.motor.speed
	var far := walk.room - SPARE - speed * BRAKE_STEP
	if walk.revision == _solids.revision and at.distance_to(walk.looked) <= far:
		return
	walk.revision = _solids.revision
	walk.looked = at
	walk.room = clampf(0.6 + speed * 0.35, 0.9, 4.0)
	walk.solids = _solids.near(at, span + walk.room)


## La place la plus proche de `at` où une bête tournée vers `heading` ne touche ni arbre ni bois
## couché, même bas. Lue dans les bois eux-mêmes : elle peut apparaître loin de ceux qui sont rangés
## ici. `INF` : aucune à moins de `SEEK`.
func clear_place(body: Creature, at: Vector2, heading: float) -> Vector2:
	sought += 1
	var walk := walk_of(body)
	var ahead := Vector2(sin(heading), cos(heading))
	var reach := SEEK + maxf(walk.snout, -walk.rump) + walk.girth + 2.0
	var trees: PackedVector3Array = land.woods.obstacles(at, reach)
	var fallen: Array[WoodSolid] = []
	if land.woods.understory != null:
		var lumps: Dictionary = land.woods.understory.obstacles(at, reach)
		for lump: RefCounted in lumps:
			if lump.top - lump.base > Rule.UNDERFOOT * walk.hip:
				fallen.append(solid_of(lumps[lump], lump))
	var deep := _deep_at(at)
	var step := clampf(walk.girth, 0.15, 0.6)
	for ring in ceili(SEEK / step):
		var count := clampi(ring * 6, 1, 16)
		for k in count:
			var spot := at + Vector2.from_angle(TAU * k / count) * ring * step
			if _stands_clear(walk, spot, ahead, trees, fallen) and _deep_at(spot) <= deep:
				return spot
	return Vector2.INF


## Ce qu'il y a d'eau ici : mer, lac ou vasque (m) ; 0 au sec.
func _deep_at(at: Vector2) -> float:
	var sea: float = land.depth_at(at)
	if lakes == null:
		return sea
	return maxf(sea, lakes.level_at(at) - land.ground.height(at.x, at.y))


func _stands_clear(
	walk: Walk, spot: Vector2, ahead: Vector2, trees: PackedVector3Array, fallen: Array[WoodSolid]
) -> bool:
	var wide := walk.girth + GAP
	for trunk in trees:
		var foot := Vector2(trunk.x, trunk.y)
		var off := clampf((foot - spot).dot(ahead), walk.rump, walk.snout)
		if foot.distance_to(spot + ahead * off) < trunk.z * FLARE + wide:
			return false
	for solid in fallen:
		if _deepest(walk, solid, spot, ahead, walk.snout, walk.rump, GAP).z > -GAP:
			return false
	return true


## À appeler dès que le corps a avancé : les surfaces à fouler ne sont que pour lui. Une bête, qui
## traverse ces bois, serait reposée d'un coup sur leur dessus.
func rest() -> void:
	_resting = true
	for tread: StaticBody3D in _treads.values():
		tread.collision_layer = 0
	_bearer.stow()


func _bear(body: Creature, delta: float) -> void:
	_bearer.bear(body, walk_of(body), _solids, land.ground, delta)


## Range les troncs et le bois couché autour de `at`, retire ceux qu'on a quittés.
func look(at: Vector2) -> void:
	_left = AGAIN
	_seen_at = at
	var here := {}
	_close.clear()
	_woods_then = _woods_now()
	var before := _solids.revision
	var nearest := INF
	for trunk: Vector3 in land.woods.obstacles(at, AROUND):
		var place := Vector2(trunk.x, trunk.y)
		if at.distance_to(place) < CLOSE:
			_close.append(trunk)
		var key := Vector2i((place * 100.0).round())
		here[key] = true
		if _known.has(key):
			continue
		var foot: float = land.ground.height(place.x, place.y)
		nearest = minf(nearest, at.distance_to(place) - trunk.z * FLARE)
		_known[key] = _solids.add(
			place, Vector2.ONE * trunk.z * FLARE, 0.0, foot, foot + trunk.z * TALL, 0.0, &"bois"
		)
	if land.woods.understory != null:
		var fallen: Dictionary = land.woods.understory.obstacles(at, AROUND)
		for lump: RefCounted in fallen:
			if _is_home(fallen[lump], maxf(lump.half.x, lump.half.y)):
				continue
			here[lump] = true
			if not _known.has(lump):
				var solid := solid_of(fallen[lump], lump)
				nearest = minf(nearest, at.distance_to(solid.at) - solid.reach)
				_known[lump] = _solids._file(solid, 0, false)
	for key: Variant in _known.keys():
		if not here.has(key):
			var gone := _solids.find(_known[key])
			if gone != null:
				nearest = minf(nearest, at.distance_to(gone.at) - gone.reach)
			_solids.remove(_known[key])
			_known.erase(key)
	if _solids.revision != before:
		_was = before
		_now = _solids.revision
		_change = nearest


static func solid_of(at: Vector2, lump: RefCounted) -> WoodSolid:
	var solid := WoodSolid.new()
	solid.at = at
	solid.half = lump.half
	solid.turn = lump.turn
	solid.axis = Vector2.from_angle(lump.turn)
	solid.reach = maxf(lump.half.x, lump.half.y)
	solid.base = lump.base
	solid.top = lump.top
	solid.flat = lump.flat
	solid.rise = lump.rise
	solid.kind = &"bois"
	return solid


## Dans le gîte, ou devant son entrée.
func _is_home(at: Vector2, reach: float) -> bool:
	if den == null or at.distance_squared_to(den.place) > pow(DOOR.x + DOOR.y + reach, 2.0):
		return false
	var door: Vector2 = den.place + den.mouth * DOOR.x
	var by := Geometry2D.get_closest_point_to_segment(at, den.place, door)
	return at.distance_to(den.place) < DEN + reach or at.distance_to(by) < DOOR.y + reach


## La règle ne lit d'un solide que son dessus : celui d'un tronc penché, à côté du corps.
func _sort(
	walk: Walk, motor: Creature.Motor, at: Vector2, ahead: Vector2, step: float
) -> Array[Stop]:
	if _for_beast:
		return _sort_for_beast(walk, motor, at, ahead, step)
	var tops := _level(walk, at)
	var stops := super(walk, motor, at, ahead, step)
	for solid: WoodSolid in tops:
		solid.top = tops[solid]
	return stops


## Ce qui arrête une bête : tout bois plus haut que `STRIDE` de sa hanche, griffes ou non. Elle n'a
## pas de surface à fouler : la faire monter la ferait passer au travers. En dessous, elle enjambe ;
## un bois entamé reste franchi jusqu'à ce qu'elle en sorte, sans le plafond `HOLD` du joueur : en
## descente, son sol baisse pendant qu'elle passe, et elle serait arrêtée à cheval dessus.
func _sort_for_beast(
	walk: Walk, motor: Creature.Motor, at: Vector2, ahead: Vector2, step: float
) -> Array[Stop]:
	_spare_stops.append_array(_stops)
	_stops.clear()
	var held := _spare_held
	held.clear()
	var feet := motor.height
	var leap := 0.0
	if motor.air == Creature.Motor.Air.FLIGHT and not motor.flying:
		leap = maxf(feet - motor.floor_height, 0.0)
	var stride := Rule.STRIDE * (walk.hip + leap)
	# `chest` du joueur laisse entrer une demi-largeur du poitrail dans un bois plus bas que la tête.
	var breast := minf(walk.chest + walk.girth * 0.5, walk.snout)
	var near := maxf(walk.snout, -walk.rump) + walk.girth + step + 0.05
	var solids: Array[Obstacles.Solid] = _beside if _beside_of == walk else walk.solids
	for solid in solids:
		var room := solid.reach + near
		if at.distance_squared_to(solid.at) > room * room:
			continue
		var top := solid.top
		if solid is WoodSolid:
			top = (solid as WoodSolid).top_at(at)
		# En l'air, ce qui est sous les pieds n'arrête rien ; à la nage, sous le ventre non plus.
		if (motor.flying or motor.swimming or motor.under) and top < feet:
			continue
		if walk.held.has(solid.id) or top - (feet - leap) < stride:
			if _deepest(walk, solid, at, ahead, walk.snout, walk.rump).z > 0.0:
				held[solid.id] = Rule.Case.STEPPED
			continue
		var stop: Stop = Stop.new() if _spare_stops.is_empty() else _spare_stops.pop_back()
		stop.solid = solid
		stop.front = walk.snout if top - feet > walk.brow * 0.8 else breast
		stop.back = walk.rump
		_stops.append(stop)
	_spare_held = walk.held
	walk.held = held
	return _stops


## Trois disques laissent un long corps prendre un fût entre deux d'entre eux : une bête se mesure
## sur toute sa longueur (`_deepest`).
func _worst(walk: Walk, stops: Array[Stop], at: Vector2, ahead: Vector2) -> float:
	if not _for_beast:
		return super(walk, stops, at, ahead)
	if _sliding and at == _worst_at:
		# Encore la place d'avant, mêmes bois et même cap : `_normal` et `_by` n'ont pas changé.
		return _worst_deep
	var worst := -INF
	var sway := walk.girth * SWAY
	for stop in stops:
		var one := _deepest(walk, stop.solid, at, ahead, stop.front, stop.back, sway)
		if one.z + sway > worst:
			worst = one.z + sway
			_normal = Vector2(one.x, one.y)
			_by = stop.solid
	_worst_at = at
	_worst_deep = worst
	return worst


## De combien ce corps entre dans ce solide (z, -INF loin de lui), et vers où l'en sortir (x, y).
## Contre un fût rond, là où le corps passe au plus près ; contre un bois long, en cinq autres
## places aussi. `spare` : jusqu'où mesurer aussi un corps qui ne touche pas.
static func _deepest(
	walk: Walk,
	solid: Obstacles.Solid,
	at: Vector2,
	ahead: Vector2,
	front: float,
	back: float,
	spare := 0.0
) -> Vector3:
	var nearest := clampf((solid.at - at).dot(ahead), back, front)
	var worst := _dip(walk, solid, at + ahead * nearest, spare)
	# Trop loin de sa place la plus proche, il l'est aussi de toutes les autres.
	if solid.half.x == solid.half.y or worst.z == -INF:
		return worst
	for k in 5:
		var one := _dip(walk, solid, at + ahead * (front * FRONT[k] + back * BACK[k]), spare)
		if one.z > worst.z:
			worst = one
			nearest = front * FRONT[k] + back * BACK[k]
	# Entre deux places, le coin d'un bois entrerait : du point du bois le plus proche au corps, puis
	# de nouveau, on trouve celle où ils se touchent le plus.
	for k in 2:
		if worst.z < -CORNERS:
			break
		var rim := at + ahead * nearest - Vector2(worst.x, worst.y) * (walk.girth - worst.z)
		var off := clampf((rim - at).dot(ahead), back, front)
		var one := _dip(walk, solid, at + ahead * off, spare)
		if one.z <= worst.z:
			break
		worst = one
		nearest = off
	return worst


static func _dip(walk: Walk, solid: Obstacles.Solid, spot: Vector2, spare: float) -> Vector3:
	var room := solid.reach + walk.girth + spare
	if spot.distance_squared_to(solid.at) > room * room:
		return Vector3(0.0, 0.0, -INF)
	var edge := Rule.edge(solid, spot)
	return Vector3(edge.x, edge.y, walk.girth - edge.z)


## Serrée entre deux bois, une bête que chacun repousse dans l'autre y resterait : elle glisse
## vers une place libre voisine, sans passer à travers l'un d'eux.
func _slide(
	walk: Walk, stops: Array[Stop], at: Vector2, aim: Vector2, ahead: Vector2, delta: float
) -> Vector2:
	if not _for_beast:
		return super(walk, stops, at, aim, ahead, delta)
	_sliding = true
	_worst_at = Vector2.INF
	var spot := super(walk, stops, at, aim, ahead, delta)
	# Sans contact, aucun pas n'a été repoussé : rien ne la serre.
	var wedged := walk.by != null and _worst(walk, stops, spot, ahead) >= WEDGED
	_sliding = false
	return _unwedge(walk, stops, at, spot, ahead, delta) if wedged else spot


## Vers la place libre la plus proche de `at`, sinon `spot`, où son pas l'a laissée.
func _unwedge(
	walk: Walk, stops: Array[Stop], at: Vector2, spot: Vector2, ahead: Vector2, delta: float
) -> Vector2:
	var deep := _worst(walk, stops, at, ahead)
	if deep < WEDGED:
		return at
	for ring in range(1, 14):
		for k in 12:
			var out := Vector2.from_angle(TAU * (k + 0.5 * (ring % 2)) / 12.0) * ring * 0.15
			if (
				_fits(walk, stops, at + out, ahead, 0.0)
				and _fits(walk, stops, at + out * 0.5, ahead, deep)
			):
				return at + out.limit_length(WAY_OUT * delta)
	return spot


## `_worst` au plus `most` ? S'arrête au premier solide qui dit non.
func _fits(walk: Walk, stops: Array[Stop], at: Vector2, ahead: Vector2, most: float) -> bool:
	var sway := walk.girth * SWAY
	for stop in stops:
		if _deepest(walk, stop.solid, at, ahead, stop.front, stop.back, sway).z + sway > most:
			return false
	return true


func _choose(walk: Walk, body: Creature, at: Vector2, aloft: bool) -> void:
	if _for_beast:
		return
	var tops := _level(walk, at)
	var places := {}
	for solid: WoodSolid in tops:
		places[solid] = solid.at
		solid.at += solid.axis * solid.along(at)
	super(walk, body, at, aloft)
	for solid: WoodSolid in tops:
		solid.at = places[solid]
		solid.top = tops[solid]


## Met les troncs penchés à leur hauteur près de `at` ; rend celle d'avant.
func _level(walk: Walk, at: Vector2) -> Dictionary:
	var tops := {}
	for solid in walk.solids:
		if solid is WoodSolid and solid.rise != 0.0:
			tops[solid] = solid.top
			solid.top = solid.top_at(at)
	return tops


func _surface(solid: Obstacles.Solid) -> PackedVector3Array:
	var out := super(solid)
	if solid is WoodSolid:
		for i in out.size():
			out[i].y += solid.rise * solid.along(Vector2(out[i].x, out[i].z))
	return out


## Un arbre à moins de `reach` ? Exactement ce que disent les bois (`obstacles`), c'est une entrée
## de la règle ; la liste ne répond que là où elle ne peut pas s'en écarter.
func shelters(at: Vector2, reach: float) -> bool:
	var unsure := at.distance_to(_seen_at) + reach > CLOSE - DOUBT or _woods_now() != _woods_then
	if not unsure:
		for trunk in _close:
			var gap := at.distance_to(Vector2(trunk.x, trunk.y))
			if gap < reach - DOUBT:
				from_list += 1
				return true
			unsure = unsure or gap < reach + DOUBT
	if not unsure:
		from_list += 1
		return false
	from_woods += 1
	return not land.woods.obstacles(at, reach).is_empty()


## Change dès qu'un morceau de bois est planté ou s'en va.
func _woods_now() -> Vector2i:
	return Vector2i(land.woods.pool.buckets.size(), land.woods.stats.plants)


## L'origine a bougé : aucune place d'avant ne vaut plus.
func recentre() -> void:
	for id: int in _known.values():
		_solids.remove(id)
	_known.clear()
	_rounds.clear()
	for tread: Node in _treads.values():
		tread.queue_free()
	_treads.clear()
	_bearer.drop()
	_bare = true
	_seen_at = Vector2.INF


## La place la plus proche où le corps tient sans toucher un arbre ni un bois couché ; `at`
## s'il n'y en a pas.
func free_place(body: Creature, at: Vector2) -> Vector2:
	look(at)
	var room: float = body.plan.hip_height * ROOM
	for ring in 25:
		for k in maxi(ring * 6, 1):
			var spot := at + Vector2.from_angle(TAU * k / maxi(ring * 6, 1)) * ring * 0.4
			if land.is_free(spot, room):
				return spot
	return at


## Celui de la rive repose le corps sur place, ce qui, sous la règle de pente, lui rendrait tout son
## souffle.
func _brake(body: Creature, goal: float) -> float:
	var motor := body.motor
	if motor.speed <= goal + 0.05 or not body.body.has_method("hold_back"):
		return motor.speed
	return body.body.call("hold_back", goal)
