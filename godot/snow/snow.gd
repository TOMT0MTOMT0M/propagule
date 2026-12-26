extends Node3D
## La neige de la rive : manteau épais à congères, surface creusée par les corps, gerbes, poudre,
## neige sur le dos et sur les branches. Affichage seul : aucune règle ici.
##
## Branchement : `add_child(preload("res://snow/snow.gd").new(stage))` une fois les corps posés.
## `--snow=<mètres>` (essais) impose l'épaisseur au départ.

## Pour le son (force de 0 à 1) : une patte s'enfonce profond ; une gerbe part.
signal dug(force: float)
signal thrown(force: float)

const Trail := preload("res://landscape/trail.gd")
const Footprints := preload("res://landscape/footprints.gd")
const Spray := preload("spray.gd")
const SURFACE := preload("snow_surface.gdshader")
const COAT := preload("coat.gdshader")
const LivingSkin := preload("res://creature/scripts/living_skin.gd")
const Neves := preload("neves.gd")
## Côté de la carte des congères : celui de la carte proche du terrain.
const FIELD_RES := 512
## Surface fine : demi-côté, et demi-côté de la partie à 2,5 cm.
const HALF := 16.0
const CORE := 3.0
## Sous ce manteau, rien n'existe.
const THIN := 0.012
## Délai minimal entre deux `thrown`.
const THROW_GAP := 0.25

var _stage: Node
var _land: Node3D
## La carte des traces du paysage, commune à tous les sols.
var _map: Node
var _spray := Spray.new()
var _material := ShaderMaterial.new()
var _surface := MeshInstance3D.new()
var _field := Image.new()
var _bodies := {}
var _awake := true
var _quiet := 0.0
## Ce que la carte des congères lit, relevé au branchement ; le calcul attend la première neige.
var _down := Vector2.ZERO
var _blockers: Array = []
var _trees := PackedVector2Array()
var _shades: Array[Vector3] = []
var _lair := Vector2.ZERO
var _task := -1
var _baked := false


func _init(stage: Node) -> void:
	_stage = stage
	_land = stage.land
	_map = _land.trail.traces


func _ready() -> void:
	_land.trail.cover = depth_at
	add_child(_spray)
	if _stage.options.has("snow"):
		var state: RefCounted = _land.weather.sky.director.state
		state.snow_depth = float(_stage.options["snow"])
	_snapshot()
	_material.shader = SURFACE
	_land.ground.bind(_material)
	_land.trail.bind(_material)
	_surface.mesh = _grid()
	_surface.material_override = _material
	_surface.custom_aabb = AABB(Vector3(-HALF, -40.0, -HALF), Vector3(HALF * 2.0, 120.0, HALF * 2.0))
	_surface.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_surface)
	# Le givre permanent du lieu : des névés en relief.
	add_child(Neves.new(_stage))
	# Partie ouverte sous la neige : la carte est faite tout de suite, comme le reste du chargement.
	if _land.weather.sky.director.state.snow_depth > 0.002:
		_need_field(true)


func _exit_tree() -> void:
	_land.trail.cover = Callable()
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _snapshot() -> void:
	var wind: Vector3 = _land.weather.sky.director.state.wind()
	_down = Vector2(wind.x, wind.z).normalized() if Vector2(wind.x, wind.z).length() > 0.1 else Vector2(0.86, -0.51)
	_blockers = _land._remains.blockers.duplicate()
	_trees = _land._trees.duplicate()
	var seen := {}
	for list: Array in _land._crowns.values():
		for crown: Dictionary in list:
			var centre: Vector3 = crown.at
			if not seen.has(centre) and crown.wide > 0.8:
				seen[centre] = true
				_shades.append(Vector3(centre.x, centre.z, crown.wide * 1.25))
	_lair = _stage.den.place


## La carte des congères : lancée en fil à la première neige qui tombe ; `now` l'exige tout de suite.
func _need_field(now: bool) -> void:
	if _baked:
		return
	if _task < 0 and not now:
		_task = WorkerThreadPool.add_task(_bake_field)
		return
	if _task >= 0:
		if not now and not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	else:
		_bake_field()
	_baked = true
	var field := ImageTexture.create_from_image(_field)
	for material: ShaderMaterial in [_material, _land.ground.near_material, _land.ground.far_material]:
		material.set_shader_parameter("snow_mult", field)


