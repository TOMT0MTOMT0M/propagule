extends Node3D
## Le corps de la Trame dans l'eau de l'Étiage : créature vivante, champ de vue au sol, portée de
## la bouche, et l'appareil qui s'approche de la tête pendant le geste.

const Creature := preload("res://locomotion/creature.gd")
const Looks := preload("res://creature/scripts/skin_presets.gd")
const Membrane := preload("res://ui/membrane.gd")
const BodyBuild := preload("res://creature/build/body_build.gd")
const Robe := preload("res://editor/trame_robe.gd")
const Bones := preload("res://editor/trame_bones.gd")
const Shadow := preload("res://editor/trame_shadow.gd")
const Frame := preload("res://editor/trame_frame.gd")
const WATER := preload("res://editor/trame_water.gdshader")
const COAT := {
	"color_base": Color(0.47, 0.335, 0.115),
	"color_mark": Color(0.16, 0.095, 0.040),
	"color_belly": Color(0.74, 0.56, 0.32),
}
const KINDS: Array[String] = ["beater", "retort", "garner", "ember"]
const STARTING := {"beater": 152.0, "retort": 94.0, "garner": 72.0, "ember": 54.0}
const HAZE := Color(0.045, 0.135, 0.145)
## L'eau au-dessus du fond : la même fonction que `water` dans `trame_water.gdshader`.
## Son hachage : « Hash without Sine » de David Hoskins (MIT, © 2014) : https://www.shadertoy.com/view/4djSRW
const SKY := """shader_type sky;
float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}
void sky() {
	float up = EYEDIR.y;
	vec3 col = mix(vec3(0.004, 0.020, 0.028), vec3(0.016, 0.080, 0.095), smoothstep(-0.22, -0.01, up));
	col = mix(col, vec3(0.060, 0.230, 0.240), smoothstep(-0.02, 0.45, up));
	float a = atan(EYEDIR.x, EYEDIR.z);
	float shaft = noise(vec2(a * 9.0 + up * 3.0, 1.0)) * noise(vec2(a * 23.0 - up * 5.0, 3.0));
	COLOR = col + vec3(0.010, 0.045, 0.040) * smoothstep(0.25, 0.8, shaft) * smoothstep(-0.10, 0.03, up);
}
"""
## Corps gardés pour revenir sans attendre (cachés, à l'arrêt), celui à l'écran compris.
const KEPT := 8
## Corps calculés d'avance jamais montrés, au plus ; et calculs de peau lancés à la fois.
const SPARES := 8
## Repos du joueur avant de calculer les peaux des choix voisins, en secondes.
const IDLE := 0.6
const AT_ONCE := 3
## La prise de vue d'une tête seule (`view`).
const PORTRAIT := 3
## Un point de chaque étape de la construction (os, chair, bouche et yeux, peau), pour la chauffe.
const WARM_STEPS: Array[float] = [0.14, 0.45, 0.66, 0.86]

## `creature.gd` traite à plein régime le corps que son parent désigne ainsi.
var player: Creature
var camera := Camera3D.new()
## Degrés ajoutés par le joueur à la prise de vue.
var yaw := 0.0
var pitch := 0.0
## 0 : corps entier, 1 : la bouche, presque de profil, 2 : les yeux, de dessus, `PORTRAIT` : la tête
## seule, en gros plan.
var view := 0
## Le côté d'où regarder, +1 ou -1 : celui des lignes de trame.
var side := 1.0
## Ce que le gros plan doit montrer (repère du corps au repos) : les pièces et les lignes du geste.
## Les têtes héritées n'ont pas toutes leurs yeux sur l'os de la tête.
var focus := PackedVector3Array()
## La robe choisie (`trame_robe.gd`) ; vide : héritée.
var robe := {}
## Faux (essais) : aucun choix voisin n'est préparé d'avance.
var ahead := true
## Les corps à un clic de celui-ci : leur peau se calcule au calme, une à la fois.
var foreseen: Array[PackedByteArray] = []:
	set(value):
		if ahead:
			foreseen = value
		_idle = IDLE

