extends Node
## La plaie d'une carcasse entamée (spec 054) : de la liste de bouchées de la règle à ce que lisent la peau et le duvet
## (`shaders/bite.gdshaderinc`). N'existe que sur une carcasse qu'on a mordue ou qu'on mord : une bête vivante n'en a
## pas. Tout est en mètres ; les creux sont au repos, l'étirement et les rotations dans le repère du squelette.
##
## Un nœud sous la peau, et non un objet tenu par `creature.gd` : `world/rebase.gd` ne le parcourt pas, rien n'y est une
## place du monde.
##
## Emploi : `docs/systemes/creatures-mort.md`, « La plaie ».

const WoundBones := preload("res://creature/scripts/wound_bones.gd")
const FLAP := preload("res://creature/shaders/flap.gdshader")
const Flap := preload("res://creature/scripts/flap.gd")

## Cases de la liste, et os du shader de peau.
const MOST := 24
const BONES := 80
## Secondes qu'un creux met à rejoindre sa nouvelle forme, et la peau à se rabattre de toute sa maigreur.
const GLIDE := 0.5
const SHRINK := 1.5
## Pas le long d'une lanière, pour chercher où la peau cesse de la porter (m).
const CARRY_STEP := 0.02
## De la peau au point du sol où tombe ce que lâche le mangeur (m).
const FOOT := 0.10
## Étirement de la peau, au plus, en rayons moyens d'empreinte (règle 19), et rayon de la cloche, en plus grandes moitiés.
const STRETCH := 1.0
## Ce que la gueule pince : une ligne en travers, de cette part de sa demi-largeur de chaque côté.
const PINCH := 0.7
const BELL := 2.2

## Ce que l'image montre de la maigreur de la règle, de 0 à 1. À 0, une carcasse très mangée garde l'aspect « entamée, os
## visibles » : c'est la borne du lot F1. Le lot F2 (ventre affaissé, peau tendue entre les os) le remonte ; 0,5 est le
## plus que les os supportent, au-delà la peau passe dessous [planche 3, 1/01/2027].
const LEAN_SHOWN := 0.0

## Jusqu'où le poil est souillé, en plus petites demi-mesures de la plus grande bouche, et en mètres au plus ; moitié plus
## loin vers le sol.
const STAIN := 1.3
const STAIN_MOST := 0.10

## Arrivé à l'os, le creux descend un peu plus à l'image, pour que l'os en sorte à moitié : part du creux, et mètres au plus.
const PROUD := 0.40
const PROUD_MOST := 0.034

## Les côtes peintes au fond d'un creux du tronc (`bite_pixel.gdshaderinc`). Leur dessus, en part du creux montré ; ce qu'il
## faut de place pour en voir plusieurs, en écarts : une seule se lit comme une brindille, alors aucune. Leur penchant est
## celui de `bite.gdshaderinc`. D'où à où elles vont, en angle au-dessus du flanc.
const RIB_TOP := 0.55
const RIBS_LEAST := 2.5
const RIB_SLANT := 0.35
const RIB_ENDS := Vector2(-0.85, 1.20)

## Part du rayon de la chair qui resterait si tout partait [P, planche 3].
const KEEP_TRUNK := 0.88
const KEEP_LOIN := 0.78
const KEEP_NECK := 0.62
const KEEP_TAIL := 0.60
## La tête ne maigrit pas : ses yeux sortiraient de leurs orbites.
const KEEP_HEAD := 1.0
const KEEP_HIP := 0.78
const KEEP_LIMB := 0.56
const KEEP_FOOT := 0.88
const KEEP_REST := 0.95

## La carcasse vidée (lot F2) : maigreur où la peau commence à partir, où elle est toute partie, et part du rayon qui reste
## alors [P]. Le ventre d'abord (la cage s'ouvre par là et monte), puis les cuisses, la hanche ; cou et bas de pattes gardent leur peau.
const OPEN_LOIN := Vector3(0.42, 0.72, 0.50)
const OPEN_CAGE := Vector3(0.20, 0.90, 0.88)
const OPEN_LIMB := Vector3(0.58, 0.88, 0.24)
const OPEN_HIP := Vector3(0.70, 0.96, 0.50)

