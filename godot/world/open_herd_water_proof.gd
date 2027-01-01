extends "res://world/open_fallen_wood_stage.gd"
## Preuve que les troupeaux connaissent l'eau des lacs comme celle de la mer, et que n'y est à
## l'abri que qui nage ou a plus de 55 cm d'eau (spec 026, règle 11), sans affichage.
##
##   godot --headless --path godot --script res://world/open_herd_water_proof.gd -- --unseen=all
##     --part=lake (ou `sea`) ; `--cut=lakes` retire les lacs aux troupeaux : au bord d'un lac,
##     « a beast pushed out swims » doit alors échouer, et elle seule ; celle de la mer passe.
##     `--cut=depth` remet l'ancien seuil de 2 cm : « the shallows », « water under 55 cm » et
##     « a foot in the water stops no hunt » échouent, et elles seules.
##
## Vrais : le relief, les lacs et leurs nappes, la faune, la vie (`WildSim`), la règle des
## troupeaux et les corps. La poursuite d'un joueur ordinaire, par les branchements du jeu, est dans
## `open_lake_chase_proof.gd`. Rend `HERD WATER: PASS` ou `HERD WATER: FAIL …`.

const OpenHerds := preload("res://world/open_herds.gd")
const OpenLakes := preload("res://world/open_lakes.gd")
const WaterBanks := preload("res://world/water_banks.gd")

const HUNTING := 2
const HUNT := 6
## Les faunes essayées, tirées chacune pour un joueur de cette taille (pour mille) : la première qui
## a une chasseuse que l'eau arrête.
const FAUNAS := [1000, 800, 1300, 600, 1600]
## Lieux d'où l'on cherche la mer.
const COASTS := ["white_lagoon", "sunken_marsh", "two_water_lake", "meltwater_pool"]
## Le joueur d'essai (pour mille) : assez haut pour avoir pied au-delà de 55 cm ; et le petit,
## qui nage là où le grand a de l'eau au genou.
const TALL := 3000
const SMALL := 800
## Le temps laissé aux nappes pour venir (s).
const PATIENCE := 90.0
## Ce que dure une chasse, au plus, et le temps laissé à la chasseuse pour partir (s).
const WATCHED := 6.0
const STARTS := 25.0
## Ancien seuil (`--cut=depth`) (m).
const WET := 0.02
## La plus grande des places juste au-delà du seuil (`Bank.waist`) : le grand doit y avoir pied (m).
const WAIST := 0.75


class Traces:
	extends Node

	func add_body(_body: Node3D) -> void:
		pass


## Un paysage dont les bois barrent la terre derrière une rive.
class Fenced:
	extends Node3D

	class Fence:
		var understory: Node = null
		var trunks := PackedVector3Array()

		func obstacles(_at: Vector2, _reach: float) -> PackedVector3Array:
			return trunks

	var ground: Node3D
	var woods := Fence.new()
	var _remains: Node3D
	var _land: Node3D

	func _init(land: Node3D) -> void:
		_land = land
		_remains = land._remains
		ground = land.ground

	func depth_at(at: Vector2) -> float:
		return _land.depth_at(at)


var _herds: OpenHerds
var _lakes: OpenLakes
var _hero: Creature
var _country: RefCounted
var _life: RefCounted
var _scene: OpenLife.Scene
## Le dernier état rendu par la vie.
var _state := {}
var _banks: WaterBanks
var _bank: WaterBanks.Bank
## Pour `_trace`.
var _mark := Vector2.ZERO
var _still := 0.0
var _stuck := 0.0
var _deepest := 0.0
## Comme `OpenLife._stood_in`.
var _stood_in := 0.0
## La vie le croit en l'air (`_leaps`).
var _lifted := false


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	var sea := "--part=sea" in OS.get_cmdline_user_args()
	if await _open(sea):
		await _prove()
	else:
		_check("a bank to stand on", false)
	var part := "sea" if sea else "lake"
	var verdict := "PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)
	print("HERD WATER: %s %s" % [part, verdict])
	quit(0 if _bad.is_empty() else 1)


# --- Le décor ---


