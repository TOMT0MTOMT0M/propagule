extends RefCounted
## Outils communs aux bancs de faune du monde ouvert : l'ouvrir, attendre qu'un groupe soit posé et
## vêtu, le suivre, faire venir le joueur caché, mener une caméra sans à-coup. Ne se lance pas seul.
## Rien ici ne décide pour les bêtes : `HerdSim` seul le fait, à partir de la place et de la vitesse
## du joueur. Même principe que `monde.gd` (le monde est tenu fermé, `is_open` faux, et le script
## mène chaque image), mais le joueur y a sa place à lui : collé à la caméra, il ferait fuir le groupe.
##
## Emploi, dans un script `extends SceneTree` (exemple complet : `faune_allures.gd`) :
##   var T: Variant = load("res://tools/film/faune_outils.gd").new(self, regles)     voir `prise.gd`
##   if T.take.failed: return
##   if not await T.open(): return                    monde ouvert, HUD, musique et joueur coupés
##   var g: int = await T.gather({"espece": 7})       le groupe posé, vêtu, sons prêts ; -1 sinon
##   T.lens = func(delta: float) -> void: T.aim(oeil, cible, champ)     la caméra, à chaque image
##   await T.beat()                                   une image du monde
## Le temps se compte en images : `beat()` avance le monde de 1/60 s. Repère : `Vector2(x, z)` en
## mètres depuis l'origine de Godot ; un cap est en degrés, 0 au nord, 90 à l'est.

const DELTA := 1.0 / 60.0
## Pas le plus long que le monde s'accorde (`open_world.gd`, `_process`):
## l'attente va 2,4 fois plus vite.
const LONG := 1.0 / 25.0
## Le joueur se déplace par bonds plus courts que `LEAP` (`open_herds.gd`), sinon le
## groupe est rendu.
const HOP := 22.0
## Images laissées à la lumière et à l'anticrénelage après un changement de place.
const SETTLE := 60
const GRAZE := 0
const WATCH := 1
const WALK := 2
const FLEE := 3


## Une valeur qui rejoint son but sans à-coup, ni de place ni de vitesse. En régime établi elle a
## `2 * tau` secondes de retard : ajouter la vitesse du but fois ce temps l'annule.
class Soft:
	var now: Variant = null
	var _first: Variant = null

	func _init(start: Variant) -> void:
		_first = start
		now = start

	func to(goal: Variant, tau: float, delta: float) -> Variant:
		var part := 1.0 - exp(-delta / maxf(tau, 0.001))
		_first += (goal - _first) * part
		now += (_first - now) * part
		return now


const Take := preload("res://tools/film/prise.gd")

var take: Take
var options := {}
var world: Node3D
## Appelé à chaque image avant le monde ; il place la caméra (`aim`).
var lens := Callable()
var hour := 0.93
## Vers où va le joueur caché (unitaire) et à quelle allure (m/s) ; zéro : il ne bouge pas.
var hero_way := Vector2.ZERO
var hero_pace := 0.0

var _tree: SceneTree
var _black := CanvasLayer.new()
var _last_eye := Vector2.INF


func _init(tree: SceneTree, rules: Dictionary) -> void:
	_tree = tree
	take = Take.new(tree, rules)
	options = take.options
	if take.failed:
		return
	hour = number("hour", hour)


func number(key: String, fallback: float) -> float:
	return take.number(key, fallback)


func say(words: String) -> void:
	print("FAUNE: ", words)


func fail(why: String) -> bool:
	return take.fail(why)


# --- Ouvrir ---


## Écran noir (le brut reste léger), puis le monde, son sol et ses arbres. Faux s'il ne s'ouvre pas.
func open(most := 9000) -> bool:
	var sheet := ColorRect.new()
	sheet.color = Color.BLACK
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	_black.layer = 120
	_black.add_child(sheet)
	_tree.root.add_child(_black)
	world = take.open_world()
	var from := Engine.get_process_frames()
	while not world.is_open:
		await _tree.process_frame
		if Engine.get_process_frames() - from > most:
			return fail("le monde ne s'ouvre pas")
	hold()
	for bus: StringName in [&"Score", &"Music"]:
		if AudioServer.get_bus_index(bus) >= 0:
			AudioServer.set_bus_mute(AudioServer.get_bus_index(bus), true)
	if world._herds._sim == null:
		return fail("pas de faune dans ce monde")
	return true


## Le monde ne s'avance plus seul ; HUD et joueur cachés. À redire après `world.travel`.
func hold() -> void:
	world.is_open = false
	world._life._layer.visible = false
	world.player.visible = false
	world.player.wish = Vector2.ZERO
	world.player.wish_speed = 0.0
	hero_pace = 0.0


func show_picture(on: bool) -> void:
	_black.visible = not on


