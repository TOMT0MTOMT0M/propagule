extends RefCounted
## Squelette visible de la construction : vertèbres, côtes, crâne, os longs, doigts. Chaque pièce
## est un petit maillage propre, posé sur son os (`BoneAttachment3D`), qui pousse quand son
## moment vient. Tout est déduit de la géométrie des os de la recette.
##
## `shape` calcule tout sans toucher à la scène (il peut tourner dans un fil), `attach` pose les
## pièces sur le squelette. `glide_from` fait partir les pièces de la forme d'un autre squelette ;
## `glide` les amène à leur place.

const BONE := preload("res://creature/build/build_bone.gdshader")
const Plan := preload("res://locomotion/body_plan.gd")


class Piece:
	var node: MeshInstance3D
	var mesh: ArrayMesh
	var bone := 0
	## Nom stable d'un squelette à l'autre : « patte arrière gauche, tibia », « troisième côte »…
	var key := ""
	## Moment où la pièce commence à pousser et durée, en unités de la pousse (0 à 1).
	var start := 0.0
	var dur := 0.1
	## Ses sommets, dans son propre repère ; gardés seulement pour une carcasse (`shape`, `hide`).
	var points := PackedVector3Array()
	var arrays := []
	## Côtes : se tracent le long d'elles-mêmes au lieu de grossir.
	var drawn := false
	## Place au repos, dans le repère de l'os.
	var basis := Basis()
	var origin := Vector3.ZERO
	## Départ du glissement, dans le même repère ; `born` : absente du squelette d'avant.
	var from := Transform3D()
	var born := false


## Une pièce du squelette d'avant, qui se résorbe dans le nouveau. Repère du corps.
class Leaver:
	var node: MeshInstance3D
	var from := Transform3D()
	var to := Transform3D()


## Un os qui pousse ou se résorbe garde cette part de sa taille au bout du chemin.
const STUB := 0.02
## `Bone.veil` d'une palmure.
const WEB := 3
## Rayon le plus fin d'un rayon d'aile, mètres.
const RAY_LEAST := 0.0022
## Bout d'un os long : [distance à l'articulation et rayon, en rayons de tête ; part du fût].
const KNOB: Array[Vector3] = [
	Vector3(-0.35, 0.40, 0.4),
	Vector3(-0.15, 0.80, 0.6),
	Vector3(0.35, 1.0, 0.9),
	Vector3(1.0, 0.86, 1.0),
	Vector3(1.9, 0.56, 1.06),
]
## Le fût entre les deux têtes : [place, rayon].
const SHAFT: Array[Vector2] = [
	Vector2(0.0, 1.0),
	Vector2(0.25, 0.94),
	Vector2(0.5, 0.90),
	Vector2(0.75, 0.94),
	Vector2(1.0, 1.08)
]

## Sur une carcasse, les côtes s'ouvrent jusqu'à cette part de ce qu'il y a de l'axe à la peau ; et au bord de l'échine.
## Ce sont les nombres de `rig/flesh_table.rs` : la gueule s'arrête là où l'image montre la côte.
const RIB_UNDER := 0.84
const RIB_ROOT := 0.62
## Le tour de la peau autour d'un os du tronc : places le long de l'os, secteurs du ventre au dos.
const GIRTH_PLACES := 9
const GIRTH_SECTORS := 17

var pieces: Array[Piece] = []
## Instant (0 à 1) où chaque os est posé, sa longueur et son milieu au repos.
var done := PackedFloat32Array()
var lengths := PackedFloat32Array()
var middles := PackedVector3Array()
var jaws: Array[Piece] = []

var _plan: Plan
var _skeleton: Skeleton3D
var _holders := {}
## Nom de chaque os, et l'inverse.
var _names := PackedStringArray()
var _named := {}
var _leavers: Array[Leaver] = []
var _stage: Node3D
## Avancement du glissement ; 1 : chacun à sa place.
var _slid := 1.0
var _grown := -1.0
var _start := PackedFloat32Array()
var _span := PackedFloat32Array()
var _eyes: Array = []
var _mouth := Vector4.ZERO
var _material := ShaderMaterial.new()
var _verts := PackedVector3Array()
var _norms := PackedVector3Array()
var _uvs := PackedVector2Array()
var _index := PackedInt32Array()
## Tour de la peau par os du tronc (`_read_girth`) ; vide : les côtes de la pousse, au milieu de la chair.
var _girth := {}
var _hide := {}


