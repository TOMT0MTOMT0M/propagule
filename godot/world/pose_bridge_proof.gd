extends SceneTree
## Preuve que la pose du pont (`BodyRig`) et celle de `rig.gd` sont la même, et qu'un recentrage du
## monde ne se voit dans aucune (`docs/systemes/creatures-pose-rust.md`, « Monde ouvert »).
##
##   godot --headless --path godot --script res://world/pose_bridge_proof.gd [-- --only=0,3]
##
## Deux volets, mêmes ordres et même sol plat pour tous les exemplaires d'un corps :
## - près de zéro, le pont contre `rig.gd` : même pose à `ALIKE` près, à chaque image de chaque
##   acte, et autant de pas ;
## - au bord où le monde se recentre, chaque calcul contre lui-même, l'un recentré comme dans le jeu
##   (`Rebase.carry`), l'autre jamais : à `STILL` près. Le décalage à l'envers doit se remarquer.
##
## Et en pente, montée puis descente, le pont contre `rig.gd` encore : la marche redressée
## (décision 325) s'y éloigne le plus de celle du plat. Chaque corps y dit quelle marche il a prise, et le
## même corps porté comme le joueur sert de témoin : il doit trotter plus bas que la bête.
##
## Les deux calculs ne se comparent pas loin de zéro : à 760 m, un nombre f32 avance par pas de
## 0,06 mm, et les seuils de la pose (lever d'un pied, butées de la queue) grossissent cet arrondi.
## Déplacé de 752 m, chacun s'écarte de lui-même jusqu'à 136 mm.
##
## Puis les hauteurs : né, déplacé, remis ou arrivé avant son sol, un corps se tient dessus.
##
## Un essai demandé qui ne va pas au bout, par une erreur de script ou un numéro inconnu, refuse.
## Rend `POSE-BRIDGE: PASS`. À rejouer après tout changement de la pose, fait des deux côtés.

const FRAME := 1.0 / 60.0
const STEP := 1536.0
## Corps d'essai : numéro, porté comme une bête (`herd_stance.gd`) ou comme le joueur.
const CAST := [
	[0, false],
	[1, false],
	[2, false],
	[3, false],
	[4, false],
	[5, false],
	[6, false],
	[0, true],
	[1, true],
	[2, true],
	[3, true],
	[4, true],
]
## Actes : fin (s), nom.
const ACTS := [
	[1.5, "stand"],
	[4.5, "walk"],
	[8.5, "run"],
	[10.0, "stop"],
	[16.0, "jump"],
	[18.0, "rest"],
	[20.0, "threat"],
	[26.0, "swim"],
	[28.0, "float"],
]
## Actes où un corps doit avancer : deux exemplaires figés par une erreur se ressemblent trop bien.
const MOVING := ["walk", "run", "jump", "swim"]
## Instants des recentrages : un par acte.
const SHIFTS := [0.8, 3.0, 6.5, 9.0, 12.5, 17.0, 19.0, 23.0, 27.0]
## Les départs des deux volets (m).
const NEAR := Vector2(8.0, 8.0)
const FAR := Vector2(760.0, 40.0)
## Le pont contre `rig.gd` au pire (m), hors tête et cou : leurs coups d'œil sont tirés par deux
## générateurs.
const ALIKE := 0.003
## Le recentré contre le même jamais recentré, tous os compris, au pire (m).
const STILL := 0.002
## Le décalage à l'envers doit se voir d'au moins autant (m).
const GROSS := 0.5
## Corps comparés en pente, les bêtes puis des témoins portés comme le joueur ; et les seuls qui prennent
## la marche redressée, demandée à toutes les bêtes : quatre pattes dressées.
const SLOPED := [
	[0, true], [1, true], [2, true], [3, true], [4, true], [4, false], [0, false], [5, false]
]
const UPRIGHT := [[0, true], [3, true]]
## Pentes (m par m), et leurs actes : ceux du plat, et le petit trot, où la marche redressée cède le plus.
const SLOPES := [0.14, -0.14]
const SLOPE_ACTS := [[1.5, "stand"], [4.5, "walk"], [7.5, "trot"], [10.0, "run"], [11.5, "stop"]]
const TROT_FROUDE := 0.53
## Le témoin trotte plus bas que la bête d'au moins autant, en part de la hauteur debout.
const STOOPS := 0.01
## Hauteurs de sol (m) où un corps naît, se déplace, voit son sol arriver ou se remet : la première
## sert de mesure aux autres. Au-delà de 100 m du premier rayon, il était enfoui.
const HEIGHTS := [7.0, 0.0, 139.0, 141.0, 300.0, -70.0]
## De combien le sol monte (m) avant que le pont ne lâche.
const LIFT := 25.0
## Sans nouvelle d'un essai pendant ce temps (ms), une erreur l'a arrêté.
const SILENT := 60000

