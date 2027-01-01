extends MeshInstance3D
## La peau d'une créature qui bouge : maillage pondéré de `creature_mesh`, matière de
## `skin.gdshader`, yeux portés par la tête, duvet qui suit les os. La position de repos reste
## dans CUSTOM0 : écailles et plis sont collés au corps.

const SKIN := preload("res://creature/shaders/skin.gdshader")
const EYE := preload("res://creature/shaders/eye.gdshader")
const DOWN := preload("res://creature/shaders/down.gdshader")
## Les mêmes, entamés : seulement sur une carcasse qu'on mord (spec 054, règle 22).
const SKIN_BITTEN := preload("res://creature/shaders/skin_bitten.gdshader")
const DOWN_BITTEN := preload("res://creature/shaders/down_bitten.gdshader")
const Organs := preload("res://creature/scripts/organs_heritage.gd")
const Cuticle := preload("res://creature/scripts/cuticle.gd")
const Fur := preload("res://creature/scripts/fur.gd")
## Os que connaît le shader de peau (`lag`, `tone`...) ; au-delà, ceux de rendu des voiles.
const SHADER_BONES := 80
## Taille du tableau `orbits` du shader de peau.
const MAX_ORBITS := 8
## Finesses de la sphère des yeux, de la plus fine à la plus grosse : secteurs, anneaux. Un globe
## prend la plus grosse dont l'écart à la sphère vraie reste sous `GLOBE_SLIP` pixel à l'écran :
## le dessin de l'œil se calcule par pixel sur la direction, il ne dépend pas du maillage.
const GLOBE_CUTS: Array[Vector2i] = [
	Vector2i(48, 32), Vector2i(32, 20), Vector2i(24, 16), Vector2i(16, 10), Vector2i(12, 8)
]
const GLOBE_SLIP := 0.25
## Pour revenir à un maillage plus fin, l'écart doit dépasser la borne ; pour en prendre un plus
## gros, rester sous cette part de la borne : pas d'aller-retour à la limite.
const GLOBE_CALM := 0.8
## Rayon à l'écran, en pixels, sous lequel un globe enfoncé dans la tête ne porte plus d'ombre : ce
## qui en dépasse tient alors dans un pixel.
const GLOBE_SHADE := 1.5
## Ouverture de gueule la plus grande, en radians ; plus petite quand des organes pendent près de
## la bouche : ils ne suivent pas la mâchoire.
const GAPE := 0.42
const GAPE_DRESSED := 0.22

## Les sphères des yeux, une par finesse, partagées par tous les corps.
static var _balls: Array[SphereMesh] = []
## Par finesse : plus grand écart entre la sphère maillée et la vraie, en rayons.
static var _ball_slip := PackedFloat32Array()
## Vrai : tous les globes gardent la sphère la plus fine (bancs de comparaison).
static var fine_globes := false
## Ce qui ne dépend que de la peau d'une espèce (`prepare`), gardé pour ses prochains corps ; la
## plus récemment servie en dernier. Rien de ce qui s'y trouve n'est modifié ensuite.
const KITS_KEPT := 12
static var _kits := {}
## Préparations en cours, par numéro de tâche : le billet rendu par `prepare_ahead`.
static var _preparing := {}
## Les niveaux de détail de la peau (`lods` de `take_skin`, monde ouvert seulement) : le seuil de la
## vue, 1,5 pixel en « élevé », divisé par ceci : un écart d'un demi-pixel au plus.
const LEVEL_BIAS := 3.0
## Tableaux de `take_skin` dont l'empreinte dit si deux corps portent la même peau.
const SHAPE: Array[String] = ["vertices", "coat"]
const REST_OF_SKIN: Array[String] = [
	"normals", "life", "muscle", "rest", "bones", "weights", "indices", "lods"
]
## Les pelages déjà semés, un par espèce : planter les touffes prend une fraction de seconde.
const DOWNS_KEPT := 16
## Le duvet ne se dessine que sous `down_range`. Sa maille, elle, n'est posée qu'à moins de
## `DOWN_ON` mètres au-delà, et retirée passé `DOWN_OFF` : le moteur garde par corps une copie
## animée de chaque touffe, en mémoire vidéo, même hors de portée.
const DOWN_ON := 10.0
const DOWN_OFF := 20.0
## Sans plan du corps, la boîte de tri de la peau reste celle-ci : assez grande pour la faune
## ordinaire, trop petite pour un géant.
const FIXED := AABB(Vector3(-4, -2, -4), Vector3(8, 6, 8))
## Sur le squelette : ce que `box_of` doit savoir de ce corps, et la boîte de sa peau.
const FRAME := &"skin_frame"
const ROOM := &"skin_room"
## Allongement permis à un rayon d'aile (`REACH` de `veil_cloth.gd`, échelle de `veil_rig.gd`).
const RAY_STRETCH := 1.1
## Plus grand déplacement de la chair par le shader (souffle, chair qui tasse, ébranlement), en
## hauteurs de hanche : bornes de `_land` et d'`advance` dans `creature.gd`.
const FLESH := 0.35
## Plus grand écart du milieu du corps à la place du nœud, en hauteurs de hanche [mesuré en essai].
const ADRIFT := 0.25
## Marge au moins : en hauteurs de hanche, puis en part de la portée.
const SPARE := Vector2(0.25, 0.10)
## Un mort finit à côté de son nœud (`carcass.gd`, `rest`), de tant de mètres au plus.
const FALLEN := 4.0
static var _downs := {}
## Semis en cours, par numéro de tâche.
static var _sowing := {}
## Vrai dès que le jeu se ferme : les fils s'arrêtent et ne rendent plus rien.
static var _closing := false
## La buée, partagée par tous les corps (`_brew`).
static var _puff_quad: QuadMesh
static var _puff_fade: Gradient
static var _puff_swell: Curve
static var _watched_exit := false

## Alerte de 0 à 1 : la voile se dresse, les yeux clignent plus vite ; elle retombe seule.
var alarm := 0.0

var _material := ShaderMaterial.new()
var _organs: Organs
var _fluff: ShaderMaterial
## Le duvet de ce corps et son semis (`_plant`), partagé par l'espèce.
var _down_node: MeshInstance3D
var _down_job := {}
var _said := Vector3(-1.0, -1.0, 0.0)
var _tone_said := PackedFloat32Array()
var _data := {}
var _kit := {}
var _mouth := Vector4.ZERO
var _smile := Vector2(0.0, 1.0)
var _sockets: Array = []
var _skeleton: Skeleton3D
var _jaw_bone := -1
var _gape := 0.0
var _jaw_said := Vector2.ZERO
## Derniers réglages envoyés par `weather` ; NAN : jamais.
var _water_said := NAN
var _squash_said := NAN
var _jolt_said := Vector2(NAN, NAN)
var _gulp_said := Vector2.ZERO
## Gorge au repos, de la tête au poitrail, et rayon de l'os à chaque point.
var _throat := PackedVector3Array()
var _girth := PackedFloat32Array()
## Deux bouffées en alternance : relancer la seule effaçait la précédente, qui doit rester derrière.
var _puffs: Array[CPUParticles3D] = []
var _turn := 0
## Taille d'une bouffée, mètres : tirée de la taille du corps pour se lire à la distance de jeu.
var _puff_size := 0.08
var _exhaled := false
## Orbites que la peau creuse autour de chaque œil : centre au repos, rayon (8 au plus).
var _orbits := PackedVector4Array()
## Les globes (pas les paupières, dont le relief vient des sommets) et la finesse de chacun.
var _globes: Array[MeshInstance3D] = []
var _globe_cut := PackedInt32Array()
## 1 : ce globe est enfoncé dans la tête ; 0 : porté par un mât, il garde toujours son ombre.
var _globe_sunk := PackedByteArray()
## Boîtes d'un vivant, par maille, tant que le corps est mort : rendues s'il revit.
var _alive := {}