## Calcule les pièces, sans la scène : peut tourner dans un fil. `eyes` et `mouth` : ceux de
## `take_skin()`, ou ceux de `head_guess.gd`. `hide` : la peau au repos (`vertices`, `bones`, `weights`, `web_from`),
## pour une carcasse : ses côtes s'ouvrent alors vers elle, chacune à sa façon, sur les os de `ribbed`
## (`BodyCarcass.ribbed`, la même cage que la table de chair) ; la pousse, elle, en met sur tout le tronc.
func shape(plan: Plan, eyes: Array, mouth: Vector4, hide := {}) -> void:
	_plan = plan
	_hide = hide
	_eyes = eyes
	_mouth = mouth
	_material.shader = BONE
	_name_bones()
	_schedule()
	var trunk := {}
	for i in plan.trunk:
		trunk[i] = true
	if not hide.is_empty():
		_read_girth(trunk)
		var ribbed: PackedInt32Array = hide["ribbed"]
		for i in plan.trunk:
			trunk[i] = ribbed.has(i)
	for i in plan.bones.size():
		var bone := plan.bones[i]
		if i == plan.head:
			_skull(i)
		elif bone.kind == Plan.Kind.AXIS:
			_vertebrae(i, trunk.get(i, false))
		elif bone.fused:
			_blade(i)
		else:
			_long_bone(i)
	var count := {}
	for piece in pieces:
		var nth: int = count.get(piece.key, 0)
		count[piece.key] = nth + 1
		piece.key += "#%d" % nth
	_hide = {}


## Pose les pièces sur `skeleton`, qui porte les os du plan.
func attach(skeleton: Skeleton3D) -> void:
	_skeleton = skeleton
	for piece in pieces:
		var node := MeshInstance3D.new()
		node.mesh = piece.mesh
		node.material_override = _material
		node.visible = false
		node.transform = Transform3D(piece.basis, piece.origin)
		piece.node = node
		var holder: BoneAttachment3D = _holders.get(piece.bone)
		if holder == null:
			holder = BoneAttachment3D.new()
			holder.bone_name = skeleton.get_bone_name(piece.bone)
			_holders[piece.bone] = holder
		holder.add_child(node)
	for holder: BoneAttachment3D in _holders.values():
		skeleton.add_child(holder)


## `t` : avancement de la pousse, 0 à 1.
func grow(t: float) -> void:
	if t == _grown:
		return
	_grown = t
	for piece in pieces:
		var u := clampf((t - piece.start) / piece.dur, 0.0, 1.0)
		piece.node.visible = u > 0.0
		if u <= 0.0:
			continue
		if piece.drawn:
			piece.node.set_instance_shader_parameter("grow", _ease(u))
			piece.node.transform = Transform3D(piece.basis, piece.origin)
		else:
			# Une pièce s'allonge d'abord, puis s'étoffe, avec un petit rebond à la pose.
			var long := _back(u)
			var wide := lerpf(0.45, 1.0, smoothstep(0.0, 0.8, u)) * (1.0 + 0.16 * sin(u * PI) * u)
			piece.node.transform = Transform3D(
				piece.basis * Basis.from_scale(Vector3(wide, maxf(long, 0.02), wide)), piece.origin
			)
		piece.node.set_instance_shader_parameter(
			"fresh",
			1.0 - smoothstep(piece.start + piece.dur * 0.6, piece.start + piece.dur + 0.12, t)
		)


## Cache tout, une fois la peau close.
func hide() -> void:
	if _grown < 0.0:
		return
	_grown = -1.0
	for piece in pieces:
		piece.node.visible = false


# --- D'un squelette à l'autre ---


func is_gliding() -> bool:
	return _slid < 1.0


func slid() -> float:
	return _slid


## Part de la forme montrée par `old` (les deux au repos). Les pièces de même nom glissent, les
## neuves sortent de leur attache, celles qui n'existent plus y rentrent, portées par `stage` (repère
## du corps). `old` ne sert plus ensuite : son squelette peut partir.
func glide_from(old: RefCounted, stage: Node3D) -> void:
	_stage = stage
	var before: Plan = old._plan
	var back := _maps(_plan, _names, before, old._named)
	var ahead := _maps(before, old._names, _plan, _named)
	var known := {}
	for piece: Piece in old.pieces:
		known[piece.key] = piece
	for piece in pieces:
		var home := _plan.bones[piece.bone].rest
		var rest := home * Transform3D(piece.basis, piece.origin)
		var start := back[piece.bone] * rest
		var same: Piece = known.get(piece.key)
		piece.born = same == null
		if same != null:
			var seat: Transform3D = (
				before.bones[same.bone].rest * Transform3D(same.basis, same.origin)
			)
			start.origin = seat.origin
			if old.is_gliding():
				# Le squelette d'avant glissait encore : on part de ce qu'on voit.
				var seen: Transform3D = before.bones[same.bone].rest * same.node.transform
				start = seen * seat.affine_inverse() * start
			known.erase(piece.key)
		elif back[piece.bone].basis.determinant() > 0.01:
			# Une pièce de plus sur un os qui était déjà là sort de sa propre place.
			start.basis = start.basis * STUB
		piece.from = home.affine_inverse() * start
	for piece: Piece in known.values():
		var leaver := Leaver.new()
		leaver.node = piece.node
		leaver.from = before.bones[piece.bone].rest * piece.node.transform
		leaver.to = ahead[piece.bone] * leaver.from
		if ahead[piece.bone].basis.determinant() > 0.01:
			leaver.to.basis = leaver.to.basis * STUB
		_adopt(leaver)
	for leaver: Leaver in old._leavers:
		leaver.from = leaver.node.transform
		_adopt(leaver)
	old._leavers.clear()
	_slid = 0.0
	glide(0.0)


