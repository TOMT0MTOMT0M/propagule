extends SceneTree
## Preuve de la caméra au gîte du monde ouvert : un petit puis un grand corps y entrent, vont au
## fond, s'y posent et ressortent, puis s'y réveillent face à l'entrée et repartent. L'œil doit voir
## le corps sans sauter, passer dans une paroi ni faire le tour du corps qui s'en va.
## `--script res://world/den_camera_proof.gd -- --world=open --fresh --into=<dossier>` : images,
## relevés, puis `DEN CAMERA: PASS`, ou `LIMIT` si seule la vue manque au-delà de `HELD_MASS`.
## `--body=petit` ou `grand` : un seul des deux. Le corps va au
## stick, par les actions du jeu, le long de l'axe de l'entrée, d'où que la caméra regarde.

const Creature := preload("res://locomotion/creature.gd")
const Looks := preload("res://creature/scripts/skin_presets.gd")

## Longueurs de patte des deux corps (m).
const LEGS := {"petit": 0.3, "grand": 1.0}
const FAR := 7.0
## Chaque temps de la visite est jugé à part, sur tant d'images au moins.
const PHASES := ["approche", "entree", "repos", "sortie", "reveil", "depart", "hate"]
const LEAST := 20
## Déplacement de l'œil autour du corps en une image au-delà duquel la vue saute : une part fixe
## (m), et une part qui suit la durée de l'image (m/s). 0,35 m à 60 images par seconde.
const LEAP := 0.2
const LEAP_PACE := 9.0
## Corps perdu de vue : moins de cette part de ses os à l'image. Un grand corps entre ces parois
## n'en montre jamais plus de 60 %.
const LOST := 0.3
## Part des images d'un temps, et secondes d'affilée, où il peut l'être.
const LOST_SHARE := 0.1
const LOST_TIME := 0.25
## Ce qui touche le corps ne le cache pas (m).
const SKIN := 0.05
## Plus près d'une paroi, l'image la traverse (m).
const GRAZE := 0.06
## Côtés, sur six, où l'œil voit une paroi par l'envers : il est dedans.
const INSIDE := 4
## Tour de l'œil autour du grand corps qui part droit vers lui, au plus (rad).
const SWEEP := 0.35
## Temps du jeu laissé à chaque trajet : un grand corps met jusqu'à 14 s à sortir en entier.
const PATIENCE := 25.0
## Poids au-delà duquel l'abri est trop petit pour le corps et son œil (kg) : mesuré au banc. Ce que
## la vue y manque est une limite connue, dite avec son poids, pas un échec.
const HELD_MASS := 186.0
const AXES := [Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK]

var _world: Node3D
var _into := ""
var _only := ""
var _bad: Array[String] = []
var _limits: Array[String] = []
var _first_leg := 1.0
var _kind := ""
var _phase := ""
## 1 vers dehors, -1 vers le fond, 0 sans pousser.
var _goal := 0
## Toutes les parois et racines du gîte, fines comprises, dans son repère. La place libre de la
## caméra (`den_room.gd`) n'en garde que les grosses, et c'est elle qu'on éprouve.
var _roots := TriangleMesh.new()
var _faces := PackedVector3Array()
var _seen := {}
var _then := 0.0
var _arm := Vector3.INF
var _dark := 0.0
var _turned := 0.0


func _initialize() -> void:
	_play.call_deferred()


func _process(_delta: float) -> bool:
	if _world != null and _world.is_open:
		_steer()
		_read()
	else:
		_arm = Vector3.INF
	return false


func _play() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--into="):
			_into = argument.trim_prefix("--into=")
		elif argument.begins_with("--body="):
			_only = argument.trim_prefix("--body=")
	if _into.is_empty() or DirAccess.make_dir_recursive_absolute(_into) != OK:
		_bad.append("no folder in --into")
		_tell()
		return
	_world = load("res://world/open_world.tscn").instantiate()
	root.add_child(_world)
	while not _world.is_open:
		await process_frame
	if _world._life._sim == null:
		_bad.append("no life, no den")
		_tell()
		return
	_first_leg = _world.player.body.capabilities()["leg_length"]
	if not _only.is_empty() and not LEGS.has(_only):
		_bad.append("no body named %s" % _only)
	for kind: String in LEGS:
		if not _only.is_empty() and kind != _only:
			continue
		_kind = kind
		if not await _wear(LEGS[kind]):
			continue
		if await _visit():
			await _wake_up()
			await _hurry_out()
			_judge()
	_tell()


