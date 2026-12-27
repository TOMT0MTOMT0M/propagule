extends SceneTree
## Essai des nuages qui avancent, sans monde (spec 036, étape 2) : un ciel et une eau lisent deux voûtes pendant
## qu'une troisième s'écrit, comme en jeu. À lancer avant de brancher quoi que ce soit : si le moteur
## synchronise mal les textures, c'est ici que cela se voit.
##
##   … --script res://weather/open_clouds_trial.gd -- --minutes=2 --fps=30 --minimise --out=<dossier>
##
## `--fps` : images par seconde au plus (60). `--minimise` : à 25 s, réduit la fenêtre dix secondes, la rouvre, et mesure
## l'image du retour. Voyage à 50 s et gîte de 70 à 100 s, puis de même toutes les deux minutes.
## Écrit au fil de l'eau `<dossier>/trace.txt` et des images. À la fin, relit la voûte montrée et la compare à la
## même calculée d'un bloc. `<dossier>/groupes.csv` dit où les envois sont longs. Rend `CLOUDS-TRIAL: PASS`.
## Les images longues sont comptées, pas mesurées comme un débit.

const Clouds := preload("res://weather/open_clouds.gd")
const Plan := preload("res://weather/open_clouds_plan.gd")
const AIR := """
#include "res://landscape/shaders/atmosphere.gdshaderinc"
#include "res://weather/open_clouds.gdshaderinc"
uniform vec3 sun_dir = vec3(0.0, 0.4, -1.0);
vec3 seen(vec3 ray) {
	ray = normalize(vec3(ray.x, max(ray.y, 0.004), ray.z));
	vec4 cloud = dome_at(ray);
	return sky_light(ray, normalize(sun_dir), 6) * cloud.a + cloud.rgb;
}
"""
const SKY := "shader_type sky;\n%s\nvoid sky() {\n\tCOLOR = seen(EYEDIR) + vec3(0.0001 * sin(TIME));\n}\n"
const WATER := """shader_type spatial;
render_mode unshaded;
%s
varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec3 ray = reflect(normalize(world - CAMERA_POSITION_WORLD), normalize(vec3(sin(world.x) * 0.01, 1.0, 0.0)));
	ALBEDO = seen(ray) * 0.7;
}
"""
## Une image plus longue que cela est notée (ms) ; au-delà de `FROZEN`, l'essai échoue.
const LONG := 100.0
const FROZEN := 1000.0
## L'essai échoue si plus d'un envoi sur cent dure plus que cela (ms). Le plus long est affiché ; on vise 7. Un seul de
## plus de `STOP` (`open_clouds_bake.gd`), et l'essai s'arrête là.
const MOST_SEND := 4.0
## La même limite à 30 images par seconde, où un envoi porte plus de groupes et une image dure 33 ms.
const MOST_SEND_SLOW := 6.0
## La vie de l'essai (s) : son tour, le voyage, le gîte. Et la fenêtre réduite, une fois.
const ROUND := 120.0
const LEAVES := 50.0
const SLEEPS := Vector2(70.0, 100.0)
const HIDES := Vector2(25.0, 35.0)
## Images (secondes depuis le début) : un fondu entier, de près.
const SHOTS: Array[float] = [2.0, 5.0, 8.0, 11.0, 14.0, 20.0, 40.0, 60.0]

## `groupes.csv` : une ligne par demi-rangée de la voûte.
const STRETCH := Plan.ROW / 2
## Prévu par le calcul (`docs/systemes/nuages.md`), par bande de 8 rangées, moitié gauche puis droite, moyenne de
## quatre heures du jour : travail d'un groupe (dixièmes de million d'opérations), durée d'un envoi (centièmes de ms).
const WORK: Array[int] = [
	8, 8, 6, 6, 7, 9, 7, 5, 6, 4, 6, 4, 5, 6, 5, 4, 6, 5, 5, 5, 5, 6, 5, 5,
	6, 5, 6, 4, 5, 3, 4, 3, 6, 3, 6, 3, 5, 3, 5, 3, 5, 4, 4, 4, 6, 10, 6, 4,
]
const DUE: Array[int] = [
	163, 166, 226, 234, 248, 245, 235, 202, 238, 226, 249, 206, 214, 244, 234, 168, 239, 230, 235, 214, 240, 229, 244, 236,
	239, 234, 248, 227, 255, 229, 235, 208, 240, 210, 254, 226, 246, 223, 239, 249, 245, 245, 222, 229, 221, 247, 153, 153,
]