## Congères sous le vent des obstacles, creux comblés, crêtes pelées, peu sous les arbres et le gîte.
func _bake_field() -> void:
	var ground: Node3D = _land.ground
	var side: float = ground.NEAR_SIZE
	var step := side / FIELD_RES
	var broad := FastNoiseLite.new()
	broad.seed = 11
	broad.frequency = 0.07
	var small := FastNoiseLite.new()
	small.seed = 12
	small.frequency = 0.3
	var down := _down
	var values := PackedFloat32Array()
	values.resize(FIELD_RES * FIELD_RES)
	var heights := PackedFloat32Array()
	heights.resize(FIELD_RES * FIELD_RES)
	for j in FIELD_RES:
		for i in FIELD_RES:
			heights[j * FIELD_RES + i] = ground.height((i + 0.5) * step - side * 0.5, (j + 0.5) * step - side * 0.5)
	var reach := 4
	for j in FIELD_RES:
		for i in FIELD_RES:
			var x := (i + 0.5) * step - side * 0.5
			var z := (j + 0.5) * step - side * 0.5
			var at := j * FIELD_RES + i
			var around := heights[j * FIELD_RES + maxi(i - reach, 0)] + heights[j * FIELD_RES + mini(i + reach, FIELD_RES - 1)]
			around += heights[maxi(j - reach, 0) * FIELD_RES + i] + heights[mini(j + reach, FIELD_RES - 1) * FIELD_RES + i]
			var hollow := clampf((around * 0.25 - heights[at]) * 1.6, -0.45, 0.8)
			var warp := Vector2(x, z) + down.orthogonal() * small.get_noise_2d(x * 0.4, z * 0.4) * 3.0
			# Allongées en travers du vent : des bancs, pas des taches rondes.
			var bank := broad.get_noise_2d(warp.dot(down) * 1.8, warp.dot(down.orthogonal()) * 0.7)
			values[at] = clampf(1.0 + bank * 1.1 + small.get_noise_2d(x, z) * 0.3 + hollow, 0.3, 2.2)
	for block: Vector3 in _blockers:
		_drift(values, Vector2(block.x, block.y), maxf(block.z, 0.3), down)
	for tree: Vector2 in _trees:
		_drift(values, tree, 0.45, down)
	for crown in _shades:
		_shade(values, Vector2(crown.x, crown.y), crown.z, 0.32)
	_shade(values, _lair, 2.6, 0.12)
	_field = Image.create_from_data(FIELD_RES, FIELD_RES, false, Image.FORMAT_RF, values.to_byte_array())


## Banc de neige sous le vent d'un obstacle, pelage léger au vent.
func _drift(values: PackedFloat32Array, at: Vector2, radius: float, down: Vector2) -> void:
	_each(at + down * radius * 2.0, radius * 5.0, func(index: int, spot: Vector2) -> void:
		var from := spot - at
		var along := from.dot(down) / radius
		var across := absf(from.dot(down.orthogonal())) / radius
		var lee := smoothstep(0.4, 1.4, along) * smoothstep(5.0, 1.6, along) * smoothstep(1.8, 0.4, across)
		var scour := smoothstep(2.4, 1.0, from.length() / radius) * smoothstep(0.5, -0.8, along)
		values[index] = minf(values[index] + lee * 1.0, 2.4) * (1.0 - scour * 0.55)
	)


func _shade(values: PackedFloat32Array, at: Vector2, radius: float, least: float) -> void:
	_each(at, radius, func(index: int, spot: Vector2) -> void:
		values[index] *= lerpf(least, 1.0, smoothstep(0.55, 1.0, spot.distance_to(at) / radius))
	)


func _each(at: Vector2, radius: float, run: Callable) -> void:
	var side: float = _land.ground.NEAR_SIZE
	var step := side / FIELD_RES
	var low := Vector2i(((at - Vector2.ONE * radius + Vector2.ONE * side * 0.5) / step).floor())
	var high := Vector2i(((at + Vector2.ONE * radius + Vector2.ONE * side * 0.5) / step).ceil())
	for j in range(maxi(low.y, 0), mini(high.y, FIELD_RES)):
		for i in range(maxi(low.x, 0), mini(high.x, FIELD_RES)):
			run.call(j * FIELD_RES + i, Vector2(i + 0.5, j + 0.5) * step - Vector2.ONE * side * 0.5)


