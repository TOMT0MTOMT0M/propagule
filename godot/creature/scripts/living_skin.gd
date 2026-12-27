extends MeshInstance3D
## La peau d'une créature qui bouge : maillage pondéré de `creature_mesh`, matière de
## `skin.gdshader`, yeux portés par la tête, duvet qui suit les os. La position de repos reste
## dans CUSTOM0 : écailles et plis sont collés au corps.

const SKIN := preload("res://creature/shaders/skin.gdshader")
const EYE := preload("res://creature/shaders/eye.gdshader")
const DOWN := preload("res://creature/shaders/down.gdshader")
const Organs := preload("res://creature/scripts/organs_heritage.gd")
const Cuticle := preload("res://creature/scripts/cuticle.gd")
const STRAND_STEPS := 4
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
## Les duvets déjà semés, un par espèce : planter les brins prend plus d'une seconde.
const DOWNS_KEPT := 16
## Le duvet ne se dessine que sous `down_range`. Sa maille, elle, n'est posée qu'à moins de
## `DOWN_ON` mètres au-delà, et retirée passé `DOWN_OFF` : le moteur garde par corps une copie
## animée de chaque brin, en mémoire vidéo, même hors de portée.
const DOWN_ON := 10.0
const DOWN_OFF := 20.0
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
var _skeleton: Skeleton3D
var _jaw_bone := -1
var _gape := 0.0
var _jaw_said := Vector2.ZERO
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
	_data = data
	_kit = _kit_of(data, look, marks)
	mesh = _mesh_of(_kit, data, marks)
	lod_bias = LEVEL_BIAS
	var binds := skeleton.create_skin_from_rest_transforms()
	_bind(self, binds, skeleton)
	if plan != null:
		_material.set_shader_parameter("joint_reach", plan.hip_height * 0.19)
		_material.set_shader_parameter("ray_at", _ray_bones(plan))
		_puff_size = plan.hip_height * 0.28
	_organs = Organs.new()
	_organs.wear(look["skin"])
	skeleton.add_child(_organs)
	_organs.setup(data, _kit["grid"], skeleton, binds, look.get("mast_face", true))
	_mouth = data["mouth"]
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
		_down_job = _plant(self, data, look["down"], minf(look["down_length"], 0.065), marks)
		down.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var fluff := ShaderMaterial.new()
		fluff.shader = DOWN
		# Le pied du brin prend la couleur de la peau : il n'y a pas de poil posé dessus.
		var hide: Color = look["skin"].get("color_base", look["down_root"])
		fluff.set_shader_parameter("root_color", (look["down_root"] as Color).lerp(hide, 0.7))
		fluff.set_shader_parameter(
			"tip_color", (look["down_tip"] as Color).lerp(hide, 0.3).lightened(0.06)
		)
		_fluff = fluff
		down.material_override = fluff
		skeleton.add_child(down)
		_bind(down, binds, skeleton)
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
	_material.set_shader_parameter("water_y", maxf(water, -1e9))
	_material.set_shader_parameter("squash", squash)
	_material.set_shader_parameter("jolt", jolt)
	if _fluff != null:
		_fluff.set_shader_parameter("squash", squash)
		_fluff.set_shader_parameter("flow", air)
		_fluff.set_shader_parameter("jolt", jolt.x)


## Retard des chairs et flexion des articulations, os par os (`locomotion/soft_flesh.gd`).
func wobble(lag: PackedVector4Array, near: PackedVector4Array, far: PackedVector4Array) -> void:
	_material.set_shader_parameter("lag", lag)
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
	var hinge := Vector3(0.0, _mouth.y + _mouth.w * back, _mouth.x - back)
	_material.set_shader_parameter("jaw_hinge", turn * hinge)
	_material.set_shader_parameter("jaw_axis", (turn.basis * Vector3.RIGHT).normalized())
	# Décalage : un dixième de la longueur de bouche au plus.
	_material.set_shader_parameter("jaw", Vector2(open * _gape, side * _mouth.z * 0.1))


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


## Force des lueurs du corps, de 0 à 1.
func vigor(value: float) -> void:
	_organs.vigor(value)


func call_out() -> void:
	alarm = 1.0
	_organs.call_out()


func startle(amount: float) -> void:
	alarm = maxf(alarm, amount)


func _bind(node: MeshInstance3D, binds: Skin, skeleton: Skeleton3D) -> void:
	node.skin = binds
	node.skeleton = node.get_path_to(skeleton)
	node.custom_aabb = AABB(Vector3(-4, -2, -4), Vector3(8, 6, 8))


# --- Ce qu'une espèce partage ---


## Tout ce que `dress` calcule sur la peau seule. Ni scène ni mémoire commune : peut tourner dans un
## fil. `grid` : ses sommets par case ; `spots` : ce que porte la peau autour de chaque œil ;
## `meshes` : le maillage, par empreinte (vide sans `with_mesh`).
static func prepare(data: Dictionary, look: Dictionary, with_mesh := true) -> Dictionary:
	var kit := {"grid": Organs.sort_points(data["vertices"]), "spots": {}, "meshes": {}}
	for eye: Dictionary in data["eyes"]:
		var radius: float = float(eye["radius"]) * look.get("eye_scale", 1.0)
		_spot(kit, data, eye["center"], radius * 2.2)
	if with_mesh:
		_mesh_of(kit, data, _marks(data))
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