class Lamp:
	extends Resource
	## Le soleil du monde ouvert (`world/open_light.gd`), sans son paysage.
	var runs := true

	func height_at(hour: float) -> float:
		return lerpf(5.0, 3.0, hour) + 24.0 * sin(PI * hour) if hour < 1.0 else lerpf(3.0, -9.0, hour - 1.0)


var _trace: FileAccess
var _out := "."
var _bad := PackedStringArray()
## Durée des envois sur la carte (ms), et l'image du dernier relevé.
var _sends := PackedFloat32Array()
var _heaviest := ""
## Les mêmes durées, rangées par demi-rangée où commence l'envoi.
var _places := {}
## Le plus d'envois que la carte ait reçus dans une même image.
var _crowd := 0
var _hides := false


func _initialize() -> void:
	Engine.max_fps = 60
	_run.call_deferred()


func _say(line: String) -> void:
	print("CLOUDS-TRIAL: ", line)
	_trace.store_line("%s %s" % [Time.get_time_string_from_system(), line])
	_trace.flush()


func _run() -> void:
	var minutes := 2.0
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		if parts[0] == "minutes":
			minutes = float(parts[1])
		elif parts[0] == "fps":
			Engine.max_fps = int(parts[1])
		elif parts[0] == "minimise":
			_hides = true
		elif parts[0] == "out":
			_out = parts[1]
	_trace = FileAccess.open(_out.path_join("trace.txt"), FileAccess.WRITE)
	var scene := Node3D.new()
	root.add_child(scene)
	var clouds := Clouds.new(1, Lamp.new())
	var matters := _stage(scene)
	for matter in matters:
		clouds.bind(matter)
	var clock := 120_000.0
	var at := Vector2(39178.0, 24452.0)
	_say("départ, %.0f min, %d images par seconde au plus%s" % [minutes, Engine.max_fps, ", fenêtre réduite" if _hides else ""])
	await clouds.warm(int(clock), at)
	if clouds._bake.halted > 0.0:
		_say("FAIL (arrêt : un envoi de %.1f ms au chargement)" % clouds._bake.halted)
		quit(1)
		return
	if not clouds.plan.is_begun():
		_say("FAIL (aucune voûte : carte ou calcul absent)")
		quit(1)
		return
	_say("deux voûtes prêtes")
	await _live(clouds, matters, clock, at, minutes * 60.0)
	if clouds._bake.halted > 0.0:
		_say("FAIL (arrêt : un envoi de %.1f ms)" % clouds._bake.halted)
		quit(1)
		return
	await _compare(clouds)
	scene.free()
	for i in 3:
		await process_frame
	_say("PASS" if _bad.is_empty() else "FAIL (%s)" % ", ".join(_bad))
	quit(0 if _bad.is_empty() else 1)


## Un ciel, un miroir, un œil à 1,7 m tourné vers l'est, un peu relevé.
func _stage(scene: Node3D) -> Array[ShaderMaterial]:
	var made: Array[ShaderMaterial] = []
	for text: String in [SKY, WATER]:
		var shader := Shader.new()
		shader.code = text % AIR
		var matter := ShaderMaterial.new()
		matter.shader = shader
		made.append(matter)
	var air := WorldEnvironment.new()
	air.environment = Environment.new()
	air.environment.background_mode = Environment.BG_SKY
	air.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	air.environment.sky = Sky.new()
	air.environment.sky.sky_material = made[0]
	air.environment.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	air.environment.sky.radiance_size = Sky.RADIANCE_SIZE_256
	scene.add_child(air)
	var water := MeshInstance3D.new()
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(4000.0, 4000.0)
	water.mesh = sheet
	water.material_override = made[1]
	scene.add_child(water)
	var eye := Camera3D.new()
	eye.position = Vector3(0.0, 1.7, 0.0)
	eye.rotation_degrees = Vector3(12.0, -90.0, 0.0)
	eye.fov = 75.0
	scene.add_child(eye)
	eye.make_current()
	return made