## Finit le glissement d'un coup ; le prochain `grow` repose tout.
func settle() -> void:
	if is_gliding():
		glide(1.0)
		_grown = -1.0


## `u` de 0 (forme d'avant) à 1 (à sa place). À appeler après `grow` et `open_jaw`.
func glide(u: float) -> void:
	_slid = clampf(u, 0.0, 1.0)
	var s := smoothstep(0.0, 1.0, _slid)
	for piece in pieces:
		piece.node.transform = _between(piece.from, Transform3D(piece.basis, piece.origin), s)
		if piece.born:
			piece.node.set_instance_shader_parameter("fresh", 1.0 - s)
	for leaver in _leavers:
		leaver.node.transform = _between(leaver.from, leaver.to, s)
	if _slid >= 1.0:
		for leaver in _leavers:
			leaver.node.queue_free()
		_leavers.clear()


func _adopt(leaver: Leaver) -> void:
	leaver.node.get_parent().remove_child(leaver.node)
	_stage.add_child(leaver.node)
	leaver.node.transform = leaver.from
	_leavers.append(leaver)


## Axe par axe et non par rotation : deux os qui se touchent au départ et à l'arrivée se touchent
## pendant tout le trajet.
static func _between(a: Transform3D, b: Transform3D, s: float) -> Transform3D:
	return Transform3D(
		a.basis.x.lerp(b.basis.x, s),
		a.basis.y.lerp(b.basis.y, s),
		a.basis.z.lerp(b.basis.z, s),
		a.origin.lerp(b.origin, s)
	)


## Par os de `plan`, ce qui l'amène sur l'os de même nom de `other`. Un os sans pareil se replie
## sur l'attache de son rameau, qui suit l'os porteur.
static func _maps(
	plan: Plan, names: PackedStringArray, other: Plan, named: Dictionary
) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in plan.bones.size():
		var bone := plan.bones[i]
		if named.has(names[i]):
			var twin := other.bones[named[names[i]]]
			var way := bone.direction()
			var long := twin.length() / maxf(bone.length(), 0.001)
			var wide := (
				(twin.radius_head + twin.radius_tail)
				/ maxf(bone.radius_head + bone.radius_tail, 0.001)
			)
			# Étire le long de l'os, puis tourne au plus court.
			var pull := Basis.from_scale(Vector3.ONE * wide)
			for k in 3:
				pull[k] += way * way[k] * (long - wide)
			var turn := Basis(Quaternion(way, twin.direction()))
			var basis := turn * pull
			out.append(Transform3D(basis, twin.head - basis * bone.head))
		elif bone.parent < 0:
			out.append(Transform3D(Basis.from_scale(Vector3.ONE * STUB), bone.head * (1.0 - STUB)))
		elif named.has(names[bone.parent]):
			var fold := Transform3D(Basis.from_scale(Vector3.ONE * STUB), bone.head * (1.0 - STUB))
			out.append(out[bone.parent] * fold)
		else:
			out.append(out[bone.parent])
	return out


## Noms des os d'après leur rôle, pour reconnaître « le même » dans un autre squelette. Un os sans
## rôle est nommé d'après son porteur et son rang.
func _name_bones() -> void:
	var count := _plan.bones.size()
	_names.resize(count)
	for k in _plan.trunk.size():
		_names[_plan.trunk[k]] = "trunk%d" % k
	for k in _plan.neck.size():
		_names[_plan.neck[k]] = "neck%d" % k
	for k in _plan.tail.size():
		if _names[_plan.tail[k]].is_empty():
			_names[_plan.tail[k]] = "tail%d" % k
	_names[_plan.head] = "head"
	for leg in _plan.legs:
		var whose := "leg%d%+d" % [leg.girdle, leg.side]
		if leg.root >= 0:
			_names[leg.root] = whose + "root"
		_names[leg.upper] = whose + "upper"
		_names[leg.lower] = whose + "lower"
		if leg.metapod >= 0:
			_names[leg.metapod] = whose + "metapod"
		_names[leg.paw] = whose + "paw"
	var ranks := {}
	for i in count:
		if _names[i].is_empty():
			var bone := _plan.bones[i]
			var stem := (
				"%s/%d%+d" % [_names[bone.parent] if bone.parent >= 0 else "", bone.kind, bone.side]
			)
			ranks[stem] = int(ranks.get(stem, 0)) + 1
			_names[i] = "%s.%d" % [stem, ranks[stem]]
		_named[_names[i]] = i


## Ouvre la mâchoire, en radians.
func open_jaw(angle: float) -> void:
	for piece in jaws:
		if piece.node.visible:
			piece.node.transform = Transform3D(
				Basis(Vector3.RIGHT, angle) * piece.basis, piece.origin
			)


