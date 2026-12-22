extends "res://locomotion/locomotion_proof.gd"
## Banc d'essai des voiles et des chairs : l'éventail se repose, marche, court, s'envole, vire,
## pique, se pose, puis plonge. À chaque moment choisi le temps s'arrête et la caméra tourne autour
## du corps. Lancer avec `--fixed-fps 60`.
## Options : `--shots=dossier` (images), `--only=repos,vol` (moments gardés), `--film` (pas d'arrêt,
## pour `--write-movie`), `--end=secondes`, `--wind=x,z`, `--body=numéro`, `--landing=s` (huit vues
## serrées autour du contact prévu à `s`), `--record=a,b` (une image sur deux entre `a` et `b`),
## `--probe=a,b` (journal des ailes, image par image).

const FAN := 3
## Angle depuis le cap (0 : derrière), hauteur, distance. Un quatrième terme à -1 : côté ombre.
const VIEWS := {
	"profil": [PI * 0.5, -0.10, 1.75],
	"quart": [PI - 0.95, -0.40, 1.75],
	"large": [PI - 0.7, -0.22, 3.4],
	"sol": [PI - 0.9, -0.20, 3.2],
	"face": [0.75, -0.10, 3.8],
	"cote": [PI * 0.5, -0.05, 4.6],
	"dos": [PI, -0.75, 3.9],
	"jour": [PI * 0.5 + 0.3, 0.45, 3.2, -1.0],
	"avant": [0.45, -0.34, 5.6],
	"dessus": [PI - 0.35, -1.25, 4.8],
	"depli": [0.55, -0.30, 2.5],
	"eau": [PI * 0.5 + 0.2, -0.3, 1.9, -1.0],
	"pose": [0.8, -0.34, 4.4],
	"toucher": [0.0, -0.32, 4.4],
	"devant": [0.0, -0.04, 4.6],
	"dessous": [PI - 0.5, 1.05, 3.6],
}
## Les vignettes de la planche, dans l'ordre : nom, angle, moment (voir `_ready_for`).
const BOARD := [
	["01-repos-profil", "profil"],
	["02-repos-quart", "quart"],
	["03-depliage", "depli"],
	["04-battement-haut", "face"],
	["05-battement-bas", "face"],
	["06-plane", "dos"],
	["13-plane-profil", "cote"],
	["14-plane-quart", "large"],
	["15-plane-face", "devant"],
	["16-plane-dessous", "dessous"],
	["17-approche", "large"],
	["07-contre-jour", "jour"],
	["08-pique", "dessus"],
	["09-cabre", "avant"],
	["10-contact", "toucher"],
	["11-repli", "pose"],
	["12-sous-l-eau", "eau"],
]

var _folder := ""
var _only := PackedStringArray()
var _rolling := false
var _body := FAN
var _end := 45.0
var _wind := Vector3.INF
var _done := {}
var _busy := false
var _landed := -1.0
var _leapt := -1.0
var _worst := {}
var _crossed := 0
var _touch := -1.0
var _record := Vector2(-1, -1)
var _probe := Vector2(-1, -1)
var _recorded := 0
var _costs := PackedFloat32Array()
var _places := {}


func _ready() -> void:
	_demo = true
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="):
			_folder = argument.get_slice("=", 1)
		elif argument.begins_with("--only="):
			_only = argument.get_slice("=", 1).split(",")
		elif argument.begins_with("--body="):
			_body = int(argument.get_slice("=", 1))
		elif argument.begins_with("--landing="):
			_touch = float(argument.get_slice("=", 1))
		elif argument.begins_with("--record="):
			var span := argument.get_slice("=", 1).split(",")
			_record = Vector2(float(span[0]), float(span[1]))
		elif argument.begins_with("--probe="):
			var span := argument.get_slice("=", 1).split(",")
			_probe = Vector2(float(span[0]), float(span[1]))
		elif argument == "--film":
			_rolling = true
		elif argument.begins_with("--end="):
			_end = float(argument.get_slice("=", 1))
		elif argument.begins_with("--wind="):
			var parts := argument.get_slice("=", 1).split(",")
			_wind = Vector3(float(parts[0]), 0, float(parts[1]))
	_current = _body
	await super._ready()
	print("VEIL body %d: %d wings" % [_body, _creatures[_body].plan.wings.size()])
	var cloths: Array = _creatures[_body]._veils.cloths
	print(
		(
			"VEIL solver: %d of %d wings on Rust"
			% [cloths.filter(func(c: RefCounted) -> bool: return c.on_rust()).size(), cloths.size()]
		)
	)
	var plan := _creatures[_body].plan
	for wing in plan.wings:
		var sizes := []
		for chain: Array in [wing.spar] + wing.rays:
			sizes.append(
				chain.map(func(i: int) -> float: return snappedf(plan.bones[i].length(), 0.01))
			)
		print(
			(
				"VEIL wing side %d pair %d hip %.2f: %s"
				% [wing.side, wing.pair, plan.hip_height, sizes]
			)
		)
	_creatures[_body].move_to(Vector2(-55.0, -88.0), 0.35)
	for i in _creatures.size():
		_creatures[i].visible = i == _body
	if _wind != Vector3.INF:
		RenderingServer.global_shader_parameter_set("wx_wind", _wind)
		if "wind" in _creatures[_body]:
			_creatures[_body].wind = _wind
	_label.visible = _rolling
	_label.position = Vector2(56, 44)
	_label.add_theme_font_size_override("font_size", 34)