## La vie de l'essai : on court en rond, puis tout droit ; un voyage, un gîte, et la fenêtre réduite une fois.
func _live(clouds: Clouds, matters: Array[ShaderMaterial], clock: float, at: Vector2, seconds: float) -> void:
	var time := 0.0
	var turns := 0
	var images := 0
	var made := 0
	var fewest := 1_000_000
	var long := 0
	var worst := 0.0
	var shot := 0
	var minute := 0
	var told := Time.get_ticks_usec()
	var hidden := false
	var back_in := 0
	var sent := 0
	var drawn := 0
	while time < seconds:
		await process_frame
		var now := Time.get_ticks_usec()
		var delta := (now - told) / 1_000_000.0
		told = now
		time += delta
		images += 1
		_read_sends(clouds)
		if clouds._bake.halted > 0.0:
			_tell_sends()
			_tell_places()
			return
		if back_in > 0:
			_say("image du retour %d : %.1f ms" % [4 - back_in, delta * 1000.0])
			back_in -= 1
		if _hides and not hidden and time >= HIDES.x:
			hidden = true
			sent = clouds._bake.sent
			drawn = Engine.get_frames_drawn()
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)
		elif hidden and time >= HIDES.y:
			hidden = false
			_hides = false
			back_in = 3
			sent = clouds._bake.sent - sent
			_say("fenêtre réduite %.0f s : %d envois, %d images selon le moteur" % [
					HIDES.y - HIDES.x, sent, Engine.get_frames_drawn() - drawn])
			if sent > 1:
				_bad.append("%d envois fenêtre réduite" % sent)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		if delta * 1000.0 > LONG and images > 5:
			long += 1
			worst = maxf(worst, delta * 1000.0)
			_say("image de %.0f ms à %.1f s" % [delta * 1000.0, time])
		var part := fposmod(time, ROUND)
		var course := Vector2.from_angle(time * 0.2 if part < 40.0 else 0.5) * (9.0 if part > 10.0 else 0.0)
		if part >= LEAVES and part - delta < LEAVES:
			at += Vector2(20_000.0, 5_000.0)
			_say("voyage")
		clock += delta * 1000.0 * (8.0 if part > SLEEPS.x and part < SLEEPS.y else 1.0)
		at += course * delta
		var before := clouds.plan.front
		var told_ms := int(clock)
		clouds.follow(told_ms, at, course, delta)
		made += 1
		if clouds.plan.front != before:
			turns += 1
			if turns > 1:
				fewest = mini(fewest, made)
			made = 0
		var way := clouds.light(told_ms)[0]
		for matter in matters:
			matter.set_shader_parameter(&"sun_dir", way)
		if shot < SHOTS.size() and time > SHOTS[shot]:
			await _shoot("t%02.0f" % SHOTS[shot])
			shot += 1
			told = Time.get_ticks_usec()
		if int(time / 60.0) > minute:
			minute = int(time / 60.0)
			_say("%d min, %d voûtes, %d images" % [minute, turns, images])
	await _shoot("fin")
	_say("%d voûtes, %d images par voûte au moins, %d images longues, la pire %.0f ms" % [turns, fewest, long, worst])
	_tell_sends()
	_tell_places()
	if worst > FROZEN:
		_bad.append("image figée %.0f ms" % worst)
	if turns < int(seconds / 25.0):
		_bad.append("%d voûtes seulement" % turns)
	if turns > 1 and fewest < 60:
		_bad.append("une voûte en %d images" % fewest)


## Les durées rendues par la carte, quelques images plus tard. Lire n'attend rien. L'arrêt est celui du jeu, vu avant lui.
func _read_sends(clouds: Clouds) -> void:
	var costs: Array[Vector3] = clouds._bake.costs()
	_crowd = maxi(_crowd, costs.size())
	for one in costs:
		if _sends.is_empty() or one.z > _sends[0]:
			_heaviest = "%d groupes, à %s" % [one.y, Time.get_time_string_from_system()]
			_sends.insert(0, one.z)
		else:
			_sends.append(one.z)
		if one.z > clouds._bake.STOP:
			clouds._bake.halted = one.z
		_place(int(one.x), int(one.y), one.z)