## `data` : `CreatureBody.take_skin()`. `look` : une entrée de `SkinPresets.WALKERS`.
## `plan` (`body_plan.gd`) : sans lui, pas d'organes posés.
func dress(
	data: Dictionary, skeleton: Skeleton3D, look: Dictionary, plan: RefCounted = null
) -> void:
	if data.is_empty():
		push_error("LivingSkin: no surface")
		return
	look = Organs.Tones.legible(look)
	var marks := _marks(data)
	look = Fur.worn(look)
	_data = data
	_kit = _kit_of(data, look, marks)
	mesh = _mesh_of(_kit, data, marks)
	lod_bias = LEVEL_BIAS
	var binds := skeleton.create_skin_from_rest_transforms()
	var room := FIXED
	if plan != null:
		var held := _held_of(_kit, data, marks)
		# Une fois par espèce : 1 à 2 ms par corps sinon.
		var fit := [plan.hip_height, data["mouth"], look["skin"].get("fold_depth", 0.0)]
		if held.get("fit") != fit:
			held["fit"] = fit
			held["frame"] = _frame_of(plan, skeleton, data["mouth"], fit[2])
			held["room"] = box_of(held["frame"], held)
		var frame: Dictionary = held["frame"]
		room = held["room"]
		skeleton.set_meta(FRAME, frame)
		skeleton.set_meta(ROOM, room)
	_bind(self, binds, skeleton, room)
	if plan != null:
		_material.set_shader_parameter("joint_reach", plan.hip_height * 0.19)
		_material.set_shader_parameter("ray_at", _ray_bones(plan))
		_puff_size = plan.hip_height * 0.28
	_organs = Organs.new()
	_organs.wear(look["skin"])
	if plan != null:
		_organs.room = room
	skeleton.add_child(_organs)
	_organs.setup(data, _kit["grid"], skeleton, binds, look.get("mast_face", true))
	_mouth = data["mouth"]
	_smile = data.get("smile", Vector2(0.0, 1.0))
	_material.shader = SKIN
	for key: String in look["skin"]:
		_material.set_shader_parameter(key, look["skin"][key])
	if look["skin"].has("cuticle"):
		_cut_shell("cuticle", Cuticle.cuts(plan))
	elif look["skin"].has("armour"):
		var kind: int = look["skin"]["armour"]
		_cut_shell("armour", Cuticle.shields(plan, kind, look.get("bands_drawn", 0.5)))
	_material.set_shader_parameter("mouth", data["mouth"])
	# La zone vive va avec le fond du préréglage : une robe d'éditeur qui le change l'éteint.
	var hue: Dictionary = look["skin"]
	if hue.has("flush_for") and not (hue["color_base"] as Color).is_equal_approx(hue["flush_for"]):
		_material.set_shader_parameter("flush_zone", 0.0)
	# Pas de narines sauf si l'apparence les demande.
	var nostril: Vector4 = data["nostril"]
	var painted := nostril if look.get("nostrils", false) else Vector4.ZERO
	_material.set_shader_parameter("nostril", painted)
	var sculpted: bool = data.get("sculpted", false)
	_material.set_shader_parameter("sculpted", float(sculpted))
	_material.set_shader_parameter("smile", _smile)
	if data.has("lid_open"):
		_material.set_shader_parameter("lid_open", data["lid_open"])
	if data.get("beaked", false) or data.get("trunked", false):
		_material.set_shader_parameter("lip_ahead", 0.0)
	var nape := Vector2.ZERO
	if plan != null and plan.head >= 0:
		var skull: RefCounted = plan.bones[plan.head]
		var joint: Vector3 = skull.head
		var long: float = skull.length()
		nape = Vector2(joint.z, maxf(long, 0.01))
	_material.set_shader_parameter("nape", nape)
	var nose := Vector4.ZERO
	if sculpted and not data.get("beaked", false) and look["down"] > 0 and nostril.w > 0.0:
		# Entre les deux narines, et un peu devant.
		nose = Vector4(0.0, nostril.y, nostril.z, maxf(nostril.x * 1.3, nostril.w * 2.0))
	_material.set_shader_parameter("muzzle", nose)
	# Yeux au bout de pédoncules : l'avant n'est pas un museau, il porte un siphon.
	var siphon := _siphon(data, plan)
	_material.set_shader_parameter("siphon", siphon)
	_skeleton = skeleton
	if plan != null:
		var dressed := look.has("organs") or look.has("heritage")
		# Une fente à la place d'un siphon n'a pas de mâchoire.
		_gape = 0.0 if siphon.w > 0.0 else (GAPE_DRESSED if dressed else GAPE)
		_fit_throat(plan)
		_material.set_shader_parameter("jaw_bone", _jaw_bone)
	if siphon.w > 0.0:
		# Le souffle sort de la fente.
		nostril = Vector4(0.0, siphon.y, siphon.z, nostril.w)
	var eyes: Array = data["eyes"]
	_sockets = eyes
	if not eyes.is_empty():
		_add_eyes(eyes, int(data["head"]), look)
		_material.set_shader_parameter("orbit_count", mini(_orbits.size(), MAX_ORBITS))
		_orbits.resize(MAX_ORBITS)
		_material.set_shader_parameter("orbits", _orbits)
	_add_puff(nostril, int(data["head"]))
	material_override = _material
	if plan != null and look.has("organs"):
		_organs.grow(look["organs"], data, plan)
	elif plan != null and look.has("heritage"):
		_organs.grow_heritage(look["heritage"], data, plan)
	if look["down"] > 0:
		var down := MeshInstance3D.new()
		# Invisible de loin : autant de triangles skinnés en moins.
		down.visibility_range_end = float(VideoSettings.value("down_range", 25.0))
		_down_node = down
		var map := Fur.regions(plan)
		var longest := minf(look["down_length"], Fur.LONGEST)
		_down_job = _plant(self, data, map, longest, marks)
		down.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var fluff := ShaderMaterial.new()
		fluff.shader = DOWN
		# La touffe prend la couleur de la peau à sa racine, motif compris.
		Fur.tint(fluff, look, data)
		Fur.comb(_material, map, longest)
		# Sans portée réglée, il se voit à toute distance.
		var seen_to := down.visibility_range_end
		fluff.set_shader_parameter("reach", seen_to if seen_to > 0.0 else 1e6)
		fluff.set_shader_parameter("jaw_bone", _jaw_bone)
		_fluff = fluff
		down.material_override = fluff
		skeleton.add_child(down)
		# Une touffe se couche sans s'allonger ; elle déborde de sa demi-largeur.
		_bind(down, binds, skeleton, room.grow(longest * 1.2 + Fur.WIDEST))
		# En pause aussi, et après la caméra de cette image.
		process_mode = Node.PROCESS_MODE_ALWAYS
		process_priority = 1000
		set_process(true)
		# Le corps n'est à sa place qu'une fois posé.
		_wear_down.call_deferred()
	_data = {}
	_kit = {}


## Réglages lus sur le corps ; s'il ne se lit pas, la peau reste sans cuticule ni cuirasse.
func _cut_shell(kind: String, cuts: Dictionary) -> void:
	if cuts.is_empty():
		_material.set_shader_parameter(kind, 0)
	for key: String in cuts:
		_material.set_shader_parameter(key, cuts[key])


func _process(_delta: float) -> void:
	if _down_node == null:
		set_process(false)
		return
	_wear_down()


