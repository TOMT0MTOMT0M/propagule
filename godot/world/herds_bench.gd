extends Node3D
## Banc des troupeaux : ce que coûtent les bêtes dans le vrai monde ouvert. Outil de mesure, rien du
## jeu ne l'appelle. Protocole : `docs/studio/perf.md`.
##
##   PERF_SCENE=res://world/herds_bench.tscn bash scripts/perf-bench.sh <nom> --bench=1,2
##
## Le plus de bêtes que la règle éveille (24, de 8 espèces) sur un carré plat et sec près de la
## naissance ; le joueur en fait le tour sur un cercle fixe, la vue tournée vers elles. La règle
## des troupeaux tourne en entier, mais ses intentions sont remplacées (`_command`) : un tiers
## broute, un tiers marche, un tiers trotte, toujours aux mêmes places. Sans cela elles fuiraient
## le joueur, et deux passages ne mesureraient pas la même chose.
##
## Aux lignes `BENCH` de `landscape/bench.gd` s'ajoutent, par profil, une ligne `BENCH herds` (bêtes
## dessinées, pas de la règle) et à la fin un passage à part, `pose`, étapes d'un corps mesurées :
## le chronomètre coûte, ses temps d'image ne se comparent pas aux autres.
## `--cuts` : le trajet sans les bêtes, puis avec les bêtes figées (dessinées, ni règle ni pose).
## `--no-herds` : le même trajet dans un monde sans faune. `--seed=`, `--site=` : un autre lieu.
## `--small` : petite fenêtre, pour vérifier que le banc tourne ; ses temps ne valent rien.

const WORLD := preload("res://world/open_world.tscn")
const OpenWorld := preload("res://world/open_world.gd")
const StageClock := preload("res://locomotion/clock.gd")
const RECORD := "user://banc-troupeaux.sav.monde"
## Le corps du joueur d'essai (`open_world.gd`).
const HERO := 4
const SPECIES := 8
const EACH := 3
const BEASTS := SPECIES * EACH
## Un carré du semis porte un groupe (`SIDE_MM`, `herds/sow.rs`) : huit groupes, huit carrés.
const SQUARE := 128.0
## Où chaque groupe naît, depuis le milieu du carré du banc : dans les carrés voisins, au plus près.
## Le coin sud-est manque : c'est de là que le joueur est le plus loin au départ.
const BIRTHS: Array[Vector2] = [
	Vector2(0, 0),
	Vector2(-68, 0),
	Vector2(68, 0),
	Vector2(0, -68),
	Vector2(0, 68),
	Vector2(-68, -68),
	Vector2(68, -68),
	Vector2(-68, 68),
]
## Carrés regardés de part et d'autre de la naissance pour trouver le plus plat.
const SEEK := 7
## Les bêtes tiennent dans ce rayon, le joueur court sur l'autre (m, m/s), depuis cet angle.
const PADDOCK := 21.0
const RING := 27.0
const PACE := 5.0
const FROM := -PI * 0.75
## La vue, du cap de la course vers le milieu du troupeau.
const INWARD := 0.9
const GOLDEN := 2.39996
## Allures (part de la pointe) et rayon des ronds (m) : broute, marche, trotte.
const GAITS: Array[float] = [0.0, 0.2, 0.45]
const ROUND := 2.5
const GRAZE := 0
const WATCH := 1
const WALK := 2
const HOUR := 0.6
const PATIENCE := 300.0

var world: OpenWorld
var profiles := PackedStringArray(["2"])
## Secondes du trajet, négatives pendant la chauffe ; hors trajet, tout le monde attend.
var clock := 0.0
var going := false
var middle := Vector2.ZERO
## Numéro de bête -> son rang, qui donne sa place et ce qu'elle fait.
var ranks := {}

# Ce que `landscape/bench.gd` lit de la rive, sans effet ici : c'est `Guide` qui mène.
var walker := Still.new()
var ground := Still.new()

var _options := {}


class Still:
	extends Node3D
	var driven := false

	func river_x(_z: float) -> float:
		return 0.0

	func river_half(_z: float) -> float:
		return 0.0

	func place(_x: float, _z: float, _heading: float) -> void:
		pass


