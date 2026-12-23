extends SceneTree
## Contrôle de la règle des solides (`docs/systemes/collisions-du-decor.md`).
## La fonction pure, sans fenêtre :
##   godot --headless --path godot --script res://shore/obstacle_walk_proof.gd
## Le joueur lancé contre les solides de la vraie rive (petite fenêtre) :
##   godot --path godot --resolution 480x270 --script res://shore/obstacle_walk_proof.gd -- --shore
##   [--site=low_streets] [--each=10] [--shots=<dossier>]
## Verdict : « WALK: PASS » ou « WALK: FAIL ».

const Rule := preload("res://shore/obstacle_rule.gd")
const Obstacles := preload("res://landscape/obstacles.gd")
const STEP := 1.0 / 60.0
const NAMES := ["ignoré", "enjambé", "monté", "arrêté", "gîte"]


## Tient les commandes à la place du joueur.
class Hand:
	extends "res://shore/shore_pilot.gd"

	func steer(_stage: Node, _delta: float) -> void:
		pass


var _failed := 0
var _options := {}
var _stage: Node3D
var _hand := Hand.new()
var _start := Vector2.ZERO
var _feet := {}
var _tally := {"through": 0, "stuck": 0, "ghost": 0, "slow": 0, "shake": 0}
var _deepest := 0.0
var _emptiest := 0.0
var _jolt := 0.0
var _ticks := 0
## Les dernières images d'une sortie, imprimées si elle échoue.
var _trail := PackedStringArray()


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_table()
	_edges()
	if _options.has("shore"):
		await _open()
		if _options.has("shots"):
			await _shots()
		else:
			await _trials()
			await _home()
			await _leaps()
	print("WALK: %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(0 if _failed == 0 else 1)


func _expect(good: bool, what: String) -> void:
	if not good:
		_failed += 1
		if _failed < 20:
			print("  raté : " + what)


# --- La fonction pure ---


func _table() -> void:
	# [hauteur, emprise, plat, hanche, longueur, saut, limite, cas attendu]
	var rows := [
		[0.14, 0.5, 0.0, 1.0, 2.0, 0.0, Rule.CLIMB, Rule.Case.IGNORED],
		[-3.0, 9.0, 0.0, 1.0, 2.0, 0.0, Rule.CLIMB, Rule.Case.IGNORED],
		[0.15, 0.5, 0.0, 1.0, 2.0, 0.0, Rule.CLIMB, Rule.Case.STEPPED],
		[0.59, 1.9, 0.0, 1.0, 2.0, 0.0, Rule.CLIMB, Rule.Case.STEPPED],
		[0.59, 2.0, 0.3, 1.0, 2.0, 0.0, Rule.CLIMB, Rule.Case.CLIMBED],
		[0.59, 2.0, 0.2, 1.0, 2.0, 0.0, Rule.CLIMB, Rule.Case.STOPPED],
		[0.60, 0.5, 0.3, 1.0, 2.0, 0.0, Rule.CLIMB, Rule.Case.CLIMBED],
		[0.60, 0.5, 0.29, 1.0, 2.0, 0.0, Rule.CLIMB, Rule.Case.STOPPED],
		[1.49, 5.0, 1.0, 1.0, 2.0, 0.0, Rule.CLIMB, Rule.Case.CLIMBED],
		[1.50, 5.0, 1.0, 1.0, 2.0, 0.0, Rule.CLIMB, Rule.Case.STOPPED],
		[1.50, 5.0, 1.0, 1.0, 2.0, 0.5, Rule.CLIMB, Rule.Case.CLIMBED],
		[2.90, 5.0, 1.0, 1.0, 2.0, 0.0, Rule.CLAWS, Rule.Case.CLIMBED],
		[3.00, 5.0, 1.0, 1.0, 2.0, 0.0, Rule.CLAWS, Rule.Case.STOPPED],
		# La même pierre de 30 cm : caillou, marche, falaise.
		[0.3, 0.5, 0.6, 2.5, 5.0, 0.0, Rule.CLIMB, Rule.Case.IGNORED],
		[0.3, 0.5, 0.6, 0.35, 0.8, 0.0, Rule.CLIMB, Rule.Case.CLIMBED],
		[0.3, 0.5, 0.6, 0.05, 0.1, 0.0, Rule.CLIMB, Rule.Case.STOPPED],
	]
	for i in rows.size():
		var row: Array = rows[i]
		var got := Rule.case_of(row[0], row[1], row[2], row[3], row[4], row[5], row[6])
		_expect(got == row[7], "ligne %d : %s au lieu de %s" % [i, NAMES[got], NAMES[row[7]]])


## La distance au bord : exacte, tournée vers le dehors, et l'entrée du gîte est libre.
func _edges() -> void:
	var solids := Obstacles.new()
	var id := solids.add(Vector2(3.0, 1.0), Vector2(2.0, 0.6), 0.7, 0.0, 1.0, 0.5, &"pierre")
	var hut := solids.add(Vector2.ZERO, Vector2(2.4, 2.0), 0.4, 0.0, 2.0, 0.0, &"gite")
	solids.hollow_out(hut, 0.75, 0.4, 0.5)
	var worst := 0.0
	for solid: Obstacles.Solid in [solids.find(id), solids.find(hut)]:
		for k in 900:
			var at := solid.at + Vector2.from_angle(k * 2.4) * (0.05 + k * 0.004)
			var edge := Rule.edge(solid, at)
			var way := Vector2(edge.x, edge.y)
			_expect(absf(way.length() - 1.0) < 0.001, "direction en %s" % at)
			var near := solids.closest(solid, at)
			if edge.z > 0.0:
				worst = maxf(worst, absf(near.distance_to(at) - edge.z))
			else:
				_expect(near.distance_to(at) < 0.001, "dedans en %s" % at)
				# Sortir de l'enfoncement mène au bord.
				var out := Rule.edge(solid, at + way * (0.002 - edge.z))
				_expect(out.z > -0.01, "sortie en %s : %.3f" % [at, out.z])
	_expect(worst < 0.02, "distance au bord à %.3f m près" % worst)
	var door := Vector2.from_angle(0.4)
	for k in 30:
		var room := Rule.edge(solids.find(hut), door * k * 0.1).z
		_expect(room > 0.5, "l'entrée du gîte à %.1f m : %.2f" % [k * 0.1, room])
	print("bord des solides à %.1f mm près" % (worst * 1000.0))


# --- La vraie rive ---


func _open() -> void:
	Engine.max_fps = 0
	Engine.physics_ticks_per_second = 240
	if _options.has("shots"):
		Engine.max_fps = 60
		root.borderless = true
		root.size = Vector2i(1920, 1080)
	_stage = load("res://shore/shore_stage.gd").new()
	_stage.state = {"seed": "7", "site": StringName(_options.get("site", "low_streets"))}
	_stage.options = {"sky": "clear", "hour": "0"}
	if _options.has("family"):
		_stage.options["family"] = _options["family"]
	var opened := [false]
	_stage.opened.connect(func() -> void: opened[0] = true)
	root.add_child(_stage)
	while not opened[0]:
		await process_frame
	_stage._pilot = _hand
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_start = _stage._start
	_stage.set_process(false)
	var walk: RefCounted = _stage.solids.walk_of(_stage.player)
	print(
		(
			(
				"corps : hanche %.2f, longueur %.2f, rayon %.2f, poitrail %.2f, museau %.2f"
				+ " (haut %.2f), croupe %.2f, limite %.1f"
			)
			% [
				walk.hip,
				walk.length,
				walk.girth,
				walk.chest,
				walk.snout,
				walk.brow,
				walk.rump,
				walk.reach
			]
		)
	)


func _advance(count := 1) -> void:
	for k in count:
		_stage._advance(STEP)
		_ticks += 1
		# À l'essai, plusieurs pas par image : la physique, elle, tourne à 240 Hz.
		if _options.has("shots") or _ticks % 3 == 0:
			await process_frame


## Le cas d'un solide pour le joueur debout au pied, marchant dans la direction `way`.
func _case(solid: Obstacles.Solid, way: Vector2) -> int:
	if solid.hollow > 0.0:
		return NAMES.size() - 1
	var walk: RefCounted = _stage.solids.walk_of(_stage.player)
	var foot: Vector2 = solid.at - way * (Rule.across(solid, way) * 0.5 + walk.girth)
	return Rule.case_of(
		solid.top - _stage.land.ground.height(foot.x, foot.y),
		Rule.across(solid, way),
		solid.flat,
		walk.hip,
		walk.length,
		0.0,
		walk.reach
	)


## Une approche au sec, dégagée au départ : [départ, direction], vide s'il n'y en a pas.
func _approach(solid: Obstacles.Solid, run: float, slant: float) -> Array:
	var land: Node3D = _stage.land
	for k in 16:
		var way := Vector2.from_angle(TAU * k / 16.0)
		var rim := Rule.across(solid, way) * 0.5
		var aim := solid.at + way.orthogonal() * slant * rim
		var from := aim - way * (rim + run)
		if land.depth_at(from) > 0.0 or land.depth_at(aim) > 0.0 or not land.is_free(from, 0.6):
			continue
		var drop: float = land.ground.height(aim.x, aim.y) - land.ground.height(from.x, from.y)
		if absf(drop) < run * 0.35:
			return [from, way]
	return []


func _trials() -> void:
	var each := int(_options.get("each", "10"))
	var done := [0, 0, 0, 0, 0]
	var list: Array = _stage.land._remains.obstacles.all()
	list.sort_custom(
		func(a: RefCounted, b: RefCounted) -> bool:
			return a.at.distance_squared_to(_start) < b.at.distance_squared_to(_start)
	)
	if _options.has("at"):
		var spot: PackedStringArray = _options.at.split(",")
		_start = Vector2(float(spot[0]), float(spot[1]))
		list = list.filter(func(a: RefCounted) -> bool: return a.at.distance_to(_start) < 1.0)
	_stage.solids.spent = 0
	_stage.solids.worst_frame = 0
	# Rien à regarder : l'essai va aussi vite que le calcul.
	RenderingServer.render_loop_enabled = false
	var frames := 0
	var tries := 0
	var began := Time.get_ticks_msec()
	for solid: Obstacles.Solid in list:
		for style in 2:
			var fast: bool = (tries + style) % 2 == 0
			var spot := _approach(solid, 4.0 if fast else 1.6, 0.6 if style else 0.0)
			if spot.is_empty():
				break
			var kind := _case(solid, spot[1])
			if done[kind] >= each * 2:
				break
			done[kind] += 1
			frames += await _charge(solid, spot[0], spot[1], fast)
		tries += 1
	print(
		(
			(
				"%d essais (%s) en %d s : traversées %d, blocages %d, arrêts sans objet %d,"
				+ " ralentis sans cause %d, tremblements %d"
			)
			% [
				done[0] + done[1] + done[2] + done[3] + done[4],
				", ".join(
					range(5).map(func(i: int) -> String: return "%s %d" % [NAMES[i], done[i]])
				),
				(Time.get_ticks_msec() - began) / 1000,
				_tally.through,
				_tally.stuck,
				_tally.ghost,
				_tally.slow,
				_tally.shake
			]
		)
	)
	print(
		(
			"enfoncement %.3f m, vide devant l'objet %.2f m, à-coup du corps %.3f m par image"
			% [_deepest, _emptiest, _jolt]
		)
	)
	print(
		(
			"déplacement : %.0f us par image, tous les corps ; la pire image %d us"
			% [_stage.solids.spent / maxf(frames, 1.0), _stage.solids.worst_frame]
		)
	)
	for what: String in ["through", "stuck", "ghost", "slow", "shake"]:
		_expect(_tally[what] == 0, "%s : %d" % [what, _tally[what]])


## Le gîte : on entre par l'ouverture, le fond arrête, on ressort.
func _home() -> void:
	var den: Node3D = _stage.den
	var player: Node3D = _stage.player
	player.move_to(den.place + den.mouth * 5.0, atan2(-den.mouth.x, -den.mouth.y))
	_stage.hunter.move_to(_stage._lair, 0.0)
	_hand.run = false
	_hand.wish = -den.mouth
	var nearest := INF
	var deepest := 0.0
	for k in 700:
		await _advance()
		_watch()
		var off: Vector2 = player.motor.position - den.place
		nearest = minf(nearest, off.length())
		deepest = maxf(deepest, -off.dot(den.mouth))
	_hand.wish = den.mouth
	for k in 700:
		await _advance()
	var out: float = (player.motor.position - den.place).dot(den.mouth)
	print("gîte : au cœur à %.2f m, fond à %.2f m, ressorti à %.2f m" % [nearest, deepest, out])
	_expect(nearest < 0.8, "on n'entre pas au gîte")
	_expect(deepest < 3.0, "le fond du gîte n'arrête pas")
	_expect(out > 3.0, "on ne ressort pas du gîte")


## Trop haut pour monter en marchant, à portée d'un saut : on y retombe dessus.
func _leaps() -> void:
	var player: Node3D = _stage.player
	var walk: RefCounted = _stage.solids.walk_of(player)
	var tried := 0
	var landed := 0
	for solid: Obstacles.Solid in _stage.land._remains.obstacles.all():
		if tried >= 6 or solid.flat < 0.5 or solid.hollow > 0.0 or solid.reach < 0.5:
			continue
		var line := _approach(solid, 2.5, 0.0)
		if line.is_empty() or _case(solid, line[1]) != Rule.Case.STOPPED:
			continue
		var way: Vector2 = line[1]
		var rim := Rule.across(solid, way) * 0.5
		var foot: Vector2 = solid.at - way * rim
		var high: float = solid.top - _stage.land.ground.height(foot.x, foot.y)
		if high > (walk.hip + walk.leap * 0.7) * walk.reach:
			continue
		tried += 1
		player.move_to(line[0], atan2(way.x, way.y))
		_stage.hunter.move_to(_stage._lair, 0.0)
		_hand.wish = way
		_hand.run = true
		var top := 0.0
		for k in 150:
			var left: float = (solid.at - player.motor.position).dot(way) - rim
			_hand.jump = left < 1.5 and left > 0.3
			await _advance()
			_watch()
			top = maxf(top, _stage.solids.lift(player))
			if left < -rim:
				_hand.wish = Vector2.ZERO
		_hand.jump = false
		_hand.run = false
		landed += int(top > high * 0.6)
		print("   saut sur %s haut %.2f : porté à %.2f" % [solid.kind, high, top])
	print("sauts : %d réussis sur %d" % [landed, tried])


## Lance le corps droit devant, puis le fait repartir en arrière.
func _charge(solid: Obstacles.Solid, from: Vector2, way: Vector2, fast: bool) -> int:
	var player: Node3D = _stage.player
	var case := _case(solid, way)
	player.move_to(from, atan2(way.x, way.y))
	_stage.hunter.move_to(_stage._lair, 0.0)
	var before := _tally.duplicate()
	_hand.wish = way
	_hand.run = fast
	var count := 130 if fast else 170
	var idle := 0
	var turns := 0
	var last := Vector2.ZERO
	for k in count:
		var was: Vector2 = player.motor.position
		var hung: float = player.rig.pose[0].origin.y
		await _advance()
		_watch()
		var moved: Vector2 = player.motor.position - was
		if _options.has("climb") and case == Rule.Case.CLIMBED:
			var feet := ""
			for foot: RefCounted in player.rig.feet:
				feet += " %.2f" % foot.spot.y
			print(
				(
					"   %d reste %.2f v %.2f sol %.2f corps %.2f pieds%s %s"
					% [
						k,
						(solid.at - player.motor.position).dot(way),
						player.motor.speed,
						player.motor.height,
						player.rig.pose[0].origin.y,
						feet,
						"monte" if _stage.solids.walk_of(player).climbing else ""
					]
				)
			)
		if k > 20:
			var leap := absf(player.rig.pose[0].origin.y - hung)
			_jolt = maxf(_jolt, leap)
			if leap > 0.08 and _options.has("trace"):
				print(
					"   à-coup %.3f image %d, %s, air %d" % [leap, k, NAMES[case], player.motor.air]
				)
		var walk: RefCounted = _stage.solids.walk_of(player)
		# Un corps qui tremble change de sens d'une image à l'autre.
		if walk.by != null and moved.dot(last) < 0.0 and moved.length() > 0.004:
			turns += 1
			if _options.has("trace"):
				print(
					(
						"   %d by %d %s case %s pos %s cap %.2f moved %.4f aim %s clear %s v %.2f wish %s %.2f"
						% [
							k,
							walk.by.id,
							walk.by.at,
							walk.held,
							player.motor.position,
							player.motor.heading,
							moved.length(),
							walk.aim,
							walk.clear,
							player.motor.speed,
							player.wish,
							player.wish_speed
						]
					)
				)
		last = moved
		var free: bool = walk.by == null and not walk.climbing and k > 60
		idle = idle + 1 if free and player.motor.speed < 0.15 else 0
		if idle == 30:
			_tally.slow += 1
	if turns > 8:
		_tally.shake += 1
	# Sortir : demi-tour, sinon par un côté. Un chemin au moins doit rester ouvert.
	var stop: Vector2 = player.motor.position
	_hand.run = false
	var far := 0.0
	_trail.clear()
	for turn: float in [PI, PI * 0.5, -PI * 0.5]:
		_hand.wish = way.rotated(turn)
		for k in 200:
			await _advance()
			_watch()
			far = maxf(far, stop.distance_to(player.motor.position))
			var seen: RefCounted = _stage.solids.walk_of(player)
			_trail.append(
				(
					"%d %s cap %.2f v %.2f sol %.2f tenus %s par %s cible %s obtenu %s vœu %.2f"
					% [
						k,
						player.motor.position,
						player.motor.heading,
						player.motor.speed,
						player.motor.height,
						seen.held,
						"-" if seen.by == null else "%d" % seen.by.id,
						seen.aim,
						seen.clear,
						player.wish_speed
					]
				)
			)
			if far > 0.8:
				break
		if far > 0.4:
			break
		for line in _trail.slice(-24):
			print("     " + line)
		var walk: RefCounted = _stage.solids.walk_of(player)
		var what := (
			"rien"
			if walk.by == null
			else (
				"%s en %s haut %.2f plat %.2f"
				% [walk.by.kind, walk.by.at, walk.by.top - player.motor.height, walk.by.flat]
			)
		)
		print(
			(
				"   retour barré en %s par %s, vitesse %.2f, air %d"
				% [stop, what, player.motor.speed, player.motor.air]
			)
		)
	if far < 0.4:
		_tally.stuck += 1
	for what: String in _tally:
		if _tally[what] != before[what]:
			var tall: float = solid.top - _stage.land.ground.height(from.x, from.y)
			print(
				(
					"  %s : %s %s en %s haut %.2f plat %.2f, %s, départ %s, fin %s"
					% [
						what,
						NAMES[case],
						solid.kind,
						solid.at,
						tall,
						solid.flat,
						"sprint" if fast else "pas",
						from,
						stop
					]
				)
			)
	return count


## Le corps est-il dans ce qui l'arrête, ou arrêté par ce qu'on ne voit pas ?
func _watch() -> void:
	var player: Node3D = _stage.player
	var motor: RefCounted = player.motor
	var walk: RefCounted = _stage.solids.walk_of(player)
	for solid: Obstacles.Solid in walk.solids:
		var edge := Rule.edge(solid, motor.position)
		if edge.z > -0.05 or walk.held.has(solid.id):
			continue
		var high: float = solid.top - motor.height
		var case := Rule.case_of(
			high,
			Rule.across(solid, motor.forward()),
			solid.flat,
			walk.hip,
			walk.length,
			0.0,
			walk.reach
		)
		if case == Rule.Case.STOPPED:
			_deepest = maxf(_deepest, -edge.z)
			if not _feet.has("in%d" % solid.id):
				_feet["in%d" % solid.id] = true
				_tally.through += 1
	# Le premier contact, puis un de temps en temps : la mesure est lente.
	if walk.by == null:
		return
	var key := "ghost%d" % walk.by.id
	_feet[key] = int(_feet.get(key, -1)) + 1
	if _feet[key] % 40 != 0:
		return
	var gap := _seen_gap(walk)
	_emptiest = maxf(_emptiest, gap)
	if gap > 0.3:
		_tally.ghost += 1
		print("   vide de %.2f m devant %s en %s" % [gap, walk.by.kind, walk.by.at])
		var source := instance_from_id(walk.by.source) as Node3D
		if source != null:
			print(
				(
					"     %s %s, visible %s, haut %.2f"
					% [source.name, source, source.is_visible_in_tree(), walk.by.top - walk.by.base]
				)
			)


## De la peau du corps au plus proche point visible de l'objet, à hauteur de corps (m).
func _seen_gap(walk: RefCounted) -> float:
	var solid: Obstacles.Solid = walk.by
	if not _feet.has(solid.id):
		_feet[solid.id] = _seen_points(solid, walk.hip * 2.5)
	var points: PackedVector2Array = _feet[solid.id]
	var ahead: Vector2 = _stage.player.motor.forward()
	var best := INF
	for off: float in [0.0, walk.chest, walk.snout, walk.rump]:
		var spot: Vector2 = walk.clear + ahead * off
		for p in points:
			best = minf(best, p.distance_to(spot) - walk.girth)
	return best


func _seen_points(solid: Obstacles.Solid, high: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var source := instance_from_id(solid.source) as Node3D if solid.source != 0 else null
	if source == null or not source.is_visible_in_tree():
		return out
	var nodes := source.find_children("*", "MeshInstance3D", true, false)
	nodes.append(source)
	for node: Node in nodes:
		if not node is MeshInstance3D or node.mesh == null:
			continue
		for i in node.mesh.get_surface_count():
			var faces := (node.mesh as Mesh).get_faces()
			for k in range(0, faces.size(), 3):
				var a: Vector3 = node.global_transform * faces[k]
				var b: Vector3 = node.global_transform * faces[k + 1]
				var c: Vector3 = node.global_transform * faces[k + 2]
				var flat := Vector2(a.x, a.z).distance_to(solid.at)
				if flat > solid.reach + 1.5 or minf(a.y, minf(b.y, c.y)) > solid.base + high:
					continue
				# Les grandes faces n'ont pas assez de sommets : on y sème des points.
				var fine := clampi(ceili((b - a).cross(c - a).length() / 0.03), 1, 8)
				for u in fine + 1:
					for v in fine + 1 - u:
						var p := a + (b - a) * u / fine + (c - a) * v / fine
						if p.y < solid.base + high:
							out.append(Vector2(p.x, p.z))
			break
	return out


# --- Images ---


func _shots() -> void:
	_stage._hud.visible = false
	DirAccess.make_dir_recursive_absolute(_options.shots)
	for kind: int in [Rule.Case.CLIMBED, Rule.Case.STEPPED, Rule.Case.STOPPED]:
		await _portrait(kind)


## Le plus parlant des solides de ce genre près du départ, corps de profil.
func _portrait(kind: int) -> void:
	var best: Obstacles.Solid
	var line := []
	var worth := -INF
	for solid: Obstacles.Solid in _stage.land._remains.obstacles.all():
		if solid.at.distance_to(_start) > 70.0 or _case(solid, Vector2.RIGHT) != kind:
			continue
		if (
			solid.kind
			!= {Rule.Case.STEPPED: &"bois", Rule.Case.STOPPED: &"pierre"}.get(kind, solid.kind)
		):
			continue
		var spot := _approach(solid, 2.0, 0.0)
		if spot.is_empty() or _case(solid, spot[1]) != kind:
			continue
		var high: float = solid.top - _stage.land.ground.height(solid.at.x, solid.at.y)
		var score := (
			high + solid.flat * float(kind == Rule.Case.CLIMBED) + minf(solid.reach, 1.0) * 0.5
		)
		if kind == Rule.Case.STOPPED:
			# Un rocher qu'on voit en entier.
			score = -absf(high - 0.9)
		score -= solid.at.distance_to(_start) * 0.004
		if score > worth:
			worth = score
			best = solid
			line = spot
	if best == null:
		print("aucun solide « %s »" % NAMES[kind])
		return
	var player: Node3D = _stage.player
	var way: Vector2 = line[1]
	player.move_to(line[0], atan2(way.x, way.y))
	_stage.hunter.move_to(_stage._lair, 0.0)
	_stage._camera.face(player.motor.heading)
	_hand.run = false
	for k in 400:
		var left: float = (best.at - player.motor.position).dot(way)
		if left < (0.0 if kind == Rule.Case.STEPPED else 0.05):
			break
		_hand.wish = way
		await _advance()
	_hand.wish = Vector2.ZERO
	if kind != Rule.Case.STEPPED:
		await _advance(90)
	var middle: Vector3 = player.rig.pose[0].origin
	var side := Vector3(-way.y, 0.0, way.x)
	var camera: Camera3D = _stage.land.walker.camera
	var hip: float = player.plan.hip_height
	var low := ""
	for foot: RefCounted in player.rig.feet:
		var spot: Vector3 = foot.spot
		low += " %.2f" % (spot.y - _stage.land.ground.height(spot.x, spot.z))
	print(
		(
			"%s : %s haut %.2f plat %.2f en %s ; pieds au-dessus du relief :%s ; porté de %.2f"
			% [
				NAMES[kind],
				best.kind,
				best.top - best.base,
				best.flat,
				best.at,
				low,
				_stage.solids.lift(player)
			]
		)
	)
	for view: Array in [
		["jeu", Vector3.ZERO],
		["profil", side],
		["biais", (side - Vector3(way.x, 0.0, way.y)).normalized()]
	]:
		var eye: Vector3 = middle + view[1] * hip * 3.6 + Vector3.UP * hip * 1.3
		eye.y = maxf(eye.y, _stage.land.ground.height(eye.x, eye.z) + 0.25)
		for k in 25:
			# La caméra du jeu, telle qu'elle s'est posée.
			if view[1] == Vector3.ZERO:
				await process_frame
				continue
			camera.global_transform = Transform3D(Basis.IDENTITY, eye).looking_at(
				middle - Vector3.UP * hip * 0.4
			)
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(
			(_options.shots as String).path_join(
				"%s-%s.png" % [["ignore", "enjambe", "monte", "arrete"][kind], view[0]]
			)
		)
