extends RefCounted
## Lecture d'un corps calculé en Rust (`CreatureBody`, une recette de `creature_core`) : colonne,
## cou, tête, queue, pattes, bras. Rien n'est nommé dans la recette, tout est déduit de la
## géométrie. Les os portent les mêmes numéros que ceux du maillage de `creature_mesh`.
##
## Repère : +Z vers l'avant, +Y vers le haut, +X vers la gauche. L'axe Y de chaque os le suit.

enum Kind { AXIS, LIMB }


class Bone:
	var parent := -1
	var kind := Kind.AXIS
	## Bassin ou omoplate, soudé à la colonne.
	var fused := false
	## S'écarte de la bouche pour mordre (rayon d'étoile), au contraire d'une mandibule ou d'une joue.
	var petal := true
	## 0 sur l'axe, 1 à gauche (+X), -1 pour la copie reflétée.
	var side := 0
	var head := Vector3.ZERO
	var tail := Vector3.ZERO
	var radius_head := 0.1
	var radius_tail := 0.1
	## 0 rien, 1 membrane, 2 plumage, 3 palmure, 4 nageoire.
	var veil := 0
	var rest := Transform3D.IDENTITY

	func length() -> float:
		return head.distance_to(tail)

	func direction() -> Vector3:
		return (tail - head).normalized()


class Leg:
	var bones := PackedInt32Array()
	## Os de l'axe qui porte la patte, puis bassin ou omoplate (-1 s'il n'y en a pas).
	var trunk := -1
	var root := -1
	var upper := -1
	var lower := -1
	## -1 quand la patte n'a pas de métapode (patte étalée d'arthropode).
	var metapod := -1
	var paw := -1
	var side := 1
	var girdle := 0
	## Point d'appui au repos : l'articulation des doigts.
	var contact := Vector3.ZERO
	var pole := Vector3.ZERO
	var reach := 1.0
	## Portée utile : os longs presque tendus, métapode encore incliné.
	var safe_reach := 1.0
	## Ce que l'épaule ou la hanche s'écarte de sa place de recette quand le tronc la recouvre.
	var widen := 0.0
	## De la hanche à l'articulation des doigts quand la patte pousse : os longs presque tendus,
	## canon redressé, jarret encore un peu ouvert.
	var stretch := 1.0


class Wing:
	## Bras, puis rayons du bord d'attaque vers le flanc, chacun de la racine au bout.
	var spar := PackedInt32Array()
	var rays: Array[PackedInt32Array] = []
	var trunk := 0
	var side := 1
	## Rang d'avant en arrière : les paires battent en décalé.
	var pair := 0


class Girdle:
	## Os de l'axe qui porte la paire, et point d'attache au repos.
	var bone := 0
	var point := Vector3.ZERO
	## Hauteur debout : celle de la recette, abaissée si les pattes seraient tendues.
	var stand := 1.0
	var legs := PackedInt32Array()


var title := ""
var bones: Array[Bone] = []
var trunk := PackedInt32Array()
var neck := PackedInt32Array()
var head := -1
## Où finirait l'os de tête si sa chair finissait avec lui : le bout de cet os, ou plus loin sur un long
## museau. Lu sur la chair par le pont ; son rayon est `radius_tail` de la tête.
var muzzle := Vector3.ZERO
## Le corps porte un vrai crâne.
var skull := false
## Os porté et dressé qui réunit tous les yeux (le mât) : c'est lui qui regarde. -1 : la tête.
var mast := -1
var tail := PackedInt32Array()
var legs: Array[Leg] = []
var arms: Array[PackedInt32Array] = []
var wings: Array[Wing] = []
var girdles: Array[Girdle] = []
## Pattes articulées : elles partent en éventail, l'écart des hanches ne dit rien de celui des pieds,
## et le corps ne galope pas.
var shelled := false
## Os portés, parents d'abord : ni colonne, ni membre animé, ni aile (mât, pédoncule, rayon
## d'étoile, croissant). Tout os que rien d'autre ne pose est ici : aucun ne reste sans pose.
var carried := PackedInt32Array()
## Ceux que porte une aile, posés après elle.
var wing_carried := PackedInt32Array()
## Milieu des ceintures au repos : c'est lui que suit la position donnée par la simulation.
var center := Vector3.ZERO
var hip_height := 1.0
## Un membre dont le bout descend jusque-là porte (`_read_reach`).
var _reach := 0.0


