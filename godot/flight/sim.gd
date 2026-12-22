extends RefCounted
## Physique d'une créature pilotée : sol, air (portance, traînée, battement), eau.
## La portance est vraie ; l'aide choisit l'angle d'attaque qui tient la pente demandée.

const Body := preload("body.gd")
const G := 9.81
## Coup de pouce de jeu sur les vitesses dans l'eau (la formule donne la nature).
const WATER_GAME := 1.25

enum { GROUND, AIR, SURFACE, WATER }

var body: Body
var terrain: Node3D
var mode := GROUND
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var heading := 0.0
var pitch := 0.0
var bank := 0.0
var breath := 1.0
var oxygen := 1.0
var tuck := 0.0
var brake := 0.0
var flap := 0.0
var phase := 0.0
var load_factor := 1.0
var airspeed := 0.0
var updraft := 0.0
var stall := 0.0
var tumble := 0.0
var crouch := 0.0
var stroke := 0.0
var rhythm := 0.0
var power_used := 0.0
var time := 0.0
var events: Array = []
var message := ""
var _message_left := 0.0
var _stroke_time := 9.0
var _space := false
var _airborne := 0.0


func setup(new_body: Body, at: Vector3, new_heading: float, speed := 0.0) -> void:
	body = new_body
	pos = at
	heading = new_heading
	vel = forward_flat() * speed
	mode = AIR
	if at.y <= terrain.height(at.x, at.z) + 0.3:
		mode = GROUND
	elif at.y < 0.05:
		mode = WATER
	pitch = 0.0
	bank = 0.0
	breath = 1.0
	oxygen = 1.0
	tuck = 0.0
	brake = 0.0
	flap = 0.0
	stall = 0.0
	tumble = 0.0
	_airborne = 1.0 if mode == AIR else 0.0


func say(text: String, seconds := 2.0) -> void:
	message = text
	_message_left = seconds


func forward_flat() -> Vector3:
	return Vector3(sin(heading), 0.0, cos(heading))


func ride_height() -> float:
	return body.length_m * 0.28


func basis() -> Basis:
	var f := Vector3(sin(heading) * cos(pitch), sin(pitch), cos(heading) * cos(pitch))
	var x := Vector3.UP.cross(f).normalized()
	return Basis(x, f.cross(x), f) * Basis(Vector3.BACK, bank)


## `input` : turn, pitch (+ = cabrer), flap, tuck, brake.
func step(dt: float, input: Dictionary) -> void:
	time += dt
	_message_left -= dt
	if _message_left <= 0.0:
		message = ""
	var pressed: bool = input.flap and not _space
	var released: bool = not input.flap and _space
	_space = input.flap
	_stroke_time += dt
	power_used = 0.0
	tumble = maxf(tumble - dt, 0.0)
	var wet := mode == WATER or mode == SURFACE
	tuck = move_toward(tuck, 1.0 if input.tuck and mode == AIR else 0.0, dt * 3.5)
	brake = move_toward(brake, 1.0 if input.brake and mode == AIR else 0.0, dt * 4.0)
	match mode:
		GROUND:
			_ground(dt, input, released)
		AIR:
			_air(dt, input, pressed)
		_:
			_water(dt, input, pressed)
	if not wet:
		oxygen = minf(oxygen + dt * 0.7, 1.0)


func _spend(watts: float, dt: float) -> void:
	power_used = watts
	breath = clampf(breath - (watts - body.sustained_power_w * 0.6) * dt / body.breath_j, 0.0, 1.0)


func _rest(dt: float, rate := 1.0) -> void:
	breath = minf(breath + body.sustained_power_w * 0.9 * rate * dt / body.breath_j, 1.0)
	if body.sustained_power_w <= 0.0:
		breath = minf(breath + 0.12 * dt, 1.0)