## Pose ou retire la maille du duvet selon la distance à la caméra ; sans caméra, elle reste.
func _wear_down() -> void:
	var fluff: ArrayMesh = _down_job["mesh"]
	if fluff == null:
		return
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var worn := _down_node.mesh != null
	var away := 0.0
	if camera != null and _down_node.visibility_range_end > 0.0:
		away = camera.global_position.distance_to(_down_node.global_position)
	var reach := _down_node.visibility_range_end + (DOWN_OFF if worn else DOWN_ON)
	if worn != (away < reach):
		_down_node.mesh = null if worn else fluff


## Souffle en mètres, tonus de 0 à 1 par os.
func live(breath: float, tone: PackedFloat32Array) -> void:
	_material.set_shader_parameter("breath", breath)
	if _fluff != null:
		_fluff.set_shader_parameter("breath", breath)
	if tone == _tone_said:
		return
	_tone_said = tone.duplicate()
	_material.set_shader_parameter("tone", tone)
	if _fluff != null:
		_fluff.set_shader_parameter("tone", tone)


## Mouillure de 0 à 1, surface de l'eau (monde, `-INF` sans eau), nuit de 0 à 1, chair qui
## tasse en mètres, air autour du corps (vent moins vitesse, m/s), ébranlement à l'impact
## (déplacement en mètres, force de 0 à 1).
func weather(
	soak: float, water: float, night: float, squash: float, air: Vector3, jolt := Vector2.ZERO
) -> void:
	var said := Vector3(soak, night, 0.0)
	if not said.is_equal_approx(_said):
		_said = said
		_material.set_shader_parameter("soak", soak)
		_material.set_shader_parameter("night", night)
		_organs.night(night)
		_organs.soak(soak)
		if _fluff != null:
			_fluff.set_shader_parameter("soak", soak)
	# À l'égalité stricte : la valeur envoyée est toujours la vraie.
	if water != _water_said:
		_water_said = water
		_material.set_shader_parameter("water_y", maxf(water, -1e9))
	if squash != _squash_said:
		_squash_said = squash
		_material.set_shader_parameter("squash", squash)
		if _fluff != null:
			_fluff.set_shader_parameter("squash", squash)
	if jolt != _jolt_said:
		_jolt_said = jolt
		_material.set_shader_parameter("jolt", jolt)
		if _fluff != null:
			_fluff.set_shader_parameter("jolt", jolt)
	if _fluff != null:
		_fluff.set_shader_parameter("flow", air)


## Retard des chairs et flexion des articulations, os par os (`locomotion/soft_flesh.gd`).
func wobble(lag: PackedVector4Array, near: PackedVector4Array, far: PackedVector4Array) -> void:
	_material.set_shader_parameter("lag", lag)
	if _fluff != null:
		_fluff.set_shader_parameter("lag", lag)
	_material.set_shader_parameter("joint_near", near)
	_material.set_shader_parameter("joint_far", far)


## Vrai quand l'avant porte un siphon : il aspire au lieu de laper.
func sucks() -> bool:
	return (_material.get_shader_parameter("siphon") as Vector4).w > 0.0


## Mâchoire, après la pose : ouverture de 0 à 1, décalage de côté de -1 à 1. Nulle : sans effet.
func jaw(open: float, side: float) -> void:
	var said := Vector2(open, side)
	if _jaw_bone < 0 or (said == Vector2.ZERO and _jaw_said == Vector2.ZERO):
		return
	_jaw_said = said
	var turn := (
		_skeleton.get_bone_global_pose(_jaw_bone)
		* _skeleton.get_bone_global_rest(_jaw_bone).affine_inverse()
	)
	var back := _mouth.z
	# La commissure, au bout de la fente courbe (`slit_height` du shader).
	var drop := 4.0 * _smile.x * (1.0 - _smile.y)
	var hinge := Vector3(0.0, _mouth.y + (_mouth.w - drop) * back, _mouth.x - back)
	# Le poil du menton suit la mâchoire.
	for worn: ShaderMaterial in [_material, _fluff]:
		if worn == null:
			continue
		worn.set_shader_parameter("jaw_hinge", turn * hinge)
		worn.set_shader_parameter("jaw_axis", (turn.basis * Vector3.RIGHT).normalized())
		# Décalage : un dixième de la longueur de bouche au plus.
		worn.set_shader_parameter("jaw", Vector2(open * _gape, side * _mouth.z * 0.1))


## Gorgée : place de 0 (sous la tête) à 1 (poitrail), force de 0 à 1.
func gulp(along: float, force: float) -> void:
	var said := Vector2(along, force)
	if _throat.size() < 2 or said == _gulp_said:
		return
	_gulp_said = said
	var lengths := PackedFloat32Array([0.0])
	for i in _throat.size() - 1:
		lengths.append(lengths[i] + _throat[i].distance_to(_throat[i + 1]))
	var at := clampf(along, 0.0, 1.0) * lengths[-1]
	var k := 0
	while k < _throat.size() - 2 and lengths[k + 1] < at:
		k += 1
	var part := inverse_lerp(lengths[k], lengths[k + 1], at)
	var girth := lerpf(_girth[k], _girth[k + 1], part)
	var center := _throat[k].lerp(_throat[k + 1], part)
	var way := (_throat[k + 1] - _throat[k]).normalized()
	_material.set_shader_parameter(
		"gulp", Vector4(center.x, center.y, center.z, force * girth * 0.45)
	)
	_material.set_shader_parameter("gulp_axis", Vector4(way.x, way.y, way.z, girth * 0.8))
	_material.set_shader_parameter("gulp_reach", girth * 1.8)


func _fit_throat(plan: RefCounted) -> void:
	_jaw_bone = mouth_bone_of(plan, _mouth)
	var skull: RefCounted = plan.bones[plan.head]
	var chest: RefCounted = plan.bones[plan.trunk[-1]]
	_throat = PackedVector3Array([skull.head.lerp(skull.tail, 0.45), skull.head])
	_girth = PackedFloat32Array([skull.radius_tail, skull.radius_head])
	for k in range(plan.neck.size() - 1, -1, -1):
		var bone: RefCounted = plan.bones[plan.neck[k]]
		_throat.append(bone.head)
		_girth.append(bone.radius_head)
	_throat.append(chest.head.lerp(chest.tail, 0.5))
	_girth.append(chest.radius_tail)


## Rayons mesurés sur la peau (`flesh.gd`) : plus justes que ceux des os, muscles compris.
func girth(plan: RefCounted, thick: PackedFloat32Array, taper: PackedFloat32Array) -> void:
	if _throat.size() < 2:
		return
	# Mêmes points que `_fit_throat` : tête, nuque, cou, poitrail.
	var head: int = plan.head
	_girth[0] = thick[head] + taper[head]
	_girth[1] = thick[head]
	for k in plan.neck.size():
		_girth[2 + k] = thick[plan.neck[plan.neck.size() - 1 - k]]
	var chest: int = plan.trunk[-1]
	_girth[-1] = thick[chest] + taper[chest]


## Pour chaque os d'un longeron ou d'un rayon d'aile : la racine de sa chaîne et sa longueur.
static func _ray_bones(plan: RefCounted) -> PackedVector4Array:
	var out := PackedVector4Array()
	out.resize(80)
	for wing: RefCounted in plan.wings:
		for chain: PackedInt32Array in [wing.spar] + wing.rays:
			if chain.is_empty():
				continue
			var root: Vector3 = plan.bones[chain[0]].head
			var length := 0.0
			for b in chain:
				length += plan.bones[b].length()
			for b in chain:
				if b < 80:
					out[b] = Vector4(root.x, root.y, root.z, maxf(length, 0.001))
	return out


