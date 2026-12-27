extends SceneTree
## Preuve de `water_stir.gd` (spec 032, règles 2 à 6, 9 et 10), sur des trajets écrits, sans fenêtre :
##   godot --headless --path godot --script res://landscape/water_stir_proof.gd
## Banc d'image (carte graphique, jeton de fenêtre) : une nappe, un corps simulé, la carte relue et
## comparée à la formule d'ici :
##   godot --path godot --fixed-fps 60 --resolution 1920x1080 --script res://landscape/water_stir_proof.gd
##     -- --view=<dossier>
## Verdict : « WATER-STIR: PASS » ou « WATER-STIR: FAIL ».

const WaterStir := preload("water_stir.gd")
const Burst := preload("water_stir_burst.gd")
const G := 9.81
const TICK := 1.0 / 60.0
const HIP := 0.5
const DRAFT := 0.42

const POND := """shader_type spatial;
render_mode cull_disabled;
#include "res://landscape/shaders/water_stir.gdshaderinc"
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float foot = length(fwidth(world.xz));
	vec4 stirred = water_stirred(world.xz, foot);
	vec2 lean = stirred.xy;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(lean.x, 1.0, lean.y)), 0.0)).xyz);
	float froth = stir_froth(world.xz, stirred.z, foot);
	ALBEDO = mix(vec3(0.012, 0.022, 0.018) * stir_light(stirred.w, 0.8), vec3(0.8), froth);
	ROUGHNESS = mix(0.04, 0.8, froth);
	SPECULAR = 0.5;
}
"""


## Le reflet de mouvement qu'un corps du jeu porte (`locomotion/motor.gd`), sans le pont.
class Motor:
	var position := Vector2.ZERO
	var heading := PI / 2.0
	var speed := 0.0
	var height := 0.0
	var rise := 0.0
	var swimming := false
	var draft := DRAFT
	var mass := 15.0


class Plan:
	var hip_height := HIP


class Rig:
	signal footfall(at: Vector3, normal: Vector3, yaw: float, radius: float)


class Body:
	extends Node3D
	var motor := Motor.new()
	var plan := Plan.new()
	var rig := Rig.new()


## À la place de la gerbe : ce qui lui est demandé.
class Bursts:
	extends Node3D
	var asked: Array[float] = []

	func burst(_at: Vector3, force: float, _tune := Callable()) -> void:
		asked.append(force)


