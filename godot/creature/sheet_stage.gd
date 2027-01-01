extends SubViewportContainer
## La bête vivante d'une fiche (spec 035, règles 36, 41, 46 et 49), sur fond transparent : elle
## respire, cligne, regarde, fait un tour en quarante secondes, et se laisse tourner et approcher.
##
## Le corps est celui du monde (`locomotion/creature.gd`), dans un monde à lui, posé à l'origine.
## C'est la caméra qui tourne, avec ses lumières : la bête est donc toujours éclairée du même côté
## de l'image.
##
## `show_species` montre une bête : sa silhouette tout de suite, puis une ébauche de peau, puis la
## peau entière. Un nouvel appel abandonne le calcul en cours. Cachée, la scène rend son calcul et
## le reprend en revenant. `clear` vide la scène ; quitter l'arbre rend tout.
##
## Essai : `trial`, en bas.

## La bête passe à cette étape (`Step`).
signal step_changed(next: Step)
## La recette est illisible, sans patte, ou son corps ne se construit plus : à l'écran de le dire
## (règle 36).
signal refused

enum Step { EMPTY, SHADE, DRAFT, WHOLE, REFUSED }

const Creature := preload("res://locomotion/creature.gd")
const Looks := preload("res://creature/scripts/skin_presets.gd")
const Membrane := preload("res://ui/membrane.gd")
const Outline := preload("res://creature/outline.gd")
const Plan := preload("res://locomotion/body_plan.gd")
const SKY := preload("res://creature/shaders/studio_sky.gdshader")

## Taille d'une peau à la masse du joueur : celle d'`open_herds.gd`, `PLAYER_SIZE`.
const PLAYER_SIZE := 0.85
const FOV := 24.0
## La caméra au départ : la bête de profil, tête à droite, comme sa silhouette.
const PROFILE := -PI * 0.5
const RISE := 0.12
const RISE_RANGE := Vector2(-0.05, 0.9)
## Un tour en quarante secondes ; il reprend cinq secondes après le dernier geste.
const TURN := TAU / 40.0
const REST := 5.0
## Radians par pixel de souris, et par seconde de manche.
const DRAG := 0.008
const STICK := 2.0
const DEAD := 0.25
## Air laissé autour de la bête, et part de la distance qui reste au plus près.
const MARGIN := 1.14
const NEAREST := 0.36
## La caméra vise un peu sous le milieu du corps, en part de sa demi-hauteur : l'ombre tient dans
## l'image.
const LOW := 0.9
## Le calcul part après ce délai : passer vite d'une bête à l'autre n'en lance aucun.
const DELAY := 0.12
## Un corps se pose caché, pas après pas, jusqu'à ce que sa tête tienne : ses `CALM_STEPS` derniers
## pas l'ont montée ou baissée de moins de `CALM`, en part de la hauteur de hanche. Au moins
## `SETTLE` pas, au plus `SETTLE_MOST`.
const SETTLE := 48
const SETTLE_MOST := 240
const SETTLE_AT_ONCE := 8
const CALM := 0.004
const CALM_STEPS := 16
## Vitesse du point qu'elle regarde, en mètres par seconde.
const GAZE := 15.0
## La silhouette s'efface sur le corps en ce temps.
const FADE := 0.25
## Images où l'on attend le sol du moteur physique avant de le dire.
const FLOOR_WAIT := 120
## Ombre peinte au sol, sous le corps et sous chaque pied : une ombre portée ne se pose pas sur un
## fond transparent.
const SHADOW := 0.5

## Essai : images montrées où l'on suit la tête, son plus grand pas admis en part de la hauteur du
## corps, et secondes laissées aux peaux.
const TRIAL_FRAMES := 30
const TRIAL_STEP := 0.02
const TRIAL_WAIT := 220.0

## La manette agit : manche droit pour tourner, gâchettes pour approcher et éloigner. À couper quand
## elles servent à autre chose dans l'écran.
var listens := true
## Vrai : la bête ne tourne pas d'elle-même, même sans « Mouvement réduit ».
var still := false
## Couleur de la silhouette d'attente.
var shade_tint := Color(Membrane.PALE.lerp(Membrane.SHADE, 0.45), 1.0):
	set(value):
		shade_tint = value
		_shade.queue_redraw()
