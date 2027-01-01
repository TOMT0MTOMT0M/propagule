extends "res://world/open_herd_death_stage.gd"
## Preuve de la mort affichée dans les troupeaux (spec 054, D1 ; spec 026, règles 26 à 31 ; spec
## 034, règles 6 à 10 bis), sans affichage.
##
##   godot --headless --path godot --script res://world/open_herd_death_proof.gd -- --unseen=all
##
## Vrais : le relief, `open_herds.gd`, la règle des troupeaux, les corps de la faune de ce monde et
## leur chute. D'essai : la mort même. La preuve écrit la fiche d'une morte, et un relais devant le
## vrai pont rend `carcasses` et `flesh_count` à sa place : elle vaut avec ou sans la morsure dans
## le pont. Les os se lisent sur le squelette montré, pas dans la pose calculée.
## Rend `HERD DEATH: PASS` ou `HERD DEATH: FAIL …`. `--part=` : `fall` (une légère, une moyenne, une
## de plus d'une tonne, à plat et sur 15 à 25° : chute, repos, éloignement, retour ; `--only=0,2` :
## celles-là), `origin` (l'origine bouge pendant la chute, puis après), `again` (tuée un autre jour,
## puis revenue vivante), `asked` (mordre, qui tressaille, qui est devant, quelle carcasse ; sur un
## faux pont),
## `solid` (le joueur au sprint, puis une bête vivante, lancés droit sur une morte de chaque taille,
## de flanc et de bout, puis menés autour ; `--only=` comme `fall`), `seam` (sa carcasse est donnée
## dans l'autre tour du monde ; la liste n'est relue que si le compteur a bougé, ou si le pont est
## neuf), `refused` (le
## pont refuse de coucher ce corps sous les yeux du joueur ; puis le compte des corps refusés,
## toutes les espèces de quatre graines), `sprint` (tuée à sa pointe, quelqu'un sur sa glissade : la
## forme solide suit le corps montré et écarte sans à-coup), `aside` (couchée à deux mètres de
## côté) ; `--only=` comme `fall` pour les deux ; `watched` (retrouvée à cinq mètres du joueur qui
## regarde, puis sous ses pieds), `trunk` (tuée contre un tronc couché, où sa place entre).


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	await _build()
	await _open()
	_land.trail = Tracks.new()
	_sweep()
	var parts := PackedStringArray(["fall", "origin", "again", "asked", "solid"])
	parts.append_array(["seam", "refused", "sprint", "aside", "watched", "trunk"])
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--part="):
			parts = argument.trim_prefix("--part=").split(",")
		elif argument.begins_with("--only="):
			_only = argument.trim_prefix("--only=").split(",")
	for part in parts:
		match part:
			"fall":
				await _falls()
			"origin":
				await _origins()
			"again":
				await _again()
			"asked":
				await _asked_for()
			"solid":
				await _solid()
			"seam":
				await _seam()
			"refused":
				await _refused()
			"sprint":
				await _sprints()
			"aside":
				await _asides()
			"watched":
				await _watched()
			"trunk":
				await _by_a_trunk()
			_:
				_bad.append("no part is named " + part)
	var told := "PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)
	print("HERD DEATH: %s %s" % [" ".join(parts), told])
	quit()


# --- Tomber, rester, se retrouver ---


func _falls() -> void:
	for k in BEASTS.size():
		if not _only.is_empty() and str(k) not in _only:
			continue
		var row: Array = BEASTS[k]
		_populate(row[0])
		var species := _pick(row[1])
		for steep: bool in [false, true]:
			await _slay(species, row[2], STEEP if steep else FLAT, -1 if steep else 1)


func _slay(species: int, masses: Vector2, slopes: Vector2, side: int) -> void:
	var beast := await _bring_one(species, slopes)
	if beast == null:
		return
	var body := beast.body
	var id: int = beast.told["id"]
	var mass := body.motor.mass
	var title := "%.1f kg" % mass
	_check("%s, %.0f to %.0f kg asked" % [title, masses.x, masses.y], _is_in(mass, masses))
	_check("%s: no body to eat while it lives" % title, _lying(id) == null)
	var long: float = body._length()
	var living := _bones(body)
	var speed := body.motor.speed
	var rest := _kill(beast, side, 3)
	var slope := _slope(rest, maxf(long * 0.5, 1.0))
	title += " on %.0f deg" % slope
	_check("%s, %.0f to %.0f deg asked" % [title, slopes.x, slopes.y], _is_in(slope, slopes))
	_turn()
	if not is_instance_valid(body):
		_check("%s: the body killed in sight is the one that falls" % title, false)
		return
	var leap := _apart(living, _bones(body))
	var hip: float = body.plan.hip_height
	_check(
		"%s, %.1f m/s: %.3f m at the frame of the blow" % [title, speed, leap],
		leap < LEAP * hip + speed * FRAME * 2.0
	)
	var took := await _until_settled(body)
	var fell := "falls in %.2f s" % took if body.is_settled() else "still up after %.0f s" % GIVEN
	_check("%s: %s" % [title, fell], _is_in(took, FALL))
	_one_thud(id, body, speed, rest, took, title)
	# Ses voiles finissent de se poser.
	for i in int(2.5 / FRAME):
		_turn()
	var gap := _gap(body, rest)
	_check(
		"%s: ends %.3f m from its place, %.2f m long" % [title, gap, long],
		gap < maxf(OFF * long, ROLL)
	)
	var lain := _bones(body)
	var stir := 0.0
	for i in int(5.0 / FRAME):
		_turn()
		stir = maxf(stir, _apart(lain, _bones(body)))
		if i % 10 == 0:
			await process_frame
	_check("%s: moves %.2f mm in 5 s" % [title, stir * 1000.0], stir < STIR)
	_check("%s: no stroke, no order" % title, _struck == 0 and body.wish_speed == 0.0)
	_check("%s: no wood looked for" % title, not _trunks._walks.has(body))
	_check("%s: no more tracks" % title, body in _land.trail.left)
	_check("%s: no more footsteps" % title, not _herds.steps._bodies.has(id))
	_check("%s: among the bodies shown" % title, _herds._beasts.has(id) and body.visible)
	_check("%s: this body is the one to eat" % title, _lying(id) == body)
	await _leave(species, id, lain, body.motor.heading, title)


