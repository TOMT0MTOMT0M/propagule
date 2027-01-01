extends RefCounted
## Une bouchée de carcasse, de la place choisie à la déglutition (spec 054, morceau E) : elle lie la règle (`HerdSim`),
## le corps qu'on tire (`carcass.gd`), sa peau (`wounds.gd`) et la tête qui mange (`feeding.gd`). Aucune règle ici, et
## aucune horloge : la règle dit quand on tire et quand cela cède. Une instance par mangeur, gardée par l'appelant.
##
## L'ordre des appels d'une image : `docs/systemes/creatures-manger-et-boire.md`, « Manger une carcasse ».

const Creature := preload("creature.gd")
const Carcass := preload("carcass.gd")
const Morsel := preload("morsel.gd")

## Les places essayées, de côté depuis le museau, en largeurs de gueule. La suivante commence un cran plus loin : on
## ne remord pas au même endroit.
const PROBES: Array[float] = [0.0, 1.0, -1.0, 2.0, -2.0]
## Une place prise sans chercher mieux, en petits pas (hanches) ; secondes avant de chercher de nouveau.
const NEAR := 0.35
const AGAIN := 0.5
## Ratés de suite avant de se taire : mieux vaut ne rien montrer qu'un repas mimé à côté.
const MISSES := 2
## Deux bouchées ne se touchent pas de plus près, en largeurs d'empreinte, tant qu'il y a une autre place.
const APART := 0.6
## La tête tire vers elle et vers le haut, et d'un côté puis de l'autre à chaque reprise. Les dents vont plus
## loin que le ressort, d'autant : sinon rien ne se voit venir. Lâchée, la peau les quitte en `SNAP` secondes.
const UP := 1.0
const ASIDE := 0.35
const DRAG := 1.8
const SNAP := 0.12
## Secondes que met la peau à rejoindre les dents, qui la touchaient à deux ou trois centimètres près.
const PINCHED := 0.12
## Où le morceau est tenu, en part de la fente depuis les lèvres ; et sa longueur, en têtes, au plus.
const DEPTH := 0.55
const HEADS := 1.5
## Ce qui en pend, en largeurs d'empreinte, au moins.
const HANGS := 1.3
## Ce que font rentrer de ce qui dépasse le premier coup de mâchoire, puis chaque mastication finie.
const TAKEN := 0.3
const CHEWED := 0.45
## L'empreinte, en parts de la fente, si la ligne de `grips` ne dit ni `wide_mm` ni `long_mm` (banc).
const PRINT := Vector2(0.7, 0.8)
## Ce que la règle lit d'une place.
const PLACE: Array[String] = ["bone", "along_pm", "turn_pm", "at_mm", "way"]

var _eater: Creature
var _number := 0
var _dead: Creature
## La carcasse, pour la règle ; la place visée ou tenue, du corps au repos.
var _id := -1
var _day := -1
var _place := {}
## La recherche en cours : où elle en est, et le mieux trouvé.
var _tries := 0
var _probe := 0
var _best := {}
## Où étaient les dents, dans le repère de la carcasse, et à quel point la peau les a rejointes.
var _teeth := Vector3.ZERO
var _joined := 0.0
var _spare := {}
var _spare_away := INF
var _best_away := INF
var _patience := 0.0
var _misses := 0
## La prise demandée, 0 sans ; puis celle qui tire.
var _asked_no := 0
var _grip_no := 0
var _tug := -1
var _print := Vector2(0.05, 0.05)
var _since := 0.0
var _pulling := false
var _morsel: Morsel
var _swallowed := false
var _chewing := false


## `number` : le mangeur, tel que la règle le nomme (le joueur : 4294967295).
func setup(eater: Creature, number: int) -> void:
	_eater = eater
	_number = number
	eater.fed.connect(_on_fed)


# --- Le joueur : choisir une place, y descendre, demander la prise ---


## La tête est libre : `seek` peut lui chercher une place.
func wants_place() -> bool:
	return not _pulling and _asked_no == 0 and _patience <= 0.0 and _eater.jaws_free()


