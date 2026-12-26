extends "res://world/ribbon_pilot.gd"
## Pilote de preuve de la règle de pente (décisions 117 et 118) : la règle seule mène le corps, le
## pilote ne tient qu'une commande et un cap. Les lieux sont cherchés à chaque lancement sur la
## carte du moment, autour des dix lieux de naissance (`WorldGround.slope_places`, qui écrit les
## critères), et imprimés. `--ribbon=walk` rend une ligne par épreuve et un verdict :
##
## - `flat` : course, commande lâchée, puis course et frein ; donne la vitesse du plat ;
## - `down` : même commande dans une descente de 11 à 15° ;
## - `wall` : course droit vers un versant de plus de 41° ;
## - `slide` : posé au plus raide de ce versant, sans commande ;
## - `bump` : posé sur un ressaut court d'un versant trop raide, sans commande : il glisse aussi ;
## - `shift` : en pleine course, l'origine bouge ; aucun pied posé ni aucun os ne saute.
##
## `--ribbon-trials=wall,…` n'en joue que certaines. `--ribbon-out=<dossier>` écrit `walk.csv`, une
## ligne par image ; `--ribbon-pictures` y ajoute les vues de chaque épreuve, prises de côté (les
## durées d'image n'y valent plus rien).

const TRIALS: Array[String] = ["flat", "down", "wall", "slide", "bump", "shift"]
const LINE := "trial,t,x,y,height,slope,speed,moved,drive,sliding,wobble,breath,gap,held,skid"
## Rayon de recherche autour de chaque lieu (m).
const SEARCH := 700.0
## Fenêtre où l'on compare la vitesse tenue, en secondes de course.
const STEADY := Vector2(5.0, 8.0)
## Au-dessous, le corps est arrêté (m/s).
const STILL := 0.1

## Seuils. Descente : vitesse tenue, en parts de celle du plat.
const FASTER := 1.08
## Arrêts depuis la pointe, en mètres ; le frein, en part de l'arrêt lâché.
const COAST_MOST := 25.0
const BRAKE_MOST := 0.7
## Versant : vitesse d'approche, puis vitesse de montée gardée contre lui (m/s), et part de sa
## hauteur que le corps peut avoir gagnée.
const APPROACH := 3.0
const PINNED := 0.3
const CLIMBED := 0.35
## Glissade : descente la plus courte (m) et remontée la plus haute.
const SLID := 1.5
const REGAINED := 0.15
## Recentrage : images suivies avant et après, saut toléré d'un pied posé (m), et pas d'un os
## comparé au plus grand pas de la course.
const AROUND := 40
const FOOT_JUMP := 0.02
const BONE_JUMP := 1.5
## Mesure du coût : pas de jeu à l'arrêt, avec puis sans la règle.
const ROUNDS := 4000

var _pace := 0.0
var _wish := Vector2.ZERO
var _braking := false
var _trial := ""
var _since := 0.0
var _log: Array[Dictionary] = []
var _lines := PackedStringArray([LINE])
var _was := Vector2.INF
var _step := 1.0
## Pied -> place où il portait à l'image d'avant, et origine d'alors.
var _prints := {}
var _prints_at := Vector2i.ZERO
var _pictures := false
var _good := true
var _flat_speed := 0.0
## Le lieu de l'épreuve en cours.
var _place := {}


func _init(world: Node3D, mode: String) -> void:
	super(world, mode)
	ruled = true
	_pictures = OS.get_cmdline_user_args().has("--ribbon-pictures")


## Appelé par le monde à chaque image : la commande, rien d'autre.
func drive(delta: float) -> void:
	if not _started:
		_started = true
		_play()
	_note(delta)
	_world.player.wish = _wish
	_world.player.wish_speed = _pace
	_world.player.brake = _braking
	if _pictures:
		# De trois quarts : la pente se lit, et les pattes aussi.
		_world._camera.yaw = atan2(course.x, course.y) + PI * 0.62