## L'os de l'axe le plus proche du museau : le pont ne dit pas quel os porte la bouche.
static func mouth_bone_of(plan: RefCounted, mouth: Vector4) -> int:
	var tip := Vector3(0.0, mouth.y, mouth.x)
	var best: int = plan.head
	var away := INF
	for i in plan.bones.size():
		var bone: RefCounted = plan.bones[i]
		if bone.kind != 0:
			continue
		var d := tip.distance_to(Geometry3D.get_closest_point_to_segment(tip, bone.head, bone.tail))
		if d < away:
			away = d
			best = i
	return best


## La bouche de la recette : z du museau, y de la fente, longueur, pente.
func mouth_shape() -> Vector4:
	return _mouth


## Les organes vivent à part : effort de 0 à 1, phase du souffle, vitesse du corps.
## `nape` : vitesse vraie de la tête, avec ses secousses ; `wind` : le vent.
func stir(
	delta: float,
	effort: float,
	phase: float,
	drift: Vector3,
	nape := Vector3.ZERO,
	wind := Vector3.ZERO
) -> void:
	alarm = move_toward(alarm, 0.0, delta * 0.35)
	_organs.live(delta, effort, phase, alarm, drift, nape, wind)


## Un mort : ni souffle, ni tonus, ni alerte ; paupières à demi closes (`shut` de 0 à 1).
func lie_still(shut: float) -> void:
	alarm = 0.0
	var slack := _tone_said.duplicate()
	slack.fill(0.0)
	live(0.0, slack)
	_organs.lie_still(shut)
	_spread(shut > 0.0)


## Passe la peau et le duvet à leurs variantes entamées, et les rend à `wounds.gd`, qui y écrit ses bouchées.
func open_wounds() -> Array[ShaderMaterial]:
	_material.shader = SKIN_BITTEN
	var worn: Array[ShaderMaterial] = [_material]
	if _fluff != null:
		_fluff.shader = DOWN_BITTEN
		worn.append(_fluff)
	return worn


func close_wounds() -> void:
	_material.shader = SKIN
	if _fluff != null:
		_fluff.shader = DOWN


## Brins, poches et lampes dont la racine est partie.
func prune(wounds: Node) -> void:
	_organs.prune(wounds)


## Les yeux de la recette (`take_skin`), pour dessiner le crâne.
func sockets() -> Array:
	return _sockets


## Mort, le corps peut finir loin de son nœud, qui ne bouge plus : ses boîtes s'élargissent, sans
## jamais passer sous l'ancienne boîte fixe. S'il revit, il retrouve les siennes.
func _spread(dead: bool) -> void:
	if _skeleton == null or dead != _alive.is_empty():
		return
	if not dead:
		for node: GeometryInstance3D in _alive:
			if is_instance_valid(node):
				node.custom_aabb = _alive[node]
		_alive.clear()
		return
	for node: MeshInstance3D in _skeleton.find_children("*", "MeshInstance3D", true, false):
		var box := node.custom_aabb
		# Les mailles portées par un seul os (yeux, poches) gardent la leur et le suivent.
		if box.has_volume():
			_alive[node] = box
			var wide := Vector3(FALLEN, 0.0, FALLEN)
			box = AABB(box.position - wide, box.size + wide * 2.0)
			node.custom_aabb = box.merge(Organs.ROOM)


## Force des lueurs du corps, de 0 à 1.
func vigor(value: float) -> void:
	_organs.vigor(value)


func call_out() -> void:
	alarm = 1.0
	_organs.call_out()


func startle(amount: float) -> void:
	alarm = maxf(alarm, amount)


func _bind(node: MeshInstance3D, binds: Skin, skeleton: Skeleton3D, room: AABB) -> void:
	node.skin = binds
	node.skeleton = node.get_path_to(skeleton)
	node.custom_aabb = room


# --- Boîte de tri ---


## La boîte où des sommets restent dans toutes les poses, dans le repère du corps. `frame` :
## `_frame_of` ; `held` : `held_by`. Un os tourne sans s'allonger : un sommet ne s'éloigne pas du
## milieu du corps de plus que le chemin, d'articulation en articulation, jusqu'à lui. Le nœud ne
## tourne jamais et l'os 0 y est toujours à un mètre de haut (`creature.gd`, `_write_pose`).
static func box_of(frame: Dictionary, held: Dictionary) -> AABB:
	var hip: float = frame["hip"]
	var shift: float = frame["shake"] + held["swell"]
	var wide := _farthest(frame["middle"], frame, held)
	var tall := _farthest(frame["root"], frame, held)
	wide += maxf(SPARE.x * hip + SPARE.y * wide, shift + ADRIFT * hip) + float(frame["off"])
	tall += maxf(SPARE.x * hip + SPARE.y * tall, shift)
	var box := AABB(Vector3(-wide, 1.0 - tall, -wide), Vector3(wide, tall, wide) * 2.0)
	# Dans l'éditeur, le corps reste dans son repère de repos.
	var pads: PackedFloat32Array = frame["pads"]
	var loose := 0.0
	for pad in pads:
		loose = maxf(loose, pad)
	return box.merge((held["rest"] as AABB).grow(shift + loose + SPARE.x * hip))


## Portée des sommets de `held` depuis le départ de `spans`.
static func _farthest(spans: Dictionary, frame: Dictionary, held: Dictionary) -> float:
	var entry: PackedVector3Array = spans["entry"]
	var far: PackedFloat32Array = spans["far"]
	var give: PackedFloat32Array = frame["give"]
	var pads: PackedFloat32Array = frame["pads"]
	var low: PackedVector3Array = held["low"]
	var high: PackedVector3Array = held["high"]
	var most := 0.0
	for b in mini(low.size(), far.size()):
		if low[b].x > high[b].x:
			continue
		var corner := (low[b] - entry[b]).abs().max((high[b] - entry[b]).abs())
		most = maxf(most, far[b] + corner.length() * give[b] + pads[b])
	return most


## Ce que chaque os porte au repos : coins `low` et `high` de sa boîte (à l'envers : rien) ;
## `rest`, la boîte de tous les sommets ; `swell`, le plus grand gonflement d'un muscle, en mètres.
## Peut tourner dans un fil. La boucle par sommet est en Rust sur le fil principal : la peau d'une
## ailée y passe (`VeilRig.add_bones` réécrit ses os) et y coûtait 11 à 55 ms.
static func held_by(
	points: PackedVector3Array,
	bones: PackedInt32Array,
	weights: PackedFloat32Array,
	muscle := PackedVector2Array()
) -> Dictionary:
	var held := {}
	if (
		OS.get_thread_caller_id() == OS.get_main_thread_id()
		and ClassDB.class_has_method("CreatureBody", "bone_room")
	):
		held = ClassDB.class_call_static(
			"CreatureBody", "bone_room", points, bones, weights, muscle
		)
	if held.is_empty():
		held = _met_here(points, bones, weights, muscle)
	var low: PackedVector3Array = held["low"]
	var high: PackedVector3Array = held["high"]
	var rest := AABB()
	var begun := false
	for b in low.size():
		if low[b].x > high[b].x:
			continue
		var box := AABB(low[b], high[b] - low[b])
		rest = rest.merge(box) if begun else box
		begun = true
	held["rest"] = rest
	return held


## Le repli de `held_by`, et son calcul dans un fil, où le pont ne s'appelle pas.
static func _met_here(
	points: PackedVector3Array,
	bones: PackedInt32Array,
	weights: PackedFloat32Array,
	muscle: PackedVector2Array
) -> Dictionary:
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	for slot in weights.size():
		if weights[slot] <= 0.0:
			continue
		var b := bones[slot]
		if b >= low.size():
			var from := low.size()
			low.resize(b + 1)
			high.resize(b + 1)
			for i in range(from, b + 1):
				low[i] = Vector3.INF
				high[i] = -Vector3.INF
		var p := points[slot >> 2]
		low[b] = low[b].min(p)
		high[b] = high[b].max(p)
	var swell := 0.0
	for one in muscle:
		swell = maxf(swell, one.y)
	return {"low": low, "high": high, "swell": swell}