func _ground(dt: float, input: Dictionary, released: bool) -> void:
	heading -= float(input.turn) * dt * 2.6
	var wish := 0.0
	if input.pitch < -0.2:
		wish = body.run_speed * (1.0 if breath > 0.05 else 0.5)
	elif input.pitch > 0.4:
		wish = -body.run_speed * 0.25
	var speed := vel.dot(forward_flat())
	speed = move_toward(speed, wish, dt * body.run_speed * 1.6)
	vel = forward_flat() * speed
	pos += vel * dt
	pos.y = terrain.height(pos.x, pos.z) + ride_height()
	var n: Vector3 = terrain.normal(pos.x, pos.z)
	pitch = lerpf(pitch, -asin(clampf(n.dot(forward_flat()), -0.7, 0.7)), 1.0 - exp(-10.0 * dt))
	bank = lerpf(bank, 0.0, 1.0 - exp(-8.0 * dt))
	airspeed = (vel - terrain.air(pos, time)).length()
	updraft = 0.0
	load_factor = 1.0
	phase += absf(speed) * dt / maxf(body.length_m, 0.2) * 3.5
	flap = move_toward(flap, 0.0, dt * 3.0)
	_rest(dt, 1.6)
	crouch = move_toward(crouch, 1.0 if input.flap else 0.0, dt * 4.0)
	var off_edge: bool = terrain.height(pos.x + vel.x * 0.2, pos.z + vel.z * 0.2) < pos.y - ride_height() - 2.5
	if released or off_edge:
		var power := 0.6 + 0.4 * crouch if released else 0.2
		vel.y = body.jump_speed * power
		pos.y += 0.05
		mode = AIR
		_airborne = 0.0
		crouch = 0.0
		phase = 0.0
		breath = maxf(breath - 0.04, 0.0)
		events.append(["jump", pos])
		say("Envol" if body.wing_area_m2 > 0.0 else "Bond", 1.2)
	if pos.y - ride_height() < -0.2:
		mode = SURFACE
		events.append(["splash", pos, 1.0])