func _play() -> void:
	if not _out.is_empty():
		DirAccess.make_dir_recursive_absolute(_out)
	var asked := PackedStringArray(TRIALS)
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--ribbon-trials="):
			asked = argument.get_slice("=", 1).split(",")
	var places: Dictionary = _world.land.ground.source.call("slope_places", SEARCH)
	print(
		(
			"RUBAN: walk places, steepest ground %.0f deg, %.1f %% of it over 40"
			% [places.steepest, places.over * 100.0]
		)
	)
	for trial in TRIALS:
		if trial in asked:
			await _try(trial, places.get("flat" if trial == "shift" else trial, {}))
	_cost()
	if not _out.is_empty():
		var file := FileAccess.open(_out.path_join("walk.csv"), FileAccess.WRITE)
		file.store_string("\n".join(_lines))
	print("RUBAN: %s walk, all trials" % ("PASS" if _good else "FAIL"))
	get_tree().quit()


func _try(trial: String, place: Dictionary) -> void:
	if place.is_empty():
		_good = false
		print("RUBAN: FAIL walk %s, no such place around the birthplaces" % trial)
		return
	print(
		(
			"RUBAN: walk %s at %.2f,%.2f heading %.0f, %.1f deg, rise %.1f m"
			% [trial, place.at.x, place.at.y, rad_to_deg(place.course), place.slope, place.rise]
		)
	)
	_place = place
	course = Vector2.from_angle(place.course)
	_hold(0.0)
	await _world.travel(place.at, atan2(course.x, course.y))
	_was = Vector2.INF
	_since = 0.0
	_log = []
	# Le corps a fait son premier pas : son état est celui du lieu.
	for i in 3:
		await get_tree().process_frame
	_trial = trial
	await get_tree().process_frame
	match trial:
		"flat":
			await _flat()
		"down":
			await _down()
		"wall":
			await _wall()
		"shift":
			await _shift()
		"slide", "bump":
			await _slide()
	_trial = ""


func _hold(pace: float, braking := false) -> void:
	_wish = course if pace > 0.0 else Vector2.ZERO
	_pace = pace
	_braking = braking


func _wait(seconds: float) -> void:
	var until := _since + seconds
	while _since < until:
		await get_tree().process_frame


## L'état rendu par l'image d'avant.
func _note(delta: float) -> void:
	if _trial.is_empty():
		return
	var motor: RefCounted = _world.player.motor
	var foot: Dictionary = _world.player.body.footing()
	var anchor: Vector2i = _world.land.ground.anchor
	var at: Vector2 = motor.position + Vector2(anchor) * _world.STEP
	# Ce trajet est celui de l'image d'avant, et de sa durée.
	var moved := at.distance_to(_was) / _step if _was.is_finite() else 0.0
	_was = at
	_step = delta
	_since += delta
	var slope := rad_to_deg(atan((foot.lean as Vector2).length()))
	(
		_log
		. append(
			{
				"t": _since,
				"at": at,
				"height": motor.height,
				"slope": slope,
				"speed": motor.speed,
				"moved": moved,
				"sliding": foot.sliding,
			}
		)
	)
	var place := "%s,%.3f,%.3f,%.3f" % [_trial, _since, at.x, at.y]
	var ground := "%.3f,%.1f" % [motor.height, slope]
	var going := "%.3f,%.3f,%.3f" % [motor.speed, moved, foot.drive]
	var feet := _feet(delta)
	var state := "%d,%.2f,%.3f" % [int(foot.sliding), foot.wobble, motor.breath]
	state += ",%.3f,%d,%.3f" % [feet.x, int(feet.y), feet.z]
	_lines.append(",".join([place, ground, going, state]))


## Un corps qui flotte ou qui patine se voit là. Plus grand écart entre un pied qui porte et le sol
## (m), nombre de pieds qui portent, et vitesse du plus rapide d'entre eux (m/s).
func _feet(delta: float) -> Vector3:
	var ground: Node3D = _world.land.ground
	var out := Vector3.ZERO
	var prints := {}
	for foot: RefCounted in _world.player.rig.feet:
		if not foot.planted:
			continue
		var gap: float = foot.spot.y - ground.height(foot.spot.x, foot.spot.z)
		out.x = gap if absf(gap) > absf(out.x) else out.x
		out.y += 1.0
		prints[foot] = foot.spot
		if _prints.has(foot) and _prints_at == ground.anchor:
			out.z = maxf(out.z, foot.spot.distance_to(_prints[foot]) / delta)
	_prints = prints
	_prints_at = ground.anchor
	return out