static func read(body: CreatureBody) -> RefCounted:
	var plan := new()
	var data := body.bones()
	plan._read_bones(data)
	plan._read_axis()
	# Absent d'un pont plus ancien : le bout de l'os.
	plan.muzzle = data.get("muzzle", plan.bones[plan.head].tail)
	plan.skull = data.get("skull", false)
	plan._read_limbs()
	plan._read_carried()
	return plan


func _read_bones(data: Dictionary) -> void:
	# Absentes d'un pont plus ancien : couronne, pente, prise et galop d'avant.
	shelled = data.get("shelled", false)
	var petals: PackedByteArray = data.get("petal", PackedByteArray())
	for i in data.parent.size():
		var bone := Bone.new()
		bone.parent = data.parent[i]
		bone.kind = Kind.LIMB if data.limb[i] else Kind.AXIS
		bone.fused = data.fused[i] != 0
		bone.petal = petals.is_empty() or petals[i] != 0
		bone.side = data.side[i]
		bone.head = data.head[i]
		bone.tail = data.tail[i]
		bone.radius_head = data.radius_head[i]
		bone.radius_tail = data.radius_tail[i]
		bone.veil = data.veil[i]
		bone.rest = Transform3D(Basis(Quaternion(Vector3.UP, bone.direction())), bone.head)
		bones.append(bone)


func _read_axis() -> void:
	# La tête est le bout d'axe le plus en avant, la queue le plus en arrière.
	var front := 0
	var rear := 0
	for i in bones.size():
		if bones[i].kind == Kind.AXIS:
			if bones[i].tail.z > bones[front].tail.z:
				front = i
			if bones[i].tail.z < bones[rear].tail.z:
				rear = i
	var spine := _path_from_root(front)
	_read_reach(spine)
	var last_loaded := 0
	for i in bones.size():
		# Ni la chair soudée (pédoncules, rayons) ni ce que porte la tête (antennes) ne charge la
		# colonne : le cou reste un cou.
		var on_head := bones[i].parent == front and not _stands(_chain_from(i))
		if bones[i].kind == Kind.LIMB and not on_head and not _is_carried_limb(i):
			last_loaded = maxi(last_loaded, spine.find(bones[i].parent))
	head = front
	for i in spine.size() - 1:
		if i <= last_loaded:
			trunk.append(spine[i])
		else:
			neck.append(spine[i])
	if rear != 0:
		tail = _path_from_root(rear).slice(1)


## Le huitième de la hauteur debout, au-dessus du point le plus bas : la règle de
## `creature_core::stats::supports`, jumelle de `read_reach` (`rig/plan.rs`). Ce que la queue ajoute
## au-dessus du corps ne compte pas.
func _read_reach(spine: PackedInt32Array) -> void:
	var on_tail := PackedByteArray()
	on_tail.resize(bones.size())
	var low := INF
	var high := -INF
	for i in bones.size():
		var bone := bones[i]
		var from_rump := bone.parent == spine[0] and bone.tail.z < bone.head.z
		var after_tail := bone.parent >= 0 and on_tail[bone.parent] != 0
		if bone.kind == Kind.AXIS and not spine.has(i) and (from_rump or after_tail):
			on_tail[i] = 1
		low = minf(low, minf(bone.head.y - bone.radius_head, bone.tail.y - bone.radius_tail))
		if on_tail[i] == 0:
			high = maxf(high, maxf(bone.head.y + bone.radius_head, bone.tail.y + bone.radius_tail))
	_reach = low + (high - low) / 8.0


## Ce membre porte-t-il ? Une pince ou une faux tenue près du sol n'est pas une patte.
func _stands(chain: PackedInt32Array) -> bool:
	var tip := bones[chain[-1]]
	return tip.tail.y - tip.radius_tail <= _reach and bones[chain[0]].head.y > tip.tail.y