func _ease(u: float) -> float:
	return 1.0 - pow(1.0 - u, 2.2)


func _back(u: float) -> float:
	var v := u - 1.0
	return 1.0 + 2.6 * v * v * v + 1.6 * v * v


## Parents d'abord : un membre bourgeonne quand l'os qui le porte est arrivé à son attache. La
## durée de chaque os suit sa longueur.
func _schedule() -> void:
	var count := _plan.bones.size()
	_start.resize(count)
	_span.resize(count)
	var end := 0.001
	for i in count:
		var bone := _plan.bones[i]
		_span[i] = 0.2 + bone.length() * 1.15
		_start[i] = 0.0
		if bone.parent >= 0:
			var parent := _plan.bones[bone.parent]
			var along := clampf(
				(bone.head - parent.head).dot(parent.direction()) / maxf(parent.length(), 0.001),
				0.0,
				1.0
			)
			_start[i] = _start[bone.parent] + _span[bone.parent] * lerpf(0.3, 0.85, along)
			# Les côtés ne poussent pas à l'unisson.
			if bone.side < 0:
				_start[i] += 0.07
		end = maxf(end, _start[i] + _span[i])
	done.resize(count)
	lengths.resize(count)
	middles.resize(count)
	for i in count:
		_start[i] *= 0.9 / end
		_span[i] *= 0.9 / end
		done[i] = minf(_start[i] + _span[i], 0.97)
		lengths[i] = _plan.bones[i].length()
		middles[i] = _plan.bones[i].head.lerp(_plan.bones[i].tail, 0.5)


# --- Pièces ---


## Les vertèbres dessinées le long de cet os ; une carcasse porte deux paires de côtes par vertèbre.
static func vertebrae_in(bone: Plan.Bone) -> int:
	return clampi(roundi(bone.length() / ((bone.radius_head + bone.radius_tail) * 0.17)), 2, 7)


## Une file de vertèbres, et sur le tronc une paire de côtes par vertèbre.
func _vertebrae(i: int, ribbed: bool) -> void:
	var bone := _plan.bones[i]
	var dir := bone.direction()
	var up := _up_of(dir)
	var side := up.cross(dir).normalized()
	var count := vertebrae_in(bone)
	for k in count:
		var s := (k + 0.5) / count
		var r := lerpf(bone.radius_head, bone.radius_tail, s)
		var at := bone.head.lerp(bone.tail, s) + up * r * 0.34
		var thick := bone.length() / count
		var core := minf(r * 0.20, thick * 0.55)
		var basis := Basis(side, dir, side.cross(dir))
		var start := _start[i] + _span[i] * 0.78 * s
		var dur := _span[i] * 0.3
		_begin()
		# Corps en sablier, apophyse épineuse couchée vers l'arrière, deux transverses.
		_tube(
			[Vector3(0, -thick * 0.38, 0), Vector3(0, 0, 0), Vector3(0, thick * 0.38, 0)],
			[core * 1.15, core * 0.8, core * 1.15],
			10
		)
		var back := up * r * 0.36 - dir * thick * 0.45
		var top := basis.inverse() * (up * core * 0.6)
		var tip := basis.inverse() * back
		_tube([top, top.lerp(tip, 0.6), tip], [core * 0.42, core * 0.24, core * 0.36], 7)
		for flank: float in [-1.0, 1.0]:
			var out := basis.inverse() * (side * flank * r * 0.33 + up * r * 0.06)
			_tube([out * 0.2, out], [core * 0.36, core * 0.2], 6)
		_add(i, at, basis, start, dur, "vertebra")
		if ribbed and count > 0:
			if _girth.has(i):
				# Une bête en a treize à dix-huit paires : deux par vertèbre dessinée.
				for half: float in [-0.25, 0.25]:
					_ribs(i, at + dir * thick * half, r, dir, up, side, start, thick * 0.5)
			else:
				_ribs(i, at, r, dir, up, side, start + dur * 0.55, thick)