var step := Step.EMPTY
## Le contour de la bête montrée (`outline.gd`), à réutiliser plutôt qu'à redemander.
var outline := {}
## Angle de la caméra autour de la bête, sa hauteur, et l'approche : 0 toute la bête, 1 au plus
## près.
var yaw := PROFILE
var rise := RISE
var near := 0.0

var _port := SubViewport.new()
var _orbit := Node3D.new()
var _camera := Camera3D.new()
var _sun: DirectionalLight3D
var _air := Environment.new()
var _stand := Stand.new()
var _shade := Control.new()
var _spots := MultiMeshInstance3D.new()
var _recipe := PackedByteArray()
## Cette bête marche redressée (décision 325). `show_species` seul le pose : le corps du joueur et celui de l'éditeur
## gardent leur allure.
var _tall := false
## Genou et jarret arrière liés (`links_hocks`) : une bête, pas un corps de joueur.
var _hocks := false
var _look := {}
var _seed := 0
var _delay := 0.0
## Le corps montré, l'ébauche et la peau entière en route. Un corps en route est hors de l'arbre
## tant que sa peau n'est pas prête, puis dans l'arbre et caché tant qu'il se pose.
var _shown: Creature
var _draft: Creature
var _whole: Creature
var _settled := {}
var _floor_frames := 0
var _rest := 0.0
var _dragging := false
var _fading := 0.0
## Milieu du corps au sol, puis sa demi-hauteur (`y`) ; son rayon ; ce que la caméra vise de près.
var _middle := Vector3.ZERO
var _radius := 0.5
var _face := Vector3.ZERO
var _goal := []


## Le parent d'un corps désigne celui du joueur, toujours calculé en plein : ici, tous le sont à
## leur tour.
class Stand:
	extends Node3D
	var player: Node3D


func _init() -> void:
	stretch = true
	# Le monde du jeu peut être en pause derrière l'écran.
	process_mode = Node.PROCESS_MODE_ALWAYS
	focus_mode = Control.FOCUS_NONE
	_port.own_world_3d = true
	_port.transparent_bg = true
	_port.handle_input_locally = false
	_port.gui_disable_input = true
	_port.msaa_3d = Viewport.MSAA_4X
	add_child(_port)
	_port.add_child(_stand)
	_light()
	_ground()
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.draw.connect(_draw_shade)
	add_child(_shade)


func _ready() -> void:
	resized.connect(_fit_shade)
	_fit_shade()
	_frame(1.0)


func _exit_tree() -> void:
	clear()


## Montre une bête. `entry` : le dictionnaire d'une espèce, tel que `FaunaSim.species` ou la fiche
## le rend (`recipe`, `mass_g`, `seed`, `cover`, `hide`…). `player_mass_g` : la masse du joueur de
## ce voyage, qui règle le grain de la peau comme dans le monde.
func show_species(entry: Dictionary, player_mass_g: float) -> void:
	var share := float(entry.get("mass_g", 0)) / maxf(player_mass_g, 1.0)
	var size_of := PLAYER_SIZE * pow(maxf(share, 0.0001), 1.0 / 3.0)
	var recipe: PackedByteArray = entry.get("recipe", PackedByteArray())
	# Une fiche d'une autre version peut ne plus dire sa robe : le corps est alors refusé, pas
	# l'écran.
	var hide: Variant = entry.get("hide")
	if not hide is Dictionary or hide.is_empty():
		recipe = PackedByteArray()
	var look := Looks.species(entry, size_of) if not recipe.is_empty() else {}
	show_body(recipe, look, int(entry.get("seed", 0)))
	_tall = entry.get("stands_tall", false)
	_hocks = true


## Montre un corps dont on a déjà l'apparence : celui du joueur, ou celui de l'éditeur.
func show_body(recipe: PackedByteArray, look: Dictionary, species_seed := 0) -> void:
	clear()
	outline = Outline.read(recipe)
	if not _can_stand(recipe):
		_enter(Step.REFUSED)
		refused.emit()
		return
	_recipe = recipe
	_look = look
	_seed = species_seed
	_delay = DELAY
	if Outline.is_drawn(outline):
		var box: Rect2 = outline["box"]
		_goal = [Vector3(0.0, box.end.y * 0.5, 0.0), box.size.x * 0.5]
		_frame(1.0)
	_shade.modulate.a = 1.0
	_shade.visible = true
	_shade.queue_redraw()
	_enter(Step.SHADE)