const ROWS: Array[StringName] = [
	&"bite_at", &"bite_out", &"bite_ahead", &"bite_wide", &"bite_grain", &"bite_sag", &"bite_rib", &"bite_rib_at"
]


## Un creux, sur la peau au repos. Jamais modifié une fois fait : un fil peut le lire.
class Hole:
	var at := Vector3.ZERO
	var away := Vector3.UP
	var ahead := Vector3.FORWARD
	## Demi-largeur et demi-longueur de l'empreinte, lanière au-delà, creux ; 0 : une marque de dents.
	var wide := 0.05
	var long := 0.05
	var tear := 0.0
	var deep := 0.0
	## Chute de la peau sous le plan : en travers, en long, croisée.
	var sag := Vector3.ZERO
	var fibre := Vector3.FORWARD
	var edge := 0.02
	var mouth := 4
	var layer := 1
	## De la peau à l'axe du corps, sous le centre : le fond ne ressort jamais de l'autre côté.
	var thick := 10.0
	## Les côtes qu'il découvre : `bite_rib` et `bite_rib_at` du shader. Nul : aucune.
	var rib := Vector4.ZERO
	var rib_at := Vector4.ZERO

	## Le creux sous le point `p` de la peau au repos, 0 hors de la plaie. `bite_shape` du shader, sans le bruit.
	func depth(p: Vector3) -> float:
		var off := p - at
		var q := Vector2(off.dot(away.cross(ahead)), off.dot(ahead))
		return hollow(q)

	## De combien `p` est sous la peau saine, à cet endroit.
	func under(p: Vector3) -> float:
		var off := p - at
		var x := off.dot(away.cross(ahead))
		var y := off.dot(ahead)
		return -off.dot(away) - sag.x * x * x - sag.y * y * y - sag.z * x * y

	## `q` : en travers, puis vers l'avant de la gueule. À garder d'accord avec le shader et avec `volume.py`.
	func hollow(q: Vector2) -> float:
		if deep <= 0.0:
			return 0.0
		var u := clampf(q.y / long, -1.0, 1.0)
		var torn := clampf((-long - q.y) / tear, 0.0, 1.0) if tear > 0.0 else 0.0
		var pulled := clampf(tear / (0.5 * long), 0.0, 1.0)
		var half := wide
		var fall := 1.0
		match mouth:
			0:
				half = wide * sqrt(maxf(1.0 - pow((u + 1.0) * 0.5, 2.4), 0.0))
			1:
				half = wide * (1.0 - 0.14 * (u + 1.0)) * sqrt(maxf(1.0 - pow(maxf(u, 0.0), 6.0), 0.0))
			2:
				half = wide * (1.0 - 0.06 * (u + 1.0))
				fall = 0.62
			3:
				half = wide * (1.0 - u) * 0.5
				fall = 0.55 + 0.45 * smoothstep(-1.0, 0.5, u)
			_:
				half = wide * sqrt(maxf(1.0 - (u * u if u > 0.0 or tear <= 0.0 else 0.0), 0.0))
		half *= lerpf(1.0, 0.42, pow(torn, 1.5)) * sqrt(maxf(1.0 - pow(torn, 7.0), 0.0))
		if mouth > 0 and mouth < 4:
			var heel := clampf((-u - 0.25) / 0.75, 0.0, 1.0)
			half *= lerpf(sqrt(maxf(1.0 - heel * heel * heel, 0.0)), 1.0, pulled)
		var tip := long - q.y
		var rear := tear + long + q.y
		if mouth == 0:
			rear -= (1.0 - pulled) * 0.45 * long * maxf(1.0 - q.x * q.x / (wide * wide), 0.0)
		if absf(q.x) >= half or tip <= 0.0 or rear <= 0.0:
			return 0.0
		var across := absf(q.x) / half
		var down := deep * fall * pow(1.0 - across * across, 0.42 if layer == 2 else 0.55)
		down *= sqrt(clampf(tip / (0.38 * long), 0.0, 1.0))
		var own := sqrt(clampf((long + q.y) / (0.75 * long), 0.0, 1.0))
		if tear > 0.0:
			var run := clampf((0.1 * long - q.y) / (1.1 * long + tear), 0.0, 1.0)
			own = maxf(own, lerpf(1.0, 0.10, pow(run, 0.8)) * sqrt(clampf(rear / (0.15 * tear), 0.0, 1.0)))
		return down * own