## Attente dont on ne garde rien : les bêtes vivent trois pas longs par image, et la 3D n'est pas
## dessinée.
func skip() -> void:
	_tree.root.disable_3d = true
	for i in 2:
		world._herds.follow(LONG)
	await beat(LONG)
	_tree.root.disable_3d = false


## Une image du monde, dans l'ordre d'`open_world.gd`.
func beat(delta := DELTA) -> void:
	var land: Node3D = world.land
	var ground: Node3D = land.ground
	_lead_hero(delta)
	world._light.apply(hour)
	world._herds.night = world._light.night
	if lens.is_valid():
		lens.call(delta)
	else:
		# Sans plan en cours, au-dessus du joueur : le sol et les arbres se posent là où il est.
		var here: Vector2 = world.player.motor.position
		var up: float = ground.height(here.x, here.y)
		aim(Vector3(here.x, up + 4.0, here.y + 6.0), Vector3(here.x, up + 1.0, here.y - 6.0), 50.0)
	var camera: Camera3D = land.walker.camera
	var eye := camera.global_position
	var flat := Vector2(eye.x, eye.z)
	var pace := Vector2.ZERO
	if _last_eye.is_finite() and flat.distance_to(_last_eye) < 2.0:
		pace = (flat - _last_eye) / delta
	_last_eye = flat
	land.walker.global_position = Vector3(eye.x, ground.height(eye.x, eye.z), eye.z)
	world._camera.yaw = camera.global_rotation.y
	world._sea.follow(flat)
	if land.woods != null:
		land.woods.follow(eye)
	world._herds.follow(delta)
	ground.follow(flat, pace, delta)
	world._listen(delta)
	world._lakes.follow(flat)
	await _tree.process_frame


## Le sol, les arbres et l'image se posent autour de la caméra.
func settle(frames := SETTLE, most := 3000) -> void:
	var tries := 0
	while tries < most:
		await beat()
		tries += 1
		var land: Node3D = world.land
		var trees: bool = land.woods == null or land.woods.is_settled()
		if tries >= frames and land.ground.is_whole() and trees:
			return
	say("ATTENTION : sol ou arbres pas finis")


# --- Le joueur caché : sa place et son bruit sont tout ce que les bêtes savent de nous ---


func _lead_hero(delta: float) -> void:
	if hero_pace <= 0.0:
		return
	var player: Node3D = world.player
	player.wish = hero_way
	player.wish_speed = minf(hero_pace, player.motor.top_speed)
	if world._trunks != null:
		world._trunks.follow(player, delta)
	player.advance(delta)


## Le pose là, immobile, en marchant de côté si le chemin passerait à moins de `clear` m du groupe.
func send_hero(to: Vector2, away_from := Vector2.INF, clear := 32.0) -> void:
	hero_pace = 0.0
	var player: Node3D = world.player
	if away_from.is_finite():
		clear = minf(clear, to.distance_to(away_from))
	for i in 400:
		var here: Vector2 = player.motor.position
		if here.distance_to(to) < 0.5:
			break
		var next := here.move_toward(to, HOP)
		if away_from.is_finite() and next.distance_to(away_from) < clear:
			next = away_from + (next - away_from).normalized() * clear
			if next.distance_to(here) < 2.0:
				next = away_from + (here - away_from).normalized().rotated(0.5) * clear
			next = here.move_toward(next, HOP)
		player.motor.position = next
		player.body.shift_to(next)
		await beat()
	var look := (away_from if away_from.is_finite() else to + Vector2.DOWN) - to
	player.move_to(to, atan2(look.x, look.y))
	player.rig._hiring = false
	player.visible = false
	await beat()


# --- Un groupe ---


## Attend un groupe entier, posé, dessiné, sa peau poussée, sa voix et les sons du lieu prêts.
## `wanted` : `groupe` (numéro du carré), ou `espece` ; sinon le plus nombreux à moins de
## `portee` m (130). `moins` : effectif exigé ; `sons` faux : ne pas les attendre ;
## `calme` : images où rien ne doit plus changer (45). Rend le numéro du groupe, ou -1.
func gather(wanted := {}, most := 3600) -> int:
	var herds: Node3D = world._herds
	var still := 0
	var before := ""
	for i in most:
		# Menu de debug du jeu : une bête peut se poser dans le champ. L'image est noire à ce
		# moment.
		herds.at_once = 1.0
		await beat()
		var group := _pick(wanted)
		if group < 0:
			continue
		var all := members(group, false)
		var ready := all.all(
			func(b: Variant) -> bool: return b.placed and not b.unseen and not b.downy
		)
		var state := "%d %d" % [group, all.size()]
		still = still + 1 if state == before and ready else 0
		before = state
		if still < int(wanted.get("calme", 45)) or all.size() < int(wanted.get("moins", 1)):
			continue
		if not load("res://creature/scripts/living_skin.gd").down_ready():
			continue
		var sings: bool = herds._voices.is_ready() and world._sound.is_ready()
		if wanted.get("sons", true) and not sings:
			if i < most - 600:
				continue
			say("ATTENTION : des sons ne sont pas prêts")
		herds.at_once = 0.0
		return group
	herds.at_once = 0.0
	return -1