## Tient le joueur sur son cercle, à l'heure du banc : le même trajet quelle que soit la cadence.
class Guide:
	extends "res://world/ribbon_pilot.gd"
	var bench: Node3D

	func drive(_delta: float) -> void:
		var body: Node3D = _world.player
		if not bench.going:
			body.wish = Vector2.ZERO
			return
		var out: Vector2 = bench.outward()
		var way := out.orthogonal() * -1.0
		body.motor.position = bench.middle + out * RING
		body.body.shift_to(body.motor.position)
		body.wish = way
		body.wish_speed = minf(PACE, body.motor.top_speed)
		var look := way.slerp(-out, INWARD / (PI * 0.5))
		_world._camera.yaw = atan2(look.x, look.y) + PI


class Measure:
	extends "res://landscape/bench.gd"
	const POSE := "pose"
	var _counting := false
	var _spent := 0
	var _drawn := 0

	func _ready() -> void:
		super()
		if "--small" in OS.get_cmdline_user_args():
			get_window().size = Vector2i(480, 270)
		if not proof.ranks.is_empty():
			_cuts.append([POSE, _time_pose])

	func _time_pose() -> Callable:
		StageClock.timed = true
		return func() -> void: StageClock.timed = false

	func _cases() -> Array:
		var herds: Node3D = proof.world._herds
		return [
			["reference", func() -> Callable: return func() -> void: pass],
			["sans-betes", _without.bind(herds)],
			["betes-figees", _still.bind(herds)],
		]

	func _still(herds: Node3D) -> Callable:
		herds.frozen = true
		return func() -> void: herds.frozen = false

	func _without(herds: Node3D) -> Callable:
		herds.off = true
		proof.show_beasts(false)
		return func() -> void:
			herds.off = false
			proof.show_beasts(true)

	func _next() -> void:
		super()
		_counting = false
		_spent = 0
		_drawn = 0
		proof.restart()

	func _process(delta: float) -> void:
		var herds: Node3D = proof.world._herds
		proof.clock = _clock + delta
		if proof.clock > 0.0:
			if not _counting:
				_counting = true
				herds.worst = 0
				StageClock.sums.clear()
			_spent += herds.spent
			_drawn += proof.drawn()
		super(delta)

	func _report() -> void:
		# En « ultra », presque toute image dépasse le seuil du banc du paysage : ces lignes noieraient les autres.
		_late.clear()
		super()
		var count := _frames.size()
		var cut: String = "" if _index < profiles.size() else _cuts[_cut][0]
		var title: String = "profile %s" % profiles[_index] if cut.is_empty() else cut
		var herds: Node3D = proof.world._herds
		# Coupée, la règle ne tourne pas : `spent` garde sa dernière valeur.
		var ruled: bool = not herds.off and not herds.frozen and not proof.ranks.is_empty()
		print(
			(
				"BENCH herds %s: %d beasts, %.1f drawn, rule step mean %.3f ms, worst %.3f ms, %s"
				% [
					title,
					herds._beasts.size(),
					float(_drawn) / count,
					_spent / 1000.0 / count if ruled else 0.0,
					herds.worst / 1000.0 if ruled else 0.0,
					get_window().size,
				]
			)
		)
		if cut == POSE:
			_tell_pose(count)

	## Le corps du joueur passe par le même chronomètre : la moyenne le compte.
	func _tell_pose(count: int) -> void:
		var bodies: int = StageClock.sums[&"motor"].y
		var total := 0
		var names := StageClock.sums.keys()
		for stage: StringName in names:
			total += StageClock.sums[stage].x
		names.sort_custom(
			func(a: StringName, b: StringName) -> bool:
				return StageClock.sums[a].x > StageClock.sums[b].x
		)
		print(
			(
				"BENCH herds pose: %.1f us per body, %.1f bodies a frame (player included), %.3f ms a frame"
				% [float(total) / bodies, float(bodies) / count, total / 1000.0 / count]
			)
		)
		for stage: StringName in names:
			var each: float = float(StageClock.sums[stage].x) / bodies
			if each >= 0.5:
				print("BENCH herds pose, %s: %.1f us per body" % [stage, each])


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	if not str(_options.get("bench", "")).is_empty():
		profiles = str(_options["bench"]).split(",")
	add_child(walker)
	add_child(ground)
	_new_life()
	world = WORLD.instantiate()
	add_child(world)
	# Sans cela, une fenêtre qui perd la main ouvre la pause.
	world.watched = false
	var tree := get_tree()
	var since := Time.get_ticks_msec()
	while not world.is_open:
		await tree.process_frame
		if not is_inside_tree():
			# Une machine qui ne peut pas dessiner le monde est rendue au menu, et ce banc avec elle.
			print("BENCH herds: FAIL, this machine cannot draw the open world")
			tree.quit(1)
			return
		if Time.get_ticks_msec() - since > PATIENCE * 1000.0:
			_give_up("the world never opened")
			return
	world._life._sim.call("set_untouchable", true)
	world._life._sim.call("force_hour", HOUR)
	var square := _flattest()
	var out := Vector2.from_angle(FROM)
	await world.travel(square + out * RING, _heading_along(out))
	middle = square - Vector2(world.land.ground.anchor) * world.STEP
	var guide := Guide.new(world, "bench")
	guide.bench = self
	guide.ruled = true
	guide.solid = true
	world.add_child(guide)
	world._pilot = guide
	if world._herds._sim != null and not await _gather(square):
		return
	var measure := Measure.new()
	measure.proof = self
	measure.profiles = profiles
	add_child(measure)