func _process(delta: float) -> void:
	if _busy:
		return
	super._process(delta)
	var creature := _creatures[_body]
	if creature.has_method("veil_faults"):
		_costs.append(creature._veils.cost)
		var faults: Dictionary = creature.veil_faults()
		for key: String in faults:
			if faults[key] > _worst.get(key, [0.0, 0.0])[0]:
				_worst[key] = [faults[key], _time]
				for i in creature._veils.cloths.size():
					var cloth: RefCounted = creature._veils.cloths[i]
					var own: Dictionary = cloth.faults()
					if own.get(key, 0.0) >= faults[key]:
						_places[key] = (
							"wing %d fan %.2f %s" % [i, cloth.fold.fan, cloth.where.get(key, "")]
						)
	if not _rolling and Engine.get_process_frames() % 6 == 0:
		var hits := creature.veil_crossings()
		if hits > 0:
			_crossed += 1
			print("VEIL crossed %d at %.2f open %.2f" % [hits, _time, creature.rig.wings.opened()])
	if _time >= _probe.x and _time <= _probe.y:
		_tell(creature)
	if not _folder.is_empty() and not _rolling:
		_look_for_moment()
		if _time >= _record.x + _recorded / 30.0 and _time <= _record.y:
			_save_frame("film-%03d" % _recorded)
			_recorded += 1
	if _time >= _end:
		print("VEIL_FAULTS (m, seconde): ", _worst)
		print("VEIL worst at: ", _places)
		var sum := 0.0
		for cost in _costs:
			sum += cost
		_costs.sort()
		print(
			(
				"VEIL cost ms per frame: mean %.2f p95 %.2f max %.2f over %d"
				% [
					sum / maxi(_costs.size(), 1),
					_costs[int(_costs.size() * 0.95)],
					_costs[-1],
					_costs.size()
				]
			)
		)
		get_tree().quit()


# gdlint: disable=max-returns
func _ready_for(name: String) -> bool:
	var motor := _creatures[_body].motor
	var t := _time
	var top := cos(TAU * motor.beat - 0.9)
	match name.substr(3):
		"repos-profil", "repos-quart":
			return t >= 1.8
		"depliage":
			return _leapt >= 0.0 and t >= _leapt + 0.24
		"battement-haut":
			return t > 9.5 and motor.flap > 0.5 and top > 0.93
		"battement-bas":
			return t > 9.5 and motor.flap > 0.5 and top < -0.93
		"plane", "plane-profil", "plane-quart", "plane-face", "plane-dessous":
			return t >= 14.0
		"approche":
			return t >= 16.2 and motor.flying and motor.flap < 0.2
		"contre-jour":
			return t >= 15.0
		"pique":
			return t >= 15.9
		"cabre":
			return t > 16.5 and motor.flying and motor.brake > 0.5
		"contact":
			return _landed >= 0.0 and t >= _landed + 0.03
		"repli":
			return _landed >= 0.0 and t >= _landed + 0.24
		"sous-l-eau":
			return t >= 42.2
	return false


## La caméra du film : trois quarts, à distance fixe du corps.
func _save_frame(name: String) -> void:
	_busy = true
	_frame(VIEWS["depli" if _time < 9.0 else "pose"])
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(_folder.path_join("%s.jpg" % name), 0.9)
	_busy = false


