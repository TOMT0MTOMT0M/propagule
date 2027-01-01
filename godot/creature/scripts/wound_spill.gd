extends Node3D
## Ce qui tombe d'une plaie (spec 054, règle 20) : à la rupture, quelques fragments sombres ; au sol, une tache qui grandit
## peu. Aucun jet, aucune goutte qui vole : le cœur ne bat plus. Sobre exprès : on doit voir un repas, pas un effet.
##
## Enfant du corps : il suit le corps quand l'origine du monde se déplace. Une fois couché, le corps ne bouge plus.

## Taches au plus, par carcasse ; rayon de départ, ce qu'ajoute une bouchée, et au plus (m).
const STAINS := 3
const FIRST := 0.16
const MORE := 0.06
const WIDEST := 0.35
## Une bouchée à moins de tant de mètres d'une tache la fait grandir, au lieu d'en ouvrir une.
const SAME := 0.8
## Secondes que met la tache à s'étendre.
const SEEP := 6.0
## Fragments à une rupture.
const BITS := 5
const DARK := Color(0.085, 0.022, 0.016)
const SIDE := 96

static var _blot: ImageTexture
static var _matte: ImageTexture
static var _bit: BoxMesh

var _stains: Array[Decal] = []


## Une bouchée a cédé. `at` : où, dans le monde ; `away` : la normale de la peau ; `ground` : la hauteur du sol dessous ;
## `wide` : la demi-largeur de la bouche. Une petite bouche salit moins.
func spill(at: Vector3, away: Vector3, ground: float, wide: float) -> void:
	_crumble(at, away, maxf(at.y - ground, 0.05), wide)
	_stain(Vector3(at.x, ground, at.z), clampf(wide / 0.08, 0.4, 1.2))


## L'image de la tache et le fragment, faits d'avance derrière le rideau du chargement.
static func warm() -> void:
	if _blot != null:
		return
	var noise := FastNoiseLite.new()
	noise.seed = 54
	noise.frequency = 0.045
	noise.fractal_octaves = 4
	var image := Image.create_empty(SIDE, SIDE, true, Image.FORMAT_RGBA8)
	for y in SIDE:
		for x in SIDE:
			var off := Vector2(x + 0.5, y + 0.5) / SIDE * 2.0 - Vector2.ONE
			var rough := noise.get_noise_2d(x, y)
			# Un bord inégal, et des grains de terre qui percent : bue par le sol, jamais une flaque.
			var body := smoothstep(0.0, 0.30, 0.72 + rough * 0.55 - off.length())
			var soaked := 0.72 + 0.9 * noise.get_noise_2d(x * 5.0 + 300.0, y * 5.0)
			image.set_pixel(x, y, Color(DARK, clampf(body * soaked, 0.0, 0.88)))
	image.generate_mipmaps()
	_blot = ImageTexture.create_from_image(image)
	# Ombre, rugosité, métal : à peine plus lisse que la terre.
	var flat := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	flat.fill(Color(1.0, 0.62, 0.0, 1.0))
	_matte = ImageTexture.create_from_image(flat)
	_bit = BoxMesh.new()
	_bit.size = Vector3(1.0, 0.45, 0.7)
	var meat := StandardMaterial3D.new()
	meat.albedo_color = Color(0.17, 0.040, 0.032)
	meat.roughness = 0.55
	_bit.material = meat


func _crumble(at: Vector3, away: Vector3, high: float, wide: float) -> void:
	warm()
	var bits := CPUParticles3D.new()
	bits.one_shot = true
	bits.emitting = false
	bits.amount = BITS
	bits.explosiveness = 0.85
	bits.mesh = _bit
	# Ils disparaissent en touchant le sol.
	bits.lifetime = clampf(sqrt(2.0 * high / 9.8) + 0.06, 0.15, 0.9)
	bits.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	bits.emission_sphere_radius = wide * 0.6
	bits.direction = (away + Vector3.DOWN * 0.8).normalized()
	bits.spread = 35.0
	bits.initial_velocity_min = 0.15
	bits.initial_velocity_max = 0.55
	bits.gravity = Vector3.DOWN * 9.8
	bits.angle_min = -180.0
	bits.angle_max = 180.0
	bits.scale_amount_min = clampf(wide * 0.07, 0.003, 0.008)
	bits.scale_amount_max = clampf(wide * 0.16, 0.006, 0.016)
	bits.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bits)
	bits.global_position = at
	bits.finished.connect(bits.queue_free)
	bits.emitting = true


func _stain(at: Vector3, share: float) -> void:
	var near: Decal
	for one in _stains:
		var gap := one.global_position.distance_to(at)
		if gap < SAME or _stains.size() >= STAINS:
			if near == null or gap < near.global_position.distance_to(at):
				near = one
	var wide := FIRST * share
	if near == null:
		warm()
		near = Decal.new()
		near.texture_albedo = _blot
		near.texture_orm = _matte
		near.size = Vector3(0.04, 0.5, 0.04)
		near.upper_fade = 2.0
		near.lower_fade = 0.6
		near.normal_fade = 0.35
		near.distance_fade_enabled = true
		near.distance_fade_begin = 22.0
		near.distance_fade_length = 8.0
		add_child(near)
		near.global_position = at
		near.rotation.y = fposmod(at.x * 12.9 + at.z * 78.2, TAU)
		_stains.append(near)
	else:
		wide = minf(float(near.get_meta(&"wide")) + MORE * share, WIDEST)
	near.set_meta(&"wide", wide)
	var grown := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	grown.tween_property(near, "size", Vector3(wide * 2.0, 0.5, wide * 2.0), SEEP)