## Le bruit de sa chute, demandé une fois, pour l'instant où le tronc touche.
func _one_thud(
	id: int, body: Creature, speed: float, rest: Vector2, took: float, title: String
) -> void:
	var falls := _thuds.falls
	_check("%s: %d thud asked" % [title, falls.size()], falls.size() == 1)
	if falls.is_empty():
		return
	var one := falls[0]
	var at: Vector3 = one["at"]
	_check(
		"%s: the thud is hers: %s" % [title, one],
		(
			one["id"] == id
			and is_equal_approx(one["kg"], body.motor.mass)
			and absf(one["glide"] - speed) < 0.05
			and one["ground"] == "sable"
			and Vector2(at.x, at.z).distance_to(rest) < STIR
		)
	)
	var share: float = one["after"] / took
	_check("%s: heard at %.2f of the fall" % [title, share], _is_in(share, Vector2(0.4, 0.6)))


## Le joueur s'en va à 250 m, l'image oublie tout ; il revient.
func _leave(species: int, id: int, lain: PackedVector3Array, heading: float, title: String) -> void:
	var stood := _hero.motor.position
	_away = true
	await _put(_hero, stood + Vector2(-250.0, 0.0) * signf(stood.x + 0.5), Vector2.RIGHT)
	for i in 30:
		_turn()
		await process_frame
	_check(
		"%s: gone with the player" % title, _herds._beasts.is_empty() and _herds._dead.is_empty()
	)
	await _put(_hero, stood, Vector2.RIGHT)
	_away = false
	var again := await _await_body(species, id)
	if again == null:
		_check("%s: found again" % title, false)
		return
	var body := again.body
	_check("%s: found lying at its first image" % title, body.is_settled())
	var now := _bones(body)
	var apart := _apart(lain, now)
	_check("%s: found %.2f mm from where it lay" % [title, apart * 1000.0], apart < STIR)
	var turned := absf(angle_difference(heading, body.motor.heading))
	_check("%s: found turned by %.4f rad" % [title, turned], turned < 0.001)
	var stir := 0.0
	for i in int(2.0 / FRAME):
		_turn()
		if i == 0:
			_ends_in_place(body, _herds._to_local(again.told["at"]), title + ", found")
		stir = maxf(stir, _apart(now, _bones(body)))
	_check("%s: does not fall again, %.2f mm in 2 s" % [title, stir * 1000.0], stir < STIR)
	_check("%s: found without a thud" % title, _thuds.falls.size() == 1)


# --- Retrouvée sous les yeux du joueur, ou tuée contre un bois ---


## Une morte se montre dès que son corps est prêt, regardée ou non ; qui se tient sur sa place en
## est écarté à l'allure de la règle, jamais d'un coup.
func _watched() -> void:
	_populate(1000)
	var species := _pick(MIDDLING)
	var beast := await _bring_one(species, FLAT)
	if beast == null:
		return
	var id: int = beast.told["id"]
	var rest := _kill(beast, 1, 3)
	_turn()
	if not is_instance_valid(beast.body):
		_check("watched: falls in sight", false)
		return
	var laid := beast.body.lying_frame()
	var way := beast.body.motor.forward()
	var aside := way.orthogonal()
	var usual := root.get_camera_3d().global_transform
	for on_it: bool in [false, true]:
		var title := "watched, the player %s" % ("on its place" if on_it else "5 m away")
		_herds.clear()
		var from := rest + aside * (0.0 if on_it else FACING + float(laid["girth"]))
		await _put(_hero, from, -aside)
		_look_at(rest, from + aside * (FACING if on_it else 0.0))
		var waited: float = await _await_watched(species, id)
		_check("%s: shown %.2f s after its body is ready" % [title, waited], waited < SOON)
		if not is_finite(waited):
			continue
		var body: Creature = _herds._beasts[id].body
		_check("%s: the player was looking there" % title, _herds._is_watched(body, rest))
		_check(
			"%s: %.1f mm from its place" % [title, body.motor.position.distance_to(rest) * 1000.0],
			body.is_settled() and body.motor.position.distance_to(rest) < STIR
		)
		var shoved := 0.0
		for i in int(5.0 / FRAME):
			var stood := _hero.motor.position
			_turn()
			shoved = maxf(shoved, _hero.motor.position.distance_to(stood) / FRAME)
			if i % 10 == 0:
				await process_frame
		var deep := _overlap(_hero, OpenHerds.OpenBodies.measure(_hero), body)
		_check("%s: pushed at %.2f m/s at most" % [title, shoved], shoved < GLIDE)
		_check("%s: %.1f cm into it after 5 s" % [title, deep * 100.0], deep < SLACK.y + TOUCH)
		_ends_in_place(body, rest, title)
	root.get_camera_3d().global_transform = usual


