extends SceneTree
## Les troupeaux du semis et les troncs debout, vus en jeu (spec 048, preuve 10, et avant/après du
## lot 2). En fenêtre, 1920 × 1080, trois minutes au plus :
##
##   godot --path godot --windowed --resolution 1920x1080 --fixed-fps 60
##     --script res://tools/film/troupeaux_bois.gd -- --fresh --no-music --off=dof --seed=1
##     --at=44586,20803 --weather=sec --quality=3 --scene=marche --espece=31
##     --sortie=<dossier> [--bois=non]
##
## `--scene=marche` : rien n'est commandé aux bêtes. Le joueur, caché, marche puis court vers le
## groupe ; à chaque image, on relève les bêtes dont le milieu est dans un tronc, à part selon
## qu'elles sont à portée de la règle ou plus loin. Rend `S31: PASS`, `S31: FAIL` (une traversée à
## portée) ou `S31: PAS PROUVE` (elles ne sont pas passées par là).
## `--scene=heurte` : une bête menée au pas droit sur un arbre, avec la règle puis sans elle, deux
## films de 8 s. Rend `HEURTE: PASS` ou `HEURTE: FAIL`.
## `--bois=non` : les bêtes ne reçoivent pas les bois, comme avant la règle.
##
## Ce que le lot 2 en attend (spec 048) : « plus loin » compte les traversées hors de portée ; c'est
## l'avant, et l'après doit rendre zéro. Le même trajet reste à jouer à 15, 30 et 45 m du joueur :
## aucune option ne le fait encore. Un trajet varie d'un passage à l'autre : deux au moins, et un
## passage sans tronc croisé ne prouve rien.

const Take := preload("res://tools/film/prise.gd")
const NAMES := ["broute", "guette", "marche", "fuit", "menace", "charge", "chasse"]
## Où des S31 ont traversé un tronc avant la règle (est, sud), et sa portée autour du joueur (m).
const PLACES: Array[Vector2] = [Vector2(44582, 20808), Vector2(44582, 20801)]
const HELD_WITHIN := 24.0
## Un tronc est croisé quand le milieu d'une bête en marche en passe à moins de ceci (m).
const BRUSHED := 1.5
## Où se tient le joueur caché avant de venir : hors de ce que les bêtes remarquent (45 m).
const ASIDE := 62.0
## Le temps où l'on suit le groupe, une fois parti (s).
const FOLLOWED := 7.0
const CLIP := 8.0


## Les outils communs, et ce que le jeu fait en plus à chaque image (`open_world.gd`, `_process`) :
## les corps qui ne se traversent pas, et les bois sous le joueur.
class Kit:
	extends "res://tools/film/faune_outils.gd"
	var watcher := Callable()

	func _lead_hero(delta: float) -> void:
		var player: Node3D = world.player
		player.wish = hero_way
		player.wish_speed = minf(hero_pace, player.motor.top_speed)
		world._herds.part(delta, world._life.now, world._trunks)
		if world._trunks != null:
			world._trunks.follow(player, delta)
		world._herds.step_aside(delta)
		player.advance(delta)
		if world._trunks != null:
			world._trunks.rest()

	func beat(delta := DELTA) -> void:
		await super(delta)
		if watcher.is_valid():
			watcher.call()


var kit: Kit
var _out := ""
var _tick := 0
## Le groupe vers qui va le joueur caché, image par image ; -1 : aucun.
var _chase := -1
## Troncs croisés ; puis, à portée de la règle et plus loin : relevés le milieu dans un tronc, écart
## le plus serré et où. Passage le plus près des deux lieux.
var _brushed := {}
var _inside: Array[int] = [0, 0]
var _least: Array[float] = [INF, INF]
var _least_words: Array[String] = ["", ""]
var _place_gap: Array[float] = [INF, INF]
## La bête que l'on mène (`heurte`), vers où et à quelle allure.
var _led := -1
var _goal := Vector2.ZERO
var _pace := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var rules := {
		"scene": ["choix", "marche", "heurte"],
		"espece": ["entier", 0, 999],
		"sortie": ["texte"],
		"bois": ["choix", "oui", "non"],
		"hour": Take.HOUR,
		"weather": ["choix", "sec", "pluie", "neige", "crue"],
	}
	kit = Kit.new(self, rules.merged(Take.SCENERY).merged(Take.PLACE))
	if kit.take.failed:
		return
	for key: String in ["scene", "espece", "sortie", "at"]:
		if not kit.options.has(key):
			kit.fail("il manque --%s=" % key)
			return
	_out = kit.options["sortie"]
	kit.hour = kit.number("hour", 0.4)
	if not await kit.open():
		return
	if kit.options.get("bois", "oui") == "non":
		kit.world._herds.trunks = null
	var species := int(kit.options["espece"])
	var place := str(kit.options["at"]).split_floats(",")
	var group := await _go(species, Vector2(place[0], place[1]))
	if group < 0:
		kit.fail("aucun groupe de l'espèce %d posé" % species)
		return
	print("GROUPE: ", kit.describe(group))
	if kit.options["scene"] == "marche":
		kit.watcher = _watch
		await _march(group)
		_tell()
	else:
		await _meet_trunk(group)
	quit()