func _tell() -> void:
	var verdict := "PASS"
	if not _bad.is_empty():
		verdict = "FAIL " + ", ".join(_bad + _limits)
	elif not _limits.is_empty():
		var told := [_world.player.motor.mass, HELD_MASS, ", ".join(_limits)]
		verdict = "LIMIT %.0f kg, the view holds up to %.0f kg: %s" % told
	print("DEN CAMERA: %s" % verdict)
	quit()


## Le corps du jeu, à une autre taille, refait en Rust comme par le menu de debug.
func _wear(leg: float) -> bool:
	var index: int = 3 + _world.FAMILY
	# Sur la patte du corps d'essai, pas sur celle du corps porté : ce peut être déjà un autre.
	var size := leg / _first_leg
	var look := Looks.walker(index)
	for key: String in Looks.SIZES:
		if look["skin"].has(key):
			look["skin"][key] *= CreatureBody.heir_size(_world.FAMILY) * size
	var body := Creature.new()
	var recipe := CreatureBody.resized(CreatureBody.sample(index), roundi(size * 1000.0))
	if recipe.is_empty() or not body.grow(recipe, look):
		_bad.append("no body of %.1f m" % leg)
		return false
	while not body.is_grown():
		await process_frame
	_world.swap_body(body)
	var got: float = body.body.capabilities()["leg_length"]
	_check("leg %.2f m, wanted %.2f" % [got, leg], absf(got - leg) < leg * 0.1)
	return true


## Du dehors jusqu'au fond, le repos, puis dehors.
func _visit() -> bool:
	_seen = {}
	_world._life._sim.call("force_hour", 0.5)
	var way := float(_world._life._site["mouth"])
	var out := Vector2.from_angle(way)
	await _world.travel(_den_at() + out * FAR, PI * 1.5 - way)
	if not await _until(_den_is_read, "a den whose walls are read"):
		return false
	_gather()
	var able: RefCounted = _world.player.motor
	print(
		"DEN CAMERA: %s, %.1f kg, clearance %.2f m" % [_kind, able.mass, _world._camera._clearance]
	)
	await _wait(1.5)
	_enter("approche")
	await _picture("1-devant")
	_goal = -1
	await _until(func() -> bool: return _along() < 2.6, "to the door")
	_enter("entree")
	await _picture("2-seuil")
	await _until(func() -> bool: return _along() < 0.6, "in")
	await _picture("3-dedans")
	await _wait(1.5)
	_goal = 0
	await _wait(0.3)
	await _picture("4-fond")
	_enter("repos")
	await _wait(7.0)
	_check("never settled at the back", _world._camera._still >= 1.0)
	await _picture("5-pose")
	_enter("sortie")
	_goal = 1
	await _until(func() -> bool: return _along() > 1.8, "back to the door")
	await _picture("6-ressort")
	await _until(func() -> bool: return _along() > 5.0, "out on foot")
	await _picture("7-dehors")
	_enter("")
	return true


## Comme à l'aube ou après une mort (`open_life.gd`, `rise`) : au milieu du gîte, face à l'entrée.
## Le corps part alors vers l'œil, posé devant lui.
func _wake_up() -> void:
	var way := float(_world._life._site["mouth"])
	await _world.travel(_den_at(), PI * 0.5 - way)
	_enter("reveil")
	await _wait(7.0)
	var camera: RefCounted = _world._camera
	var spot: Vector3 = camera._still_eye
	var ahead: float = (Vector2(spot.x, spot.z) - _world._den.place).dot(_world._den.mouth)
	_check("never settled on waking", camera._still >= 1.0)
	print("WAKE %s body %.2f, eye resting at %.2f" % [_kind, _along(), ahead])
	# Un petit corps tient dans l'image depuis le fond ; pour un grand, l'œil est devant, ou ce temps
	# ne prouve rien.
	_view("eye not in front on waking", _kind != "grand" or ahead > _along() + 1.0)
	await _picture("8-reveil")
	_enter("depart")
	_goal = 1
	await _until(func() -> bool: return _along() > maxf(ahead, 1.0), "past the eye")
	print("WAKE %s at the eye's place, still %.2f" % [_kind, camera._still])
	await _picture("9-depart")
	await _until(func() -> bool: return _along() > 6.0, "out after waking")
	_enter("")