var holes: Array[Hole] = []
## `LEAN_SHOWN`, sauf au banc.
var lean_shown := LEAN_SHOWN

var _skin: Node
var _plan: RefCounted
var _skeleton: Skeleton3D
var _wearers: Array[ShaderMaterial] = []
var _bones: WoundBones
var _seed := 0.0
## Ce que le shader lit, et où il va.
var _mesh := {}
## Lanières déjà mesurées sur la peau, et combien la règle avait données trop longues.
var _carried := {}
var trimmed := 0
var _shown := {}
var _wanted := {}
var _count := 0
var _lean := PackedFloat32Array()
var _lean_to := PackedFloat32Array()
var _keep := PackedFloat32Array()
var _ways := PackedVector3Array()
var _ribs := PackedFloat32Array()
## Par os : l'une des bornes `OPEN_*`, et le chemin le long du tronc à son début. Une côte tous les `_cage.x`.
var _opens := PackedVector3Array()
var _runs := PackedFloat32Array()
var _cage := Vector3(0.04, 0.0, 0.0)
var _spent := 0.0
var _spent_to := 0.0
## Secondes de glissement qui restent.
var _gliding := 0.0
var _tugged := false


## `skin` : la peau portée (`living_skin.gd`). `mesh` : `feet_mesh` de `creature.gd`, la peau avant `web_from`.
## `number` : celui de la carcasse ; le bord déchiré en dépend, et de la case, jamais du moment. `body` : le
## `CreatureBody`, dont le pont dit quels os portent des côtes.
func setup(
	skin: Node, plan: RefCounted, skeleton: Skeleton3D, mesh: Dictionary, number: int, body: RefCounted
) -> void:
	_skin = skin
	skin.add_child(self)
	_plan = plan
	_skeleton = skeleton
	_mesh = mesh
	_seed = float(posmod(number, 17)) * 1.3
	for key in ROWS:
		_shown[key] = _blank()
		_wanted[key] = _blank()
	_lean.resize(BONES)
	_lean_to.resize(BONES)
	var ribbed: PackedInt32Array = ClassDB.class_call_static("BodyCarcass", "ribbed", body)
	_read_plan(ribbed)
	_wearers = skin.open_wounds()
	_bones = WoundBones.new()
	_bones.setup(plan, skeleton, mesh, skin.sockets(), skin.mouth_shape(), ribbed)
	_write_lean_frame()
	_write()