func _open(sea: bool) -> bool:
	_land = OpenLand.new()
	_banks = WaterBanks.new(_depth, _high)
	var ground := OpenLand.OpenGround.new()
	ground.soil_maps = NoMaps.new()
	_land.ground = ground
	_land._remains = _land._nothing
	_land.river = _land._nothing
	_land.trail = Traces.new()
	root.add_child(ground)
	ground.build(1, Texture2DArray.new(), Texture2DArray.new())
	ground.soil = Litter.new(ground)
	while not ground.source.call("is_ready"):
		await process_frame
	while ground.source.call("lakes").is_empty():
		await process_frame
	_bank = _find_sea() if sea else null
	var near := _find_lake()
	if sea:
		if _bank == null:
			return false
		near = _bank.dry
	ground.anchor = Vector2i((near / STEP).round())
	_home = _local(near)
	ground.budget = 40000
	while not ground.is_whole() or ground.slabs_ready(_home) < 9:
		ground.follow(_home, Vector2.DOWN, 0.0)
		await process_frame
	_lakes = OpenLakes.new(ground, [], Node3D.new())
	# Ni reflet des corps ni clarté des vasques : il leur faut une carte graphique.
	_lakes._whole = false
	_lakes._pale_pools = false
	root.add_child(_lakes)
	if not sea:
		_bank = await _lake_bank()
		if _bank == null:
			return false
	_home = _local(_bank.dry)
	while ground.slabs_ready(_home) < 9:
		ground.follow(_home, Vector2.DOWN, 0.0)
		await process_frame
	var eye := Camera3D.new()
	root.add_child(eye)
	eye.position = Vector3(0.0, 500.0, 0.0)
	eye.make_current()
	if not InputMap.has_action("creature_crouch"):
		InputMap.add_action("creature_crouch")
	_country = ClassDB.instantiate("CountrySim")
	_country.call("open", 1, PackedByteArray(), 1, false)
	_scene = OpenLife.Scene.new(_land, _lakes)
	_life = ClassDB.instantiate("WildSim")
	var place := {"home": Vector2i.ZERO, "walk": 1.5, "cruise": 3.0, "safe_fall": 3.0}
	_life.call("open", ground.source, _country, place, PackedByteArray())
	_hero = await _body(TALL)
	var deeps := [_bank.foot, _bank.knee, _bank.waist, _bank.out, _bank.deep].map(_depth)
	print("  bank at %.0f,%.0f, depths %s" % [_bank.dry.x, _bank.dry.y, deeps])
	return true


func _local(place: Vector2) -> Vector2:
	return place - Vector2(_land.ground.anchor) * STEP


## La hauteur vraie du sol, même loin de ce qui est chargé (m).
func _high(at: Vector2) -> float:
	return (
		_land.ground.source.call("height_mm", roundi(at.x * 1000.0), roundi(at.y * 1000.0)) / 1000.0
	)


## Ce qu'il y a d'eau à cette place du monde, comme le jeu le lit : mer, ou nappe arrivée (m) ;
## négatif ou `-INF` au sec.
func _depth(place: Vector2) -> float:
	var at := _local(place)
	var level: float = _land.water_level(at.y)
	if _lakes != null:
		level = maxf(level, _lakes.level_at(at))
	return level - _high(place)


func _find_sea() -> WaterBanks.Bank:
	for site: String in COASTS:
		var home := Vector2(_land.ground.source.call("home_mm", site) as Vector2i) / 1000.0
		for ring in range(1, 60):
			for k in 24:
				var at := home + Vector2.from_angle(TAU * k / 24.0) * ring * 100.0
				if _depth(at) > 3.0:
					var bank := _banks.by(at)
					if bank != null:
						return bank
	return null


## Le milieu du lac le plus proche de la naissance : d'où l'on charge le sol et demande les nappes.
func _find_lake() -> Vector2:
	var home := Vector2(_land.ground.source.call("home_mm", SITE) as Vector2i) / 1000.0
	var best := Vector2.INF
	for lake: Dictionary in _land.ground.source.call("lakes"):
		var middle := (Vector2(lake.corner) + Vector2(lake.size) * 0.5) * OpenLakes.CELL
		if not best.is_finite() or middle.distance_to(home) < best.distance_to(home):
			best = middle
	return best


## Une rive lue sur les nappes arrivées, le lac le plus proche d'abord ; `null` si aucun n'en a.
func _lake_bank() -> WaterBanks.Bank:
	_lakes.follow(_home)
	var near := _lakes.lakes.filter(func(one: OpenLakes.Lake) -> bool: return one.asked)
	near.sort_custom(
		func(a: OpenLakes.Lake, b: OpenLakes.Lake) -> bool:
			return _lakes._gap(a, _home) < _lakes._gap(b, _home)
	)
	var since := Time.get_ticks_msec()
	for lake: OpenLakes.Lake in near:
		while lake.node == null and Time.get_ticks_msec() - since < PATIENCE * 1000.0:
			_lakes.follow(_home)
			await process_frame
		if lake.node == null:
			_check("the sheet of lake %d came" % lake.number, false)
			return null
		var bank := _banks.in_lake(lake)
		print("  lake %d, %s m: %s" % [lake.number, lake.size, "a bank" if bank else "no bank"])
		if bank != null:
			return bank
	return null


