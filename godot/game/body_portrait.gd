extends SubViewport
## Le portrait d'un corps gardé dans une partie, pour un écran de menu : `get_texture()` se pose
## dans un `Sprite2D`. La peau se calcule dans un fil et se monte un morceau par image
## (`BodyBuild`). Il porte ses ailes repliées, comme au repos dans le jeu, sur une ombre douce.
##
## Il choisit d'où se montrer (`facing`) : là où sa tête et le plus de ses yeux se voient.
##
## Prêt (`is_ready`), il attend `frame` : l'écran donne à tous ses corps le même angle (`agree`), le
## même recul et le même sol, pour qu'ils se comparent.
##
## À poser sous la racine, pas sous l'écran : un corps qu'on libère pendant son calcul fait attendre
## la fin du fil. `let_go` le laisse finir seul, puis partir.

const BodyBuild := preload("res://creature/build/body_build.gd")
const Bones := preload("res://editor/trame_bones.gd")
const Membrane := preload("res://ui/membrane.gd")
## Finesse de l'image, pour un verre qui la réduit.
const SHARP := 2
const FOV := 26.0
## Part de l'image que prennent au plus le tronc, la tête et les pattes, en large et en haut.
const FILL := Vector2(0.72, 0.84)
## Les ailes repliées et les ombres débordent du corps, jamais de l'image.
const EDGE := 0.96
## Jusqu'où le corps monte quand son ombre le pousse vers le haut.
const AIR := 0.88
## Les yeux et les organes dressés dépassent des os de la tête, en part de la longueur du corps.
const CROWN := 0.07
## L'ombre sous le corps, puis sous chaque patte, qui déborde de la patte d'autant.
const SHADE := 0.30
const PAW_SHADE := 0.5
const PAW_ROOM := 1.7
## Un sommet lu sur tant, pour savoir où une patte se pose.
const SKIP := 4
## De trois quarts, vu d'un peu haut ; la vue va et vient autour (radians). `TURN` est l'angle
## d'office, et celui pour lequel les lampes sont posées.
const TURN := 0.7
const RISE := 0.22
const SWAY := 0.16
## Les angles essayés, un par image, serrés d'un demi `SWAY` ; ceux du bout ne servent qu'à juger
## leurs voisins.
const FIRST_TURN := 0.24
const TRIES := 16
## Ce que vaut de rester près du trois quarts ; tous les yeux, ou toute la tête, valent 1.
const HABIT := 0.35

## Vrai : l'image se dessine.
var shown := true
## D'où on le voit (radians depuis l'avant) ; choisi quand il est prêt, changé par `face`.
var facing := TURN

var _recipe: PackedByteArray
var _look: Dictionary
var _build := BodyBuild.new()
var _eye := Camera3D.new()
var _far := 0.0
## Bouts des os (x, y, z, rayon), ailes repliées : ce que la vue cadre, et les voiles à part.
var _points := PackedVector4Array()
var _veils := PackedVector4Array()
## Le tour de chaque disque d'ombre ; celui d'une patte entoure toute la patte, palme comprise.
var _rims := PackedVector4Array()
var _center := Vector3.ZERO
var _measured := false
var _age := 0.0
var _left := false
## Ce que vaut chaque angle essayé.
var _worth := PackedFloat32Array()
var _lamps: Array[DirectionalLight3D] = []
var _rest_of_lamps := PackedFloat32Array()
## Où chaque patte dessinée touche le sol, lu sur la peau ; vide : on s'en tient aux os.
var _soles: Array[AABB] = []


## Vrai si ce jeu sait lire ce corps ; à demander avant `new`.
static func can_show(recipe: PackedByteArray) -> bool:
	return not recipe.is_empty() and CreatureBody.new().load(recipe)


## `room` : la place du portrait à l'écran, en pixels.
func _init(recipe: PackedByteArray, look: Dictionary, room: Vector2i) -> void:
	_recipe = recipe
	_look = look
	size = room * SHARP
	own_world_3d = true
	transparent_bg = true
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_DISABLED


func _ready() -> void:
	var air := Environment.new()
	air.background_mode = Environment.BG_CLEAR_COLOR
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color(0.92, 0.95, 1.0)
	air.ambient_light_energy = 0.9
	air.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_eye.environment = air
	_eye.fov = FOV
	add_child(_eye)
	_sun(Vector3(-48.0, 36.0, 0.0), Color(1.0, 0.93, 0.80), 1.8, 0.4)
	# Sans reflet : rasante, elle brûlait en blanc les membranes plates.
	_sun(Vector3(-18.0, -150.0, 0.0), Color(0.55, 0.85, 1.0), 0.9, 0.0)
	_build.auto = false
	add_child(_build)
	_build.setup(_recipe, _look)