func _pick(wanted: Dictionary) -> int:
	if wanted.has("groupe"):
		return int(wanted["groupe"]) if not members(int(wanted["groupe"]), false).is_empty() else -1
	for group: int in groups(float(wanted.get("portee", 130.0))):
		var species: int = members(group, false)[0].told["species"]
		if (
			int(wanted.get("espece", species)) == species
			and (wanted.has("espece") or films_well(species))
		):
			return group
	return -1


## Les groupes à moins de `reach` m du joueur, le plus nombreux d'abord.
func groups(reach := 130.0) -> Array:
	var here: Vector2 = world.player.motor.position
	var count := {}
	for beast: Variant in world._herds._beasts.values():
		if beast.told.is_empty():
			continue
		var at: Vector2 = world._herds._to_local(beast.told["at"])
		if at.distance_to(here) <= reach:
			count[beast.told["group"]] = count.get(beast.told["group"], 0) + 1
	var out := count.keys()
	out.sort_custom(func(a: int, b: int) -> bool: return count[a] > count[b])
	return out


## Ni ailée, ni à plus de quatre pattes, ni rampante : ce que ces caméras savent cadrer.
func films_well(species: int) -> bool:
	var entry: Dictionary = world._herds._kinds[species].entry
	return entry["legs"] <= 4 and not entry["stature"] in ["winged", "crown", "sprawled"]


## Les bêtes du groupe (`Beast` d'`open_herds.gd` : `body`, `told`…), les posées seulement si
## `standing`.
func members(group: int, standing := true) -> Array:
	return world._herds._beasts.values().filter(
		func(b: Variant) -> bool:
			return b.told.get("group", -1) == group and (b.placed or not standing)
	)


## `at` (milieu), `flow` (vitesse moyenne, m/s), `wide` (rayon), `hip` (hanche la plus haute),
## `long` (longueur du corps), `walk`, `graze`, `watch`, `flee` (combien), `wary` (combien nous
## regardent).
func state(group: int) -> Dictionary:
	var all := members(group)
	var out := {
		"at": Vector2.ZERO,
		"flow": Vector2.ZERO,
		"wide": 0.0,
		"hip": 0.5,
		"long": 1.0,
		"count": all.size(),
		"walk": 0,
		"graze": 0,
		"watch": 0,
		"flee": 0,
		"wary": 0,
		"near": INF
	}
	if all.is_empty():
		return out
	var hero: Vector2 = world.player.motor.position
	for beast: Variant in all:
		var motor: Variant = beast.body.motor
		out["at"] += motor.position / all.size()
		out["flow"] += motor.forward() * motor.speed / all.size()
		out["hip"] = maxf(out["hip"], beast.body.plan.hip_height)
		out["long"] = maxf(out["long"], beast.body._length())
		out["near"] = minf(out["near"], motor.position.distance_to(hero))
		var posture: int = beast.told["posture"]
		for pair: Array in [["graze", GRAZE], ["watch", WATCH], ["walk", WALK], ["flee", FLEE]]:
			out[pair[0]] += int(posture == pair[1])
		out["wary"] += int(beast.told["wary"])
	for beast: Variant in all:
		out["wide"] = maxf(out["wide"], beast.body.motor.position.distance_to(out["at"]))
	return out


## La fiche d'un groupe, pour le journal.
func describe(group: int) -> String:
	var all := members(group)
	if all.is_empty():
		return "groupe %d absent" % group
	var species: int = all[0].told["species"]
	var entry: Dictionary = world._herds._kinds[species].entry
	var now := state(group)
	return (
		"graine %d, lieu %s, groupe %d, au point %s, espèce %d %s, bâti %s, %d pattes, %d bêtes, %.0f kg, hanche %.2f m, long %.2f m, os portés %d, robe %s, régime %d, caractère %d"
		% [
			world._seed,
			world._site,
			group,
			place_of(now["at"]),
			species,
			entry["habitat"],
			entry["stature"],
			entry["legs"],
			all.size(),
			entry["mass_g"] / 1000.0,
			now["hip"],
			now["long"],
			all[0].body.plan.carried.size(),
			entry["cover"],
			entry["diet"],
			entry["temperament"]
		]
	)


# --- Le terrain et la caméra ---


## Place dans le monde (m), comme `--at=`.
func place_of(at: Vector2) -> String:
	var there: Vector2 = at + Vector2(world.land.ground.anchor) * world.STEP
	return "%.0f,%.0f" % [there.x, there.y]


