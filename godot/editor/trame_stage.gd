extends Node3D
## Le corps de la Trame dans l'eau de l'Étiage : créature vivante, champ de vue au sol, portée de
## la bouche, et l'appareil qui s'approche de la tête pendant le geste.

const Creature := preload("res://locomotion/creature.gd")
const Looks := preload("res://creature/scripts/skin_presets.gd")
const Membrane := preload("res://ui/membrane.gd")
const WATER := preload("res://editor/trame_water.gdshader")
## Mêmes valeurs que `shore_stage.gd` : le corps d'ici est celui de la rive.
const HEIR_SIZES: Array[float] = [1.0, 0.44, 0.42, 0.62]
const COAT := {
	"color_base": Color(0.47, 0.335, 0.115),
	"color_mark": Color(0.16, 0.095, 0.040),
	"color_belly": Color(0.74, 0.56, 0.32),
}
const KINDS: Array[String] = ["beater", "retort", "garner", "ember"]
const STARTING := {"beater": 152.0, "retort": 94.0, "garner": 72.0, "ember": 54.0}
const HAZE := Color(0.045, 0.135, 0.145)
## Corps gardés pour revenir sans attendre (cachés, à l'arrêt), celui à l'écran compris.
const KEPT := 8
## Corps calculés d'avance jamais montrés, au plus ; et calculs de peau lancés à la fois.
const SPARES := 4
const AT_ONCE := 3

## `creature.gd` traite à plein régime le corps que son parent désigne ainsi.
var player: Creature
var camera := Camera3D.new()
## Degrés ajoutés par le joueur à la prise de vue.
var yaw := 0.0
var pitch := 0.0
## 0 : corps entier, 1 : la bouche, 2 : les yeux.
var view := 0
## Le côté d'où regarder, +1 ou -1 : celui des lignes de trame.
var side := 1.0

var _wanted_recipe := PackedByteArray()
var _shown_recipe := PackedByteArray()
## Recette -> `Creature` : peau en calcul ou prête mais pas encore posée, hors de l'arbre.
var _spares := {}
## Recette -> `Creature` posée ; la plus récemment montrée est en dernier.
var _bodies := {}
var _ready_recipe := PackedByteArray()
var _family := 0
var _genes := {}
var _soil := ShaderMaterial.new()
var _fan_mesh := ImmediateMesh.new()
var _arc_mesh := ImmediateMesh.new()
var _span := 1.0
var _middle := Vector3(0.0, 0.3, 0.0)
var _head := Vector3(0.0, 0.5, 0.3)
var _head_size := 0.2
var _aim := Vector3.INF
var _far := 0.0
var _around := 50.0
var _above := 14.0
var _left := 0.0
var _bone_heads := PackedVector3Array()
var _bone_tails := PackedVector3Array()
var _veiled := PackedByteArray()


func _ready() -> void:
	_air()
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, 38.0, 0.0)
	sun.light_color = Color(1.0, 0.93, 0.80)
	sun.light_energy = 1.8
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 12.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 2.0
	add_child(sun)
	var back := DirectionalLight3D.new()
	back.rotation_degrees = Vector3(-18.0, -150.0, 0.0)
	back.light_color = Color(0.55, 0.85, 1.0)
	back.light_energy = 1.1
	add_child(back)
	var plane := PlaneMesh.new()
	plane.size = Vector2(60.0, 60.0)
	var ground := MeshInstance3D.new()
	ground.mesh = plane
	_soil.shader = WATER
	_soil.set_shader_parameter("ripple", 0.0 if Membrane.reduced else 1.0)
	ground.material_override = _soil
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 1.0, 60.0)
	shape.shape = box
	shape.position.y = -0.5
	var floor_body := StaticBody3D.new()
	floor_body.add_child(shape)
	add_child(floor_body)
	for mesh: ImmediateMesh in [_fan_mesh, _arc_mesh]:
		var node := MeshInstance3D.new()
		node.mesh = mesh
		var paint := StandardMaterial3D.new()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		paint.vertex_color_use_as_albedo = true
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED
		node.material_override = paint
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	_dust()
	camera.fov = 34.0
	camera.near = 0.05
	add_child(camera)


