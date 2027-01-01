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
## Hauteur de la boîte qui porte la tache (m), et ce qu'une pente l'entraîne vers le bas, en rayons pour une pente de 45°.
const HIGH := 0.24
const RUNS := 0.8

const STAIN := preload("res://creature/shaders/stain.gdshader")

static var _bit: CapsuleMesh
static var _meat: StandardMaterial3D

var _stains: Array[MeshInstance3D] = []


## Une bouchée a cédé. `at` : où, dans le monde ; `ground` : le point du sol au pied de la carcasse, du côté du mangeur
## (`foot` de `wounds.gd` : sous la plaie même, le corps cacherait tout) ; `wide` : la demi-largeur de la bouche, une petite
## salit moins ; `up` : la normale du sol, la tache descend un peu la pente.
func spill(at: Vector3, ground: Vector3, wide: float, up := Vector3.UP) -> void:
	_crumble(at, ground, wide)
	_stain(ground, clampf(wide / 0.08, 0.4, 1.2), up)


## Le fragment, fait d'avance derrière le rideau du chargement.
static func warm() -> void:
	if _bit != null:
		return
	_bit = CapsuleMesh.new()
	_bit.radius = 0.24
	_bit.height = 1.0
	_bit.radial_segments = 5
	_bit.rings = 1
	var meat := StandardMaterial3D.new()
	# Entre `meat_red` et `meat_dark` de `skin_bitten.gdshader`.
	meat.albedo_color = Color(0.29, 0.105, 0.126)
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


func _stain(at: Vector3, share: float, up: Vector3) -> void:
	var near: MeshInstance3D
	for one in _stains:
		var gap := one.global_position.distance_to(at)
		if gap < SAME or _stains.size() >= STAINS:
			if near == null or gap < near.global_position.distance_to(at):
				near = one
	var wide := FIRST * share
	if near == null:
		near = MeshInstance3D.new()
		near.mesh = BoxMesh.new()
		var paint := ShaderMaterial.new()
		paint.shader = STAIN
		paint.set_shader_parameter("number", fposmod(at.x * 12.9 + at.z * 78.2, 40.0))
		near.material_override = paint
		near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(near)
		var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
		near.global_transform = Transform3D(Basis(side, up, side.cross(up)), at + Vector3(up.x, 0.0, up.z) * wide * RUNS)
		near.scale = Vector3(0.04, HIGH, 0.04)
		_stains.append(near)
	else:
		wide = minf(float(near.get_meta(&"wide")) + MORE * share, WIDEST)
	near.set_meta(&"wide", wide)
	var grown := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	grown.tween_property(near, "scale", Vector3(wide * 2.0, HIGH, wide * 2.0), SEEP)
