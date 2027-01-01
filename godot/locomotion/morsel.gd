extends Node3D
## Le morceau qui pend de la gueule (spec 054, règle 20) : la lanière de `wounds.morsel`, pliée le long d'une corde.
## Son haut est coupé net : il est tenu au fond de la gueule, et ne se voit qu'à partir des lèvres. Il raccourcit à
## chaque mastication, rentre à la déglutition, ou tombe quand la gueule lâche.
##
## Enfant du mangeur, puis de la carcasse s'il tombe. Un nœud exprès : `world/rebase.gd` ne parcourt pas un nœud
## enfant, et la corde compte ses places depuis son parent.

const LINKS := 10
const GRAVITY := 9.8
## Ce qu'un maillon garde de son élan en une seconde : la viande ballotte peu.
const KEEPS := 0.02
## Secondes pour rentrer ce qu'on vient de mâcher.
const DRAWN := 0.18
## Un parent qui saute d'autant en une image a été déplacé, il n'a pas couru (m).
const LEAP := 3.0
## Tombé : secondes avant qu'il ne bouge plus, et hauteur à laquelle il repose (m).
const SETTLE := 2.0
const THICK := 0.012
const REACH := 0.7

var _bones := Skeleton3D.new()
var _sheet: MeshInstance3D
var _long := 0.1
var _spots := PackedVector3Array()
var _was := PackedVector3Array()
var _parent_at := Vector3.ZERO
var _side := Vector3.RIGHT
var _inside := 0.0
## Ce qui est déjà rentré, et ce qui doit l'être (m).
var _eaten := 0.0
var _due := 0.0
## La peau sous lui, depuis le parent, et son dehors ; il s'y couche au lieu d'y entrer, jusqu'à `REACH` mètres.
var _bed := Vector3.ZERO
var _bed_up := Vector3.ZERO
var _loose := false
var _floor := -INF
var _since := 0.0


## `sheet` : rendu par `wounds.morsel`, pas encore dans l'arbre.
func setup(sheet: MeshInstance3D) -> void:
	_sheet = sheet
	var mesh: ArrayMesh = sheet.mesh
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var low := 0.0
	for p in points:
		low = minf(low, p.y)
	_long = maxf(-low, 0.01)
	var link := _long / (LINKS - 1)
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for p in points:
		var along := clampf(-p.y / link, 0.0, LINKS - 1.001)
		var first := floori(along)
		bones.append_array([first, first + 1, 0, 0])
		weights.append_array([1.0 - along + first, along - first, 0.0, 0.0])
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	var bent := ArrayMesh.new()
	var custom := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	bent.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, custom)
	bent.custom_aabb = AABB(-Vector3.ONE * _long * 1.5, Vector3.ONE * _long * 3.0)
	var skin := Skin.new()
	for i in LINKS:
		_bones.add_bone("link%d" % i)
		skin.add_bind(i, Transform3D(Basis.IDENTITY, Vector3(0.0, link * i, 0.0)))
	sheet.mesh = bent
	sheet.skin = skin
	_bones.add_child(sheet)
	sheet.skeleton = NodePath("..")
	add_child(_bones)
	hide()
	set_process(false)


## La chair vient de céder : `long` mètres, tendus des lèvres vers la plaie (`toward`, dans le monde) ; `away` : le
## dehors de la peau, là.
func tear_off(long: float, toward: Vector3, away: Vector3, jaws: Transform3D, inside: float) -> void:
	_eaten = 0.0
	_due = 0.0
	# Plus court que prévu : le surplus est coupé au fond de la gueule, pas au bout, qui est en charpie.
	_eaten = maxf(_long - inside - long, 0.0)
	_due = _eaten
	_parent_at = _home()
	_bed = toward - _parent_at
	_bed_up = away
	_inside = inside
	var lips := jaws.origin + jaws.basis.z * inside
	var way := (toward - lips).normalized()
	_spots.resize(LINKS)
	for i in LINKS:
		var out := _arc(i)
		_spots[i] = (_throat(jaws, out) if out <= inside else lips + way * (out - inside)) - _parent_at
	_was = _spots.duplicate()
	show()
	_bend(jaws)


## `share` : la part de ce qui dépasse des lèvres qui rentre ; 1 : tout est avalé.
func chew(share: float) -> void:
	_due = maxf(_due, _long if share >= 1.0 else _eaten + hangs() * share)