## Vrai aux temps du squelette et de la chair : la prise de vue tient `frame`, pas le corps.
var framed := false
var frame := Frame.new()
## L'ombre du corps hérité.
var shadow := Shadow.new()

## La construction du corps, préparée (peau en calcul) ou à l'écran à la place du corps vivant.
var building: BodyBuild
## Vrai : le corps vivant n'est pas encore posé (la construction d'ouverture joue).
var hold_pose := false
## Vrai : les os se montrent seuls, le corps vivant reste caché même s'ils se font attendre.
var bare := false

## La construction d'une recette changée, qui pousse à côté de celle qu'on montre.
var _next: BodyBuild
## Les os d'un choix neuf, montrés tout de suite pendant que sa construction se prépare.
var _quick: Bones
var _skull := {}
var _folded: Array[Transform3D] = []
var _folded_for: BodyBuild
var _next_recipe := PackedByteArray()
var _building_recipe := PackedByteArray()
## La même, sans la robe.
var _building_body := PackedByteArray()
var _building_rough := false
## L'ébauche du premier corps (peau grossière, mêmes os), montrée en attendant la peau complète.
var _draft: Creature
var _draft_recipe := PackedByteArray()
var _showing := false
var _snap := true
var _environment: Environment
var _shift := Vector2.ZERO
## Les clés ci-dessous (et celles des caches) sont la recette suivie de la robe (`_keyed`).
var _wanted_recipe := PackedByteArray()
## La recette demandée, sans la robe.
var _wanted_body := PackedByteArray()
var _shown_recipe := PackedByteArray()
## Clé -> `Creature` : peau en calcul ou prête mais pas encore posée, hors de l'arbre.
var _spares := {}
## Clé -> `Creature` posée ; la plus récemment montrée est en dernier.
var _bodies := {}
var _ready_recipe := PackedByteArray()
## Le temps qui reste avant de préparer les corps voisins.
var _idle := 0.0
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
var _bone_heads := PackedVector3Array()
var _bone_tails := PackedVector3Array()
var _veiled := PackedByteArray()
## Os le plus proche de chaque point du repos ; puis les os dans la pose, lue une fois par image.
var _nearest := {}
var _thick := PackedFloat64Array()
var _pose_read := false
var _moves: Array[Transform3D] = []
var _moved_heads := PackedVector3Array()
var _moved_tails := PackedVector3Array()
var _fit_kept := []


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
	# Sans reflet : sur l'arrière d'une grosse tête, il faisait une bande pâle où les écailles se
	# perdaient.
	back.light_specular = 0.0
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
	add_child(shadow)
	camera.fov = 34.0
	camera.near = 0.05
	add_child(camera)


func _air() -> void:
	var environment := Environment.new()
	var water := Shader.new()
	water.code = SKY
	var surface := ShaderMaterial.new()
	surface.shader = water
	var sky := Sky.new()
	sky.sky_material = surface
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	# Comme avec l'aplat d'avant : le ciel n'éclaire ni ne se reflète.
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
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
	environment.fog_sky_affect = 0.0
	_environment = environment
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


## Derrière le rideau : monte d'avance la construction d'ouverture puis le corps vivant et les
## dessine quelques images (leurs pipelines se compilent sans être vus). `until` : on n'attend pas
## plus tard.
func warm_up(breath: RefCounted, until: int) -> void:
	while breath.opening and Time.get_ticks_msec() < until:
		if building != null and building.is_ready():
			break
		await get_tree().process_frame
	if breath.opening and building != null and building.is_ready():
		# Chaque étape dessinée une fois, sinon sa matière se compilerait en pleine construction.
		for at in WARM_STEPS:
			building.seek(at)
			await get_tree().process_frame
		building.seek(breath.FROM)
	# Le sol doit exister pour la physique avant que les pattes le cherchent.
	for i in 2:
		await get_tree().physics_frame
	while not _pose_ahead() and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	_show_ahead(true)
	for i in 4:
		await get_tree().process_frame
	_show_ahead(false)