## Un corps lisible, avec au moins une patte : sans hauteur de hanche, `creature.gd` ne respire pas.
func _can_stand(recipe: PackedByteArray) -> bool:
	var body := CreatureBody.new()
	return not recipe.is_empty() and body.load(recipe) and not Plan.read(body).legs.is_empty()


## Vide la scène et abandonne tout calcul en cours.
func clear() -> void:
	for body: Creature in [_shown, _draft, _whole]:
		_drop(body)
	_shown = null
	_draft = null
	_whole = null
	_stand.player = null
	_settled.clear()
	_recipe = PackedByteArray()
	_tall = false
	_hocks = false
	_look = {}
	outline = {}
	_goal = []
	_delay = 0.0
	_rest = 0.0
	_fading = 0.0
	_floor_frames = 0
	_dragging = false
	yaw = PROFILE
	rise = RISE
	near = 0.0
	_shade.visible = false
	_spots.visible = false
	_enter(Step.EMPTY)


## Tourne la bête de `by` radians (`x` autour, `y` vers le haut). Le tour lent attend. Sans effet
## sur la silhouette d'attente, plate.
func turn(by: Vector2) -> void:
	if _shown == null:
		return
	yaw = wrapf(yaw + by.x, -PI, PI)
	rise = clampf(rise + by.y, RISE_RANGE.x, RISE_RANGE.y)
	_rest = REST


## Approche (positif) ou éloigne la bête ; 1 couvre toute la course.
func approach(by: float) -> void:
	if _shown == null:
		return
	near = clampf(near + by, 0.0, 1.0)
	_rest = REST


## Sa voix : `call` ou `alert`. Sans effet tant qu'aucun corps n'est là.
func cry(emotion := "call") -> void:
	if _shown != null:
		_shown.cry(emotion)


## L'échelle de l'image à la distance de la bête, en pixels par mètre.
func pixels_per_metre() -> float:
	return size.y / maxf(2.0 * _camera.position.length() * tan(deg_to_rad(FOV) * 0.5), 0.001)


func _enter(next: Step) -> void:
	if step != next:
		step = next
		step_changed.emit(next)


# --- Gestes ---


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				_dragging = event.pressed
			MOUSE_BUTTON_WHEEL_UP:
				approach(0.08 if event.pressed else 0.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				approach(-0.08 if event.pressed else 0.0)
			_:
				return
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		# La bête suit la souris : la caméra part de l'autre côté.
		turn(Vector2(-event.relative.x, event.relative.y) * DRAG)
		accept_event()


func _steer(delta: float) -> void:
	if not listens:
		return
	var stick := Vector2(
		Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
	)
	if stick.length() > DEAD:
		turn(Vector2(-stick.x, stick.y * 0.6) * STICK * delta)
	var pull := (
		Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT)
	)
	if absf(pull) > DEAD:
		approach(pull * delta)


# --- Déroulement ---


func _process(delta: float) -> void:
	if _recipe.is_empty() or not is_visible_in_tree():
		_dragging = false
		_suspend()
		return
	_steer(delta)
	_grow(delta)
	if _shown != null:
		_rest = maxf(_rest - delta, 0.0)
		if not (_dragging or _rest > 0.0 or still or Membrane.reduced):
			yaw = wrapf(yaw + TURN * delta, -PI, PI)
		_live(_shown, delta)
	if _fading > 0.0:
		_fading = maxf(_fading - delta, 0.0)
		_shade.modulate.a = _fading / FADE
		_shade.visible = _fading > 0.0
	_frame(1.0 - exp(-6.0 * delta))
	if _shade.visible:
		_shade.queue_redraw()


## Cachée avant la peau entière : rien ne se calcule pour personne. Ce qui est montré reste, le
## reste repart au retour.
func _suspend() -> void:
	if step != Step.SHADE and step != Step.DRAFT:
		return
	_drop(_draft)
	_drop(_whole)
	_draft = null
	_whole = null
	_delay = DELAY


func _live(body: Creature, delta: float) -> void:
	# Le regard va au joueur quand il est devant ; `rig.gd` borne la tête.
	# Un regard qui saute le mettrait en alerte : il suit une caméra lancée à la souris de loin.
	var eye := _camera.global_position
	var seen: Vector3 = body.rig.look_target
	if seen != Vector3.INF:
		eye = seen.move_toward(eye, GAZE * delta)
	body.rig.look_target = eye
	_stand.player = body
	body.advance(delta)


