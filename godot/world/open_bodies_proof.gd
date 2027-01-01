# gdlint: disable=max-file-lines
extends SceneTree
## Preuve que les corps ne se traversent pas (`docs/systemes/collisions-des-corps.md`).
##
##   godot --headless --path godot --script res://world/open_bodies_proof.gd -- --bodies=bench
##     (`--only=alone|heavy|light|heap|throng|cornered|rest|nudge|slide` : une seule scène ;
##     `--all` : la peau de chaque espèce, quatre minutes de plus)
##   godot --path godot --script res://world/open_bodies_proof.gd -- --bodies=world --out=<dossier>
##
## `bench`, sans fenêtre : de vrais corps sur un sol plat, menés par la vraie règle, et la mesure de
## toutes les espèces d'une faune. `world` : le monde ouvert, de vraies touches, quatre images ; les
## bêtes y sont posées à la demande et tenues par le pilote, sauf la dernière, qui attaque seule.
## `--only=heavy|light|cross|charge|slope` : une seule scène par fenêtre .
## `--hill=1` à `3` : un autre versant, si un buisson cache le premier.
## Rend `BODIES: PASS` ; un contrôle qui n'a pas pu se faire est un échec.

const WORLD := "res://world/open_world.tscn"
const RECORD := "user://essai-corps.sav.monde"
const SITE := "meltwater_pool"
## Le corps du joueur d'essai (`open_world.gd`).
const HERO := 4
const FRAME := 1.0 / 60.0
const STEP := 1536.0
## Recouvrement admis au-delà de la marge, le temps d'une image (m).
const THROUGH := 0.06
## Plus loin que cela, deux corps ne se touchent pas (m) ; comme `TOUCH` de la règle.
const APART := -0.02
## Images de contact contre le troupeau croisé avant de passer : frôler ne prouve rien.
const PRESSED := 20
const PATIENCE := 200.0
## Recouvrement que la règle laisse : part de la plus petite demi-largeur, et plafond (m) ; et de
## combien un contact entre le joueur et une bête peut dépasser leurs demi-longueurs (`bodies.rs`).
const SLACK := Vector2(0.1, 0.05)
const BLOW := 0.25
## De combien le flanc dessiné peut dépasser la demi-largeur, et elle le dépasser (m).
const SNUG := Vector2(0.04, 0.07)
## Temps sans issue avant de passer à travers, moins deux images lentes (s).
const PINNED := 0.7 - 2.0 / 25.0
## Tempéraments qui attaquent.
const FIERCE: Array[int] = [1, 2]
const THREATEN := 4
## Versant voulu (degrés) sous les deux corps, et à côté d'eux ; où le chercher sur la carte (m).
const HILL := Vector2(25.5, 32.0)
const BANKS := Vector2(20.0, 34.0)
const SEEK_STEP := 16.0
const SEEK_RINGS := 60

var _options := {}
var _out := ""
var _bad: Array[String] = []
## Chargés à l'exécution : un `--script` se compile avant les classes du projet.
var _creature: GDScript
var _open_bodies: GDScript
var _looks: GDScript
var _held := {}
## Le monde : ordres du pilote par numéro de bête, et ce qu'on relève.
var _orders := {}
## Corps -> sa forme (`open_bodies.gd`) et sa demi-longueur.
var _known := {}
## Les bêtes de la scène, numéro -> fiche : seules elles et le joueur sont mesurés.
var _actors := {}
var _deepest := -1.0
var _crossed := -1.0
## Images où le joueur et une bête de la scène se touchent ; corps traversés à la fois, par le
## joueur, et par les bêtes entre elles ; une bête de la scène a disparu.
var _met := 0
var _passed := 0
## Secondes de contact d'affilée entre le joueur et une bête, et où elles en étaient quand il a
## commencé à en traverser une ; -1 : jamais.
var _touching := 0.0
var _before := -1.0
var _among := 0
var _lost := false
## Coups portés, par numéro de bête.
var _blows := {}
## Le banc.
var _stage: Flat
var _sim: RefCounted
var _hero: Node3D
var _rule: RefCounted
var _home := Vector2.ZERO


## Ce qu'`open_bodies.gd` lit du paysage.
class FlatGround:
	var anchor := Vector2i.ZERO
	## Le vrai sol du monde, pour la scène de la glissade ; nul : plat.
	var source: Object

	func height(x: float, z: float) -> float:
		if source == null:
			return 0.0
		var at := Vector2i((Vector2(x, z) * 1000.0).round()) + anchor * int(STEP) * 1000
		return source.call("height_mm", at.x, at.y) / 1000.0


class Decor:
	var obstacles: RefCounted


## Une règle qui retient ce qu'on lui dit, et qui voudrait pousser le joueur.
class Ear:
	var places := PackedInt32Array()

	func part(
		_delta: float, told: PackedInt32Array, _shapes: PackedFloat32Array
	) -> PackedFloat32Array:
		places = told.duplicate()
		return PackedFloat32Array([1.0, 1.0, 0.0, 1.0, 0.0, 0.5, 0.0, -1.0])


class Flat:
	extends Node3D
	var ground := FlatGround.new()
	var _remains := Decor.new()


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_run.call_deferred()


func _run() -> void:
	_creature = load("res://locomotion/creature.gd")
	_open_bodies = load("res://world/open_bodies.gd")
	_looks = load("res://creature/scripts/skin_presets.gd")
	match str(_options.get("bodies", "")):
		"bench":
			await _bench()
		"world":
			_out = _options.get("out", "")
			if _able_to("the world", not _out.is_empty(), "no --out=<folder>"):
				DirAccess.make_dir_recursive_absolute(_out)
				await _world()
		_:
			_check("unknown mode, nothing was tried", false)
	print("BODIES: %s" % ("PASS" if _bad.is_empty() else "FAIL " + ", ".join(_bad)))
	quit()


# --- Au banc : de vrais corps, un sol plat, aucun écran ---


func _bench() -> void:
	_creature.skip_unseen = false
	_stage = Flat.new()
	_stage._remains.obstacles = load("res://landscape/obstacles.gd").new()
	root.add_child(_stage)
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = WorldBoundaryShape3D.new()
	var slab := StaticBody3D.new()
	slab.add_child(floor_shape)
	_stage.add_child(slab)
	await physics_frame
	await physics_frame
	var world_seed := int(_options.get("seed", "1"))
	var ground: Object = ClassDB.instantiate("WorldGround")
	ground.call("configure", world_seed)
	while not ground.call("is_ready"):
		await process_frame
	var country: Object = ClassDB.instantiate("CountrySim")
	country.call("open", world_seed, PackedByteArray(), 1, false)
	_sim = ClassDB.instantiate("HerdSim")
	var recipe := CreatureBody.sample(HERO)
	if not _able_to(
		"a fauna",
		_sim.call("open", ground, country, SITE, recipe, false, PackedByteArray()),
		"no HerdSim world"
	):
		return
	var at: Vector2 = Vector2(ground.call("home_mm", SITE)) / 1000.0
	_stage.ground.anchor = Vector2i((at / STEP).round())
	_home = at - Vector2(_stage.ground.anchor) * STEP
	_rule = _open_bodies.new(_stage)
	_hero = await _grow(recipe, _looks.walker(HERO), _home)
	_widths(_hero)
	await _measure_all()
	var scenes := {
		"alone": _alone,
		"heavy": _against_heavy,
		"light": _against_light,
		"heap": _heap,
		"throng": _throng,
		"cornered": _cornered,
		"rest": _shoved_at_rest,
		"nudge": _nudged,
		"slide": _slides_into_us.bind(ground),
	}
	var only: String = _options.get("only", "")
	_check("a known scene", only.is_empty() or scenes.has(only))
	for title: String in scenes:
		if only in ["", title]:
			await scenes[title].call()