## Épaisseur du manteau, la même que `snow_field.gdshaderinc` (sans les traces).
func depth_at(at: Vector2) -> float:
	var state: RefCounted = _land.weather.sky.director.state
	if state.snow_depth <= 0.002:
		return 0.0
	_need_field(true)
	var side: float = _land.ground.NEAR_SIZE
	var p := (at / side + Vector2.ONE * 0.5) * FIELD_RES - Vector2.ONE * 0.5
	p = p.clamp(Vector2.ZERO, Vector2.ONE * (FIELD_RES - 1.001))
	var i := Vector2i(p)
	var f := p - Vector2(i)
	var top := lerpf(_field.get_pixel(i.x, i.y).r, _field.get_pixel(i.x + 1, i.y).r, f.x)
	var bottom := lerpf(_field.get_pixel(i.x, i.y + 1).r, _field.get_pixel(i.x + 1, i.y + 1).r, f.x)
	var over: float = _land.ground.height(at.x, at.y) - 0.003 * at.y - state.river_rise
	return minf(state.snow_depth * lerpf(top, bottom, f.y), 0.5) * smoothstep(0.02, 0.2, over)


func _process(delta: float) -> void:
	if _stage.process_mode == PROCESS_MODE_DISABLED:
		return
	var state: RefCounted = _land.weather.sky.director.state
	var on: bool = state.snow_depth > THIN
	_quiet -= delta
	if state.snow_depth > 0.0 or state.snowfall > 0.0:
		_need_field(state.snow_depth > 0.002)
	# La rive n'inscrit pas encore ses corps elle-même (sans effet s'ils le sont déjà).
	_land.trail.add_body(_stage.player)
	_land.trail.add_body(_stage.hunter)
	_surface.visible = on
	_spray.visible = on
	# Ni manteau ni chute : rien ne se calcule, la carte des traces dort.
	if not on and state.snowfall <= 0.0:
		if _awake:
			_sleep()
		return
	_awake = true
	var at: Vector2 = _stage.player.motor.position
	var centre := at.snappedf(0.2)
	_surface.position = Vector3(centre.x, 0.0, centre.y)
	var patch := Vector4(centre.x, centre.y, HALF, 1.0 if on else 0.0)
	_material.set_shader_parameter("snow_patch", patch)
	for ground: ShaderMaterial in [_land.ground.near_material, _land.ground.far_material]:
		ground.set_shader_parameter("snow_patch", patch)
	for body: Node3D in _land.trail.bodies():
		_body(body, state, delta)
	if on:
		_spray.advance(delta, state.wind())


## Le manteau a disparu : le sol reprend toute la place et les voiles quittent les dos.
func _sleep() -> void:
	_awake = false
	for ground: ShaderMaterial in [_land.ground.near_material, _land.ground.far_material]:
		ground.set_shader_parameter("snow_patch", Vector4.ZERO)
	for held: Dictionary in _bodies.values():
		held.load = 0.0
		for part: MeshInstance3D in held.skins:
			if is_instance_valid(part):
				part.material_overlay = null
	_map.clear()


## Ce qu'on retient d'un corps d'une image à l'autre.
func _memory(body: Node3D) -> Dictionary:
	var held: Dictionary = _bodies.get(body, {})
	if not held.is_empty() and held.rig == body.rig:
		return held
	var coat := ShaderMaterial.new()
	coat.shader = COAT
	var skins: Array[MeshInstance3D] = []
	for part: Node in body.find_children("*", "MeshInstance3D", true, false):
		if part.get_script() == LivingSkin:
			skins.append(part)
	held = {
		"rig": body.rig,
		"lift": 0.0,
		"coat": coat,
		"skins": skins,
		"load": 0.0,
		"still": 0.0,
		"air": false,
		"beat": 0.0,
		"branch": 0.0,
		"feet": {},
		"bones": {},
	}
	Trail.listen(body, _on_step)
	_bodies[body] = held
	return held


## Jusqu'où ce corps enfonce la neige : les lourds vont au fond, les légers flottent un peu.
func _sink_of(body: Node3D) -> float:
	# Jamais plus de 0,6 fois la hauteur de hanche : une bête basse n'a pas de quoi creuser plus loin.
	return minf(clampf(0.05 + sqrt(body.motor.mass) * 0.038, 0.09, 0.36), body.plan.hip_height * 0.6)


