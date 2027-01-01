extends SceneTree
## Preuve du geste de morsure (`open_jaws.gd`, spec 026, règle 26), sans fenêtre :
##
##   godot --headless --path godot --script res://world/open_jaws_proof.gd
##     (`-- --mute` : le geste n'est pas lancé, la preuve doit rendre `FAIL` ;
##     `--only=fan,wide` : ces corps seulement ; `--jaws=<chemin>` : un autre script du geste, pour
##     vérifier que la preuve voit ce qui lui manque ; `--rig=gdscript` : la pose d'ici)
##   godot --path godot --script res://world/open_jaws_proof.gd -- --shots=<dossier>
##     (fenêtre : chaque famille par la caméra du jeu, et chaque gueule de près ; au repos,
##     tenue ouverte, au claquement, au retour ; rend `JAWS SHOTS: PASS`)
##
## Deux corps jumeaux font la même chose au même endroit, un seul mord : tout écart entre eux est
## le geste. Les quatre familles, et deux joueurs passés par la Trame, dont la plus grande
## bouche du jeu : fermée tôt, tard, jamais ; de côté, en courant, et à 30 images par seconde. Puis
## une cible tout contre le museau, basse et haute : la gueule s'arrête dessus. La pose est celle du
## pont, comme en jeu.
## Rend `JAWS: PASS`.

const CellRecipe := preload("res://editor/recipe.gd")
const FAMILIES: Array[int] = [3, 4, 5, 6]
const TITLES: Array[String] = ["fan", "slab", "stilts", "string", "wide", "monitor"]
## Deux joueurs passés par la Trame, avec leur robe : lignée, puis choix. La plus grande bouche du
## jeu, celle de la Dalle ; et l'Éventail à tête de varan, un vrai crâne et sa mâchoire.
const PLAYERS := {
	"wide": [1, {"diet": 2, "mouth_size": 160}],
	"monitor": [0, {"diet": 2, "head": 17, "mouth_size": 160}],
}
## Secondes de calme ou de course avant de mordre, et d'attente après.
const BEFORE := 4.0
const AFTER := 2.5
const AFTER_RUN := 1.0
## Fermetures demandées (s) ; au-delà du geste : jamais.
const EARLY := 0.12
const LATE := 0.25
const NEVER := 9.0
## Entre deux morsures (règle 18) : le geste est fini avant.
const REST := 0.9
## Tête tenue au bout de sa course : elle avance encore, d'au moins et d'au plus tant (hanches).
const SEARCHED := Vector2(0.01, 0.12)
## La tête avance d'au moins tant, et parcourt au moins tant depuis son recul (hanches).
const AHEAD := 0.15
## Avant de partir, elle recule d'au moins tant : même à 30 images par seconde, où le recul tient en
## une image.
const COILED := 0.02
const TRAVEL := 0.25
## En courant, l'élan du corps est moindre, et la foulée porte encore la tête tant d'images.
const TRAVEL_RUN := 0.2
const CARRIED := 2
## Écart admis de l'axe du corps, une fois le geste fini (hanches).
const SAME := 0.06
## En courant, l'élan décale la foulée : la pose rendue est celle du jumeau, à tant d'images près.
const STRIDE := 8
## À l'arrêt, l'élan du corps libère des pattes : elles font un pas et reviennent. Tant au plus, à
## tant de secondes de l'appui au plus tard, à tant de hanches au plus.
const PAWS := 3
const PAWS_DONE := 1.3
const STEP := 0.3
## À la fin, la pose est celle du jumeau, à une patte près posée un peu à côté (axe, pattes), et
## l'écart ne change plus pendant les derniers instants (s, hanches) : les deux respirent ensemble.
const EXACT := 0.03
const ASTRAY := 0.2
const CALM := 0.3
const STILL := 0.005
## La tête n'entre pas plus dans le corps que celle du jumeau (hanches).
const DEEPER := 0.03
## Les organes en couronne autour de la bouche ne se rabattent pas vers le tronc de plus que tant
## (hanches) : au-delà, leur peau rentre dans le poitrail, et la tête a l'air avalée.
const FOLDED := 0.12
## Gueule tenue ouverte, sans cible : le milieu de l'ouverture ne s'écarte pas plus de l'horizontale
## (radians). Au repos, celle des échasses regarde le sol.
const LEVEL := 0.45
## Écart des lèvres au bout du museau, gueule tenue (hanches) : il se voit, sans se déboîter.
const PARTED := Vector2(0.06, 0.3)
## De côté aussi, d'autant.
const ASIDE_BY := 0.25
## Cible tout près : devant le museau, sa hauteur basse, et de combien au-dessus de lui quand elle
## est haute (hanches). En claquant, la bouche est à moins de `ON_IT` d'elle, ou d'aussi près, à
## `SLACK` de plus, que ce corps l'atteint en s'y prenant sans hâte ; jamais au-delà.
const CLOSE_BY := 0.12
const LOW := 0.35
const HIGH := 0.3
const ON_IT := 0.1
const SLACK := 0.05
## Images : corps, allure, gueule de près aussi.
const VIEWS := {
	"fan": ["fan", 0.0, true],
	"slab": ["slab", 0.0, true],
	"stilts": ["stilts", 0.0, true],
	"string": ["string", 0.0, true],
	"wide": ["wide", 0.0, true],
	"monitor": ["monitor", 0.0, true],
	"string-running": ["string", 1.0, false],
}
## Pas de 1/60 s : au repos, tenue ouverte, au claquement, tête à mi-chemin du retour.
const INSTANTS: Array[int] = [0, 12, 20, 25]
## Le retour de plus près, pour les corps à couronne.
const CLOSELY: Array[int] = [0, 12, 16, 18, 20, 22, 25, 30]
const CROWNED: Array[String] = ["slab", "wide"]