## Range un lot préparé ailleurs ; si cette peau en a déjà un, il est complété.
static func _store(key: Array, kit: Dictionary) -> void:
	var known: Dictionary = _kits.get(key, {})
	if not known.is_empty():
		for part: String in ["spots", "meshes"]:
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
		meshes[key] = _surface(data)
	return meshes[key]


## Autour d'un œil au repos : [sommet le plus proche, attributs cuits à moins de `reach`].
static func _spot(kit: Dictionary, data: Dictionary, at: Vector3, reach: float) -> Array:
	var key := [at, reach]
	var spots: Dictionary = kit["spots"]
	if not spots.has(key):
		var near: int = Organs.nearest_of(kit["grid"], data["vertices"], at)
		spots[key] = [near, _coat_around(kit["grid"], data, at, reach, near)]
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


static func _surface(data: Dictionary) -> ArrayMesh:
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
	var format := (
		(Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
		| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT)
		| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT)
	)
	var surface := ArrayMesh.new()
	surface.add_surface_from_arrays(
		Mesh.PRIMITIVE_TRIANGLES, arrays, [], data.get("lods", {}), format
	)
	return surface


func _add_eyes(eyes: Array, head: int, look: Dictionary) -> void:
	# Les yeux de la recette d'abord : si le tableau déborde, ce sont les petits qui manquent.
	for eye: Dictionary in eyes:
		var at: Vector3 = eye["center"]
		_orbits.append(Vector4(at.x, at.y, at.z, eye["radius"]))
	var ball := _ball(0)
	var colors: Dictionary = look["eye"].duplicate()
	if str(look.get("organs", "")) == "hunter":
		# La chasseuse guette : fente verticale et tapis rouge-orangé.
		colors["pupil"] = Vector2(0.09, 0.52)
		colors["shine"] = 0.55
		colors["shine_tone"] = Color(1.0, 0.45, 0.12)
	for eye: Dictionary in eyes:
		# Le regard part un peu vers l'avant.
		var out: Vector3 = (eye["out"] + eye["forward"] * 0.18).normalized()
		var r := float(eye["radius"])
		# L'os qui porte cet œil ; un pont plus ancien ne le dit pas : la tête.
		var bone := int(eye.get("bone", head))
		_eyeball(
			ball, bone, eye["center"], out, eye["up"], r * look.get("eye_scale", 1.0), look, colors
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
	still := false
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
	var cover := iris.duplicate() as ShaderMaterial
	cover.set_shader_parameter("shell", 1.0)
	# La paupière porte la peau : mêmes réglages, mêmes attributs que la joue autour.
	for key: String in look["skin"]:
		cover.set_shader_parameter(key, look["skin"][key])
	cover.set_shader_parameter("mouth", _mouth)
	cover.set_shader_parameter("coat_here", spot[1])
	cover.set_shader_parameter("rest_place", place)
	var lids := MeshInstance3D.new()
	lids.mesh = ball
	lids.material_override = cover
	lids.visibility_range_end = 40.0
	# Son ombre ne dessinait qu'un trait noir autour de l'œil.
	lids.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_organs.pin(lids, bone, place)
	_organs.eye(iris, cover, still)
	return place.origin


## Le semis du duvet de cette peau, partagé par tous les corps qui ont la même : `mesh`, vide tant
## qu'il n'est pas fini. Le premier se sème et s'emballe dans un fil à part : les corps restent nus
## une à deux secondes, puis `skin` le porte s'il est assez près.
static func _plant(
	skin: Node, data: Dictionary, count: int, longest: float, marks: Dictionary
) -> Dictionary:
	var key := [count, longest]
	var seen := {}
	for name: String in [
		"vertices", "normals", "indices", "coat", "muscle", "bones", "weights", "eyes"
	]:
		seen[name] = data[name]
		key.append(marks[name] if marks.has(name) else hash(data[name]))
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
			var fluff := _down(seen, count, longest)
			if not _closing:
				_planted.call_deferred(job, fluff)
	)
	_sowing[job["task"]] = true
	return job


static func _planted(job: Dictionary, fluff: ArrayMesh) -> void:
	if not _sowing.erase(job["task"]):
		return
	WorkerThreadPool.wait_for_task_completion(job["task"])
	job["mesh"] = fluff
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
static func _close() -> void:
	_closing = true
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