# --- Une image du monde ouvert, dans son ordre (`open_world.gd`, `_process`) ---


func _turn() -> void:
	_wade(_hero)
	_herds.part(FRAME, {}, null)
	_herds.step_aside(FRAME)
	_hero.advance(FRAME)
	_tell_life()
	_herds.follow(FRAME)
	_lakes.follow(_hero.motor.position)
	_land.ground.follow(_hero.motor.position, Vector2.DOWN, 0.0)


## Ce que la vie dit du joueur aux troupeaux, par le chemin du jeu (`OpenLife._senses`,
## `tell_herds`).
## Blessé : une chasseuse à égalité ose aussi le jour.
func _tell_life() -> void:
	var able := _hero.motor
	var aloft: bool = _lifted or able.air == Creature.Motor.Air.FLIGHT
	var deep := _scene.depth_at(able.position)
	_stood_in = OpenLife.water_kept(deep, _stood_in, aloft, able.flying)
	var senses := {
		"player": _herds._to_world(able.position),
		"speed": able.speed,
		"airborne": aloft,
		"depth": _stood_in,
		"swimming": able.swimming,
		"under": able.under,
	}
	_state = _life.call("tick", senses, FRAME)
	_state["wounded"] = true
	if "--cut=depth" in OS.get_cmdline_user_args():
		_state["in_water"] = deep > WET
	OpenLife.tell_herds(_herds._sim, _state)


## L'eau sous le joueur, comme `_wade` d'`open_world.gd`.
func _wade(body: Creature) -> void:
	var at := body.motor.position
	var level := maxf(_land.water_level(at.y), _lakes.level_at(at))
	var bed: float = _land.ground.height(at.x, at.y)
	var deep := maxf(level - bed, 0.0)
	body.body.set_water(0.0 if body.motor.air == Creature.Motor.Air.FLIGHT else deep)
	body.water_level = level if deep > 0.02 else -INF
	body.bed_level = bed


func _stand(place: Vector2) -> void:
	var at := _local(place)
	while _land.ground.slabs_ready(at) < 9:
		_land.ground.follow(at, Vector2.DOWN, 0.0)
		await process_frame
	_hero.move_to(at, atan2(_bank.inland.x, _bank.inland.y))
	_hero.body.walk_on(_land.ground.source, _land.ground.anchor)
	_hero.wish = Vector2.ZERO
	_hero.wish_speed = 0.0


func _play(seconds: float) -> void:
	for i in int(seconds / FRAME):
		_turn()
		if i % 6 == 0:
			await process_frame


# --- La preuve ---


func _prove() -> void:
	var species := _hunter()
	if species < 0:
		_check("a hunter that water stops", false)
		return
	var draft := _hero.motor.draft
	_check("the tall one floats in %.2f m only" % draft, draft > WAIST)
	await _is_told_at("dry land", _bank.dry, false, false)
	await _is_told_at("the shallows", _bank.foot, false, false)
	await _is_told_at("water under 55 cm", _bank.knee, false, false)
	await _is_told_at("water over 55 cm", _bank.waist, true, false)
	await _leaps()
	await _is_told_at("the open water", _bank.out, true, true)
	var chase := await _hunted(species, _bank.out)
	_check("a hunter starts", chase.began)
	_check("it gives up on who is in the water, %s" % [chase], chase.began and not chase.after)
	# Le cas propre au seuil : debout, dans un peu plus de 55 cm.
	chase = await _hunted(species, _bank.waist)
	var stands: bool = chase.began and not chase.swam and chase.least > 0.55
	_check("and on who stands in over 55 cm, %s" % [chase], stands and not chase.after)
	await _swims()
	chase = await _hunted(species, _bank.foot)
	_check("a foot in the water stops no hunt, %s" % [chase], chase.began and chase.after)
	await _prowls(species)
	# Le petit, à la même place que le grand sous les 55 cm : il y nage, il est donc à l'abri.
	_herds.clear()
	_hero = await _body(SMALL)
	await _is_told_at("a small one at the same place", _bank.knee, true, true)
	if "--part=sea" not in OS.get_cmdline_user_args():
		await _appears_dry()