## La robe que ce corps portera, avant même que l'écran existe.
func coat_of(cell: PackedByteArray) -> Dictionary:
	set_cell(cell)
	return _coat()


## Un corps dont la peau pousse déjà, avec la robe de `coat_of`.
func adopt(recipe: PackedByteArray, body: Creature) -> void:
	_spares[_keyed(recipe)] = body


## Peau prête, ou corps déjà posé d'avance : `is_grown` redevient faux une fois la peau prise.
static func _baked(body: Creature) -> bool:
	return body.is_inside_tree() or body.is_grown()


## Pose sans le montrer le corps demandé, dès sa peau prête. Faux tant qu'elle pousse.
func _pose_ahead() -> bool:
	if is_settled():
		return true
	var made: Creature = _spares.get(_wanted_recipe)
	if made == null or not _baked(made):
		return false
	if not made.is_inside_tree():
		made.visible = false
		made.process_mode = Node.PROCESS_MODE_DISABLED
		add_child(made)
		made.setup(Vector2.ZERO, 0.0)
	return true


func _show_ahead(on: bool) -> void:
	for spare: Creature in _spares.values():
		if spare.is_inside_tree():
			spare.visible = on


## Le corps à montrer. La peau pousse dans un fil ; l'ancien corps reste jusque-là.
func wear(recipe: PackedByteArray) -> void:
	_wanted_body = recipe
	_wanted_recipe = _keyed(recipe)


## Change de robe : le corps à montrer repousse avec elle, l'ancien reste jusque-là.
func dress(wanted: Dictionary) -> void:
	robe = Robe.clean(wanted)
	if not _wanted_body.is_empty():
		wear(_wanted_body)


func _keyed(recipe: PackedByteArray) -> PackedByteArray:
	return recipe + Robe.tag(robe)


## Calcule d'avance, sans le montrer, un corps que le joueur vise (survol, focus). Un seul calcul
## spéculatif à la fois, et jamais pendant qu'il attend le sien.
func prepare(recipe: PackedByteArray) -> void:
	var key := _keyed(recipe)
	if _bodies.has(key) or _spares.has(key) or not is_settled():
		return
	if _spares.values().all(_baked):
		_start(key, recipe)


func _prepare_foreseen(delta: float) -> void:
	_idle -= delta
	if _idle > 0.0 or foreseen.is_empty() or not is_settled():
		return
	if _spares.values().all(_baked):
		prepare(foreseen.pop_front())


## Lance le calcul de la peau d'une construction, sans la monter. Faux si elle n'est pas prête à
## être commencée (autre calcul en cours, recette refusée).
func prepare_build(recipe: PackedByteArray, rough := false) -> bool:
	var key := _keyed(recipe)
	if building != null and _building_recipe == key and _building_rough == rough:
		return true
	if (
		_showing
		or (building != null and not building.is_ready() and not building.body.skin_ready())
	):
		return false
	_drop_build()
	var made := BodyBuild.new()
	made.auto = false
	made.visible = false
	made.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(made)
	if not made.setup(recipe, _rough_coat() if rough else _coat()):
		made.queue_free()
		return false
	building = made
	_stand(made)
	_building_recipe = key
	_building_body = recipe
	_building_rough = rough
	return true