func _picture(title: String) -> void:
	if _pictures and not _out.is_empty():
		await _save("%s-%s" % [_trial, title])


func _verdict(good: bool, told: String) -> void:
	_good = _good and good
	print("RUBAN: %s walk %s, %s" % ["PASS" if good else "FAIL", _trial, told])


## Vitesse tenue pendant `STEADY`, en moyenne.
func _steady() -> float:
	var sum := 0.0
	var count := 0
	for row in _log:
		if row.t >= STEADY.x and row.t <= STEADY.y:
			sum += row.speed
			count += 1
	return sum / maxf(count, 1.0)


## Distance et durée jusqu'à l'arrêt, à partir de maintenant ; 12 s au plus.
func _stop(braking: bool) -> Dictionary:
	var from: Vector2 = _log[-1].at
	var begun := _since
	var speed: float = _log[-1].speed
	_hold(0.0, braking)
	await _wait(0.1)
	while _log[-1].moved > STILL and _since - begun < 12.0:
		await get_tree().process_frame
	return {"far": from.distance_to(_log[-1].at), "time": _since - begun, "from": speed}


# --- Les épreuves ---


func _flat() -> void:
	var top: float = _world.player.motor.top_speed
	_hold(top)
	await _wait(3.0)
	await _picture("1-course")
	await _wait(STEADY.y - 3.0)
	_flat_speed = _steady()
	var loose: Dictionary = await _stop(false)
	await _picture("2-lache")
	await _wait(1.0)
	await _picture("3-repos")
	_hold(top)
	await _wait(5.0)
	var held: Dictionary = await _stop(true)
	await _picture("4-freine")
	var good: bool = loose.far <= COAST_MOST and held.far <= BRAKE_MOST * loose.far
	_verdict(
		good and _log[-1].moved <= STILL,
		(
			(
				"held %.2f m/s of %.2f, released from %.1f stops in %.1f m and %.1f s, "
				+ "braked from %.1f in %.1f m and %.1f s"
			)
			% [
				_flat_speed,
				top,
				loose.from,
				loose.far,
				loose.time,
				held.from,
				held.far,
				held.time,
			]
		)
	)


## Les os et les pieds posés, dans le monde et non dans le repère de Godot.
func _body_now() -> Dictionary:
	var anchor: Vector2i = _world.land.ground.anchor
	var step: float = _world.STEP
	var home := Vector3(anchor.x, 0.0, anchor.y) * step
	var skeleton: Skeleton3D = _world.player._skeleton
	var bones := PackedVector3Array()
	for i in skeleton.get_bone_count():
		bones.append(skeleton.global_transform * skeleton.get_bone_global_pose(i).origin + home)
	var feet := {}
	for foot: RefCounted in _world.player.rig.feet:
		if foot.planted:
			feet[foot] = foot.spot + home
	return {"bones": bones, "feet": feet}


## Plus grand pas d'un os, puis d'un pied qui portait déjà.
func _leap(before: Dictionary, after: Dictionary) -> Vector2:
	var out := Vector2.ZERO
	for i in mini(before.bones.size(), after.bones.size()):
		out.x = maxf(out.x, before.bones[i].distance_to(after.bones[i]))
	for foot: RefCounted in after.feet:
		if before.feet.has(foot):
			out.y = maxf(out.y, before.feet[foot].distance_to(after.feet[foot]))
	return out


func _shift() -> void:
	_hold(_world.player.motor.top_speed)
	await _wait(4.0)
	var usual := Vector2.ZERO
	var worst := Vector2.ZERO
	var at_once := Vector2.ZERO
	for by: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.UP]:
		var before := _body_now()
		if by != Vector2i.ZERO:
			_world.shift_origin(by)
			at_once = at_once.max(_leap(before, _body_now()))
		for k in AROUND:
			await get_tree().process_frame
			var after := _body_now()
			var leap := _leap(before, after)
			before = after
			if by == Vector2i.ZERO:
				usual = usual.max(leap)
			elif k < 4:
				worst = worst.max(leap)
	var rust: bool = _world.player.rig.rust != null
	_verdict(
		rust and worst.x < BONE_JUMP * usual.x and worst.y < FOOT_JUMP + usual.y and usual.x > 0.0,
		(
			"pose in Rust %s, bones move %.3f m a frame, %.3f after a shift, %.4f in it; "
			+ "planted feet %.4f, %.4f, %.4f"
		)
		% [rust, usual.x, worst.x, at_once.x, usual.y, worst.y, at_once.y]
	)