## Le joueur caché arrive d'un bond près de ce lieu, comme après un voyage : les groupes proches
## s'éveillent. Rend le groupe de l'espèce, posé et vêtu, ou -1.
func _go(species: int, place: Vector2) -> int:
	var spot: Vector2 = place - Vector2(kit.world.land.ground.anchor) * kit.world.STEP
	kit.lens = func(_delta: float) -> void:
		var up := kit.height(spot)
		kit.aim(Vector3(spot.x, up + 12.0, spot.y + 20.0), Vector3(spot.x, up, spot.y), 50.0)
	# Le sol d'abord : la hauteur d'un morceau absent ne se lit pas.
	await kit.settle(4, 900)
	var way := Vector2.DOWN
	for k in 12:
		way = Vector2.from_angle(TAU * k / 12.0)
		if not kit.is_wet(spot + way * ASIDE):
			break
	kit.world.player.move_to(spot + way * ASIDE, atan2(-way.x, -way.y))
	root.disable_3d = true
	var wanted := {"espece": species, "portee": 170.0, "sons": false, "calme": 20}
	var group := await kit.gather(wanted, 2400)
	root.disable_3d = false
	return group


# --- Le cas vu en jeu ---


## Le groupe s'écarte au pas quand le joueur marche vers lui, puis fuit quand il court.
func _march(group: int) -> void:
	# Le sol et les arbres se posent autour de la caméra : elle suit le groupe.
	kit.lens = func(_delta: float) -> void:
		var herd: Dictionary = kit.state(group)
		if herd["count"] == 0:
			return
		var at: Vector2 = herd["at"]
		var up := kit.height(at)
		kit.aim(Vector3(at.x, up + 6.0, at.y + 14.0), Vector3(at.x, up + 1.0, at.y), 50.0)
	kit.show_picture(true)
	for runs: bool in [false, true]:
		var now: Dictionary = kit.state(group)
		if now["count"] == 0:
			print("PAS VU: le groupe s'est endormi")
			return
		if not runs:
			var side := _barest_side(now["at"])
			await kit.send_hero(now["at"] + side * (now["wide"] + 26.0), now["at"], 24.0)
		kit.hero_pace = 100.0 if runs else kit.world.player.motor.walk_speed
		_chase = group
		var going := 0
		for i in 900:
			await kit.beat()
			now = kit.state(group)
			if now["count"] == 0:
				break
			var count: int = now["flee"] if runs else now["walk"]
			var goes: bool = count * 2 >= now["count"] and now["flow"].length() > 0.25
			going = going + 1 if goes else 0
			if going >= 25:
				break
		if going < 25:
			print("PAS VU: le groupe ne part pas (%s)" % now)
			continue
		for i in int(FOLLOWED / kit.DELTA):
			await kit.beat()


## Le côté d'où vient le joueur : elles partent vers le terrain le plus nu, à l'opposé.
func _barest_side(at: Vector2) -> Vector2:
	var was: Vector2 = (kit.world.player.motor.position - at).normalized()
	var trees := kit.trunks(at, 90.0)
	var least := INF
	var side := was
	for k in 16:
		var way := Vector2.from_angle(TAU * k / 16.0)
		var thick := 3.0 * (1.0 + way.dot(was))
		for tree in trees:
			var off := Vector2(tree.x, tree.y) - at
			var along := off.dot(way)
			thick += float(along > 0.0 and absf(off.cross(way)) < 10.0 + 0.25 * along)
		for far: float in [30.0, 60.0]:
			thick += 30.0 if kit.is_wet(at + way * far) else 0.0
		if thick < least:
			least = thick
			side = -way
	return side