func _air() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = HAZE
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.45, 0.68, 0.70)
	environment.ambient_light_energy = 0.75
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.tonemap_exposure = 1.3
	environment.glow_enabled = true
	environment.glow_intensity = 0.15
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_light_color = HAZE
	environment.fog_depth_begin = 4.0
	environment.fog_depth_end = 14.0
	environment.fog_density = 1.0
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)


## La cellule donne la famille et les organes hérités, comme sur la rive.
func set_cell(cell: PackedByteArray) -> void:
	_family = CreatureBody.heir_family(cell)
	var sums := {}
	var bridge: RefCounted = ClassDB.instantiate("PropaguleBridge")
	for organelle: Dictionary in bridge.cell_organelles(cell):
		var kind: String = KINDS[organelle["kind"]]
		sums[kind] = sums.get(kind, 0.0) + float(organelle["size"]) * 255.0
	for kind in KINDS:
		_genes[kind] = sums[kind] / STARTING[kind] if sums.has(kind) else 1.0


## Le corps à montrer. La peau pousse dans un fil ; l'ancien corps reste jusque-là.
func wear(recipe: PackedByteArray) -> void:
	_wanted_recipe = recipe


## Calcule d'avance, sans le montrer, un corps que le joueur vise (survol, focus). Un seul calcul
## spéculatif à la fois, et jamais pendant qu'il attend le sien.
func prepare(recipe: PackedByteArray) -> void:
	if _bodies.has(recipe) or _spares.has(recipe) or not is_settled():
		return
	if _spares.values().all(func(c: Creature) -> bool: return c.is_grown()):
		_start(recipe)


## Vrai quand le corps à l'écran est celui demandé.
func is_settled() -> bool:
	return player != null and _shown_recipe == _wanted_recipe


## La pose d'un point donné dans le repère du corps au repos (pieds à y = 0), attaché à la tête.
func on_head(point: Vector3) -> Vector3:
	if player == null:
		return point
	var head: int = player.plan.head
	return player.rig.pose[head] * player.plan.bones[head].rest.affine_inverse() * point


## Comme `on_head`, mais le point suit l'os le plus proche de lui (la ligne de bouche descend le
## long du cou) ; `tuck` le rentre un peu vers cet os, pour qu'il reste sur la peau.
func on_body(point: Vector3, tuck: float) -> Vector3:
	if player == null:
		return point
	var best := player.plan.head
	var axis := point
	var closest := INF
	for i in _bone_heads.size():
		if _veiled[i] != 0:
			continue
		var on := Geometry3D.get_closest_point_to_segment(point, _bone_heads[i], _bone_tails[i])
		var gap := on.distance_squared_to(point)
		if gap < closest:
			closest = gap
			best = i
			axis = on
	var rest: Transform3D = player.plan.bones[best].rest
	return player.rig.pose[best] * rest.affine_inverse() * point.lerp(axis, tuck)


## Ce que la tête regarde ; `Vector3.INF` : rien.
func look_toward(point: Vector3) -> void:
	_aim = point


func _process(delta: float) -> void:
	_grow()
	if player != null:
		player.rig.look_target = _aim
		player.advance(delta)
		_follow(delta)


func _grow() -> void:
	if _wanted_recipe == _shown_recipe or _wanted_recipe.is_empty():
		return
	if _bodies.has(_wanted_recipe):
		_show(_wanted_recipe, _bodies[_wanted_recipe])
		return
	if not _spares.has(_wanted_recipe):
		var busy := _spares.values().filter(func(c: Creature) -> bool: return not c.is_grown())
		if busy.size() < AT_ONCE and not _start(_wanted_recipe):
			_shown_recipe = _wanted_recipe
		return
	var made: Creature = _spares[_wanted_recipe]
	if not made.is_grown():
		return
	# La pose tient une image (0,3 s) : l'écran a d'abord le temps d'afficher le geste.
	if _ready_recipe != _wanted_recipe:
		_ready_recipe = _wanted_recipe
		return
	_ready_recipe = PackedByteArray()
	_spares.erase(_wanted_recipe)
	add_child(made)
	made.setup(Vector2.ZERO, 0.0)
	_show(_wanted_recipe, made)