func _grow(delta: float) -> void:
	if step == Step.WHOLE:
		return
	if _delay > 0.0:
		_delay -= delta
		if _delay <= 0.0:
			# Les deux de front : une peau déjà en mémoire arrive avant l'ébauche.
			_whole = _start(_look)
			# Au retour d'une scène cachée, l'ébauche peut être déjà montrée.
			if _shown == null:
				var rough := _look.duplicate(true)
				rough["pattern"]["draft"] = true
				rough["down"] = 0
				_draft = _start(rough)
		return
	# Avant toute question à une peau : `is_grown` ne la prend qu'une fois, et une peau ratée se
	# lit à ce moment-là.
	if not _has_floor():
		return
	if _whole != null and _is_settled(_whole):
		_reveal(_whole, Step.WHOLE)
		_whole = null
		_drop(_draft)
		_draft = null
	elif _draft != null and _is_settled(_draft):
		_reveal(_draft, Step.DRAFT)
		_draft = null
	elif _whole == null and _draft == null and _shown == null:
		_shade.visible = false
		_recipe = PackedByteArray()
		_enter(Step.REFUSED)
		refused.emit()


func _start(look: Dictionary) -> Creature:
	var body := Creature.new()
	body.species_seed = _seed
	body.stands_tall = _tall
	body.links_hocks = _hocks
	if body.grow(_recipe, look):
		return body
	body.free()
	return null


## Avance un corps en route ; vrai quand il peut se montrer. Un corps dont la peau a échoué est
## rendu.
func _is_settled(body: Creature) -> bool:
	if not body.is_inside_tree():
		if not body.is_grown():
			return false
		if body._taken.is_empty():
			if body == _whole:
				_whole = null
			else:
				_draft = null
			_drop(body)
			return false
		body.visible = false
		_stand.add_child(body)
		_stand.player = body
		# À l'origine du monde : avec cinq paires de pattes, la pose tire le bassin vers elle.
		body.setup(Vector2.ZERO, 0.0)
		# Ni le vent, ni la pluie, ni le froid du monde derrière l'écran.
		body._weather = null
		body.set_rain(0.0)
		body.set_cold(0.0)
		_settled[body] = Vector2i.ZERO
		return false
	# `x` : pas faits ; `y` : pas calmes d'affilée.
	var pace: Vector2i = _settled[body]
	for k in SETTLE_AT_ONCE:
		var before: float = body.eye_point().y
		_live(body, 1.0 / 60.0)
		var calm := absf(body.eye_point().y - before) < CALM * float(body.plan.hip_height)
		pace = Vector2i(pace.x + 1, pace.y + 1 if calm else 0)
	_settled[body] = pace
	return (pace.x >= SETTLE and pace.y >= CALM_STEPS) or pace.x >= SETTLE_MOST


## Le moteur physique tient-il déjà le sol ? Sans lui, les pattes chercheraient plus bas.
func _has_floor() -> bool:
	var ray := PhysicsRayQueryParameters3D.create(Vector3.UP, Vector3.DOWN)
	if not _stand.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		return true
	_floor_frames += 1
	if _floor_frames == FLOOR_WAIT:
		push_warning("SheetStage: the physics floor is missing")
	return _floor_frames > FLOOR_WAIT


func _reveal(body: Creature, next: Step) -> void:
	_settled.erase(body)
	var before := _shown
	_shown = body
	body.visible = true
	_measure(body)
	if before == null:
		_fading = FADE
		_frame(1.0)
	_drop(before)
	_enter(next)


## Rend un corps, où qu'il en soit. Son fil de calcul s'arrête avec lui (`CreatureBody`).
func _drop(body: Creature) -> void:
	if body == null or not is_instance_valid(body):
		return
	_settled.erase(body)
	if _stand.player == body:
		_stand.player = null
	if body.get_parent() == null:
		body.free()
	else:
		body.visible = false
		body.queue_free()


# --- Cadre ---