## Posé là, le joueur nage ou non, et la règle le sait ou non dans l'eau.
func _is_told_at(what: String, place: Vector2, told: bool, swims: bool) -> void:
	await _stand(place)
	await _play(0.5)
	var motor := _hero.motor
	var words := (
		"%s: %.2f m deep, %s, hip %.2f m, told in the water: %s"
		% [
			what,
			_scene.depth_at(motor.position),
			"swimming" if motor.swimming else "on its feet",
			_hero.plan.hip_height,
			_is_told()
		]
	)
	_check(words, _is_told() == told and motor.swimming == swims)


## Un bond sur place, dans l'eau où il est à l'abri, garde son refuge ; un vol, non. Ce corps-ci
## ne peut pas sauter là (`motor.jump` refuse) : la scène dit seulement à la vie qu'il est en l'air.
func _leaps() -> void:
	await _stand(_bank.waist)
	await _play(0.5)
	_lifted = true
	var aloft := 0
	var told := 0
	for i in int(0.5 / FRAME):
		_turn()
		aloft += 1
		told += int(_is_told())
	_lifted = false
	var words := "told aloft from there, it stays out of reach, %d frames of %d" % [told, aloft]
	_check(words, told == aloft)
	var flown := OpenLife.water_kept(2.0, 2.0, true, true)
	var over := OpenLife.water_kept(2.0, 0.0, true, false)
	_check("water flown or leapt over is none", flown == 0.0 and over == 0.0)


## Attendue au bord d'un lac, la terre barrée d'arbres, une bête n'apparaît pas dans l'eau. Les
## lacs inconnus de `clear_place`, comme avant, elle y serait : la scène éprouve donc bien cela.
func _appears_dry() -> void:
	await _stand(_bank.dry)
	var edge := _bank.foot
	while _depth(edge) > -0.02:
		edge += _bank.inland * 0.05
	var land := Fenced.new(_land)
	for y in range(-5, 6):
		for x in range(-5, 6):
			var at := edge + Vector2(x, y) * 1.2
			if _depth(at) < 0.0:
				var foot := _local(at)
				land.woods.trunks.append(Vector3(foot.x, foot.y, 0.8))
	var trunks := OpenTrunks.new(land)
	var facing := atan2(_bank.inland.x, _bank.inland.y)
	var deeps := []
	for known: Node3D in [null, _lakes]:
		trunks.lakes = known
		var spot := trunks.clear_place(_hero, _local(edge), facing)
		var none := not spot.is_finite()
		deeps.append(-INF if none else _depth(spot + Vector2(_land.ground.anchor) * STEP))
	var words := "no beast appears in a lake, %.2f m deep with the lakes unknown, %.2f m known"
	_check(words % deeps, deeps[0] > 0.0 and deeps[1] <= 0.0)
	trunks._bearer.free()
	trunks.free()
	land.free()


## Ce que la règle sait du joueur.
func _is_told() -> bool:
	return _state.get("in_water", false)


## Une chasseuse d'écart 0 ou 1, la plus légère de la première faune qui en a une ; -1 sinon.
func _hunter() -> int:
	for size: int in FAUNAS:
		_populate(size)
		var best := Vector3i(-1, 1 << 30, 0)
		for k: int in _herds._sim.call("species_count"):
			var entry: Dictionary = _herds._sim.call("body", k)
			if entry.is_empty() or int(entry["temperament"]) != HUNTING:
				continue
			if int(entry["gap"]) in [0, 1] and int(entry["mass_g"]) < best.y:
				best = Vector3i(k, entry["mass_g"], entry["gap"])
		if best.x >= 0:
			print(
				(
					"  species %d hunts, %.1f kg, gap %d, hero %d"
					% [best.x, best.y / 1000.0, best.z, size]
				)
			)
			return best.x
	return -1


func _populate(size: int) -> void:
	if _herds != null:
		_herds.free()
	_herds = OpenHerds.new()
	root.add_child(_herds)
	if "--cut=lakes" not in OS.get_cmdline_user_args():
		_herds.lakes = _lakes
	var recipe := CreatureBody.resized(CreatureBody.sample(HERO), size)
	_herds.open(_land, _hero, _country, 1, SITE, recipe)