func _down() -> void:
	var top: float = _world.player.motor.top_speed
	_hold(top)
	await _wait(3.0)
	await _picture("1-elan")
	await _wait(2.5)
	await _picture("2-vitesse")
	await _wait(STEADY.y - 5.5)
	var speed := _steady()
	var run: float = _log[0].at.distance_to(_log[-1].at)
	var slope := rad_to_deg(atan2(_log[0].height - _log[-1].height, run))
	var flat := _flat_speed if _flat_speed > 0.0 else top
	_verdict(
		speed >= FASTER * flat,
		(
			"%.1f deg over %.0f m, held %.2f m/s, %.2f times the flat"
			% [slope, run, speed, speed / flat]
		)
	)


func _wall() -> void:
	_hold(_world.player.motor.top_speed)
	await _wait(1.5)
	await _picture("1-approche")
	await _wait(3.0)
	await _picture("2-contre")
	await _wait(3.5)
	await _picture("3-bloque")
	await _wait(2.0)
	var fastest := 0.0
	var highest := -INF
	var steepest := 0.0
	var before: Dictionary = _log[0]
	for row in _log:
		fastest = maxf(fastest, row.speed)
		highest = maxf(highest, row.height)
		steepest = maxf(steepest, row.slope)
		before = row if row.t < _since - 2.0 else before
	var last: Dictionary = _log[-1]
	var climb: float = (last.height - before.height) / (last.t - before.t)
	# Le pied du versant, 18 m plus loin que le départ (`slope_places.rs`).
	var ground: Node3D = _world.land.ground
	var foot: Vector2 = _place.at + course * 18.0 - Vector2(ground.anchor) * _world.STEP
	var gained: float = highest - ground.height(foot.x, foot.y)
	_verdict(
		fastest >= APPROACH and climb <= PINNED and gained <= CLIMBED * _place.rise,
		(
			(
				"came at %.1f m/s, then %.2f m/s against it, climbing at %.2f, "
				+ "got %.1f m up a face of %.1f, steepest underfoot %.0f deg"
			)
			% [fastest, last.speed, climb, gained, _place.rise, steepest]
		)
	)


func _slide() -> void:
	await _wait(0.7)
	await _picture("1-depart")
	await _wait(0.8)
	await _picture("2-glisse")
	await _wait(4.5)
	await _picture("3-bas")
	var low := INF
	var regained := 0.0
	var fastest := 0.0
	var time := 0.0
	var clock := 0.0
	for row in _log:
		low = minf(low, row.height)
		regained = maxf(regained, row.height - low)
		fastest = maxf(fastest, row.moved)
		time += row.t - clock if row.sliding else 0.0
		clock = row.t
	var fell: float = _log[0].height - low
	_verdict(
		fell >= SLID and regained <= REGAINED and time > 0.5,
		(
			(
				"laid on %.0f deg, went %.1f m down, sliding %.1f s, up to %.1f m/s, "
				+ "back up %.2f m, ends on %.0f deg"
			)
			% [_log[0].slope, fell, time, fastest, regained, _log[-1].slope]
		)
	)


## Coût d'un pas, à l'arrêt : le relevé et la règle se lisent par différence.
func _cost() -> void:
	var body: CreatureBody = _world.player.body
	var level: float = _world.player.motor.floor_height
	var took: Array[float] = []
	for ruling: bool in [true, false]:
		if not ruling:
			body.walk_on(null, Vector2i.ZERO)
		var from := Time.get_ticks_usec()
		for i in ROUNDS:
			body.advance(Vector2.ZERO, 0.0, level, 1.0 / 60.0)
		took.append(float(Time.get_ticks_usec() - from) / ROUNDS)
	_world._tread()
	print("RUBAN: a step costs %.2f us with the slope rule, %.2f without" % took)