func _start(recipe: PackedByteArray) -> bool:
	var made := Creature.new()
	if not made.grow(recipe, _coat()):
		_drop(made)
		return false
	_spares[recipe] = made
	for old: PackedByteArray in _spares.keys():
		if _spares.size() <= SPARES:
			break
		var spare: Creature = _spares[old]
		if old != _wanted_recipe and old != recipe and spare.is_grown():
			_drop(spare)
			_spares.erase(old)
	return true


func _show(recipe: PackedByteArray, body: Creature) -> void:
	if player != null:
		player.visible = false
		player.process_mode = Node.PROCESS_MODE_DISABLED
	body.visible = true
	body.process_mode = Node.PROCESS_MODE_INHERIT
	player = body
	_shown_recipe = recipe
	_bodies.erase(recipe)
	_bodies[recipe] = body
	while _bodies.size() > KEPT:
		var oldest: PackedByteArray = _bodies.keys()[0]
		_bodies[oldest].queue_free()
		_bodies.erase(oldest)
	_measure()


## Un corps jamais posé n'est dans aucun arbre : ses nœuds en attente se libèrent à la main.
static func _drop(body: Creature) -> void:
	for member: String in ["_skeleton", "_voice"]:
		var node: Node = body.get(member)
		if node != null and not node.is_inside_tree():
			node.free()
	body.free()


func _exit_tree() -> void:
	for spare: Creature in _spares.values():
		_drop(spare)
	_spares.clear()


func _coat() -> Dictionary:
	var look := Looks.walker(3 + _family)
	for key: String in Looks.SIZES:
		if look["skin"].has(key):
			look["skin"][key] *= HEIR_SIZES[_family]
	if look.has("down_length"):
		look["down_length"] *= HEIR_SIZES[_family]
	look["heritage"] = _genes
	if _family == 2:
		look["skin"].merge(COAT, true)
		look["down_root"] = Color(0.20, 0.11, 0.035)
		look["down_tip"] = Color(0.72, 0.54, 0.24)
	return look


## Les mesures de la prise de vue, sur le corps posé : les voiles repliées ne comptent pas.
func _measure() -> void:
	var bones: Dictionary = player.body.bones()
	var box := AABB()
	var first := true
	for i in bones["head"].size():
		if bones["veil"][i] != 0:
			continue
		for point: Vector3 in [bones["head"][i], bones["tail"][i]]:
			box = AABB(point, Vector3.ZERO) if first else box.expand(point)
			first = false
	_bone_heads = bones["head"]
	_bone_tails = bones["tail"]
	_veiled = bones["veil"]
	_span = maxf(box.get_longest_axis_size(), 0.2)
	_middle = box.get_center()
	var head: int = player.plan.head
	_head_size = maxf(player.plan.bones[head].length(), _span * 0.1)
	_head = (bones["head"][head] + bones["tail"][head]) * 0.5
	if _far == 0.0:
		_far = _span * 2.3
	_soil.set_shader_parameter("scale", clampf(_span, 0.4, 2.5))
	print("TRAME: body span %.2f head %.2f" % [_span, _head_size])


func _follow(delta: float) -> void:
	# [recul, tour depuis l'avant, hauteur] en mètres et degrés ; puis de combien de pixels (à
	# 1080p) le point visé est poussé à gauche du centre, pour que « Ses sens » ne morde pas.
	var shot := [_span * 3.05, 52.0, 17.0]
	var target := _middle
	var left := 150.0
	if view == 1:
		shot = [_head_size * 10.5, 74.0, 5.0]
		target = on_head(_head) + Vector3.DOWN * _head_size * 0.2
		left = 250.0
	elif view == 2:
		shot = [_head_size * 11.5, 44.0, 24.0]
		target = on_head(_head)
		left = 250.0
	var blend := 1.0 if Membrane.reduced else 1.0 - exp(-delta * 7.0)
	_far = lerpf(_far, shot[0], blend)
	_around = lerpf(_around, shot[1] * side + yaw, blend)
	_above = lerpf(_above, clampf(shot[2] + pitch, -5.0, 80.0), blend)
	var way := Vector3(0.0, 0.0, 1.0)
	way = way.rotated(Vector3.RIGHT, -deg_to_rad(_above)).rotated(Vector3.UP, deg_to_rad(_around))
	var at := target + way * _far
	at.y = maxf(at.y, 0.06)
	camera.position = at
	camera.look_at(target)
	_left = lerpf(_left, left, blend)
	# La caméra glisse de côté sans tourner : la scène part d'autant vers la gauche.
	var per_pixel := 2.0 * _far * tan(deg_to_rad(camera.fov) * 0.5) / 1080.0
	# Et vers le haut : les pattes restent au-dessus de la barre d'étoffe.
	camera.position += (camera.basis.x * _left - camera.basis.y * 45.0) * per_pixel


