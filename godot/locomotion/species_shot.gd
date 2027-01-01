extends "res://locomotion/skin_shot.gd"
## Banc des espèces (spec 018) : les corps d'un dossier de faune, un par image.
## `godot --path godot --fixed-fps 60 res://locomotion/species_shot.tscn -- --fauna=<dossier>
## --out=<dossier> [--only=0,1,2] [--place=studio|shore] [--walk] [--hour=15] [--quality=2]`
## Numéro 0 : le joueur. `studio` : sol minéral nu sous la lumière de la rive, même caméra pour
## tous :
## `NN.png`, puis `NN-on.png` / `NN-off.png` (sans ombre portée, puis caché : la différence donne le
## masque). `shore` : sur la rive, à 15 m, `NN-15m.png`.
## `--walk` : en studio, chaque corps passe de profil au pas, puis à sa vitesse de croisière. Six
## images d'un cycle par allure, `NN-walk-K.png` et `NN-run-K.png`, cadrées sur lui. La ligne
## « SPECIES: walk » dit les pieds : glissade, décollement du sol en appui, plus petit écart entre la
## patte gauche et la droite d'une même paire (part de l'écart au repos ; négatif : elles se croisent).

## Couche d'affichage du studio : le reste du paysage n'est ni vu ni porteur d'ombre.
const STUDIO := 1 << 19
const LENS_FOV := 24.0
const LIFT := deg_to_rad(17.0)
## Cap du corps par rapport à la caméra : trois quarts avant.
const QUARTER := deg_to_rad(50.0)

var _floor := 0.0
var _studio := true
var _need := 1.6


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_studio = str(options.get("place", "studio")) == "studio"
	Engine.max_fps = 60
	var window := get_window()
	window.borderless = true
	window.size = Vector2i(1920, 1080)
	window.position = DisplayServer.screen_get_position()
	var folder := str(options["fauna"])
	var data: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string(folder + "/species.json")
	)
	var bodies := _grow_fauna(folder, data)
	land = Land.new()
	add_child(land)
	while not (
		land.is_built() and bodies.values().all(func(b: Creature) -> bool: return b.is_grown())
	):
		await get_tree().process_frame
	print("SPECIES: grown %d" % bodies.size())
	if land.has_method("set_quality"):
		land.set_quality(int(options.get("quality", "2")))
	land.settle(0.35, 0.74)
	_sky()
	land.walker.driven = false
	land.walker._body.visible = false
	_camera = land.walker.camera
	_camera.make_current()
	await _wait(30)
	var sun := _sun()
	var flat := Vector2(sun.x, sun.z).normalized()
	_find_spot(flat)
	await get_tree().physics_frame
	if _studio:
		# À l'origine du monde : avec cinq paires de pattes, la pose tire le bassin vers elle
		# (`rig.gd` `_pose_spine`), d'un cinquième de la distance du corps à l'origine.
		_spot = Vector2.ZERO
		_build_studio()
		await get_tree().physics_frame
	DirAccess.make_dir_recursive_absolute(options["out"])
	# De trois quarts avant, la tête tournée du côté du soleil.
	var one := _toward.rotated(QUARTER)
	var other := _toward.rotated(-QUARTER)
	var ahead := one if one.dot(flat) > other.dot(flat) else other
	var heading := atan2(ahead.x, ahead.y)
	for title: String in bodies:
		if options.has("walk"):
			await _stroll(title, bodies[title])
		else:
			await _portray(title, bodies[title], heading)
	print("SPECIES: done")
	get_tree().quit()


func _grow_fauna(folder: String, data: Dictionary) -> Dictionary:
	var wanted := str(options.get("only", "")).split(",", false)
	var entries: Array = [data["player"].merged({"number": 0})]
	entries.append_array(data["species"])
	var out := {}
	for entry: Dictionary in entries:
		# Le cadre se règle sur la plus grande bête du dossier, la même pour tous les lancements.
		# La largeur ne compte pas : ailes et voiles la gonflent, repliées en jeu.
		var reach := maxf(float(entry["length_mm"]), float(entry["height_mm"]) * 1.7) / 1000.0
		_need = maxf(_need, reach * 1.25)
		var number := int(entry["number"])
		if not wanted.is_empty() and not wanted.has(str(number)):
			continue
		var body := Creature.new()
		var look: Dictionary
		if number == 0:
			look = _look(3, CreatureBody.heir_size(0))
			look["heritage"] = {"beater": 1.0, "retort": 1.0, "garner": 1.0, "ember": 1.0}
			body.species_seed = 11
		else:
			var size := (
				0.85 * pow(float(entry["mass_g"]) / float(data["player"]["mass_g"]), 1.0 / 3.0)
			)
			look = Looks.species(entry, size)
			body.species_seed = int(entry["seed"])
			body.stands_tall = entry.get("stands_tall", false)
			body.links_hocks = true
		var recipe := FileAccess.get_file_as_bytes("%s/%s" % [folder, entry["recipe"]])
		if body.grow(recipe, look):
			out["%02d" % number] = body
	return out