## Ce qui en dépasse des lèvres (m).
func hangs() -> float:
	return maxf(_long - _eaten - _inside, 0.0)


func is_gone() -> bool:
	return _eaten >= _long * 0.995


## La gueule s'ouvre : il tombe et reste au sol, `floor_height`, attaché à `to`.
func fall(to: Node3D, floor_height: float) -> void:
	if _loose:
		return
	_loose = true
	_bed_up = Vector3.ZERO
	_floor = floor_height
	var from := _home()
	reparent(to)
	_parent_at = _home()
	for i in LINKS:
		_spots[i] += from - _parent_at
		_was[i] += from - _parent_at
	set_process(true)


## Tombé, plus personne ne le mène : il finit seul, puis ne bouge plus.
func _process(delta: float) -> void:
	if _loose:
		advance(delta, Transform3D.IDENTITY)
	if not _loose or _since > SETTLE:
		set_process(false)


## `jaws` : l'origine au fond de la gueule, Z vers les lèvres, X en travers, dans le monde.
func advance(delta: float, jaws: Transform3D) -> void:
	if not visible or _spots.is_empty() or delta <= 0.0:
		return
	if _loose:
		_since += delta
		if _since > SETTLE:
			return
	else:
		_eaten = move_toward(_eaten, _due, _long * delta / DRAWN * 0.5)
	# La corde est dans le repère du parent, l'élan dans celui du monde.
	var home := _home()
	var gone := home - _parent_at
	_parent_at = home
	if gone.length() < LEAP:
		_bed -= gone
		for i in LINKS:
			_spots[i] -= gone
			_was[i] -= gone
	var keep := pow(KEEPS, delta)
	var fall_by := Vector3.DOWN * GRAVITY * delta * delta
	for i in LINKS:
		var at := _spots[i]
		_spots[i] += (at - _was[i]) * keep + fall_by
		_was[i] = at
	var link := _long / (LINKS - 1)
	for k in 12:
		_hold(jaws, home)
		for i in LINKS - 1:
			var apart := _spots[i + 1] - _spots[i]
			var want := link if _loose else minf(link, maxf(_arc(i + 1), 0.0) - maxf(_arc(i), 0.0))
			var off := apart - apart.normalized() * want
			_spots[i] += off * 0.5
			_spots[i + 1] -= off * 0.5
	_hold(jaws, home)
	_bend(jaws)


func _home() -> Vector3:
	return (get_parent() as Node3D).global_position


## Chemin du maillon `i` depuis le fond de la gueule ; négatif : avalé.
func _arc(i: int) -> float:
	return _long * i / (LINKS - 1) - _eaten


func _throat(jaws: Transform3D, out: float) -> Vector3:
	return jaws.origin + jaws.basis.z * maxf(out, 0.0)


## Ce qui est dans la gueule y reste ; le reste ne passe pas sous le sol.
func _hold(jaws: Transform3D, home: Vector3) -> void:
	for i in LINKS:
		if not _loose and _arc(i) <= _inside:
			_spots[i] = _throat(jaws, _arc(i)) - home
			_was[i] = _spots[i]
			continue
		var off := _spots[i] - _bed
		var deep := THICK - off.dot(_bed_up)
		if _bed_up != Vector3.ZERO and deep > 0.0 and off.length() < REACH:
			_spots[i] += _bed_up * deep
			_was[i] += _bed_up * deep
		if _spots[i].y + home.y < _floor + THICK:
			_spots[i].y = _floor + THICK - home.y
			# Il colle où il tombe.
			_was[i] = _spots[i]


func _bend(jaws: Transform3D) -> void:
	if not _loose:
		_side = jaws.basis.x
	global_transform = Transform3D(Basis.IDENTITY, _home() + _spots[LINKS - 1])
	for i in LINKS:
		var up := _spots[maxi(i - 1, 0)] - _spots[mini(i + 1, LINKS - 1)]
		up = up.normalized() if up.length() > 1e-5 else Vector3.UP
		var side := (_side - up * _side.dot(up)).normalized()
		_bones.set_bone_pose_position(i, _spots[i] - _spots[LINKS - 1])
		_bones.set_bone_pose_rotation(i, Basis(side, up, side.cross(up)).get_rotation_quaternion())
		# Ce qui est avalé ne dépasse pas de la tête.
		var swallowed := not _loose and _arc(i) < 0.0
		_bones.set_bone_pose_scale(i, Vector3.ONE * (0.02 if swallowed else 1.0))
