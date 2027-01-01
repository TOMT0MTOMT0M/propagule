extends "res://world/open_fallen_wood_stage.gd"
## Les corps de `open_fallen_wood_proof.gd` contre ses bois : franchir, buter, s'arrêter dessus, y
## retomber.

# --- Les courses ---


## Des corps lancés contre un bois : par le travers, de biais, en long. Par le travers, un bois pour
## chaque cas de la table qu'on trouve ici à ce corps.
func _runs() -> void:
	var met := {}
	for body in _bodies:
		for angle: float in [PI * 0.5, PI * 0.25]:
			for case: int in [Rule.Case.STEPPED, Rule.Case.CLIMBED]:
				var line := _line(body, "trunk", angle, case)
				if line == null:
					continue
				met[[body, case]] = true
				met[[body, angle]] = true
				for pace: String in PACES:
					await _cross(body, line, angle, pace)
			_check(
				(
					"hip %.2f m crosses a trunk at %d deg"
					% [body.plan.hip_height, roundi(rad_to_deg(angle))]
				),
				met.has([body, angle])
			)
		var wall := _line(body, "trunk", PI * 0.5, Rule.Case.STOPPED)
		if wall != null:
			await _charge(body, "trunk", PI * 0.5, wall)
			met[[body, Rule.Case.STOPPED]] = true
	_check("a small body is stopped by a trunk", met.has([_bodies[0], Rule.Case.STOPPED]))
	_check("the middle one climbs a trunk", met.has([_bodies[1], Rule.Case.CLIMBED]))
	_check("and is stopped by a bigger one", met.has([_bodies[1], Rule.Case.STOPPED]))
	_check("the big one steps over a trunk", met.has([_bodies[2], Rule.Case.STEPPED]))
	for body in _bodies:
		for run: Array in [
			["trunk", PI * 0.25], ["trunk", 0.0], ["stump", PI * 0.5], ["plate", 0.0]
		]:
			var line := _line(body, run[0], run[1])
			if line == null:
				_check("%s, hip %.2f m: no clear approach" % [run[0], body.plan.hip_height], false)
			elif line.case == Rule.Case.STOPPED:
				await _charge(body, run[0], run[1], line)
			else:
				await _cross(body, line, run[1], "cruise")


## Les mêmes, sur des troncs couchés dans la pente : à flanc, le corps va de niveau, et le tronc est
## aussi haut devant lui que sur le plat.
func _slopes() -> void:
	for tilt: Vector2 in TILTS.slice(1):
		var done := 0
		for body in _bodies:
			for angle: float in [PI * 0.5, PI * 0.25]:
				for case: int in [Rule.Case.STEPPED, Rule.Case.CLIMBED]:
					var line := _line(body, "trunk", angle, case, tilt)
					if line == null:
						continue
					done += 1
					for pace: String in ["walk", "cruise"]:
						await _cross(body, line, angle, pace)
		_check("%d ways across trunks that rise %.2f m a metre or more" % [done, tilt.x], done >= 3)


## Un corps franchit un bois : son ventre reste au-dessus, sans à-coup.
func _cross(body: Creature, line: Line, angle: float, pace: String) -> void:
	var walk := _trunks.walk_of(body)
	var speed: float = _pace(body, pace)
	await _put(
		body, line.begin - line.way * (_run_up(line, walk) if pace == "sprint" else 0.0), line.way
	)
	var rest := _lift(body)
	var fastest := 0.0
	var slowest := INF
	var sunk := -INF
	var middle := -INF
	var jolt := 0.0
	var launch := 0.0
	var where := ""
	var lift := 0.0
	var before := rest
	var past := -INF
	for i in int((line.run + 4.0) * 2.0 / speed * 3.0 / FRAME) + 120:
		body.wish = line.way
		body.wish_speed = speed
		_step(body)
		past = (body.motor.position - line.at).dot(line.way)
		var now := _lift(body)
		# L'élan pris en terrain libre, plus loin que `line.run`, se dit à part.
		if past < -line.run and not _trunks._bearer.is_up:
			launch = maxf(launch, absf(now - before))
		elif absf(now - before) > jolt:
			jolt = absf(now - before)
			where = "%.2f m past it, %+.3f m" % [past, now - before]
		before = now
		if past < -line.wide:
			fastest = maxf(fastest, body.motor.speed)
		else:
			slowest = minf(slowest, body.motor.speed)
		var deep := _sunk(body, line.timber)
		sunk = maxf(sunk, deep)
		for solid in line.timber.solids:
			if Rule.edge(solid, body.motor.position).z < 0.0:
				lift = maxf(lift, now - rest)
				middle = maxf(middle, deep)
				break
		if past > line.run:
			break
		if i % 8 == 0:
			await process_frame
	var told := (
		"%s at %d deg, hip %.2f m, %s %.1f m/s: %.2f m high, %s; lifted %.2f m, belly %.3f m in"
		% [
			line.timber.title,
			roundi(rad_to_deg(angle)),
			walk.hip,
			pace,
			fastest,
			line.high,
			CASES[line.case],
			lift,
			middle
		]
	)
	told += " (%.3f m at either end), %.3f m a frame, ends %.2f m past it" % [sunk, jolt, past]
	if absf(line.timber.rise) >= TILTS[1].x:
		told += ", rises %.2f m a metre" % absf(line.timber.rise)
	if launch >= JOLT:
		told += ", %.3f m a frame at the start, in the open" % launch
	if jolt >= JOLT:
		told += ", jolt at " + where
	# Au-dessus du bois, et jamais plus haut que lui : une hauteur mal lue lève trop.
	# Au sprint ou dans la pente, la foulée seule y arrive : le lot n'a pas à y ajouter 1 cm.
	var most := JOLT
	if jolt >= JOLT:
		var bare := await _bare_jolt(body, line, pace)
		told += ", %.3f m a frame without the wood" % bare
		most = maxf(JOLT, bare + 0.01)
	var good := past > line.wide and sunk < SUNK * walk.hip and jolt < most and is_finite(middle)
	good = good and lift < line.high + 0.15 * walk.hip
	if line.case == Rule.Case.CLIMBED:
		good = good and slowest < speed * 0.75
	_check(told, good)