func _grow(recipe: PackedByteArray, look: Dictionary, at: Vector2) -> Node3D:
	var made: Node3D = _creature.new()
	made.grow(recipe, look)
	while not made.is_grown():
		await process_frame
	_stage.add_child(made)
	made.setup(at, PI * 0.5)
	return made


## Pose un corps, avec le squelette que prend le monde ouvert : celui du pont.
func _put(body: Node3D, at: Vector2, heading: float) -> void:
	body.move_to(at, heading)


## Toutes les espèces : des mesures saines, et combien de fois le corps de la bête, retenu par
## `herd_stance.gd` contre le joueur, le serait trop loin pour frapper.
func _measure_all() -> void:
	var hero: RefCounted = _open_bodies.measure(_hero)
	var hero_half := _half_length(_hero)
	_tell_frame("player", hero, hero_half)
	var count: int = _sim.call("species_count")
	var sane := true
	var capped := 0
	var far := 0
	var whole := _options.has("all")
	var drawn := 0
	var loose := Vector2.ZERO
	for k in count:
		var entry: Dictionary = _sim.call("body", k)
		if entry.is_empty():
			continue
		var made: Node3D
		if whole:
			made = await _grow(entry["recipe"], _looks.species(entry, 0.85), _home)
		else:
			made = _creature.new()
			made.body.load(entry["recipe"])
			made.plan = load("res://locomotion/body_plan.gd").read(made.body)
		var frame: RefCounted = _open_bodies.measure(made)
		var half := _half_length(made)
		sane = sane and frame.girth > 0.02 and frame.front >= frame.girth * 0.3
		sane = sane and frame.back > 0.0 and frame.tall > 0.05 and frame.girth < half * 1.2
		capped += int(frame.reach() > half + 0.01)
		var snout: float = made.plan.bones[made.plan.head].tail.z - made.plan.center.z
		var keep: float = maxf(snout, 0.6 * made._length()) + 0.4 * _hero._length()
		far += int(maxf(keep, frame.girth + hero.girth) > half + hero_half + 0.3)
		if whole or k < 4:
			_tell_frame("species %d" % k, frame, half)
		if whole:
			var past: float = _flank_of(made) - frame.girth
			drawn += 1
			loose = Vector2(maxf(loose.x, past), maxf(loose.y, -past))
			print("BODIES: species %d: its skin goes %.3f m past its capsule" % [k, past])
		made.free()
	print("BODIES: %d species, %d with a body longer than its reach" % [count, capped])
	_check("every body has a sound shape", sane)
	print("BODIES: %d stopped before they can strike" % far)
	_check("every beast can still strike", far == 0)
	if whole:
		print(
			(
				"BODIES: %d skins: %.3f m past the capsule at most, %.3f m inside it at most"
				% [drawn, loose.x, loose.y]
			)
		)
		_check("every capsule fits its skin", loose.x < SNUG.x and loose.y < SNUG.y)


func _tell_frame(title: String, frame: RefCounted, half: float) -> void:
	print(
		(
			"BODIES: %s: front %.2f, back %.2f, half width %.2f, tall %.2f, %.0f kg, half length %.2f"
			% [title, frame.front, frame.back, frame.girth, frame.tall, frame.mass, half]
		)
	)


## Le flanc dessiné contre la capsule.
func _widths(body: Node3D) -> void:
	var frame: RefCounted = _open_bodies.measure(body)
	var flank := _flank_of(body)
	print("BODIES: drawn flank %.3f m, half width %.3f" % [flank, frame.girth])
	var past: float = flank - frame.girth
	_check("the capsule fits the drawn flank", past < SNUG.x and -past < SNUG.y)


## Demi-largeur de la peau du corps entier, carapace et flancs compris ; ni pattes, ni tête, ni cou,
## ni queue, ni voiles. Un point sur cent, au plus large, ne compte pas.
func _flank_of(body: Node3D) -> float:
	var plan: RefCounted = body.plan
	var own := PackedByteArray()
	own.resize(plan.bones.size())
	for i: int in plan.trunk + _welded(plan):
		own[i] = 1
	var winged := PackedByteArray()
	winged.resize(plan.bones.size())
	for i: int in plan.wing_carried:
		winged[i] = 1
	for wing: RefCounted in plan.wings:
		for chain: PackedInt32Array in [wing.spar] + wing.rays:
			for i in chain:
				winged[i] = 1
	var skin: Dictionary = body.feet_mesh
	var wide := PackedFloat32Array()
	for v: int in skin["vertices"].size():
		var most := 0
		var veil := false
		for k in 4:
			var share: float = skin["weights"][v * 4 + k]
			veil = veil or share > 0.0 and winged[skin["bones"][v * 4 + k]] != 0
			if share > skin["weights"][v * 4 + most]:
				most = k
		if own[skin["bones"][v * 4 + most]] and not veil:
			wide.append(absf(skin["vertices"][v].x))
	if not _able_to("the drawn flank", not wide.is_empty(), "no skin on the trunk"):
		return INF
	wide.sort()
	return wide[int(wide.size() * 0.99)]


## Tout ce qui tient au tronc sans patte, tête, queue ni aile : lu ici sur le squelette, sans passer
## par la mesure que l'on contrôle.
func _welded(plan: RefCounted) -> PackedInt32Array:
	var found := PackedInt32Array()
	for i: int in plan.bones.size():
		var on: int = plan.bones[i].parent
		if i in plan.carried and (on in plan.trunk or on in found):
			found.append(i)
	return found


## Demi-longueur du corps entier, queue comprise, comme `Silhouette` en Rust.
func _half_length(body: Node3D) -> float:
	var low := INF
	var high := -INF
	for bone: RefCounted in body.plan.bones:
		low = minf(low, minf(bone.head.z - bone.radius_head, bone.tail.z - bone.radius_tail))
		high = maxf(high, maxf(bone.head.z + bone.radius_head, bone.tail.z + bone.radius_tail))
	return (high - low) * 0.5


## De combien ces deux corps se recouvrent là où ils sont, au-delà de la marge (m ; négatif : l'air
## entre eux). Compté ici sur les places, sans rien demander à la règle.
func _depth_between(one: Node3D, two: Node3D) -> float:
	if one.motor.flying or two.motor.flying:
		return -1.0
	var a: Array = _shape_of(one)
	var b: Array = _shape_of(two)
	var caps := Vector2(a[0].reach(), b[0].reach())
	var past: float = caps.x + caps.y - (a[1] + b[1] + BLOW)
	if past > 0.0 and (_is_us(one) or _is_us(two)):
		var over := Vector2(maxf(caps.x - a[1], 0.0), maxf(caps.y - b[1], 0.0))
		caps -= over * past / (over.x + over.y)
	var p := _axis(one, a[0], caps.x)
	var q := _axis(two, b[0], caps.y)
	var gap := 0.0
	if Geometry2D.segment_intersects_segment(p[0], p[1], q[0], q[1]) == null:
		var near := Geometry2D.get_closest_points_between_segments(p[0], p[1], q[0], q[1])
		gap = near[0].distance_to(near[1])
	var thin := minf(a[0].girth, b[0].girth)
	return a[0].girth + b[0].girth - minf(SLACK.x * thin, SLACK.y) - gap


