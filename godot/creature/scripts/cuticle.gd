extends RefCounted
## Où la cuticule d'un arthropode se coupe : limites de segments et articulations, jamais ailleurs.
## Tout est lu sur le plan du corps (`locomotion/body_plan.gd`), os par os, pour `skin.gdshader`.
##
## Chaque os porte une abscisse : sur la colonne, zéro au bassin, croissante vers la tête, négative
## dans la queue ; sur un membre, zéro à la hanche. Le shader la mêle par les poids de la peau : une
## coupure suit donc l'articulation sans sauter d'un os à l'autre. Toutes les largeurs sont des parts
## des os, jamais des mètres.

## `shields` : la même lecture pour la cuirasse du tatou et la carapace de la tortue.

## Taille des tableaux du shader de peau.
const SLOTS := 80
## Arceaux visibles sur l'abdomen d'un insecte, et par os du dos d'un scorpion.
const INSECT_ARCS := 5.0
const SCORPION_ARCS := 3.0
## Largeur d'une coupure, en part du plus court des deux articles qu'elle sépare, et son plafond en
## part de la hauteur de hanche.
const SEAM := 0.11
const SEAM_MOST := 0.035
## Genres d'os (`shell.w`).
const BACK := -1.0
const TAIL := 1.0
const LIMB := 0.0
## Écart de deux rangées de verrues sur le ventre nu d'un tatou, en part de la demi-largeur du tronc.
const BARE_ROW := 0.17


## Réglages du shader. `shell` : par os, x arceaux, y et z une coupure à son début et à sa fin (0 ou 1),
## w son genre. `span` : abscisses de ses deux bouts, largeurs de la coupure à chacun. `host` : l'os dont
## sa peau suit les coupures. `elytra` : avancée où finissent les élytres, en mètres au repos, -1e9 sans ;
## `folium` : de même pour l'abdomen d'une araignée. Vide si le corps ne se lit pas : la peau reste alors nue.
static func cuts(plan: RefCounted) -> Dictionary:
	if not _readable(plan):
		return {}
	var shell := PackedVector4Array()
	shell.resize(SLOTS)
	var host := PackedInt32Array()
	host.resize(SLOTS)
	var count := mini(plan.bones.size(), SLOTS)
	for i in count:
		var bone: RefCounted = plan.bones[i]
		host[i] = i
		if bone.side == 0:
			shell[i] = Vector4(1.0, 0.0, 0.0, BACK)
			continue
		var above: RefCounted = plan.bones[bone.parent]
		if bone.fused and above.side == 0:
			# Une hanche soudée est de la chair du tronc : les arceaux passent dessus.
			host[i] = bone.parent
		# Ni coupure à la racine du membre, ni au bout du dernier article.
		var root: bool = above.side == 0 or above.fused
		shell[i] = Vector4(1.0, 0.0 if root else 1.0, 0.0, LIMB)
		if not root:
			shell[bone.parent].z = 1.0
	var out := {"elytra": -1e9, "folium": -1e9}
	var spine: PackedInt32Array = plan.trunk + plan.neck + PackedInt32Array([plan.head])
	var arcs := PackedFloat32Array()
	arcs.resize(spine.size())
	var pairs: int = plan.girdles.size()
	if pairs >= 5:
		# Un arceau par paire de pattes.
		var first: float = plan.girdles[0].point.z
		var pitch := absf(plan.girdles[pairs - 1].point.z - first) / (pairs - 1)
		for k in spine.size() - 1:
			arcs[k] = maxf(1.0, roundf(plan.bones[spine[k]].length() / pitch))
	elif plan.legs.size() >= 8:
		# La taille d'abord : au bord de l'eau, une araignée aussi a une longue queue.
		var waist := _waist(plan, spine)
		if waist < 0 and plan.tail.size() >= 3:
			# Scorpion : le dos en arceaux, l'avant d'une pièce.
			for k in plan.trunk.size() - 1:
				arcs[k] = SCORPION_ARCS
		else:
			# Araignée : l'abdomen d'un bloc, mat et velouté.
			if waist > 0:
				out["folium"] = plan.bones[spine[waist]].head.z
			out["dry_roughness"] = 0.70
			out["cuticle_grain"] = 0.20
	else:
		var notch := _notch(plan, spine)
		if plan.legs.size() >= 6 and notch > 0 and _waist(plan, spine) < 0:
			out["elytra"] = plan.bones[spine[notch]].head.z
			_cut(shell, spine, notch)
		else:
			_belt(plan, spine, arcs)
	for k in spine.size():
		if arcs[k] > 0.0:
			_cut(shell, spine, k)
			_cut(shell, spine, k + 1)
			shell[spine[k]].x = arcs[k]
	# La tête est toujours une pièce à part.
	_cut(shell, spine, spine.size() - 1)
	for i: int in plan.tail:
		if i < SLOTS:
			shell[i] = Vector4(1.0, 1.0, 0.0 if i == plan.tail[-1] else 1.0, TAIL)
	if not plan.tail.is_empty():
		# Le bassin porte l'autre moitié de la coupure à la racine de la queue.
		shell[spine[0]].y = 1.0
	out["shell"] = shell
	out["host"] = host
	out["span"] = _span(plan, shell, spine, count)
	return out