func set_quality(index: int) -> void:
	world.land.set_quality(index)


## Du milieu du cercle vers le joueur, à cette heure du trajet.
func outward() -> Vector2:
	return Vector2.from_angle(FROM + clock * PACE / RING)


## Le cap de la course à cet endroit du cercle (0 : vers le sud).
func _heading_along(out: Vector2) -> float:
	return atan2(-out.y, out.x)


func drawn() -> int:
	var count := 0
	for beast: RefCounted in world._herds._beasts.values():
		count += int(beast.body.visible and not beast.body._hidden)
	return count


func show_beasts(on: bool) -> void:
	for beast: RefCounted in world._herds._beasts.values():
		beast.body.visible = on


## Chacun à sa place de départ, à la même heure du même jour.
func restart() -> void:
	seed(1)
	clock = -Measure.WARM
	going = true
	world._life._sim.call("force_hour", HOUR)
	var herds: Node3D = world._herds
	# Ce retour n'est pas un voyage : au-delà de 30 m, toutes les bêtes seraient rendues.
	herds._hero_was = Vector2.INF
	var out := outward()
	world.player.move_to(middle + out * RING, _heading_along(out))
	world._camera.snap()
	world._life.settle()
	for id: int in ranks:
		var beast: RefCounted = herds._beasts[id]
		beast.tuft = Vector3.INF
		beast.eaten = 0
		beast.body.move_to(_slot(ranks[id]), ranks[id] * GOLDEN)
		beast.stance.fit(beast.body)


## Une vie neuve à chaque passage, hors de toute partie de Tom ; le pilote l'empêche de s'écrire.
func _new_life() -> void:
	for end: String in ["", ".bak"]:
		if FileAccess.file_exists(RECORD + end):
			DirAccess.remove_absolute(RECORD + end)
	var body := Marshalls.raw_to_base64(CreatureBody.sample(HERO))
	var life := {
		"age": OpenWorld.AGE,
		"version": OpenWorld.SAVE_VERSION,
		"seed": str(_options.get("seed", "1")),
		"site": str(_options.get("site", OpenWorld.HOME)),
		"lineage": 0,
		"temper": 1,
		"cell": "",
		"born": body,
		"body": body,
		"trame": {},
	}
	OpenWorld.book(RECORD).write(life)
	OpenWorld.launch = {"record": RECORD}


## Le milieu (m du monde) du carré le plus plat, au sec sous tout le trajet et toutes les bêtes.
func _flattest() -> Vector2:
	var home := Vector2(world.place_mm()) / 1000.0
	var first := (home / SQUARE).floor()
	var points: Array[Vector2] = []
	for k in BEASTS:
		points.append(_spiral(k))
	for k in 16:
		points.append(Vector2.from_angle(TAU * k / 16.0) * RING)
	var best := Vector2.INF
	var least := INF
	for j in range(-SEEK, SEEK + 1):
		for i in range(-SEEK, SEEK + 1):
			var at := (first + Vector2(i, j) + Vector2.ONE * 0.5) * SQUARE
			var relief := _relief(at, points)
			if relief < least:
				least = relief
				best = at
	if not best.is_finite():
		push_error("HERDS BENCH: no dry square around the birthplace")
		best = home
	print(
		(
			"HERDS BENCH: square at %s, %.0f m from the birthplace, %.1f m of relief"
			% [best, best.distance_to(home), least]
		)
	)
	return best