## Le squelette vu par `box_of` : chemins depuis le milieu du corps (`middle`) et depuis l'os 0
## (`root`), allongement (`give`) et débattement de la chair (`pads`) de chaque os.
static func _frame_of(
	plan: RefCounted, skeleton: Skeleton3D, mouth: Vector4, fold: float
) -> Dictionary:
	var count: int = plan.bones.size()
	var give := PackedFloat32Array()
	give.resize(skeleton.get_bone_count())
	give.fill(1.0)
	var pads := give.duplicate()
	pads.fill(0.0)
	var rays := PackedInt32Array()
	for wing: RefCounted in plan.wings:
		for ray: PackedInt32Array in wing.rays:
			rays.append_array(ray)
	for b in rays:
		give[b] = RAY_STRETCH
	for b in range(count, give.size()):
		give[b] = RAY_STRETCH
	# Les débattements de `soft_flesh.gd`.
	var thick := 0.0
	for b: int in plan.trunk:
		pads[b] = 0.55 * plan.bones[b].radius_tail
	for b: int in plan.neck:
		pads[b] = 0.50 * plan.bones[b].radius_head
		thick = maxf(thick, plan.bones[b].radius_head)
	for leg: RefCounted in plan.legs:
		pads[leg.upper] = 0.32 * plan.bones[leg.upper].radius_head
	thick = maxf(thick, plan.bones[plan.head].radius_head)
	thick = maxf(thick, plan.bones[plan.trunk[-1]].radius_tail)
	# Le point de l'axe le plus près du milieu du corps : c'est de là que tout s'éloigne le moins.
	var best := 0
	var pivot: Vector3 = plan.bones[0].head
	var spine: PackedInt32Array = plan.trunk
	for b in spine:
		var bone: RefCounted = plan.bones[b]
		for step in 9:
			var at: Vector3 = bone.head.lerp(bone.tail, step / 8.0)
			if absf(at.z) < absf(pivot.z):
				best = b
				pivot = at
	var middle: Vector3 = plan.center
	var off := maxf(
		Vector2(pivot.x, pivot.z).length(), Vector2(pivot.x - middle.x, pivot.z - middle.z).length()
	)
	return {
		"hip": plan.hip_height,
		"give": give,
		"pads": pads,
		"off": off,
		"middle": _spans(plan, skeleton, rays, give, best, pivot),
		"root": _spans(plan, skeleton, rays, give, 0, plan.bones[0].head),
		# Chair, plis, mâchoire (`GAPE` au bout de la bouche et son écart de côté), gorgée.
		"shake": FLESH * plan.hip_height + absf(fold) + mouth.z * 0.7 + thick * 0.7
	}


## Chemin le plus long possible du point `from` de l'os `start` à chaque os : `entry`, le point par
## où on y entre ; `far`, la longueur du chemin jusque-là. Entre deux articulations d'un même os, la
## distance ne change pas.
static func _spans(
	plan: RefCounted,
	skeleton: Skeleton3D,
	rays: PackedInt32Array,
	give: PackedFloat32Array,
	start: int,
	from: Vector3
) -> Dictionary:
	var count: int = plan.bones.size()
	var entry := PackedVector3Array()
	var far := PackedFloat32Array()
	entry.resize(give.size())
	far.resize(give.size())
	far.fill(-1.0)
	entry[start] = from
	far[start] = 0.0
	# Les voisins de chaque os, listés une fois : relire tous les os à chaque pas coûtait 2 à 4 ms.
	var parents := PackedInt32Array()
	var heads := PackedVector3Array()
	var near: Array[PackedInt32Array] = []
	for c in count:
		near.append(PackedInt32Array())
		var bone: RefCounted = plan.bones[c]
		parents.append(bone.parent)
		heads.append(bone.head)
	for c in count:
		if parents[c] >= 0 and parents[c] < count:
			near[c].append(parents[c])
			near[parents[c]].append(c)
	var next: Array[int] = [start]
	while not next.is_empty():
		var b: int = next.pop_back()
		for c in near[b]:
			if far[c] >= 0.0:
				continue
			var joint := heads[b if parents[b] == c else c]
			entry[c] = joint
			far[c] = far[b] + entry[b].distance_to(joint) * give[b]
			next.append(c)
	# Les os de rendu d'un rayon n'ont pas de parent : posés le long de l'os du rayon le plus proche.
	for i in range(count, give.size()):
		var at := skeleton.get_bone_global_rest(i).origin
		var away := INF
		for b in rays:
			var bone: RefCounted = plan.bones[b]
			var on := Geometry3D.get_closest_point_to_segment(at, bone.head, bone.tail)
			var gap := at.distance_to(on)
			if gap < away - 0.0001:
				away = gap
				entry[i] = at
				far[i] = far[b] + at.distance_to(entry[b]) * RAY_STRETCH
	return {"entry": entry, "far": far}


## Ce que portent les os de cette peau : gardé avec elle, par empreinte des os et des poids, que
## `VeilRig.add_bones` réécrit.
static func _held_of(kit: Dictionary, data: Dictionary, marks: Dictionary) -> Dictionary:
	var key := [marks["bones"], marks["weights"], marks["muscle"]]
	var held: Dictionary = kit["held"]
	if not held.has(key):
		held[key] = held_by(data["vertices"], data["bones"], data["weights"], data["muscle"])
	return held[key]


# --- Ce qu'une espèce partage ---


## Tout ce que `dress` calcule sur la peau seule. Ni scène ni mémoire commune : peut tourner dans un
## fil. `grid` : ses sommets par case ; `spots` : ce que porte la peau autour de chaque œil ;
## `sheets` : les tableaux du maillage, et `held` : ce que porte chaque os, par empreinte (vides sans
## `with_mesh`). `meshes` reste vide : `_store` y monte `sheets` sur le fil principal, le seul à
## parler au rendu.
static func prepare(data: Dictionary, look: Dictionary, with_mesh := true) -> Dictionary:
	var kit := {
		"grid": Organs.sort_points(data["vertices"]),
		"spots": {},
		"sheets": {},
		"meshes": {},
		"held": {},
	}
	for eye: Dictionary in data["eyes"]:
		var radius: float = float(eye["radius"]) * float(look.get("eye_scale", 1.0))
		_spot(kit, data, eye["center"], radius * 2.2)
	if with_mesh:
		var marks := _marks(data)
		var sheets: Dictionary = kit["sheets"]
		sheets[_key_of(marks, REST_OF_SKIN)] = _sheet(data)
		_held_of(kit, data, marks)
	return kit