## Un sol nu posé un peu au-dessus du terrain ; la caméra et les ombres ne voient que lui et le
## corps.
func _build_studio() -> void:
	var ground: Node3D = land.ground
	for x in range(-6, 7):
		for z in range(-6, 7):
			_floor = maxf(_floor, ground.height(_spot.x + x, _spot.y + z))
	_floor += 0.03
	var slab := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 0.4, 60.0)
	shape.shape = box
	slab.add_child(shape)
	slab.position = Vector3(_spot.x, _floor - 0.2, _spot.y)
	add_child(slab)
	var sheet := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400.0, 400.0)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.46, 0.44, 0.41)
	stone.roughness = 0.92
	plane.material = stone
	sheet.mesh = plane
	sheet.layers = STUDIO
	sheet.position = Vector3(_spot.x, _floor, _spot.y)
	add_child(sheet)
	# La caméra ne garde que les lumières de sa couche ; le reste du paysage ne porte plus d'ombre.
	for light: DirectionalLight3D in get_tree().root.find_children(
		"*", "DirectionalLight3D", true, false
	):
		light.layers = STUDIO
		light.shadow_caster_mask = STUDIO
	for fog: FogVolume in land.find_children("*", "FogVolume", true, false):
		fog.visible = false
	var lens := Camera3D.new()
	# Même exposition que la rive, sans son flou de profondeur.
	var attributes: CameraAttributesPractical = _camera.attributes.duplicate()
	attributes.dof_blur_far_enabled = false
	attributes.dof_blur_near_enabled = false
	lens.attributes = attributes
	lens.cull_mask = STUDIO
	lens.fov = LENS_FOV
	add_child(lens)
	_camera = lens
	_camera.make_current()
	# La tuile de la planche est la bande 4/3 du milieu : `_need` mètres de large y tiennent.
	var far := _need * 0.375 / tan(deg_to_rad(LENS_FOV * 0.5))
	var middle := Vector3(_spot.x, _floor + _need * 0.2, _spot.y)
	var eye := middle + Vector3(_toward.x * cos(LIFT), sin(LIFT), _toward.y * cos(LIFT)) * far
	_camera.global_transform = Transform3D(Basis.IDENTITY, eye).looking_at(middle)
	land.walker.global_position = Vector3(_spot.x, _floor, _spot.y)
	print("SPECIES: need %.2f m far %.2f m" % [_need, far])


func _portray(title: String, body: Creature, heading: float) -> void:
	add_child(body)
	body.setup(_spot, heading)
	player = body
	body.set_rain(0.0)
	# Pas de buée devant la gueule.
	body.set_cold(0.0)
	if _studio:
		for part: VisualInstance3D in body.find_children("*", "VisualInstance3D", true, false):
			part.layers = STUDIO
	else:
		_aim(body, 3.0)
	for i in 120:
		_step(body)
		await get_tree().process_frame
	print(
		(
			"SPECIES: at %s spot %s motor %s pelvis %s floor %.2f motor_floor %.2f"
			% [
				title,
				_spot,
				body.motor.position,
				body.rig.pose[0].origin,
				_floor,
				body.motor.floor_height
			]
		)
	)
	if _studio:
		await _wait(40)
		await _save(title)
		_shadows(body, false)
		# Sans les lueurs du corps : leur halo sur le sol entrerait dans le masque.
		for lamp: Light3D in body.find_children("*", "Light3D", true, false):
			lamp.layers = 0
		Engine.time_scale = 0.0
		await _wait(30)
		await _save(title + "-on")
		body.visible = false
		await _wait(30)
		await _save(title + "-off")
		Engine.time_scale = 1.0
	else:
		_aim(body, 15.0)
		await _wait(70)
		await _save(title + "-15m")
	print("SPECIES: %s %s mass %.0f kg" % [title, body.title, body.body.capabilities()["mass"]])
	player = null
	remove_child(body)
	body.queue_free()