var _failed := 0
var _stir: WaterStir
var _body: Body
var _heard: Array[Dictionary] = []
var _bursts: Bursts
var _walked := 0.0
var _legs := 0
## Tous les événements vus vivre, gardés pour les compter.
var _born := {}
## Le lac : niveau 0 tant que le sol est dessous (contrat de `level`), fond en pente de 15 %, plat à 3 m.
var _dry := false
var _shore := 0.0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var folder := ""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--view"):
			folder = argument.get_slice("=", 1) if "=" in argument else "user://water-stir"
	if folder.is_empty():
		_events()
		_waves()
		_splash()
		_plunge()
		_wake_white()
		_flight()
		_silence()
		_edge()
		_asleep()
		_night()
	else:
		await _view(folder)
	print("WATER-STIR: %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(0 if _failed == 0 else 1)


func _expect(good: bool, what: String) -> void:
	print("  %s : %s" % ["ok" if good else "RATÉ", what])
	if not good:
		_failed += 1


# --- Le corps simulé ---


func _bed(x: float) -> float:
	return -clampf(0.15 * (x - _shore), -3.0, 3.0)


func _level(at: Vector2) -> float:
	return -INF if _dry or _bed(at.x) > 0.0 else 0.0


func _fresh(x: float) -> void:
	if _stir != null:
		_stir.free()
		_body.free()
	_heard = []
	_bursts = Bursts.new()
	_stir = WaterStir.new()
	_stir.splash.free()
	_stir.splash = _bursts
	_stir.level = _level
	_shore = 0.0
	_dry = false
	_walked = 0.0
	_born = {}
	root.add_child(_stir)
	_body = _new_body(x)
	_stir.add_body(_body)
	_stir.touched.connect(_hear)


func _new_body(x: float) -> Body:
	var body := Body.new()
	root.add_child(body)
	body.motor.position = Vector2(x, 0.0)
	_settle(body)
	return body


func _hear(kind: StringName, at: Vector3, force: float, body: Node3D) -> void:
	_heard.append({"kind": kind, "at": at, "force": force, "mass": body.motor.mass})


func _count(kind: StringName) -> int:
	return _heard.filter(func(one: Dictionary) -> bool: return one.kind == kind).size()


## Le corps au sol ou à flot, comme `walker.rs` : `height` est celle des pieds.
func _settle(body: Body) -> void:
	var able := body.motor
	var bed := _bed(able.position.x)
	able.swimming = _level(able.position) - bed > able.draft
	able.height = maxf(bed, -able.draft) if able.swimming else bed
	able.rise = 0.0


## Avance à plat pendant `seconds`, pas et nage compris ; quatre appuis par foulée de 1,8 hanche.
func _go(speed: float, seconds: float) -> void:
	var able := _body.motor
	for i in roundi(seconds / TICK):
		able.speed = speed
		able.position += Vector2(sin(able.heading), cos(able.heading)) * speed * TICK
		_settle(_body)
		_walked += speed * TICK
		if _walked > 1.8 * HIP / 4.0 and not able.swimming:
			_walked = 0.0
			_legs += 1
			var foot := able.position + Vector2(0.2 if _legs % 4 < 2 else -0.2, 0.08 if _legs % 2 else -0.08)
			_body.rig.footfall.emit(Vector3(foot.x, _bed(foot.x), foot.y), Vector3.UP, 0.0, 0.03)
		_stir.follow(able.position, TICK)
		for stir: Object in _stir._stirs:
			_born[stir] = true


## Saut : le corps part de `from` m au-dessus de l'eau et tombe ; au contact, sa vitesse est mangée.
func _jump(flat: float, up: float, from := 0.0) -> void:
	var able := _body.motor
	able.height = maxf(able.height, 0.0) + from
	able.rise = up
	able.speed = flat
	able.swimming = false
	while true:
		able.rise -= G * TICK
		able.height += able.rise * TICK
		able.position.x += flat * TICK
		var low := maxf(_bed(able.position.x), -able.draft)
		if able.height <= low:
			able.speed = flat * 0.3
			_settle(_body)
			_stir.follow(able.position, TICK)
			return
		_stir.follow(able.position, TICK)


# --- Règle 2 : un appui, un événement ---


func _events() -> void:
	print("Règle 2, un appui = un événement")
	_fresh(5.0)
	_dry = false
	_go(0.0, 0.5)
	_heard.clear()
	_body.motor.swimming = false
	_body.rig.footfall.emit(Vector3(5.0, -0.014, 0.0), Vector3.UP, 0.0, 0.03)
	_expect(_count(&"step") == 0, "un pied à 14 mm sous la surface ne compte pas")
	_body.rig.footfall.emit(Vector3(5.0, -0.016, 0.0), Vector3.UP, 0.0, 0.03)
	_expect(_count(&"step") == 1 and _heard[0].at.y == 0.0, "à 16 mm il compte, et `at` est à la surface")
	_fresh(6.0)
	_go(0.7, 4.0)
	_heard.clear()
	var rings := _born.size()
	_go(0.7, 10.0)
	rings = _born.size() - rings
	_expect(absi(rings - 80) <= 1, "nage à 0,7 m/s : %d ronds en 10 s (80)" % rings)
	_expect(absi(_count(&"stroke") - 20) <= 1, "et le signal `stroke` une fois sur quatre : %d (20)" % _count(&"stroke"))
	_expect(_stir._stirs.size() <= WaterStir.MOST, "%d événements vivants, 64 au plus" % _stir._stirs.size())
	rings = _born.size()
	_go(0.1, 12.0)
	rings = _born.size() - rings
	_expect(absi(rings - 10) <= 1, "à l'arrêt : %d ronds en 12 s (10)" % rings)
	# Flotter juste moins qu'un rond d'arrêt, puis partir : rien à rattraper.
	_fresh(9.0)
	_go(0.0, 1.5)
	var held: Object = _stir._bodies[_body]
	while held.stroke < 1.1:
		_go(0.0, TICK)
	_heard.clear()
	rings = _stir._stirs.size()
	_go(0.9, TICK)
	rings = _stir._stirs.size() - rings
	_expect(rings == 1 and _count(&"stroke") <= 1, "flotter 1,1 s puis nager : %d rond (1), %d `stroke` (1 au plus) à la première image" % [rings, _count(&"stroke")])
	# Un galop dans l'eau basse : bien plus de 64 appuis dans la vie d'une onde.
	_fresh(1.0)
	_body.motor.heading = 0.0
	_go(1.0, 0.5)
	var worst := 0.0
	var step := 0.0
	var before := {}
	for i in 600:
		_go(4.5, TICK)
		var now := {}
		for stir: Object in _stir._stirs:
			now[stir] = stir.weight()
		for stir: Object in before:
			var last: float = before[stir]
			var left: float = now.get(stir, 0.0)
			step = maxf(step, last - left)
			if not now.has(stir):
				worst = maxf(worst, last)
		before = now
	_expect(_stir._stirs.size() == WaterStir.MOST, "galop à 4,5 m/s : la liste est pleine (%d)" % _stir._stirs.size())
	_expect(worst < 0.12 and step < 0.12, "le plus vieux part en fondu : il lui restait %.2f, plus grand pas %.2f" % [worst, step])


# --- Règle 3 : la loi des ondes ---


## La même formule que `WaterStir.SOURCE`, une onde et son quart de tour : la longueur du vecteur est
## l'enveloppe exacte. La carte relue est comparée à celle-ci dans `--view`.
func _wave(at: Vector2, table: PackedFloat32Array) -> Vector4:
	var pitch := WaterStir.SIZE / WaterStir.RES
	var lean := Vector4.ZERO
	for i in range(0, table.size(), 8):
		var off := at - Vector2(table[i], table[i + 1])
		var r := off.length() + 0.02
		var t := table[i + 2]
		var phase := G * t * t / (4.0 * r)
		var k := phase / r
		if phase < 0.5 or k * pitch > 2.1:
			continue
		var ka := k * table[i + 3]
		var damp := 0.5 * t * k * sqrt(1e-6 * G * t / (4.0 * r))
		var tall := table[i + 4] * pow(table[i + 3], 2.0) * G * t * t / (5.657 * r * r * r) * exp(-0.25 * ka * ka - damp)
		tall *= smoothstep(0.5, 1.5, phase) * smoothstep(2.1, 1.3, k * pitch)
		var over := (ka * ka - 3.0) / r
		var way := off / r * tall
		var slope := k * sin(phase) + cos(phase) * over
		var quarter := k * cos(phase) - sin(phase) * over
		lean -= Vector4(way.x * slope, way.y * slope, way.x * quarter, way.y * quarter)
	return lean


## Demi-angle du sillage d'une nage : à chaque distance derrière le corps, le bord est la caustique,
## là où l'enveloppe tombe à 0,66 de sa crête la plus au large (rapport Ai(0) / Ai max) ; puis la
## pente de la droite qui passe par ces bords. Mesuré jusqu'à 3,4 s de nage derrière lui : le bord y est
## fait de ronds d'au plus 5,1 s, encore à plein poids ; plus loin commence le bout du sillage.
func _wake(speed: float) -> float:
	_fresh(-1.0)
	_shore = -40.0
	_settle(_body)
	_go(speed, 10.0)
	var table: PackedFloat32Array = _stir._table()
	var bow: Vector2 = _body.motor.position + Vector2(0.5 * HIP, 0.0) - _stir.center
	var spots: Array[Vector2] = []
	var x := 0.8
	while x < 3.4 * speed:
		var tall := PackedFloat32Array()
		for j in int((0.7 * x + 0.3) / 0.01):
			tall.append(_wave(bow + Vector2(-x, j * 0.01), table).length())
		var most := 0.0
		for one in tall:
			most = maxf(most, one)
		var j := tall.size() - 2
		while j > 1 and not (tall[j] > tall[j - 1] and tall[j] >= tall[j + 1] and tall[j] > 0.25 * most):
			j -= 1
		var crest := tall[j]
		while j < tall.size() - 1 and tall[j] > 0.66 * crest:
			j += 1
		var share := inverse_lerp(tall[j - 1], tall[j], 0.66 * crest)
		spots.append(Vector2(x, (j - 1 + share) * 0.01))
		x += 0.05
	var middle := Vector2.ZERO
	for spot in spots:
		middle += spot / spots.size()
	var up := 0.0
	var wide := 0.0
	for spot in spots:
		up += (spot.x - middle.x) * (spot.y - middle.y)
		wide += pow(spot.x - middle.x, 2.0)
	return rad_to_deg(atan(up / wide))


func _waves() -> void:
	print("Règle 3, la vraie loi des ondes")
	for speed: float in [0.7, 0.9, 1.1]:
		var angle := _wake(speed)
		_expect(angle >= 19.0 and angle <= 20.0, "nage à %.1f m/s : demi-angle du sillage %.2f° (19 à 20)" % [speed, angle])
	# Un rond dont le train est centré sur 10 cm : on suit une crête, puis l'enveloppe.
	var ring := PackedFloat32Array([0.0, 0.0, 0.0, 0.05, 0.01, 0.0, 0.0, 0.0])
	var k := TAU / 0.1
	var at := [_ring(ring, 6.0, k), _ring(ring, 6.1, k)]
	var phase := (float(at[1].x) - float(at[0].x)) / 0.1
	_expect(absf(phase - 0.4) < 0.02, "un rond de 10 cm avance à %.2f m/s (0,40)" % phase)
	var train := _train(ring, 6.0, k) - _train(ring, 4.0, k)
	_expect(absf(train / 2.0 - 0.2) < 0.015, "son train avance à %.2f m/s (0,20)" % (train / 2.0))
	_expect(_train(ring, 6.0, TAU / 0.4) > 1.8 * _train(ring, 6.0, k), "les longues devancent les courtes")


## La crête de pente la plus proche de l'endroit où l'onde de nombre `k` passe à `t`. On la suit d'un
## instant à l'autre : elle avance de moins d'une longueur d'onde.
func _ring(ring: PackedFloat32Array, t: float, k: float) -> Vector2:
	var hope := 0.5 * 6.05 * sqrt(G / k) + (t - 6.05) * sqrt(G / k)
	ring[2] = t
	var best := Vector2(-1.0, 0.0)
	var r := hope - 0.05
	while r < hope + 0.05:
		var tall := -_wave(Vector2(r, 0.0), ring).x
		if best.x < 0.0 or tall > best.y:
			best = Vector2(r, tall)
		r += 0.0005
	return best


## La distance où passe, à `t`, l'onde de nombre `k` : là où les crêtes sont à 2π/k l'une de l'autre.
func _train(ring: PackedFloat32Array, t: float, k: float) -> float:
	ring[2] = t
	var last := Vector2.ZERO
	var r := 0.4
	var turned := 0.0
	while r < 8.0:
		var one := _wave(Vector2(r, 0.0), ring)
		var now := Vector2(one.x, one.z)
		if last != Vector2.ZERO and now.length() > 1e-12:
			turned = absf(last.angle_to(now)) / 0.002
			if turned < k:
				return r
		last = now
		r += 0.002
	return INF


# --- Règle 4 : la gerbe ---


## Hauteurs atteintes par les gouttes de `splash.gd`, tirées avec la loi d'émission du moteur.
func _drops(force: float, size := 1.0) -> Vector2:
	var rng := RandomNumberGenerator.new()
	rng.seed = 32
	var sum := 0.0
	var worst := 0.0
	for i in 60:
		var top := 0.0
		for jet: Array in [
			[80.0 + 620.0 * force, 0.08 + 0.14 * force, 26.0, 1.4 + 2.4 * force],
			[60.0 + 500.0 * force, 0.16 + 0.24 * force, 62.0, 1.0 + 1.7 * force],
			[40.0 + 260.0 * force, 0.10 + 0.20 * force, 50.0, 0.7 + 1.3 * force],
		]:
			for j in roundi(int(jet[0]) * pow(size, 1.5)):
				var from: float = size * jet[1] * rng.randf_range(-1.0, 1.0) * rng.randf()
				var up: float = sqrt(size) * jet[3] * rng.randf_range(0.35, 1.0)
				up *= cos(deg_to_rad(rng.randf_range(-1.0, 1.0) * jet[2])) * cos(deg_to_rad(rng.randf_range(-1.0, 1.0) * jet[2]))
				top = maxf(top, from + up * up / (2.0 * G))
		sum += top / 60.0
		worst = maxf(worst, top)
	return Vector2(sum, worst)


func _splash() -> void:
	print("Règle 4, la gerbe suit la vitesse d'entrée")
	_fresh(-0.8)
	_go(0.8, 6.0)
	_expect(_count(&"enter") == 1 and _bursts.asked.is_empty(), "au pas (0,8 m/s) : une entrée, aucune gerbe")
	_fresh(-1.5)
	_go(2.4, 1.5)
	var ran: float = _bursts.asked[0] if _bursts.asked.size() == 1 else 0.0
	var tall := _drops(ran)
	_expect(ran > 0.0 and tall.x >= 0.1 and tall.x <= 0.2, "en courant (2,4 m/s) : force %.2f, %.2f m en moyenne, %.2f au pire (0,1 à 0,2)" % [ran, tall.x, tall.y])
	# Une chute dont la vitesse au contact est `fall` : la force doit venir de l'image d'avant.
	for case: Array in [[3.0, 0.4], [5.0, 1.2], [8.0, 1.2]]:
		_fresh(12.0)
		# Tenu en l'air le temps que la pose soit finie, puis lâché.
		var from: float = case[0] * case[0] / (2.0 * G)
		_body.motor.height = from
		_body.motor.swimming = false
		for i in 30:
			_stir.follow(_body.motor.position, TICK)
		_body.motor.height = 0.0
		_jump(0.0, 0.0, from)
		var force: float = _bursts.asked[0] if not _bursts.asked.is_empty() else 0.0
		tall = _drops(force)
		var most: float = minf(case[1], case[0] * case[0] / (2.0 * G))
		_expect(force > 0.0 and tall.y <= most + 0.01, "chute à %.0f m/s : force %.2f, %.2f m en moyenne, %.2f au pire (%.2f au plus)" % [case[0], force, tall.x, tall.y, most])
	_expect(WaterStir.burst_of(0.0, -4.0) > WaterStir.burst_of(4.0, 0.0), "à vitesse égale, tomber éclabousse plus que courir")
	_small()


## Le même saut pour un petit corps : la gerbe réglée par `_burst`, lue sur les émetteurs eux-mêmes.
func _small() -> void:
	for case: Array in [[0.38, 1.2, 0.0], [0.38, 2.4, 0.0], [0.38, 0.0, -3.0], [3.0, 2.4, 0.0], [15.0, 2.4, 0.0], [200.0, 0.0, -8.0]]:
		var stir := WaterStir.new()
		root.add_child(stir)
		var able := Motor.new()
		able.mass = case[0]
		# Seule la gerbe de `splash.gd` est mesurée ici ; la nappe l'est dans `_plunge`.
		stir._burst(Vector3.ZERO, Vector2(case[1], case[2]), able)
		var size := WaterStir.size_of(case[0])
		var force := WaterStir.burst_of(case[1], case[2], size)
		var tall := _drops(force, size) if force > 0.0 else Vector2.ZERO
		var pace := Vector2(case[1], case[2]).length()
		var count := 0
		var fast := 0.0
		for drops: CPUParticles3D in stir.splash.get_children():
			count += drops.amount
			fast = maxf(fast, drops.initial_velocity_max)
		var good := stir.splash.get_child_count() == 3 and tall.y <= pace * pace / (2.0 * G) + 0.01
		good = good and is_equal_approx(fast, sqrt(size) * (1.4 + 2.4 * force))
		if case[0] < 1.0:
			good = good and tall.y < 0.15
		_expect(good, "%.2f kg à %.1f m/s : %d gouttes, %.2f m en moyenne, %.2f au pire (v²/2g %.2f)" % [case[0], pace, count, tall.x, tall.y, pace * pace / (2.0 * G)])
		stir.free()


# --- Les grandes chutes (lot 2) ---


## La loi de `water_stir_burst.gd`, puis une vraie chute : force du signal, nappe, colonne, ronds des gouttes.
func _plunge() -> void:
	print("Lot 2, les grandes chutes")
	print("  kg    m  | force | nappe (part, m) | colonne (m)")
	var last := 0.0
	var good := true
	for mass: float in [4.0, 15.0, 80.0, 230.0]:
		var before := 0.0
		for fall: float in [1.0, 5.0, 15.0]:
			var rise := sqrt(2.0 * G * fall)
			var force := clampf(rise / 5.0, 0.05, 1.0) + Burst.over(Burst.energy(mass, 0.0, rise))
			var crown := Burst.crown(mass, 0.0, rise)
			var column := Burst.column(mass, 0.0, rise)
			print("  %3d  %3d  | %.2f  | %.2f  %.2f      | %.2f" % [mass, fall, force, Burst.sheet(mass, 0.0, rise), crown, column])
			good = good and force >= before and force <= 2.0 and crown <= fall and column <= fall
			before = force
		good = good and before >= last
		last = before
	_expect(good, "la force monte avec la masse et la hauteur, 2 au plus ; rien ne dépasse v²/2g")
	_expect(is_equal_approx(last, 2.0) and Burst.over(Burst.energy(4.0, 0.0, 17.15)) == 0.0, "230 kg de 15 m : %.2f ; 4 kg n'y gagne rien" % last)
	_expect(Burst.sheet(15.0, 2.4, 0.0) == 0.0 and Burst.sheet(230.0, 3.2, 0.0) == 0.0 and Burst.sheet(4.0, 0.0, 4.43) == 0.0, "entrer en marchant, ou un petit corps d'un mètre : la gerbe d'avant, seule")
	for on: bool in [true, false]:
		_fresh(12.0)
		_stir.burst.enabled = on
		_body.motor.mass = 230.0
		_body.motor.height = 15.0
		_body.motor.swimming = false
		for i in 30:
			_stir.follow(_body.motor.position, TICK)
		_body.motor.height = 0.0
		_jump(0.0, 0.0, 15.0)
		var enters := _heard.filter(func(one: Dictionary) -> bool: return one.kind == &"enter")
		var force: float = enters[0].force if enters.size() == 1 else 0.0
		var plumes: int = _stir.burst.get_child_count()
		if not on:
			_expect(is_equal_approx(force, 1.0) and plumes == 0 and _stir._falls.is_empty(), "`--water-burst=off` : force %.2f, %d nappe" % [force, plumes])
			continue
		_expect(force > 1.9 and force <= 2.0 and plumes == 1, "230 kg de 15 m : une entrée, force %.2f, %d nappe" % [force, plumes])
		var due: int = _stir._falls.size()
		_expect(due >= 6 and due <= Burst.RINGS, "%d ronds de gouttes attendus" % due)
		_body.motor.swimming = true
		_born = {}
		_go(0.0, 4.0)
		var rings := _born.keys().filter(func(one: Object) -> bool: return one.life < WaterStir.LIFE).size()
		_expect(rings == due and _stir._falls.is_empty(), "%d gouttes ont fait leur rond" % rings)
		_go(0.0, 3.0)
		_expect(_stir.burst.get_child_count() == 0, "7 s après : plus rien en l'air ni sur l'eau")


## L'eau blanchie derrière un corps qui nage vite, et rien derrière un corps lent.
func _wake_white() -> void:
	print("Lot 2, le sillage vu de dos")
	for case: Array in [[0.7, false], [2.4, true]]:
		_fresh(20.0)
		_go(case[0], 4.0)
		var white := 0.0
		var table: PackedFloat32Array = _stir._table()
		for i in range(0, table.size(), 8):
			white = maxf(white, table[i + 5])
		_expect((white > 0.1) == case[1] and white <= WaterStir.FROTH, "nage à %.1f m/s : écume %.2f au plus" % [case[0], white])


# --- Règle 5 : pas d'onde sans contact ---


func _flight() -> void:
	print("Règle 5, un corps qui survole ne remue rien")
	_fresh(5.0)
	_body.motor.height = 0.10
	_body.motor.swimming = false
	for i in 300:
		_body.motor.speed = 8.0
		_body.motor.position.x += 8.0 * TICK
		_stir.follow(_body.motor.position, TICK)
	_expect(_heard.is_empty() and _stir._stirs.is_empty() and _stir.sent == 0, "5 s à 10 cm de l'eau, à 8 m/s : rien")
	_expect(_stir.awake, "mais la nappe est prête : le corps est à moins de 15 m")


# --- Règle 9 : recentrage, voyage, mort, corps changé ---


func _silence() -> void:
	print("Règle 9 et demande de dir-son, rien à l'arrivée")
	_fresh(6.0)
	_go(0.0, 3.0)
	_expect(_count(&"enter") == 0, "posé dans l'eau : aucune entrée")
	_go(0.7, 5.0)
	_heard.clear()
	var before: PackedFloat32Array = _stir._table()
	var shift := Vector2(1536.0, -3072.0)
	_shore -= shift.x
	_body.motor.position -= shift
	_stir.recentre(shift)
	_stir.follow(_body.motor.position, 0.0)
	var moved := 0.0
	var after: PackedFloat32Array = _stir._table()
	for i in before.size():
		moved = maxf(moved, absf(before[i] - after[i]))
	_expect(before.size() == after.size() and moved < 1e-3, "recentrage de 1 536 m en nageant : l'onde bouge de %.4f m" % moved)
	_go(0.7, 1.0)
	_expect(_count(&"enter") + _count(&"leave") == 0 and absi(_count(&"stroke") - 2) <= 1, "et la nage continue, sans entrée ni sortie")
	# Voyage de l'eau à l'eau, annoncé puis non annoncé.
	for told: bool in [true, false]:
		_heard.clear()
		_bursts.asked.clear()
		_body.motor.position.x += 300.0
		if told:
			_stir.clear()
		_settle(_body)
		_stir.follow(_body.motor.position, TICK)
		var left := _stir._stirs.filter(func(stir: Object) -> bool: return stir.at.distance_to(_stir.center) < 20.0)
		_go(0.0, 0.3)
		_expect(_heard.is_empty() and _bursts.asked.is_empty() and left.is_empty(), "voyage %s : ni signal, ni gerbe, ni onde" % ("annoncé" if told else "sans `clear`"))
	# De la terre à l'eau, puis reprise : `move_to` refait `motor`.
	_heard.clear()
	_body.motor = Motor.new()
	_body.motor.position = Vector2(_shore + 9.0, 0.0)
	_settle(_body)
	_stir.clear()
	_go(0.0, 2.0)
	_expect(_count(&"enter") == 0 and _bursts.asked.is_empty(), "mort et reprise dans l'eau : aucune entrée")
	_stir.remove_body(_body)
	_body.queue_free()
	_body = _new_body(_shore + 9.0)
	_heard.clear()
	_stir.add_body(_body)
	_go(0.0, 0.3)
	_expect(_heard.is_empty(), "corps changé dans l'eau : rien")
	# Le lac se charge après l'arrivée, puis s'en va.
	_fresh(9.0)
	_dry = true
	_body.motor.height = -0.4
	_stir.follow(_body.motor.position, TICK)
	for i in 60:
		_stir.follow(_body.motor.position, TICK)
	_dry = false
	_stir.follow(_body.motor.position, TICK)
	_dry = true
	_stir.follow(_body.motor.position, TICK)
	_expect(_heard.is_empty(), "une nappe qui apparaît ou disparaît sous un corps immobile : rien")


# --- Une entrée et une sortie par passage ---


func _edge() -> void:
	print("Demande de dir-son, une fois par passage")
	_fresh(-0.8)
	_go(1.2, 6.0)
	_go(0.0, 2.0)
	_expect(_count(&"enter") == 1 and _count(&"leave") == 0, "entrer en marchant : une entrée")
	var first: Dictionary = _heard.filter(func(one: Dictionary) -> bool: return one.kind == &"enter")[0]
	_expect(first.at.y == 0.0 and absf(first.force - 1.2 / 5.0) < 0.01 and first.mass == 15.0, "`at` à la surface, force %.2f pour 1,2 m/s, masse par `body.motor.mass`" % first.force)
	_heard.clear()
	var at := _body.motor.height
	for i in 600:
		_body.motor.height = at + 0.15 * sin(i * 0.1)
		_stir.follow(_body.motor.position, TICK)
	_expect(_count(&"enter") + _count(&"leave") == 0, "10 s à flot, à ballotter de 15 cm : rien")
	_settle(_body)
	_body.motor.heading = -PI / 2.0
	_go(1.2, 8.0)
	_expect(_count(&"leave") == 1 and _count(&"enter") == 0, "ressortir : une sortie")
	# Au bord : les pieds passent de 3 cm sous l'eau à 3 cm au-dessus, dix secondes durant.
	_fresh(0.0)
	_go(0.0, 0.5)
	_heard.clear()
	for i in 600:
		_body.motor.height = 0.03 * sin(i * 0.15)
		_stir.follow(_body.motor.position, TICK)
	_expect(_count(&"enter") + _count(&"leave") == 0, "10 s à osciller de 3 cm au bord : rien")
	for i in 600:
		_body.motor.height = -0.05 + 0.045 * sin(i * 0.15)
		_stir.follow(_body.motor.position, TICK)
	_expect(_count(&"enter") <= 1 and _count(&"leave") == 0, "10 s à osciller sur le seuil d'entrée : %d entrée" % _count(&"enter"))
	# Un bond hors de l'eau est un vrai passage : une sortie, une entrée.
	_fresh(12.0)
	_go(0.0, 1.0)
	_heard.clear()
	_body.motor.height = -0.02
	_stir.follow(_body.motor.position, TICK)
	_jump(1.5, 3.0)
	_go(0.0, 0.5)
	_expect(_count(&"leave") == 1 and _count(&"enter") == 1, "un bond hors de l'eau : une sortie, une entrée")


# --- Règle 6 : au sec, rien ---


func _asleep() -> void:
	print("Règle 6, aucun envoi au sec")
	_fresh(-30.0)
	_go(3.0, 9.0)
	_expect(_stir.sent == 0 and not _stir.awake and _heard.is_empty(), "9 s de course au sec : 0 envoi, nappe endormie")
	_body.motor.height = 20.0
	_body.motor.position.x = 8.0
	_stir.follow(_body.motor.position, TICK)
	_expect(not _stir.awake, "à 20 m au-dessus de l'eau : nappe endormie")
	_fresh(-0.8)
	_go(1.2, 3.0)
	_expect(_stir.sent > 0, "dans l'eau : %d envois en 3 s" % _stir.sent)
	_body.motor.heading = -PI / 2.0
	_go(1.2, 5.0)
	_go(0.0, 10.0)
	var done: int = _stir.sent
	_go(0.0, 5.0)
	_expect(_stir.sent == done and not _stir.awake, "ressorti depuis 10 s : plus aucun envoi")


# --- Règle 10 : la nuit ---


func _night() -> void:
	print("Règle 10, la gerbe ne luit pas la nuit")
	var stir := WaterStir.new()
	root.add_child(stir)
	stir.daylight = 0.02
	var drop: StandardMaterial3D = stir.splash._drop.material
	var spray: StandardMaterial3D = stir.splash._spray.material
	var glow := maxf(drop.emission_energy_multiplier, spray.emission_energy_multiplier)
	_expect(is_equal_approx(glow, 0.02), "ciel à 2 %% : lueur propre des gouttes à %.0f %%" % (glow * 100.0))
	stir.free()


# --- Le banc d'image ---


var _seen := PackedByteArray()
var _camera: Camera3D
var _dolls: Array[Node3D] = []


func _view(folder: String) -> void:
	folder = folder.trim_suffix("/")
	DirAccess.make_dir_recursive_absolute(folder)
	_scene()
	# Un rond : une goutte de 24 cm, vue 2 s après.
	_stage(8.0)
	_stir._push(_body.motor.position, 0.12, 0.05)
	_doll(false)
	await _roll(2.0, 0.0)
	await _shoot(folder + "/1-rond.png", Vector3(0.0, 1.5, 3.2), Vector3.ZERO)
	# Un pas : il marche dans 25 cm d'eau.
	_stage(0.5)
	_shore = -1.2
	_body.motor.heading = 0.0
	_doll(true)
	await _roll(4.0, 1.2)
	await _shoot(folder + "/2-pas.png", Vector3(-3.2, 1.5, 0.6), Vector3(0.0, 0.1, -0.6))
	# Une nage, de près, de haut et à 10 m.
	_stage(8.0)
	_body.motor.heading = 0.0
	await _roll(8.0, 0.9)
	await _shoot(folder + "/3-nage.png", Vector3(-2.8, 1.7, 1.6), Vector3(0.0, 0.0, -0.9))
	await _shoot(folder + "/3-nage-haut.png", Vector3(0.01, 9.0, -2.5), Vector3(0.0, 0.0, -2.5))
	await _shoot(folder + "/3-nage-10m.png", Vector3(-8.0, 3.0, 5.0), Vector3(0.0, 0.0, -1.0))
	await _compare()
	# Une entrée en courant, 0,2 s puis 1 s après le contact.
	_stage(-2.6)
	_shore = 0.0
	while _count(&"enter") == 0 and _body.motor.position.x < 4.0:
		await _roll(TICK, 2.4)
	await _roll(0.2, 2.4)
	await _shoot(folder + "/4-entree.png", Vector3(0.4, 1.0, 3.0), Vector3(-0.2, 0.1, 0.0))
	await _roll(0.8, 2.4)
	await _shoot(folder + "/4-entree-1s.png", Vector3(-0.8, 1.5, 3.4), Vector3(-0.8, 0.0, 0.0))
	# Une chute de 15 m, 230 kg, du contact à l'écume, puis la nage rapide vue de dos.
	_stage(8.0)
	_body.motor.mass = 230.0
	_doll(false)
	_jump(0.0, 0.0, 15.0)
	var shown := 0.0
	for after: float in [0.1, 0.3, 0.55, 0.9, 1.3, 2.5]:
		await _roll(after - shown, 0.0)
		shown = after
		await _shoot(folder + "/5-chute-%.2f.png" % after, Vector3(-6.0, 1.8, 3.0), Vector3(0.0, 1.0, 0.0))
		await _shoot(folder + "/5-pres-%.2f.png" % after, Vector3(-3.0, 1.1, 1.6), Vector3(0.0, 0.8, 0.0))
	# Une petite chute reste petite : 15 kg de 2,5 m.
	_stage(8.0)
	_doll(false)
	_jump(0.0, 0.0, 2.5)
	await _roll(0.15, 0.0)
	await _shoot(folder + "/5-petite-0.15.png", Vector3(-3.0, 1.1, 1.6), Vector3(0.0, 0.4, 0.0))
	await _roll(0.2, 0.0)
	await _shoot(folder + "/5-petite-0.35.png", Vector3(-3.0, 1.1, 1.6), Vector3(0.0, 0.4, 0.0))
	_stage(8.0)
	_body.motor.heading = 0.0
	await _roll(5.0, 2.4)
	await _shoot(folder + "/6-dos.png", Vector3(0.0, 2.4, -4.6), Vector3(0.0, 0.2, -0.6))
	await _shoot(folder + "/6-flanc.png", Vector3(-4.6, 2.4, 0.0), Vector3(0.0, 0.2, 0.0))
	_essay()
	await process_frame
	await process_frame
	await _keep_map(folder + "/carte")
	_expect(_stir.sent > 0, "%d envois à la carte graphique" % _stir.sent)


func _scene() -> void:
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(0.20, 0.36, 0.62)
	sky.sky_horizon_color = Color(0.80, 0.84, 0.86)
	sky.ground_horizon_color = Color(0.20, 0.24, 0.18)
	sky.ground_bottom_color = Color(0.05, 0.07, 0.05)
	sky.sky_curve = 0.25
	var around := Environment.new()
	around.background_mode = Environment.BG_SKY
	around.sky = Sky.new()
	around.sky.sky_material = sky
	around.tonemap_mode = Environment.TONE_MAPPER_AGX
	var world := WorldEnvironment.new()
	world.environment = around
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-28.0, 140.0, 0.0)
	root.add_child(sun)
	_camera = Camera3D.new()
	_camera.fov = 50.0
	root.add_child(_camera)
	_fresh(8.0)
	# La vraie gerbe, cette fois.
	_bursts.free()
	_stir.splash = WaterStir.Splash.new()
	_stir.add_child(_stir.splash)
	var matter := ShaderMaterial.new()
	matter.shader = Shader.new()
	matter.shader.code = POND
	_stir.bind(matter)
	var sheet := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400.0, 400.0)
	sheet.mesh = plane
	sheet.material_override = matter
	root.add_child(sheet)
	for part: Array in [
		[Vector3(0.0, 0.52, 0.0), Vector3(0.13, 0.16, 0.36)],
		[Vector3(0.0, 0.72, 0.45), Vector3(0.08, 0.09, 0.15)],
		[Vector3(0.10, 0.2, 0.25), Vector3(0.03, 0.25, 0.03)],
		[Vector3(-0.10, 0.2, 0.25), Vector3(0.03, 0.25, 0.03)],
		[Vector3(0.10, 0.2, -0.25), Vector3(0.03, 0.25, 0.03)],
		[Vector3(-0.10, 0.2, -0.25), Vector3(0.03, 0.25, 0.03)],
	]:
		var lump := MeshInstance3D.new()
		lump.mesh = SphereMesh.new()
		lump.mesh.radius = 1.0
		lump.mesh.height = 2.0
		var hide := StandardMaterial3D.new()
		hide.albedo_color = Color(0.32, 0.22, 0.13)
		lump.material_override = hide
		lump.position = part[0]
		lump.scale = part[1]
		_body.add_child(lump)
		_dolls.append(lump)