## Pour chaque aile : ouverture, allongement, puis poignet et bout du premier rayon vus du corps.
func _tell(creature: Creature) -> void:
	var motor := creature.motor
	var into := Basis(Vector3.UP, motor.heading).transposed()
	var line := (
		"VEIL probe %.3f air %d brake %.2f tuck %.2f bank %.2f pitch %.2f"
		% [_time, motor.air, motor.brake, motor.tuck, motor.bank, motor.pitch]
	)
	for cloth: RefCounted in creature._veils.cloths:
		var at: Vector3 = cloth.fold.spar[0]
		var wrist: Vector3 = into * (cloth.fold.spar[-1] - at)
		var tip: Vector3 = into * (cloth.ray[cloth.ROWS - 1] + cloth.origin - at)
		line += (
			" | %d/%d o %.2f s %.2f w %s t %s"
			% [
				cloth.fold.wing.side,
				cloth.fold.wing.pair,
				cloth.fold.open,
				cloth.stretched() if cloth._born else 0.0,
				wrist.snappedf(0.1),
				tip.snappedf(0.1)
			]
		)
	print(line)
	var cloths: Array = creature._veils.cloths
	for a in cloths.size():
		for b in cloths.size():
			if a != b:
				var hits: int = creature._veils._pierced(cloths[a], cloths[b])
				if hits > 0:
					print("VEIL pierce %d in %d: %d" % [a, b, hits])


func _look_for_moment() -> void:
	if _touch >= 0.0:
		var k := _done.size()
		if k < 8 and _time >= _touch + 0.05 * (k - 2):
			_done[k] = true
			print("VEIL landing shot %d at %.2f" % [k, _time])
			_save_frame("atterrissage-%d" % k)
		return
	var due := []
	for shot: Array in BOARD:
		if not _done.has(shot[0]) and _ready_for(shot[0]):
			due = shot
			break
	if due.is_empty():
		return
	_done[due[0]] = true
	if not _only.is_empty() and not _only.has((due[0] as String).substr(3).get_slice("-", 0)):
		return
	_busy = true
	var creature := _creatures[_body]
	print("VEIL shot %s at %.2f open %.2f" % [due[0], _time, _creatures[_body].rig.wings.opened()])
	_frame(VIEWS[due[1]])
	for k in 3:
		await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.save_jpg(_folder.path_join("%s.jpg" % due[0]), 0.94)
	print("VEIL uneven %s bank %.3f:%s" % [due[0], creature.motor.bank, _uneven(creature)])
	_busy = false


## Écart entre chaque aile de droite et le miroir de sa jumelle : poignet et bout du premier rayon.
func _uneven(creature: Creature) -> String:
	var into := Basis(Vector3.UP, creature.motor.heading).transposed()
	var mirror := Vector3(-1, 1, 1)
	var text := ""
	for a: RefCounted in creature._veils.cloths:
		for b: RefCounted in creature._veils.cloths:
			if a.fold.wing.pair != b.fold.wing.pair or a.fold.wing.side >= b.fold.wing.side:
				continue
			var one: Vector3 = into * (a.fold.spar[-1] - a.fold.spar[0])
			var two: Vector3 = into * (b.fold.spar[-1] - b.fold.spar[0])
			var end: Vector3 = into * (a.ray[a.ROWS - 1] + a.origin - a.fold.spar[0])
			var other: Vector3 = into * (b.ray[b.ROWS - 1] + b.origin - b.fold.spar[0])
			text += (
				" pair %d wrist %.3f tip %.3f (y %.2f/%.2f)"
				% [
					a.fold.wing.pair,
					one.distance_to(two * mirror),
					end.distance_to(other * mirror),
					end.y,
					other.y
				]
			)
	return text


func _frame(view: Array) -> void:
	var creature := _creatures[_body]
	var middle := creature.rig.pose[0].origin.lerp(creature.eye_point(), 0.25)
	# Les vues de côté se prennent du côté du soleil, sauf à contre-jour.
	var side: float = _sunny_side(creature) * (view[3] if view.size() > 3 else 1.0)
	var yaw: float = creature.motor.heading + PI + wrapf(view[0] - PI, -PI, PI) * side
	var turn := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, view[1])
	var at: Vector3 = middle + turn * Vector3.BACK * view[2]
	# Sous l'eau aussi : la caméra reste au-dessus du fond.
	at.y = maxf(at.y, _ground.height_at(at.x, at.z) + 0.3)
	_camera.position = at
	_camera.look_at(middle)