## Le corps est bâti, mesuré, et sait d'où se montrer.
func is_ready() -> bool:
	return _measured


## Ce jeu ne sait pas dessiner ce corps : sa peau est refusée. Un calcul lent n'est pas un refus.
func has_failed() -> bool:
	if _measured or not is_node_ready():
		return false
	var is_busy: bool = _build._growing or _build._task >= 0 or not _build._steps.is_empty()
	return not (is_busy or _build.is_ready())


## Le même angle pour tous : celui qui les montre le mieux ensemble. À appeler avant `need`.
static func agree(portraits: Array) -> void:
	var sum := PackedFloat32Array()
	sum.resize(TRIES)
	for portrait: SubViewport in portraits:
		for i in TRIES:
			sum[i] += portrait._worth[i]
	for portrait: SubViewport in portraits:
		portrait.face(_best(sum))


## Le voir sous cet angle ; les lampes suivent, l'éclairage ne change pas.
func face(turn: float) -> void:
	facing = turn
	for i in _lamps.size():
		_lamps[i].rotation.y = _rest_of_lamps[i] + turn - TURN


## L'écran n'en a plus besoin : plus rien ne se monte, et il s'en va quand ses fils ont fini. Le
## libérer avant ferait attendre le menu.
func let_go() -> void:
	_left = true
	_build.set_process(false)
	_build._steps.clear()
	render_target_update_mode = SubViewport.UPDATE_DISABLED


func _process(delta: float) -> void:
	_age += delta
	if _left:
		var has_skin: bool = not _build._growing or _build.body.skin_ready()
		if has_skin and (_build._task < 0 or WorkerThreadPool.is_task_completed(_build._task)):
			queue_free()
		return
	if not _build.is_ready():
		_find_soles()
		return
	if _worth.is_empty():
		# Le corps fini, sans rejouer sa construction ; les yeux cherchent la vue, prise d'assez loin
		# pour que la place de la tête n'y change rien.
		_aim(8.0)
		_build.seek(1.0)
		_fold()
	if not _measured:
		_worth.append(_clear_from(_angle(_worth.size())))
		if _worth.size() < TRIES:
			return
		face(_best(_worth))
		_measured = true
	var seen := shown and _far > 0.0
	render_target_update_mode = SubViewport.UPDATE_ALWAYS if seen else SubViewport.UPDATE_DISABLED
	if seen:
		_aim(_far)


## Le recul qui donne à ce corps toute la place permise, d'un bout à l'autre du va-et-vient.
func need() -> float:
	var far := 4.0
	for step in 6:
		far *= _used(far)
	return far


## La moitié de sa hauteur vue de `far`, en moitiés d'image.
func height(far: float) -> float:
	return _spread(_points, facing, far).size.y * 0.5


## Entre quels sols (`frame`) rien n'est coupé, vu de `far`, d'un bout à l'autre du va-et-vient : le
## plus haut, puis le plus bas. L'ombre reste dans l'image, le corps garde de l'air au-dessus.
## Aucun (le premier passe le second) si une ombre sort par le côté.
func grounds(far: float) -> Vector2:
	var half := _half()
	var least := -INF
	var most := INF
	for turn: float in [facing - SWAY, facing, facing + SWAY]:
		var shade := _spread(_rims, turn, far)
		if maxf(-shade.position.x, shade.end.x) > EDGE:
			return Vector2(INF, -INF)
		var view := Basis.looking_at(-_way(turn)).inverse()
		for held: Array in [[_rims, EDGE, true], [_points, AIR, false], [_veils, EDGE, false]]:
			for point: Vector4 in held[0]:
				var at := view * (Vector3(point.x, point.y, point.z) - _center)
				var reach: float = held[1] * half.y * maxf(far - at.z, 0.05)
				if held[2]:
					most = minf(most, at.y + reach)
				else:
					least = maxf(least, at.y + point.w - reach)
	# De la montée de l'œil au sol : l'inverse de `_lift`.
	var low := _spread(_points, facing, far).position.y
	return Vector2(least, most) / (far * half.y) - Vector2(low, low)


## Voir le corps de `far` mètres, les pieds à `ground` moitiés d'image sous le milieu.
func frame(far: float, ground: float) -> void:
	_far = far
	_eye.v_offset = _lift(far, ground)
	_aim(far)