## Cuirasse d'un quadrupède : `kind` 1, tatou ; 2, tortue. `drawn`, de 0 à 1, règle le nombre de bandes.
## Tout est au repos, en parts du tronc : la peau le garde quand le corps plie.
static func shields(plan: RefCounted, kind: int, drawn: float) -> Dictionary:
	var out := cuts(plan)
	if out.is_empty():
		return {}
	for key: String in ["dry_roughness", "cuticle_grain"]:
		out.erase(key)
	out["elytra"] = -1e9
	out["folium"] = -1e9
	var low := INF
	var high := -INF
	var wide := 0.0
	var middle := 0.0
	for i: int in plan.trunk:
		var bone: RefCounted = plan.bones[i]
		middle += (bone.head.y + bone.tail.y) * 0.5 / plan.trunk.size()
		for at: Array in [[bone.head, bone.radius_head], [bone.tail, bone.radius_tail]]:
			low = minf(low, at[0].y - at[1])
			high = maxf(high, at[0].y + at[1])
			wide = maxf(wide, at[1])
	var first: RefCounted = plan.bones[plan.trunk[0]]
	var last: RefCounted = plan.bones[plan.trunk[-1]]
	var rear: float = minf(first.head.z, first.tail.z) - 0.7 * first.radius_head
	var front: float = last.tail.z + (1.2 if kind == 1 else 0.7) * last.radius_tail
	var long := front - rear
	var hips := INF
	var chest := -INF
	for girdle: RefCounted in plan.girdles:
		hips = minf(hips, girdle.point.z)
		chest = maxf(chest, girdle.point.z)
	if long <= 0.0 or wide <= 0.0 or chest <= hips:
		return {}
	var nape: float = plan.bones[plan.head].head.z
	var tail_long := 0.0
	for i: int in plan.tail:
		tail_long += plan.bones[i].length()
	if kind == 1:
		var span := chest - hips
		var count := 3.0 + roundf(drawn * 6.0)
		out["hull"] = Vector4(rear, front, middle, 1.95)
		out["dome"] = Vector4(wide, high - middle, 54.0, wide * 0.115)
		var half := minf(0.09 * count, 0.62) * 0.5
		var start := hips + (0.48 - half) * span
		out["bands"] = Vector4(start, start + 2.0 * half * span, count, wide * 0.05)
		out["bare_row"] = wide * BARE_ROW
	else:
		# Les flancs portent la largeur.
		for bone: RefCounted in plan.bones:
			if bone.fused and bone.side != 0:
				wide = maxf(wide, absf(bone.tail.x) + bone.radius_tail)
		var rim := low + 0.30 * (high - low)
		out["hull"] = Vector4(rear, front, rim, 1.72)
		out["dome"] = Vector4(wide, high - rim, 24.0, long * 0.014)
		out["bands"] = Vector4(0.0, 0.0, 0.0, long * 0.008)
	out["naked"] = Vector4(nape, plan.hip_height * 0.55, tail_long / 14.0, 0.0)
	return out