## Lance `prepare` dans un fil, dès que la peau est là et avant que le corps soit posé. Rend un
## billet : `ready` devient vrai quand `dress` n'aura plus qu'à servir. `with_mesh` faux si les os
## des sommets seront réécrits d'ici là (`VeilRig.add_bones`, corps ailés) : le maillage se fait
## alors dans `dress`. L'appelant peut remplacer un tableau de `data`, pas écrire dedans.
static func prepare_ahead(data: Dictionary, look: Dictionary, with_mesh := true) -> Dictionary:
	if data.is_empty() or _closing:
		return {"ready": true}
	var marks := _marks(data)
	var key := _key_of(marks, SHAPE)
	var wanted := _key_of(marks, REST_OF_SKIN) if with_mesh else []
	var known: Dictionary = _kits.get(key, {})
	if not known.is_empty() and (not with_mesh or known["meshes"].has(wanted)):
		_keep(key, known)
		return {"ready": true}
	# Un groupe naît d'un coup : une seule préparation pour tous.
	for ticket: Dictionary in _preparing.values():
		if ticket["key"] == key and ticket["wanted"] == wanted:
			return ticket
	_watch_exit()
	# Le fil a son dictionnaire : `add_bones` y remplace `bones` dans celui de l'appelant.
	data = data.duplicate()
	var made := {"ready": false, "key": key, "wanted": wanted, "task": -1}
	# Prioritaire : les semis de duvet, longs, passent après.
	made["task"] = WorkerThreadPool.add_task(
		func() -> void:
			var kit := prepare(data, look, with_mesh)
			if not _closing:
				_prepared.call_deferred(made, kit),
		true,
		"LivingSkin.prepare"
	)
	_preparing[made["task"]] = made
	return made


## Pour un appelant déjà dans un fil : prépare ici, et range au retour sur le fil principal.
static func prepare_here(data: Dictionary, look: Dictionary) -> void:
	_store.call_deferred(_key_of(_marks(data), SHAPE), prepare(data, look))


static func _prepared(ticket: Dictionary, kit: Dictionary) -> void:
	if not _preparing.erase(ticket["task"]):
		return
	WorkerThreadPool.wait_for_task_completion(ticket["task"])
	_store(ticket["key"], kit)
	ticket["ready"] = true


## Range un lot préparé ailleurs, et monte ses maillages ; si cette peau a déjà un lot, il est
## complété. Sur le fil principal seul ; rien à la fermeture.
static func _store(key: Array, kit: Dictionary) -> void:
	if _closing:
		return
	var known: Dictionary = _kits.get(key, {})
	var done: Dictionary = known.get("meshes", {})
	var sheets: Dictionary = kit["sheets"]
	for mark: Array in sheets:
		if not done.has(mark):
			kit["meshes"][mark] = _surface(sheets[mark])
	# Les tableaux sont dans le maillage : les garder doublerait la mémoire.
	sheets.clear()
	if not known.is_empty():
		for part: String in ["spots", "meshes", "held"]:
			(known[part] as Dictionary).merge(kit[part])
		kit = known
	_keep(key, kit)


## Empreinte de chaque tableau de la peau.
static func _marks(data: Dictionary) -> Dictionary:
	var marks := {}
	for name in SHAPE + REST_OF_SKIN:
		marks[name] = hash(data.get(name))
	return marks


static func _key_of(marks: Dictionary, names: Array[String]) -> Array:
	return names.map(func(name: String) -> int: return marks[name])


## Le lot de cette peau : gardé, ou préparé ici et gardé.
static func _kit_of(data: Dictionary, look: Dictionary, marks: Dictionary) -> Dictionary:
	var key := _key_of(marks, SHAPE)
	var kit: Dictionary = _kits.get(key, {})
	if kit.is_empty():
		kit = prepare(data, look, false)
	_keep(key, kit)
	return kit


static func _keep(key: Array, kit: Dictionary) -> void:
	if _closing:
		return
	_watch_exit()
	_kits.erase(key)
	if _kits.size() >= KITS_KEPT:
		_kits.erase(_kits.keys()[0])
	_kits[key] = kit


## Le maillage de cette peau. Un lot en a deux ou trois au plus : l'éditeur range la pousse dans
## `life`, `VeilRig.add_bones` réécrit `bones`.
static func _mesh_of(kit: Dictionary, data: Dictionary, marks: Dictionary) -> ArrayMesh:
	var key := _key_of(marks, REST_OF_SKIN)
	var meshes: Dictionary = kit["meshes"]
	if not meshes.has(key):
		meshes[key] = _surface(_sheet(data))
	return meshes[key]


## Autour d'un œil au repos : [sommet le plus proche, attributs cuits à moins de `reach`].
static func _spot(kit: Dictionary, data: Dictionary, at: Vector3, reach: float) -> Array:
	var key := [at, reach]
	var spots: Dictionary = kit["spots"]
	if not spots.has(key):
		var near: int = Organs.nearest_of(kit["grid"], data["vertices"], at)
		var inside: PackedInt32Array = Organs.within(kit["grid"], data["vertices"], at, reach)
		if inside.is_empty():
			inside = PackedInt32Array([near])
		var coat := _coat_around(data, inside)
		spots[key] = [near, coat, _dorsal_slope(data, inside, at, coat.y)]
	return spots[key]


## Os et poids que lit le shader : un os de rang `SHADER_BONES` ou plus y vaut 0, sans poids. En Rust
## sur le fil principal ; dans un fil, où le pont ne s'appelle pas, et sans cette fonction, la boucle.
static func _shader_bones(bones: PackedInt32Array, weights: PackedFloat32Array) -> Dictionary:
	if (
		OS.get_thread_caller_id() == OS.get_main_thread_id()
		and ClassDB.class_has_method("CreatureBody", "shader_bones")
	):
		return ClassDB.class_call_static(
			"CreatureBody", "shader_bones", bones, weights, SHADER_BONES
		)
	var held := PackedFloat32Array(Array(bones))
	var pull := weights.duplicate()
	for k in held.size():
		if held[k] >= SHADER_BONES:
			held[k] = 0.0
			pull[k] = 0.0
	return {"held": held, "pull": pull}


## Ce que `_surface` demande : [tableaux, niveaux de détail]. Peut tourner dans un fil.
static func _sheet(data: Dictionary) -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = data["vertices"]
	arrays[Mesh.ARRAY_NORMAL] = data["normals"]
	arrays[Mesh.ARRAY_TEX_UV] = data["life"]
	arrays[Mesh.ARRAY_TEX_UV2] = data["muscle"]
	arrays[Mesh.ARRAY_CUSTOM0] = data["rest"]
	arrays[Mesh.ARRAY_CUSTOM1] = data["coat"]
	# Les os et leurs poids, lisibles par le shader ; les os de rendu des voiles ne tremblent pas.
	var told := _shader_bones(data["bones"], data["weights"])
	arrays[Mesh.ARRAY_CUSTOM2] = told["held"]
	arrays[Mesh.ARRAY_CUSTOM3] = told["pull"]
	arrays[Mesh.ARRAY_BONES] = data["bones"]
	arrays[Mesh.ARRAY_WEIGHTS] = data["weights"]
	arrays[Mesh.ARRAY_INDEX] = data["indices"]
	return [arrays, data.get("lods", {})]


## Le maillage de peau de ces tableaux. Sur le fil principal seul : il parle au rendu (`Fur.woven`).
static func _surface(sheet: Array) -> ArrayMesh:
	var arrays: Array = sheet[0]
	var lods: Dictionary = sheet[1]
	var format := (
		(Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
		| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)
		| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT)
	)
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods, format)
	return surface