func _doll(shown: bool) -> void:
	for lump in _dolls:
		lump.visible = shown


## Une nouvelle prise : l'eau lisse, le corps posé en `x`.
func _stage(x: float) -> void:
	_doll(true)
	_stir.clear()
	_heard.clear()
	_shore = -40.0 if x > 0.0 else 0.0
	_body.motor = Motor.new()
	_body.motor.position = Vector2(x, 0.0)
	_settle(_body)
	_go(0.0, 0.5)


## Le temps réel de l'image et celui du corps vont ensemble (`--fixed-fps 60`).
func _roll(seconds: float, speed: float) -> void:
	for i in maxi(roundi(seconds / TICK), 1):
		_go(speed, TICK)
		await process_frame


## `eye` et `at` depuis le corps, au ras de l'eau. L'eau attend pendant la prise.
func _shoot(path: String, eye: Vector3, at: Vector3) -> void:
	var able := _body.motor
	var here := Vector3(able.position.x, 0.0, able.position.y)
	_body.position = Vector3(able.position.x, able.height, able.position.y)
	_body.rotation.y = able.heading
	_camera.position = here + eye
	var up := Vector3.FORWARD if absf(eye.x - at.x) + absf(eye.z - at.z) < 0.1 else Vector3.UP
	_camera.look_at(here + at, up)
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("  image : " + path)