func _air(dt: float, input: Dictionary, _pressed: bool) -> void:
	_airborne += dt
	var wind: Vector3 = terrain.air(pos, time)
	updraft = wind.y
	var rel := vel - wind
	airspeed = maxf(rel.length(), 0.1)
	var dir := rel / airspeed
	var gamma := asin(clampf(dir.y, -1.0, 1.0))
	var winged := body.wing_area_m2 > 0.0
	var spread := 1.0 - 0.82 * tuck

	var target_bank: float = float(input.turn) * lerpf(0.95, 1.25, tuck)
	bank = lerpf(bank, target_bank, 1.0 - exp(-(4.5 if body.mass_kg < 1.0 else 2.6) * dt))

	# Pente visée : neutre = plané à finesse maximale ; le manche cabre ou pique.
	var target := 0.0
	if winged:
		target = -atan(1.0 / body.glide_ratio)
	var stick: float = input.pitch
	target += stick * (0.75 if stick > 0.0 else 0.95)
	target -= tuck * 0.95 * (1.0 - maxf(stick, 0.0))

	var lift := Vector3.ZERO
	var drag_coefficient := 0.0
	var q := 0.5 * 1.2 * airspeed * airspeed
	var area := body.wing_area_m2 * spread
	var cl := 0.0
	stall = move_toward(stall, 0.0, dt * 1.5)
	if winged:
		var right := dir.cross(Vector3.UP).normalized()
		var up := right.cross(dir).normalized()
		var want := G * (cos(gamma) / maxf(cos(bank), 0.45) + airspeed * 1.9 * (target - gamma) / G)
		if input.flap:
			want = maxf(want, G * cos(gamma))
		var cl_max := 1.5 + 0.35 * brake + (0.3 if input.flap else 0.0)
		cl = clampf(body.mass_kg * want / maxf(q * area, 0.001), -0.5, cl_max)
		# Décrochage doux : trop lent et trop cabré, l'aile lâche et le nez tombe.
		if airspeed < body.min_speed * 0.92 and not input.flap and brake < 0.5 and _airborne > 1.0:
			if stall < 0.05:
				say("Décrochage : rendez la main", 1.6)
			stall = 1.0
		cl *= 1.0 - 0.55 * stall
		var max_load := 4.5 * body.weight()
		var l := clampf(q * area * cl, -max_load, max_load)
		cl = l / maxf(q * area, 0.001)
		lift = up.rotated(dir, bank) * l
		drag_coefficient = body.base_drag + cl * cl / (PI * 0.8 * body.aspect * maxf(spread, 0.3))
		load_factor = l / body.weight()
	var body_cda := 0.0055 * pow(body.mass_kg, 2.0 / 3.0)
	var drag := q * (area * drag_coefficient + body_cda * (1.0 + 7.0 * brake))
	drag += q * area * brake * 0.25 + maxf(airspeed - 46.0, 0.0) * body.mass_kg
	var force := lift - dir * drag + Vector3.DOWN * body.weight()

	# Battement : de la puissance, donc de la poussée d'autant plus forte qu'on va lentement.
	var flapping: bool = input.flap and winged and tuck < 0.5
	flap = move_toward(flap, 1.0 if flapping else 0.0, dt * 5.0)
	var rate := flap_frequency()
	if flap > 0.01:
		phase += dt * TAU * rate * (0.85 + 0.3 * flap)
	if flapping:
		var watts := body.sustained_power_w
		if breath > 0.02:
			watts = maxf(body.sustained_power_w, body.peak_power_w * 0.8)
		else:
			say("À bout de souffle : planez", 0.5)
		if body.mass_kg < 1.0:
			watts *= 0.6
		# Au départ, lentement, chaque battement coûte bien plus cher.
		_spend(watts * (1.0 + 1.6 * clampf(1.0 - airspeed / body.cruise_speed, 0.0, 1.0)), dt)
		var slow := maxf(airspeed, body.min_speed * 0.75)
		var thrust := minf(watts * 0.7 / slow, body.weight() * 0.6)
		var pulse := 1.0 + 0.75 * sin(phase)
		var aim := (dir * Vector3(1, 0, 1)).normalized()
		if aim.length() < 0.5:
			aim = forward_flat()
		aim = (aim + Vector3.UP * (0.28 + 0.4 * maxf(stick, 0.0))).normalized()
		force += aim * thrust * pulse * flap
		# Stationnaire ou décollage sur place : seulement si la pointe le permet.
		if body.peak_power_w >= body.hover_power_w and breath > 0.02:
			var slowness := clampf(1.0 - airspeed / body.min_speed, 0.0, 1.0)
			force += Vector3.UP * body.weight() * 1.1 * slowness * flap
	else:
		_rest(dt, 1.0 - 0.5 * absf(input.turn))

	vel += force / body.mass_kg * dt
	# Arrondi aidé : freiner près du sol amortit la chute et casse la vitesse.
	var agl: float = pos.y - maxf(terrain.height(pos.x, pos.z), 0.0)
	if winged and brake > 0.5 and agl < 1.5 + body.span_m:
		vel.y = lerpf(vel.y, -1.2, 1.0 - exp(-5.0 * dt))
		var flat_speed := Vector2(vel.x, vel.z).length()
		if flat_speed > body.min_speed * 0.5:
			var cut := 1.0 - minf(5.0 * dt / flat_speed, 0.5)
			vel.x *= cut
			vel.z *= cut
	pos += vel * dt
	var flat := Vector2(vel.x - wind.x, vel.z - wind.z)
	if flat.length() > 1.0:
		var course := atan2(flat.x, flat.y)
		heading = lerp_angle(heading, course, 1.0 - exp(-6.0 * dt))
	if airspeed < body.min_speed * 0.8 or not winged:
		heading -= float(input.turn) * dt * 1.8
	var nose := gamma + (cl - 0.5) * 0.12 + brake * 0.65 - stall * 0.45
	if airspeed < body.min_speed * 0.5:
		nose = 0.25 * flap
	pitch = lerp_angle(pitch, clampf(nose, -1.45, 1.3), 1.0 - exp(-8.0 * dt))
	for axis in [0, 2]:
		if absf(pos[axis]) > 400.0:
			pos[axis] = clampf(pos[axis], -400.0, 400.0)
			vel[axis] = -vel[axis]
			heading = atan2(vel.x, vel.z)
	_touch(input)