func _watch() -> void:
	_tick += 1
	var hero: Vector2 = kit.world.player.motor.position
	if _chase >= 0:
		var herd: Dictionary = kit.state(_chase)
		if herd["count"] > 0:
			kit.hero_way = hero.direction_to(herd["at"])
	var shift: Vector2 = Vector2(kit.world.land.ground.anchor) * kit.world.STEP
	for beast: Variant in kit.world._herds._beasts.values():
		if not beast.placed or beast.unseen or beast.told.is_empty():
			continue
		var at: Vector2 = beast.body.motor.position
		for k in PLACES.size():
			_place_gap[k] = minf(_place_gap[k], (at + shift).distance_to(PLACES[k]))
		var far := int(at.distance_to(hero) > HELD_WITHIN)
		for trunk: Vector3 in kit.trunks(at, BRUSHED + 1.0):
			var foot := Vector2(trunk.x, trunk.y)
			var gap := at.distance_to(foot) - trunk.z
			if gap < BRUSHED and far == 0 and beast.body.motor.speed > 0.1:
				_brushed[Vector2i(((foot + shift) * 10.0).round())] = true
			if gap < _least[far]:
				_least[far] = gap
				_least_words[far] = _say(beast, at.distance_to(hero))
			if gap >= 0.0:
				continue
			_inside[far] += 1
			if far == 0:
				# La règle se tait au-delà d'`AROUND` de la dernière lecture des bois.
				var woods: Variant = kit.world._trunks
				var away: float = at.distance_to(woods._seen_at)
				var mute := "muette" if away > woods.AROUND else "active"
				var told := "TRONCS: dedans de %.2f m, image %d, %s, %.1f m de la lecture, règle %s"
				print(told % [-gap, _tick, _say(beast, at.distance_to(hero)), away, mute])


func _say(beast: Variant, away: float) -> String:
	var motor: Variant = beast.body.motor
	return (
		"S%02d %d à %s, %s, %.1f m/s, joueur à %.1f m"
		% [
			beast.told["species"],
			beast.told["id"],
			kit.place_of(motor.position),
			NAMES[beast.told["posture"]],
			motor.speed,
			away
		]
	)


func _tell() -> void:
	for far in 2:
		print(
			(
				"TRONCS: %s, %d relevés le milieu dans un tronc, écart le plus serré %.2f m (%s)"
				% [
					["à portée de la règle", "plus loin"][far],
					_inside[far],
					_least[far],
					_least_words[far]
				]
			)
		)
	print(
		(
			"TRONCS: %d troncs croisés à moins de %.1f m ; des deux lieux : %.1f et %.1f m"
			% [_brushed.size(), BRUSHED, _place_gap[0], _place_gap[1]]
		)
	)
	var verdict := "PASS"
	if _inside[0] > 0:
		verdict = "FAIL"
	elif _brushed.size() < 3 or minf(_place_gap[0], _place_gap[1]) > 3.0:
		verdict = "PAS PROUVE (elles ne sont pas passées par là)"
	print("S31: %s, %d traversées à portée, %d plus loin" % [verdict, _inside[0], _inside[1]])


# --- La même bête, menée au pas droit sur le même arbre, avec la règle puis sans elle ---


## Les ordres de la prise : une seule marche, droit vers `_goal` ; les autres attendent.
func _lead(orders: Array[Dictionary]) -> void:
	for order in orders:
		var mine: Variant = kit.world._herds._beasts.get(order["id"])
		if order["id"] != _led or mine == null:
			order.merge({"pace": 0.0, "posture": 1, "strikes": false}, true)
			continue
		var to: Vector2 = _goal - mine.body.motor.position
		var told := {"heading": atan2(to.x, to.y), "pace": _pace, "posture": 2, "strikes": false}
		order.merge(told, true)