## La liste entière de la règle, dans l'ordre de ses cases. Un creux : `at`, `away`, `ahead`, `wide`, `long` (demi-
## mesures), `tear`, `deep`, `sag`, `fibre`, `edge`, `mouth`, `layer`, `thick`. `lean_pm` : par os ; `left_pm` : ce qui reste.
## `at_once` : une carcasse retrouvée, déjà maigre ; sinon la peau se rabat sous nos yeux.
func mark(
	list: Array[Dictionary], lean_pm: PackedInt32Array, left_pm := 1000, at_once := false
) -> void:
	var fresh: Array[Hole] = []
	for i in mini(list.size(), MOST):
		fresh.append(_hole(list[i]))
	var moved := false
	for i in fresh.size():
		var hole := fresh[i]
		var row := _rows(hole, _seed + i * 3.7)
		# Une case qui ne fait que grandir glisse ; une bouchée neuve paraît d'un coup, sous la gueule.
		var grown := i < holes.size() and _same(holes[i], hole)
		for key in ROWS:
			_put(_wanted, key, i, row[key])
			# Les côtes ne glissent pas : leur écart, parti de zéro, en ferait défiler des dizaines.
			if not grown or key == &"bite_rib" or key == &"bite_rib_at":
				_put(_shown, key, i, row[key])
		moved = moved or grown
	holes = fresh
	_count = holes.size()
	if moved:
		_gliding = GLIDE
	for i in mini(lean_pm.size(), BONES):
		_lean_to[i] = clampf(lean_pm[i] / 1000.0, 0.0, 1.0)
	_spent_to = 1.0 - clampf(left_pm / 1000.0, 0.0, 1.0)
	if at_once:
		_lean = _lean_to.duplicate()
		_spent = _spent_to
		_write_lean()
	_write()
	var opened := PackedFloat32Array()
	opened.resize(BONES)
	for i in BONES:
		opened[i] = _opened(i, _lean_to[i] * lean_shown)
	_bones.bare(holes, opened)
	_skin.prune(self)
	set_process(true)


## Les rotations du repos à la pose, une par creux ; à rappeler quand le corps bouge.
func carry(turns: Array[Quaternion]) -> void:
	var packed := _blank()
	for i in mini(turns.size(), MOST):
		packed[i] = Vector4(turns[i].x, turns[i].y, turns[i].z, turns[i].w)
	_say(&"bite_turn", packed)
	_write_lean_frame()


## Une prise tire la peau sans l'avoir ouverte. `at` : son centre au repos ; `on` : le même, posé ; `by` : où il est
## tiré, posé ; `wide`, `long` : les demi-mesures de l'empreinte ; `across` : le travers de la gueule au repos (`away` x
## `ahead`), `turn` : du repos à la pose. `by` nul : la peau est revenue.
func tug(at: Vector3, on: Vector3, by: Vector3, wide: float, long: float, across := Vector3.ZERO, turn := Quaternion.IDENTITY) -> void:
	var held := by.length_squared() > 1e-8
	if not held and not _tugged:
		return
	_tugged = held
	var ball := maxf(wide, long) * BELL if held else 0.0
	_say(&"tug_at", Vector4(at.x, at.y, at.z, ball))
	_say(&"tug_on", on)
	var line := across * wide * PINCH
	_say(&"tug_line", line)
	_say(&"tug_line_on", turn * line)
	_say(&"tug_rest", turn.inverse() * by)
	_say(&"tug_by", by.limit_length((wide + long) * 0.5 * STRETCH))


## Tourne tant que quelque chose change, puis s'arrête.
func _process(delta: float) -> void:
	_bones.poll()
	var busy := false
	if _gliding > 0.0:
		var part := minf(delta / _gliding, 1.0)
		_gliding = maxf(_gliding - delta, 0.0)
		for key in ROWS:
			var from: PackedVector4Array = _shown[key]
			var to: PackedVector4Array = _wanted[key]
			for i in _count:
				from[i] = from[i].lerp(to[i], part)
			_shown[key] = from
		busy = true
	var step := delta / SHRINK
	var thinner := false
	for i in BONES:
		if _lean[i] != _lean_to[i]:
			_lean[i] = move_toward(_lean[i], _lean_to[i], step)
			thinner = true
	if _spent != _spent_to:
		_spent = move_toward(_spent, _spent_to, step)
		thinner = true
	if thinner:
		_write_lean()
	if busy:
		_write()
	if not busy and not thinner and not _bones.is_busy():
		set_process(false)