## La carte relue de la carte graphique, contre la formule d'ici, sur un point sur sept.
func _compare() -> void:
	var table: PackedFloat32Array = _stir._table()
	var map := await _read()
	if map.is_empty():
		_expect(false, "carte relue")
		return
	var pitch := WaterStir.SIZE / WaterStir.RES
	var off := 0.0
	var most := 0.0
	for j in range(0, WaterStir.RES, 7):
		for i in range(0, WaterStir.RES, 7):
			var at := (Vector2(i, j) + Vector2.ONE * 0.5) * pitch - Vector2.ONE * 0.5 * WaterStir.SIZE
			var wave := _wave(at, table)
			var hope := Vector2(wave.x, wave.y)
			hope /= sqrt(1.0 + hope.length_squared() / 0.64)
			hope *= smoothstep(0.99, 0.84, maxf(absf(at.x), absf(at.y)) / (0.5 * WaterStir.SIZE))
			var spot := (j * WaterStir.RES + i) * 8
			var read := Vector2(map.decode_half(spot), map.decode_half(spot + 2))
			off = maxf(off, read.distance_to(hope))
			most = maxf(most, hope.length())
	_expect(most > 0.02 and off < 0.02 * most + 0.001, "carte relue contre la formule : écart %.5f pour des pentes jusqu'à %.3f" % [off, most])