func _body(body: Node3D, state: RefCounted, delta: float) -> void:
	var held := _memory(body)
	var able = body.motor
	var at: Vector2 = able.position
	var depth := depth_at(at)
	var afloat: bool = able.swimming or able.under
	var lift := maxf(depth - _sink_of(body), depth * 0.15) if not afloat else 0.0
	held.lift = lerpf(held.lift, lift, 1.0 - exp(-9.0 * delta))
	body.position.y += held.lift
	var airborne: bool = able.air == body.Motor.Air.FLIGHT
	if not _map.covers(at):
		held.air = airborne
		return
	var snowy := depth > 0.025
	var forward: Vector2 = able.forward()
	var ahead := Vector3(forward.x, 0.0, forward.y)
	var floor_y: float = _land.ground.height(at.x, at.y)
	var surface := Vector3(at.x, floor_y + depth, at.y)
	var size: float = body.plan.hip_height
	if snowy:
		_carve_feet(body, held)
		_carve_bones(body, held)
		# Course : les pattes arrachent la neige et la rejettent derrière et sur les côtés.
		if not airborne and able.speed > able.cruise_speed * 1.05:
			for foot in body.rig.feet:
				if foot.planted and randf() < delta * 16.0:
					_throw(body, clampf(able.speed / (able.cruise_speed * 2.0), 0.0, 1.0) * clampf(depth / 0.2, 0.2, 1.0))
					var spot := Vector3(foot.spot.x, floor_y + depth, foot.spot.z)
					_spray.burst(spot, floor_y, 34, size * 0.35, -ahead * 1.2 + Vector3.UP * 2.6, 2.4, 0.05, true, 1.0)
					_spray.burst(spot + Vector3.UP * 0.1, floor_y, 9, size * 0.4, -ahead * 0.5 + Vector3.UP * 1.5, 1.4, size * 0.38, false, 1.3)
		if held.air and not airborne:
			_throw(body, clampf(depth / 0.15, 0.3, 1.0))
			_map.blast(at, size * 1.5, depth * 0.55)
			_spray.burst(surface, floor_y, 90, size * 0.9, Vector3.UP * 1.0, 3.2, 0.04, true, 1.0)
			_spray.burst(surface + Vector3.UP * 0.1, floor_y, 70, size * 1.2, Vector3.UP * 0.4, 2.4, size * 0.36, false, 1.6)
		if airborne and not held.air:
			_throw(body, clampf(depth / 0.25, 0.2, 0.7))
			_map.blast(at, size * 1.2, depth * 0.4)
			_spray.burst(surface, floor_y, 45, size * 0.7, -ahead + Vector3.UP * 1.6, 1.8, 0.03, true, 0.9)
			_spray.burst(surface, floor_y, 30, size, Vector3.UP * 0.5, 2.0, size * 0.45, false, 1.4)
	# Le battement des ailes soulève la poudre tant qu'on est près du sol.
	held.beat -= delta
	var low: float = body.position.y + 1.0 - floor_y
	if snowy and able.flying and able.flap > 0.3 and low < 5.0 and held.beat <= 0.0:
		held.beat = 0.28
		var span: float = maxf(body.span(), size * 2.0)
		var force := 1.0 - low / 6.0
		_map.blast(at, span * 0.5, depth * 0.22 * force)
		for side: float in [-1.0, 1.0]:
			var wing := surface + Vector3(forward.y, 0.0, -forward.x) * side * span * 0.3
			_spray.burst(wing, floor_y, int(26.0 * force), span * 0.2, Vector3(forward.y, 0.0, -forward.x) * side * 2.2 + Vector3.UP * 0.9, 1.4, size * 0.5, false, 1.7)
	_dust_back(body, held, state, airborne, delta)
	_branches(body, held, state, delta)
	held.air = airborne