## Jusqu'où la peau porte une lanière de `tear` mètres, tirée à l'opposé de `ahead` : elle s'arrête où la peau se dérobe, se
## retourne, ou remonte sur un autre membre. La règle compte sa lanière sur une table grossière ; une sur vingt dépasse.
static func carried(points: PackedVector3Array, normals: PackedVector3Array, own: int, at: Vector3, away: Vector3, ahead: Vector3, long: float, tear: float) -> float:
	var across := away.cross(ahead)
	var middle := at - ahead * (long + tear) * 0.5
	var reach := (long + tear) * 0.5 + 0.12
	# À plat, puis en hauteur ; en travers, puis en long.
	var near_by := PackedVector3Array()
	var facing := PackedFloat32Array()
	for i in own:
		if points[i].distance_squared_to(middle) < reach * reach:
			var face := normals[i].dot(away)
			if face > 0.0:
				var off := points[i] - at
				near_by.append(Vector3(off.dot(across), off.dot(ahead), off.dot(away)))
				facing.append(face)
	var trail := PackedFloat32Array()
	var last := 0.0
	var y := 0.0
	while y < long + tear:
		y += CARRY_STEP
		var near := INF
		var high := 0.0
		var face := 1.0
		for i in near_by.size():
			var spot := near_by[i]
			var miss := spot.x * spot.x + (spot.y + y) * (spot.y + y)
			if miss < near and absf(spot.z - last) < 0.10:
				near = miss
				high = spot.z
				face = facing[i]
		trail.append(high)
		# La pente sur les douze derniers centimètres : au-delà de sept dixièmes, on grimpe sur l'épaule ou la cuisse.
		var climb := (high - trail[maxi(trail.size() - 7, 0)]) / 0.12
		if y > long and (near > 0.0025 or face < 0.5 or climb > 0.72):
			return maxf(y - long - 0.03, 0.0)
		last = high
	return tear


## Le creux en ce point de la peau au repos ; 0 : elle est entière.
func depth_at(p: Vector3) -> float:
	var most := 0.0
	for hole in holes:
		var reach := hole.long + hole.tear + hole.wide
		if hole.deep > 0.0 and p.distance_squared_to(hole.at) < reach * reach:
			if absf(hole.under(p)) < minf(hole.long, hole.wide) * 0.6 + 0.02:
				most = maxf(most, hole.depth(p))
	return most


## Le morceau qu'arrache cette bouchée (un creux de la règle), prêt à pendre de la gueule : il pend de son origine vers -Y.
## Plus long que large, avec le motif et le poil de la peau d'où il vient. À la prise, pas à la rupture : il se calcule.
func morsel(bite: Dictionary) -> MeshInstance3D:
	var wide: float = bite["wide"]
	var span := Vector2(wide * 0.95, maxf(maxf(bite["tear"], bite["long"]) * 1.25, wide * 2.6))
	var hide := Flap.Hide.new()
	hide.read(_mesh, bite)
	var made := MeshInstance3D.new()
	made.mesh = Flap.strip(span, roundi(_seed * 10.0) + holes.size() * 31, hide)
	var paint := ShaderMaterial.new()
	paint.shader = FLAP
	paint.set_shader_parameter("span", span)
	# Le pigment de cette bête, tel que son duvet et sa peau le portent.
	for uniform: Dictionary in FLAP.get_shader_uniform_list():
		var key: String = uniform["name"]
		if key == "span" or _wearers.is_empty():
			continue
		var worn: Variant = _wearers[0].get_shader_parameter(key)
		if worn != null:
			paint.set_shader_parameter(key, worn)
	made.material_override = paint
	return made


