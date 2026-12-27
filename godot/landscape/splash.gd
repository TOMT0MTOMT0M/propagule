extends Node3D
## Éclaboussure d'entrée dans l'eau : une gerbe de gouttes qui retombent, et une onde sur la surface
## (trail.gd). Rendu seulement : qui entre dans l'eau, et avec quelle force, est décidé ailleurs.

var trail: Node

var _drop := SphereMesh.new()
var _spray := QuadMesh.new()


func _init() -> void:
	_drop.radius = 0.0055
	_drop.height = 0.045
	_drop.radial_segments = 6
	_drop.rings = 3
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.75, 0.83, 0.90, 0.6)
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.roughness = 0.08
	water.emission_enabled = true
	water.emission = Color(0.12, 0.14, 0.17)
	_drop.material = water
	# Embruns : de petits paquets d'eau pulvérisée qui donnent son volume à la gerbe.
	var soft := GradientTexture2D.new()
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 1.0, 1.0, 0.45))
	ramp.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	soft.gradient = ramp
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	var mist := StandardMaterial3D.new()
	mist.albedo_texture = soft
	mist.albedo_color = Color(0.82, 0.87, 0.93)
	mist.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mist.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mist.billboard_keep_scale = true
	mist.vertex_color_use_as_albedo = true
	mist.emission_enabled = true
	mist.emission = Color(0.22, 0.25, 0.29)
	_spray.size = Vector2.ONE * 0.055
	_spray.material = mist


## `at` : point de la surface ; `force` : de 0 (un pas) à 1 (un plongeon). `tune` : reçoit chaque
## émetteur pour le retoucher avant qu'il parte. Après, changer son nombre de gouttes refait son tampon
## sans le remplir : une image peut montrer des gouttes de taille et de place quelconques.
func burst(at: Vector3, force: float, tune := Callable()) -> void:
	force = clampf(force, 0.05, 1.0)
	# Colonne centrale, couronne plus évasée, puis les embruns.
	_jet(at, _drop, int(80.0 + 620.0 * force), 0.55 + 0.4 * force, 0.08 + 0.14 * force, 26.0, 1.4 + 2.4 * force, tune)
	_jet(at, _drop, int(60.0 + 500.0 * force), 0.4 + 0.3 * force, 0.16 + 0.24 * force, 62.0, 1.0 + 1.7 * force, tune)
	_jet(at, _spray, int(40.0 + 260.0 * force), 0.4 + 0.45 * force, 0.10 + 0.20 * force, 50.0, 0.7 + 1.3 * force, tune)
	if trail != null:
		trail.ripple(Vector2(at.x, at.z), 0.07 + 0.18 * force, -0.5 - 0.6 * force)


## Gouttes et embruns après les nappes d'eau. Une nappe qui relit l'image et couvre tout effaçait les gouttes
## qui volent devant elle quand le moteur la dessinait après : lui trie par la distance au milieu de la nappe.
func over_water() -> void:
	for mesh: PrimitiveMesh in [_drop, _spray]:
		mesh.material.render_priority = 1


## Fait compiler gouttes et embruns derrière le rideau du chargement (`ShaderWarmup`), sinon la
## première entrée dans l'eau fige l'image.
func warm(warmup: Node) -> int:
	for mesh: Mesh in [_drop, _spray]:
		var one := _drops(mesh, 1, 1.0, 0.05, 10.0, 0.5)
		one.one_shot = false
		one.emitting = true
		warmup.add_node(one)
	return 2


func _jet(at: Vector3, mesh: Mesh, amount: int, life: float, radius: float, spread: float, speed: float, tune: Callable) -> void:
	var drops := _drops(mesh, amount, life, radius, spread, speed)
	if tune.is_valid():
		tune.call(drops)
	add_child(drops)
	drops.global_position = at
	drops.finished.connect(drops.queue_free)
	drops.emitting = true


func _drops(mesh: Mesh, amount: int, life: float, radius: float, spread: float, speed: float) -> CPUParticles3D:
	var drops := CPUParticles3D.new()
	drops.mesh = mesh
	drops.one_shot = true
	drops.amount = amount
	drops.lifetime = life
	drops.explosiveness = 0.92
	drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	drops.emission_sphere_radius = radius
	drops.direction = Vector3.UP
	drops.spread = spread
	drops.initial_velocity_min = speed * 0.35
	drops.initial_velocity_max = speed
	drops.gravity = Vector3(0.0, -9.8, 0.0)
	drops.particle_flag_align_y = mesh == _drop
	drops.scale_amount_min = 0.25
	drops.scale_amount_max = 1.3
	drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return drops