func _is_us(body: Node3D) -> bool:
	return body == _hero or (current_scene != null and body == current_scene.get("player"))


func _shape_of(body: Node3D) -> Array:
	if not _known.has(body):
		_known[body] = [_open_bodies.measure(body), _half_length(body)]
	return _known[body]


## Les deux bouts de l'axe d'une capsule qui ne va pas plus loin que `cap`.
func _axis(body: Node3D, frame: RefCounted, cap: float) -> PackedVector2Array:
	var most: float = maxf(cap - frame.girth, 0.0)
	var ahead: Vector2 = body.motor.forward()
	return PackedVector2Array(
		[
			body.motor.position + ahead * clampf(frame.front - frame.girth, 0.0, most),
			body.motor.position - ahead * clampf(frame.back - frame.girth, 0.0, most)
		]
	)


## Le plus profond recouvrement entre tous ces corps.
func _deepest_of(bodies: Array) -> float:
	var worst := -1.0
	for k in bodies.size():
		for other in k:
			worst = maxf(worst, _depth_between(bodies[other], bodies[k]))
	return worst


func _bodies_of(guests: Dictionary) -> Array:
	return guests.values().map(func(guest: RefCounted) -> Node3D: return guest.body) + [_hero]


## L'espèce dont la masse, en parts de celle du joueur, est dans ces bornes, au plus près de `low`.
func _species_of(low: float, high: float, sim: RefCounted, mass: float) -> int:
	var found := -1
	var best := INF
	for k: int in sim.call("species_count"):
		var entry: Dictionary = sim.call("body", k)
		var share: float = entry.get("mass_g", 0) / 1000.0 / mass
		if share >= low and share <= high and share < best:
			best = share
			found = k
	return found


## Des bêtes de cette espèce, éveillées dans la règle et posées au banc.
func _guests(species: int, count: int) -> Dictionary:
	var at: Vector2i = _stage.ground.anchor * int(STEP * 1000.0) + Vector2i(_home * 1000.0)
	_sim.call("embody", species)
	_sim.call("summon", species, at, count)
	var guests := {}
	for turn in 400:
		var orders: Array = _sim.call("step", FRAME, at + Vector2i(20000, 0), 0.0, false)
		var ours := orders.filter(func(o: Dictionary) -> bool: return o["species"] == species)
		if ours.size() < count:
			continue
		var entry: Dictionary = _sim.call("body", species)
		for order: Dictionary in ours.slice(0, count):
			var guest: RefCounted = _open_bodies.Guest.new()
			guest.body = await _grow(entry["recipe"], _looks.species(entry, 0.85), _home)
			guest.frame = _open_bodies.measure(guest.body)
			guests[order["id"]] = guest
		break
	return guests


func _free(guests: Dictionary) -> void:
	_known.clear()
	for guest: RefCounted in guests.values():
		guest.body.free()


## Avance tout le monde ; rend le plus profond recouvrement vu aux places où les corps arrivent,
## traversées comprises.
func _play(
	seconds: float, guests: Dictionary, wish: Vector2, pace: float, wall := Vector2.ZERO
) -> float:
	var worst := -1.0
	var bodies := _bodies_of(guests)
	for k in int(seconds / FRAME):
		_hero.wish = wish
		_hero.wish_speed = pace
		_rule.part(_sim, _hero, guests, 0, wall, false, FRAME)
		_passed = maxi(_passed, _rule.most_crossing)
		_rule.step_aside(_hero, FRAME)
		for body: Node3D in bodies:
			body.advance(FRAME)
		worst = maxf(worst, _deepest_of(bodies))
		if k % 20 == 0:
			await process_frame
	return worst


## Sans aucune bête autour, la règle connaît quand même le joueur : sans lui, aucune prise sur une
## carcasse ne tient. Et rien ne le pousse.
func _alone() -> void:
	var ear := Ear.new()
	_put(_hero, _home, 0.0)
	_rule.part(ear, _hero, {}, 0, Vector2.ZERO, false, FRAME)
	_check("alone, the rule is told about us", ear.places.size() == 4)
	_check("and it is us", not ear.places.is_empty() and ear.places[0] == -1)
	_check("alone, nobody pushes us", _rule.against == Vector2.ZERO)


func _against_heavy() -> void:
	var species := _species_of(4.2, 1e6, _sim, _hero.motor.mass)
	if not _able_to("a heavy beast", species >= 0, "no species over four times our mass"):
		return
	_passed = 0
	var guests := await _guests(species, 1)
	if not _able_to("a heavy beast", guests.size() == 1, "it never woke"):
		return
	var beast: Node3D = guests.values()[0].body
	_widths(beast)
	var there := _home + Vector2(6.0, 0.0)
	_put(beast, there, 0.0)
	_put(_hero, _home, PI * 0.5)
	var worst := await _play(6.0, guests, Vector2.RIGHT, _hero.motor.cruise_speed)
	var gap: float = _hero.motor.position.distance_to(beast.motor.position)
	print(
		(
			"BODIES: heavy: %.0f kg, %.2f m apart, %.3f m deep, player at %.2f m/s"
			% [beast.motor.mass, gap, worst, _hero.motor.speed]
		)
	)
	_check("a heavy beast stops us", _hero.motor.position.x < there.x and _hero.motor.speed < 0.3)
	_check("we never enter it", worst < THROUGH and _passed == 0)
	_check("it does not move", beast.motor.position.distance_to(there) < 0.02)
	await _play(5.0, guests, Vector2(1.0, 1.0).normalized(), _hero.motor.cruise_speed)
	_check("we slide round it", _hero.motor.position.x > there.x + 0.5)
	_free(guests)


func _against_light() -> void:
	var species := _species_of(0.02, 0.6, _sim, _hero.motor.mass)
	if not _able_to("a light beast", species >= 0, "no species under six tenths of our mass"):
		return
	_passed = 0
	var guests := await _guests(species, 1)
	if not _able_to("a light beast", guests.size() == 1, "it never woke"):
		return
	var beast: Node3D = guests.values()[0].body
	_widths(beast)
	var there := _home + Vector2(4.0, 0.0)
	_put(beast, there, 0.0)
	_put(_hero, _home, PI * 0.5)
	var worst := await _play(4.0, guests, Vector2.RIGHT, _hero.motor.walk_speed)
	var moved: float = beast.motor.position.distance_to(there)
	_check("shoved, its feet step", _steps_along(beast, moved))
	print(
		(
			"BODIES: light: %.0f kg against %.0f, shoved %.2f m, %.3f m deep"
			% [beast.motor.mass, _hero.motor.mass, moved, worst]
		)
	)
	_check("a light beast gives way", moved > 0.3 and _hero.motor.position.x > there.x - 0.5)
	_check("nor do we enter it", worst < THROUGH and _passed == 0)
	_free(guests)