func _on_step(at: Vector3, _normal: Vector3, yaw: float, radius: float, body: Node3D) -> void:
	var flat := Vector2(at.x, at.z)
	var depth := depth_at(flat)
	if depth < 0.025:
		return
	var sink := minf(_sink_of(body), depth * 0.85)
	# La pression et la chute disent combien ce pas-là s'enfonce de plus ou de moins.
	var trail: Node = _land.trail
	var step_: Dictionary = trail.press_of(body, trail.leg_at(body, at), &"neige")
	if step_.is_empty():
		_map.paw(flat, yaw, maxf(radius * 4.8, 0.14 * minf(body.plan.hip_height / 0.35, 1.0)), sink)
	else:
		sink = minf(sink * clampf(sqrt(float(step_["pressure"]) / 25.0), 0.55, 1.6), depth * 0.95)
		_map.print_at(flat, yaw, step_["sole"], sink, 1.0, Footprints.small_of(step_["sole"]["width"]))
	# Profond : à partir de 6 cm ; 36 cm, le plus qu'un corps enfonce, vaut 1.
	if sink > 0.06:
		var heard := _heard(body, clampf((sink - 0.04) / 0.32, 0.0, 1.0))
		if heard >= 0.05:
			dug.emit(heard)
	var force := clampf(body.motor.speed / 3.0, 0.15, 1.0)
	var push: Vector3 = Vector3(sin(yaw), 0.0, cos(yaw)) * float(body.motor.speed) * 0.25
	var ground := at.y
	_spray.burst(Vector3(at.x, ground + depth, at.z), ground, int(4.0 + 14.0 * force), radius * 2.5, push + Vector3.UP * 0.8 * force, 0.5 + force, 0.028, true, 0.7)


## La force vue du joueur : ce que fait l'autre corps s'affaiblit avec la distance.
func _heard(body: Node3D, force: float) -> float:
	return force / (1.0 + body.motor.position.distance_to(_stage.player.motor.position) * 0.4)


func _throw(body: Node3D, force: float) -> void:
	if _quiet <= 0.0:
		_quiet = THROW_GAP
		thrown.emit(_heard(body, force))


## Une patte sous la surface creuse tout ce qu'elle parcourt : empreinte posée, patte qui traîne.
func _carve_feet(body: Node3D, held: Dictionary) -> void:
	for i in body.rig.feet.size():
		var foot = body.rig.feet[i]
		var flat := Vector2(foot.spot.x, foot.spot.z)
		var paw: float = body.plan.bones[body.plan.legs[i].paw].radius_head
		var floor_y: float = _land.ground.height(flat.x, flat.y)
		var sunk: float = floor_y + depth_at(flat) - (foot.spot.y + held.lift - paw * 0.3)
		var last: Vector2 = held.feet.get(i, flat)
		if sunk > 0.012:
			if last.distance_to(flat) > 1.0:
				last = flat
			if foot.planted:
				var soles: Array = _land.trail.footprints.feet_of(body)
				if soles.is_empty():
					_map.capsule(flat, flat, maxf(paw * 2.0, 0.055 * minf(body.plan.hip_height / 0.35, 1.0)), minf(sunk, 0.4))
				else:
					_map.print_at(flat, _land.trail.yaw_of(body, i), soles[i], minf(sunk, 0.4), 1.0, Footprints.small_of(soles[i]["width"]))
			elif sunk > _sink_of(body) * 0.8:
				# En l'air la patte ne fait qu'effleurer : une griffure entre deux empreintes.
				_map.capsule(last, flat, paw * 0.6, (sunk - _sink_of(body) * 0.8) * 1.2)
		held.feet[i] = flat


## Ventre, cou, queue et ailes : chaque os qui passe sous la surface ouvre un sillon.
func _carve_bones(body: Node3D, held: Dictionary) -> void:
	var bones: Array = body.plan.bones
	var shown: Array = body.rig.shown
	# Les pieds font les empreintes ; les jambes, elles, ne font qu'une entaille étroite et moins
	# profonde dans la neige profonde.
	var legs := {}
	var paws := {}
	for leg in body.plan.legs:
		paws[leg.paw] = true
		for index: int in leg.bones:
			legs[index] = true
	for i in mini(bones.size(), shown.size()):
		# Le pied a son empreinte : un sillon rond par-dessus l'effacerait.
		if paws.has(i):
			continue
		var leg_bone := legs.has(i)
		var bone = bones[i]
		var head: Vector3 = shown[i].origin
		var tail: Vector3 = shown[i] * (bone.rest.affine_inverse() * bone.tail)
		var radius: float = maxf(bone.radius_head, bone.radius_tail)
		var under: float = minf(head.y - bone.radius_head, tail.y - bone.radius_tail) + held.lift
		var mid := Vector2(head.x + tail.x, head.z + tail.z) * 0.5
		var sunk: float = _land.ground.height(mid.x, mid.y) + depth_at(mid) - under
		var last: Vector2 = held.bones.get(i, mid)
		held.bones[i] = mid
		if leg_bone:
			sunk -= 0.07
		if sunk < 0.015 or radius < 0.012:
			continue
		var a := Vector2(head.x, head.z)
		var b := Vector2(tail.x, tail.z)
		var wide := radius * (0.8 if leg_bone else 1.15)
		_map.capsule(a, b, wide, minf(sunk, 0.4))
		# Entre deux images, le flanc balaie aussi.
		if last.distance_to(mid) > wide and last.distance_to(mid) < 1.0:
			_map.capsule(last, mid, wide, minf(sunk, 0.4))


