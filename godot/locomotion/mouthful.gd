extends RefCounted
## Une bouchée de carcasse, du pincement à la déglutition (spec 054, morceau E) : elle lie la règle (`HerdSim.grips`,
## `ends`), le corps qu'on tire (`carcass.gd`), sa peau (`wounds.gd`) et la tête qui mange (`feeding.gd`). Aucune règle
## ici, et aucune horloge : la règle dit quand on tire et quand cela cède. Une instance par mangeur, gardée.
##
## À chaque image : `pull` pour chaque ligne de `grips`, `end` pour chaque ligne de `ends`, les corps avancent, puis
## `show`. Détail : `docs/systemes/creatures-manger-et-boire.md`, « Manger une carcasse ».

const Creature := preload("creature.gd")
const Carcass := preload("carcass.gd")
const Morsel := preload("morsel.gd")

## La tête tire vers elle, un peu vers le haut, et d'un côté puis de l'autre à chaque reprise.
const UP := 0.6
const ASIDE := 0.35
## Secondes que met la peau à rejoindre les dents, qui la touchaient à deux ou trois centimètres près.
const PINCHED := 0.12
## Où le morceau est tenu, en part de la fente depuis les lèvres ; et sa longueur, en têtes, au plus.
const DEPTH := 0.55
const HEADS := 1.5
## Ce qu'une mastication fait rentrer de ce qui dépasse.
const CHEWED := 0.45
## Sans mesure donnée par la règle : l'empreinte, en parts de la fente. À retirer quand `grips` rend `wide_mm`.
const PRINT := Vector2(0.7, 0.8)

var _eater: Creature
var _number := 0
var _dead: Creature
var _grip_no := -1
var _tug := -1
var _place := {}
var _print := Vector2.ZERO
var _since := 0.0
var _pulling := false
var _morsel: Morsel


## `number` : le mangeur, tel que la règle le nomme.
func setup(eater: Creature, number: int) -> void:
	_eater = eater
	_number = number
	eater.fed.connect(_on_fed)


func is_pulling() -> bool:
	return _pulling


## Une ligne de `HerdSim.grips()` : à chaque image de la prise, dès que la règle l'accepte.
func pull(dead: Creature, row: Dictionary) -> void:
	var body := dead.carcass()
	if body == null or not body.is_settled():
		return
	if row["grip_no"] != _grip_no or dead != _dead:
		_take(dead, row)
	if row["tug"] != _tug:
		_tug = row["tug"]
		var shown := body.place_shown(_place)
		if not shown.is_empty():
			var side: Vector3 = shown["normal"].cross(shown["ahead"]) * (ASIDE if _tug % 2 == 0 else -ASIDE)
			body.grip(_number, _place, shown["normal"] * UP - shown["ahead"] + side, _eater.motor.mass, _print.x)
	body.pull(_number, row["pull_pm"])
	var strain := body.strain(_number, dead._skeleton.global_transform)
	if not strain.is_empty():
		_eater.hold_feeding(dead._skeleton.global_transform * (strain["on"] + strain["by"]), row["pull_pm"] * 0.001)


## Une ligne de `HerdSim.ends()`, après que `show_bites` a donné sa bouchée au corps. Un refus ne se montre pas.
func end(row: Dictionary) -> void:
	if row.get("refused", false) or row["grip_no"] != _grip_no or not _pulling:
		return
	_pulling = false
	if not is_instance_valid(_dead):
		_eater.stop_feeding()
		return
	var body := _dead.carcass()
	body.let_go(_number)
	if not row["gave"]:
		_forget()
		_eater.stop_feeding()
		return
	_eater.give_feeding()
	var bites := body.bites()
	var rank: int = row["rank"]
	# Une marque de dents ne donne aucun morceau.
	if rank >= 0 and rank < bites.size() and bites[rank].get("deep_mm", 1) == 0:
		_forget()
		return
	var at := _bitten_at()
	if _morsel != null:
		var head: float = _eater.plan.bones[_eater.plan.head].length()
		var long := clampf(maxf(row["torn_mm"] * 0.001, _print.y), 0.02, head * HEADS)
		_morsel.tear_off(long, at, _jaws(), _depth())
	body.spill(at, _eater.global_position, _print.x * 0.5, _dead.motor.floor_height)