func _ribs(
	i: int,
	at: Vector3,
	r: float,
	dir: Vector3,
	up: Vector3,
	side: Vector3,
	start: float,
	thick: float
) -> void:
	# Le cercle des côtes est centré sur l'os (la vertèbre est plus haut).
	var centre := at - up * r * 0.34
	for flank: float in [-1.0, 1.0]:
		var path: Array[Vector3] = []
		var radii: Array[float] = []
		var wide := minf(r * 0.050, thick * 0.2)
		var open := _girth.has(i)
		var along := (centre - _plan.bones[i].head).dot(dir) / maxf(_plan.bones[i].length(), 0.001)
		var under := RIB_UNDER
		var lean := 0.0
		var bow := 0.0
		var flat := 1.0
		var sweep := 0.30
		if open:
			# Égales, elles font une échelle.
			var dice := RandomNumberGenerator.new()
			dice.seed = pieces.size() * 7919 + i
			under += dice.randf_range(-0.045, 0.02)
			lean = dice.randf_range(-0.22, 0.12)
			bow = dice.randf_range(0.5, 1.1)
			# Une vraie côte est une lame : large le long du corps, mince vers la peau, couchée vers l'arrière et le bas.
			wide = thick * dice.randf_range(0.17, 0.40)
			flat = 0.38
			sweep = dice.randf_range(0.42, 0.62)
			centre += dir * thick * dice.randf_range(-0.24, 0.24)
			# La tête de la côte, contre la vertèbre.
			path.append(centre + side * flank * r * 0.06 + up * r * 0.42 - at)
			radii.append(wide * 0.7)
		for k in 9:
			var s := k / 8.0
			var angle := lerpf(1.32, -0.9, s)
			var reach := r * lerpf(0.46, 0.62, sin(s * PI * 0.75))
			if open:
				# Couchée vers l'arrière, la côte passe sous la peau d'une autre place, parfois d'un autre os.
				var rise := sin(angle) * r
				var shift := rise * lean - bow * rise * rise - s * s * r * sweep
				reach = _skin_at(i, along + shift / maxf(_plan.bones[i].length(), 0.001), angle) * lerpf(RIB_ROOT, under, sin(s * PI * 0.75))
			elif k == 0:
				reach = r * 0.36
			var p := centre + side * flank * cos(angle) * reach + up * sin(angle) * reach
			p -= dir * s * s * r * sweep
			var high := sin(angle) * reach
			p += dir * (high * lean - bow * high * high)
			path.append(p - at)
			radii.append(wide * (lerpf(0.85, 1.0, sin(s * PI)) if open else lerpf(1.15, 0.45, s)))
		_begin()
		_tube(path, radii, 9 if open else 7, flat, up if open else Vector3.ZERO)
		var piece := _add(i, at, Basis(), start, _span[i] * 0.42, "rib%+d" % flank)
		piece.drawn = true


## Le tour de la peau autour de chaque os du tronc : distance du plus proche des sommets que cet os porte le plus, par
## place et par secteur, les deux flancs ensemble : une moyenne ferait sortir la côte là où le dos se creuse. Une case sans sommet (l'épaule la couvre) prend la plus proche.
func _read_girth(trunk: Dictionary) -> void:
	var points: PackedVector3Array = _hide["vertices"]
	var bones: PackedInt32Array = _hide["bones"]
	var weights: PackedFloat32Array = _hide["weights"]
	var own: int = _hide["web_from"]
	var slots := roundi(float(bones.size()) / maxi(points.size(), 1))
	var least_of := {}
	for i: int in trunk:
		var none := PackedFloat32Array()
		none.resize(GIRTH_PLACES * GIRTH_SECTORS)
		none.fill(INF)
		least_of[i] = none
	for v in mini(own, points.size()):
		var best := v * slots
		for k in range(best + 1, v * slots + slots):
			if weights[k] > weights[best]:
				best = k
		if not trunk.has(bones[best]):
			continue
		# La peau au droit d'un os est parfois portée par son voisin.
		for b: int in trunk:
			var bone := _plan.bones[b]
			var dir := bone.direction()
			var off := points[v] - bone.head
			var t := off.dot(dir) / maxf(bone.length(), 0.001)
			if t < -0.05 or t > 1.05:
				continue
			off -= dir * off.dot(dir)
			var up := _up_of(dir)
			var high := off.dot(up)
			var angle := atan2(high, absf(off.dot(up.cross(dir).normalized())))
			var place := clampi(roundi(t * (GIRTH_PLACES - 1)), 0, GIRTH_PLACES - 1)
			var sector := clampi(roundi((angle / PI + 0.5) * (GIRTH_SECTORS - 1)), 0, GIRTH_SECTORS - 1)
			var near_by: PackedFloat32Array = least_of[b]
			var cell := place * GIRTH_SECTORS + sector
			near_by[cell] = minf(near_by[cell], off.length())
			least_of[b] = near_by
	for i: int in trunk:
		var found: PackedFloat32Array = least_of[i]
		var bone := _plan.bones[i]
		var girth := PackedFloat32Array()
		for cell in found.size():
			var near := -1
			var least := 1 << 20
			for other in found.size():
				var aside := absi(other / GIRTH_SECTORS - cell / GIRTH_SECTORS) * 2
				aside += absi(other % GIRTH_SECTORS - cell % GIRTH_SECTORS)
				if found[other] < INF and aside < least:
					least = aside
					near = other
			girth.append(found[near] if near >= 0 else (bone.radius_head + bone.radius_tail) * 0.5)
		_girth[i] = girth