## La neige se pose sur un dos immobile, et tombe quand le corps s'élance ou décolle.
func _dust_back(body: Node3D, held: Dictionary, state: RefCounted, airborne: bool, delta: float) -> void:
	var able = body.motor
	held.still = held.still + delta if able.speed < 0.25 and not airborne else 0.0
	if held.still > 1.0:
		held.load = minf(held.load + state.snowfall * delta / 5.0, 1.0)
	var shaken: bool = (airborne and not held.air) or able.speed > able.walk_speed * 1.3
	if able.swimming or able.under:
		held.load = 0.0
	elif held.load > 0.12 and shaken:
		var back: Vector3 = body.rig.shown[body.plan.trunk[0]].origin + Vector3.UP * held.lift
		var ground: float = _land.ground.height(back.x, back.z)
		var size: float = body.plan.hip_height
		_spray.burst(back + Vector3.UP * 0.12, ground, int(80.0 * held.load), size * 0.8, Vector3.UP * 0.8, 1.6, 0.025, true, 1.1)
		_spray.burst(back + Vector3.UP * 0.15, ground, int(24.0 * held.load), size * 0.7, Vector3.UP * 0.5, 1.2, size * 0.25, false, 1.2)
		held.load = 0.0
	elif able.speed > 0.25:
		held.load = maxf(held.load - delta * 0.12, 0.0)
	held.coat.set_shader_parameter("amount", held.load)
	# Le voile n'est dessiné que s'il y a quelque chose à voir.
	var worn: Material = held.coat if held.load > 0.001 else null
	for part: MeshInstance3D in held.skins:
		if part.material_overlay != worn:
			part.material_overlay = worn


## Heurter un tronc ou un houppier fait tomber ce qu'il portait.
func _branches(body: Node3D, held: Dictionary, state: RefCounted, delta: float) -> void:
	held.branch -= delta
	if held.branch > 0.0 or state.snow_depth < 0.02 or body.motor.speed < 0.3:
		return
	var at: Vector2 = body.motor.position
	var here := Vector3(at.x, body.position.y + 1.0, at.y)
	var struck: bool = body.motor.flying and _land.crown_push(here, body.plan.hip_height) != Vector2.ZERO
	var brushed: bool = not body.motor.flying and _land.tree_gap(at) < 0.9
	if not struck and not brushed:
		return
	held.branch = 4.0
	var ground: float = _land.ground.height(at.x, at.y)
	var top := here if struck else Vector3(at.x, ground + 3.0, at.y)
	_spray.burst(top, ground, 220, 1.1, Vector3.DOWN * 0.4, 0.8, 0.028, true, 1.8)
	_spray.burst(top, ground, 45, 1.0, Vector3.DOWN * 0.8, 0.7, 0.2, false, 2.4)


## Grille à pas variable : 2,5 cm près du corps, de plus en plus lâche vers le bord.
func _grid() -> ArrayMesh:
	var half := PackedFloat32Array()
	var x := 0.0
	var step := 0.03
	while x < HALF - 0.001:
		half.append(x)
		if x >= CORE:
			step = minf(step * 1.06, 0.3)
		x += step
	half.append(HALF)
	var line := PackedFloat32Array()
	for i in range(half.size() - 1, 0, -1):
		line.append(-half[i])
	line.append_array(half)
	var side := line.size()
	var vertices := PackedVector3Array()
	vertices.resize(side * side)
	var normals := PackedVector3Array()
	normals.resize(side * side)
	normals.fill(Vector3.UP)
	for j in side:
		for i in side:
			vertices[j * side + i] = Vector3(line[i], 0.0, line[j])
	var indices := PackedInt32Array()
	indices.resize((side - 1) * (side - 1) * 6)
	var k := 0
	for j in side - 1:
		for i in side - 1:
			var a := j * side + i
			for index: int in [a, a + 1, a + side, a + 1, a + side + 1, a + side]:
				indices[k] = index
				k += 1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	print("SNOW: surface %d vertices" % vertices.size())
	return mesh