## Duvet du dos et de la nuque, jamais sous le corps : là, la chair bouge sans les brins et ils
## flotteraient. Chaque brin est un ruban sans largeur, planté dans la peau (point, normale et
## attributs interpolés dans son triangle) et pondéré comme le sommet le plus proche.
static func _down(data: Dictionary, count: int, longest: float) -> ArrayMesh:
	var random := RandomNumberGenerator.new()
	random.seed = 11
	var points: PackedVector3Array = data["vertices"]
	var normals: PackedVector3Array = data["normals"]
	var coat: PackedFloat32Array = data["coat"]
	var skin_bones: PackedInt32Array = data["bones"]
	var skin_weights: PackedFloat32Array = data["weights"]
	var triangles: PackedInt32Array = data["indices"]
	var place := PackedVector3Array()
	var along := PackedVector3Array()
	var uv := PackedVector2Array()
	var tint := PackedVector2Array()
	var follow := PackedFloat32Array()
	var clumps := PackedFloat32Array()
	var muscle: PackedVector2Array = data["muscle"]
	var eyes: Array = data["eyes"]
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var indices := PackedInt32Array()
	var sweep := Vector3(0.0, -0.35, -1.0)
	var grown := 0
	for attempt in count * 8:
		if grown >= count or _closing:
			break
		var t := random.randi_range(0, triangles.size() / 3 - 1) * 3
		var u := random.randf()
		var v := random.randf()
		if u + v > 1.0:
			u = 1.0 - u
			v = 1.0 - v
		var share := Vector3(1.0 - u - v, u, v)
		var ia := triangles[t]
		var ib := triangles[t + 1]
		var ic := triangles[t + 2]
		var a := ia
		if share.y > share.x and share.y >= share.z:
			a = ib
		elif share.z > share.x and share.z > share.y:
			a = ic
		var dorsal := coat[ia * 4 + 1] * share.x + coat[ib * 4 + 1] * share.y
		dorsal += coat[ic * 4 + 1] * share.z
		# Ni sous le corps, ni sur les pieds et le museau, trop minces.
		var bare := smoothstep(0.45, 0.62, coat[a * 4 + 2])
		if dorsal < 0.55 or random.randf() > smoothstep(0.55, 0.95, dorsal) * (1.0 - bare):
			continue
		var root := points[ia] * share.x + points[ib] * share.y + points[ic] * share.z
		var out := (
			(normals[ia] * share.x + normals[ib] * share.y + normals[ic] * share.z).normalized()
		)
		var near_eye := false
		for eye: Dictionary in eyes:
			near_eye = near_eye or root.distance_to(eye["center"]) < float(eye["radius"]) * 5.0
		if near_eye:
			continue
		var jitter := Vector3(random.randfn(), random.randfn(), random.randfn()) * 0.28
		var up := (out + sweep * 0.55 + jitter * 0.6).normalized()
		var lean := sweep - up * sweep.dot(up)
		if lean.length() < 0.01:
			continue
		lean = lean.normalized()
		var length := (
			longest * lerpf(0.25, 0.85, pow(random.randf(), 2.0)) * lerpf(0.4, 1.1, dorsal)
		)
		root -= out * 0.006
		# Le cœur de la mèche mouillée : le centre d'une case de 4,5 cm.
		var clump := (root / 0.045).floor() * 0.045 + Vector3.ONE * 0.0225 - root
		var first := place.size()
		var tone := random.randf()
		for k in STRAND_STEPS + 1:
			var s := float(k) / STRAND_STEPS
			for side in 2:
				place.append(root + (up * s * 0.8 + lean * s * s * 0.8) * length)
				along.append((up * 0.8 + lean * s * 1.6).normalized())
				uv.append(Vector2(side, s))
				tint.append(Vector2(tone, length))
				follow.append_array([muscle[a].x, muscle[a].y, dorsal, 0.0])
				clumps.append_array([clump.x, clump.y, clump.z])
				bones.append_array(skin_bones.slice(a * 4, a * 4 + 4))
				weights.append_array(skin_weights.slice(a * 4, a * 4 + 4))
			if k < STRAND_STEPS:
				var at := first + k * 2
				indices.append_array([at, at + 1, at + 2, at + 1, at + 3, at + 2])
		grown += 1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = place
	arrays[Mesh.ARRAY_NORMAL] = along
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = tint
	arrays[Mesh.ARRAY_CUSTOM0] = follow
	arrays[Mesh.ARRAY_CUSTOM1] = clumps
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = indices
	var fluff := ArrayMesh.new()
	if place.is_empty():
		return fluff
	var format := (
		(Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		| (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	)
	fluff.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)
	return fluff


## Moyenne des attributs cuits de la peau à moins de `reach` d'un point du repos ; à défaut, ceux du
## sommet `near`. Additionnés dans l'ordre des sommets : la moyenne garde ses arrondis.
static func _coat_around(
	grid: Dictionary, data: Dictionary, at: Vector3, reach: float, near: int
) -> Vector4:
	var coat: PackedFloat32Array = data["coat"]
	var inside: PackedInt32Array = Organs.within(grid, data["vertices"], at, reach)
	if inside.is_empty():
		inside = PackedInt32Array([near])
	var sum := Vector4.ZERO
	for i in inside:
		sum += Vector4(coat[i * 4], coat[i * 4 + 1], coat[i * 4 + 2], coat[i * 4 + 3])
	return sum / inside.size()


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