func _tell_sends() -> void:
	if _sends.is_empty():
		_bad.append("aucune durée d'envoi relevée")
		return
	var longest := _sends[0]
	_sends.sort()
	var most := _sends[_sends.size() * 99 / 100]
	_say("%d envois : %.2f ms au milieu, %.2f ms pour 99 sur 100, %.2f ms le plus long (%s)" % [
			_sends.size(), _sends[_sends.size() / 2], most, longest, _heaviest])
	if _crowd > 1:
		_bad.append("%d envois dans une même image" % _crowd)
	if most > (MOST_SEND if Engine.max_fps > 30 else MOST_SEND_SLOW):
		_bad.append("%.2f ms pour 99 envois sur 100" % most)


## La place d'un envoi est celle de son groupe du milieu. Sans groupe neuf, il finit les précédents : pas de place.
func _place(from: int, count: int, cost: float) -> void:
	if count == 0:
		return
	var at := (from + count / 2) / STRETCH
	var costs: PackedFloat32Array = _places.get(at, PackedFloat32Array())
	costs.append(cost)
	_places[at] = costs


## Un envoi finit aussi les groupes des deux d'avant : la ligne nomme les groupes qu'il commence.
func _tell_places() -> void:
	var file := FileAccess.open(_out.path_join("groupes.csv"), FileAccess.WRITE)
	if file == null:
		return
	file.store_line("rangee,colonne,hauteur_deg,cap_deg,envois,travail_prevu_Mop,duree_prevue_ms,milieu_ms,p99_ms,pire_ms")
	for at in Plan.GROUPS / STRETCH:
		var row := at * STRETCH / Plan.ROW
		var column := at * STRETCH % Plan.ROW
		var e := Vector2(column + STRETCH * 0.5, row + 0.5) / Plan.ROW * 2.0 - Vector2.ONE
		var flat := Vector2(e.x + e.y, e.x - e.y) * 0.5
		var way := Vector3(flat.x, 1.0 - absf(flat.x) - absf(flat.y), flat.y).normalized()
		var band := row / 8 * 2 + column / STRETCH
		var costs: PackedFloat32Array = _places.get(at, PackedFloat32Array())
		costs.sort()
		var told := "-,-,-"
		if not costs.is_empty():
			told = "%.2f,%.2f,%.2f" % [costs[costs.size() / 2], costs[costs.size() * 99 / 100], costs[-1]]
		file.store_line("%d,%d,%.1f,%.0f,%d,%.1f,%.2f,%s" % [row, column, rad_to_deg(asin(way.y)),
				fposmod(rad_to_deg(atan2(way.x, -way.z)), 360.0), costs.size(), WORK[band] / 10.0, DUE[band] / 100.0, told])


func _shoot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_out.path_join(name + ".png"))


## La voûte montrée, écrite par morceaux, contre la même calculée d'un bloc. Ici la carte attend : jamais en jeu.
func _compare(clouds: Clouds) -> void:
	var bake: RefCounted = clouds._bake
	var dome := clouds.plan.front
	var job := clouds._job(dome)
	var pieces: Array[PackedByteArray] = bake.read(dome.slot)
	job.slot = 3 - clouds.plan.front.slot - clouds.plan.back.slot
	var jobs: Array[Dictionary] = [job]
	if not await bake.whole(jobs):
		_bad.append("arrêt : un envoi de %.1f ms à la comparaison" % bake.halted)
		return
	await process_frame
	var block: Array[PackedByteArray] = bake.read(job.slot)
	var kinds := [Image.FORMAT_RGBAH, Image.FORMAT_RH]
	for i in 2:
		var one := Image.create_from_data(Clouds.Bake.SIDE, Clouds.Bake.SIDE, false, kinds[i], pieces[i])
		var other := Image.create_from_data(Clouds.Bake.SIDE, Clouds.Bake.SIDE, false, kinds[i], block[i])
		var apart := 0
		var sum := 0.0
		for y in range(3, Clouds.Bake.SIDE, 12):
			for x in range(1, Clouds.Bake.SIDE, 12):
				var a := one.get_pixel(x, y)
				var b := other.get_pixel(x, y)
				sum += a.r
				apart += int(maxf(absf(a.r - b.r), absf(a.a - b.a)) > 0.01 or not is_finite(a.r))
		_say("%s : %d points sur 16384 diffèrent, moyenne %.3f" % [["lumière", "distance"][i], apart, sum / 16384.0])
		if apart > 0:
			_bad.append("%d points faux" % apart)
		if sum <= 0.0:
			_bad.append("voûte vide")