## Le même passage, sans aucun bois : ce que le bassin monte ou descend de lui-même par image.
func _bare_jolt(body: Creature, line: Line, pace: String) -> float:
	var kept := _trunks.wood
	_trunks.wood = false
	_trunks._seen_at = Vector2.INF
	var walk := _trunks.walk_of(body)
	var run_up := _run_up(line, walk) if pace == "sprint" else 0.0
	await _put(body, line.begin - line.way * run_up, line.way)
	var jolt := 0.0
	var before := _lift(body)
	for i in 2000:
		body.wish = line.way
		body.wish_speed = _pace(body, pace)
		_step(body)
		var past := (body.motor.position - line.at).dot(line.way)
		var now := _lift(body)
		if past > -line.run:
			jolt = maxf(jolt, absf(now - before))
		before = now
		if past > line.run:
			break
		if i % 8 == 0:
			await process_frame
	_trunks.wood = kept
	_trunks._seen_at = Vector2.INF
	return jolt


## Arrêté à cheval sur un bois, il y tient sans trembler et sans s'y enfoncer. Il monte et descend
## encore un peu, avec ou sans le bois sous lui : ses pattes se replacent une à une.
func _halt(body: Creature, case: Rule.Case) -> bool:
	var line := _line(body, "trunk", PI * 0.5, case)
	if line == null:
		return false
	await _put(body, line.begin, line.way)
	for i in 2000:
		body.wish = line.way
		body.wish_speed = body.motor.walk_speed
		_step(body)
		if (body.motor.position - line.at).dot(line.way) > 0.0:
			break
		if i % 8 == 0:
			await process_frame
	body.wish = Vector2.ZERO
	body.wish_speed = 0.0
	await _wait(body, 1.5)
	var least := INF
	var most := -INF
	var jolt := 0.0
	var sunk := -INF
	var before := _lift(body)
	for i in 120:
		_step(body)
		var now := _lift(body)
		jolt = maxf(jolt, absf(now - before))
		before = now
		least = minf(least, now)
		most = maxf(most, now)
		sunk = maxf(sunk, _sunk(body, line.timber))
	var hip: float = body.plan.hip_height
	_check(
		(
			"halted on %s, hip %.2f m, %.2f m high, %s: belly %.3f m in, %.3f m up and down, %.4f m a frame"
			% [line.timber.title, hip, line.high, CASES[case], sunk, most - least, jolt]
		),
		is_finite(sunk) and sunk < SUNK * hip and jolt < 0.02 * hip
	)
	return true


## Chaque corps sur ce qu'il trouve : aucun tronc semé n'est assez bas pour que le petit l'enjambe,
## ni assez haut pour que le grand y monte.
func _halts() -> void:
	for body in _bodies:
		var many := 0
		for case: Rule.Case in [Rule.Case.STEPPED, Rule.Case.CLIMBED]:
			many += int(await _halt(body, case))
		var least := 2 if body == _bodies[1] else 1
		_check("hip %.2f m halts on %d trunks" % [body.plan.hip_height, many], many >= least)