## Le point du sol, au pied de la carcasse, où tombe ce que lâche un mangeur placé du côté `toward` : on part de la plaie
## `on` et l'on s'écarte jusqu'à sortir de dessous le corps. Places du monde ; la hauteur rendue est celle de `on`, au
## monde de la poser sur son sol.
func foot(on: Vector3, toward: Vector3) -> Vector3:
	var way := Vector3(toward.x - on.x, 0.0, toward.z - on.z).normalized()
	var spot := on
	for k in 60:
		var clear := true
		for i in _plan.bones.size():
			var bone: RefCounted = _plan.bones[i]
			var pose: Transform3D = _skeleton.global_transform * _skeleton.get_bone_global_pose(i)
			var head := pose.origin
			var tail: Vector3 = pose * (bone.rest.affine_inverse() * bone.tail)
			var flat := Vector3(spot.x, head.y, spot.z)
			var near := Geometry3D.get_closest_point_to_segment(flat, Vector3(head.x, head.y, head.z), Vector3(tail.x, head.y, tail.z))
			if near.distance_to(flat) < maxf(bone.radius_head, bone.radius_tail) + FOOT:
				clear = false
				break
		if clear:
			break
		spot += way * 0.04
	return spot


## Derrière le rideau du chargement (`world/herd_warmth.gd`, règle 24) : ce corps porte les variantes entamées, un os et
## un lambeau, pour que la carte graphique les ait déjà vus à la première prise. Il ne sert à rien d'autre ensuite.
static func rehearse(skin: Node3D) -> void:
	for material: ShaderMaterial in skin.open_wounds():
		material.set_shader_parameter("bite_count", 0)
	# Aux mêmes formats que les vrais.
	for shader: Shader in [WoundBones.SHADER, FLAP]:
		var mesh := ArrayMesh.new()
		if shader == FLAP:
			mesh = Flap.strip(Vector2(0.1, 0.3), 1)
		else:
			var arrays := BoxMesh.new().get_mesh_arrays()
			arrays[Mesh.ARRAY_TANGENT] = null
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var speck := MeshInstance3D.new()
		speck.mesh = mesh
		speck.scale = Vector3.ONE * 0.05
		var paint := ShaderMaterial.new()
		paint.shader = shader
		speck.material_override = paint
		skin.add_child(speck)


## Rend la peau entière : une prise qui n'a rien laissé. Les organes partis, eux, ne reviennent pas.
func close() -> void:
	_bones.close()
	_skin.close_wounds()
	_wearers.clear()
	queue_free()


func _hole(from: Dictionary) -> Hole:
	var made := Hole.new()
	made.at = from["at"]
	made.away = from["away"]
	made.ahead = from["ahead"]
	made.wide = maxf(from["wide"], 0.002)
	made.long = maxf(from["long"], 0.002)
	made.tear = _tear(from)
	made.sag = from["sag"]
	made.fibre = from["fibre"]
	made.edge = from["edge"]
	made.mouth = from["mouth"]
	made.layer = from["layer"]
	made.thick = from.get("thick", 10.0)
	made.deep = from["deep"]
	if made.layer == 2:
		made.deep += minf(made.deep * PROUD, PROUD_MOST)
		_lay_ribs(made)
	return made


## Les côtes sous ce creux, s'il mord le tronc là où il en porte, et assez large pour en montrer plusieurs. Comptées d'un bout
## à l'autre de la cage : deux creux voisins montrent les mêmes.
func _lay_ribs(hole: Hole) -> void:
	for i: int in _plan.trunk:
		if i >= BONES or _ribs[i] <= 0.0:
			continue
		var bone: RefCounted = _plan.bones[i]
		var head: Vector3 = bone.head
		var way: Vector3 = bone.direction()
		if absf(way.dot(hole.fibre)) < 0.95:
			continue
		var along := (hole.at - head).dot(way)
		var span: float = bone.length()
		if along < -0.1 * span or along > 1.1 * span:
			continue
		var off := hole.at - head - way * along
		var far := off.length()
		# Un creux de la cuisse ou de l'épaule est à une autre distance de son os.
		if far < 0.01 or (hole.thick < 9.0 and absf(far - hole.thick) > far * 0.15):
			continue
		var flat := way - hole.away * way.dot(hole.away)
		if flat.length() < 0.5:
			continue
		flat = flat.normalized()
		var across := hole.away.cross(hole.ahead)
		var seen := 2.0 * hole.wide * absf(flat.dot(across)) + (2.0 * hole.long + 0.5 * hole.tear) * absf(flat.dot(hole.ahead))
		if seen * 0.8 < RIBS_LEAST * _cage.x:
			continue
		var angle := asin(clampf(off.y / far, -1.0, 1.0))
		hole.rib = _with(flat, _cage.x)
		hole.rib_at = Vector4(
			_runs[i] + along - RIB_SLANT * angle * far,
			hole.deep * RIB_TOP,
			(RIB_ENDS.x - angle) * far,
			(RIB_ENDS.y - angle) * far
		)
		return