## L'os et la suite de ses premiers enfants.
func _chain_from(at: int) -> PackedInt32Array:
	var chain := PackedInt32Array()
	while at >= 0:
		chain.append(at)
		at = _limb_child(at)
	return chain


func _path_from_root(at: int) -> PackedInt32Array:
	var path := PackedInt32Array()
	while at >= 0:
		path.append(at)
		at = bones[at].parent
	path.reverse()
	return path


func _read_limbs() -> void:
	var chains: Array[PackedInt32Array] = []
	for i in bones.size():
		if bones[i].kind == Kind.LIMB and bones[bones[i].parent].kind == Kind.AXIS:
			if _is_carried_limb(i):
				continue
			if _read_wing(i):
				continue
			chains.append(_chain_from(i))
	var standing := chains.filter(_stands)
	for chain in chains:
		if not standing.has(chain):
			arms.append(chain)
	# De l'arrière vers l'avant : l'ordre des paires fait la vague de l'allure.
	standing.sort_custom(
		func(a: PackedInt32Array, b: PackedInt32Array) -> bool:
			var za := bones[a[0]].tail.z
			var zb := bones[b[0]].tail.z
			return (
				za < zb - 0.001 or (absf(za - zb) <= 0.001 and bones[a[0]].side > bones[b[0]].side)
			)
	)
	for chain: PackedInt32Array in standing:
		# Cuisse, jambe et pied : en dessous, la cinématique inverse n'a rien à plier.
		if chain.size() >= (4 if bones[chain[0]].fused else 3):
			_add_leg(chain)
		else:
			arms.append(chain)
	hip_height = 0.0
	for leg in legs:
		hip_height += bones[leg.upper].head.y / legs.size()
	for girdle in girdles:
		center += girdle.point / girdles.size()


## Chair soudée d'un bout à l'autre : aucune articulation, donc rien à animer.
func _is_carried_limb(at: int) -> bool:
	if bones[at].kind != Kind.LIMB or not bones[at].fused:
		return false
	for child in _limb_children(at):
		if not _is_carried_limb(child):
			return false
	return true


## Le reste : tout os que la colonne, la tête, la queue, les membres et les ailes ne posent pas.
func _read_carried() -> void:
	var posed := PackedByteArray()
	posed.resize(bones.size())
	for chain: PackedInt32Array in [trunk, neck, tail, PackedInt32Array([head])] + arms:
		for i in chain:
			posed[i] = 1
	for leg in legs:
		for i in leg.bones:
			posed[i] = 1
	var winged := PackedByteArray()
	winged.resize(bones.size())
	for wing in wings:
		for chain: PackedInt32Array in [wing.spar] + wing.rays:
			for i in chain:
				winged[i] = 1
	for i in bones.size():
		if posed[i] or winged[i]:
			continue
		if winged[bones[i].parent]:
			winged[i] = 1
			wing_carried.append(i)
		else:
			carried.append(i)


## Un membre à voile qui se divise en rayons est une aile.
func _read_wing(root: int) -> bool:
	var wing := Wing.new()
	var at := root
	while at >= 0:
		wing.spar.append(at)
		var next := _limb_children(at)
		if next.size() != 1:
			for start in next:
				var ray := PackedInt32Array([start])
				while _limb_child(ray[-1]) >= 0:
					ray.append(_limb_child(ray[-1]))
				wing.rays.append(ray)
			break
		at = next[0]
	if wing.rays.is_empty() or bones[root].veil not in [1, 2]:
		return false
	wing.trunk = bones[root].parent
	wing.side = bones[root].side
	wing.rays.sort_custom(
		func(a: PackedInt32Array, b: PackedInt32Array) -> bool:
			return sweep_of(a[0]) < sweep_of(b[0])
	)
	for other in wings:
		if other.side == wing.side:
			var ahead := bones[other.spar[0]].head.z > bones[root].head.z
			wing.pair += 1 if ahead else 0
			other.pair += 0 if ahead else 1
	wings.append(wing)
	return true