## Ce corps a fait assez de pas pour ce chemin : aucune patte n'enjambe plus qu'un corps ne peut.
func _steps_along(body: Node3D, moved: float) -> bool:
	var steps: int = body.rig.steps
	var stride: float = moved * body.plan.legs.size() / maxi(steps, 1)
	var hip: float = body.plan.hip_height
	print("BODIES: %d steps over %.2f m: %.2f hips a stride" % [steps, moved, stride / hip])
	return steps > 3 and stride < 2.2 * hip


## Six bêtes les unes dans les autres : elles s'écartent, puis plus rien ne bouge.
func _heap() -> void:
	var species := _species_of(0.3, 3.0, _sim, _hero.motor.mass)
	if not _able_to("a heap", species >= 0, "no species of our size"):
		return
	_passed = 0
	var guests := await _guests(species, 6)
	if not _able_to("a heap", guests.size() == 6, "they never woke"):
		return
	_put(_hero, _home + Vector2(-30.0, 0.0), 0.0)
	var k := 0
	for guest: RefCounted in guests.values():
		_put(guest.body, _home + Vector2(k % 3, k / 3) * 0.25, k * 0.9)
		k += 1
	var first := _deepest_of(_bodies_of(guests))
	var before := {}
	var fastest := 0.0
	for turn in 480:
		for id: int in guests:
			before[id] = guests[id].body.motor.position
		await _play(FRAME * 1.01, guests, Vector2.ZERO, 0.0)
		for id: int in guests:
			var by: float = before[id].distance_to(guests[id].body.motor.position)
			fastest = maxf(fastest, by / FRAME)
	var deep := _deepest_of(_bodies_of(guests))
	for id: int in guests:
		before[id] = guests[id].body.motor.position
	await _play(1.0, guests, Vector2.ZERO, 0.0)
	var stir := 0.0
	for id: int in guests:
		stir = maxf(stir, before[id].distance_to(guests[id].body.motor.position))
	print(
		(
			"BODIES: heap: %.3f m deep at first, %.3f at the end, %.1f m/s at most, %.4f m of stir"
			% [first, deep, fastest, stir]
		)
	)
	_check("a heap to begin with", first > THROUGH)
	_check("a heap comes apart", deep < 0.01 and _passed == 0)
	_check("nobody is thrown", fastest < 4.6)
	_check("then nobody trembles", stir < 0.005)
	_free(guests)


## Six bêtes qui poussent toutes vers nous : elles se touchent, sans entrer.
func _throng() -> void:
	var species := _species_of(0.3, 3.0, _sim, _hero.motor.mass)
	_passed = 0
	var guests := await _guests(species, 6)
	if not _able_to("a throng", guests.size() == 6, "they never woke"):
		return
	_put(_hero, _home, 0.0)
	var k := 0
	for guest: RefCounted in guests.values():
		_put(guest.body, _home + Vector2.from_angle(k * TAU / 6.0) * 5.0, 0.0)
		k += 1
	var worst := -1.0
	var fastest := 0.0
	var before := {}
	for turn in 600:
		for id: int in guests:
			var body: Node3D = guests[id].body
			before[id] = body.motor.position
			body.wish = (_home - body.motor.position).normalized()
			body.wish_speed = body.motor.walk_speed
		worst = maxf(worst, await _play(FRAME * 1.01, guests, Vector2.ZERO, 0.0))
		for id: int in guests:
			var by: float = before[id].distance_to(guests[id].body.motor.position)
			fastest = maxf(fastest, by / FRAME)
	print("BODIES: throng: %.3f m deep, %.1f m/s at most" % [worst, fastest])
	_check("a throng touches", worst > APART)
	_check("and nobody enters another", worst < THROUGH and _passed == 0)
	_check("nor is thrown", fastest < 6.1)
	_free(guests)


## Contre une paroi, une bête lourde en travers de la sortie : on passe en une seconde environ.
func _cornered() -> void:
	var species := _species_of(4.2, 1e6, _sim, _hero.motor.mass)
	_passed = 0
	var guests := await _guests(species, 1)
	if not _able_to("cornered", guests.size() == 1, "no heavy beast"):
		return
	var beast: Node3D = guests.values()[0].body
	_put(beast, _home, 0.0)
	var frame: RefCounted = guests.values()[0].frame
	var hero: RefCounted = _open_bodies.measure(_hero)
	_put(_hero, _home - Vector2(frame.girth + hero.front + 0.05, 0.0), PI * 0.5)
	_passed = 0
	await _play(3.5, guests, Vector2.RIGHT, _hero.motor.walk_speed, Vector2.RIGHT)
	_check("nobody stays cornered", _hero.motor.position.x > _home.x)
	_check("and the way out is through it, as counted", _passed == 1)
	_free(guests)


## Immobile, bousculé par une bête bien plus lourde : nos pieds font les pas, ils ne glissent pas.
func _shoved_at_rest() -> void:
	var species := _species_of(4.2, 1e6, _sim, _hero.motor.mass)
	var guests := await _guests(species, 1)
	if not _able_to("shoved at rest", guests.size() == 1, "no heavy beast"):
		return
	var beast: Node3D = guests.values()[0].body
	_put(_hero, _home, 0.0)
	_put(beast, _home - Vector2(3.0, 0.0), PI * 0.5)
	_passed = 0
	beast.wish = Vector2.RIGHT
	beast.wish_speed = beast.motor.walk_speed
	var worst := await _play(4.0, guests, Vector2.ZERO, 0.0)
	var moved: float = _hero.motor.position.distance_to(_home)
	print("BODIES: at rest: shoved %.2f m, %.3f m deep" % [moved, worst])
	_check("a heavy beast shoves us", moved > 0.5)
	_check("our feet step too", _steps_along(_hero, moved))
	_check("and it never enters us", worst < THROUGH and _passed == 0)
	_free(guests)


## Poussée plus lentement que ses pieds ne savent suivre : on ne compte que ce qu'elle a bougé.
func _nudged() -> void:
	var species := _species_of(0.02, 0.6, _sim, _hero.motor.mass)
	var guests := await _guests(species, 1)
	if not _able_to("nudged", guests.size() == 1, "no light beast"):
		return
	var guest: RefCounted = guests.values()[0]
	var frame: RefCounted = _open_bodies.measure(_hero)
	var there := _home + Vector2(frame.front + guest.frame.girth, 0.0)
	_put(guest.body, there, 0.0)
	_put(_hero, _home, PI * 0.5)
	guest.shoved = 0.0
	await _play(4.0, guests, Vector2.RIGHT, 0.1)
	# L'image en cours n'est comptée qu'à la suivante.
	var moved: float = guest.body.motor.position.distance_to(there)
	print("BODIES: nudged: moved %.3f m, counted %.3f m" % [moved, guest.shoved])
	_check("a nudge moves it", moved > 0.02)
	_check("only what it moved counts", absf(guest.shoved - moved) < 0.02 + 0.1 * moved)
	_free(guests)


