extends Node3D
## Banc de la glissade : chaque corps emporté sur un plan incliné, face à la pente, dos à elle et de
## flanc. Le mouvement est donné à la pose par `BodyRig.lead` ; aucune règle de jeu ici.
## `godot --path godot --fixed-fps 60 res://locomotion/slide_shot.tscn -- --out=<dossier>
## [--angle=50] [--only=0,1,2] [--ways=down,up,flank] [--at=0,0.15,0.5,1.2,2.2,3] [--stop=2.6]
## [--from=0.4]`
## Une image par instant : `<corps>-<sens>-<rang>.png`. `at` : secondes depuis le départ ; `stop` :
## instant où la glissade cesse. Numéros : `CreatureBody.sample`.

const Creature := preload("res://locomotion/creature.gd")
const Looks := preload("res://creature/scripts/skin_presets.gd")
const WAYS := {"down": 0.0, "up": PI, "flank": PI / 2.0}
const STEP := 1.0 / 60.0
## Frottement de la règle : une pente de 40° retient tout juste le corps.
const HOLD := 40.0

var options := {}
## Désigné comme joueur, le corps est toujours calculé en plein.
var player: Creature
var _camera := Camera3D.new()
var _tan := 1.0


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_tan = tan(deg_to_rad(float(options.get("angle", "50"))))
	DirAccess.make_dir_recursive_absolute(options["out"])
	_build()
	for number in str(options.get("only", "0,1,2,3,4,5,6")).split(","):
		for way in str(options.get("ways", "down,up,flank")).split(","):
			await _show(int(number), way)
	print("SLIDE: done")
	get_tree().quit()


func _build() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80.0, 2.0, 160.0)
	shape.shape = box
	shape.position.y = -1.0
	ground.add_child(shape)
	var sheet := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(80.0, 160.0)
	var marks := FastNoiseLite.new()
	marks.frequency = 0.02
	marks.fractal_octaves = 5
	var grain := NoiseTexture2D.new()
	grain.seamless = true
	grain.noise = marks
	var bumps := grain.duplicate() as NoiseTexture2D
	bumps.as_normal_map = true
	bumps.bump_strength = 6.0
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.62, 0.55, 0.46)
	stone.albedo_texture = grain
	stone.normal_enabled = true
	stone.normal_texture = bumps
	stone.roughness = 0.95
	stone.uv1_scale = Vector3(40.0, 80.0, 1.0)
	plane.material = stone
	sheet.mesh = plane
	ground.add_child(sheet)
	ground.rotation.x = atan(_tan)
	add_child(ground)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-1.0, 0.9, 0.0)
	sun.shadow_enabled = true
	sun.light_energy = 1.3
	add_child(sun)
	var air := WorldEnvironment.new()
	var look := Environment.new()
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	look.sky = sky
	look.background_mode = Environment.BG_SKY
	look.tonemap_mode = Environment.TONE_MAPPER_AGX
	look.ssao_enabled = true
	air.environment = look
	add_child(air)
	_camera.fov = 32.0
	add_child(_camera)
	_camera.make_current()


func _show(number: int, way: String) -> void:
	var body := Creature.new()
	if not body.grow(CreatureBody.sample(number), Looks.walker(number)):
		return
	while not body.is_grown():
		await get_tree().process_frame
	await get_tree().physics_frame
	add_child(body)
	player = body
	body.setup(Vector2.ZERO, WAYS[way])
	body.set_rain(0.0)
	body.set_cold(0.0)
	var long := body.plan.hip_height
	for bone in body.plan.bones:
		long = maxf(long, bone.tail.distance_to(body.plan.center))
	var first := 0.6
	var stop := float(options.get("stop", "2.6"))
	var speed := 0.0
	var at := 0.0
	var moments := str(options.get("at", "0,0.15,0.5,1.2,2.2,2.75,3.4")).split(",")
	var rank := 0
	var clock := -first
	while rank < moments.size():
		if clock >= 0.0:
			# Pesanteur contre frottement, comme la règle ; à `stop`, le corps retrouve prise.
			var pull := 9.81 * STEP / (1.0 + _tan * _tan)
			var held := tan(deg_to_rad(HOLD)) if clock < stop else _tan + 3.0 * (1.0 + _tan * _tan)
			speed = clampf(speed + (_tan - held) * pull, 0.0, 8.0)
		at += speed * STEP
		_step(body, at, WAYS[way], speed)
		_aim(body, at, long)
		await get_tree().process_frame
		if clock >= float(moments[rank]) - 0.001:
			await RenderingServer.frame_post_draw
			var path := "%s/%d-%s-%d.png" % [options["out"], number, way, rank]
			get_viewport().get_texture().get_image().save_png(path)
			rank += 1
		clock += STEP
	print("SLIDE: %d %s hip %.2f m, %s" % [number, way, body.plan.hip_height, body.title])
	player = null
	remove_child(body)
	body.queue_free()


func _step(body: Creature, at: float, heading: float, speed: float) -> void:
	var floor_at := -_tan * at
	body.body.shift_to(Vector2(0.0, at))
	if body.rig.rust != null:
		var values := PackedFloat64Array()
		values.resize(30)
		values[1] = at
		values[2] = heading
		values[7] = floor_at
		values[9] = floor_at
		values[11] = 1.0
		values[24] = 0.0
		values[27] = speed
		values[29] = -_tan
		body.rig.rust.call("lead", values)
	body.advance(STEP)


func _aim(body: Creature, at: float, long: float) -> void:
	var up := Vector3(0.0, 1.0, _tan).normalized()
	var middle := Vector3(0.0, -_tan * at, at) + up * body.plan.hip_height * 0.5
	var side := Vector3(1.0, 0.14, 0.10)
	_camera.position = middle + side.normalized() * maxf(long * 4.1, 0.5)
	_camera.look_at(middle)
