extends Node3D
## Ce qui tombe d'une plaie (spec 054, règle 20) : à la rupture, quelques fragments sombres ; au sol, une tache qui grandit
## peu. Aucun jet, aucune goutte qui vole : le cœur ne bat plus. Sobre exprès : on doit voir un repas, pas un effet.
##
## Enfant du corps : il suit le corps quand l'origine du monde se déplace. Une fois couché, le corps ne bouge plus.

## Taches au plus, par carcasse ; rayon de départ, ce qu'ajoute une bouchée, et au plus (m).
const STAINS := 3
const FIRST := 0.19
const MORE := 0.06
const WIDEST := 0.35
## Une bouchée à moins de tant de mètres d'une tache la fait grandir, au lieu d'en ouvrir une.
const SAME := 0.8
## Secondes que met la tache à s'étendre.
const SEEP := 6.0
## Fragments à une rupture.
const BITS := 7
const DARK := Color(0.21, 0.075, 0.055)
const SIDE := 96

static var _blot: ImageTexture
static var _matte: ImageTexture
static var _bit: CapsuleMesh
static var _meat: StandardMaterial3D

var _stains: Array[Decal] = []


## Une bouchée a cédé. `at` : où, dans le monde ; `ground` : le point du sol sous la gueule du mangeur, au pied de la
## carcasse (sous la plaie même, le corps cacherait tout) ; `wide` : la demi-largeur de la bouche. Une petite salit moins.
func spill(at: Vector3, ground: Vector3, wide: float) -> void:
	_crumble(at, ground, wide)
	_stain(ground, clampf(wide / 0.08, 0.4, 1.2))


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
			var soaked := 0.80 + 0.5 * noise.get_noise_2d(x * 5.0 + 300.0, y * 5.0)
			image.set_pixel(x, y, Color(DARK, clampf(body * soaked, 0.0, 0.88)))
	image.generate_mipmaps()
	_blot = ImageTexture.create_from_image(image)
	# Ombre, rugosité, métal : à peine plus lisse que la terre.
	var flat := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	flat.fill(Color(1.0, 0.62, 0.0, 1.0))
	_matte = ImageTexture.create_from_image(flat)
	_bit = CapsuleMesh.new()
	_bit.radius = 0.24
	_bit.height = 1.0
	_bit.radial_segments = 5
	_bit.rings = 1
	var meat := StandardMaterial3D.new()
	meat.albedo_color = Color(0.50, 0.15, 0.12)
	meat.roughness = 0.75
	meat.metallic_specular = 0.25
	_meat = meat


## Ils partent avec la tête qui recule, et tombent à ses pieds. Lâchés, pas lancés.
func _crumble(at: Vector3, ground: Vector3, wide: float) -> void:
	warm()
	var bits := CPUParticles3D.new()
	bits.one_shot = true
	bits.emitting = false
	bits.amount = BITS
	bits.explosiveness = 0.85
	bits.mesh = _bit
	bits.material_override = _meat
	# Ils disparaissent en touchant le sol.
	var rise := 0.9
	var fall := rise / 9.8 + sqrt(pow(rise / 9.8, 2.0) + 2.0 * maxf(at.y - ground.y, 0.05) / 9.8)
	bits.lifetime = clampf(fall, 0.15, 0.9)
	var throw := Vector3(ground.x - at.x, 0.0, ground.z - at.z) / bits.lifetime + Vector3.UP * rise
	bits.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	bits.emission_sphere_radius = wide * 0.6
	bits.direction = throw.normalized()
	bits.spread = 9.0
	bits.initial_velocity_min = throw.length() * 0.75
	bits.initial_velocity_max = throw.length() * 1.05
	bits.gravity = Vector3.DOWN * 9.8
	bits.angle_min = -180.0
	bits.angle_max = 180.0
	bits.scale_amount_min = clampf(wide * 0.10, 0.003, 0.012)
	bits.scale_amount_max = clampf(wide * 0.28, 0.006, 0.028)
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