func _add_eyes(eyes: Array, head: int, look: Dictionary) -> void:
	# Les yeux de la recette d'abord : si le tableau déborde, ce sont les petits qui manquent.
	for eye: Dictionary in eyes:
		var at: Vector3 = eye["center"]
		_orbits.append(Vector4(at.x, at.y, at.z, eye["radius"]))
	_organs.hoods(_material, eyes, MAX_ORBITS)
	var ball := _ball(0)
	var colors: Dictionary = look["eye"].duplicate()
	if str(look.get("organs", "")) == "hunter":
		# La chasseuse guette : fente verticale et tapis rouge-orangé.
		colors["pupil"] = Vector2(0.09, 0.52)
		colors["shine"] = 0.55
		colors["shine_tone"] = Color(1.0, 0.45, 0.12)
	for rank in eyes.size():
		var eye: Dictionary = eyes[rank]
		# Le regard part un peu vers l'avant.
		var out: Vector3 = (eye["out"] + eye["forward"] * 0.18).normalized()
		var r := float(eye["radius"])
		# L'os qui porte cet œil ; un pont plus ancien ne le dit pas : la tête.
		var bone := int(eye.get("bone", head))
		# Une paupière qui se ferme de côté reste à la coque.
		var shelled: bool = colors.has("lid_side") or look.has("lid_shell")
		var hooded := rank < MAX_ORBITS and not shelled and _organs.has_hood(bone)
		_eyeball(
			ball,
			bone,
			eye["center"],
			out,
			eye["up"],
			r * look.get("eye_scale", 1.0),
			look,
			colors,
			false,
			rank if hooded else -1
		)
		# Yeux en plus : [vers l'arrière, vers le haut, taille], en rayons de l'œil principal.
		for more: Array in look.get("more_eyes", []):
			var guess: Vector3 = (
				eye["center"] - eye["forward"] * r * more[0] + eye["up"] * r * more[1]
			)
			var i := _organs.nearest(guess + out * r * 0.5)
			var size: float = r * more[2]
			var normal := _organs.normal(i)
			var place := _eyeball(
				ball,
				bone,
				_organs.point(i) - normal * size * 0.6,
				normal,
				eye["up"],
				size,
				look,
				look.get("more_eye", colors),
				true
			)
			_orbits.append(Vector4(place.x, place.y, place.z, size))


## La sphère des yeux à la finesse `cut` (rang dans `GLOBE_CUTS`).
static func _ball(cut: int) -> SphereMesh:
	if _balls.is_empty():
		for size in GLOBE_CUTS:
			var ball := SphereMesh.new()
			ball.radius = 1.0
			ball.height = 2.0
			ball.radial_segments = size.x
			ball.rings = size.y
			_balls.append(ball)
			# Flèche de la corde, autour de l'axe puis d'un pôle à l'autre.
			var around := 1.0 - cos(PI / size.x)
			var along := 1.0 - cos(PI / (2.0 * (size.y + 1)))
			_ball_slip.append(maxf(around, along))
	return _balls[cut]


## Règle la finesse de chaque globe sur ce que la caméra peut en voir : `pixels` est la hauteur
## de l'image, en pixels réellement calculés. Le maillage ne change qu'en franchissant une borne.
func sight(camera: Camera3D, pixels: float) -> void:
	if fine_globes or _globes.is_empty() or camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
		return
	var eye := camera.global_position
	# Pixels par mètre, à un mètre de la caméra.
	var scale := pixels / (2.0 * tan(deg_to_rad(camera.fov) * 0.5))
	for i in _globes.size():
		var globe := _globes[i]
		var frame := globe.global_transform
		var radius := frame.basis.x.length()
		var away := maxf(eye.distance_to(frame.origin) - radius, 0.05)
		# Écart à l'écran d'une sphère dont la flèche vaut un rayon.
		var shown := radius * scale / away
		var cut := _globe_cut[i]
		while cut > 0 and _ball_slip[cut] * shown > GLOBE_SLIP:
			cut -= 1
		while cut + 1 < _balls.size() and _ball_slip[cut + 1] * shown < GLOBE_SLIP * GLOBE_CALM:
			cut += 1
		if cut != _globe_cut[i]:
			_globe_cut[i] = cut
			globe.mesh = _balls[cut]
		if _globe_sunk[i] == 0:
			continue
		var shaded := globe.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if shaded != (shown > GLOBE_SHADE * (GLOBE_CALM if shaded else 1.0)):
			globe.cast_shadow = (
				GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if shaded
				else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			)


## Pose un globe et ses paupières sur l'os `bone` ; rend la place du globe au repos.
func _eyeball(
	ball: Mesh,
	bone: int,
	center: Vector3,
	out: Vector3,
	up: Vector3,
	radius: float,
	look: Dictionary,
	colors: Dictionary,
	still := false,
	hood := -1
) -> Vector3:
	var iris := ShaderMaterial.new()
	iris.shader = EYE
	for key: String in colors:
		iris.set_shader_parameter(key, colors[key])
	if still:
		for key: String in ["iris_inner", "iris_outer"]:
			iris.set_shader_parameter(key, (colors[key] as Color).darkened(0.4))
	var side := up.cross(out).normalized()
	var turn := Basis(side, out.cross(side), out).scaled(Vector3.ONE * radius)
	# Enfoncé dans l'orbite : la peau et l'arcade le recouvrent en partie.
	# Un globe qui dépasse de la peau s'enfonce davantage : on ne voit pas une bille posée.
	var spot := _spot(_kit, _data, center, radius * 2.2)
	var under: int = spot[0]
	var proud := (center - _organs.point(under)).dot(_organs.normal(under))
	var sink := clampf(proud + radius * 0.45, radius * 0.14, radius * 0.75)
	var place := Transform3D(turn, center - out * sink)
	var node := MeshInstance3D.new()
	node.mesh = ball
	node.material_override = iris
	_organs.pin(node, bone, place)
	_globes.append(node)
	_globe_cut.append(0)
	_globe_sunk.append(int(bone == int(_data["head"]) and proud - sink < 0.0))
	var cover := iris.duplicate() as ShaderMaterial
	cover.set_shader_parameter("shell", 1.0)
	for part: ShaderMaterial in [iris, cover]:
		part.set_shader_parameter("hooded", float(hood >= 0))
	# La paupière porte la peau : mêmes réglages, mêmes attributs que la joue autour.
	for key: String in look["skin"]:
		cover.set_shader_parameter(key, look["skin"][key])
	cover.set_shader_parameter("mouth", _mouth)
	cover.set_shader_parameter("coat_here", spot[1])
	cover.set_shader_parameter("dorsal_slope", spot[2])
	cover.set_shader_parameter("rest_place", place)
	var lids := MeshInstance3D.new()
	lids.mesh = ball
	lids.material_override = cover
	lids.visibility_range_end = 40.0
	# Son ombre ne dessinait qu'un trait noir autour de l'œil.
	lids.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_organs.pin(lids, bone, place)
	_organs.eye(iris, cover, still, hood, bone)
	return place.origin


## Le semis du duvet de cette peau, partagé par tous les corps qui ont la même : `mesh`, vide tant
## qu'il n'est pas fini. Le premier se sème dans un fil à part : les corps restent nus une à deux
## secondes, puis `skin` le porte s'il est assez près.
static func _plant(
	skin: Node, data: Dictionary, map: Dictionary, longest: float, marks: Dictionary
) -> Dictionary:
	var key := [longest]
	var seen := {}
	for name: String in Fur.SOWN:
		# Une clé due se lit sans détour : absente, elle se dit au journal.
		seen[name] = data[name] if Fur.SOWN[name] == null else data.get(name, Fur.SOWN[name])
		# `life` reste hors de la clé : l'éditeur y range la pousse, qui ne change rien aux touffes.
		if name != "life":
			key.append(marks[name] if marks.has(name) else hash(seen[name]))
	if _downs.has(key):
		var known: Dictionary = _downs[key]
		if known["mesh"] == null:
			known["bare"].append(weakref(skin))
		return known
	if _downs.size() >= DOWNS_KEPT:
		_downs.erase(_downs.keys()[0])
	var job := {"mesh": null, "bare": [weakref(skin)], "task": -1}
	_downs[key] = job
	_watch_exit()
	# L'appelant garde le droit d'écrire dans `data` : le fil ne lit que ses propres copies.
	seen["eyes"] = (data["eyes"] as Array).duplicate(true)
	job["task"] = WorkerThreadPool.add_task(
		func() -> void:
			var tufts := Fur.sow(seen, map, longest)
			if not _closing:
				_planted.call_deferred(job, tufts)
	)
	_sowing[job["task"]] = true
	return job