## Elle bute contre un tronc couché et y meurt, sa place dans le bois : ni sa chute ni son corps
## retrouvé ne s'en écartent.
func _by_a_trunk() -> void:
	_populate(1000)
	var species := _pick(MIDDLING)
	var beast := await _bring_one(species, FLAT)
	if beast == null:
		return
	var id: int = beast.told["id"]
	var body := beast.body
	var way := body.motor.forward()
	var front: float = beast.frame.front
	var wood := body.motor.position + way * (front + 0.8)
	if _block_at(wood) == null:
		_check("trunk: a wood to lay there", false)
		return
	_lay_log(wood, way.orthogonal().angle(), 8.0, maxf(0.5, body.plan.hip_height))
	var stopped := false
	for i in int(4.0 / FRAME):
		_turn()
		stopped = stopped or _trunks.walk_of(body).by != null
		if stopped and i % 10 == 9:
			break
		if i % 10 == 0:
			await process_frame
	_check("trunk: it comes against the wood", stopped)
	_kill(beast, 1, 3)
	var rest := _tell_dead(id, wood)
	_turn()
	if not is_instance_valid(body):
		_check("trunk: falls in sight", false)
		_take_up()
		return
	await _until_settled(body)
	for i in int(2.5 / FRAME):
		_turn()
	_check(
		"trunk: ends %.3f m from its place, in the wood" % _gap(body, rest),
		_gap(body, rest) < maxf(OFF * body._length(), ROLL)
	)
	_ends_in_place(body, rest, "trunk")
	_check("trunk: no wood looked for", not _trunks._walks.has(body))
	_herds.clear()
	var again := await _await_body(species, id)
	_take_up()
	if again == null:
		_check("trunk: found again", false)
		return
	var off := again.body.motor.position.distance_to(rest)
	_check("trunk: found %.1f mm from its place" % (off * 1000.0), off < STIR)


# --- L'origine du monde bouge ---


func _origins() -> void:
	_populate(1000)
	var species := _pick(MIDDLING)
	# D'abord loin de l'origine, comme un joueur qui a marché : le retour est un vrai recentrage.
	var by := Vector2i(1 if _home.x >= 0.0 else -1, 0)
	_move_origin(by)
	var beast := await _bring_one(species, FLAT)
	if beast == null:
		_move_origin(-by)
		return
	var body := beast.body
	_kill(beast, 1, 3)
	for i in int(0.4 / FRAME):
		_turn()
	var before := _bones(body)
	_turn()
	var pace := _apart(before, _bones(body))
	before = _bones(body)
	var off := _off_shown(body)
	var solid := _herds._to_world(_told_of(body).at)
	_move_origin(-by)
	_check("origin: the falling body is kept", is_instance_valid(body) and not body.is_settled())
	if not is_instance_valid(body):
		return
	_check(
		"origin: falling, moved by %.2f mm" % (_shifted(before, -by, body) * 1000.0),
		_shifted(before, -by, body) < STIR
	)
	before = _bones(body)
	_turn()
	var next := _apart(before, _bones(body))
	var then := _off_shown(body)
	var moved := Vector2(_herds._to_world(_told_of(body).at) - solid).length() / 1000.0
	_check(
		(
			"origin: solid %.1f mm off what is shown, %.1f after"
			% [_most(off) * 1e3, _most(then) * 1e3]
		),
		maxf(_most(off), _most(then)) < SHARE * body._length()
	)
	_check("origin: solid moved by %.1f mm in the world" % (moved * 1e3), moved < pace * 2.0 + STIR)
	_check(
		"origin: %.1f mm a frame before, %.1f after" % [pace * 1000.0, next * 1000.0],
		next < pace * 2.0 + STIR
	)
	await _until_settled(body)
	for i in int(2.5 / FRAME):
		_turn()
	var rest := _herds._to_local(_corpses.values()[0]["at"])
	_check("origin: ends %.3f m from its place" % _gap(body, rest), _gap(body, rest) < 0.15)
	_ends_in_place(body, rest, "origin")
	before = _bones(body)
	_move_origin(by)
	# Le joueur est alors trop loin de l'origine pour que l'image garde ses bêtes : couchée, elle se
	# déplace comme `recentre` le fait pour chacune.
	_check("origin: dropped with a journey", _herds._beasts.is_empty())
	_move_origin(-by)
	var again := await _await_body(species, _corpses.keys()[0])
	if again == null:
		_check("origin: found again", false)
		return
	_check(
		"origin: lying, found %.2f mm away" % (_apart(before, _bones(again.body)) * 1000.0),
		_apart(before, _bones(again.body)) < STIR
	)
	var shift := Vector3(STEP, 0.0, 0.0)
	before = _bones(again.body)
	Rebase.carry(again.body, shift)
	_herds._rest_on(again, FRAME)
	for i in before.size():
		before[i] -= shift
	var stir := _apart(before, _bones(again.body))
	_check("origin: carried lying, %.2f mm off" % (stir * 1000.0), stir < STIR)
	Rebase.carry(again.body, -shift)