## Une place que cette gueule atteint d'où est le corps, ou à petits pas, et que la règle admet ; la tête y descend.
## Faux : pas encore, et la tête ne bouge pas. Un essai par image, six au plus, puis une demi-seconde de repos.
## Après deux ratés, toujours faux (`is_out_of_reach`) : il faut lâcher (`drop`) ou changer de carcasse.
## `rule` : `HerdSim` ; `id`, `day` : la carcasse, celle de `dead`.
func seek(dead: Creature, rule: Object, id: int, day: int) -> bool:
	var body := dead.carcass()
	if body == null or not body.is_settled() or not wants_place():
		return false
	if id != _id or day != _day:
		_id = id
		_day = day
		_tries = 0
		_misses = 0
		_start_over()
	if _misses >= MISSES:
		return false
	var told := {}
	var side_by := true
	if _probe < PROBES.size():
		var under := _under(body, PROBES[(_tries + _probe) % PROBES.size()])
		if not under.is_empty():
			told = rule.call(&"aim", id, day, under)
		side_by = _is_beside(body, told)
	else:
		told = rule.call(&"any_place", id, day)
	_probe += 1
	var away := _away(body, told)
	if not side_by:
		if away < _spare_away:
			_spare_away = away
			_spare = told
	elif away < _best_away:
		_best_away = away
		_best = told
	if _best_away > NEAR * _eater.plan.hip_height and _probe <= PROBES.size():
		return false
	var place := _spare if _best.is_empty() else _best
	_start_over()
	if place.is_empty():
		_patience = AGAIN
		return false
	return lead(dead, place)


## Il a essayé et n'atteint rien d'ici : l'invite se tait.
func is_out_of_reach() -> bool:
	return _misses >= MISSES


## La tête descend à cette place (ses clés sont celles de `HerdSim`). Pour une bête, dont la règle choisit la place.
func lead(dead: Creature, place: Dictionary) -> bool:
	var body := dead.carcass()
	if body == null or not body.is_settled() or not wants_place():
		return false
	var shown := body.place_shown(place)
	if shown.is_empty():
		return false
	_place = _only(place)
	var at: Vector3 = shown["point"]
	_eater.feed_flesh(at)
	return true


## Les dents touchent la peau, et la règle n'en sait rien.
func touches() -> bool:
	return not _pulling and _asked_no == 0 and _eater.jaws_on_skin()


## Demande la prise à la règle, dès que `touches`. Un refus ne se voit pas : la tête se relève et cherche à côté.
func grip(rule: Object) -> void:
	if not touches():
		return
	_asked_no = rule.call(&"grip", _id, _day, _place)
	if _asked_no == 0:
		_turned_down()


# --- La prise, pour tous ---


func is_pulling() -> bool:
	return _pulling


## Une ligne de `HerdSim.grips()` : à chaque image de la prise. Rien ne tire avant que les dents touchent.
func pull(dead: Creature, row: Dictionary) -> void:
	var body := dead.carcass()
	if body == null or not body.is_settled():
		return
	var no: int = row["grip_no"]
	if no != _grip_no:
		_take(dead, row)
	elif not _pulling:
		# Lâchée à l'image ; la règle ne le sait pas encore.
		return
	if not _eater.jaws_on_skin():
		if _eater.jaws_free():
			# La règle a pris sans attendre la gueule (une bête).
			_eater.feed_flesh(_bitten_at())
		return
	var tug: int = row["tug"]
	if tug != _tug:
		if _tug < 0:
			_since = 0.0
		_tug = tug
		_tug_again(body)
	var part: int = row["pull_pm"]
	body.pull(_number, part)
	var skeleton := dead._skeleton.global_transform
	var strain := body.strain(_number, skeleton)
	if strain.is_empty():
		_eater.hold_feeding(_bitten_at(), part * 0.001)
		return
	var on: Vector3 = strain["on"]
	var by: Vector3 = strain["by"]
	# La peau ne suit pas les dents plus loin (`wounds.tug`, qui compte en demi-mesures).
	by = (by * DRAG).limit_length((_print.x + _print.y) * 0.25 * 0.95)
	_eater.hold_feeding(skeleton * (on + by), part * 0.001)