## La lanière de la règle, arrêtée à la dernière peau qui la porte. Cherchée une fois par lanière.
func _tear(from: Dictionary) -> float:
	var asked: float = from["tear"]
	if asked <= 0.0 or not _mesh.has("normals"):
		return asked
	var key := [from["at"], from["ahead"], asked]
	if not _carried.has(key):
		var points: PackedVector3Array = _mesh["vertices"]
		var normals: PackedVector3Array = _mesh["normals"]
		_carried[key] = carried(points, normals, mini(normals.size(), _mesh.get("web_from", points.size())), from["at"], from["away"], from["ahead"], from["long"], asked)
		if _carried[key] < asked - CARRY_STEP:
			trimmed += 1
	return _carried[key]


## Le même creux, plus grand ? Une marque qui s'ouvre ou une case rendue à une autre bouchée : non.
func _same(was: Hole, now: Hole) -> bool:
	return (
		was.mouth == now.mouth
		and was.deep > 0.0
		and now.deep > 0.0
		and was.at.distance_to(now.at) < maxf(was.long, was.wide)
	)


func _rows(hole: Hole, grain: float) -> Dictionary:
	return {
		&"bite_at": _with(hole.at, hole.deep),
		&"bite_out": _with(hole.away, grain),
		&"bite_ahead": _with(hole.ahead, hole.long),
		&"bite_wide": Vector4(hole.wide, hole.layer, hole.tear, hole.mouth),
		&"bite_grain": _with(hole.fibre, hole.edge),
		&"bite_sag": _with(hole.sag, hole.thick),
		&"bite_rib": hole.rib,
		&"bite_rib_at": hole.rib_at,
	}


func _put(rows: Dictionary, key: StringName, i: int, value: Vector4) -> void:
	var held: PackedVector4Array = rows[key]
	held[i] = value
	rows[key] = held


func _with(v: Vector3, w: float) -> Vector4:
	return Vector4(v.x, v.y, v.z, w)


func _blank() -> PackedVector4Array:
	var out := PackedVector4Array()
	out.resize(MOST)
	return out


func _say(key: StringName, value: Variant) -> void:
	for material in _wearers:
		material.set_shader_parameter(key, value)


func _write() -> void:
	for key in ROWS:
		_say(key, (_shown[key] as PackedVector4Array).duplicate())
	_say(&"bite_count", _count)
	var mouth := 0.0
	for hole in holes:
		mouth = maxf(mouth, minf(hole.long, hole.wide))
	_say(&"bite_stain", clampf(mouth * STAIN, 0.008, STAIN_MOST))
	_say(&"bite_hull", _hull())


## La boule qui tient toutes les bouchées, leur lanière et leur auréole.
func _hull() -> Vector4:
	if holes.is_empty():
		return Vector4.ZERO
	var box := AABB(holes[0].at, Vector3.ZERO)
	var reach := 0.0
	for hole in holes:
		box = box.expand(hole.at).expand(hole.at - hole.ahead * hole.tear)
		reach = maxf(reach, hole.long + hole.wide * 1.6 + STAIN_MOST * 2.2)
	return _with(box.get_center(), box.size.length() * 0.5 + reach)