## De l'axe de l'os à la peau, à `t` le long de l'os et `angle` au-dessus de l'horizontale. Passé un bout, l'os suivant.
func _skin_at(i: int, t: float, angle: float) -> float:
	var rank := _plan.trunk.find(i)
	var step := -1 if t < 0.0 else 1
	if (t < 0.0 or t > 1.0) and rank + step >= 0 and rank + step < _plan.trunk.size():
		var over := (-t if t < 0.0 else t - 1.0) * _plan.bones[i].length()
		i = _plan.trunk[rank + step]
		over = minf(over / maxf(_plan.bones[i].length(), 0.001), 1.0)
		t = 1.0 - over if step < 0 else over
	var girth: PackedFloat32Array = _girth[i]
	var x := clampf(t, 0.0, 1.0) * (GIRTH_PLACES - 1)
	var y := clampf(angle / PI + 0.5, 0.0, 1.0) * (GIRTH_SECTORS - 1)
	var a := mini(int(x), GIRTH_PLACES - 2)
	var b := mini(int(y), GIRTH_SECTORS - 2)
	var first := lerpf(girth[a * GIRTH_SECTORS + b], girth[a * GIRTH_SECTORS + b + 1], y - b)
	var next := lerpf(girth[(a + 1) * GIRTH_SECTORS + b], girth[(a + 1) * GIRTH_SECTORS + b + 1], y - b)
	return lerpf(first, next, x - a)


## Le haut d'un os : vers le dos, ou vers la nuque s'il est dressé.
static func _up_of(dir: Vector3) -> Vector3:
	var up := Vector3.UP - dir * dir.y
	if up.length() < 0.35:
		up = Vector3(0.0, 0.0, -1.0) - dir * -dir.z
	return up.normalized()


## Os long : diaphyse fine et un peu arquée, têtes renflées à condyles. Les voiles ont des rayons
## grêles ; un bout de membre porte trois doigts.
func _long_bone(i: int) -> void:
	var bone := _plan.bones[i]
	var length := bone.length()
	var leaf := true
	for other in _plan.bones:
		if other.parent == i:
			leaf = false
	var mean := (bone.radius_head + bone.radius_tail) * 0.5
	var shaft := minf(mean * 0.22, length * 0.11)
	var head_r := minf(bone.radius_head * 0.46, length * 0.2)
	var tail_r := minf(bone.radius_tail * 0.46, length * 0.2)
	if bone.veil > 0:
		# Grêle, mais pas au point de se dessiner en pointillé.
		shaft = maxf(shaft * 0.6, minf(RAY_LEAST, mean * 0.6))
		head_r = maxf(head_r * 0.6, shaft)
		tail_r = maxf(tail_r * 0.45, shaft)
	var basis := Basis(Quaternion(Vector3.UP, bone.direction()))
	var bow := basis.inverse() * Vector3(0.0, 0.0, -1.0)
	bow.y = 0.0
	bow = bow.normalized() * length * 0.045
	var path: Array[Vector3] = []
	var radii: Array[float] = []
	# Les têtes se mesurent en rayons et non en part de l'os : un os long garde un bout rond, qui
	# dépasse un peu son articulation et touche l'os voisin.
	var room := minf(1.0, length / maxf(3.2 * (head_r + tail_r), 0.0001))
	for key in KNOB:
		path.append(Vector3(0.0, key.x * head_r * room, 0.0))
		radii.append(maxf(head_r * key.y, shaft * key.z))
	for key in SHAFT:
		var s := lerpf(3.0 * head_r * room, length - 3.0 * tail_r * room, key.x)
		path.append(Vector3(0.0, s, 0.0))
		radii.append(shaft * key.y)
	for k in range(KNOB.size() - 1, -1, -1):
		var key := KNOB[k]
		path.append(Vector3(0.0, length - key.x * tail_r * room, 0.0))
		radii.append(maxf(tail_r * key.y, shaft * key.z))
	for k in path.size():
		path[k] += bow * sin(clampf(path[k].y / length, 0.0, 1.0) * PI)
	_begin()
	_tube(path, radii, 14, 0.82)
	# Condyles : deux bosses jumelles au bout distal, une tête ronde au bout proximal.
	if bone.veil == 0 and not leaf:
		for flank: float in [-1.0, 1.0]:
			_ball(Vector3(flank * tail_r * 0.45, length - tail_r * 0.35, 0.0), tail_r * 0.68)
		_ball(Vector3(0.0, length - tail_r * 0.3, tail_r * 0.95), tail_r * 0.34)
	_add(i, bone.head, basis, _start[i], _span[i], "bone")
	# Un pied palmé a des doigts ; un rayon de palmure en l'air n'en a pas.
	if leaf and (bone.veil == 0 or (bone.veil == WEB and _on_ground(bone))):
		_digits(i)


static func _on_ground(bone: Plan.Bone) -> bool:
	return absf(bone.tail.y) < bone.radius_tail * 2.5


