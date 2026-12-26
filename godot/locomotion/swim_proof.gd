extends Node3D
## Banc de la nage, sans affichage : chaque corps descend une plage, traverse un bassin au cap et à
## sa croisière, puis remonte la plage d'en face. Imprime la hauteur de chaque partie de la PEAU par
## rapport à l'eau (en part de hauteur de hanche, puis en mètres), et ce qui se passe au bord.
## `godot --headless --path godot res://locomotion/swim_proof.tscn -- [--only=dalle,…]
## [--fauna=<dossier de species.json> --beasts=3,9] [--slope=0.15] [--dive] [--trace]`
## Verdict : dos et tête à leur place, genoux et pieds sous l'eau, aucun saut de hauteur au bord.

const Creature := preload("res://locomotion/creature.gd")
const Looks := preload("res://creature/scripts/skin_presets.gd")
const PLAYERS := {"éventail": 3, "dalle": 4, "échasses": 5, "chapelet": 6}
const STEP := 1.0 / 60.0
const DEPTH := 2.4
## Largeur du bassin au fond (m), et secondes au plus par corps.
const WIDE := 9.0
const LONGEST := 150.0
## Plus grand écart admis, en une image, entre la descente des pieds et celle du fond, en hanches ;
## s'y ajoute la demi-image de pente où le corps passe du fond à l'eau.
const JUMP := 0.03
const BACK_OUT := 0.30
const TRUNK := 0
const HEAD := 1
const TAIL := 2
const LEG := 3
const OTHER := 4

var options := {}
var _slope := 0.15
var _bad := 0
var _under := false


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_slope = float(options.get("slope", "0.15"))
	_build_bed()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var recipes := {}
	for title: String in PLAYERS:
		recipes[title] = CreatureBody.sample(PLAYERS[title])
	recipes["héritière"] = CreatureBody.heir(PackedByteArray())
	for number: String in str(options.get("beasts", "")).split(",", false):
		var path := "%s/%02d.recipe" % [options["fauna"], int(number)]
		recipes["espèce %s" % number] = FileAccess.get_file_as_bytes(path)
	var only := str(options.get("only", "")).split(",", false)
	for title: String in recipes:
		if not only.is_empty() and not only.has(title):
			continue
		var body := Creature.new()
		body.title = title
		if not body.grow(recipes[title], Looks.walker(4)):
			_bad += 1
			continue
		while not body.is_grown():
			await get_tree().process_frame
		add_child(body)
		_swim(title, body)
		remove_child(body)
		body.queue_free()
	print("SWIM: %s" % ("PASS" if _bad == 0 else "FAIL (%d)" % _bad))
	get_tree().quit()


func _bed(z: float) -> float:
	var inside := minf(z, 2.0 * DEPTH / _slope + WIDE - z)
	return maxf(-inside * _slope, -DEPTH)


func _build_bed() -> void:
	var points := PackedVector3Array()
	var last := 2.0 * DEPTH / _slope + WIDE
	var stops := [-40.0, DEPTH / _slope, last - DEPTH / _slope, last + 40.0]
	for i in 3:
		var a := Vector3(-50.0, _bed(stops[i]), stops[i])
		var b := Vector3(-50.0, _bed(stops[i + 1]), stops[i + 1])
		var over := Vector3(100.0, 0.0, 0.0)
		points.append_array([a, a + over, b, a + over, b + over, b])
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(points)
	var holder := CollisionShape3D.new()
	holder.shape = shape
	var ground := StaticBody3D.new()
	ground.add_child(holder)
	add_child(ground)