func _drive(creature: Creature, _delta: float) -> void:
	_act(creature)


func _roam(index: int, _delta: float) -> void:
	_creatures[index].wish = Vector2.ZERO


func _look_around(index: int, _delta: float) -> void:
	var creature := _creatures[index]
	var turn := 0.9 * sin(_time * 0.9)
	var way := creature.motor.forward().rotated(turn) * 8.0
	creature.rig.look_target = creature.eye_point() + Vector3(way.x, -0.6, way.y)


func _act(creature: Creature) -> void:
	var t := _time
	var able := creature.motor
	var heading := able.heading
	creature.flap = false
	creature.climb = 0.0
	creature.brake = false
	creature.wish_speed = able.top_speed
	if t < 2.0:
		creature.wish = Vector2.ZERO
		return
	if t < 4.2:
		creature.wish_speed = able.walk_speed * 0.8
		heading = 0.35 + 0.5 * sin(t * 2.0)
	elif t < 7.0:
		heading = 0.35
	elif t < 33.0:
		if t < 7.1 and able.air == Creature.Motor.Air.GROUND:
			creature.jump()
		if _leapt < 0.0 and able.flying:
			_leapt = t
		creature.flap = t < 13.0 or (t > 17.5 and t < 19.0)
		creature.climb = 1.0 if t < 12.5 else 0.0
		if t < 8.4:
			heading = 0.35
		elif t > 16.0 and t < 20.0:
			heading += 1.2
		if t > 15.3 and t < 16.1:
			creature.climb = -0.9
		if t > 9.0 and able.air == Creature.Motor.Air.GROUND:
			creature.wish_speed = 0.0 if t > _landed + 2.5 else able.walk_speed * 0.8
			if _landed < 0.0:
				_landed = t
				print("VEIL landed at %.1f, stumble %.2f" % [t, able.stumble])
	else:
		if t < 33.05:
			var shore := Ground.POND + Vector2(-1.0, 0.25).normalized() * (Ground.POND_RADIUS + 3.0)
			if able.position.distance_to(shore) > 1.0:
				creature.move_to(shore, PI * 0.5)
				return
		creature.wish_speed = able.cruise_speed
		var away := Ground.POND - able.position
		heading = atan2(away.x, away.y) if t < 37.0 else heading + 0.7
		if t > 38.5:
			creature.climb = -0.9
	creature.wish = (
		Vector2(sin(heading), cos(heading)) if creature.wish_speed > 0.0 else Vector2.ZERO
	)


func _move_camera(delta: float) -> void:
	var creature := _creatures[_body]
	var t := _time
	var angle := 2.3 + 0.55 * t
	var far := 3.0
	if t > 4.2:
		angle = lerpf(1.45, 2.4, clampf((t - 5.0) / 6.0, 0.0, 1.0))
	if t > 7.0:
		far = lerpf(3.0, 5.2, smoothstep(7.0, 8.5, t))
	if _landed >= 0.0:
		far = lerpf(5.2, 2.8, smoothstep(0.0, 2.0, t - _landed))
		angle = 2.4 + 0.35 * maxf(t - _landed, 0.0)
	if t > 33.0:
		far = 3.6
		angle = 2.0
	var cut := t < 0.1 or absf(t - 33.1) < 0.1
	_distance = far if cut else lerpf(_distance, far, 1.0 - exp(-3.0 * delta))
	_yaw = lerp_angle(_yaw, creature.motor.heading + angle, 1.0 if cut else 1.0 - exp(-3.0 * delta))
	_tilt = -0.20 if t < 33.0 or t > 38.0 else -0.3
	var middle := creature.rig.pose[0].origin.lerp(creature.eye_point(), 0.4)
	_focus = middle if cut else _focus.lerp(middle, 1.0 - exp(-14.0 * delta))
	_focus = Vector3(middle.x, _focus.y, middle.z)
	var at := (
		_focus + Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _tilt) * Vector3.BACK * _distance
	)
	if not creature.motor.under:
		at.y = maxf(at.y, _ground.height_at(at.x, at.z) + 0.3)
	_camera.position = at
	_camera.look_at(_focus)


func _update_label() -> void:
	_label.text = _state_name(_creatures[_body]) if not _creatures.is_empty() else ""