## Un corps à pattes, sans os plat : toutes les mesures d'ici divisent par ces longueurs.
static func _readable(plan: RefCounted) -> bool:
	if plan == null or plan.legs.is_empty() or plan.trunk.is_empty() or plan.hip_height <= 0.0:
		return false
	for i in mini(plan.bones.size(), SLOTS):
		if plan.bones[i].length() < 1e-5:
			return false
	return true


## Abscisses et largeurs de coupure. Un parent précède ses enfants.
static func _span(
	plan: RefCounted, shell: PackedVector4Array, spine: PackedInt32Array, count: int
) -> PackedVector4Array:
	var span := PackedVector4Array()
	span.resize(SLOTS)
	var most: float = plan.hip_height * SEAM_MOST
	for i in count:
		var bone: RefCounted = plan.bones[i]
		var above: int = bone.parent
		var from := 0.0
		if above >= 0 and (bone.side == 0 or shell[above].w == LIMB):
			# Ce qui part du bassin vers l'arrière part de son début, pas de sa fin.
			var parent: RefCounted = plan.bones[above]
			var at_root: bool = (
				bone.head.distance_to(parent.head) < bone.head.distance_to(parent.tail)
			)
			from = span[above].x if at_root else span[above].y
		var way := -1.0 if shell[i].w == TAIL else 1.0
		var long: float = bone.length()
		var own := minf(SEAM * long / maxf(shell[i].x, 1.0), most)
		span[i] = Vector4(from, from + way * long, own, own)
	# De part et d'autre d'une articulation, la même largeur : la plus petite des deux.
	for i in count:
		var above: int = plan.bones[i].parent
		if above < 0 or (shell[i].w == LIMB) != (shell[above].w == LIMB):
			continue
		var shared := minf(span[i].z, span[above].w)
		if shell[i].w == TAIL and shell[above].w == BACK:
			shared = minf(span[i].z, span[above].z)
			span[above].z = shared
		else:
			span[above].w = shared
		span[i].z = shared
	return span


## Coupe la colonne à l'entrée de son os `k`, des deux côtés de l'articulation.
static func _cut(shell: PackedVector4Array, spine: PackedInt32Array, k: int) -> void:
	if k > 0 and k <= spine.size() and spine[k - 1] < SLOTS:
		shell[spine[k - 1]].z = 1.0
	if k > 0 and k < spine.size() and spine[k] < SLOTS:
		shell[spine[k]].y = 1.0


## Abdomen d'insecte : les os derrière la dernière paire de pattes.
static func _belt(plan: RefCounted, spine: PackedInt32Array, arcs: PackedFloat32Array) -> void:
	var last := INF
	for girdle: RefCounted in plan.girdles:
		last = minf(last, girdle.point.z)
	var behind := PackedInt32Array()
	var long := 0.0
	for k in spine.size():
		var bone: RefCounted = plan.bones[spine[k]]
		if (bone.head.z + bone.tail.z) * 0.5 < last:
			behind.append(k)
			long += bone.length()
	for k in behind:
		arcs[k] = maxf(1.0, roundf(plan.bones[spine[k]].length() * INSECT_ARCS / long))


## Rang de l'os qui part du creux entre l'abdomen et le pronotum : le plus en avant ; -1 sans creux.
static func _notch(plan: RefCounted, spine: PackedInt32Array) -> int:
	for k in range(spine.size() - 2, 0, -1):
		var here: float = plan.bones[spine[k]].radius_head
		var behind: float = plan.bones[spine[k - 1]].radius_head
		if here < behind * 0.95 and here < plan.bones[spine[k]].radius_tail * 0.95:
			return k
	return -1


## Rang de l'os qui part d'une taille fine, entre l'abdomen et le reste ; -1 sans taille.
static func _waist(plan: RefCounted, spine: PackedInt32Array) -> int:
	var widest := 0.0
	for i in spine:
		widest = maxf(widest, plan.bones[i].radius_head)
	for k in range(1, spine.size() - 1):
		if plan.bones[spine[k]].radius_head < widest * 0.45:
			return k
	return -1