## Un corps marche de profil devant la caméra, qui le suit.
func _stroll(title: String, body: Creature) -> void:
	add_child(body)
	var way := _toward.rotated(PI * 0.5)
	body.setup(_spot, atan2(way.x, way.y))
	player = body
	body.set_rain(0.0)
	body.set_cold(0.0)
	for part: VisualInstance3D in body.find_children("*", "VisualInstance3D", true, false):
		part.layers = STUDIO
	for i in 60:
		_step(body)
		await get_tree().process_frame
	var box := AABB(body.rig.shown[0].origin, Vector3.ZERO)
	for bone in body.rig.shown:
		box = box.expand(bone.origin)
	var wide := maxf(Vector2(box.size.x, box.size.z).length() * 1.45, box.size.y * 2.2)
	for pace: String in ["walk", "run"]:
		var speed := body.motor.walk_speed if pace == "walk" else body.motor.cruise_speed
		for i in 150:
			_pace(body, way * speed, wide)
			await get_tree().process_frame
		var found := {"gap": INF, "lift": 0.0}
		body.rig.worst_slip = 0.0
		body.rig.clip_poses = 0
		for shot in 6:
			# Le prochain sixième de cycle, une seconde au plus.
			for i in 60:
				_pace(body, way * speed, wide)
				_watch(body, found)
				await get_tree().process_frame
				if int(fposmod(body.rig.gait.cycle, 1.0) * 6.0) == shot:
					break
			await _save("%s-%s-%d" % [title, pace, shot])
		for i in 120:
			_pace(body, way * speed, wide)
			_watch(body, found)
			await get_tree().process_frame
		print(
			(
				"SPECIES: walk %s %s %s speed %.2f slip %.3f lift %.3f gap %.2f clip %d hip %.2f"
				% [
					title,
					pace,
					body.rig.gait.name(),
					body.motor.speed,
					body.rig.worst_slip,
					found["lift"],
					found["gap"],
					body.rig.clip_poses,
					body.plan.hip_height
				]
			)
		)
	player = null
	remove_child(body)
	body.queue_free()


func _pace(body: Creature, velocity: Vector2, wide: float) -> void:
	body.wish = velocity.normalized()
	body.wish_speed = velocity.length()
	body.water_level = -INF
	body.bed_level = _floor
	body.advance(1.0 / 60.0)
	var at := body.motor.position
	var middle := Vector3(at.x, _floor + wide * 0.22, at.y)
	var far := wide * 0.375 / tan(deg_to_rad(LENS_FOV * 0.5))
	var lift := deg_to_rad(7.0)
	var eye := middle + Vector3(_toward.x * cos(lift), sin(lift), _toward.y * cos(lift)) * far
	_camera.global_transform = Transform3D(Basis.IDENTITY, eye).looking_at(middle)


func _watch(body: Creature, found: Dictionary) -> void:
	var across := Vector2(cos(body.motor.heading), -sin(body.motor.heading))
	var sides := {}
	for i in body.plan.legs.size():
		var foot := body.rig.feet[i]
		var leg := body.plan.legs[i]
		if foot.planted:
			found["lift"] = maxf(found["lift"], absf(foot.contact.y - foot.spot.y))
		var paw := body.rig.pose[leg.paw].origin
		var pair: Dictionary = sides.get_or_add(leg.girdle, {})
		pair[leg.side] = [Vector2(paw.x, paw.z).dot(across), leg.contact.x]
	for pair: Dictionary in sides.values():
		if pair.size() == 2:
			var rest: float = pair[1][1] - pair[-1][1]
			found["gap"] = minf(found["gap"], (pair[1][0] - pair[-1][0]) / rest)


func _step(body: Creature) -> void:
	if not _studio:
		super(body)
		return
	body.wish = Vector2.ZERO
	body.wish_speed = 0.0
	body.water_level = -INF
	body.bed_level = _floor
	body.advance(1.0 / 60.0)