## Le corps tel qu'il se tient, ailes repliées : son milieu, son rayon, sa tête.
func _measure(body: Creature) -> void:
	var low := Vector3.INF
	var high := -Vector3.INF
	var pose: Array[Transform3D] = body.rig.shown
	# Les os d'un rayon d'aile restent déplissés : la place de l'aile est celle de sa toile.
	var folded := {}
	for cloth: RefCounted in body._veils.cloths:
		for spot: Vector3 in cloth.ray:
			low = low.min(spot + cloth.origin)
			high = high.max(spot + cloth.origin)
		for chain: PackedInt32Array in cloth.fold.wing.rays:
			for i in chain:
				folded[i] = true
	for i in mini(pose.size(), body.plan.bones.size()):
		if i in folded:
			continue
		var bone: RefCounted = body.plan.bones[i]
		var head := pose[i].origin
		var tail := head + pose[i].basis.y.normalized() * float(bone.length())
		for spot: Array in [[head, bone.radius_head], [tail, bone.radius_tail]]:
			low = low.min(spot[0] - Vector3.ONE * float(spot[1]))
			high = high.max(spot[0] + Vector3.ONE * float(spot[1]))
	if not low.is_finite() or not high.is_finite():
		return
	# Elle regarde la caméra à cet instant : on garde la place de la tête tendue vers l'avant.
	var tip: RefCounted = body.plan.bones[body.plan.head]
	var nape: int = maxi(tip.parent, 0)
	var muzzle: float = tip.tail.distance_to(body.plan.bones[nape].head) + tip.radius_tail
	high.z = maxf(high.z, pose[nape].origin.z + muzzle)
	low.y = minf(low.y, 0.0)
	var middle := (low + high) * 0.5
	var wide := Vector2(high.x - low.x, high.z - low.z)
	_goal = [middle, maxf(wide.x, wide.y) * 0.5]
	_face = body.eye_point()
	_shade_floor(body, middle, wide)


## Distance d'où toute la bête tient dans l'image. De face, sa tête vient vers la caméra : on recule
## d'autant.
func _away() -> float:
	var half := tan(deg_to_rad(FOV) * 0.5)
	var aspect := size.x / maxf(size.y, 1.0)
	var tall := _middle.y * (2.0 - LOW) / half + _radius * 0.7 * absf(cos(yaw))
	return MARGIN * maxf(tall, _radius / (half * maxf(aspect, 0.1)))


## Rapproche le cadre de son but, de cette part.
func _frame(share: float) -> void:
	if not _goal.is_empty():
		_middle = _middle.lerp(_goal[0], share)
		_radius = lerpf(_radius, _goal[1], share)
	var away := _away() * lerpf(1.0, NEAREST, near)
	# Le corps de face vient vers la caméra de tout son rayon : on ne descend pas dedans.
	away = maxf(away, _radius * 1.35)
	var aim := Vector3(_middle.x, _middle.y * LOW, _middle.z)
	_orbit.position = aim.lerp(_face, near * 0.85)
	_orbit.rotation.y = yaw
	_camera.position = Vector3(0.0, sin(rise), cos(rise)) * away
	_camera.rotation.x = -rise
	_camera.near = maxf(away * 0.02, 0.005)
	_camera.far = away * 12.0
	# L'ombre au plus juste : au-delà de la bête, rien n'en porte.
	_sun.directional_shadow_max_distance = away + _radius * 3.0
	# Les reflets tournent avec la caméra, comme les lampes.
	_air.sky_rotation.y = yaw


func _fit_shade() -> void:
	_shade.position = Vector2.ZERO
	_shade.size = size
	_shade.queue_redraw()


## La silhouette d'attente, à la place et à l'échelle du corps qui vient.
func _draw_shade() -> void:
	if not Outline.is_drawn(outline):
		return
	var pace := pixels_per_metre()
	var middle: float = outline["box"].get_center().x
	var foot := Vector2(size.x * 0.5 - middle * pace, size.y * 0.5 + _middle.y * LOW * pace)
	Outline.paint(_shade, outline, foot, pace, shade_tint)


# --- Lumière et sol ---


func _light() -> void:
	var glaze := ShaderMaterial.new()
	glaze.shader = SKY
	var sky := Sky.new()
	sky.sky_material = glaze
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	# Rien du ciel ne se voit : il n'éclaire et ne se reflète que sur la bête.
	_air.background_mode = Environment.BG_CLEAR_COLOR
	_air.sky = sky
	_air.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_air.ambient_light_energy = 0.9
	_air.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_air.tonemap_mode = Environment.TONE_MAPPER_AGX
	_air.tonemap_exposure = 1.25
	_air.ssao_enabled = true
	_air.ssao_radius = 0.2
	_air.ssao_intensity = 1.8
	_camera.environment = _air
	_camera.fov = FOV
	_camera.current = true
	_port.add_child(_orbit)
	_orbit.add_child(_camera)
	_sun = _lamp(Vector3(-42.0, -38.0, 0.0), Color(1.0, 0.945, 0.87), 1.9)
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.shadow_bias = 0.03
	_sun.shadow_normal_bias = 1.2
	_sun.light_angular_distance = 1.5
	# Un contre-jour froid détache le dos du fond.
	_lamp(Vector3(-24.0, 148.0, 0.0), Color(0.78, 0.89, 1.0), 1.3)