func _digits(i: int) -> void:
	var bone := _plan.bones[i]
	var dir := bone.direction()
	var flat := Vector3(dir.x, 0.0, dir.z)
	flat = flat.normalized() if flat.length() > 0.25 else Vector3(0, 0, 1)
	var side := Vector3.UP.cross(flat).normalized()
	var r := bone.radius_tail
	# Les griffes d'un pied posé touchent le sol (y = 0 du corps).
	var fall := bone.tail.y - r * 0.03 if _on_ground(bone) else r * 0.42
	for k in 3:
		var spread := (k - 1) * 0.55
		var way := (flat + side * spread).normalized()
		var reach := r * (1.35 if k == 1 else 1.1) * (2.2 if bone.veil == WEB else 1.0)
		var mid := way * reach * 0.55 + Vector3(0, -fall * 0.42, 0)
		var tip := way * reach + Vector3(0, -fall, 0)
		_begin()
		_tube(
			[Vector3.ZERO, mid * 0.5, mid, mid.lerp(tip, 0.55), tip],
			[r * 0.13, r * 0.085, r * 0.12, r * 0.07, r * 0.015],
			8
		)
		_add(
			i, bone.tail, Basis(), _start[i] + _span[i] * (0.75 + 0.08 * k), _span[i] * 0.4, "digit"
		)


## Ceinture soudée (omoplate, bassin) : une lame évasée bordée d'un bourrelet.
func _blade(i: int) -> void:
	var bone := _plan.bones[i]
	var length := bone.length()
	var basis := Basis(Quaternion(Vector3.UP, bone.direction()))
	var r := maxf(bone.radius_head, bone.radius_tail)
	var path: Array[Vector3] = []
	var radii: Array[float] = []
	for k in 8:
		var s := k / 7.0
		path.append(Vector3(0.0, s * length, 0.0))
		radii.append(
			r * lerpf(0.52, 0.2, smoothstep(0.0, 0.62, s)) + r * 0.12 * smoothstep(0.7, 1.0, s)
		)
	radii[0] = r * 0.14
	radii[7] = r * 0.1
	_begin()
	_tube(path, radii, 14, 0.34)
	_add(i, bone.head, basis, _start[i], _span[i], "bone")


## Boîte crânienne, museau, cercles orbitaires à la place exacte des yeux et deux mandibules.
func _skull(i: int) -> void:
	var bone := _plan.bones[i]
	var dir := bone.direction()
	var up := (Vector3.UP - dir * dir.y).normalized()
	var side := up.cross(dir).normalized()
	var r0 := bone.radius_head
	var r1 := bone.radius_tail
	var front := bone.length() + r1 * 0.55
	if _mouth.z > 0.0:
		front = maxf(
			(Vector3(0, _mouth.y, _mouth.x) - bone.head).dot(dir) - r1 * 0.18, bone.length()
		)
	var path: Array[Vector3] = []
	var radii: Array[float] = []
	var keys: Array[Vector2] = [
		Vector2(-0.45, 0.06),
		Vector2(-0.34, 0.40),
		Vector2(-0.08, 0.60),
		Vector2(0.22, 0.58),
		Vector2(0.42, 0.40),
		Vector2(0.58, 0.31),
		Vector2(0.78, 0.25),
		Vector2(0.93, 0.20),
		Vector2(1.0, 0.06)
	]
	for key in keys:
		var s := key.x
		var along := s * front if s >= 0.0 else s * r0
		var r := lerpf(r0, r1, clampf(along / maxf(front, 0.001), 0.0, 1.0))
		path.append(dir * along + up * r * lerpf(0.14, 0.05, maxf(s, 0.0)))
		radii.append(r * key.y)
	_begin()
	_tube(path, radii, 20, 0.78, up)
	_add(i, bone.head, Basis(), _start[i], _span[i] * 0.8, "skull")
	# Orbites : un anneau d'os autour de chaque œil porté par la tête, relié au crâne.
	for eye: Dictionary in _eyes:
		if int(eye.get("bone", i)) != i:
			continue
		var out: Vector3 = eye["out"]
		var rad := float(eye["radius"]) * 1.12
		var seen: Vector3 = eye["center"]
		var centre := seen - out * float(eye["radius"]) * 0.7
		var across := out.cross(Vector3.UP).normalized()
		var tall := across.cross(out).normalized()
		var ring: Array[Vector3] = []
		var wide: Array[float] = []
		for k in 17:
			var a := k * TAU / 16.0
			ring.append((across * cos(a) + tall * sin(a)) * rad)
			wide.append(rad * (0.17 + 0.07 * maxf(sin(a), 0.0)))
		_begin()
		_tube(ring, wide, 8)
		var on_axis := dir * clampf((centre - bone.head).dot(dir), 0.0, front * 0.7)
		var inward := bone.head + on_axis - centre
		_tube([-out * rad * 0.2 - tall * rad, inward * 0.6], [rad * 0.2, rad * 0.14], 7)
		_add(i, centre, Basis(), _start[i] + _span[i] * 0.55, _span[i] * 0.45, "orbit")
	_jaw(i, dir, up, side, front, r0, r1)