## De quoi se lancer au sprint, si la place est libre derrière le départ (m).
func _run_up(line: Line, walk: RefCounted) -> float:
	for back: float in [8.0, 6.0, 4.0, 2.0]:
		var longer := Line.new()
		longer.timber = line.timber
		longer.at = line.at
		longer.begin = line.begin - line.way * back
		longer.way = line.way
		longer.run = line.run + back * 0.5
		if _is_open(longer, walk.girth + 0.25, 0.2):
			return back
	return 0.0


func _pace(body: Creature, pace: String) -> float:
	var motor := body.motor
	return {"walk": motor.walk_speed, "cruise": motor.cruise_speed, "sprint": motor.top_speed}[pace]


## De combien le dessous du tronc, l'axe moins son rayon, entre dans un bois qu'il franchit (m).
func _sunk(body: Creature, timber: Timber) -> float:
	var out := -INF
	var plan := body.plan
	for i in plan.trunk:
		var bone := plan.bones[i]
		var frame: Transform3D = body.rig.pose[i]
		var long := bone.head.distance_to(bone.tail)
		for k in 5:
			var p := frame.origin + frame.basis.y * long * k / 4.0
			var under := p.y - lerpf(bone.radius_head, bone.radius_tail, k / 4.0)
			var at := Vector2(p.x, p.z)
			for solid in timber.solids:
				if Rule.edge(solid, at).z < 0.0:
					out = maxf(out, _over(solid, at) - under)
	return out


## Un corps lancé en croisière contre un bois qui l'arrête.
func _charge(body: Creature, kind: String, angle: float, line: Line) -> void:
	var walk := _trunks.walk_of(body)
	await _put(body, line.begin, line.way)
	var motor := body.motor
	var pace: float = motor.cruise_speed
	var deepest := -INF
	var touched := Vector2.INF
	for i in int((line.run * 2.0 + 2.0) / pace * 1.7 / FRAME):
		body.wish = line.way
		body.wish_speed = pace
		_step(body)
		motor = body.motor
		deepest = maxf(deepest, _depth(body, line.timber))
		if walk.by != null and not touched.is_finite():
			touched = motor.position
		if (motor.position - line.at).dot(line.way) > line.run:
			break
		if i % 8 == 0:
			await process_frame
	var end: float = (motor.position - line.at).dot(line.way)
	var slid: float = motor.position.distance_to(touched) if touched.is_finite() else 0.0
	var good := touched.is_finite() and deepest < DEEP
	if kind == "trunk" and angle > PI * 0.4:
		good = good and end < 0.0 and motor.speed < pace * 0.3
	elif angle > 0.0 and kind == "trunk":
		good = good and slid > 1.0
	_check(
		(
			"%s at %d deg, hip %.2f m: %.2f m high, stopped; ends %.2f m past it, slid %.2f m, %.2f m in"
			% [kind, roundi(rad_to_deg(angle)), walk.hip, line.high, end, slid, deepest]
		),
		good
	)


# --- Retomber sur un bois ---


## Un saut, une sortie de l'eau et la fin d'un vol sur un tronc : le bassin monte peu à peu, et le
## ventre finit au-dessus.
func _landings() -> void:
	var body := _bodies[1]
	for how: String in ["a jump", "out of the water"]:
		await _land_on(body, _runway(body, 10.0, true), how)
	var bird := await _bird()
	await _land_on(bird, _runway(bird, 20.0, true), "a flight")


## Le même geste, d'abord en terrain libre : il dit sa portée. Puis plusieurs fois sur le bois,
## parti d'autant avant, sans la levée et avec.
func _land_on(body: Creature, line: Line, how: String) -> void:
	if line == null:
		_check("a trunk for %s to end on" % how, false)
		return
	var long := (line.at - line.begin).length()
	var free := await _gesture(body, line, how, long)
	var far := free.x + long
	# La fin d'un vol bouge d'un demi-mètre d'une foulée à l'autre : on cherche plus large.
	var tries: Array[float] = [-0.15, 0.0, 0.15]
	if how == "a flight":
		tries = [-1.6, -1.4, -1.2, -1.0, -0.8, -0.6, -0.4, -0.2]
	var kept := _trunks.carries
	var told: Array[Vector3] = []
	for carried: bool in [false, true]:
		_trunks.carries = carried and kept
		var worst := Vector3(0.0, 0.0, -INF)
		if is_finite(far) and far < long:
			for late: float in tries:
				var one := await _gesture(body, line, how, far + late)
				if absf(one.x) < 0.4:
					worst = Vector3(worst.x + 1.0, maxf(worst.y, one.y), maxf(worst.z, one.z))
		told.append(worst)
	_trunks.carries = kept
	# Lancé à 4 m/s, un corps qui finit son vol a dépassé le bois 0,4 s plus tard.
	var weighed := is_finite(told[1].z)
	_check(
		(
			(
				"%s of %.1f m ends on %s: %d landings on it, %.3f m a frame (%.3f m without), "
				% [how, far, line.timber.title, int(told[1].x), told[1].y, told[0].y]
			)
			+ (
				"belly %.3f m in" % told[1].z
				if weighed
				else "gone from it before its belly is weighed"
			)
		),
		(
			told[1].x > 0.0
			and told[1].y < maxf(JOLT, told[0].y + 0.01)
			and (weighed or how == "a flight")
			and told[1].z < SUNK * body.plan.hip_height
		)
	)