var _creature: GDScript
var _looks: GDScript
var _rebase: GDScript
var _stance: GDScript
var _slab := StaticBody3D.new()
var _bad: Array[String] = []
## Essais demandés, essais allés au bout, et l'heure du dernier signe de vie.
var _due := 0
var _done := 0
var _judged := 0
var _beat := 0
## Bassin moyen au petit trot en pente, par corps et pente.
var _trots := {}


func _initialize() -> void:
	_run.call_deferred()


func _process(_delta: float) -> bool:
	if _due > 0 and Time.get_ticks_msec() - _beat > SILENT:
		print("POSE-BRIDGE: FAIL stopped after %d of %d" % [_done, _due])
		quit(1)
		_due = 0
	return false


func _alive() -> void:
	_beat = Time.get_ticks_msec()
	await process_frame


func _run() -> void:
	_creature = load("res://locomotion/creature.gd")
	_looks = load("res://creature/scripts/skin_presets.gd")
	_rebase = load("res://world/rebase.gd")
	_stance = load("res://world/herd_stance.gd")
	var only := PackedStringArray()
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			only = argument.trim_prefix("--only=").split(",")
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	_slab.add_child(shape)
	root.add_child(_slab)
	await physics_frame
	await physics_frame
	var asked: Array = CAST.filter(
		func(one: Array) -> bool: return only.is_empty() or str(one[0]) in only
	)
	for one in only:
		_check(
			"body %s exists" % one, CAST.any(func(row: Array) -> bool: return str(row[0]) == one)
		)
	_beat = Time.get_ticks_msec()
	var tilted: Array = SLOPED.filter(func(one: Array) -> bool: return one in asked)
	_due = 2 * asked.size() + tilted.size() + 3
	for one: Array in asked:
		await _alike(one[0], one[1])
		await _shifted(one[0], one[1])
	for one: Array in tilted:
		await _sloped(one[0], one[1])
	await _backwards()
	await _let_go()
	await _heights()
	_check("%d trials of %d to the end" % [_done, _due], _done == _due and not asked.is_empty())
	_check("%d judgements" % _judged, _judged == 3 * asked.size())
	_due = 0
	print("POSE-BRIDGE: %s" % ("PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)))
	quit(0 if _bad.is_empty() else 1)


func _check(what: String, good: bool) -> void:
	if not good:
		_bad.append(what)
		print("POSE-BRIDGE: refused: ", what)


## Un corps posé en `at`. `ours` : la pose de `rig.gd`.
func _raise(number: int, herd: bool, ours: bool, at: Vector2) -> Node3D:
	var body: Node3D = _creature.new()
	body.grow(CreatureBody.sample(number), _looks.walker(number))
	while not body.is_grown():
		await _alive()
	root.add_child(body)
	body.stands_tall = herd
	body.links_hocks = herd
	body.setup(at, PI * 0.5)
	if herd:
		_stance.new(false).fit(body)
	if ours:
		body.rig._hiring = false
	return body


func _act_at(time: float, acts := ACTS) -> String:
	for act: Array in acts:
		if time < act[0]:
			return act[1]
	return acts[-1][1]


## Les ordres de cet instant, les mêmes pour chaque exemplaire.
func _order(body: Node3D, act: String, time: float) -> void:
	var motor: RefCounted = body.motor
	var heading := PI * 0.5 + 0.9 * sin(time * 0.8)
	var pace := 0.0
	body.flap = false
	body.climb = 0.0
	match act:
		"walk":
			pace = motor.walk_speed
		"trot":
			pace = sqrt(TROT_FROUDE * 9.81 * body.plan.hip_height)
		"run":
			pace = motor.top_speed
		"jump":
			pace = motor.cruise_speed
			body.flap = time < 14.0
			body.climb = 1.0 if time < 13.0 else -0.5
		"swim":
			pace = motor.cruise_speed
	body.wish = Vector2(sin(heading), cos(heading)) if pace > 0.0 else Vector2.ZERO
	body.wish_speed = pace
	if motor.get("gather") != null:
		motor.gather = 1.0 if act == "threat" else 0.0
	var wet := act in ["swim", "float"]
	body.body.set_water(2.0 * body.plan.hip_height if wet else 0.0)
	body.water_level = 2.0 * body.plan.hip_height if wet else -INF
	body.bed_level = 0.0


func _title(number: int, herd: bool) -> String:
	return "body %d, %s" % [number, "herd" if herd else "player"]


## Joue tous les actes et appelle `seen(acte)` après chaque image ; `before(instant)` la précède.
func _play(cast: Array[Node3D], before: Callable, seen: Callable) -> void:
	var jumped := false
	for k in int(ACTS[-1][0] / FRAME):
		var time := k * FRAME
		var act := _act_at(time)
		before.call(time)
		for body in cast:
			_order(body, act, time)
			if act == "jump" and not jumped:
				body.jump()
			body.advance(FRAME)
		jumped = jumped or act == "jump"
		seen.call(act)
		if k % 30 == 0:
			await _alive()


## Les pires écarts par acte, en mm, et le refus de ceux qui dépassent `limit`.
func _judge(title: String, worst: Dictionary, limit: float) -> void:
	var told := ""
	for act: String in worst:
		told += " %s %.2f" % [act, worst[act] * 1000.0]
		_check("%s, %s" % [title, act], worst[act] <= limit)
	print("POSE-BRIDGE: %s, worst mm:%s" % [title, told])
	_check("%s: every act" % title, worst.size() == ACTS.size())
	_judged += 1


## Le pont et `rig.gd`, près de zéro.
func _alike(number: int, herd: bool) -> void:
	var title := _title(number, herd)
	var cast: Array[Node3D] = [
		await _raise(number, herd, false, NEAR), await _raise(number, herd, true, NEAR)
	]
	var falls := [0, 0]
	for k in 2:
		cast[k].rig.footfall.connect(
			func(_a: Vector3, _n: Vector3, _y: float, _r: float) -> void: falls[k] += 1
		)
	var gazing := _gazing(cast[0].plan)
	var worst := {}
	var gaits := {}
	var crest := [0.0]
	var from := {}
	var to := {}
	var seen := func(act: String) -> void:
		worst[act] = maxf(worst.get(act, 0.0), _apart(cast[0], cast[1], Vector3.ZERO, gazing))
		gaits[cast[0].rig.gait.name()] = true
		to[act] = cast[0].rig.shown[0].origin
		from[act] = from.get(act, to[act])
		if cast[0].motor.swimming:
			crest[0] = maxf(crest[0], cast[0].motor.crest)
	await _play(cast, func(_time: float) -> void: pass, seen)
	_check("%s: the bridge poses it" % title, cast[0].rig.rust != null)
	_check("%s: rig.gd poses its twin" % title, cast[1].rig.rust == null)
	_judge("%s: against rig.gd" % title, worst, ALIKE)
	for act: String in MOVING:
		_check("%s: %s goes somewhere" % [title, act], from[act].distance_to(to[act]) > 0.5)
	var neck: float = cast[0].motor.neck
	print(
		(
			"POSE-BRIDGE: %s: footfalls %s, gaits %s, neck raised %.2f of %.2f rad"
			% [title, falls, gaits.keys(), crest[0], neck]
		)
	)
	_check("%s: as many footfalls" % title, falls[0] == falls[1] and falls[0] > 0)
	_check("%s: a swimmer lifts its neck" % title, crest[0] >= 0.9 * neck)
	for body in cast:
		body.free()
	_done += 1


## Le pont et `rig.gd` sur un plan incliné, debout, au pas, lancé puis arrêté, droit dans la pente.
func _sloped(number: int, herd: bool) -> void:
	for slope: float in SLOPES:
		var title := "%s, slope %.2f" % [_title(number, herd), slope]
		await _tilt(slope)
		var cast: Array[Node3D] = [
			await _raise(number, herd, false, NEAR), await _raise(number, herd, true, NEAR)
		]
		var falls := [0, 0]
		for k in 2:
			cast[k].rig.footfall.connect(
				func(_a: Vector3, _n: Vector3, _y: float, _r: float) -> void: falls[k] += 1
			)
		var gazing := _gazing(cast[0].plan)
		var worst := {}
		var steepest := 0.0
		var trot := 0.0
		var trots := 0
		for k in int(SLOPE_ACTS[-1][0] / FRAME):
			var act := _act_at(k * FRAME, SLOPE_ACTS)
			for body in cast:
				_order(body, act, 0.0)
				body.advance(FRAME)
			worst[act] = maxf(worst.get(act, 0.0), _apart(cast[0], cast[1], Vector3.ZERO, gazing))
			steepest = maxf(steepest, cast[1].rig.gait.grade)
			if act == "trot":
				trot += cast[1].rig.gait.low
				trots += 1
			if k % 30 == 0:
				await _alive()
		var told := ""
		for act: String in worst:
			told += " %s %.2f" % [act, worst[act] * 1000.0]
			_check("%s, %s" % [title, act], worst[act] <= ALIKE)
		print("POSE-BRIDGE: %s: against rig.gd, worst mm:%s, footfalls %s" % [title, told, falls])
		_check("%s: the bridge poses it" % title, cast[0].rig.rust != null)
		_check("%s: rig.gd poses its twin" % title, cast[1].rig.rust == null)
		_check("%s: the slope is felt" % title, steepest > 0.1)
		# Le pont, lui, ne dit pas sa marche : la même pose que son jumeau la prouve.
		var tall: bool = cast[1].rig.gait.upright()
		_trots[[number, herd, slope]] = trot / trots
		print("POSE-BRIDGE: %s: upright %s, hips at a trot %.3f" % [title, tall, trot / trots])
		_check("%s: upright or not" % title, tall == ([number, herd] in UPRIGHT))
		if not herd and [number, true] in UPRIGHT:
			var beast: float = _trots[[number, true, slope]]
			_check("%s: stoops more than the beast" % title, trot / trots < beast - STOOPS)
		_check("%s: as many footfalls" % title, falls[0] == falls[1] and falls[0] > 0)
		for body in cast:
			body.free()
	await _tilt(0.0)
	_done += 1


## Le sol monte de `slope` par mètre vers +X, où les corps marchent.
func _tilt(slope: float) -> void:
	var plane: WorldBoundaryShape3D = _slab.get_child(0).shape
	plane.plane = Plane(Vector3(-slope, 1.0, 0.0).normalized(), 0.0)
	await _settle_ground()


## Chaque calcul recentré contre lui-même, jamais recentré.
func _shifted(number: int, herd: bool) -> void:
	var title := _title(number, herd)
	var cast: Array[Node3D] = []
	for ours: bool in [false, false, true, true]:
		cast.append(await _raise(number, herd, ours, FAR))
	# Un tableau : une fonction anonyme ne change pas une variable du dehors.
	var state := {"away": Vector3.ZERO, "next": 0}
	var before := func(time: float) -> void:
		if state["next"] >= SHIFTS.size() or time < SHIFTS[state["next"]]:
			return
		state["next"] += 1
		var shift := Vector3(signf(cast[0].motor.position.x) * STEP, 0.0, 0.0)
		_rebase.carry(cast[0], shift)
		_rebase.carry(cast[2], shift)
		state["away"] += shift
	var bridge := {}
	var script := {}
	var seen := func(act: String) -> void:
		bridge[act] = maxf(bridge.get(act, 0.0), _apart(cast[0], cast[1], state["away"], {}))
		script[act] = maxf(script.get(act, 0.0), _apart(cast[2], cast[3], state["away"], {}))
	await _play(cast, before, seen)
	_check("%s: bridges far" % title, cast[0].rig.rust != null and cast[1].rig.rust != null)
	_check("%s: rig.gd far" % title, cast[2].rig.rust == null and cast[3].rig.rust == null)
	_check("%s: every shift" % title, state["next"] == SHIFTS.size())
	_judge("%s: bridge, shifted or not" % title, bridge, STILL)
	_judge("%s: rig.gd, shifted or not" % title, script, STILL)
	for body in cast:
		body.free()
	_done += 1


## La tête, le cou, le mât et ce qu'ils portent.
func _gazing(plan: RefCounted) -> Dictionary:
	var found := {}
	for i: int in plan.bones.size():
		if i == plan.head or i == plan.mast or i in plan.neck or found.has(plan.bones[i].parent):
			found[i] = true
	return found


## Le plus grand écart d'un os entre deux exemplaires, le premier ramené de `away`.
func _apart(one: Node3D, two: Node3D, away: Vector3, but: Dictionary) -> float:
	var a: Array[Transform3D] = one.rig.shown
	var b: Array[Transform3D] = two.rig.shown
	var worst := 0.0 if a.size() == b.size() else INF
	for i in mini(a.size(), b.size()):
		if not but.has(i):
			var gap := (a[i].origin + away).distance_to(b[i].origin)
			worst = maxf(worst, gap) if is_finite(gap) else INF
	return worst


## Le témoin : le pont décalé dans le mauvais sens.
func _backwards() -> void:
	var good := await _raise(0, false, false, FAR)
	var wrong := await _raise(0, false, false, FAR)
	var worst := 0.0
	for k in 240:
		if k == 120:
			var shift := Vector3(STEP, 0.0, 0.0)
			_rebase.carry(good, shift)
			_rebase.carry(wrong, shift)
			wrong.rig.shift_origin(shift * 2.0)
		for body: Node3D in [good, wrong]:
			_order(body, "walk", k * FRAME)
			body.advance(FRAME)
		if k >= 120:
			worst = maxf(worst, _apart(good, wrong, Vector3.ZERO, {}))
	print("POSE-BRIDGE: shifted the wrong way, a body is %.1f m off" % worst)
	_check("the wrong sign is seen", worst > GROSS)
	good.free()
	wrong.free()
	_done += 1


## Le pont lâche en route, loin de l'altitude de naissance : le corps ne saute pas.
## Il marche tant que le sol monte : immobile, il garderait ses pieds où il les a posés.
func _let_go() -> void:
	var body := await _raise(0, false, false, NEAR)
	for k in 600:
		_slab.position.y = LIFT * minf(k / 500.0, 1.0)
		await physics_frame
		_order(body, "walk" if k < 540 else "stand", 0.0)
		body.advance(FRAME)
	_beat = Time.get_ticks_msec()
	_check("the bridge held until then", body.rig.rust != null)
	var was: Array[Transform3D] = body.rig.shown.duplicate()
	body.rig._led = not body.rig._led
	body.advance(FRAME)
	var worst := 0.0
	for i in was.size():
		worst = maxf(worst, was[i].origin.distance_to(body.rig.shown[i].origin))
	var hip: float = body.plan.hip_height
	print("POSE-BRIDGE: let go %.0f m higher: %.2f m off, hip at %.2f m" % [LIFT, worst, hip])
	_check("a body let go does not jump", body.rig.rust == null and worst < 0.5 * hip)
	_slab.position.y = 0.0
	body.free()
	_done += 1


## Un corps se tient à la même hauteur au-dessus de tout sol. Un relief, pas le plan sans fin : un
## rayon parti de sous un plan le touche, pas de sous un relief.
func _heights() -> void:
	var field := HeightMapShape3D.new()
	field.map_width = 65
	field.map_depth = 65
	field.map_data.resize(65 * 65)
	var shape := CollisionShape3D.new()
	shape.shape = field
	var land := StaticBody3D.new()
	land.add_child(shape)
	root.add_child(land)
	_slab.position.y = -20000.0
	var rigs: GDScript = load("res://locomotion/rig.gd")
	for herd: bool in [false, true]:
		for ours: bool in [false, true]:
			var title := "%s, %s" % [_title(0, herd), "rig.gd" if ours else "bridge"]
			var usual := INF
			# Pour tout squelette à naître : `Creature._surface` en refait un, qui rappellerait le pont.
			rigs._on_rust = not ours
			for tall: float in HEIGHTS:
				var stood := await _stand_everywhere(land, tall, herd, ours)
				if usual == INF:
					usual = stood["born"]
				for how: String in stood:
					var off: float = stood[how] - usual
					if absf(off) > 0.05:
						print("POSE-BRIDGE: %s, %s at %.0f m: %.2f m off" % [title, how, tall, off])
					_check("%s: %s at %.0f m" % [title, how, tall], absf(off) <= 0.05)
			print("POSE-BRIDGE: %s: hips %.2f m above every ground" % [title, usual])
	rigs._on_rust = true
	land.free()
	_slab.position.y = 0.0
	_done += 1


## Hauteur de la hanche au-dessus de ce sol, par façon d'y arriver.
func _stand_everywhere(land: Node3D, tall: float, herd: bool, ours: bool) -> Dictionary:
	var stood := {}
	for how: String in ["born", "late", "moved", "recovered"]:
		land.position.y = {"late": -20000.0, "moved": 0.0}.get(how, tall)
		await _settle_ground()
		var body := await _raise(0, herd, ours, NEAR)
		_stand(body, 20)
		land.position.y = tall
		await _settle_ground()
		if how == "moved":
			body.move_to(NEAR, 0.0)
			if herd:
				_stance.new(false).fit(body)
		elif how == "recovered":
			# `rig.gd` se remet lui-même ; le pont, lui, lâche, et `rig.gd` reprend.
			if ours:
				body.rig._recover(body.motor)
			else:
				body.rig._led = not body.rig._led
		_stand(body, 60)
		var bridged: bool = body.rig.rust != null
		_check("%s posed by the right one" % how, bridged != (ours or how == "recovered"))
		stood[how] = body.rig.shown[0].origin.y - tall
		body.free()
	return stood


func _stand(body: Node3D, images: int) -> void:
	for k in images:
		_order(body, "stand", 0.0)
		body.advance(FRAME)


func _settle_ground() -> void:
	_beat = Time.get_ticks_msec()
	await physics_frame
	await physics_frame