## Ce que le corps donne une fois pour toutes : part du rayon qui reste, et côtes le long de chaque os du tronc ;
## −1 : des lombes.
func _read_plan(ribbed: PackedInt32Array) -> void:
	_keep.resize(BONES)
	_keep.fill(KEEP_REST)
	_ribs.resize(BONES)
	_ways.resize(BONES)
	for i: int in _plan.trunk:
		_set_keep(i, KEEP_TRUNK)
		if i < BONES:
			_ribs[i] = 2 * WoundBones.BoneView.vertebrae_in(_plan.bones[i]) if ribbed.has(i) else -1
	if not _plan.trunk.is_empty():
		_set_keep(_plan.trunk[0], KEEP_LOIN)
	_read_openings()
	for i: int in _plan.neck:
		_set_keep(i, KEEP_NECK)
	for i: int in _plan.tail:
		_set_keep(i, KEEP_TAIL)
	_set_keep(_plan.head, KEEP_HEAD)
	for leg: RefCounted in _plan.legs:
		_set_keep(leg.root, KEEP_HIP)
		_set_keep(leg.upper, KEEP_LIMB)
		_set_keep(leg.lower, KEEP_LIMB)
		_set_keep(leg.metapod, KEEP_FOOT)


func _read_openings() -> void:
	_opens.resize(BONES)
	_opens.fill(Vector3(2.0, 3.0, 1.0)) # jamais
	_runs.resize(BONES)
	var run := 0.0
	var count := 0.0
	var long := 0.0
	for i: int in _plan.trunk:
		if i >= BONES:
			continue
		_runs[i] = run
		run += _plan.bones[i].length()
		_opens[i] = OPEN_LOIN
		if _ribs[i] > 0.0:
			_opens[i] = OPEN_CAGE
			if count == 0.0:
				_cage.y = _runs[i]
			_cage.z = run
			count += _ribs[i]
			long += _plan.bones[i].length()
	if count > 0.0:
		_cage.x = long / count
	for leg: RefCounted in _plan.legs:
		for pair: Array in [[leg.root, OPEN_HIP], [leg.upper, OPEN_LIMB]]:
			if pair[0] >= 0 and pair[0] < BONES:
				_opens[pair[0]] = pair[1]


func _opened(bone: int, lean: float) -> float:
	return smoothstep(_opens[bone].x, _opens[bone].y, lean)


func _set_keep(bone: int, share: float) -> void:
	if bone >= 0 and bone < BONES:
		_keep[bone] = share


## Le sens de chaque os, posé, puis tout ce qui dépend de la maigreur.
func _write_lean_frame() -> void:
	for i in mini(_plan.bones.size(), BONES):
		var bone: RefCounted = _plan.bones[i]
		var rest: Transform3D = bone.rest
		var posed: Basis = _skeleton.get_bone_global_pose(i).basis * rest.basis.inverse()
		_ways[i] = (posed * bone.direction()).normalized()
	_write_lean()


func _write_lean() -> void:
	var head := PackedVector4Array()
	var tail := PackedVector4Array()
	var way := PackedVector4Array()
	var opened := PackedVector4Array()
	var most := 0.0
	for i in BONES:
		if i >= _plan.bones.size():
			head.append(Vector4.ZERO)
			tail.append(Vector4(0, 0, 0, 1))
			way.append(Vector4.ZERO)
			opened.append(Vector4.ZERO)
			continue
		var bone: RefCounted = _plan.bones[i]
		var lean := _lean[i] * lean_shown
		var open := _opened(i, lean)
		most = maxf(most, open)
		head.append(_with(bone.head, lean))
		tail.append(_with(bone.tail, lerpf(_keep[i], _opens[i].z, open)))
		opened.append(Vector4(open, _runs[i], bone.length(), 0.0))
		way.append(_with(_ways[i], _ribs[i]))
	_say(&"lean_head", head)
	_say(&"lean_tail", tail)
	_say(&"lean_way", way)
	_say(&"lean_open", opened)
	_say(&"cage_span", _cage)
	_say(&"open_most", most)
	_say(&"bite_spent", _spent)