## Dénivelé (m) sous ces points ; infini si l'un est dans l'eau.
func _relief(at: Vector2, points: Array[Vector2]) -> float:
	var low := INF
	var high := -INF
	for point in points:
		var mm := Vector2i(((at + point) * 1000.0).round())
		var height: float = world.land.ground.source.call("height_mm", mm.x, mm.y) / 1000.0
		if height < 0.5 or world._life._sim.call("fresh_level", mm) > height:
			return INF
		low = minf(low, height)
		high = maxf(high, height)
	return high - low


func _spiral(rank: int) -> Vector2:
	return Vector2.from_angle(rank * GOLDEN) * PADDOCK * sqrt((rank + 0.5) / BEASTS)


func _slot(rank: int) -> Vector2:
	return middle + _spiral(rank)


## Fait naître les huit groupes et attend que chaque bête soit dessinée. Les peaux poussent une
## espèce à la fois : une à deux minutes.
func _gather(square: Vector2) -> bool:
	var herds: Node3D = world._herds
	herds.witness = _command
	var chosen := _choose(herds._sim)
	for i in chosen.size():
		var at := Vector2i(((square + BIRTHS[i]) * 1000.0).round())
		if not herds._sim.call("summon", chosen[i], at, EACH):
			_give_up("species %d refused" % chosen[i])
			return false
	var since := Time.get_ticks_msec()
	var asked := 0
	while true:
		var gone := Time.get_ticks_msec() - since
		# Les deux droits d'apparaître en vue expirent avant la dernière peau.
		herds.at_once = 60.0
		if gone >= asked:
			asked += 5000
			herds._sim.call("arrive")
		await get_tree().process_frame
		var shown := _shown(chosen)
		if shown == BEASTS and herds._beasts.size() == BEASTS:
			break
		if gone > PATIENCE * 1000.0:
			_give_up("%d beasts of %d after %d s" % [shown, BEASTS, gone / 1000])
			return false
	var seen := {}
	var ids: Array = herds._beasts.keys()
	ids.sort()
	for id: int in ids:
		var species: int = herds._beasts[id].told["species"]
		var before: int = seen.get(species, 0)
		seen[species] = before + 1
		# Trois et huit sont premiers entre eux : chaque espèce broute, marche et trotte.
		ranks[id] = before * SPECIES + chosen.find(species)
	if ranks.values().any(func(rank: int) -> bool: return rank >= BEASTS):
		_give_up("a species came in more than %d" % EACH)
		return false
	print(
		(
			"HERDS BENCH: %d beasts, species %s, in %d s"
			% [ids.size(), chosen, (Time.get_ticks_msec() - since) / 1000]
		)
	)
	return true


## Huit espèces étalées de la plus légère à la plus lourde.
func _choose(sim: RefCounted) -> Array[int]:
	var known: Array[Vector2i] = []
	for species: int in sim.call("species_count"):
		var entry: Dictionary = sim.call("body", species)
		if not entry.is_empty():
			known.append(Vector2i(entry["mass_g"], species))
	known.sort()
	var chosen: Array[int] = []
	for i in mini(SPECIES, known.size()):
		chosen.append(known[int((i + 0.5) * known.size() / SPECIES)].y)
	return chosen


func _shown(chosen: Array[int]) -> int:
	var count := 0
	for beast: RefCounted in world._herds._beasts.values():
		if beast.placed and not beast.downy and not beast.unseen:
			count += int(beast.told["species"] in chosen)
	return count


## À la place de ce que la règle vient de décider ; le regard reste le sien.
func _command(orders: Array[Dictionary]) -> void:
	for order in orders:
		order["strikes"] = false
		order["pace"] = 0.0
		order["posture"] = WATCH
		if not going or not ranks.has(order["id"]):
			continue
		var rank: int = ranks[order["id"]]
		var pace := GAITS[rank % GAITS.size()]
		var top: float = world._herds._beasts[order["id"]].body.motor.top_speed
		order["pace"] = pace
		order["posture"] = WALK if pace > 0.0 else GRAZE
		order["heading"] = wrapf(rank * GOLDEN + clock * pace * top / ROUND, -PI, PI)


func _give_up(why: String) -> void:
	print("BENCH herds: FAIL, %s" % why)
	get_tree().quit(1)