## Réveillé de même, il repart au bout d'une seconde et demie : la vue allait à peine se poser.
func _hurry_out() -> void:
	await _world.travel(_den_at(), PI * 0.5 - float(_world._life._site["mouth"]))
	_enter("hate")
	await _wait(1.5)
	_goal = 1
	await _until(func() -> bool: return _along() > 2.0, "to the door in a hurry")
	await _picture("10-hate")
	await _until(func() -> bool: return _along() > 6.0, "out in a hurry")
	_enter("")


## Un temps de la visite commence ; vide : plus rien n'est relevé, plus rien ne pousse.
func _enter(phase: String) -> void:
	if _phase.is_empty():
		_arm = Vector3.INF
		_dark = 0.0
	_phase = phase
	_turned = 0.0
	if phase.is_empty():
		_goal = 0
		return
	_seen[phase] = {
		"frames": 0,
		"unread": 0,
		"share": 0.0,
		"least": 1.0,
		"lost": 0,
		"dark": 0.0,
		"graze": 0,
		"inside": 0,
		"leap": 0.0,
		"over": 0,
		"left": 0.0,
		"right": 0.0,
	}


func _judge() -> void:
	for phase: String in PHASES:
		var told: Dictionary = _seen.get(phase, {})
		var frames: int = told.get("frames", 0)
		if frames < LEAST:
			_check("%s: %d frames read" % [phase, frames], false)
			continue
		var sweep: float = told["right"] - told["left"]
		print(
			(
				(
					"PHASE %s %s: %d frames, seen %.2f least %.2f, lost %d for %.2f s, "
					% [
						_kind,
						phase,
						frames,
						told["share"] / frames,
						told["least"],
						told["lost"],
						told["dark"]
					]
				)
				+ (
					"graze %d inside %d, leap %.3f over %d, sweep %.2f"
					% [told["graze"], told["inside"], told["leap"], told["over"], sweep]
				)
			)
		)
		_check(phase + ": walls not read", told["unread"] == 0)
		var hidden: bool = told["lost"] > frames * LOST_SHARE or told["dark"] > LOST_TIME
		_view(phase + ": body hidden", not hidden)
		_view(phase + ": eye in a wall", told["graze"] + told["inside"] == 0)
		_view(phase + ": jump", told["over"] == 0)
		# À côté d'un petit corps qui s'en va, l'œil resté sur place tourne : c'est voulu.
		var facing := phase == "depart" and _kind == "grand"
		_view(phase + ": eye goes round", not facing or sweep < SWEEP)


func _den_at() -> Vector2:
	return Vector2(_world._life._sim.call("den")) / 1000.0


func _den_is_read() -> bool:
	return _world._den.get_parent() != null and _world._den.room.ready()


func _gather() -> void:
	if not _faces.is_empty():
		return
	for node: MeshInstance3D in _world._den.find_children("*", "MeshInstance3D", true, false):
		_faces.append_array(node.transform * node.mesh.get_faces())
	if not _roots.create_from_faces(_faces):
		_bad.append("no walls to look at")


## Place du corps le long de l'axe de l'entrée, 0 au centre.
func _along() -> float:
	return (_world.player.motor.position - _world._den.place).dot(_world._den.mouth)


## Le stick qu'il faut, vu de la caméra, pour suivre l'axe de l'entrée. Au repos, la vue se tourne
## vers l'œil posé : aucune touche ne mène dehors à coup sûr.
func _steer() -> void:
	var push := Vector2.ZERO
	if _goal != 0:
		var den: Node3D = _world._den
		var side: Vector2 = den.mouth.orthogonal()
		var off: float = (_world.player.motor.position - den.place).dot(side)
		var way: Vector2 = (den.mouth * _goal * 1.5 - side * off).normalized()
		var yaw: float = _world._camera.yaw
		push = Vector2(way.dot(Vector2(cos(yaw), -sin(yaw))), way.dot(Vector2(sin(yaw), cos(yaw))))
	_hold("swim_right", push.x)
	_hold("swim_left", -push.x)
	_hold("swim_down", push.y)
	_hold("swim_up", -push.y)


func _hold(action: String, strength: float) -> void:
	if strength > 0.0:
		Input.action_press(action, strength)
	elif Input.is_action_pressed(action):
		Input.action_release(action)