## Le joueur attend au sec ; dès qu'une chasseuse part, il est à `refuge`. `began` : elle est
## partie ; `after` : elle chasse encore une seconde plus tard ou ensuite ; `least` : le moins d'eau
## qu'il ait eu sous lui.
func _hunted(species: int, refuge: Vector2) -> Dictionary:
	var out := {"began": false, "after": false, "wet": false, "away": 0.0}
	out.merge({"swam": false, "least": INF, "there": false})
	_herds.clear()
	await _stand(_bank.dry)
	_turn()
	_herds._sim.call("summon", species, _herds._to_world(_home + _bank.inland * 18.0), 1)
	_herds.at_once = 60.0
	var since := Time.get_ticks_msec()
	var waited := 0.0
	var beast: OpenHerds.Beast = null
	while waited < STARTS and Time.get_ticks_msec() - since < 60000:
		_turn()
		await process_frame
		beast = _first(species)
		if beast == null:
			continue
		waited += FRAME
		if beast.told.get("posture", 0) == HUNT:
			break
	if beast == null or beast.told.get("posture", 0) != HUNT:
		return out
	out.began = true
	out.away = beast.body.motor.position.distance_to(_hero.motor.position)
	await _stand(refuge)
	for i in int(WATCHED / FRAME):
		_turn()
		if i % 6 == 0:
			await process_frame
		out.wet = out.wet or _is_told()
		out.swam = out.swam or _hero.motor.swimming
		out.least = minf(out.least, _scene.depth_at(_hero.motor.position))
		if beast != null and is_instance_valid(beast.body):
			_trace(beast.body)
		beast = _first(species)
		if beast != null and i * FRAME > 1.0 and beast.told.get("posture", 0) == HUNT:
			out.after = true
	out.there = beast != null
	return out


## Le joueur a de l'eau au genou : trop pour la patte d'une petite chasseuse, pas assez pour un
## refuge. Elle le guette ou longe la rive, sans courir sur place ni entrer plus loin que sa patte.
func _prowls(species: int) -> void:
	_still = 0.0
	_stuck = 0.0
	_deepest = 0.0
	var chase := await _hunted(species, _bank.knee)
	var beast := _first(species)
	var leg := INF
	if beast != null:
		leg = beast.body.plan.hip_height
		var away := beast.body.motor.position.distance_to(_hero.motor.position)
		print(
			(
				"  after %.0f s: posture %d, %.1f m away"
				% [WATCHED, beast.told.get("posture", 0), away]
			)
		)
	var words := (
		"%.2f m deep for a hip of %.2f, %.1f s running on the spot" % [_deepest, leg, _stuck]
	)
	var stays: bool = chase.began and chase.there and _stuck < 3.0
	_check("a hunter at the edge: %s, %s" % [words, chase], stays and _deepest <= leg)


## Ce que fait la chasseuse à cette image : l'eau où elle entre, et le temps qu'elle court sans
## avancer.
func _trace(body: Creature) -> void:
	var at := body.motor.position
	_deepest = maxf(_deepest, _scene.depth_at(at))
	if body.wish_speed < 0.1 or at.distance_to(_mark) > 0.3:
		_mark = at
		_still = 0.0
	_still += FRAME
	_stuck = maxf(_stuck, _still)


func _first(species: int) -> OpenHerds.Beast:
	for beast: OpenHerds.Beast in _herds._beasts.values():
		if beast.placed and not beast.unseen and beast.told.get("species", -1) == species:
			return beast
	return null


## Une bête poussée au large nage ; sans les lacs, elle marchait sur le fond.
func _swims() -> void:
	var found := _herds._beasts.values().filter(
		func(one: OpenHerds.Beast) -> bool: return one.placed and not one.unseen
	)
	if found.is_empty():
		_check("a beast to push out", false)
		return
	var body: Creature = found[0].body
	await _stand(_bank.dry)
	body.move_to(_local(_bank.deep), body.motor.heading)
	# `move_to` rend un corps neuf : le jeu lui redonne aussitôt sa posture (`OpenHerds._drive`).
	found[0].stance.fit(body)
	var swam := 0
	var least := INF
	for i in int(2.0 / FRAME):
		_turn()
		if i % 6 == 0:
			await process_frame
		if i * FRAME > 1.0:
			var at := body.motor.position
			swam += int(body.motor.swimming)
			least = minf(least, body.motor.height - _land.ground.height(at.x, at.y))
	_check("a beast pushed out swims, %.2f m over the bed" % least, swam > 30 and least > 0.3)
	var back := 0.0
	while back < 90.0 and body.motor.swimming:
		_turn()
		back += FRAME
		if int(back / FRAME) % 6 == 0:
			await process_frame
	# Lacs coupés, elle n'a jamais nagé : la ligne d'au-dessus l'a dit.
	if swam > 30:
		_check("it swims back to land, in %.1f s" % back, not body.motor.swimming)