func _lamp(angles: Vector3, color: Color, energy: float) -> DirectionalLight3D:
	var lamp := DirectionalLight3D.new()
	lamp.rotation_degrees = angles
	lamp.light_color = color
	lamp.light_energy = energy
	_orbit.add_child(lamp)
	return lamp


## Un sol invisible qui porte les pattes, et l'ombre peinte dessus.
func _ground() -> void:
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 1.0, 60.0)
	var shape := CollisionShape3D.new()
	shape.shape = box
	shape.position.y = -0.5
	var slab := StaticBody3D.new()
	slab.add_child(shape)
	_port.add_child(slab)
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	fade.colors = PackedColorArray(
		[Color(0, 0, 0, SHADOW), Color(0, 0, 0, SHADOW * 0.45), Color(0, 0, 0, 0)]
	)
	var spot := GradientTexture2D.new()
	spot.gradient = fade
	spot.fill = GradientTexture2D.FILL_RADIAL
	spot.fill_from = Vector2(0.5, 0.5)
	spot.fill_to = Vector2(1.0, 0.5)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.albedo_texture = spot
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	plane.material = paint
	_spots.multimesh = MultiMesh.new()
	_spots.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_spots.multimesh.mesh = plane
	_spots.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spots.visible = false
	_port.add_child(_spots)


## Une tache sous le corps, une plus petite sous chaque pied.
func _shade_floor(body: Creature, middle: Vector3, wide: Vector2) -> void:
	var places: Array[Transform3D] = []
	var broad := Basis.from_scale(Vector3(wide.x * 1.5, 1.0, wide.y * 1.15))
	places.append(Transform3D(broad, Vector3(middle.x, 0.0, middle.z)))
	for leg: RefCounted in body.plan.legs:
		var bone: RefCounted = body.plan.bones[leg.paw]
		var pose: Transform3D = body.rig.shown[leg.paw]
		var foot := pose.origin + pose.basis.y.normalized() * float(bone.length()) * 0.5
		var size_of := maxf(float(bone.length()) * 1.6, float(bone.radius_head) * 5.0)
		var small := Basis.from_scale(Vector3(size_of, 1.0, size_of))
		places.append(Transform3D(small, Vector3(foot.x, 0.0, foot.z)))
	_spots.multimesh.instance_count = places.size()
	for i in places.size():
		# Un rien d'écart : deux taches au même niveau scintillent.
		places[i].origin.y = 0.0004 * _radius * (i + 1)
		_spots.multimesh.set_instance_transform(i, places[i])
	_spots.visible = true


# --- Essai ---


