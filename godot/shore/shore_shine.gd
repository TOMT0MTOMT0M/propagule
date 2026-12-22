extends Node
## Ce qui fait lire la scène sans rien changer aux règles : cadrage rapproché, contre-jour et
## ombre de contact sous les corps, lueur de nuit, yeux de la chasseuse. Lit l'âge de la rive et
## passe après lui à chaque image ; les corps et leurs matières ne sont pas touchés.

## Couche visuelle des corps : les lumières d'appoint n'éclairent qu'eux.
const BODIES := 1 << 10
## Distance de la caméra, en longueurs de patte.
const REACH := 3.7
const RIM_TONE := Color(1.0, 0.90, 0.72)
const RIM_NIGHT := Color(0.55, 0.72, 1.0)
const WARM := Color(1.0, 0.62, 0.24)
## Rouge-orangé : le danger.
const EYES := Color(1.0, 0.34, 0.12)

var _shore: Node
var _rim := DirectionalLight3D.new()
var _fill := DirectionalLight3D.new()
var _glow := OmniLight3D.new()
var _shades: Array[Decal] = []
var _eyes: Array[MeshInstance3D] = []
var _eye_light := OmniLight3D.new()
var _rest := Transform3D.IDENTITY
var _resting := false
var _clock := 0.0


func _init(shore: Node) -> void:
	_shore = shore
	process_priority = 10


func _ready() -> void:
	var player: Node3D = _shore.player
	_shore._reach = float(player.body.capabilities()["leg_length"]) * REACH
	for body: Node3D in [player, _shore.hunter]:
		for part: VisualInstance3D in body.find_children("*", "VisualInstance3D", true, false):
			part.layers |= BODIES
		var shade := _shade()
		_shades.append(shade)
		add_child(shade)
	for light: DirectionalLight3D in [_rim, _fill]:
		light.light_cull_mask = BODIES
		light.shadow_enabled = false
		light.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
		light.light_volumetric_fog_energy = 0.0
		add_child(light)
	_glow.light_color = WARM
	_glow.omni_range = 1.3
	_glow.omni_attenuation = 2.0
	_glow.light_volumetric_fog_energy = 0.0
	add_child(_glow)
	var dot := _dot()
	for i in 2:
		var eye := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.material = dot
		eye.mesh = quad
		eye.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(eye)
		_eyes.append(eye)
	_eye_light.light_color = EYES
	_eye_light.omni_range = 1.8
	add_child(_eye_light)


func _process(delta: float) -> void:
	if _shore.now.is_empty():
		return
	_clock += delta
	var camera: Camera3D = _shore.land.walker.camera
	var night: float = _shore._light.night
	if not _shore._brooding:
		_frame(camera, delta)
	_light_bodies(camera, night)
	_ground_bodies()
	_watch_hunter(camera, night)
	_shore._hud.day = _shore._day


## Au repos, la vue reste assez près pour voir la créature dormir.
func _frame(camera: Camera3D, delta: float) -> void:
	var resting: bool = _shore.now["resting"]
	if not resting:
		_resting = false
		return
	var den: Node3D = _shore.den
	var out: Vector2 = den.place + den.mouth * 4.4 + den.mouth.orthogonal() * 1.6
	var floor_y: float = _shore.land.ground.height(out.x, out.y)
	var eye := Vector3(out.x, maxf(floor_y + 0.5, den.position.y + 1.0), out.y)
	var target: Vector3 = _shore.player.position
	target.y = _shore.player.rig.pose[0].origin.y
	var wanted := Transform3D(Basis.IDENTITY, eye).looking_at(target + Vector3.UP * 0.25)
	if not _resting:
		_rest = camera.global_transform
		_resting = true
	_rest = _rest.interpolate_with(wanted, 1.0 - exp(-2.0 * delta))
	camera.global_transform = _rest


## Un liseré venu de derrière détache le corps du sol ; un appoint de face garde sa couleur.
func _light_bodies(camera: Camera3D, night: float) -> void:
	var ahead := -camera.global_basis.z
	ahead.y = 0.0
	ahead = ahead.normalized()
	var side := ahead.cross(Vector3.UP)
	_rim.basis = Basis.looking_at((-ahead * 0.8 + side * 0.6 + Vector3.DOWN * 0.75).normalized())
	_rim.light_color = RIM_TONE.lerp(RIM_NIGHT, night)
	_rim.light_energy = lerpf(3.2, 1.6, night)
	_fill.basis = Basis.looking_at((ahead - side * 0.4 + Vector3.DOWN * 0.45).normalized())
	_fill.light_color = Color.WHITE.lerp(RIM_NIGHT, night)
	_fill.light_energy = lerpf(0.55, 0.45, night)
	var player: Node3D = _shore.player
	var at: Vector3 = player.rig.pose[0].origin
	_glow.global_position = at + Vector3.UP * 0.3 - ahead * 0.25
	_glow.visible = night > 0.05
	# Au gîte, sous la dalle, l'appoint ne doit pas peindre la pierre en orangé.
	var nook := 0.15 if _shore.now["sheltered"] else 1.0
	_glow.light_energy = 0.24 * nook * night * (0.9 + 0.1 * sin(_clock * 1.7))