## Comme `open_world.gd`, `shift_origin`.
func _move_origin(by: Vector2i) -> void:
	var shift := Vector3(by.x, 0.0, by.y) * STEP
	Rebase.carry(_hero, shift)
	_land.ground.recentre(by)
	_woods.recentre(by)
	_hero.body.walk_on(_land.ground.source, _land.ground.anchor)
	_herds.recentre(by)
	_trunks.recentre()
	_home -= Vector2(shift.x, shift.z)
	_spot -= Vector2(shift.x, shift.z)


func _shifted(before: PackedVector3Array, by: Vector2i, body: Creature) -> float:
	var moved := before.duplicate()
	for i in moved.size():
		moved[i] -= Vector3(by.x, 0.0, by.y) * STEP
	return _apart(moved, _bones(body))


# --- Le même numéro, un autre corps ---


func _again() -> void:
	_populate(1000)
	var species := _pick(SMALLEST)
	var beast := await _bring_one(species, FLAT)
	if beast == null:
		return
	var id: int = beast.told["id"]
	var old := beast.body
	_kill(beast, 1, 3)
	await _until_settled(old)
	# Tuée trois jours plus tard, à deux mètres de là.
	_corpses[id]["day"] = 6
	_tell_dead(id, _herds._to_local(_corpses[id]["at"]) + Vector2(2.0, 0.0))
	_turn()
	await process_frame
	_check("another day: the old body is gone", not is_instance_valid(old))
	var second := await _await_body(species, id)
	if second == null:
		_check("another day: a body lies there", false)
		return
	var at := _herds._to_local(_corpses[id]["at"])
	_check(
		"another day: a new body %.3f m from its place" % _gap(second.body, at),
		second.body.is_settled() and _gap(second.body, at) < 0.15
	)
	old = second.body
	_corpses.clear()
	_turn()
	await process_frame
	_check("alive again: the dead body is gone", not is_instance_valid(old))
	var third := await _await_body(species, id)
	if third == null:
		_check("alive again: a beast stands", false)
		return
	for i in 30:
		_turn()
	_check(
		"alive again: a new body, up",
		third.body._carcass == null and third.body.visible and _lying(id) == null
	)
	# Tuée sans que l'image la montre, et contre un bois : retrouvée couchée, à sa place même.
	old = third.body
	third.unseen = true
	var place := _kill(third, 1, 9)
	if _block_at(place) == null:
		_check("killed unseen: a wood to lay there", false)
		return
	_lay_log(place, 0.0, 4.0, 0.5)
	_turn()
	await process_frame
	_check("killed unseen: no fall", not is_instance_valid(old))
	var fourth := await _await_body(species, id)
	_take_up()
	if fourth == null:
		_check("killed unseen: a body lies there", false)
		return
	_check(
		"killed unseen: lying %.3f m from its place, on a trunk" % _gap(fourth.body, place),
		fourth.body.is_settled() and fourth.body.motor.position.distance_to(place) < STIR
	)


# --- Ce que le jeu demande ---