func _jaw(
	i: int, dir: Vector3, up: Vector3, side: Vector3, front: float, r0: float, r1: float
) -> void:
	var bone := _plan.bones[i]
	var hinge := bone.head + dir * r0 * 0.08 - up * r0 * 0.12
	var low := r1 * 0.30
	if _mouth.z > 0.0:
		var slit := Vector3(0.0, _mouth.y, _mouth.x) - bone.head
		low = clampf(-slit.dot(up) + r1 * 0.14, r1 * 0.1, r1 * 0.5)
	var chin := bone.head + dir * front * 0.95 - up * low
	for flank: float in [-1.0, 1.0]:
		var path: Array[Vector3] = []
		var radii: Array[float] = []
		for k in 9:
			var s := k / 8.0
			var p := hinge.lerp(chin, s)
			p += side * flank * sin((1.0 - s) * PI * 0.62) * lerpf(r0, r1, s) * 0.46
			p -= up * sin(s * PI) * r0 * 0.14
			path.append(p - hinge)
			radii.append(lerpf(r0 * 0.105, r1 * 0.065, s) * (1.0 + 0.5 * pow(1.0 - s, 4.0)))
		_begin()
		_tube(path, radii, 9)
		# La branche montante, qui fait la charnière.
		_tube([path[1], path[0] + up * r0 * 0.24 - dir * r0 * 0.05], [r0 * 0.11, r0 * 0.055], 8)
		jaws.append(_add(i, hinge, Basis(), _start[i] + _span[i] * 0.65, _span[i] * 0.45, "jaw"))


# --- Maillage ---


func _begin() -> void:
	_verts = PackedVector3Array()
	_norms = PackedVector3Array()
	_uvs = PackedVector2Array()
	_index = PackedInt32Array()


func _add(
	bone: int, origin: Vector3, basis: Basis, start: float, dur: float, kind: String
) -> Piece:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _verts
	arrays[Mesh.ARRAY_NORMAL] = _norms
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_INDEX] = _index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var piece := Piece.new()
	piece.mesh = mesh
	piece.bone = bone
	if not _hide.is_empty():
		piece.points = _verts
		piece.arrays = arrays
	piece.key = "%s:%s" % [_names[bone], kind]
	piece.start = start
	piece.dur = maxf(dur, 0.01)
	var inverse := _plan.bones[bone].rest.affine_inverse()
	piece.basis = inverse.basis * basis
	piece.origin = inverse * origin
	pieces.append(piece)
	return piece


func _ball(at: Vector3, radius: float) -> void:
	var path: Array[Vector3] = []
	var radii: Array[float] = []
	for k in 6:
		var a := PI * k / 5.0
		path.append(at - Vector3(0, cos(a) * radius, 0))
		radii.append(maxf(sin(a), 0.04) * radius)
	_tube(path, radii, 10)


## Tube à section elliptique le long d'un chemin, bouts fermés. `flat` écrase la section sur la
## direction `up` (ou le second axe du repère).
func _tube(
	path: Array[Vector3], radii: Array[float], sides: int, flat := 1.0, up := Vector3.ZERO
) -> void:
	var count := path.size()
	var first := _verts.size()
	var normal := up
	for k in count:
		var tangent := path[mini(k + 1, count - 1)] - path[maxi(k - 1, 0)]
		tangent = tangent.normalized() if tangent.length() > 0.00001 else Vector3.UP
		if normal == Vector3.ZERO or absf(normal.dot(tangent)) > 0.98:
			normal = Vector3.FORWARD if absf(tangent.z) < 0.9 else Vector3.RIGHT
		normal = (normal - tangent * normal.dot(tangent)).normalized()
		var across := tangent.cross(normal)
		# La pente du rayon penche la normale.
		var step: float = maxf(
			path[mini(k + 1, count - 1)].distance_to(path[maxi(k - 1, 0)]), 0.0001
		)
		var slope := (radii[mini(k + 1, count - 1)] - radii[maxi(k - 1, 0)]) / step
		for j in sides + 1:
			var a := TAU * j / sides
			var out := normal * cos(a) * flat + across * sin(a)
			var face := (normal * cos(a) / flat + across * sin(a)).normalized()
			_verts.append(path[k] + out * radii[k])
			_norms.append((face - tangent * slope).normalized())
			_uvs.append(Vector2(float(j) / sides, float(k) / (count - 1)))
	for k in count - 1:
		for j in sides:
			var a := first + k * (sides + 1) + j
			var b := a + sides + 1
			_index.append_array([a, b, a + 1, a + 1, b, b + 1])
	# Bouchons.
	for end: int in [0, count - 1]:
		var next := 1 if end == 0 else count - 2
		var way := (path[end] - path[next]).normalized()
		var hub := _verts.size()
		_verts.append(path[end] + way * radii[end] * 0.5)
		_norms.append(way)
		_uvs.append(Vector2(0.0, 0.0 if end == 0 else 1.0))
		var ring := first + end * (sides + 1)
		for j in sides:
			_index.append_array([hub, ring + j, ring + j + 1])