func _ground_bodies() -> void:
	var bodies: Array = [_shore.player, _shore.hunter]
	for i in bodies.size():
		var body: Node3D = bodies[i]
		var at: Vector2 = body.motor.position
		var ground: float = _shore.land.ground.height(at.x, at.y)
		var hip: float = body.plan.hip_height
		var high: float = body.rig.pose[0].origin.y - ground
		# En vol, l'ombre s'élargit aux voiles et pâlit avec la hauteur : elle dit où l'on est.
		var aloft: float = 1.0 if body.motor.flying else 0.0
		var reach: float = hip * 3.0 + 25.0 * aloft
		_shades[i].visible = _shore.land.depth_at(at) < 0.05 and high < reach
		var wide: float = lerpf(hip * 1.5, body.span() * 0.8, aloft)
		_shades[i].size = Vector3(wide, maxf(hip * 0.9, 0.35), hip * 2.8)
		_shades[i].albedo_mix = 1.0 - 0.7 * aloft * clampf(high / reach, 0.0, 1.0)
		_shades[i].global_transform = Transform3D(
			Basis(Vector3.UP, atan2(body.motor.forward().x, body.motor.forward().y)),
			Vector3(at.x, ground, at.y)
		)


## Deux braises : on la voit venir de loin, surtout quand elle a choisi sa proie.
func _watch_hunter(camera: Camera3D, night: float) -> void:
	var hunter: Node3D = _shore.hunter
	var mood: int = _shore.now["mood"]
	var head: Vector3 = hunter.eye_point()
	var ahead: Vector2 = hunter.motor.forward()
	var side := Vector3(-ahead.y, 0.0, ahead.x)
	var far := camera.global_position.distance_to(head)
	var keen := 1.0 if mood in [3, 4] else 0.35 + 0.35 * night
	# Taille minimale à l'écran : de loin, les yeux restent deux points.
	var width := maxf(0.045, far * 0.0075) * (0.8 + 0.4 * keen)
	if mood == 3:
		width *= 1.0 + 0.3 * sin(_clock * 9.0)
	for i in 2:
		var eye := _eyes[i]
		# Avancée vers l'œil du joueur, pour que la tête ne les mange pas.
		var near := (camera.global_position - head).normalized() * 0.16
		eye.global_position = head + near + side * (0.06 if i == 0 else -0.06)
		eye.scale = Vector3.ONE * width
		eye.transparency = 1.0 - keen
	_eye_light.global_position = head + Vector3(ahead.x, 0.2, ahead.y) * 0.25
	_eye_light.light_energy = 0.9 * keen

	_shore._hud.reach = 280.0
	# Les chevrons visent l'endroit où elle est à l'image, pas seulement son cap au sol.
	if mood in [3, 4] and not camera.is_position_behind(head):
		var middle := camera.get_viewport().get_visible_rect().size * 0.5
		var to := camera.unproject_position(head) - middle
		# Les chevrons s'arrêtent avant elle au lieu de la couvrir.
		_shore._hud.reach = clampf(to.length() - 130.0, 130.0, 280.0)
		if to.length() > 60.0:
			_shore._hud.threaten(to.angle() + PI * 0.5)


func _shade() -> Decal:
	var shade := Decal.new()
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	fade.colors = PackedColorArray(
		[Color(0, 0, 0, 0.75), Color(0, 0, 0, 0.45), Color(0, 0, 0, 0.0)]
	)
	shade.texture_albedo = _radial(fade)
	shade.upper_fade = 0.6
	shade.lower_fade = 0.6
	shade.normal_fade = 0.3
	return shade


func _dot() -> StandardMaterial3D:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.22, 0.45, 1.0])
	fade.colors = PackedColorArray(
		[Color(1.0, 0.85, 0.65, 1.0), Color(EYES, 0.95), Color(EYES, 0.25), Color(EYES, 0.0)]
	)
	var dot := StandardMaterial3D.new()
	dot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dot.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	dot.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	dot.billboard_keep_scale = true
	dot.albedo_texture = _radial(fade)
	dot.albedo_color = Color(2.2, 2.2, 2.2)
	dot.disable_fog = true
	return dot


func _radial(fade: Gradient) -> GradientTexture2D:
	var made := GradientTexture2D.new()
	made.gradient = fade
	made.width = 96
	made.height = 96
	made.fill = GradientTexture2D.FILL_RADIAL
	made.fill_from = Vector2(0.5, 0.5)
	made.fill_to = Vector2(1.0, 0.5)
	return made