func _asked_for() -> void:
	_populate(1000)
	for call: String in ["bite", "can_bite", "nearest_ahead", "carcass", "lying_body"]:
		if not _herds.has_method(call):
			_check("open_herds.gd has %s" % call, false)
			return
	var beast := await _bring_one(_pick(MIDDLING), FLAT)
	if beast == null:
		return
	var id: int = beast.told["id"]
	_keeps_its_mouthful(beast)
	var stood := _hero.motor.position
	var at := beast.body.motor.position
	var flank := beast.body.motor.forward().orthogonal()
	var front: float = OpenHerds.OpenBodies.measure(_hero).front
	_hero.motor.position = at + flank * (front + beast.frame.girth + 0.5)
	_hero.motor.heading = atan2(-flank.x, -flank.y)
	_check("asked: the beast 0.5 m ahead", _herds.call("nearest_ahead", 0.6) == id)
	_check("asked: none within 0.4 m", _herds.call("nearest_ahead", 0.4) == -1)
	_hero.motor.heading += PI
	_check("asked: none behind", _herds.call("nearest_ahead", 0.6) == -1)
	_hero.motor.heading -= PI
	# Le pont d'aujourd'hui ne sait pas mordre : rien, et aucune erreur.
	var real: RefCounted = _herds._sim
	_check("asked: today's bridge refuses", real.has_method("bite") or not _herds.call("bite"))
	var heard: Array[Array] = []
	_herds.connect(
		"bitten",
		func(outcome: int, species: int, on: int) -> void: heard.append([outcome, species, on])
	)
	var mouth := Mouth.new()
	_herds._sim = mouth
	_check("asked: the mouth opens", _herds.call("bite") and mouth.opened == 1)
	mouth.ready = false
	_check("asked: a mouth not ready stays shut", not _herds.call("bite") and mouth.opened == 1)
	(
		mouth
		. told
		. assign(
			[
				{"by": 0xFFFFFFFF, "on": id, "outcome": 2, "species": 5},
				{"by": id, "on": -1, "outcome": 0, "species": -1},
				{"on": id, "outcome": 1, "species": 5},
				{"by": 0xFFFFFFFF, "on": -1, "outcome": 0, "species": -1},
			]
		)
	)
	_herds.call("_tell_bites")
	_herds.call("_tell_bites")
	_herds._sim = real
	_check("asked: the player's two bites, once: %s" % [heard], heard == [[2, 5, id], [0, -1, -1]])
	for outcome in 5:
		var winced := _winces(beast, outcome)
		_check("asked: outcome %d, winces: %s" % [outcome, winced], winced == (outcome in [2, 4]))
	beast.unseen = true
	_check("asked: a hidden one does not wince", not _winces(beast, 2))
	beast.unseen = false
	# Blessée, puis tuée au même pas : la chute l'emporte.
	_winces(beast, 2)
	_kill(beast, 1, 3)
	_herds.hushed = true
	_turn()
	_herds.hushed = false
	_check("asked: no thud in a night slept through", _thuds.falls.is_empty())
	_check("asked: a dead one does not wince", not _winces(beast, 2))
	_check("asked: a dead one is not to bite", _herds.call("nearest_ahead", 3.0) == -1)
	_check("asked: its carcass, as the rule tells it", _herds.call("carcass", id) == _carcasses[id])
	_check("asked: no carcass for another", _herds.call("carcass", id + 1).is_empty())
	_check("asked: its body, as it falls", _lying(id) == beast.body)
	_hero.motor.position = stood


## Seules les menaces font lâcher une bouchée : ni la posture d'une morte, ni celle d'une
## mangeuse (8).
func _keeps_its_mouthful(beast: OpenHerds.Beast) -> void:
	var body := beast.body
	for posture in range(WALK, 9):
		beast.stance.take(body, WALK, _hero, FRAME)
		body.feed(&"tendre", body.eye_point())
		beast.stance.take(body, posture, _hero, FRAME)
		var kept: bool = body._feeding != null
		var danger := posture in [4, CHARGE, HUNT]
		_check(
			"asked: posture %d %s its mouthful" % [posture, "keeps" if kept else "drops"],
			kept != danger
		)
	body._feeding = null
	beast.stance.take(body, WALK, _hero, FRAME)


# --- L'autre tour du monde ---


## `bodies.rs` ramène la place d'une carcasse dans un tour ; la fiche est dans celui du joueur.
func _seam() -> void:
	for lap: int in [WORLD_ROUND, -WORLD_ROUND]:
		_populate(1000)
		var species := _pick(MIDDLING)
		var beast := await _bring_one(species, FLAT)
		if beast == null:
			return
		var title := "seam, %s" % ("east" if lap > 0 else "west")
		var id: int = beast.told["id"]
		var body := beast.body
		var rest := _kill(beast, 1, 3)
		_carcasses[id]["at"].x += lap
		_turn()
		var kept := is_instance_valid(body) and _herds._beasts.has(id) and _lying(id) == body
		_check("%s: still there at the frame of the blow" % title, kept)
		if not kept:
			continue
		await _until_settled(body)
		for i in int(2.5 / FRAME):
			_turn()
		_check(
			"%s: ends %.3f m from its place" % [title, _gap(body, rest)], _gap(body, rest) < 0.15
		)
		await _reads_once(id, title)
		await _leave(species, id, _bones(body), body.motor.heading, title)
		if lap > 0:
			_next_world(id)


## La liste des bouchées ne se relit que si le compteur a bougé (annexe 054, § 3).
func _reads_once(id: int, title: String) -> void:
	var before := _relay.reads
	for i in 60:
		_turn()
	var still := _relay.reads - before
	_check("%s: %d readings in a still second" % [title, still], still == 0)
	_carcasses[id]["left_pm"] = 700
	_relay.count += 1
	for i in 10:
		_turn()
	var left: int = _herds.carcass(id).get("left_pm", -1)
	_check(
		"%s: %d reading once bitten, %d left" % [title, _relay.reads - before, left],
		_relay.reads == before + 1 and left == 700
	)
	_carcasses[id]["left_pm"] = 1000
	_relay.count += 1
	await process_frame