## Une ligne de `HerdSim.ends()`, après que `show_bites` a donné sa bouchée au corps. Un refus ne se montre pas.
func end(row: Dictionary) -> void:
	var no: int = row["grip_no"]
	var refused: bool = row.get("refused", false)
	if refused or no != _grip_no or not _pulling:
		if no == _asked_no and _asked_no != 0:
			_turned_down()
		return
	_pulling = false
	_tries += 1
	var body: Carcass = _dead.carcass() if is_instance_valid(_dead) else null
	if body != null:
		body.let_go(_number)
	var gave: bool = row["gave"]
	if not gave or body == null or not _eater.jaws_on_skin():
		_forget()
		_eater.drop_feeding()
		return
	_eater.give_feeding()
	var at := _bitten_at()
	var torn_mm: int = row.get("torn_mm", 0)
	if torn_mm <= 0 or _only_marked(body, row):
		_forget()
		return
	if _morsel != null:
		var head: float = _eater.plan.bones[_eater.plan.head].length()
		var long := clampf(maxf(torn_mm * 0.001, _print.x * HANGS), 0.02, head * HEADS)
		var shown := body.place_shown(_place)
		_morsel.tear_off(long, at, shown.get("normal", Vector3.UP), _jaws(), _depth())
	body.spill(at, _eater.global_position, _print.x * 0.5, _dead.motor.floor_height)


## Touche relâchée, coup reçu, morsure d'une bête : tout lâche dans l'image, et le morceau tombe. L'appelant fait
## aussi `HerdSim.let_go`. Un second appel ne fait rien.
func drop() -> void:
	var there := is_instance_valid(_dead) and _dead.carcass() != null
	if _pulling and there:
		_dead.carcass().let_go(_number)
	_pulling = false
	_asked_no = 0
	_misses = 0
	_start_over()
	if _morsel != null and _morsel.visible and there and not _swallowed:
		_morsel.fall(_dead, _dead.motor.floor_height)
		_morsel = null
	_forget()
	_eater.drop_feeding()


## Après que les corps ont avancé, à chaque image : la peau suit les dents, le morceau suit la gueule.
func show(delta: float) -> void:
	_since += delta
	_patience = maxf(_patience - delta, 0.0)
	if _asked_no != 0 and not _eater.jaws_on_skin():
		# La règle n'a rien répondu, la tête s'est relevée.
		_asked_no = 0
	if _morsel != null:
		if _morsel.visible and not _eater.jaws_full():
			# Avalé, ou la tête fait autre chose : il ne reste pas pendu.
			_morsel.chew(1.0)
		elif _eater.jaws_chew() and not _chewing:
			_chewing = true
			_morsel.chew(TAKEN)
		_morsel.advance(delta, _jaws())
		if _morsel.visible and _morsel.is_gone():
			_forget()
	if not is_instance_valid(_dead) or _dead.carcass() == null:
		return
	var held := _pulling and _eater.jaws_on_skin()
	var skeleton := _dead._skeleton.global_transform
	if held:
		_joined = smoothstep(0.0, PINCHED, _since)
		_teeth = skeleton.affine_inverse() * _eater.rig.mouth_at
	else:
		_joined = move_toward(_joined, 0.0, delta / SNAP)
	var strained := _dead.carcass().stretch(_number, skeleton, skeleton * _teeth, _joined, _print)
	if not strained and not _pulling:
		_dead = null


func _start_over() -> void:
	_probe = 0
	_best = {}
	_best_away = INF
	_spare = {}
	_spare_away = INF


func _turned_down() -> void:
	_asked_no = 0
	_tries += 1
	_eater.refuse_feeding()


## La peau la plus proche du museau, décalé de côté.
func _under(body: Carcass, aside: float) -> Dictionary:
	var way := _eater.motor.forward()
	var forward := Vector3(way.x, 0.0, way.y)
	var ahead := forward if _eater.is_crowned() else (forward + Vector3.DOWN * 0.9).normalized()
	var side := ahead.cross(Vector3.UP).normalized()
	var wide := maxf(_slit() * 1.5, 0.1 * _eater.plan.hip_height)
	var space := _eater.get_world_3d().direct_space_state
	return body.place_under(_eater.rig.mouth_at + side * aside * wide, ahead, side.cross(ahead), space)


## Cette place est à côté de toutes les bouchées déjà prises. Lu sur le corps au repos.
func _is_beside(body: Carcass, told: Dictionary) -> bool:
	if not told.has("at_mm"):
		return true
	var at: Vector3i = told["at_mm"]
	for bite in body.bites():
		var was: Vector3i = bite["at_mm"]
		var wide_mm: float = bite["wide_mm"]
		if Vector3(was - at).length() < APART * wide_mm:
			return false
	return true