## Une bête qui dévale un vrai versant et nous trouve en bas : sa glissade compte comme sa course.
func _slides_into_us(ground: Object) -> void:
	var places: Dictionary = ground.call("slope_places", 1500.0)
	if not _able_to("a slide", places.has("slide"), "no steep side within 1500 m"):
		return
	var guests := await _guests(_species_of(0.8, 4.0, _sim, _hero.motor.mass), 1)
	if not _able_to("a slide", guests.size() == 1, "it never woke"):
		return
	var flat_anchor := _stage.ground.anchor
	var top: Vector2 = places["slide"]["at"]
	_stage.ground.anchor = Vector2i((top / STEP).round())
	_stage.ground.source = ground
	var origin := Vector2(_stage.ground.anchor) * STEP
	var beast: Node3D = guests.values()[0].body
	# Une fois sans nous, pour savoir par où elle passe : le premier endroit du bas qui nous porte.
	var foot := Vector2.INF
	_put_on(beast, top - origin, ground)
	for turn in 600:
		beast.advance(FRAME)
		var here: Vector2 = beast.motor.position
		var holds := _climb(ground, here + origin).length() < tan(deg_to_rad(34.0))
		if holds and _slide_of(beast) > 2.0:
			foot = here
			break
	if _able_to("a slide", foot.is_finite(), "it never slid to firm ground"):
		_put_on(beast, top - origin, ground)
		_put_on(_hero, foot, ground)
		await _slide_down("a beast on us", beast, guests)
	_free(guests)
	# L'inverse : nous dévalons sur une bête qui ne cède rien, en travers de notre chemin, là où elle
	# tient et où notre élan nous emporte encore.
	guests = await _guests(_species_of(4.2, 1e6, _sim, _hero.motor.mass), 1)
	if _able_to("our slide", guests.size() == 1, "no heavy beast"):
		beast = guests.values()[0].body
		_put_on(_hero, top - origin, ground)
		var spot := Vector2.INF
		var course := Vector2.ZERO
		for turn in 600:
			_hero.advance(FRAME)
			var here: Vector2 = _hero.motor.position
			var holds := _climb(ground, here + origin).length() < tan(deg_to_rad(38.0))
			if holds and _slide_of(_hero) > 2.0:
				spot = here
				course = _hero.body.footing()["slide"]
				break
		if _able_to("our slide", spot.is_finite(), "we never slid"):
			_put_on(_hero, top - origin, ground)
			_put_on(beast, spot, ground, atan2(course.y, -course.x))
			await _slide_down("we on a beast", _hero, guests)
	else:
		guests = {}
	_hero.body.walk_on(null, Vector2i.ZERO)
	_stage.ground.source = null
	_stage.ground.anchor = flat_anchor
	_free(guests)


## Laisse `who` dévaler sur les autres ; retenu, il ne court pas sur place.
func _slide_down(title: String, who: Node3D, guests: Dictionary) -> void:
	_passed = 0
	var fastest := 0.0
	var worst := -1.0
	var from := -1
	var path := 0.0
	for turn in 480:
		var was: Vector2 = who.motor.position
		var deep := await _play(FRAME * 1.01, guests, Vector2.ZERO, 0.0)
		worst = maxf(worst, deep)
		fastest = maxf(fastest, _slide_of(who))
		if deep > APART:
			if from < 0:
				from = who.rig.steps
			path += was.distance_to(who.motor.position)
	var steps: int = who.rig.steps - from if from >= 0 else 0
	print(
		(
			"BODIES: slide, %s: %.1f m/s at most, %.3f m deep, %d steps over %.2f m once stopped"
			% [title, fastest, worst, steps, path]
		)
	)
	_check("%s: a slide" % title, fastest > 2.0)
	_check("%s: down to the other" % title, worst > APART)
	_check("%s: never through" % title, worst < THROUGH and _passed == 0)
	var strides: float = path / (0.4 * who.plan.hip_height) + 1.0
	_check("%s: no running on the spot" % title, steps <= who.plan.legs.size() * strides)


func _put_on(body: Node3D, at: Vector2, ground: Object, heading := 0.0) -> void:
	_put(body, at, heading)
	body.body.walk_on(ground, _stage.ground.anchor)


func _slide_of(body: Node3D) -> float:
	return (body.body.footing().get("slide", Vector2.ZERO) as Vector2).length()


# --- Dans le monde ouvert, de vraies touches ---


func _world() -> void:
	_new_life()
	change_scene_to_file(WORLD)
	await _until(
		func() -> bool: return current_scene != null and current_scene.get("is_open") == true,
		PATIENCE
	)
	if not _able_to("the world", current_scene != null, "it never opened"):
		return
	var world := current_scene
	world._herds.struck.connect(
		func(_species: int, id: int) -> void: _blows[id] = _blows.get(id, 0) + 1
	)
	world._herds.witness = _command
	process_frame.connect(_watch)
	world._life._sim.call("force_hour", 0.6)
	var places: Dictionary = world.land.ground.source.call("slope_places", 1500.0)
	if not _able_to("a flat place", places.has("flat"), "none within 1500 m"):
		return
	var flat: Dictionary = places["flat"]
	var way := Vector2.from_angle(flat["course"])
	var mass: float = world.player.motor.mass
	var sim: RefCounted = world._herds._sim
	var only: String = _options.get("only", "")
	if only in ["", "heavy"]:
		await _meet_heavy(world, flat["at"], way, _species_of(4.2, 1e6, sim, mass))
	if only in ["", "light"]:
		await _meet_light(world, flat["at"], way, _species_of(0.05, 0.6, sim, mass))
	if only in ["", "cross"]:
		await _cross(world, flat["at"], way, _species_of(0.8, 4.0, sim, mass))
	if only in ["", "charge"]:
		await _charge(world, flat["at"], way)
	if only in ["", "slope"]:
		await _slope(world, places, _species_of(4.2, 1e6, sim, mass))
	_check("a known scene", only in ["", "heavy", "light", "cross", "charge", "slope"])


func _new_life() -> void:
	var door: Variant = load("res://world/open_world.gd")
	for end: String in ["", ".bak"]:
		if FileAccess.file_exists(RECORD + end):
			DirAccess.remove_absolute(RECORD + end)
	var body := Marshalls.raw_to_base64(CreatureBody.sample(HERO))
	(
		door
		. book(RECORD)
		. write(
			{
				"age": door.AGE,
				"version": door.SAVE_VERSION,
				"seed": str(_options.get("seed", "1")),
				"site": str(_options.get("site", SITE)),
				"lineage": 0,
				"temper": 1,
				"cell": "",
				"born": body,
				"body": body,
				"trame": {},
			}
		)
	)
	door.launch = {"record": RECORD}


## Ce que le pilote fait faire aux bêtes qu'il tient ; les autres vivent leur vie.
func _command(orders: Array[Dictionary]) -> void:
	for order in orders:
		if _orders.has(order["id"]):
			order.merge(_orders[order["id"]], true)
			order["strikes"] = false