## Un pont neuf repart du même compte : sa liste est lue quand même.
func _next_world(id: int) -> void:
	for how: String in ["cleared", "opened again"]:
		var count := _relay.count
		_carcasses[id]["day"] += 1
		if how == "cleared":
			_herds.clear()
		else:
			var recipe := CreatureBody.resized(CreatureBody.sample(HERO), 1000)
			_herds.open(_land, _hero, _country, 1, SITE, recipe)
			_relay = Relay.new(_herds._sim)
			_relay.count = count
			_herds._sim = _relay
		var before := _relay.reads
		_turn()
		_check(
			"%s with the same count %d: %d reading" % [how, count, _relay.reads - before],
			(
				_relay.reads == before + 1
				and _herds.carcass(id).get("day", -1) == _carcasses[id]["day"]
			)
		)


# --- Un corps que le pont refuse ---


func _refused() -> void:
	_populate(1000)
	var species := _pick(MIDDLING)
	var beast := await _bring_one(species, FLAT)
	if beast == null:
		return
	var id: int = beast.told["id"]
	var body := beast.body
	# L'œil du joueur, à dix mètres, tourné vers elle.
	var eye := root.get_camera_3d()
	var was := eye.global_transform
	var at := body.motor.position
	var middle := Vector3(at.x, _land.ground.height(at.x, at.y) + 0.5, at.y)
	eye.global_position = middle + Vector3(0.0, 1.0, 10.0)
	eye.look_at(middle)
	_kill(beast, 1, 3)
	var anatomy := body.body
	# Un corps sans recette, pour la seule question posée au pont.
	body.body = CreatureBody.new()
	var fell: bool = _herds._fell(beast, _corpses[id].merged({"at": _carcasses[id]["at"]}))
	body.body = anatomy
	_check("refused: the bridge refuses it", not fell)
	var stood := _bones(body)
	for i in 90:
		_turn()
		if i % 10 == 0:
			await process_frame
	var kept := is_instance_valid(body) and _herds._beasts.has(id)
	_check("refused: it does not vanish before the player", kept)
	if kept:
		_check("refused: it stays up, shown", body.visible and body._carcass == null)
		var moved := _apart(stood, _bones(body))
		_check("refused: it stands still, %.2f m" % moved, body.motor.speed < 0.05)
		_check("refused: not one to bite", _herds.nearest_ahead(1000.0) != id)
		eye.look_at(middle + Vector3(0.0, 1.0, 1000.0))
		for i in 5:
			_turn()
			await process_frame
		_check("refused: gone once out of sight", not is_instance_valid(body))
	eye.global_transform = was
	_corpses.clear()
	_count_refused()


# --- Tuée à sa pointe ---


## Trois fois chaque taille : le joueur debout là où elle finit, le joueur qui court vers elle, une
## bête vivante qui vient à sa rencontre.
func _sprints() -> void:
	for k in BEASTS.size():
		if not _only.is_empty() and str(k) not in _only:
			continue
		for who: String in ["the player stands", "the player runs", "a beast comes"]:
			await _sprint(k, who)


func _sprint(k: int, who: String) -> void:
	_kept.clear()
	_target = Vector2.INF
	_populate(BEASTS[k][0])
	var beast := await _bring_one(_pick(BEASTS[k][1]), GENTLE)
	if beast == null:
		return
	var body := beast.body
	var id: int = beast.told["id"]
	var mine: Dictionary = _orders[id]
	var other: OpenHerds.Beast = null
	if who == "a beast comes":
		# Elle attend l'autre sans bouger.
		mine["pace"] = 0.0
		_kept.append(id)
		other = await _join(_pick(AGAINST[k]), body.motor.position)
		if other == null or not is_instance_valid(body):
			_check("sprint, %s: both there: %s" % [who, _absent], false)
			return
		_kept.append(other.told["id"])
		_orders[id] = mine
		_orders[other.told["id"]] = {"posture": WALK, "pace": 0.0}
	mine["pace"] = 1.0
	var top: float = body.motor.top_speed
	for i in int(RUSH / FRAME):
		_turn()
		if not is_instance_valid(body) or body.motor.speed > SPRINT * top:
			break
		if i % 10 == 0:
			await process_frame
	if not is_instance_valid(body):
		_check("sprint, %s: still there" % who, false)
		return
	_spot = body.motor.position
	var speed := body.motor.speed
	var title := "sprint, %.1f kg at %.1f m/s of %.1f, %s" % [body.motor.mass, speed, top, who]
	_check("%s: fast enough" % title, speed > SPRINT * top)
	var rest := _kill(beast, 1, 3)
	_turn()
	if not is_instance_valid(body):
		_check("%s: falls in sight" % title, false)
		return
	var way := body.motor.forward()
	var walker := _hero if other == null else other.body
	var frame := OpenHerds.OpenBodies.measure(walker)
	var front: float = body.lying_frame()["front"]
	_hero.wish = Vector2.ZERO
	_hero.wish_speed = 0.0
	if who == "the player stands":
		walker.move_to(rest + way * (front + frame.girth - REACHES), body.motor.heading + PI * 0.5)
	else:
		walker.move_to(rest + way * (front + frame.front + NEAR_UP), body.motor.heading + PI)
	if other != null:
		other.stance.fit(walker)
	var comes := Callable()
	if who != "the player stands":
		comes = _send.bind(other, rest)
	await _slides(body, rest, title, walker, comes)
	if who == "the player stands":
		var deep := _overlap(_hero, frame, body)
		_check("%s: %.1f cm into it at the end" % [title, deep * 100.0], deep < SLACK.y + TOUCH)
	_hero.wish = Vector2.ZERO
	_hero.wish_speed = 0.0