func _touch(_input: Dictionary) -> void:
	var ground: float = terrain.height(pos.x, pos.z)
	if pos.y < 0.0 and ground < -0.2:
		var speed := vel.length()
		var steep := clampf(-vel.y / maxf(speed, 0.1), 0.0, 1.0)
		var clean := tuck > 0.5 or steep > 0.55
		events.append(["splash", Vector3(pos.x, 0, pos.z), clampf(speed / 12.0, 0.4, 2.5)])
		mode = WATER
		if clean:
			vel *= 0.62
			say("Plongeon", 1.5)
		elif -vel.y < 2.5:
			vel *= 0.45
			vel.y = 0.0
			mode = SURFACE
			say("Amerrissage", 1.5)
		else:
			vel *= 0.25
			say("Plat !", 1.5)
		return
	if pos.y > ground + ride_height():
		return
	pos.y = ground + ride_height()
	var n: Vector3 = terrain.normal(pos.x, pos.z)
	var into := -vel.dot(n)
	var ground_speed := Vector2(vel.x, vel.z).length()
	if _airborne < 0.25:
		vel.y = maxf(vel.y, 0.0)
		return
	var soft := maxf(body.min_speed * 0.95, 6.0)
	if into < 3.0 and ground_speed < soft:
		say("Atterrissage propre", 1.8)
		events.append(["land", pos])
	else:
		say("Roulade !", 1.8)
		tumble = 0.8
		breath = maxf(breath - clampf((into + ground_speed * 0.3) * 0.04, 0.1, 0.6), 0.0)
		events.append(["crash", pos])
		vel *= 0.35
	vel.y = 0.0
	mode = GROUND


func flap_frequency() -> float:
	if body.wing_area_m2 <= 0.0:
		return 2.0
	# Pennycuick 1990.
	return 1.08 * pow(body.mass_kg, 1.0 / 3.0) * sqrt(G) / body.span_m * pow(body.wing_area_m2, -0.25) * pow(1.2, -1.0 / 3.0)


func swim_frequency() -> float:
	# Strouhal 0,3, amplitude 0,2 longueur.
	return clampf(0.3 * maxf(body.dive_speed, 1.0) / (0.2 * body.length_m), 0.7, 5.0)