## Ce dont l'œil monte, en mètres, pour poser les pieds à `ground`.
func _lift(far: float, ground: float) -> float:
	return (_spread(_points, facing, far).position.y + ground) * far * _half().y


func _aim(far: float) -> void:
	var turn := facing if Membrane.reduced else facing + SWAY * sin(_age * 0.4)
	_eye.look_at_from_position(_center + _way(turn) * far, _center)


## Les ailes repliées comme le corps vivant les porte au sol (`trame_bones.gd`), puis les mesures
## et l'ombre.
func _fold() -> void:
	var plan := _build.plan
	var skeleton: Skeleton3D = _build.get("_skeleton")
	var placed := Bones.folded(plan)
	var box := AABB()
	for i in plan.bones.size():
		var bone := plan.bones[i]
		if bone.veil != 0 and bone.parent >= 0:
			skeleton.set_bone_pose(i, placed[bone.parent].affine_inverse() * placed[i])
		var moved := placed[i] * bone.rest.affine_inverse()
		for end: Array in [[bone.head, bone.radius_head], [bone.tail, bone.radius_tail]]:
			var at: Vector3 = moved * end[0]
			if bone.veil != 0:
				_veils.append(Vector4(at.x, at.y, at.z, 0.0))
				continue
			_points.append(Vector4(at.x, at.y, at.z, end[1]))
			box = box.expand(at) if _points.size() > 1 else AABB(at, Vector3.ZERO)
	_center = box.get_center()
	var crown := box.end.y + box.get_longest_axis_size() * CROWN
	_points.append(Vector4(plan.bones[plan.head].tail.x, crown, plan.bones[plan.head].tail.z, 0.0))
	_cast(box)


## Une ombre douce posée au sol : des disques fondus, sans lumière ni passe de plus.
func _cast(box: AABB) -> void:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	fade.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	var disc := GradientTexture2D.new()
	disc.gradient = fade
	disc.fill = GradientTexture2D.FILL_RADIAL
	disc.fill_from = Vector2(0.5, 0.5)
	disc.fill_to = Vector2(1.0, 0.5)
	_patch(disc, _center, Vector2(box.size.x * 1.3, box.size.z * 1.1), SHADE)
	var legs := _build.plan.legs
	for i in legs.size():
		var paw := _build.plan.bones[legs[i].paw]
		var sole := AABB(paw.head, Vector3.ZERO).expand(paw.tail).grow(paw.radius_tail)
		if not _soles.is_empty():
			sole = _soles[i]
		var wide := Vector2(sole.size.x, sole.size.z) * PAW_ROOM
		_patch(disc, sole.get_center(), wide, PAW_SHADE, sole.position.y)


## La peau attend d'être montée une étape par image : c'est le moment d'y lire où les pattes se
## posent. Au repos, toutes ne touchent pas le même sol, et la patte dépasse de son point d'appui.
func _find_soles() -> void:
	if not _soles.is_empty() or _build._steps.is_empty():
		return
	for held: Variant in _build._steps[0].get_bound_arguments():
		if held is Dictionary and held.has("vertices"):
			_read_soles(held["vertices"], held["bones"])


func _read_soles(points: PackedVector3Array, bones: PackedInt32Array) -> void:
	var paws := {}
	for leg in _build.plan.legs:
		paws[leg.paw] = null
	for v in range(0, points.size(), SKIP):
		var bone := bones[v * 4]
		if paws.has(bone):
			var was: Variant = paws[bone]
			paws[bone] = AABB(points[v], Vector3.ZERO) if was == null else was.expand(points[v])
	if not paws.values().has(null):
		_soles.assign(paws.values())


static func _angle(i: int) -> float:
	return FIRST_TURN + i * SWAY * 0.5


## L'angle qui vaut le plus, d'un bout à l'autre du va-et-vient.
static func _best(worth: PackedFloat32Array) -> float:
	var best := TURN
	var most := -INF
	for i in range(2, TRIES - 2):
		var turn := _angle(i)
		var value := (worth[i - 2] + worth[i] + worth[i + 2]) / 3.0
		value -= HABIT * absf(turn - TURN)
		if value > most:
			most = value
			best = turn
	return best