func _watch() -> void:
	if current_scene == null or current_scene.get("is_open") != true:
		return
	var herds: Node3D = current_scene._herds
	var rule: RefCounted = herds._bodies
	var hero: Node3D = current_scene.player
	var bodies: Array[Node3D] = []
	var near := -1.0
	var crossing := 0
	for id: int in _actors:
		var beast: RefCounted = _actors[id]
		if not herds._beasts.has(id) or beast.unseen:
			if not _lost:
				print("BODIES: beast %d is lost: %s" % [id, _why_lost(herds, id, beast)])
			_lost = true
			continue
		bodies.append(beast.body)
		crossing += beast.crossing
		var depth := _depth_between(hero, beast.body)
		near = maxf(near, depth)
		if rule.crossing > 0 and beast.crossing > 0:
			_crossed = maxf(_crossed, depth)
		else:
			_deepest = maxf(_deepest, depth)
	_deepest = maxf(_deepest, _deepest_of(bodies))
	if rule.crossing > 0 and _before < 0.0:
		_before = _touching
	_passed = maxi(_passed, rule.crossing)
	_among = maxi(_among, crossing - rule.crossing)
	if near > APART:
		_met += 1
		_touching += minf(root.get_process_delta_time(), 1.0 / 25.0)
	else:
		_touching = 0.0


## Rendue par la conduite, ou là sans être dessinée, faute de sol ou de duvet.
func _why_lost(herds: Node3D, id: int, beast: RefCounted) -> String:
	if not herds._beasts.has(id):
		return "sent away"
	var at: Vector2 = beast.body.motor.position
	var gap: float = at.distance_to(current_scene.player.motor.position)
	return "unseen, down growing %s, ground %s, %.1f m away" % [beast.downy, herds._bears(at), gap]


## Oublie ce qu'on a relevé : la scène commence.
func _forget() -> void:
	_deepest = -1.0
	_crossed = -1.0
	_met = 0
	_passed = 0
	_touching = 0.0
	_before = -1.0
	_among = 0
	_lost = false
	_blows.clear()


## Pose le joueur, puis un groupe `ahead` mètres devant lui, tenu immobile. Rend les bêtes posées.
func _pose(
	world: Node3D, at: Vector2, way: Vector2, species: int, count: int, ahead: float
) -> Array[RefCounted]:
	_let_go()
	_orders.clear()
	_actors.clear()
	_known.clear()
	var found: Array[RefCounted] = []
	if species < 0:
		return found
	await world.travel(at, atan2(way.x, way.y))
	world._life._sim.call("refill")
	world._camera.face(atan2(way.x, way.y))
	var herds: Node3D = world._herds
	var spot: Vector2i = world.place_mm() + Vector2i(way * ahead * 1000.0)
	# `summon` range les bêtes par trois, la première 2,5 m à l'ouest : seule, on la veut devant.
	if count == 1:
		spot.x += 2500
	herds._sim.call("summon", species, spot, count)
	herds.at_once = 60.0
	var ids: Array[int] = []
	var since := Time.get_ticks_msec()
	while ids.size() < count and Time.get_ticks_msec() - since < 60000:
		await process_frame
		for id: int in herds._beasts:
			var beast: RefCounted = herds._beasts[id]
			var near: bool = Vector2(beast.told["at"] - spot).length() < 9000.0
			if beast.told["species"] == species and near:
				var aside := atan2(way.y, -way.x)
				_orders[id] = {"pace": 0.0, "posture": 1, "heading": aside}
				# Posée, elle reste cachée tant que son duvet pousse.
				var shown: bool = beast.placed and not beast.downy and not beast.unseen
				if shown and not id in ids:
					ids.append(id)
					found.append(beast)
					_actors[id] = beast
	await _wait(1.0)
	_forget()
	return found


func _meet_heavy(world: Node3D, at: Vector2, way: Vector2, species: int) -> void:
	var found := await _pose(world, at, way, species, 1, 12.0)
	if not _able_to("a heavy beast", found.size() == 1, "none came (species %d)" % species):
		return
	var beast: Node3D = found[0].body
	_aim(world, beast)
	var there: Vector2 = beast.motor.position
	_down("swim_up")
	await _until(func() -> bool: return world._herds._bodies.against.length() > 0.6, 12.0)
	await _wait(2.0)
	var pace: float = world.player.motor.speed
	print(
		(
			"BODIES: heavy: %.0f kg against %.0f, %.3f m deep, %.2f m/s"
			% [beast.motor.mass, world.player.motor.mass, _deepest, pace]
		)
	)
	_check("a heavy beast stops us", world._herds._bodies.against.length() > 0.6 and pace < 0.8)
	_check("it does not move", beast.motor.position.distance_to(there) < 0.05)
	await _shot("1-lourde")
	await _look_at_contact(world, beast, "1-lourde")
	_down("swim_right")
	var start: Vector2 = world.player.motor.position
	await _wait(3.0)
	_let_go()
	_check("we walk round it", world.player.motor.position.distance_to(start) > 1.5)
	_check_depth("we never enter it")


func _meet_light(world: Node3D, at: Vector2, way: Vector2, species: int) -> void:
	var found := await _pose(world, at, way, species, 1, 10.0)
	if not _able_to("a light beast", found.size() == 1, "none came (species %d)" % species):
		return
	var beast: Node3D = found[0].body
	_aim(world, beast)
	var there: Vector2 = beast.motor.position
	_down("swim_up")
	await _until(func() -> bool: return beast.motor.position.distance_to(there) > 0.4, 12.0)
	await _shot("2-legere")
	await _wait(1.0)
	_let_go()
	var moved: float = beast.motor.position.distance_to(there)
	print(
		"BODIES: light: %.0f kg, shoved %.2f m, %.3f m deep" % [beast.motor.mass, moved, _deepest]
	)
	_check("a light beast gives way", moved > 0.4)
	_check_depth("nor do we enter it")


## Deux files de quatre qui se croisent, et nous au travers. Chacune tient sa droite, sinon deux
## bêtes nez à nez s'arrêtent, comme elles le doivent.
func _cross(world: Node3D, at: Vector2, way: Vector2, species: int) -> void:
	var found := await _pose(world, at, way, species, 8, 14.0)
	if not _able_to("two herds", found.size() == 8, "%d came" % found.size()):
		return
	var side := way.orthogonal()
	var middle := Vector2.ZERO
	for beast in found:
		middle += beast.body.motor.position / found.size()
	var ids := _actors.keys()
	ids.sort_custom(
		func(a: int, b: int) -> bool: return _across(a, middle, side) < _across(b, middle, side)
	)
	# D'abord chacune de son côté, à 4 m de l'axe.
	var goes := {}
	for k in ids.size():
		goes[ids[k]] = side if k < 4 else -side
	var since := Time.get_ticks_msec()
	var apart := false
	while not apart and not _lost and Time.get_ticks_msec() - since < 15000:
		apart = true
		for id: int in ids:
			var out: Vector2 = -goes[id]
			var done := _across(id, middle, out) > 4.0
			apart = apart and done
			_send_off(id, out, 0.0 if done else 0.35)
		await process_frame
	if not _able_to("two herds", apart and not _lost, "they never parted"):
		return
	_forget()
	# Nous d'abord, puis elles, quand nous sommes tout près.
	_down("swim_up")
	since = Time.get_ticks_msec()
	while _along(world, middle, way) < -5.0 and Time.get_ticks_msec() - since < 15000:
		_face(world, middle)
		await process_frame
	for id: int in ids:
		var to: Vector2 = goes[id]
		_send_off(id, (to + 0.2 * to.orthogonal()).normalized(), 0.35)
	var shot := false
	since = Time.get_ticks_msec()
	while not _lost and Time.get_ticks_msec() - since < 25000:
		# Contre la plus proche le temps d'un vrai contact, puis tout droit.
		if _met < PRESSED:
			_aim(world, _nearest(world))
		else:
			_face(world, middle + way * 12.0)
			if not shot:
				shot = true
				await _shot("3-troupeau")
		if _last_past(goes, middle) > 1.0 and _along(world, middle, way) > 1.0:
			break
		await process_frame
	_let_go()
	if not _able_to("two herds", not _lost, "one of them vanished"):
		return
	var last := _last_past(goes, middle)
	var we := _along(world, middle, way)
	print("BODIES: crossing: the last is %.1f m past the middle, we are %.1f m past" % [last, we])
	_check("we did press against them", _met >= PRESSED)
	_check("two herds cross", last > 0.0)
	_check("and we cross them", we > 0.0)
	# Pris entre deux lourdes, on passe après 0,7 s : c'est la règle, mais deux à la fois au plus.
	print(
		(
			"BODIES: crossing: we went through %d at once, %.3f m deep, after %.2f s of contact"
			% [_passed, _crossed, _before]
		)
	)
	_check("we go through two at most", _passed <= 2)
	_check("and never before the delay", _passed == 0 or _before >= PINNED)
	_check("no beast goes through another", _among == 0)
	_check_depth("without entering each other", false)