func _water(dt: float, input: Dictionary, pressed: bool) -> void:
	airspeed = vel.length()
	updraft = 0.0
	load_factor = 1.0
	flap = move_toward(flap, 0.0, dt * 3.0)
	var top := body.dive_speed * WATER_GAME
	var at_surface := mode == SURFACE
	var burst := 1.0
	stroke = maxf(stroke - dt * swim_frequency() * 1.3, 0.0)
	# Coups de nage : en rythme, ils portent plus.
	var period := 1.0 / swim_frequency()
	if pressed:
		var good := absf(_stroke_time - period) < period * 0.3
		rhythm = minf(rhythm + 0.25, 1.0) if good else maxf(rhythm - 0.34, 0.0)
	if input.flap and (pressed or _stroke_time >= period * 1.15):
		_stroke_time = 0.0
		stroke = 1.0
		events.append(["stroke", pos])
		if breath > 0.05:
			burst = 1.35
		breath = maxf(breath - 0.025, 0.0)
	rhythm = maxf(rhythm - dt * 0.12, 0.0)
	var swimming: bool = input.flap
	if not swimming:
		_rest(dt, 1.0)

	var turn_rate := 2.2 if body.mass_kg < 1.0 else 1.7
	heading -= float(input.turn) * dt * turn_rate
	bank = lerpf(bank, float(input.turn) * 0.7, 1.0 - exp(-4.0 * dt))
	var target_pitch: float = float(input.pitch) * 1.25
	if at_surface:
		target_pitch = minf(target_pitch, 0.0)
	pitch = lerpf(pitch, target_pitch, 1.0 - exp(-3.2 * dt))
	var f := basis().z
	phase += dt * TAU * swim_frequency() * clampf(0.25 + vel.length() / maxf(top, 0.1), 0.25, 1.3)

	# Traînée en v² calée sur la vitesse de croisière : longue glisse après le coup.
	var cruise := (body.surface_speed * WATER_GAME if at_surface else top) * (1.0 + 0.2 * rhythm)
	var k := 0.85 / maxf(cruise, 0.3)
	var speed := vel.length()
	# Courir sur l'eau pour s'envoler : le corps sort, la traînée tombe.
	var running: bool = at_surface and input.flap and input.pitch > 0.3 and body.flight_mode() != "aucun"
	if running:
		k *= 0.04
	if speed > 0.001:
		var decel := k * speed * speed * 0.55 + (0.02 if running else 0.12) * speed
		if input.brake:
			decel += speed * 2.0
		vel -= vel / speed * minf(decel * dt, speed)
	if swimming:
		var push := (k * cruise * cruise * 0.55 + 0.12 * cruise) * 1.15
		vel += f * push * burst * dt
	if stroke > 0.5 and burst > 1.0:
		vel += f * cruise * 0.6 * dt
	# L'eau tient les flancs : la vitesse suit le nez.
	var along := f * vel.dot(f)
	var side := vel - along
	vel = along + side * exp(-3.0 * dt)
	var buoyancy := clampf(G * (1000.0 / body.density_kg_m3 - 1.0), -1.0, 1.6)

	var float_line := -0.04 * body.length_m
	if at_surface:
		vel.y = 0.0
		pos.y = lerpf(pos.y, float_line + sin(time * 2.2) * 0.02, 1.0 - exp(-6.0 * dt))
		oxygen = minf(oxygen + dt * 0.8, 1.0)
		breath = minf(breath + dt * 0.04, 1.0)
		if input.pitch < -0.3 or input.tuck:
			mode = WATER
			vel.y = -1.2
			pitch = -0.7
			events.append(["splash", pos, 0.35])
		# Envol depuis l'eau : courir sur la surface en battant.
		elif running:
			vel += forward_flat() * 4.5 * dt
			flap = 1.0
			phase += dt * TAU * flap_frequency()
			_spend(body.peak_power_w * 0.6, dt)
			if Vector2(vel.x, vel.z).length() > body.min_speed * 0.55:
				mode = AIR
				_airborne = 0.0
				vel.y = body.jump_speed
				pos.y = 0.15
				events.append(["splash", pos, 0.8])
				say("Envol depuis l'eau", 1.5)
	else:
		vel.y += buoyancy * dt * (0.4 if swimming else 1.0)
		oxygen = maxf(oxygen - dt / body.breath_hold_s, 0.0)
		if oxygen < 0.25:
			say("Air ! Remontez respirer", 0.4)
		if oxygen <= 0.0:
			vel.y += 3.0 * dt
			pitch = lerpf(pitch, 0.9, 1.0 - exp(-2.0 * dt))
		if pos.y > -0.1 and vel.y >= -0.3:
			var leap := body.length_m * 0.6 + 0.4
			if vel.y > 1.8 and speed > leap + 1.5:
				mode = AIR
				_airborne = 0.0
				pos.y = 0.1
				vel *= 1.25
				events.append(["splash", pos, 1.2])
				say("Bond !", 1.2)
				return
			mode = SURFACE
			events.append(["breathe", pos])
	pos += vel * dt
	var floor_y: float = terrain.height(pos.x, pos.z) + ride_height()
	if pos.y < floor_y:
		pos.y = floor_y
		vel.y = maxf(vel.y, 0.0)
		if terrain.height(pos.x, pos.z) > -0.15:
			mode = GROUND