## La construction de `recipe` : celle qui est montrée le reste jusqu'à ce que la peau de la
## suivante soit prête, puis l'échange se fait au même instant. Vrai quand `building` est à jour.
## `mount` faux : la peau pousse, mais rien ne se monte encore.
func refresh_build(recipe: PackedByteArray, mount := true) -> bool:
	if building == null:
		if prepare_build(recipe, true):
			# En marche : sa peau se monte dès qu'elle est prête, sans être vue.
			building.process_mode = Node.PROCESS_MODE_INHERIT
		return false
	var key := _keyed(recipe)
	if _building_recipe == key:
		return building.is_ready()
	if _next == null or _next_recipe != key:
		if _next != null:
			# Le libérer arrêterait son calcul, mais attendrait l'étape en cours sur ce fil : on le
			# laisse finir.
			if not _next.is_ready() and not _next.body.skin_ready():
				return false
			_free_build(_next)
		_next = BodyBuild.new()
		_next.auto = false
		_next.visible = false
		add_child(_next)
		_next_recipe = key
		if _next.setup(recipe, _rough_coat()):
			_stand(_next)
		else:
			_next.queue_free()
			_next = null
		return false
	_next.process_mode = Node.PROCESS_MODE_INHERIT if mount else Node.PROCESS_MODE_DISABLED
	if not _next.is_ready():
		return false
	var at := building.t
	_free_build(building)
	building = _next
	_next = null
	_building_recipe = key
	_building_body = recipe
	_building_rough = true
	building.seek(at)
	_swap()
	return true


## Montre la construction (dès qu'elle a commencé) à la place du corps vivant, ou l'inverse.
func show_build(on: bool) -> void:
	_showing = on and building != null
	if building != null:
		building.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	if not on:
		_drop_bones()
	_swap()


## Vrai si ce corps est déjà monté ou sa peau prête : le montrer ne demande qu'à le poser.
func has_body(recipe: PackedByteArray) -> bool:
	var key := _keyed(recipe)
	var spare: Creature = _spares.get(key)
	return _bodies.has(key) or (spare != null and _baked(spare))


func shows_build() -> bool:
	return _quick != null or (building != null and building.visible)


## Vrai si la construction qui est là a les os de cette recette.
func has_bones_of(recipe: PackedByteArray) -> bool:
	if building == null or not building.is_ready():
		return false
	return Bones.alike(_building_body, recipe)


## Les os de cette recette, à l'écran dans l'image : ils glissent depuis ceux qui y sont. Ils y
## restent jusqu'à ce que la construction du même corps puisse prendre leur place.
func show_bones(recipe: PackedByteArray) -> void:
	if _quick != null and _quick.recipe == recipe:
		return
	if _skull.is_empty() and building != null and building.is_ready():
		_skull = Bones.skull_of(building.plan, building.get("_bones"))
	var made := Bones.new()
	add_child(made)
	if not made.setup(recipe, _skull):
		made.queue_free()
		return
	if _quick != null:
		made.slide_from(_quick.state())
	elif building != null and building.visible:
		made.slide_from(Bones.state_of(building.plan))
	_drop_bones()
	_quick = made
	_swap()


func _drop_bones() -> void:
	if _quick != null:
		_quick.visible = false
		_quick.queue_free()
		_quick = null


func _drop_build() -> void:
	if building == null:
		return
	_showing = false
	_free_build(building)
	building = null


## La construction porte ses ailes repliées, comme les os seuls et le corps vivant.
func _fold_wings() -> void:
	if building == null or not building.is_ready() or building.plan.wings.is_empty():
		return
	if _folded_for != building:
		_folded_for = building
		_folded = Bones.locals(building.plan)
	var skeleton: Skeleton3D = building.get("_skeleton")
	for i in mini(_folded.size(), skeleton.get_bone_count()):
		if building.plan.bones[i].veil != 0:
			skeleton.set_bone_pose(i, _folded[i])


## Pose la construction là où se tiendra le corps vivant : le milieu de ses appuis au centre. L'un
## remplace l'autre sans saut, et deux tailles se comparent d'aplomb.
static func _stand(build: BodyBuild) -> void:
	build.position.z = -build.plan.center.z


static func _free_build(build: BodyBuild) -> void:
	# Sa peau peut être prête : qu'elle ne se monte pas d'ici la fin de l'image.
	build.process_mode = Node.PROCESS_MODE_DISABLED
	build.queue_free()