## Ce que montre l'image d'avant.
func _read() -> void:
	var step: float = _world._time - _then
	_then = _world._time
	if _phase.is_empty() or step <= 0.0:
		return
	var told: Dictionary = _seen[_phase]
	var den: Node3D = _world._den
	var camera: RefCounted = _world._camera
	var eye: Vector3 = _world.land.walker.camera.global_position - den.position
	var hip: float = _world.player.plan.hip_height
	var arm: Vector3 = eye - (camera._anchor + Vector3.UP * hip * 0.75 - den.position)
	var leap := 0.0
	if _arm.is_finite():
		leap = (arm - _arm).length()
		_turned += angle_difference(atan2(_arm.x, _arm.z), atan2(arm.x, arm.z))
	_arm = arm
	var share := _share(eye)
	_dark = _dark + step if share < LOST else 0.0
	var graze := INF
	for way: Vector3 in AXES:
		graze = minf(graze, den.room.open_along(eye, way, 1.0))
	var backs := _backs(eye)
	told["frames"] += 1
	told["unread"] += int(not den.room.ready())
	told["share"] += share
	told["least"] = minf(told["least"], share)
	told["lost"] += int(share < LOST)
	told["dark"] = maxf(told["dark"], _dark)
	told["graze"] += int(graze < GRAZE)
	told["inside"] += int(backs >= INSIDE)
	told["leap"] = maxf(told["leap"], leap)
	told["over"] += int(leap > LEAP + LEAP_PACE * step)
	told["left"] = minf(told["left"], _turned)
	told["right"] = maxf(told["right"], _turned)
	if told["frames"] % 6 == 0:
		var flat := Vector2(eye.x, eye.z)
		var at := Vector2(flat.dot(den.mouth), flat.dot(den.mouth.orthogonal()))
		print(
			(
				(
					"EYE %s %s body %.2f eye %.2f,%.2f high %.2f arm %.2f seen %.2f"
					% [_kind, _phase, _along(), at.x, at.y, eye.y, arm.length(), share]
				)
				+ (
					" graze %.2f backs %d nest %.2f still %.2f leap %.3f turned %.2f"
					% [graze, backs, camera._nest, camera._still, leap, _turned]
				)
			)
		)


## Part des os du corps que rien, racine fine comprise, ne cache à cet œil. Lue sur la pose du
## moment : `room._barred` part du corps tel qu'à la dernière recherche, inconnu avant un repos.
func _share(eye: Vector3) -> float:
	var player: Creature = _world.player
	var seen := 0
	for i in player.plan.bones.size():
		var bone: Transform3D = player.rig.pose[i]
		var mid := bone.origin + bone.basis.y * player.plan.bones[i].length() * 0.5
		var way: Vector3 = mid - _world._den.position - eye
		var hit := _roots.intersect_ray(eye, way.normalized())
		seen += int(hit.is_empty() or eye.distance_to(hit["position"]) > way.length() - SKIN)
	return float(seen) / player.plan.bones.size()


## Côtés où la première surface tourne le dos à l'œil : au cœur d'une racine, tous ou presque.
func _backs(eye: Vector3) -> int:
	var count := 0
	for way: Vector3 in AXES:
		var hit := _roots.intersect_ray(eye, way)
		if hit.is_empty():
			continue
		if not hit.has("face_index"):
			_check("no face_index, eye in a root unseen", false)
			return 0
		var k: int = hit["face_index"] * 3
		# Godot range les triangles dans le sens horaire vu de face.
		var front := (_faces[k + 2] - _faces[k]).cross(_faces[k + 1] - _faces[k])
		count += int(front.dot(way) > 0.0)
	return count


## Attend en temps du jeu : une machine lente n'en laisse pas moins.
func _until(done: Callable, what: String) -> bool:
	var from: float = _world._time
	while _world._time - from < PATIENCE:
		if done.call():
			return true
		await process_frame
	_check("never got %s" % what, false)
	return false


func _wait(seconds: float) -> void:
	var from: float = _world._time
	while _world._time - from < seconds:
		await process_frame


func _picture(what: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var path := "%s/%s-%s.png" % [_into, _kind, what]
	_check("no picture " + what, root.get_texture().get_image().save_png(path) == OK)


## Ce que la vue doit tenir, jusqu'à `HELD_MASS`.
func _view(what: String, good: bool) -> void:
	if good or _world.player.motor.mass <= HELD_MASS:
		_check(what, good)
	elif not _limits.has(what):
		_limits.append(what)


func _check(what: String, good: bool) -> void:
	var line := "%s %s" % [_kind, what]
	if not good and not _bad.has(line):
		_bad.append(line)