func _meet_trunk(group: int) -> void:
	var herds: Node3D = kit.world._herds
	var star: Variant = kit.members(group)[0]
	_led = star.told["id"]
	herds.witness = _lead
	var tree := _lonely_tree(star.body.motor.position)
	if tree.is_empty():
		kit.fail("aucun arbre pour la scène")
		return
	var at: Vector2 = tree["at"]
	var way: Vector2 = tree["way"]
	var aside := way.orthogonal()
	print("HEURTE: arbre à %s, %.2f m de rayon" % [kit.place_of(at), tree["radius"]])
	await kit.send_hero(at - aside * 12.0, at, 8.0)
	var gaps: Array[float] = []
	for with_rule: bool in [true, false]:
		herds.trunks = kit.world._trunks if with_rule else null
		_pace = 0.0
		if not is_instance_valid(star.body):
			print("HEURTE: FAIL, la bête s'est endormie")
			return
		var body: Variant = star.body
		body.move_to(at - way * 6.0, atan2(way.x, way.y))
		body.body.walk_on(kit.world.land.ground.source, kit.world.land.ground.anchor)
		star.stance.fit(body)
		_goal = at + way * 40.0
		var eye := at + aside * 10.0 - way * 1.5
		kit.lens = func(_delta: float) -> void:
			var to := at - way * 1.5
			var from := Vector3(eye.x, kit.height(eye) + 1.7, eye.y)
			kit.aim(from, Vector3(to.x, kit.height(to) + 1.3, to.y), 50.0)
		await kit.settle(90)
		_pace = 0.25
		kit.show_picture(true)
		var least := await _clip("heurte-%s" % ("apres" if with_rule else "avant"), body, tree)
		gaps.append(least)
		var title := "avec la règle" if with_rule else "sans la règle"
		print("HEURTE: %s, milieu du corps à %.2f m du bois (négatif : dedans)" % [title, least])
	herds.trunks = kit.world._trunks
	herds.witness = Callable()
	print("HEURTE: %s" % ("PASS" if gaps[0] > 0.0 and gaps[1] < 0.0 else "FAIL"))


## Un arbre à moins de 60 m, au chemin dégagé et plat sur 8 m de part et d'autre.
func _lonely_tree(here: Vector2) -> Dictionary:
	var trees := kit.trunks(here, 85.0)
	var best := {}
	var least := INF
	for tree in trees:
		var at := Vector2(tree.x, tree.y)
		if tree.z < 0.28 or at.distance_to(here) > 60.0 or kit.is_wet(at):
			continue
		for k in 16:
			var way := Vector2.from_angle(TAU * k / 16.0)
			var note := 0.0
			for other in trees:
				var foot := Vector2(other.x, other.y)
				if foot.distance_to(at) < 0.3:
					continue
				var near := Geometry2D.get_closest_point_to_segment(
					foot, at - way * 8.0, at + way * 8.0
				)
				note += float(near.distance_to(foot) < other.z + 1.3)
				# Et rien devant la caméra.
				var eye := at + way.orthogonal() * 10.0
				near = Geometry2D.get_closest_point_to_segment(foot, eye, at)
				note += float(near.distance_to(foot) < other.z + 0.7)
			for s: float in [-6.0, 6.0]:
				note += 0.7 * absf(kit.height(at + way * s) - kit.height(at))
				note += 5.0 if kit.is_wet(at + way * s) else 0.0
			if note < least:
				least = note
				best = {"at": at, "way": way, "radius": tree.z}
	return best


## Filme à 30 images par seconde ; rend l'écart le plus serré du milieu du corps au bois (m).
func _clip(title: String, body: Variant, tree: Dictionary) -> float:
	var stamp := Time.get_time_string_from_system().replace(":", "")
	var folder := "%s/%s-%s" % [_out, title, stamp]
	DirAccess.make_dir_recursive_absolute(folder)
	var least := INF
	for i in int(CLIP * 30.0):
		for step in 2:
			await kit.beat()
			if not is_instance_valid(body):
				return least
			var at: Vector2 = body.motor.position
			least = minf(least, at.distance_to(tree["at"]) - tree["radius"])
		await RenderingServer.frame_post_draw
		var path := "%s/%03d.jpg" % [folder, i]
		if root.get_texture().get_image().save_jpg(path, 0.9) != OK:
			kit.fail("image non écrite : " + path)
			return least
	print("FILM: ", folder)
	return least