## Un corps part `back` mètres avant le milieu du bois, et saute, sort de l'eau ou s'envole. Rend où
## il touche terre, depuis ce milieu ; le plus grand à-coup du bassin ensuite, sur son corps et non
## dans sa chute ; et de combien le ventre est dans le bois, 0,4 s plus tard.
func _gesture(body: Creature, line: Line, how: String, back: float) -> Vector3:
	var hip: float = body.plan.hip_height
	var begin := line.at - line.way * back
	await _put(body, begin, line.way)
	var landed := INF
	var since := -1
	var was := 0.0
	var jolt := 0.0
	var sunk := -INF
	var gone := false
	for i in 900:
		var motor := body.motor
		var far := (motor.position - begin).dot(line.way)
		body.wish = line.way
		body.wish_speed = _pace(body, "walk")
		if how == "out of the water":
			body.bed_level = _land.ground.height(motor.position.x, motor.position.y)
			# La rive monte : elle est à sec au bout de 2 m.
			var depth := hip * 3.0 * clampf(1.0 - far / 2.0, 0.0, 1.0)
			body.water_level = body.bed_level + depth if depth > 0.0 else -INF
		elif how == "a flight":
			body.wish_speed = motor.cruise_speed
			if i == 20:
				body.jump()
			body.flap = i > 20 and far < 6.0
			body.climb = 0.5 if far < 6.0 else -1.0
		elif far > 0.8 and not gone:
			body.jump()
			gone = true
		_step(body)
		motor = body.motor
		var aloft: bool = motor.swimming or motor.under or motor.flying
		aloft = aloft or motor.air != Creature.Motor.Air.GROUND
		var now: float = body.rig.root_at().y - motor.height
		if since < 0:
			if aloft:
				since = 0
		elif since == 0:
			if not aloft:
				since = 1
				landed = (motor.position - line.at).dot(line.way)
		else:
			since += 1
			jolt = maxf(jolt, absf(now - was))
			body.wish_speed = 0.0
			if since > 24:
				sunk = maxf(sunk, _sunk(body, line.timber))
			if since > 40:
				break
		was = now
		if i % 8 == 0:
			await process_frame
	body.flap = false
	body.climb = 0.0
	body.water_level = -INF
	body.bed_level = -INF
	return Vector3(landed, jolt, sunk)


func _bird() -> Creature:
	for body in _bodies:
		if body.body.capabilities()["flight"] != "None":
			return body
	return await _body(1000, FLIER)


## De combien le milieu du corps entre dans un bois qui l'arrête.
func _depth(body: Creature, timber: Timber) -> float:
	var walk := _trunks.walk_of(body)
	var motor := body.motor
	var most := -INF
	for solid in timber.solids:
		var across := Rule.across(solid, motor.forward())
		var high := solid.top_at(motor.position) - motor.height
		var case := Rule.case_of(high, across, solid.flat, walk.hip, walk.length, 0.0, walk.reach)
		# Un cas acquis tient jusqu'à 1,25 fois sa limite (`_hold`).
		if case == Rule.Case.STOPPED and (solid.flat <= 0.0 or high > walk.reach * walk.hip * 1.25):
			most = maxf(most, walk.girth - Rule.edge(solid, motor.position).z)
	return most


## Du terrain libre, un tronc `long` mètres plus loin. `low` : un tronc qu'il franchit, et de face.
func _runway(body: Creature, long := 20.0, low := false) -> Line:
	var walk := _trunks.walk_of(body)
	for timber in _timbers:
		if not String(timber.title).begins_with("trunk") or timber.solids.is_empty():
			continue
		var high: float = _crest(timber, timber.at).y
		high = (high - _land.ground.height(timber.at.x, timber.at.y)) / walk.hip
		if low and (high < 0.4 or high > walk.reach * 0.9):
			continue
		for turn in 24:
			var line := Line.new()
			line.timber = timber
			line.at = timber.at
			line.way = Vector2.from_angle(TAU * turn / 24.0)
			line.begin = line.at - line.way * long
			line.run = 5.0
			if low and absf(line.way.dot(timber.way)) > 0.6:
				continue
			if _is_open(line, walk.girth + (0.3 if low else 1.0), 0.16):
				return line
	return null