func _swap() -> void:
	var seen := _showing and building != null and building.is_ready() and building.t > 0.0
	if _quick != null:
		# La construction du même corps, montée jusqu'à ses os, prend la place sans qu'on le voie.
		seen = seen and not _quick.is_sliding() and building.t >= building.EDGES[1]
		if seen and _building_recipe == _keyed(_quick.recipe):
			_drop_bones()
		else:
			seen = false
	if building != null:
		building.visible = seen
	if player != null:
		player.visible = not seen and not bare and _quick == null


## Vrai quand le corps à l'écran est celui demandé.
func is_settled() -> bool:
	return player != null and _shown_recipe == _wanted_recipe


## La pose d'un point donné dans le repère du corps au repos (pieds à y = 0), attaché à la tête.
func _on_head(point: Vector3) -> Vector3:
	if player == null:
		return point
	var head: int = player.plan.head
	return player.rig.pose[head] * player.plan.bones[head].rest.affine_inverse() * point


## Comme `_on_head`, mais le point suit l'os le plus proche de lui (la ligne de bouche descend le
## long du cou).
func on_body(point: Vector3) -> Vector3:
	if player == null:
		return point
	return _moved(_bone_near(point)) * point


## Vrai si ce point du corps au repos est du côté qu'on voit : sa face regarde l'appareil et rien
## du corps (ses os épaissis de leur rayon) ne passe devant.
func sees(point: Vector3) -> bool:
	if player == null:
		return false
	var own := _bone_near(point)
	var axis := Geometry3D.get_closest_point_to_segment(point, _bone_heads[own], _bone_tails[own])
	_read_pose()
	var at := _moves[own] * point
	var eye := camera.position
	var out := at - _moves[own] * axis
	# De profil (le dessous de la tête vu de côté), le point reste sur le contour.
	if out.normalized().dot((eye - at).normalized()) < -0.3:
		return false
	for i in _thick.size():
		if _veiled[i] != 0:
			continue
		var thick := _thick[i]
		var near := Geometry3D.get_closest_points_between_segments(
			eye, at, _moved_heads[i], _moved_tails[i]
		)
		# Près du point, c'est sa propre peau : elle ne le cache pas.
		if near[0].distance_to(near[1]) < thick * 0.85 and near[0].distance_to(at) > thick * 0.6:
			return false
	return true


func _bone_near(point: Vector3) -> int:
	if _nearest.has(point):
		return _nearest[point]
	var best := player.plan.head
	var closest := INF
	for i in _bone_heads.size():
		if _veiled[i] != 0:
			continue
		var on := Geometry3D.get_closest_point_to_segment(point, _bone_heads[i], _bone_tails[i])
		var gap := on.distance_squared_to(point)
		if gap < closest:
			closest = gap
			best = i
	# Un long geste donne sans cesse des points neufs : la mémoire repart de zéro au lieu de grossir.
	if _nearest.size() >= 4096:
		_nearest.clear()
	_nearest[point] = best
	return best


## Du repos à la pose du moment, pour cet os.
func _moved(bone: int) -> Transform3D:
	_read_pose()
	return _moves[bone]


func _read_pose() -> void:
	if _pose_read:
		return
	_pose_read = true
	for i in _moves.size():
		_moves[i] = player.rig.pose[i] * player.plan.bones[i].rest.affine_inverse()
	for i in _thick.size():
		_moved_heads[i] = _moves[i] * _bone_heads[i]
		_moved_tails[i] = _moves[i] * _bone_tails[i]


## Ce que la tête regarde ; `Vector3.INF` : rien.
func look_toward(point: Vector3) -> void:
	_aim = point


func _process(delta: float) -> void:
	_grow()
	_prepare_foreseen(delta)
	_fold_wings()
	shadow.take(building)
	if player != null:
		player.rig.look_target = _aim
		player.advance(delta)
		_pose_read = false
	_swap()
	_follow(delta)