func _swim(title: String, body: Creature) -> void:
	body.setup(Vector2(0.0, -2.0), 0.0)
	var hip: float = body.plan.hip_height
	var able: Creature.Motor = body.motor
	var sorts := _sorts(body)
	var sums := {}
	var samples := 0
	var was := Vector2.ZERO
	var worst := 0.0
	var worst_at := 0.0
	var began := NAN
	var ended := NAN
	var gap := 0.0
	var drop := INF
	var frame := 0
	var last := Vector2.ZERO
	while able.position.y < 2.0 * DEPTH / _slope + WIDE + 2.0 and frame * STEP < LONGEST:
		frame += 1
		var bed := _bed(able.position.y)
		var deep := maxf(-bed, 0.0)
		body.body.set_water(deep)
		body.water_level = 0.0 if deep > 0.02 else -INF
		body.bed_level = bed
		body.wish = Vector2(0.0, 1.0)
		body.wish_speed = able.cruise_speed
		if options.has("dive"):
			_dive(body, frame, last)
			last = Vector2(able.height, body.eye_point().y)
		body.advance(STEP)
		var trunk: float = body.rig.pose[body.plan.trunk[0]].origin.y
		var now := Vector2(able.height, bed)
		if able.swimming and is_nan(began):
			began = deep
		if able.swimming:
			ended = deep
			# Flotter au-dessus du fond sans être porté par l'eau : pieds au fond, pattes qui rament.
			if able.height <= bed + 0.001:
				gap = maxf(gap, able.draft - deep)
		if frame > 1:
			# Porté par l'eau, le corps ne descend plus : son écart est alors sa propre montée.
			var slid := absf(now.x - was.x)
			var leap := minf(slid, absf(now.x - was.x - now.y + was.y)) / hip
			if leap > worst:
				worst = leap
				worst_at = deep
		was = now
		if options.has("trace") and frame % 10 == 0:
			print(
				(
					"  t %.2f fond %.2f pieds %.2f tronc %.2f tete %.2f nage %s"
					% [frame * STEP, bed, able.height, trunk, body.eye_point().y, able.swimming]
				)
			)
		if deep >= DEPTH - 0.001 and frame % 12 == 0 and samples < 12 and able.swimming:
			if able.position.y > DEPTH / _slope + 2.0:
				samples += 1
				var seen := _heights(body, sorts)
				for key: String in seen:
					var old: Vector2 = sums.get(key, Vector2(0.0, -INF))
					sums[key] = Vector2(old.x + seen[key], maxf(old.y, seen[key]))
				drop = minf(drop, seen["yeux"])
	if samples == 0:
		print("SWIM %s: jamais à flot (%.1f s, z %.1f)" % [title, frame * STEP, able.position.y])
		_bad += 1
		return
	var line := (
		"SWIM %-10s hanche %.2f m, %.0f kg, %s, tirant %.2f h |"
		% [title, hip, able.mass, able.swim_mode, able.draft / hip]
	)
	for key: String in sums:
		line += " %s %+.2f (max %+.2f)" % [key, sums[key].x / samples / hip, sums[key].y / hip]
	var top: float = sums["dos"].x / samples
	var belly: float = sums["ventre"].x / samples
	var sunk := -belly / maxf(top - belly, 0.01)
	line += (
		(
			" | flanc noyé %d %%, nage de %.2f à %.2f h de fond, "
			+ "pieds au fond en nageant sur %.2f h, saut au plus %.3f h (fond %.2f m)"
		)
		% [roundi(sunk * 100.0), began / hip, ended / hip, gap / hip, worst, worst_at]
	)
	print(line)
	var wrong := PackedStringArray()
	if sunk < 0.5 or sunk > 1.02:
		wrong.append("ligne d'eau")
	if drop < 0.0:
		wrong.append("yeux sous l'eau")
	if sums["genoux"].y > 0.0 or sums["pattes"].y > 0.0:
		wrong.append("pattes dehors")
	if sums["queue"].x / samples > BACK_OUT * hip:
		wrong.append("queue dressée")
	if worst > JUMP + 0.5 * _slope * able.cruise_speed * STEP / hip:
		wrong.append("saut de hauteur")
	if frame * STEP >= LONGEST:
		wrong.append("coincé")
	# En plongeant, le corps quitte exprès la surface : on lit les passages, pas ce verdict.
	if not wrong.is_empty() and not options.has("dive"):
		_bad += 1
		print("SWIM %s: à revoir : %s" % [title, ", ".join(wrong)])


## Plonge 1,5 s toutes les 6 s de nage ; dit chaque passage de la surface, et l'écart de l'image.
func _dive(body: Creature, frame: int, last: Vector2) -> void:
	var able: Creature.Motor = body.motor
	var beat := fposmod(frame * STEP, 6.0)
	body.climb = 0.0 if beat < 3.0 or not able.swimming else (-1.0 if beat < 4.5 else 1.0)
	if able.under != _under:
		_under = able.under
		print(
			(
				"  %s : pieds %+.3f m en une image, yeux %+.3f m (vitesse %.2f m/s)"
				% [
					"plonge" if _under else "ressort",
					able.height - last.x,
					body.eye_point().y - last.y,
					able.rise
				]
			)
		)


## La partie du corps de chaque os, puis celle de chaque point de peau, d'après son os principal.
func _sorts(body: Creature) -> PackedByteArray:
	var plan: Creature.Plan = body.plan
	var parts := PackedByteArray()
	parts.resize(plan.bones.size())
	parts.fill(OTHER)
	for i in plan.trunk:
		parts[i] = TRUNK
	for i in plan.tail:
		parts[i] = TAIL
	parts[plan.head] = HEAD
	for leg in plan.legs:
		for i in leg.bones:
			parts[i] = LEG if i != leg.root and i != leg.upper else OTHER
	return parts


func _heights(body: Creature, parts: PackedByteArray) -> Dictionary:
	var plan: Creature.Plan = body.plan
	var skin: Dictionary = body.feet_mesh
	var moves: Array[Transform3D] = []
	for i in plan.bones.size():
		moves.append(body.rig.shown[i] * plan.bones[i].rest.affine_inverse())
	var low := [INF, INF, INF, INF, INF]
	var high := [-INF, -INF, -INF, -INF, -INF]
	var points: PackedVector3Array = skin["vertices"]
	var bones: PackedInt32Array = skin["bones"]
	var weights: PackedFloat32Array = skin["weights"]
	for i in range(0, points.size(), 5):
		var y := 0.0
		var best := 0
		for k in 4:
			var w := weights[i * 4 + k] if bones[i * 4 + k] < moves.size() else 0.0
			if w > 0.0:
				y += w * (moves[bones[i * 4 + k]] * points[i]).y
			if w > weights[i * 4 + best]:
				best = k
		var main := bones[i * 4 + best]
		var part := parts[main] if main < parts.size() else OTHER
		low[part] = minf(low[part], y)
		high[part] = maxf(high[part], y)
	var knee := -INF
	for leg in plan.legs:
		knee = maxf(knee, body.rig.shown[leg.lower].origin.y)
	var axis := 0.0
	for i in plan.trunk:
		axis += body.rig.shown[i].origin.y / plan.trunk.size()
	var tip := axis
	if not plan.tail.is_empty():
		tip = high[TAIL]
	return {
		"dos": high[TRUNK],
		"axe": axis,
		"ventre": low[TRUNK],
		"yeux": body.eye_point().y,
		"crâne": high[HEAD],
		"menton": low[HEAD],
		"genoux": knee,
		"pattes": high[LEG],
		"pieds": low[LEG],
		"queue": tip,
	}