## Le semis est fini : son maillage se monte ici, sur le fil principal. Rien à la fermeture.
static func _planted(job: Dictionary, tufts: Array) -> void:
	if _closing or not _sowing.erase(job["task"]):
		return
	WorkerThreadPool.wait_for_task_completion(job["task"])
	job["mesh"] = Fur.woven(tufts)
	for held: WeakRef in job["bare"]:
		var skin: Object = held.get_ref()
		if skin != null:
			skin.call("_wear_down")
	job["bare"] = []


static func _watch_exit() -> void:
	if not _watched_exit:
		_watched_exit = true
		(Engine.get_main_loop() as SceneTree).root.tree_exiting.connect(_close)


## À la fermeture : attend les fils en cours, semis coupés court, tant que ce script existe encore.
## Aucun de ces fils ne doit demander quoi que ce soit au rendu : le fil principal, arrêté ici, ne
## lui répondrait plus.
static func _close() -> void:
	_closing = true
	Fur.close()
	for task: int in _sowing:
		WorkerThreadPool.wait_for_task_completion(task)
	for task: int in _preparing:
		WorkerThreadPool.wait_for_task_completion(task)
	_sowing.clear()
	_preparing.clear()
	_downs.clear()
	_kits.clear()
	_puff_quad = null
	_puff_fade = null
	_puff_swell = null


## Vrai quand aucun duvet n'est en cours de semis : à attendre avant une photo.
static func down_ready() -> bool:
	return _sowing.is_empty()


## Moyenne des attributs cuits de la peau sur les sommets `inside`, additionnés dans leur ordre : la
## moyenne garde ses arrondis.
static func _coat_around(data: Dictionary, inside: PackedInt32Array) -> Vector4:
	var coat: PackedFloat32Array = data["coat"]
	var sum := Vector4.ZERO
	for i in inside:
		sum += Vector4(coat[i * 4], coat[i * 4 + 1], coat[i * 4 + 2], coat[i * 4 + 3])
	return sum / inside.size()


## De combien la hauteur sur le corps (`coat`, y) change par mètre autour de `at`, dont `mean` est la moyenne.
static func _dorsal_slope(
	data: Dictionary, inside: PackedInt32Array, at: Vector3, mean: float
) -> Vector3:
	var coat: PackedFloat32Array = data["coat"]
	var points: PackedVector3Array = data["vertices"]
	var sum := Vector3.ZERO
	var spread := 0.0
	for i in inside:
		var off := points[i] - at
		sum += off * (coat[i * 4 + 1] - mean)
		spread += off.length_squared()
	# Des points étalés sur une calotte : deux directions sur trois portent l'écart.
	return sum * 2.0 / maxf(spread, 1e-9)


## Siphon (centre au repos, rayon) si deux yeux au moins sont au bout d'os portés par la tête.
func _siphon(data: Dictionary, plan: RefCounted) -> Vector4:
	var mouth: Vector4 = data["mouth"]
	var nostril: Vector4 = data["nostril"]
	if plan == null or mouth.z <= 0.0 or nostril.w <= 0.0:
		return Vector4.ZERO
	var head := int(data["head"])
	var stalked := 0
	for eye: Dictionary in data["eyes"]:
		for bone: Variant in plan.bones:
			if bone.parent == head and bone.tail.distance_to(eye["center"]) < eye["radius"] * 1.5:
				stalked += 1
				break
	if stalked < 2:
		return Vector4.ZERO
	var height := (mouth.y + nostril.y) * 0.5
	return Vector4(0.0, height, mouth.x, (nostril.y - mouth.y) * 1.3)


## La volute, son fondu et son gonflement : les mêmes pour tous les corps.
static func _brew() -> void:
	if _puff_quad != null:
		return
	_watch_exit()
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	soft.gradient = Gradient.new()
	soft.gradient.set_color(0, Color(1, 1, 1, 0.75))
	soft.gradient.set_color(1, Color(1, 1, 1, 0))
	soft.gradient.add_point(0.45, Color(1, 1, 1, 0.35))
	var mist := StandardMaterial3D.new()
	mist.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mist.vertex_color_use_as_albedo = true
	mist.albedo_texture = soft
	mist.backlight_enabled = true
	mist.backlight = Color(0.6, 0.6, 0.6)
	_puff_quad = QuadMesh.new()
	_puff_quad.material = mist
	_puff_fade = Gradient.new()
	_puff_fade.set_color(0, Color(0.92, 0.94, 0.97, 0.0))
	_puff_fade.set_color(1, Color(0.92, 0.94, 0.97, 0.0))
	_puff_fade.add_point(0.18, Color(0.92, 0.94, 0.97, 1.0))
	_puff_swell = Curve.new()
	_puff_swell.add_point(Vector2(0.0, 0.25))
	_puff_swell.add_point(Vector2(1.0, 1.0))
	mist.billboard_keep_scale = true
	# Pas d'arête là où une volute traverse le museau.
	mist.proximity_fade_enabled = true
	mist.proximity_fade_distance = 0.06


## La buée des narines : une bouffée par expiration, lâchée d'un coup puis laissée dans l'air,
## où elle gonfle et s'efface derrière le corps qui avance.
func _add_puff(nostril: Vector4, head: int) -> void:
	if nostril.w <= 0.0:
		return
	_brew()
	for i in 2:
		var puff := _puff_emitter(nostril)
		_organs.pin(puff, head, Transform3D(Basis(), Vector3(0, nostril.y, nostril.z + nostril.w)))
		_puffs.append(puff)


func _puff_emitter(nostril: Vector4) -> CPUParticles3D:
	var puff := CPUParticles3D.new()
	puff.mesh = _puff_quad
	puff.emitting = false
	puff.one_shot = true
	puff.amount = 12
	puff.lifetime = 1.3
	puff.explosiveness = 0.93
	puff.randomness = 0.3
	puff.local_coords = false
	puff.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	puff.emission_points = PackedVector3Array([Vector3(nostril.x, 0, 0), Vector3(-nostril.x, 0, 0)])
	puff.direction = Vector3(0.0, -0.35, 1.0)
	puff.spread = 13.0
	puff.damping_min = 0.6
	puff.damping_max = 1.0
	puff.gravity = Vector3(0.0, 0.12, 0.0)
	puff.color_ramp = _puff_fade
	puff.scale_amount_curve = _puff_swell
	puff.visibility_range_end = 15.0
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return puff


## `exhaling` : le corps rend son souffle. `cold` de 0 à 1 ; `winded` de 0 à 1, l'effort récent.
func exhale(exhaling: bool, cold: float, winded: float) -> void:
	var starts := exhaling and not _exhaled
	_exhaled = exhaling
	if _puffs.is_empty() or not starts or cold <= 0.02 or not _puffs[0].is_inside_tree():
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null or camera.global_position.distance_to(_puffs[0].global_position) > 15.0:
		return
	_turn = 1 - _turn
	var puff := _puffs[_turn]
	var size := _puff_size * lerpf(1.0, 1.4, winded)
	puff.scale_amount_min = size * 0.7
	puff.scale_amount_max = size * 1.4
	puff.initial_velocity_min = lerpf(0.3, 0.6, winded)
	puff.initial_velocity_max = lerpf(0.8, 1.3, winded)
	puff.color = Color(1, 1, 1, clampf(cold * lerpf(0.5, 0.65, winded), 0.0, 0.65))
	puff.restart()