func _grow() -> void:
	if _wanted_recipe == _shown_recipe or _wanted_recipe.is_empty():
		return
	if _bodies.has(_wanted_recipe):
		_show(_wanted_recipe, _bodies[_wanted_recipe])
		return
	_sketch()
	if not _spares.has(_wanted_recipe):
		var busy := _spares.values().filter(func(c: Creature) -> bool: return not _baked(c))
		if busy.size() < AT_ONCE and not _start(_wanted_recipe, _wanted_body):
			_shown_recipe = _wanted_recipe
		return
	var made: Creature = _spares[_wanted_recipe]
	if not _baked(made) or hold_pose:
		return
	# La pose tient une image (0,3 s) : l'écran a d'abord le temps d'afficher le geste.
	if _ready_recipe != _wanted_recipe:
		_ready_recipe = _wanted_recipe
		return
	_ready_recipe = PackedByteArray()
	_spares.erase(_wanted_recipe)
	if not made.is_inside_tree():
		add_child(made)
		made.setup(Vector2.ZERO, 0.0)
	_show(_wanted_recipe, made)


## Au tout premier corps, une ébauche (`draft` : ignoré par un pont qui ne le connaît pas) pousse à
## côté de la peau complète et la précède à l'écran.
func _sketch() -> void:
	# Pendant la construction d'ouverture, personne ne le verrait : la peau complète suffit.
	if player != null or hold_pose:
		return
	if _draft != null and _draft_recipe != _wanted_recipe:
		_drop(_draft)
		_draft = null
	if _draft == null:
		var made := Creature.new()
		if not made.grow(_wanted_body, _rough_coat()):
			_drop(made)
			return
		_draft = made
		_draft_recipe = _wanted_recipe
		return
	var whole: Creature = _spares.get(_wanted_recipe)
	if hold_pose or not _draft.is_grown() or (whole != null and _baked(whole)):
		return
	add_child(_draft)
	_draft.setup(Vector2.ZERO, 0.0)
	player = _draft
	_measure()


func _start(key: PackedByteArray, recipe: PackedByteArray) -> bool:
	var made := Creature.new()
	if not made.grow(recipe, _coat()):
		_drop(made)
		return false
	_spares[key] = made
	for old: PackedByteArray in _spares.keys():
		if _spares.size() <= SPARES:
			break
		var spare: Creature = _spares[old]
		if old != _wanted_recipe and old != key and _baked(spare):
			_drop(spare)
			_spares.erase(old)
	return true


func _show(recipe: PackedByteArray, body: Creature) -> void:
	if player != null:
		player.visible = false
		player.process_mode = Node.PROCESS_MODE_DISABLED
	if _draft != null:
		if _draft.is_inside_tree():
			_draft.queue_free()
		else:
			_drop(_draft)
		_draft = null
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
	_drop_build()
	if _next != null:
		_free_build(_next)
		_next = null
	for spare: Creature in _spares.values():
		# Un corps posé d'avance est un enfant : il part avec la scène.
		if spare.get_parent() == null:
			_drop(spare)
	_spares.clear()
	if _draft != null and not _draft.is_inside_tree():
		_drop(_draft)
		_draft = null


func _rough_coat() -> Dictionary:
	var look := _coat().duplicate(true)
	look["pattern"]["draft"] = true
	return look


func _coat() -> Dictionary:
	var look := Looks.walker(3 + _family)
	var size := CreatureBody.heir_size(_family)
	for key: String in Looks.SIZES:
		if look["skin"].has(key):
			look["skin"][key] *= size
	if look.has("down_length"):
		look["down_length"] *= size
	look["heritage"] = _genes
	if _family == 2:
		look["skin"].merge(COAT, true)
		look["down_root"] = Color(0.20, 0.11, 0.035)
		look["down_tip"] = Color(0.72, 0.54, 0.24)
	return Robe.apply(look, robe, size)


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
	_nearest.clear()
	_pose_read = false
	_moves.resize(player.plan.bones.size())
	_thick.resize(mini(_bone_heads.size(), player.plan.bones.size()))
	_moved_heads.resize(_thick.size())
	_moved_tails.resize(_thick.size())
	for i in _thick.size():
		_thick[i] = maxf(player.plan.bones[i].radius_head, player.plan.bones[i].radius_tail)
	_span = maxf(box.get_longest_axis_size(), 0.2)
	_middle = box.get_center()
	var head: int = player.plan.head
	_head_size = maxf(player.plan.bones[head].length(), _span * 0.1)
	_head = (bones["head"][head] + bones["tail"][head]) * 0.5
	_soil.set_shader_parameter("scale", clampf(_span, 0.4, 2.5))
	print("TRAME: body span %.2f head %.2f" % [_span, _head_size])