## Preuve sans fenêtre, lancée par un script de `--script` : chaque bête de `entries` passe de la
## silhouette à la peau entière, sa tête ne saute pas sur les premières images montrées, feuilleter
## vite ne laisse rien. `fresh` : deux bêtes que rien n'a encore bâties ; la scène est cachée,
## passe de l'une à l'autre et se ferme en plein calcul de leur peau. `legless` : une recette sans
## patte, à refuser. Rend `SHEET: PASS` ou `SHEET: FAIL <raison>`.
static func trial(
	tree: SceneTree,
	entries: Array[Dictionary],
	player_mass_g: float,
	fresh: Array[Dictionary] = [],
	legless := PackedByteArray()
) -> bool:
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var faults := PackedStringArray()
	var stage: SubViewportContainer = new()
	stage.size = Vector2(480.0, 320.0)
	tree.root.add_child(stage)
	for entry in entries:
		var name_of := str(entry.get("breed", entry["number"]))
		stage.show_species(entry, player_mass_g)
		if not Outline.is_drawn(stage.outline):
			faults.append(name_of + ": no outline")
		var from := Time.get_ticks_msec()
		var seen := {Step.DRAFT: PackedFloat32Array(), Step.WHOLE: PackedFloat32Array()}
		while Time.get_ticks_msec() - from < TRIAL_WAIT * 1000.0:
			await tree.process_frame
			if stage.step == Step.REFUSED or seen[Step.WHOLE].size() >= TRIAL_FRAMES:
				break
			if stage.step in seen and seen[stage.step].size() < TRIAL_FRAMES:
				seen[stage.step].append(stage._shown.eye_point().y)
		if seen[Step.WHOLE].size() < TRIAL_FRAMES:
			faults.append("%s: stopped at step %d" % [name_of, stage.step])
			continue
		for kind: Step in seen:
			var line: PackedFloat32Array = seen[kind]
			var leap := 0.0
			for i in range(1, line.size()):
				leap = maxf(leap, absf(line[i] - line[i - 1]))
			var part: float = leap / (stage._middle.y * 2.0)
			print(
				(
					"SHEET: %s, %s, head %s m, worst step %.2f %% of the height"
					% [name_of, "draft" if kind == Step.DRAFT else "whole", line, part * 100.0]
				)
			)
			if part > TRIAL_STEP:
				faults.append("%s: the head leaps" % name_of)
	# Feuilleter vite.
	for i in 24:
		stage.show_species(entries[i % entries.size()], player_mass_g)
		for k in 3 + i % 9:
			await tree.process_frame
	for bad: PackedByteArray in [PackedByteArray([1, 2, 3]), legless]:
		stage.show_species(entries[0].merged({"recipe": bad}, true), player_mass_g)
		if stage.step != Step.REFUSED:
			faults.append("a recipe of %d bytes is not refused" % bad.size())
	if not legless.is_empty() and not CreatureBody.new().load(legless):
		faults.append("the legless recipe is not a body")
	if fresh.size() > 1:
		faults.append_array(await _cut_short(tree, stage, fresh, player_mass_g))
	else:
		await _longest(tree, stage.queue_free)
	var left := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) - orphans
	if left > 0:
		faults.append("%d orphan nodes" % left)
	print("SHEET: PASS" if faults.is_empty() else "SHEET: FAIL " + ", ".join(faults))
	return faults.is_empty()


## Cache la scène, change de bête, puis ferme, chaque fois en plein calcul d'une peau neuve.
static func _cut_short(
	tree: SceneTree, stage: Control, fresh: Array[Dictionary], player_mass_g: float
) -> PackedStringArray:
	var faults := PackedStringArray()
	var starts := PackedFloat32Array()
	stage.show_species(fresh[0], player_mass_g)
	starts.append(await _until_computing(tree, stage))
	var hidden := await _longest(tree, stage.hide)
	if stage._whole != null or stage._draft != null:
		faults.append("hidden, it still computes")
	stage.show()
	starts.append(await _until_computing(tree, stage))
	var swapped := await _longest(tree, stage.show_species.bind(fresh[1], player_mass_g))
	starts.append(await _until_computing(tree, stage))
	var closed := await _longest(tree, stage.queue_free)
	if starts.has(-1.0):
		faults.append("no skin was being computed when cut")
	print(
		(
			"SHEET: longest frame, starting %s ms, hiding %.1f ms, changing %.1f ms, closing %.1f ms"
			% [starts, hidden, swapped, closed]
		)
	)
	return faults


## Attend que la peau entière soit en route, et pas finie. Rend la plus longue image, en
## millisecondes, ou -1.
static func _until_computing(tree: SceneTree, stage: Control) -> float:
	var worst := 0
	var last := Time.get_ticks_usec()
	var after := 0
	for i in 100000:
		await tree.process_frame
		var now := Time.get_ticks_usec()
		worst = maxi(worst, now - last)
		last = now
		after += int(stage._whole != null)
		if after > 5:
			break
	var body: Creature = stage._whole
	var busy: bool = body != null and not body.is_inside_tree() and body._taken.is_empty()
	return worst * 0.001 if busy and stage.step == Step.SHADE else -1.0


## Fait `act`, et rend la plus longue des trente images qui suivent, en millisecondes.
static func _longest(tree: SceneTree, act: Callable) -> float:
	var worst := 0
	var last := Time.get_ticks_usec()
	act.call()
	for i in 30:
		await tree.process_frame
		var now := Time.get_ticks_usec()
		worst = maxi(worst, now - last)
		last = now
	return worst * 0.001