func _read() -> PackedByteArray:
	_seen = PackedByteArray()
	RenderingServer.call_on_render_thread(func() -> void: _seen = _stir._rd.texture_get_data(_stir._map, 0))
	for i in 3:
		await process_frame
	return _seen


## Les trois suites d'appuis de l'essai (`eclaireur/eau-reagit/essai/sillage.js`), dans notre carte.
func _essay() -> void:
	_stir.clear()
	_stir.remove_body(_body)
	_stir.follow(Vector2.ZERO, 0.0)


func _keep_map(path: String) -> void:
	var takes := {"goutte": [], "marche": [], "nage": []}
	takes.goutte.append([Vector2.ZERO, 0.12, 0.05, 2.0])
	for i in 24:
		takes.marche.append([Vector2(-4.0 + 1.82 * i * 0.17, 0.14 if i % 2 else -0.14), 0.05, 0.03, 4.0 - i * 0.17])
	for i in range(8, 72):
		takes.nage.append([Vector2(-4.5 + 0.7 * i * 0.125, 0.06 if i % 2 else -0.06), 0.14, 0.025, 9.0 - i * 0.125])
	for title: String in takes:
		_stir._stirs.clear()
		for one: Array in takes[title]:
			_stir._push(one[0], one[1], one[2], one[3])
		_stir.follow(Vector2.ZERO, 0.0)
		await process_frame
		var map := await _read()
		if map.is_empty():
			continue
		var tones := PackedFloat32Array()
		for i in WaterStir.RES * WaterStir.RES:
			tones.append(-map.decode_half(i * 4) * 0.6 - map.decode_half(i * 4 + 2) * 0.8)
		var order := tones.duplicate()
		for i in order.size():
			order[i] = absf(order[i])
		order.sort()
		var most := maxf(order[int(order.size() * 0.997)], 1e-6)
		var image := Image.create(WaterStir.RES, WaterStir.RES, false, Image.FORMAT_L8)
		for i in tones.size():
			var tone := clampf(0.5 + 0.43 * tones[i] / most, 0.0, 1.0)
			image.set_pixel(i % WaterStir.RES, i / WaterStir.RES, Color(tone, tone, tone))
		image.save_png("%s-%s.png" % [path, title])