## La place de la prise de vue : le recul et le décalage tiennent le corps, voiles comprises, entre
## les cartes.
func _follow(delta: float) -> void:
	var built := building != null and building.visible
	var held := framed and not frame.points.is_empty()
	if player == null and not built and not held:
		return
	var span := _span
	var middle := _middle
	if held:
		span = frame.span
		middle = frame.middle
	elif built:
		var core := building.bounds(true)
		span = maxf(core.get_longest_axis_size(), 0.2)
		middle = core.get_center() + building.position
	# [recul, tour depuis l'avant, hauteur] en mètres et degrés.
	var shot := [span * (1.7 if held else 3.05), 52.0, 17.0]
	var target := middle
	var close := view != 0 and not built and not focus.is_empty()
	var near_points := PackedVector3Array()
	if close:
		for point in focus:
			near_points.append(on_body(point))
		var box := AABB(near_points[0], Vector3.ZERO)
		for point in near_points:
			box = box.expand(point)
		near_points.append(_on_head(_head))
		# La tête et le milieu du corps restent entre les cartes : on doit reconnaître la créature.
		# Sauf quand on choisit une tête : c'est sa forme qu'on vient voir.
		if view != PORTRAIT:
			near_points.append(on_body(_middle))
		# À deux longueurs de corps, le cadre libre en montre au moins la moitié.
		var reach := maxf(_span * 2.0, box.get_longest_axis_size() * 2.4)
		shot = [reach, 62.0, 2.0] if view == 1 else [reach, 44.0, 24.0]
		target = box.get_center().lerp(near_points[-1], 0.4)
		if view == PORTRAIT:
			shot = [_head_size * 5.5, 78.0, 3.0]
	var blend := 1.0 if Membrane.reduced or _snap else 1.0 - exp(-delta * 7.0)
	_snap = false
	# Par le plus court : la rotation lente de la robe fait des tours entiers.
	var around := deg_to_rad(shot[1] * side + yaw)
	_around = rad_to_deg(lerp_angle(deg_to_rad(_around), around, blend))
	_above = lerpf(_above, clampf(shot[2] + pitch, -5.0, 80.0), blend)
	var way := Vector3(0.0, 0.0, 1.0)
	way = way.rotated(Vector3.RIGHT, -deg_to_rad(_above)).rotated(Vector3.UP, deg_to_rad(_around))
	var fit := _fit(target, way, shot[0], built, near_points)
	_far = fit[0] if _far == 0.0 else lerpf(_far, fit[0], blend)
	_shift = _shift.lerp(fit[1], blend)
	var at := target + way * _far
	at.y = maxf(at.y, 0.06)
	camera.position = at
	camera.look_at(target)
	# La caméra glisse de côté sans tourner : la scène part d'autant dans l'autre sens.
	camera.position += camera.basis.x * _shift.x + camera.basis.y * _shift.y
	_environment.fog_depth_begin = maxf(4.0, _far + 0.8)
	_environment.fog_depth_end = _environment.fog_depth_begin + 10.0
	# Le fond porte sa propre brume, plus lointaine : sa matière se lit jusqu'à huit mètres.
	_soil.set_shader_parameter("fog_begin", _far + 1.0)
	_soil.set_shader_parameter("fog_end", _far * 3.0 + 9.0)