## Le champ de vue au sol : jaune vu, plus vif vu des deux yeux, rien derrière. Radians.
func show_field(field: float, overlap: float, on: bool) -> void:
	_fan_mesh.clear_surfaces()
	if not on or player == null:
		return
	var reach := _span * 1.5
	var inner := _span * 0.45
	_fan_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_sector(_fan_mesh, -field * 0.5, -overlap * 0.5, inner, reach, Color(Membrane.GOAL, 0.012))
	_sector(_fan_mesh, -overlap * 0.5, overlap * 0.5, inner, reach, Color(Membrane.GOAL, 0.04))
	_sector(_fan_mesh, overlap * 0.5, field * 0.5, inner, reach, Color(Membrane.GOAL, 0.012))
	_sector(_fan_mesh, -field * 0.5, field * 0.5, reach * 0.985, reach, Color(Membrane.GOAL, 0.3))
	_fan_mesh.surface_end()


## La portée de la bouche, en arc devant le museau (mètres depuis le corps).
func show_reach(reach: float, on: bool) -> void:
	_arc_mesh.clear_surfaces()
	if not on or player == null:
		return
	var from := _head.z - _head_size * 0.5 + reach
	_arc_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_sector(_arc_mesh, -0.6, 0.6, from - _span * 0.025, from, Color(Membrane.GOAL, 0.45))
	_sector(_arc_mesh, -0.6, 0.6, _span * 0.2, from, Color(Membrane.GOAL, 0.015))
	_arc_mesh.surface_end()


func _sector(
	mesh: ImmediateMesh, from: float, to: float, near: float, far: float, color: Color
) -> void:
	if to - from < 0.001:
		return
	var steps := maxi(ceili((to - from) / 0.08), 1)
	for i in steps:
		var a := lerpf(from, to, float(i) / steps)
		var b := lerpf(from, to, float(i + 1) / steps)
		var u := Vector3(sin(a), 0.0, cos(a))
		var v := Vector3(sin(b), 0.0, cos(b))
		for point: Vector3 in [u * near, u * far, v * far, u * near, v * far, v * near]:
			mesh.surface_set_color(color)
			mesh.surface_add_vertex(point + Vector3.UP * 0.006)


func _dust() -> void:
	var speck := SphereMesh.new()
	speck.radius = 0.004
	speck.height = 0.008
	speck.radial_segments = 6
	speck.rings = 3
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = Color(0.62, 0.85, 0.80, 0.55)
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Un grain tout près de l'objectif se verrait comme un jeton : il s'efface.
	paint.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	paint.distance_fade_min_distance = 0.8
	paint.distance_fade_max_distance = 2.2
	speck.material = paint
	var motes := CPUParticles3D.new()
	motes.mesh = speck
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	motes.amount = 260
	motes.lifetime = 14.0
	motes.preprocess = 14.0
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(4.0, 1.2, 4.0)
	motes.position.y = 1.1
	motes.direction = Vector3(1.0, 0.1, 0.0)
	motes.initial_velocity_min = 0.0 if Membrane.reduced else 0.01
	motes.initial_velocity_max = 0.0 if Membrane.reduced else 0.05
	motes.gravity = Vector3.ZERO
	motes.scale_amount_min = 0.4
	motes.scale_amount_max = 1.1
	add_child(motes)