func height(at: Vector2) -> float:
	return world.land.ground.height(at.x, at.y)


func is_wet(at: Vector2) -> bool:
	return maxf(world.land.water_level(at.y), world._lakes.level_at(at)) > height(at) - 0.05


func trunks(at: Vector2, reach: float) -> PackedVector3Array:
	return (
		world.land.woods.obstacles(at, reach) if world.land.woods != null else PackedVector3Array()
	)


## Une valeur lissée (`Soft`) qui part de `start`.
func soft(start: Variant) -> Soft:
	return Soft.new(start)


static func way_of(cap: float) -> Vector2:
	return Vector2(sin(deg_to_rad(cap)), -cos(deg_to_rad(cap)))


static func cap_of(way: Vector2) -> float:
	return fposmod(rad_to_deg(atan2(way.x, -way.y)), 360.0)


## Vers le soleil, à plat.
func sun_way() -> Vector2:
	world._light.apply(hour)
	var z: Vector3 = world.land._sun.global_basis.z
	return Vector2(z.x, z.z).normalized()


## Note d'un travelling de `from` à `to` qui regarde `at` : plus haut, mieux. Troncs au ras de la
## caméra ou devant le sujet, eau, relief qui bouche, et soleil à `slant` degrés de l'axe
## caméra-sujet.
func score_view(from: Vector2, to: Vector2, at: Vector2, eye_up: float, slant := 65.0) -> float:
	var note := 0.0
	var aim := height(at) + eye_up
	for k in 5:
		var eye := from.lerp(to, k / 4.0)
		if is_wet(eye):
			note -= 4.0
		note -= 1.5 * trunks(eye, 2.2).size()
		var up := height(eye) + eye_up
		note -= 0.12 * absf(up - aim)
		for j in range(1, 8):
			var part := j / 9.0
			var spot := eye.lerp(at, part)
			if height(spot) > lerpf(up, aim, part) - 0.2:
				note -= 1.0
			if j % 2 == 1:
				note -= 0.6 * trunks(spot, 1.2).size()
	var side := (from.lerp(to, 0.5) - at).normalized()
	var off := absf(rad_to_deg(side.angle_to(sun_way())))
	return note - absf(off - slant) / 30.0


## Hauteur de l'œil en `eye` pour voir `aim` : `up` au-dessus du sol le plus haut tout près, et
## assez pour que le relief ne coupe pas le regard.
func eye_height(eye: Vector2, aim: Vector3, up: float) -> float:
	var floor_here := height(eye)
	for k in 8:
		floor_here = maxf(floor_here, height(eye + Vector2.from_angle(TAU * k / 8.0) * 1.2))
	var out := floor_here + up
	var flat := Vector2(aim.x, aim.z)
	for k in range(1, 8):
		var part := k / 10.0
		var needed := (height(eye.lerp(flat, part)) + 0.25 - aim.y * part) / (1.0 - part)
		out = maxf(out, minf(needed, floor_here + up + 2.5))
	return out


## Écarte un œil des troncs voisins.
func keep_off(eye: Vector2, reach := 3.0) -> Vector2:
	var out := eye
	for trunk: Vector3 in trunks(eye, reach + 1.0):
		var from := eye - Vector2(trunk.x, trunk.y)
		out += from.normalized() * maxf(reach + trunk.z - from.length(), 0.0)
	return out


## Pose la caméra, jamais sous le sol.
func aim(eye: Vector3, at: Vector3, fov: float) -> void:
	var camera: Camera3D = world.land.walker.camera
	eye.y = maxf(eye.y, world.land.ground.height(eye.x, eye.z) + 0.3)
	camera.near = 0.05
	camera.fov = fov
	camera.global_transform = Transform3D(Basis.IDENTITY, eye).looking_at(at)


# --- Le plan ---


## Début et fin du fichier, et images utiles au montage (`useful`, comptées dans tout
## l'enregistrement). `margin` : images gardées avant l'utile ; l'outil coupe au dernier `FILM:
## DEBUT` écrit.
## `most` : images attendues d'ici la fin ; au-delà, le script est arrêté.
func mark_start(most: int) -> int:
	take.expect(most)
	print("FILM: DEBUT %d" % Engine.get_process_frames())
	return Engine.get_process_frames()


func mark_end(start: int, useful: int, length: int, margin := -1) -> void:
	if margin >= 0:
		start = maxi(start, useful - margin)
		print("FILM: DEBUT %d" % start)
	print("FILM: FIN %d" % Engine.get_process_frames())
	var into := (useful - start) / 60.0
	say(
		(
			"UTILE images %d à %d, soit %.2f s à %.2f s dans le fichier"
			% [useful, useful + length, into, into + length / 60.0]
		)
	)