## Dérangé : tout lâche dans l'image. L'appelant fait `HerdSim.let_go`.
func drop() -> void:
	if _pulling and is_instance_valid(_dead):
		_dead.carcass().let_go(_number)
		_forget()
	_pulling = false
	if _morsel != null and _morsel.visible and is_instance_valid(_dead):
		_morsel.fall(_dead, _eater.motor.floor_height)
		_morsel = null
	_forget()
	_eater.drop_feeding()


## Après que les corps ont avancé : la peau suit les dents, le morceau suit la gueule.
func show(delta: float) -> void:
	_since += delta
	if _morsel != null:
		if not _pulling and not _eater.is_feeding():
			# Le repas a fini sans lui : il ne reste pas pendu.
			_morsel.chew(1.0)
		_morsel.advance(delta, _jaws())
		if _morsel.visible and _morsel.is_gone():
			_forget()
	if not is_instance_valid(_dead) or _dead.carcass() == null:
		return
	var wounds := _dead.carcass().wounds()
	if wounds == null:
		return
	var skeleton := _dead._skeleton.global_transform
	var strain := _dead.carcass().strain(_number, skeleton)
	if strain.is_empty():
		wounds.tug(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, _print.x * 0.5, _print.y * 0.5)
		if not _pulling:
			_dead = null
		return
	var by: Vector3 = strain["by"]
	if _pulling:
		var teeth: Vector3 = skeleton.affine_inverse() * _eater.rig.mouth_at - strain["on"]
		by = by.lerp(teeth, smoothstep(0.0, PINCHED, _since))
	wounds.tug(strain["at"], strain["on"], by, _print.x * 0.5, _print.y * 0.5, strain["across"], strain["turn"])


func _take(dead: Creature, row: Dictionary) -> void:
	_dead = dead
	_grip_no = row["grip_no"]
	_tug = -1
	_since = 0.0
	_pulling = true
	_place = {}
	for key: String in ["bone", "along_pm", "turn_pm", "at_mm", "way"]:
		_place[key] = row[key]
	var slit: float = maxf(_eater._skin.mouth_shape().z, 0.02)
	_print = Vector2(row.get("wide_mm", slit * PRINT.x * 1000.0), row.get("long_mm", slit * PRINT.y * 1000.0)) * 0.001
	_forget()
	if not dead.open_wounds(row["id"]):
		return
	# Le morceau se calcule pendant qu'on tire, pas à la rupture.
	var bite := _place.duplicate()
	bite.merge({"wide_mm": roundi(_print.x * 1000), "long_mm": roundi(_print.y * 1000)})
	bite.merge({"tear_mm": roundi(_print.y * 1000), "deep_mm": 20, "mouth": 4, "layer": 1})
	var hollow := dead.carcass().hollow_of(bite)
	if not hollow.is_empty():
		_morsel = Morsel.new()
		_eater.add_child(_morsel)
		_morsel.setup(dead.carcass().wounds().morsel(hollow))


func _forget() -> void:
	if _morsel != null:
		_morsel.queue_free()
		_morsel = null


## Le milieu de l'empreinte, sur le corps tel qu'il est.
func _bitten_at() -> Vector3:
	var shown := _dead.carcass().place_shown(_place)
	return shown.get("point", _eater.rig.mouth_at)


func _depth() -> float:
	return maxf(_eater._skin.mouth_shape().z, 0.02) * DEPTH


## Le fond de la gueule, sur la fente : Z vers les lèvres, X en travers.
func _jaws() -> Transform3D:
	var rig := _eater.rig
	var bone: int = rig.mouth_bone
	var turn: Basis = rig.shown[bone].basis * _eater.plan.bones[bone].rest.basis.inverse()
	var slope: float = _eater._skin.mouth_shape().w
	var way := (turn * Vector3(0.0, -slope, 1.0)).normalized()
	var side := (turn * Vector3.RIGHT).normalized()
	return Transform3D(Basis(side, way.cross(side), way), rig.mouth_at - way * _depth())


func _on_fed(step: StringName, _at: Vector3) -> void:
	if _morsel == null or not _morsel.visible:
		return
	if step == &"chew":
		_morsel.chew(CHEWED)
	elif step == &"swallow":
		_morsel.chew(1.0)