func _across(id: int, middle: Vector2, side: Vector2) -> float:
	return (_actors[id].body.motor.position - middle).dot(side)


## Ce que la dernière bête a fait au-delà du milieu, chacune dans son sens (m).
func _last_past(goes: Dictionary, middle: Vector2) -> float:
	var last := INF
	for id: int in goes:
		last = minf(last, _across(id, middle, goes[id]))
	return last


func _along(world: Node3D, middle: Vector2, way: Vector2) -> float:
	return (world.player.motor.position - middle).dot(way)


func _send_off(id: int, goes: Vector2, pace: float) -> void:
	_orders[id] = {"pace": pace, "posture": 2, "heading": atan2(goes.x, goes.y)}


func _nearest(world: Node3D) -> Node3D:
	var best: Node3D = null
	for beast: RefCounted in _actors.values():
		if best == null or _gap(world, beast.body) < _gap(world, best):
			best = beast.body
	return best


## Une bête qui attaque, laissée à elle-même : son coup porte encore, corps contre corps.
func _charge(world: Node3D, at: Vector2, way: Vector2) -> void:
	var sim: RefCounted = world._herds._sim
	var chosen := -1
	for k: int in sim.call("species_count"):
		var entry: Dictionary = sim.call("body", k)
		if entry.get("temperament", 0) in FIERCE and entry.get("gap", -2) >= 1:
			chosen = k
			break
	var found := await _pose(world, at, way, chosen, 1, 14.0)
	if not _able_to("a charge", found.size() == 1, "no fierce beast came"):
		return
	var beast: RefCounted = found[0]
	var id: int = _actors.keys()[0]
	_orders.clear()
	# Une territoriale ne charge que celui qui vient dans ses pattes : on marche droit sur elle.
	_down("swim_up")
	var since := Time.get_ticks_msec()
	while (
		not _lost
		and int(beast.told["posture"]) <= THREATEN
		and Time.get_ticks_msec() - since < 40000
	):
		_aim(world, beast.body)
		await _wait(0.2)
	if not _able_to("a charge", not _lost, "the beast vanished"):
		return
	var started := int(beast.told["posture"]) > THREATEN
	print("BODIES: charge: it comes at us: %s, %.1f m away" % [started, _gap(world, beast.body)])
	# On ne lâche pas : corps contre corps, son coup à elle doit encore porter.
	var first := 0.0
	var landed := 0
	since = Time.get_ticks_msec()
	while landed == 0 and not _lost and Time.get_ticks_msec() - since < 30000:
		_aim(world, beast.body)
		var before: int = _blows.get(id, 0)
		var touched := _met
		await process_frame
		var fresh: int = _blows.get(id, 0) - before
		if fresh > 0 and first == 0.0:
			first = _gap(world, beast.body)
			await _shot("4-charge")
		if _met > touched:
			landed += fresh
	_let_go()
	print("BODIES: charge: middles %.2f m apart at the first blow" % first)
	print("BODIES: charge: %d frames of contact, %d blows during them" % [_met, landed])
	await _shot("4-contact")
	print(
		(
			"BODIES: charge: species %d, %d blows of its own, %.3f m deep"
			% [chosen, _blows.get(id, 0), _deepest]
		)
	)
	_check("it does charge", started)
	_check("a charge still lands", _blows.get(id, 0) > 0)
	_check("and lands body against body", landed > 0)
	_check_depth("and stops at our skin")


## Une bête lourde au-dessus de nous sur un versant de plus de 25 degrés : comme à plat.
func _slope(world: Node3D, places: Dictionary, species: int) -> void:
	var hills := await _hillsides(world.land.ground.source, places)
	if not _able_to("a slope", not hills.is_empty(), "no hillside of that kind on the map"):
		return
	var found: Array[RefCounted] = []
	for hill: Array in hills.slice(int(_options.get("hill", "0"))):
		var up: Vector2 = hill[1]
		await world.travel(hill[0], atan2(up.x, up.y))
		var here: Vector2 = world.player.motor.position
		var wanted: Vector2 = hill[0] - Vector2(world.land.ground.anchor) * STEP
		# Un tronc entre nous et la bête, ou qui nous a déplacés : au versant suivant.
		var trunks: Array = world.land._remains.obstacles.near(here + up * 2.5, 4.0)
		print("BODIES: slope: at %s, %d obstacles" % [hill[0], trunks.size()])
		if trunks.is_empty() and here.distance_to(wanted) < 1.0:
			found = await _pose(world, hill[0], up, species, 1, 5.0)
			break
	if not _able_to("a beast on a slope", found.size() == 1, "none came (species %d)" % species):
		return
	var beast: Node3D = found[0].body
	_down("swim_up")
	var since := Time.get_ticks_msec()
	while _met == 0 and not _lost and Time.get_ticks_msec() - since < 20000:
		_aim(world, beast)
		await process_frame
	await _wait(1.0)
	if not _able_to("a slope", _met > 0 and not _lost, "we never reached the beast"):
		await _shot("5-pente")
		_let_go()
		return
	var there: Vector2 = beast.motor.position
	# Le chemin de chaque image : un va-et-vient s'y ajoute, là où l'étendue le cacherait.
	var was: Vector2 = world.player.motor.position
	var path := 0.0
	var frames := 0
	var met := _met
	since = Time.get_ticks_msec()
	while Time.get_ticks_msec() - since < 8000:
		await process_frame
		frames += 1
		path += was.distance_to(world.player.motor.position)
		was = world.player.motor.position
	met = _met - met
	var rise: float = beast.motor.height - world.player.motor.height
	var steep := rad_to_deg(atan2(rise, _gap(world, beast)))
	print(
		(
			"BODIES: slope: %.0f degrees between us, %.3f m deep, %.3f m of path in %d frames"
			% [steep, _deepest, path, frames]
		)
	)
	print("BODIES: slope: in contact for %d of these frames" % met)
	_let_go()
	# De côté, puis de biais : un arbre cache souvent l'une des vues.
	var side := (there - was).orthogonal() * 50.0
	for view: Array in [["", 0.0], ["-b", PI], ["-c", 0.7], ["-d", PI - 0.7]]:
		_face(world, there + side.rotated(view[1]))
		await _wait(1.0)
		await _shot("5-pente" + view[0])
	_check("the slope is one", steep >= 25.0)
	_check("it does not move", beast.motor.position.distance_to(there) < 0.05)
	_check("nor do we tremble", path < 0.1)
	_check("we press on it all along", met >= frames - 1)
	_check_depth("nor enter it uphill")