## Une glissade entière, jugée dès la première image où elle est solide. `walker` : qui se trouve
## sur son chemin, ou nul ; `comes` : ce qui l'envoie vers elle, à chaque image.
func _slides(
	body: Creature, rest: Vector2, title: String, walker: Creature, comes := Callable()
) -> void:
	var way := body.motor.forward()
	var frame := OpenHerds.OpenBodies.measure(walker) if walker != null else null
	var told := PackedStringArray()
	var worst := Vector3.ZERO
	var over := 0.0
	var deep := -INF
	var shoved := 0.0
	var crossed := 0
	var met := false
	for i in int(2.5 / FRAME):
		var stood := walker.motor.position if walker != null else Vector2.ZERO
		var middle := _trunk_middle(body)
		if comes.is_valid():
			comes.call()
		_turn()
		var gap := _off_shown(body)
		worst = worst.max(gap.abs())
		var limit := minf(SHARE * body._length(), MOUTHFUL)
		limit += _trunk_middle(body).distance_to(middle)
		over = maxf(over, _most(gap) / limit)
		if walker != null:
			var now := _overlap(walker, frame, body)
			deep = maxf(deep, now)
			met = met or (now > -TOUCH and not body.is_settled())
			shoved = maxf(shoved, (walker.motor.position - stood).dot(way) / FRAME)
			for guest: OpenHerds.Beast in _herds._beasts.values():
				crossed = maxi(crossed, guest.crossing)
			crossed = maxi(crossed, _herds._bodies.crossing)
		if i % 12 == 0:
			told.append("%.1f s %.2f/%.2f/%.2f" % [i * FRAME, gap.x, gap.y, gap.z])
		if i % 10 == 0:
			await process_frame
	printerr("  KNOWN %s: off ahead/behind/aside (m): %s" % [title, ", ".join(told)])
	_check(
		(
			"%s: solid %.3f m off ahead, %.3f behind, %.3f aside, %.0f %% of what is allowed"
			% [title, worst.x, worst.y, worst.z, over * 100.0]
		),
		over < 1.0
	)
	_ends_in_place(body, rest, title)
	if walker == null:
		return
	_check("%s: pushed at %.2f m/s at most" % [title, shoved], shoved < GLIDE)
	_check("%s: met while it falls" % title, met)
	var slack := minf(SLACK.x * minf(frame.girth, body.lying_frame()["girth"]), SLACK.y)
	_check(
		"%s: %.1f cm into it at worst, %.1f left by the rule" % [title, deep * 1e2, slack * 1e2],
		crossed == 0 and deep < slack + THROUGH
	)
	var ahead := (walker.motor.position - rest).dot(way)
	_check("%s: still ahead, %.2f m" % [title, ahead], ahead > 0.0)


## Couchée à deux mètres de côté, comme sur un versant où rien ne tient là où elle meurt.
func _asides() -> void:
	for k in BEASTS.size():
		if not _only.is_empty() and str(k) not in _only:
			continue
		_populate(BEASTS[k][0])
		var beast := await _bring_one(_pick(BEASTS[k][1]), GENTLE, 3.0)
		if beast == null:
			continue
		var body := beast.body
		var title := "aside, %.1f kg" % body.motor.mass
		_kill(beast, 1, 3)
		var rest := _tell_dead(
			beast.told["id"], body.motor.position + body.motor.forward().orthogonal() * 2.0
		)
		_turn()
		if not is_instance_valid(body):
			_check("%s: falls in sight" % title, false)
			continue
		await _slides(body, rest, title, null)


## Une fois couchée, la forme solide est celle du pont, à la place même de la carcasse.
func _ends_in_place(body: Creature, rest: Vector2, title: String) -> void:
	var laid := body.lying_frame()
	var solid := _told_of(body)
	var off := maxf(absf(solid.front - laid["front"]), absf(solid.back - laid["back"]))
	off = maxf(off, solid.at.distance_to(rest))
	_check(
		"%s: solid %.1f mm from the place of its carcass" % [title, off * 1000.0],
		body.is_settled() and off < 2.0 * STIR
	)


# --- Un corps que rien ne traverse ---


func _solid() -> void:
	for k in BEASTS.size():
		if not _only.is_empty() and str(k) not in _only:
			continue
		_populate(BEASTS[k][0])
		var beast := await _bring_one(_pick(BEASTS[k][1]), GENTLE, 5.0)
		if beast == null:
			continue
		var body := beast.body
		var title := "%.1f kg dead" % body.motor.mass
		var rest := _kill(beast, 1, 3)
		# Le coup d'abord : sa forme couchée n'est connue qu'ensuite.
		_turn()
		var us := "%s, the player (%.1f kg)" % [title, _hero.motor.mass]
		# D'abord pendant qu'elle tombe.
		await _ram(null, body, rest, true, us + " while it falls")
		await _until_settled(body)
		for i in int(2.5 / FRAME):
			_turn()
		var lain := _bones(body)
		var place := body.motor.position
		for across: bool in [true, false]:
			await _ram(null, body, rest, across, us)
		var other := await _join(_pick(AGAINST[k]), rest)
		if other == null:
			_check("%s: a living one to send: %s" % [title, _absent], false)
		else:
			_spot = rest
			var them := "%s, a beast (%.1f kg)" % [title, other.body.motor.mass]
			for across: bool in [true, false]:
				await _ram(other, body, rest, across, them)
		_target = Vector2.INF
		var stir := _apart(lain, _bones(body)) + place.distance_to(body.motor.position)
		_check("%s: pushed by nobody, %.2f mm" % [title, stir * 1000.0], stir < STIR)