## [recul, décalage] : le plus petit recul depuis `near` où les points du corps tiennent dans le
## cadre libre. En gros plan (`held` non vide), `held` tient en entier, les voiles seulement en
## largeur, et le recul est borné.
func _fit(
	target: Vector3, way: Vector3, near: float, built: bool, held: PackedVector3Array
) -> Array:
	var close := not held.is_empty()
	var points := frame.points.duplicate() if framed and not close else _outline(built, close)
	var view_size := get_viewport().get_visible_rect().size
	var focal := view_size.y * 0.5 / tan(deg_to_rad(camera.fov) * 0.5)
	var half := view_size * 0.5
	# Bords libres en pixels depuis le centre, y vers le haut : les deux cartes, la phrase, l'étoffe.
	var low := Vector2(560.0 - half.x, 225.0 - half.y)
	var high := Vector2(half.x - 500.0, half.y - 200.0)
	var right := Vector3.UP.cross(way).normalized()
	var up := way.cross(right)
	var far := near
	var most := near * (1.6 if close else 3.0)
	if close and view == PORTRAIT:
		points = PackedVector3Array()
		# La phrase a deux lignes, et un crâne haut dépasse de ses os.
		high.y -= 60.0
		held = held.duplicate()
		held.append(target + up * _head_size * 0.95)
	var tall := points.size() if not close else 0
	points.append_array(held)
	# Corps cadré et caméra posée : même demande, même réponse.
	var asked := [target, way, near, close, view_size, camera.fov, points]
	if not _fit_kept.is_empty() and asked == _fit_kept[0]:
		return _fit_kept[1]
	while true:
		var least := Vector2(-INF, -INF)
		var limit := Vector2(INF, INF)
		for i in points.size():
			var rel := points[i] - target
			var at := Vector2(rel.dot(right), rel.dot(up))
			var deep := maxf(far - rel.dot(way), 0.05)
			var lo := at - high * deep / focal
			var hi := at - low * deep / focal
			least.x = maxf(least.x, lo.x)
			limit.x = minf(limit.x, hi.x)
			# Les voiles d'un gros plan peuvent sortir par le haut ou le bas, pas sous une carte.
			if i >= points.size() - held.size() or i < tall:
				least.y = maxf(least.y, lo.y)
				limit.y = minf(limit.y, hi.y)
		var fits := least.x <= limit.x and least.y <= limit.y
		if fits or far >= most:
			_fit_kept = [asked, [far, (least + limit) * 0.5]]
			return _fit_kept[1]
		far = minf(far * 1.04, most)
	return [near, Vector2.ZERO]


## Des points du corps à garder à l'écran.
func _outline(built: bool, close: bool) -> PackedVector3Array:
	var out := PackedVector3Array()
	if built:
		var core := building.bounds(true)
		for i in 8:
			out.append(core.get_endpoint(i))
		for bone in building.plan.bones:
			out.append(bone.head)
			out.append(bone.tail)
		return out
	for i in mini(_veiled.size(), player.plan.bones.size()):
		# Les rayons d'aile sont dessinés par la toile, pas par ces os.
		if _veiled[i] != 0 or close:
			continue
		var bone := player.plan.bones[i]
		var moved: Transform3D = player.rig.pose[i] * bone.rest.affine_inverse()
		var thick := maxf(bone.radius_head, bone.radius_tail)
		for point: Vector3 in [bone.head, bone.tail]:
			out.append(moved * point + Vector3.UP * thick)
			out.append(moved * point - Vector3.UP * thick)
	# Les voiles telles qu'elles tombent : les os que la toile ajoute au squelette affiché.
	var skeleton: Skeleton3D = player.get("_skeleton")
	for i in range(player.plan.bones.size(), skeleton.get_bone_count()):
		out.append(skeleton.global_transform * skeleton.get_bone_global_pose(i).origin)
	# Les organes dressés au-dessus de la tête.
	if not close:
		out.append(_on_head(_head) + Vector3.UP * _head_size * 2.0)
	return out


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