## Des versants au sec, d'une même pente sur 8 m et assez larges pour deux corps, quatre au plus :
## [place (m, dans le monde), vers le haut]. Cherchés par la hauteur du sol sur la carte, autour des
## places de `slope_places`, de la plus raide à la plus plate.
func _hillsides(source: Object, places: Dictionary) -> Array[Array]:
	var hills: Array[Array] = []
	for title: String in ["wall", "slide", "down", "bump", "flat"]:
		if not places.has(title):
			continue
		var middle: Vector2 = places[title]["at"]
		for ring in SEEK_RINGS:
			var turns := maxi(1, ring * 6)
			for turn in turns:
				var at := middle + Vector2.from_angle(turn * TAU / turns) * ring * SEEK_STEP
				var up := _climb(source, at).normalized()
				if not _is_hillside(source, at, up):
					continue
				var fresh := hills.all(
					func(hill: Array) -> bool: return at.distance_to(hill[0]) > 40.0
				)
				if fresh:
					hills.append([at, up])
				if hills.size() == 4:
					return hills
			await process_frame
	return hills


func _is_hillside(source: Object, at: Vector2, up: Vector2) -> bool:
	# L'axe d'abord, entre nos pieds et ceux de la bête : presque tout s'arrête au premier point.
	for far: float in [3.0, 0.0, 1.0, 2.0, 4.0, 5.0, 6.0]:
		if not _climbs(source, at + up * far, up, HILL):
			return false
	for far: float in [-1.0, 1.0, 3.0, 5.0, 7.0]:
		for beside: float in [-1.5, 1.5]:
			if not _climbs(source, at + up * far + up.orthogonal() * beside, up, BANKS):
				return false
	return true


## Au sec, et monte vers `up` d'un angle entre ces bornes (degrés).
func _climbs(source: Object, at: Vector2, up: Vector2, within: Vector2) -> bool:
	var lean := _climb(source, at)
	var angle := rad_to_deg(atan(lean.length()))
	return (
		angle >= within.x
		and angle <= within.y
		and lean.dot(up) > 0.95 * lean.length()
		and _height(source, at) > 2.0
	)


## La pente à cet endroit de la carte, sur 2 m, vers le haut.
func _climb(source: Object, at: Vector2) -> Vector2:
	var east := _height(source, at + Vector2.RIGHT) - _height(source, at + Vector2.LEFT)
	var south := _height(source, at + Vector2.DOWN) - _height(source, at + Vector2.UP)
	return Vector2(east, south) * 0.5


func _height(source: Object, at: Vector2) -> float:
	return source.call("height_mm", int(at.x * 1000.0), int(at.y * 1000.0)) / 1000.0


func _gap(world: Node3D, beast: Node3D) -> float:
	return world.player.motor.position.distance_to(beast.motor.position)


## Tourne la caméra, donc la poussée, vers ce corps.
func _aim(world: Node3D, beast: Node3D) -> void:
	_face(world, beast.motor.position)


func _face(world: Node3D, at: Vector2) -> void:
	var to: Vector2 = at - world.player.motor.position
	world._camera.face(atan2(to.x, to.y))


# --- Mains ---


func _down(action: String) -> void:
	if not _held.has(action):
		_held[action] = true
		_send(action, true)


func _let_go() -> void:
	for action: String in _held.keys():
		_held.erase(action)
		_send(action, false)


func _send(action: String, down: bool) -> void:
	for bound: InputEvent in InputMap.action_get_events(action):
		if bound is InputEventKey:
			var event: InputEventKey = bound.duplicate()
			event.pressed = down
			Input.parse_input_event(event)
			return


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


func _until(done: Callable, patience: float) -> void:
	var since := Time.get_ticks_msec()
	while not done.call() and Time.get_ticks_msec() - since < patience * 1000.0:
		await process_frame


func _shot(title: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(title + ".png"))


## Le contact vu à hauteur d'épaule pendant qu'on pousse : deux profils, deux trois quarts avant.
## Le jeu garde sa caméra, celle-ci ne sert qu'à l'image.
func _look_at_contact(world: Node3D, beast: Node3D, title: String) -> void:
	var usual := root.get_camera_3d()
	var eye := Camera3D.new()
	eye.fov = 38.0
	eye.near = 0.05
	eye.far = usual.far
	eye.attributes = usual.attributes
	eye.environment = usual.environment
	eye.cull_mask = usual.cull_mask
	world.add_child(eye)
	eye.make_current()
	var hero: Node3D = world.player
	for view: Array in [
		["-profil-a", 90.0], ["-profil-b", -90.0], ["-avant-a", 55.0], ["-avant-b", -55.0]
	]:
		var since := Time.get_ticks_msec()
		while Time.get_ticks_msec() - since < 1200:
			# Le museau contre le flanc : à une longueur de tête devant notre milieu.
			var ahead: Vector2 = hero.motor.forward()
			var middle: Vector2 = hero.motor.position + ahead * _shape_of(hero)[0].front
			var high: float = hero.motor.height + 0.8 * hero.plan.hip_height
			var from: Vector2 = (
				middle + ahead.rotated(deg_to_rad(view[1])) * (3.2 + _shape_of(beast)[1])
			)
			var floor_at: float = world.land.ground.height(from.x, from.y)
			eye.global_position = Vector3(from.x, maxf(high, floor_at + 0.3), from.y)
			eye.look_at(Vector3(middle.x, high, middle.y))
			await process_frame
		await _shot(title + view[0])
	usual.make_current()
	eye.queue_free()


## Faux, et un échec avec sa raison, quand ce contrôle ne peut pas se faire.
func _able_to(what: String, possible: bool, reason: String) -> bool:
	if not possible:
		_check("%s: could not be tried, %s" % [what, reason], false)
	return possible


## Un vrai contact entre le joueur et une bête de la scène, et personne dans personne. Sans contact,
## la scène n'a rien montré. `strict` : personne n'en traverse un autre non plus.
func _check_depth(what: String, strict := true) -> void:
	_check("%s: they did touch (%d frames)" % [what, _met], _met > 0)
	_check("%s: they stayed to the end" % what, not _lost)
	_check(what, _deepest < THROUGH and (not strict or _passed + _among == 0))


func _check(what: String, good: bool) -> void:
	print("BODIES: %s: %s" % [what, "yes" if good else "NO"])
	if not good:
		_bad.append(what)