var _options := {}
var _bad: Array[String] = []
var _creature: GDScript
var _jaws: GDScript
var _snaps := 0
var _snap_at := -1.0
var _snap_mouth := Vector3.ZERO
var _clock := 0.0


class Flat:
	extends Node3D
	const NEAR_SIZE := 4000.0

	func height(_x: float, _z: float) -> float:
		return 0.0

	func water_y(_z: float) -> float:
		return -100.0


class Still:
	extends Node3D
	var rise := 0.0


class Bare:
	extends Node3D
	var obstacles := {"_cases": {}}


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_run.call_deferred()


func _run() -> void:
	# Chargés à l'exécution : un `--script` se compile avant les classes du projet.
	_creature = load("res://locomotion/creature.gd")
	_jaws = load(_options.get("jaws", "res://world/open_jaws.gd"))
	if _jaws == null:
		print("JAWS: FAIL no gesture to try")
		quit(1)
		return
	_creature.skip_unseen = false
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = WorldBoundaryShape3D.new()
	var slab := StaticBody3D.new()
	slab.add_child(floor_shape)
	root.add_child(slab)
	await physics_frame
	await physics_frame
	if _options.has("shots"):
		await _shoot(_options["shots"])
		quit()
		return
	var only: PackedStringArray = _options.get("only", ",".join(TITLES)).split(",")
	for k in TITLES.size():
		if TITLES[k] not in only:
			continue
		var one := await _raise(TITLES[k])
		var two := await _raise(TITLES[k])
		if one == null or two == null:
			_bad.append(TITLES[k] + ": no body")
			continue
		_try(TITLES[k] + " closed early", one, two, EARLY, 0.0, 0.0, 60.0)
		_try(TITLES[k] + " closed late", one, two, LATE, 0.0, 0.0, 60.0)
		_try(TITLES[k] + " never closed", one, two, NEVER, 0.0, 0.0, 60.0)
		_try(TITLES[k] + " aside", one, two, NEVER, 0.0, 0.8, 60.0)
		_try(TITLES[k] + " running, closed early", one, two, EARLY, 1.0, 0.0, 60.0)
		_try(TITLES[k] + " running", one, two, NEVER, 1.0, 0.0, 60.0)
		_try(TITLES[k] + " never closed, 30 a second", one, two, NEVER, 0.0, 0.0, 30.0)
		_try_near(TITLES[k] + " near and low", one, false, 0.0)
		_try_near(TITLES[k] + " near and high", one, true, 0.0)
		_try_near(TITLES[k] + " near and beside", one, false, ASIDE_BY)
		one.free()
		two.free()
	print("JAWS: %s" % ("PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)))
	quit()


func _raise(title: String) -> Node3D:
	if PLAYERS.has(title):
		var cell := _cell_of(PLAYERS[title][0])
		var bytes: PackedByteArray = TrameSim.choice_bytes(PLAYERS[title][1])
		var made: Dictionary = TrameSim.compose(cell, bytes)
		if made.is_empty():
			print("JAWS: the bridge refuses %s" % title)
			return null
		var coat: Dictionary = load("res://game/trame_passage.gd").coat_of(cell, {})
		return await _grow(made["recipe"], coat)
	var which := FAMILIES[TITLES.find(title)]
	var looks: GDScript = load("res://creature/scripts/skin_presets.gd")
	return await _grow(CreatureBody.sample(which), looks.walker(which))


## Une cellule qui mène à cette lignée, comme dans `trame_proof.gd` : un trait poussé.
func _cell_of(family: int) -> PackedByteArray:
	var bridge: RefCounted = ClassDB.instantiate("PropaguleBridge")
	bridge.start_game({})
	var start: PackedByteArray = bridge.lineage()["recipe"]
	var kind: int = [0, 2, 3][family]
	for size: int in [110, 100, 90, 80, 70]:
		for other: int in [20, 28, 36]:
			var cell := CellRecipe.unpack(start)
			for item: Dictionary in cell["organelles"]:
				item["size"] = size if item["kind"] == kind else other
			var made := CellRecipe.pack(cell["rim"], cell["organelles"])
			if CreatureBody.heir_family(made) == family:
				return made
	return start


func _grow(recipe: PackedByteArray, look: Dictionary) -> Node3D:
	var made: Node3D = _creature.new()
	if not made.grow(recipe, look):
		return null
	while not made.is_grown():
		await process_frame
	root.add_child(made)
	made.setup(Vector2.ZERO, 0.0)
	return made


func _on_snapped(at: Vector3) -> void:
	_snaps += 1
	_snap_mouth = at
	_snap_at = _clock


func _check(what: String, good: bool) -> void:
	if not good:
		_bad.append(what)


## Une morsure manquée par ligne de `VIEWS`, à quatre instants, repos d'abord : par la caméra du jeu
## (`game`), et de près, sur la gueule (`mouth`). Rend `JAWS SHOTS: PASS` et le nombre d'images.
func _shoot(into: String) -> void:
	DirAccess.make_dir_recursive_absolute(into)
	_dress_set()
	var land := _flat_land()
	var close := Camera3D.new()
	close.fov = 35.0
	close.near = 0.02
	root.add_child(close)
	var wanted := 0
	var taken := 0
	var only: PackedStringArray = _options.get("only", ",".join(VIEWS.keys())).split(",")
	for title: String in VIEWS:
		if title not in only:
			continue
		var view: Array = VIEWS[title]
		var body := await _raise(view[0])
		var game: RefCounted = load("res://world/open_camera.gd").new(land, _no_den())
		game.fit(body)
		_place(body, view[1])
		var jaws: RefCounted = _jaws.new()
		jaws.open(body)
		var near := []
		if view[2]:
			# Une première fois pour rien : où passent la gueule et les pattes.
			_wait(body, null)
			near = _framing(body, jaws)
			_place(body, view[1])
		game.face(0.0)
		_wait(body, game)
		var from: Vector3 = body.rig.pose[0].origin
		var instants := CLOSELY if title in CROWNED else INSTANTS
		for i: int in instants[-1] + 1:
			if i in instants:
				var name := "%s/%s-%%s-%03d.png" % [into, title, roundi(i / 0.6)]
				print("JAWS: %s %.2f s, game camera: %s" % [title, i / 60.0, _told(body, land)])
				land.walker.camera.make_current()
				wanted += 1
				taken += int(await _save(name % "game"))
				if view[2]:
					var at := Vector3(from.x, 0.0, from.z)
					close.look_at_from_position(at + near[1], at + near[0])
					close.make_current()
					wanted += 1
					taken += int(await _save(name % "mouth"))
			if i == 0 and not jaws.bite():
				_bad.append(title + ": it did not start")
			jaws.follow(1.0 / 60.0)
			body.advance(1.0 / 60.0)
			jaws.show()
			game.follow(1.0 / 60.0, body, false, false, false, i / 60.0, 0.0)
		body.free()
	if not _bad.is_empty():
		print("JAWS SHOTS: FAIL %s" % ", ".join(_bad))
		return
	if DisplayServer.get_name() == "headless":
		print("JAWS SHOTS: DRY, %d images framed, none taken without a screen" % wanted)
		return
	var good := taken == wanted
	print("JAWS SHOTS: %s, %d of %d images" % ["PASS" if good else "FAIL", taken, wanted])


func _dress_set() -> void:
	var sky := Environment.new()
	sky.background_mode = Environment.BG_COLOR
	sky.background_color = Color(0.55, 0.6, 0.66)
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color(0.75, 0.8, 0.9)
	sky.ambient_light_energy = 0.5
	sky.tonemap_mode = Environment.TONE_MAPPER_AGX
	var air := WorldEnvironment.new()
	air.environment = sky
	root.add_child(air)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.8, 0.0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200.0, 200.0)
	var soil := StandardMaterial3D.new()
	soil.albedo_color = Color(0.32, 0.29, 0.25)
	plane.material = soil
	ground.mesh = plane
	root.add_child(ground)


## Le paysage que lit la caméra du jeu, sans relief, sans eau ni obstacle ; son œil et son champ
## sont les vrais (`walker.gd`).
func _flat_land() -> Node3D:
	var land: Node3D = load("res://shore/landscape_stage.gd").new()
	land.ground = Flat.new()
	land.river = Still.new()
	land._remains = Bare.new()
	land.undergrowth = Node3D.new()
	land.walker = load("res://landscape/walker.gd").new()
	root.add_child(land.walker)
	var none: Array[Vector3] = []
	land.walker.setup(land.ground, none, null)
	land.walker.stand_aside()
	return land


func _no_den() -> Node3D:
	var den: Node3D = load("res://shore/den.gd").new()
	den.place = Vector2(1e5, 1e5)
	den.position = Vector3(1e5, 0.0, 1e5)
	return den


func _place(body: Node3D, pace: float) -> void:
	body.move_to(Vector2.ZERO, 0.0)
	body.wish = Vector2(0.0, 1.0) if pace > 0.0 else Vector2.ZERO
	body.wish_speed = pace * body.motor.top_speed


func _wait(body: Node3D, game: RefCounted) -> void:
	for i in 300:
		body.advance(1.0 / 60.0)
		if game != null:
			game.follow(1.0 / 60.0, body, false, false, false, 0.0, 0.0)


## Où viser et d'où, depuis le corps au sol : de trois quarts avant, du côté et à la hauteur où
## aucun os ne passe devant la gueule.
func _framing(body: Node3D, jaws: RefCounted) -> Array:
	var from: Vector3 = body.rig.pose[0].origin * Vector3(1.0, 0.0, 1.0)
	var mouths: Array[Vector3] = []
	var bones := []
	for i in 60:
		if i in INSTANTS:
			mouths.append(body.rig.mouth_at)
			for k: int in body.plan.bones.size():
				if k != body.plan.head and not body.rig._crown.has(k):
					var bone: RefCounted = body.plan.bones[k]
					var girth := maxf(bone.radius_head, bone.radius_tail)
					bones.append([mouths.size() - 1, _bone(body, k), girth])
		if i == 0:
			jaws.bite()
		jaws.follow(1.0 / 60.0)
		body.advance(1.0 / 60.0)
		jaws.show()
	var span := AABB(mouths[0], Vector3.ZERO)
	for at in mouths:
		span = span.expand(at)
	var middle := span.get_center()
	var mouth: Vector4 = body._skin.mouth_shape()
	var slit := mouth.z * sqrt(1.0 + mouth.w * mouth.w)
	var far := (span.size.length() + 4.0 * slit) / (2.0 * tan(deg_to_rad(35.0) * 0.5))
	var best := Vector3.ZERO
	var most := -INF
	for turn: float in [0.6, 0.75, 0.9, 1.05, -0.6, -0.75, -0.9, -1.05]:
		for up: float in [-0.15, 0.0, 0.15]:
			var eye := middle + Vector3(sin(turn), up, cos(turn)).normalized() * far
			var clear := minf(eye.y - 0.05, 0.03)
			for entry: Array in bones:
				var ends: Array = entry[1]
				var pair := Geometry3D.get_closest_points_between_segments(
					eye, mouths[entry[0]], ends[0], ends[1]
				)
				# Ce qui porte la gueule la touche toujours : ne compte que ce qui passe devant.
				if pair[0].distance_to(mouths[entry[0]]) > slit:
					clear = minf(clear, pair[0].distance_to(pair[1]) - entry[2])
			if clear > most:
				most = clear
				best = eye
	print("JAWS: mouth seen past every bone by %.0f mm" % (most * 1000.0))
	return [middle - from, best - from]


## Ce que la caméra du jeu voit bouger, en pixels d'une image haute de 1080, depuis son centre.
func _told(body: Node3D, land: Node3D) -> String:
	var plan: RefCounted = body.plan
	var camera: Camera3D = land.walker.camera
	var spots := {
		"mouth": body.rig.mouth_at,
		"head": _bone(body, plan.head)[0],
		"withers": _bone(body, plan.trunk[-1])[1],
		"rump": _bone(body, plan.trunk[0])[0],
	}
	if plan.mast >= 0:
		spots["mast"] = _bone(body, plan.mast)[1]
	var line := ""
	for spot: String in spots:
		var at: Vector3 = camera.global_transform.affine_inverse() * spots[spot]
		var focal := 540.0 / tan(deg_to_rad(camera.fov) * 0.5)
		line += "%s (%.0f, %.0f) " % [spot, at.x / -at.z * focal, at.y / -at.z * focal]
	return line


## Vrai si l'image est prise.
func _save(path: String) -> bool:
	if DisplayServer.get_name() == "headless":
		print("JAWS: no screen, %s not taken" % path)
		return false
	# Le temps que l'image se pose.
	for k in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	var good := root.get_texture().get_image().save_png(path) == OK
	print("JAWS: %s %s" % [path, "taken" if good else "NOT WRITTEN"])
	return good


## `shut` : quand l'issue tombe (s) ; `pace` : 0 à l'arrêt, 1 à l'allure de pointe ;
## `aside` : écart de la cible au cap (radians).
func _try(
	title: String, one: Node3D, two: Node3D, shut: float, pace: float, aside: float, rate: float
) -> void:
	var delta := 1.0 / rate
	for body: Node3D in [one, two]:
		body.move_to(Vector2.ZERO, 0.0)
		body.wish = Vector2(0.0, 1.0) if pace > 0.0 else Vector2.ZERO
		body.wish_speed = pace * body.motor.top_speed
	# À l'arrêt, les dernières pattes ont fini de se replacer.
	var ready := 0.0
	while ready < (BEFORE if pace > 0.0 else 3.0 * BEFORE):
		ready += delta
		one.advance(delta)
		two.advance(delta)
		if pace == 0.0 and two.rig._still > two.rig._rest_window() + 0.5:
			break
	var jaws: RefCounted = _jaws.new()
	jaws.open(one)
	jaws.connect("snapped", _on_snapped)
	_snaps = 0
	_snap_at = -1.0
	_clock = 0.0
	var hip: float = one.plan.hip_height
	var apart := _apart(one, two, pace == 0.0)
	var toward := Vector3.INF
	if aside != 0.0:
		var way := Vector3(sin(aside), 0.0, cos(aside))
		toward = one.rig.mouth_at + way * 2.0 * hip
	var began: bool = _options.has("mute") or jaws.bite(toward)
	var refused: bool = _options.has("mute") or not jaws.bite()
	# La tête ne tourne pas plus que `ASIDE`.
	var turn := minf(aside, jaws.ASIDE)
	var course := Vector2(sin(turn), cos(turn))
	# La bouche, vue du corps : celle du jumeau bouge aussi, de toute sa foulée au galop.
	var start := _from_body(one)
	var strode := [one.rig.steps, two.rig.steps]
	var last_step := 0.0
	var paws := 0
	var far := -INF
	var near := INF
	var coiled := 0.0
	var peak := 0.0
	var gaped := -1.0
	var busy := 0.0
	var ended := -1.0
	var left := 0.0
	var ours_run: Array[PackedVector3Array] = []
	var theirs_run: Array[PackedVector3Array] = []
	var deeper := 0.0
	var into := "nothing"
	var folded := 0.0
	var strayed := 0.0
	var stepped := 0.0
	var jerk := 0.0
	var last := start
	var held := Vector2(INF, -INF)
	var least := INF
	var wide := 0.0
	var froze := false
	var tilt := 0.0
	var snapping := 0
	var shut_at := -1.0
	var whole: float = minf(shut, jaws.MISSED) + jaws.SNAP + jaws.HOME
	var until := whole + (AFTER_RUN if pace > 0.0 else AFTER)
	var calm := PackedVector3Array()
	while _clock < until:
		_clock += delta
		jaws.follow(delta)
		one.advance(delta)
		two.advance(delta)
		jaws.show()
		var gape: float = one._skin._jaw_said.x
		var off := _from_body(one)
		var ahead := Vector2(off.x - start.x, off.z - start.z).dot(course) / hip
		jerk = maxf(jerk, off.distance_to(last) / hip)
		last = off
		if ahead > far:
			far = ahead
			peak = _clock
		near = minf(near, ahead)
		if _clock <= jaws.DRAWN + 0.001:
			coiled = maxf(coiled, -ahead)
		if gaped < 0.0 and gape > 0.99:
			gaped = _clock
		if _clock > jaws.OUT - 0.001 and shut_at < 0.0:
			# Tenue : la gueule grande ouverte, la tête qui gagne toujours un peu.
			least = minf(least, gape)
			wide = gape
			tilt = _facing(one)
			froze = froze or ahead <= held.y
			held = Vector2(minf(held.x, ahead), maxf(held.y, ahead))
		elif shut_at >= 0.0 and _snaps == 0:
			snapping += 1
		if shut_at < 0.0 and _clock >= minf(shut, jaws.MISSED) - 0.001:
			shut_at = _clock
		# L'issue tombe après la pose, et l'appelant peut la redire.
		if _clock >= shut - 0.001:
			jaws.close()
		folded = maxf(folded, _folded(one, two) / hip)
		if jaws.is_biting():
			busy = _clock
			var ours := _buried(one)
			var theirs := _buried(two)
			for i: int in ours:
				var more: float = (ours[i] - theirs[i]) / hip
				if more > deeper:
					deeper = more
					into = (
						"bone %d (%.3f from %.3f) at %.2f s"
						% [i, ours[i] / hip, theirs[i] / hip, _clock]
					)
		else:
			if ended < 0.0:
				ended = _clock
			if pace == 0.0:
				left = maxf(left, _apart(one, two, false) / hip)
			ours_run.append(_axis(one))
		theirs_run.append(_axis(two))
		if calm.is_empty() and _clock >= until - CALM:
			calm = _less(ours_run[-1], theirs_run[-1])
		if one.rig.steps - strode[0] != two.rig.steps - strode[1]:
			last_step = _clock
			strode[0] = one.rig.steps - two.rig.steps + strode[1]
			paws += 1
		strayed = maxf(strayed, one.motor.position.distance_to(two.motor.position))
		stepped = maxf(stepped, _feet_apart(one, two) / hip)
	var after := _apart(one, two, false) / hip
	var astray := _apart(one, two, true) / hip
	var moving := _spread(calm, _less(ours_run[-1], theirs_run[-1])) / hip
	# En courant : chaque pose rendue, contre les poses voisines du jumeau.
	var first := theirs_run.size() - ours_run.size()
	for k in ours_run.size() if pace > 0.0 else 0:
		var best := INF
		for n in range(
			maxi(first + k - STRIDE, 0), mini(first + k + STRIDE + 1, theirs_run.size())
		):
			best = minf(best, _spread(ours_run[k], theirs_run[n]))
		left = maxf(left, best / hip)
	var mouth: Vector4 = one._skin.mouth_shape()
	var slit := mouth.z * sqrt(1.0 + mouth.w * mouth.w)
	var parted: float = 2.0 * slit * sin(wide * one._skin._gape * 0.5) / hip
	print(
		(
			"JAWS: %s: head %+.0f cm then %+.0f cm (hip %.0f cm), far at %.2f s, shut at %.2f s"
			% [title, near * hip * 100.0, far * hip * 100.0, hip * 100.0, peak, _snap_at]
		)
	)
	print(
		(
			"JAWS:   open at %.2f s, held %.3f hip further, over at %.2f s, fastest %.2f hip an image"
			% [gaped, held.y - held.x, ended, jerk]
		)
	)
	print(
		(
			"JAWS:   left over %.4f hip, in the end %.4f and legs %.4f; feet moved %.3f, body %.5f m"
			% [left, after, astray, stepped, strayed]
		)
	)
	print("JAWS:   %d paws set down again, the last at %.2f s" % [paws, last_step])
	print("JAWS:   head deeper by %.3f hip into %s" % [deeper, into])
	print("JAWS:   crown folded by %.3f hip" % folded)
	print(
		(
			"JAWS:   mouth faces %+.0f degrees from level, lips %.3f hip apart"
			% [rad_to_deg(tilt), parted]
		)
	)
	var frame := delta + 0.001
	var travel := TRAVEL_RUN if pace > 0.0 else TRAVEL
	var latest: float = shut_at + jaws.SNAP + frame + (CARRIED * delta if pace > 0.0 else 0.0)
	_check(title + ": twins differ before", apart < 0.0005)
	_check(title + ": it did not start", began)
	_check(title + ": a second bite was taken", refused)
	_check(title + ": the head does not go", far >= AHEAD and far - near >= travel)
	_check(title + ": it does not draw back first", coiled >= COILED)
	_check(title + ": far too late", peak > jaws.DRAWN and peak <= latest)
	_check(title + ": not open in time", gaped > 0.0 and gaped <= jaws.OUT + 0.001)
	_check(title + ": the mouth did not stay open", least > 0.99)
	_check(title + ": the lips do not part", parted >= PARTED.x and parted <= PARTED.y)
	if aside == 0.0:
		_check(title + ": the mouth does not face ahead", absf(tilt) <= LEVEL)
	_check(title + ": it does not snap", _snaps == 1 and snapping + 1 in [2, 3])
	_check(title + ": it snaps at the wrong time", absf(_snap_at - shut_at - jaws.SNAP) <= frame)
	if pace == 0.0 and aside == 0.0 and shut >= LATE:
		var more := held.y - held.x
		_check(title + ": it freezes", more >= SEARCHED.x and more <= SEARCHED.y and not froze)
	_check(title + ": it does not end in time", absf(ended - whole) <= 2.0 * frame and busy > 0.0)
	_check(title + ": no time left to bite again", ended < REST)
	_check(title + ": the pose is not given back", left <= SAME)
	_check(title + ": the head enters the body", deeper <= DEEPER)
	_check(title + ": the crown folds into the body", folded <= FOLDED)
	_check(title + ": the body has moved", strayed < 0.0005)
	if pace == 0.0:
		_check(title + ": the body does not come back", after <= EXACT and astray <= ASTRAY)
		_check(title + ": the pose never settles", moving <= STILL)
		_check(title + ": the feet shuffle", paws <= PAWS and last_step <= PAWS_DONE)
		_check(title + ": a foot goes too far", stepped <= STEP)


## Une bête tout contre le museau : la gueule s'y arrête, et le corps ne la pousse pas au-delà.
## La cible se compte du museau à l'instant où l'on mord, comme en jeu : au repos la tête regarde de
## côté, et la bouche d'un corps sans cou n'est plus où elle était deux secondes avant.
func _try_near(title: String, body: Node3D, high: bool, beside: float) -> void:
	const STEP_S := 1.0 / 60.0
	_place(body, 0.0)
	for i in 300:
		body.advance(STEP_S)
	var hip: float = body.plan.hip_height
	var mouth: Vector3 = body.rig.mouth_at
	var ground: float = body.motor.floor_height
	var tall := mouth.y + HIGH * hip
	if not high:
		tall = ground + minf(LOW * hip, (mouth.y - ground) * 0.6)
	var target := Vector3(mouth.x + beside * hip, tall, mouth.z + CLOSE_BY * hip)
	var jaws: RefCounted = _jaws.new()
	jaws.open(body)
	jaws.connect("snapped", _on_snapped)
	_snaps = 0
	_snap_mouth = Vector3.INF
	_clock = 0.0
	var began: bool = jaws.bite(target)
	var beyond := -INF
	var when := 0.0
	while _clock < 1.0:
		_clock += STEP_S
		if _clock >= LATE - 0.001:
			jaws.close()
		jaws.track(target)
		jaws.follow(STEP_S)
		body.advance(STEP_S)
		jaws.show()
		# Le geste fini, la tête regarde où elle veut.
		if jaws.is_biting():
			var at: Vector3 = body.rig.mouth_at
			if (at.z - target.z) / hip > beyond:
				beyond = (at.z - target.z) / hip
				when = _clock
	# Ce que ce corps atteint sans hâte ni élan, une fois la tête revenue.
	for i in 120:
		body.advance(STEP_S)
	body.rig.mouth_target = target
	body.rig.mouth_weight = 1.0
	body.advance(STEP_S)
	var still: float = body.rig.mouth_at.distance_to(target) / hip
	body.rig.mouth_target = Vector3.INF
	body.rig.mouth_weight = 0.0
	var off := (_snap_mouth - target) / hip
	var gap := off.length()
	print(
		(
			"JAWS: %s: snaps %.3f hip from it (%.3f at leisure), %.3f beyond at most, at %.2f s"
			% [title, gap, still, beyond, when]
		)
	)
	var glance: float = (mouth.x - body.motor.position.x) / hip
	print("JAWS:   off by %s hip, the head %.3f aside before" % [off, glance])
	_check(title + ": no bite", began and _snaps == 1)
	_check(title + ": it goes past the beast", beyond <= ON_IT)
	# Une tête à couronne ne vise pas : seul le corps la porte.
	if not body.is_crowned():
		_check(title + ": it snaps beside the beast", gap <= maxf(ON_IT, still + SLACK))


## Pente du milieu de l'ouverture (radians, positif vers le haut) : entre la fente et la mâchoire.
func _facing(body: Node3D) -> float:
	var skin: Node3D = body._skin
	var bones: Skeleton3D = skin._skeleton
	var jaw: int = skin._jaw_bone
	var turn := bones.global_basis * bones.get_bone_global_pose(jaw).basis
	turn *= bones.get_bone_global_rest(jaw).basis.inverse()
	var way := (turn * Vector3(0.0, -skin.mouth_shape().w, 1.0)).normalized()
	return asin(way.y) - skin._jaw_said.x * skin._gape * 0.5


func _from_body(body: Node3D) -> Vector3:
	var motor: RefCounted = body.motor
	return body.rig.mouth_at - Vector3(motor.position.x, 0.0, motor.position.y)


## Les deux bouts de chaque os de l'axe, vus du corps.
func _axis(body: Node3D) -> PackedVector3Array:
	var plan: RefCounted = body.plan
	var from := Vector3(body.motor.position.x, 0.0, body.motor.position.y)
	var out := PackedVector3Array()
	for i: int in Array(plan.trunk) + Array(plan.neck) + [plan.head]:
		for at: Vector3 in _bone(body, i):
			out.append(at - from)
	return out


func _less(one: PackedVector3Array, two: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in one.size():
		out.append(one[i] - two[i])
	return out


func _spread(one: PackedVector3Array, two: PackedVector3Array) -> float:
	var worst := 0.0
	for i in one.size():
		worst = maxf(worst, one[i].distance_to(two[i]))
	return worst


## Plus grand écart entre les deux poses, os de l'axe et, avec `legs`, des pattes (m).
func _apart(one: Node3D, two: Node3D, legs: bool) -> float:
	var plan: RefCounted = one.plan
	var worst := 0.0
	var own: Array = Array(plan.trunk) + Array(plan.neck) + [plan.head]
	if legs:
		for leg: RefCounted in plan.legs:
			own += Array(leg.bones)
	for i: int in own:
		var a: Transform3D = one.rig.shown[i]
		var b: Transform3D = two.rig.shown[i]
		var tip: Vector3 = Vector3(0.0, 0.0, 0.0)
		tip = plan.bones[i].rest.basis.inverse() * (plan.bones[i].tail - plan.bones[i].head)
		worst = maxf(worst, maxf(a.origin.distance_to(b.origin), (a * tip).distance_to(b * tip)))
	return worst


func _feet_apart(one: Node3D, two: Node3D) -> float:
	var worst := 0.0
	for i: int in one.rig.feet.size():
		worst = maxf(worst, one.rig.feet[i].spot.distance_to(two.rig.feet[i].spot))
	return worst


## De combien la tête entre dans chaque os du tronc et des pattes avant (m ; nul : dehors). Du
## tronçon qui la porte, seule la bouche doit rester dehors ; des pattes, sa moitié avant : sans
## cou, la nuque naît entre les épaules.
func _buried(body: Node3D) -> Dictionary:
	var plan: RefCounted = body.plan
	var skull: Array = _bone(body, plan.head)
	var found := {}
	var others: Array = Array(plan.trunk)
	for i: int in plan.girdles[-1].legs:
		others += Array(plan.legs[i].bones)
	for i: int in others:
		var other: Array = _bone(body, i)
		var from: Vector3 = skull[0]
		if i == plan.trunk[-1]:
			from = skull[1]
		elif i not in plan.trunk:
			from = skull[0].lerp(skull[1], 0.5)
		var pair := Geometry3D.get_closest_points_between_segments(
			from, skull[1], other[0], other[1]
		)
		var bone: RefCounted = plan.bones[i]
		var along: float = (
			other[0].distance_to(pair[1]) / maxf(other[0].distance_to(other[1]), 0.001)
		)
		var thick: float = lerpf(bone.radius_head, bone.radius_tail, along)
		thick += plan.bones[plan.head].radius_tail
		found[i] = maxf(thick - pair[0].distance_to(pair[1]), 0.0)
	return found


## De combien un organe de la couronne s'est rapproché du tronc, au plus, par rapport au jumeau.
func _folded(one: Node3D, two: Node3D) -> float:
	var most := 0.0
	for i: int in one.plan.carried:
		if one.plan.bones[i].petal:
			most = maxf(most, _clear(two, i) - _clear(one, i))
	return most


## Du bout de l'os `i` à la surface du tronc.
func _clear(body: Node3D, i: int) -> float:
	var tip: Vector3 = _bone(body, i)[1]
	var least := INF
	for k: int in body.plan.trunk:
		var bone: RefCounted = body.plan.bones[k]
		var ends := _bone(body, k)
		var near := Geometry3D.get_closest_point_to_segment(tip, ends[0], ends[1])
		var along: float = ends[0].distance_to(near) / maxf(ends[0].distance_to(ends[1]), 0.001)
		var thick := lerpf(bone.radius_head, bone.radius_tail, along)
		least = minf(least, near.distance_to(tip) - thick)
	return least


## Les deux bouts d'un os dans le monde.
func _bone(body: Node3D, i: int) -> Array:
	var bone: RefCounted = body.plan.bones[i]
	var at: Transform3D = body.rig.shown[i]
	var tip: Vector3 = at * (bone.rest.basis.inverse() * (bone.tail - bone.head))
	return [at.origin, tip]