## Part des yeux, puis de la tête, que rien ne cache de là.
func _clear_from(turn: float) -> float:
	var plan := _build.plan
	var way := _way(turn)
	var head := plan.bones[plan.head]
	var eyes: Array = _build._bones._eyes
	var seen := 0.0
	for eye: Dictionary in eyes:
		var out: Vector3 = eye["out"]
		var open := smoothstep(0.0, 0.4, out.dot(way))
		if open > 0.0:
			seen += open * _passes(eye["center"] + out * eye["radius"], way)
	seen /= maxf(eyes.size(), 1.0)
	# Le côté de la tête tourné vers nous : le milieu, et quatre points autour.
	var side := way.cross(Vector3.UP).normalized()
	var spots := [Vector3.ZERO, side, -side, side.cross(way), -side.cross(way)]
	var face_seen := 0.0
	for spot: Vector3 in spots:
		var at := head.tail + (way * 0.8 + spot * 0.6) * head.radius_tail
		face_seen += _passes(at, way) / spots.size()
	return seen + face_seen


## 1 si aucun os ne passe entre `at` et nous, 0 sinon. Un os qui contient `at` ne le cache pas.
func _passes(at: Vector3, way: Vector3) -> float:
	var end := at + way * 20.0
	for bone in _build.plan.bones:
		if bone.veil != 0 or maxf((bone.head - at).dot(way), (bone.tail - at).dot(way)) <= 0.0:
			continue
		var near := Geometry3D.get_closest_points_between_segments(at, end, bone.head, bone.tail)
		var along := near[1].distance_to(bone.head) / maxf(bone.length(), 0.0001)
		var radius := lerpf(bone.radius_head, bone.radius_tail, along)
		if near[0].distance_to(near[1]) >= radius:
			continue
		var beside := Geometry3D.get_closest_point_to_segment(at, bone.head, bone.tail)
		if beside.distance_to(at) > radius * 1.1:
			return 0.0
	return 1.0


func _patch(disc: Texture2D, at: Vector3, wide: Vector2, force: float, high := 0.0) -> void:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.albedo_texture = disc
	paint.albedo_color = Color(0.0, 0.0, 0.0, force)
	var plane := PlaneMesh.new()
	plane.size = wide
	var patch := MeshInstance3D.new()
	patch.mesh = plane
	patch.material_override = paint
	patch.position = Vector3(at.x, high, at.z)
	add_child(patch)
	for i in 16:
		var rim := Vector2.from_angle(TAU * i / 16.0) * wide * 0.5
		_rims.append(Vector4(at.x + rim.x, high, at.z + rim.y, 0.0))


## Demi-largeur et demi-hauteur de l'image à un mètre.
func _half() -> Vector2:
	var high := tan(deg_to_rad(FOV * 0.5))
	return Vector2(high * size.x / size.y, high)


## La place prise vue de `far`, en part de celle permise : 1 au bon recul.
func _used(far: float) -> float:
	var most := 0.0
	for turn: float in [facing - SWAY, facing, facing + SWAY]:
		var body := _spread(_points, turn, far)
		var middle := body.get_center().y
		most = maxf(most, maxf(-body.position.x, body.end.x) / FILL.x)
		most = maxf(most, body.size.y * 0.5 / FILL.y)
		if not _veils.is_empty():
			var wings := _spread(_veils, turn, far)
			most = maxf(most, maxf(-wings.position.x, wings.end.x) / EDGE)
			most = maxf(most, maxf(middle - wings.position.y, wings.end.y - middle) / EDGE)
	return most


## Ce que ces points couvrent à l'image, en moitiés d'image depuis son milieu, le haut positif.
func _spread(points: PackedVector4Array, turn: float, far: float) -> Rect2:
	var view := Basis.looking_at(-_way(turn)).inverse()
	var half := _half()
	var low := Vector2.INF
	var high := -Vector2.INF
	for point in points:
		var at := view * (Vector3(point.x, point.y, point.z) - _center)
		var scale := half * maxf(far - at.z, 0.05)
		low = low.min((Vector2(at.x, at.y) - Vector2.ONE * point.w) / scale)
		high = high.max((Vector2(at.x, at.y) + Vector2.ONE * point.w) / scale)
	return Rect2(low, high - low)


static func _way(turn: float) -> Vector3:
	return Vector3(sin(turn), RISE, cos(turn)).normalized()


func _sun(turn: Vector3, tint: Color, energy: float, gloss: float) -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = turn
	sun.light_color = tint
	sun.light_energy = energy
	sun.light_specular = gloss
	add_child(sun)
	_lamps.append(sun)
	_rest_of_lamps.append(sun.rotation.y)