## D'avant en arrière, entre la première et la dernière paire : ce qui mesure la pente. Les hanches, ou
## les pieds au repos quand ils partent en éventail.
func footing() -> float:
	if not shelled:
		return girdles[-1].point.z - girdles[0].point.z
	var ends := [0.0, 0.0]
	for k in 2:
		var girdle := girdles[-k]
		for i in girdle.legs:
			ends[k] += legs[i].contact.z / girdle.legs.size()
	return ends[1] - ends[0]


## Angle d'un os d'aile vu de dessus : 0 vers le côté, PI/2 vers l'arrière.
func sweep_of(index: int) -> float:
	var way := bones[index].direction()
	return atan2(-way.z, absf(way.x))


func _limb_children(at: int) -> PackedInt32Array:
	var found := PackedInt32Array()
	for i in range(at + 1, bones.size()):
		if bones[i].parent == at:
			found.append(i)
	return found


func _add_leg(chain: PackedInt32Array) -> void:
	var leg := Leg.new()
	leg.bones = chain
	leg.trunk = bones[chain[0]].parent
	var first := 1 if bones[chain[0]].fused else 0
	leg.root = chain[0] if first == 1 else -1
	leg.upper = chain[first]
	leg.lower = chain[first + 1]
	leg.paw = chain[-1]
	leg.metapod = chain[first + 2] if chain.size() > first + 3 else -1
	leg.side = bones[leg.upper].side
	leg.contact = bones[leg.paw].head
	var hip := bones[leg.upper].head
	var knee := bones[leg.upper].tail
	var ankle := bones[leg.lower].tail
	var line := (ankle - hip).normalized()
	leg.pole = ((knee - hip) - line * (knee - hip).dot(line)).normalized()
	leg.reach = bones[leg.upper].length() + bones[leg.lower].length()
	leg.safe_reach = leg.reach * 0.955
	leg.stretch = leg.safe_reach
	if leg.metapod >= 0:
		leg.reach += bones[leg.metapod].length()
		leg.safe_reach += bones[leg.metapod].length() * 0.93
		leg.stretch = (leg.stretch + bones[leg.metapod].length()) * 0.985
	if girdles.is_empty() or legs[girdles[-1].legs[0]].side == leg.side:
		var girdle := Girdle.new()
		# Une paire peut tenir à un os hors du tronc (avant, base de queue), que la pose de la colonne
		# ne place pas encore : la ceinture suit alors le premier ancêtre qui est du tronc.
		girdle.bone = leg.trunk
		while not trunk.has(girdle.bone) and bones[girdle.bone].parent >= 0:
			girdle.bone = bones[girdle.bone].parent
		girdle.point = Vector3(0, hip.y, hip.z)
		var bent := (bones[leg.upper].length() + bones[leg.lower].length()) * 0.93
		var side_step := Vector2(ankle.x - hip.x, ankle.z - hip.z).length()
		var below := ankle.y - leg.contact.y + bones[leg.paw].radius_head
		girdle.stand = minf(
			hip.y, sqrt(maxf(bent * bent - side_step * side_step, 0.01 * bent * bent)) + below
		)
		girdles.append(girdle)
	leg.girdle = girdles.size() - 1
	# Un membre attaché trop près de l'axe sort du ventre au lieu du flanc : on l'écarte jusqu'aux
	# trois quarts de l'épaisseur du tronc, pied compris.
	var barrel := bones[leg.trunk]
	var along := clampf(
		(hip.z - barrel.head.z) / maxf(barrel.tail.z - barrel.head.z, 0.0001), 0.0, 1.0
	)
	var girth := lerpf(barrel.radius_head, barrel.radius_tail, along)
	leg.widen = clampf(0.75 * girth - absf(hip.x), 0.0, 0.07 * hip.y)
	leg.contact.x += leg.widen * leg.side
	girdles[-1].legs.append(legs.size())
	legs.append(leg)


func _limb_child(at: int) -> int:
	for i in range(at + 1, bones.size()):
		if bones[i].parent == at:
			return i
	return -1