## Ce qu'il faut de petits pas pour cette réponse de la règle (m) ; `INF` : refusée, ou hors d'atteinte.
func _away(body: Carcass, told: Dictionary) -> float:
	var why: int = told.get("why", 8)
	if why != -1:
		return INF
	var shown := body.place_shown(told)
	if shown.is_empty():
		return INF
	var at: Vector3 = shown["point"]
	return _eater.flesh_away(at)


func _only(place: Dictionary) -> Dictionary:
	var kept := {}
	for key in PLACE:
		kept[key] = place[key]
	return kept


func _take(dead: Creature, row: Dictionary) -> void:
	_forget()
	if is_instance_valid(_dead) and _dead != dead and _dead.carcass() != null:
		_dead.carcass().let_go(_number)
	_dead = dead
	_grip_no = row["grip_no"]
	_asked_no = 0
	_tug = -1
	_since = 0.0
	_joined = 0.0
	_pulling = true
	_place = _only(row)
	_misses = 0
	_swallowed = false
	_chewing = false
	var wide_mm: float = row.get("wide_mm", _slit() * PRINT.x * 1000.0)
	var long_mm: float = row.get("long_mm", _slit() * PRINT.y * 1000.0)
	_print = Vector2(wide_mm, long_mm) * 0.001
	var number: int = row["id"]
	if not dead.open_wounds(number):
		return
	# Le morceau se calcule pendant qu'on tire, pas à la rupture.
	var bite := _place.duplicate()
	bite.merge({"wide_mm": roundi(wide_mm), "long_mm": roundi(long_mm), "tear_mm": roundi(long_mm)})
	bite.merge({"deep_mm": 20, "mouth": int(row.get("mouth", 4)), "layer": 1})
	var sheet := dead.carcass().morsel(bite)
	if sheet != null:
		_morsel = Morsel.new()
		_eater.add_child(_morsel)
		_morsel.setup(sheet)


## Un à-coup de plus : vers la tête, un peu vers le haut, de l'autre côté.
func _tug_again(body: Carcass) -> void:
	var shown := body.place_shown(_place)
	if shown.is_empty():
		return
	var away: Vector3 = shown["normal"]
	var ahead: Vector3 = shown["ahead"]
	var side := away.cross(ahead) * (ASIDE if _tug % 2 == 0 else -ASIDE)
	body.grip(_number, _place, away * UP - ahead + side, _eater.motor.mass, _print.x)


## Des dents marquées, aucune chair prise.
func _only_marked(body: Carcass, row: Dictionary) -> bool:
	var rank: int = row.get("rank", -1)
	var bites := body.bites()
	if rank < 0 or rank >= bites.size():
		return rank < 0
	var deep: int = bites[rank].get("deep_mm", 1)
	return deep == 0


func _forget() -> void:
	if _morsel != null:
		_morsel.queue_free()
		_morsel = null


## Le milieu de l'empreinte, sur le corps tel qu'il est.
func _bitten_at() -> Vector3:
	var shown := _dead.carcass().place_shown(_place)
	return shown.get("point", _eater.rig.mouth_at)


func _slit() -> float:
	return maxf(_eater._skin.mouth_shape().z, 0.02)


func _depth() -> float:
	return _slit() * DEPTH


## Le fond de la gueule, sur la fente : Z vers les lèvres, X en travers.
func _jaws() -> Transform3D:
	var rig := _eater.rig
	var bone: int = rig.mouth_bone if rig.mouth_bone >= 0 else _eater.plan.head
	var turn: Basis = rig.shown[bone].basis * _eater.plan.bones[bone].rest.basis.inverse()
	var slope: float = _eater._skin.mouth_shape().w
	var way := (turn * Vector3(0.0, -slope, 1.0)).normalized()
	var side := (turn * Vector3.RIGHT).normalized()
	return Transform3D(Basis(side, way.cross(side), way), rig.mouth_at - way * _depth())


func _on_fed(step: StringName, _at: Vector3) -> void:
	if step == &"miss":
		_tries += 1
		_misses += 1
	elif step == &"touch":
		_misses = 0
	if _morsel == null or not _morsel.visible:
		return
	if step == &"chew":
		_morsel.chew(CHEWED)
	elif step == &"swallow":
		_swallowed = true
		_morsel.chew(1.0)
