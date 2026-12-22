extends Node3D
## Éclaboussure d'entrée dans l'eau : une gerbe de gouttes qui retombent, et une onde sur la surface
## (trail.gd). Rendu seulement : qui entre dans l'eau, et avec quelle force, est décidé ailleurs.

var trail: Node

var _drop := SphereMesh.new()


func _init() -> void:
	_drop.radius = 0.0045
	_drop.height = 0.04
	_drop.radial_segments = 6
	_drop.rings = 3
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.75, 0.83, 0.90, 0.75)
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.roughness = 0.08
	water.emission_enabled = true
	water.emission = Color(0.12, 0.14, 0.17)
	_drop.material = water


## `at` : point de la surface ; `force` : de 0 (un pas) à 1 (un plongeon).
func burst(at: Vector3, force: float) -> void:
	force = clampf(force, 0.05, 1.0)
	var drops := CPUParticles3D.new()
	drops.mesh = _drop
	drops.one_shot = true
	drops.amount = int(60.0 + 440.0 * force)
	drops.lifetime = 0.45 + 0.35 * force
	drops.explosiveness = 0.92
	drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	drops.emission_sphere_radius = 0.08 + 0.18 * force
	drops.direction = Vector3.UP
	drops.spread = 48.0
	drops.initial_velocity_min = 0.6
	drops.initial_velocity_max = 1.2 + 1.8 * force
	drops.gravity = Vector3(0.0, -9.8, 0.0)
	drops.particle_flag_align_y = true
	drops.scale_amount_min = 0.35
	drops.scale_amount_max = 1.3
	drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(drops)
	drops.global_position = at
	drops.finished.connect(drops.queue_free)
	drops.emitting = true
	if trail != null:
		trail.ripple(Vector2(at.x, at.z), 0.07 + 0.18 * force, -0.5 - 0.6 * force)