## Lance le joueur (`beast` nul) ou cette bête droit sur la morte, de flanc (`across`) ou de bout,
## et pousse ; puis lui en fait faire le tour.
func _ram(beast: OpenHerds.Beast, dead: Creature, rest: Vector2, across: bool, who: String) -> void:
	var title := "%s, %s" % [who, "on its flank" if across else "on its end"]
	var walker := _hero if beast == null else beast.body
	var frame := OpenHerds.OpenBodies.measure(walker)
	var laid := dead.lying_frame()
	var along := dead.motor.forward()
	var way := along.orthogonal() if across else along
	var half: float = laid["girth"] if across else laid["front"]
	var lay := dead.is_settled()
	var away: float = half + frame.front + (RUN_UP if lay else NEAR_UP)
	_target = Vector2.INF
	if beast == null:
		await _put(_hero, rest + way * away, -way)
	else:
		await _put(_hero, rest - way.orthogonal() * (away + 8.0), way.orthogonal())
		walker.move_to(rest + way * away, atan2(-way.x, -way.y))
		beast.stance.fit(walker)
	var deep := -INF
	var skin := -INF
	var crossed := 0
	var early := false
	for i in int(PRESS / FRAME):
		_send(beast, rest)
		_turn()
		var now := _overlap(walker, frame, dead)
		deep = maxf(deep, now)
		skin = maxf(skin, _into_trunk(walker, frame, dead))
		early = early or (now > -TOUCH and not dead.is_settled())
		crossed = maxi(crossed, _crossing(beast))
		if i % 10 == 0:
			await process_frame
	var thin := minf(frame.girth, laid["girth"])
	var slack := minf(SLACK.x * thin, SLACK.y)
	_check(
		"%s: %.1f cm into it at most, %.1f left by the rule" % [title, deep * 100.0, slack * 100.0],
		deep < slack + THROUGH
	)
	_check(
		"%s: %.1f cm into the trunk shown%s" % [title, skin * 100.0, "" if lay else ", not judged"],
		skin < slack + THROUGH + ROLL or not lay
	)
	_check("%s: reached it" % title, deep > -TOUCH and (lay or early))
	var muzzle := walker.motor.position + walker.motor.forward() * frame.front
	var gap := _from_edge(muzzle, dead)
	_check(
		(
			"%s: muzzle %.1f cm from its edge, %.1f from the trunk shown"
			% [title, gap * 100.0, _from_trunk(muzzle, dead) * 100.0]
		),
		gap < MOUTHFUL
	)
	# Le tour : le coin, puis l'autre côté.
	var side := way.orthogonal()
	var wide := maxf(laid["front"], laid["back"]) if across else float(laid["girth"])
	var clear := wide + frame.girth + frame.reach() + 0.5
	var goals: Array[Vector2] = [
		rest + way * half + side * clear, rest - way * half + side * clear, rest - way * away
	]
	# Passé quand sa ligne est franchie : une bête ne tourne pas assez court pour viser un point.
	var lines: Array[Vector2] = [side, -way, -way]
	var took := 0.0
	deep = -INF
	while took < ROUND and not goals.is_empty():
		_send(beast, goals[0])
		_turn()
		took += FRAME
		deep = maxf(deep, _overlap(walker, frame, dead))
		crossed = maxi(crossed, _crossing(beast))
		if (walker.motor.position - goals[0]).dot(lines[0]) > 0.0:
			goals.pop_front()
			lines.pop_front()
		if roundi(took / FRAME) % 10 == 0:
			await process_frame
	_check(
		"%s: round it in %.1f s, %.1f cm into it" % [title, took, deep * 100.0],
		goals.is_empty() and deep < slack + THROUGH
	)
	_check("%s: never let through" % title, crossed == 0)
	_hero.wish = Vector2.ZERO
	_hero.wish_speed = 0.0


## Vers ce point : le joueur au sprint, la bête à mi-allure.
func _send(beast: OpenHerds.Beast, goal: Vector2) -> void:
	if beast == null:
		_hero.wish = _hero.motor.position.direction_to(goal)
		_hero.wish_speed = _hero.motor.top_speed
		return
	_target = goal
	_orders[beast.told["id"]] = {"posture": WALK, "pace": 0.5, "strikes": false}


## Combien de corps la règle lui fait traverser.
func _crossing(beast: OpenHerds.Beast) -> int:
	return _herds._bodies.crossing if beast == null else beast.crossing
