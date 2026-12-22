extends Node3D
## Corps simple et lisible, entièrement procédural, reconstruit à chaque image.
## +Z devant, +Y dessus.

const Sim := preload("sim.gd")

var kind := 0
var tips: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _mesh := ImmediateMesh.new()
var _material := ShaderMaterial.new()
var _fold := 1.0
var _gape := 0.0
var _phase := 0.0

const PALETTES := [
	# dos, ventre, aile, bout, accent
	[Color(0.03, 0.16, 0.2), Color(0.75, 0.68, 0.52), Color(0.05, 0.24, 0.3), Color(0.015, 0.03, 0.05), Color(0.9, 0.32, 0.05)],
	[Color(0.32, 0.27, 0.22), Color(0.8, 0.77, 0.68), Color(0.2, 0.17, 0.14), Color(0.02, 0.018, 0.018), Color(0.7, 0.42, 0.08)],
	[Color(0.07, 0.03, 0.09), Color(0.22, 0.09, 0.14), Color(0.3, 0.07, 0.1), Color(0.55, 0.16, 0.07), Color(0.1, 0.95, 0.75)],
	[Color(0.02, 0.06, 0.05), Color(0.55, 0.56, 0.38), Color(0.09, 0.16, 0.07), Color(0.02, 0.04, 0.02), Color(0.85, 0.55, 0.1)],
]


func _ready() -> void:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode cull_disabled;
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.6;
	float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	EMISSION = COLOR.rgb * rim * 0.5 + COLOR.rgb * (1.0 - COLOR.a) * 3.0;
	BACKLIGHT = COLOR.rgb * 0.35;
}
"""
	_material.shader = shader
	var instance := MeshInstance3D.new()
	instance.mesh = _mesh
	add_child(instance)


func _tri(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	var n := (c - a).cross(b - a).normalized()
	for pair: Array in [[a, ca], [b, cb], [c, cc]]:
		_mesh.surface_set_color(pair[1])
		_mesh.surface_set_normal(n)
		_mesh.surface_add_vertex(pair[0])


## Feuille réglée entre deux bords de même longueur.
func _sheet(lead: Array, trail: Array, colors_lead: Array, colors_trail: Array) -> void:
	for i in lead.size() - 1:
		var m0: Vector3 = (lead[i] as Vector3).lerp(trail[i], 0.45)
		var m1: Vector3 = (lead[i + 1] as Vector3).lerp(trail[i + 1], 0.45)
		var c0: Color = (colors_lead[i] as Color).lerp(colors_trail[i], 0.35)
		var c1: Color = (colors_lead[i + 1] as Color).lerp(colors_trail[i + 1], 0.35)
		_tri(lead[i], lead[i + 1], m1, colors_lead[i], colors_lead[i + 1], c1)
		_tri(lead[i], m1, m0, colors_lead[i], c1, c0)
		_tri(m0, m1, trail[i + 1], c0, c1, colors_trail[i + 1])
		_tri(m0, trail[i + 1], trail[i], c0, colors_trail[i + 1], colors_trail[i])


func _tube(points: Array, radii: Array, squash: float, top: Color, belly: Color) -> void:
	var sides := 10
	var rings := []
	for i in points.size():
		var f: Vector3 = (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var x := Vector3.UP.cross(f).normalized()
		var y := f.cross(x)
		var ring := []
		for k in sides:
			var a := TAU * k / sides
			ring.append(points[i] + (x * cos(a) + y * sin(a) * squash) * float(radii[i]))
		rings.append(ring)
	for i in points.size() - 1:
		for k in sides:
			var j := (k + 1) % sides
			var c0 := belly.lerp(top, smoothstep(-0.35, 0.45, sin(TAU * k / sides)))
			var c1 := belly.lerp(top, smoothstep(-0.35, 0.45, sin(TAU * j / sides)))
			_tri(rings[i][k], rings[i + 1][k], rings[i + 1][j], c0, c0, c1)
			_tri(rings[i][k], rings[i + 1][j], rings[i][j], c0, c1, c1)


func _eyes(head: Vector3, radius: float, color: Color) -> void:
	for s in [-1.0, 1.0]:
		var at := head + Vector3(s * radius * 0.82, radius * 0.25, radius * 0.25)
		_tube([at - Vector3(0, 0, radius * 0.22), at, at + Vector3(0, 0, radius * 0.22)],
			[0.002, radius * 0.24, 0.002], 1.0, color, color)


func animate(sim: Sim, dt: float) -> void:
	var b := sim.body
	var ease := 1.0 - exp(-9.0 * dt)
	var wet := sim.mode == Sim.WATER
	var target := 0.0
	if sim.mode == Sim.GROUND:
		target = 1.0 - sim.crouch * 0.5
	elif sim.mode == Sim.SURFACE:
		target = 0.9 if sim.flap < 0.1 else 0.0
	elif wet:
		target = 0.72 if b.swim_mode == "wings" else (0.95 if b.swim_mode == "paddle" else 0.0)
	else:
		target = sim.tuck
	_fold = lerpf(_fold, target, ease)
	_phase = sim.phase
	_mesh.clear_surfaces()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _material)
	var colors: Array = PALETTES[kind]
	if b.swim_mode == "tail":
		_swimmer(sim, colors)
	else:
		_flyer(sim, colors)
	_mesh.surface_end()


func _flyer(sim: Sim, colors: Array) -> void:
	var b := sim.body
	var l := b.length_m
	var membrane := kind == 2
	var sway := sin(_phase) * 0.03 * l * sim.flap
	var ray := sim.mode == Sim.WATER and b.swim_mode == "ray"
	# Corps, cou et tête.
	var head := Vector3(0, l * (0.1 if not membrane else 0.02) - sway, l * 0.62)
	if sim.mode == Sim.GROUND:
		head.y += l * 0.22
	var points := [
		Vector3(0, 0, -l * 0.55), Vector3(0, 0, -l * 0.35), Vector3(0, -sway, -l * 0.08),
		Vector3(0, -sway, l * 0.2), Vector3(0, head.y * 0.4, l * 0.38), head, head + Vector3(0, 0, l * 0.13),
	]
	var radii := [0.02 * l, 0.085 * l, 0.165 * l, 0.15 * l, 0.085 * l, 0.11 * l, 0.045 * l]
	_tube(points, radii, 0.9, colors[0], colors[1])
	_tube([head + Vector3(0, 0, l * 0.11), head + Vector3(0, -l * 0.015, l * (0.2 if kind == 0 else 0.33))],
		[0.042 * l, 0.004], 0.7, colors[4] * Color(1, 1, 1, 1), colors[4])
	_eyes(head, 0.11 * l, Color(0.01, 0.01, 0.01) if not membrane else Color(colors[4], 0.2))

	var half := b.span_m * 0.5
	var area_chord := b.wing_area_m2 / b.span_m
	for index in 2:
		var s := 1.0 if index == 0 else -1.0
		var lengths := [half * 0.26, half * 0.33, half * 0.41]
		var amp := 0.85 if kind == 0 else (0.55 if kind == 1 else 0.7)
		var f := sim.flap
		var load := clampf(sim.load_factor - 1.0, -0.8, 2.5)
		var lift := []
		var sweep := []
		# Dièdre de plané, battement en onde du bras au bout, flexion sous la charge.
		lift.append(0.08 + amp * sin(_phase) * f)
		lift.append(0.06 + amp * 1.15 * sin(_phase - 0.55) * f + load * 0.05)
		lift.append(-0.02 + amp * 1.35 * sin(_phase - 1.2) * f + load * 0.14)
		var upstroke := maxf(cos(_phase - 0.4), 0.0) * f
		sweep = [-0.22, 0.08, 0.28]
		sweep[1] += upstroke * 0.35 + sim.brake * -0.25
		sweep[2] += upstroke * 0.6 + sim.brake * -0.35
		if ray:
			for k in 3:
				lift[k] = 0.5 * sin(_phase - k * 0.9) * (k + 1) / 2.0
		var folded_lift := [-0.3, -0.4, -0.5]
		var folded_sweep := [0.25, -0.55, 1.45]
		if sim.tuck > 0.3 and sim.mode == Sim.AIR:
			folded_lift = [-0.05, -0.1, -0.12]
			folded_sweep = [-0.15, 1.15, 1.45]
		var joints := [Vector3(s * l * 0.1, l * 0.05 - sway, l * 0.16)]
		var dirs := []
		for k in 3:
			var up: float = lerpf(lift[k], folded_lift[k], _fold)
			var back: float = lerpf(sweep[k], folded_sweep[k], _fold)
			var d := Vector3(s * cos(up) * cos(back), sin(up), -cos(up) * sin(back))
			dirs.append(d)
			var reach := 1.0 - (0.25 * _fold if k == 0 else 0.0)
			joints.append(joints[k] + d * float(lengths[k]) * reach)
		var lead := []
		var trail := []
		var cl := []
		var ct := []
		var n := 12
		for i in n + 1:
			var u := float(i) / n
			var at: Vector3
			if u <= 0.26:
				at = (joints[0] as Vector3).lerp(joints[1], u / 0.26)
			elif u <= 0.59:
				at = (joints[1] as Vector3).lerp(joints[2], (u - 0.26) / 0.33)
			else:
				at = (joints[2] as Vector3).lerp(joints[3], (u - 0.59) / 0.41)
			var chord := 0.0
			if kind == 0:
				chord = area_chord * 1.45 * sqrt(maxf(1.0 - pow(u, 2.6), 0.0)) + 0.004
			elif kind == 1:
				chord = area_chord * 1.35 * (1.0 - 0.55 * u * u) * (1.0 - pow(u, 9.0)) + 0.02
			else:
				chord = area_chord * (1.75 - 1.45 * u) * (1.0 - 0.3 * absf(sin(u * PI * 3.5))) + 0.015
				if i <= 2:
					chord = lerpf(l * 0.8, chord, u * 4.0)
			chord *= 1.0 - _fold * 0.45
			# Le bout se tord : il mord en descendant, s'efface en montant.
			var twist := -0.42 * cos(_phase - 1.2 * u) * u * f - sim.brake * 0.5
			var back := Vector3(0, sin(twist), -cos(twist))
			if ray:
				back.y += 0.3 * sin(_phase - u * 3.0 - 1.5)
			var edge: Vector3 = at + Vector3(0, 0, chord * 0.25)
			lead.append(edge)
			trail.append(edge + back * chord)
			var tone: Color = (colors[2] as Color).lerp(colors[3], smoothstep(0.55, 0.95, u))
			if membrane:
				cl.append(colors[0])
				ct.append(Color((colors[2] as Color).lerp(colors[4], smoothstep(0.1, 1.0, u)), 0.82))
			else:
				var bar := 1.0 if i % 2 == 0 else 0.72
				cl.append((colors[0] as Color).lerp(tone, smoothstep(0.0, 0.3, u)))
				ct.append(tone * Color(bar, bar, bar, 1.0))
		_sheet(lead, trail, cl, ct)
		tips[index] = to_global(lead[n])
		# Bord d'attaque charnu.
		_tube([lead[0], lead[3], lead[7], lead[10], lead[12]],
			[0.04 * l, 0.028 * l, 0.018 * l, 0.01 * l, 0.003 * l], 1.0, colors[0], colors[1])
		if kind == 1:
			# Rémiges en doigts, écartées au bout.
			for k in 5:
				var root: Vector3 = (lead[11] as Vector3).lerp(trail[11], k / 4.6)
				var d: Vector3 = dirs[2]
				var out := d.rotated(Vector3.UP, s * (k * 0.17 - 0.05) * (1.0 - _fold))
				var far := root + out * half * (0.19 - k * 0.018) + Vector3.UP * (0.06 - k * 0.012) * half * (1.0 - _fold)
				var width := Vector3(0, 0, area_chord * 0.085)
				_tri(root + width, far, root - width, colors[3], colors[3], colors[3])
		if membrane:
			# Doigts porteurs et lanternes le long du bord de fuite.
			for k in [4, 7, 10]:
				_tube([joints[2], (joints[2] as Vector3).lerp(trail[k], 0.55) + Vector3(0, 0.02, 0), trail[k]],
					[0.014 * l, 0.009 * l, 0.003 * l], 1.0, colors[0], colors[0])
			for k in [4, 7, 10, 12]:
				var glow := Color(colors[4], 0.0)
				var at: Vector3 = trail[k]
				_tube([at + Vector3(0, 0, 0.018 * l), at, at - Vector3(0, 0, 0.03 * l)],
					[0.002, 0.02 * l, 0.002], 1.0, glow, glow)

	# Queue gouverne : elle s'ouvre au freinage et s'incline en virage.
	var root := Vector3(0, 0, -l * 0.45)
	var open := 0.35 + 0.5 * sim.brake + 0.35 * absf(sim.bank) - 0.25 * _fold
	var tilt := sim.bank * 0.55
	var elevate := sim.brake * -0.35 + sin(_phase - 0.8) * 0.12 * sim.flap
	var tail_length := l * (0.55 if not membrane else 1.1)
	var lead := []
	var trail := []
	var cl := []
	var ct := []
	for i in 9:
		var u := i / 8.0 * 2.0 - 1.0
		var reach := tail_length * (1.0 if not membrane else 0.45 + 0.6 * pow(absf(u), 2.0))
		var spread := u * clampf(open, 0.12, 1.1)
		var tip := Vector3(sin(spread) * reach, sin(tilt) * u * reach * 0.4 + sin(elevate) * reach, -cos(spread) * reach)
		lead.append(root + Vector3(u * l * 0.05, 0, 0))
		trail.append(root + tip)
		cl.append(colors[0])
		ct.append(colors[3] if i % 2 == 0 else colors[2])
	_sheet(lead, trail, cl, ct)
	# Pattes : sorties au sol, à l'atterrissage et pour pagayer.
	var out := 0.0
	if sim.mode == Sim.GROUND or sim.mode == Sim.SURFACE:
		out = 1.0
	elif sim.mode == Sim.AIR:
		out = sim.brake
	for s in [-1.0, 1.0]:
		var hip := Vector3(s * l * 0.09, -l * 0.1, -l * 0.12)
		var swing := sin(_phase + (0.0 if s > 0 else PI)) * 0.14 * l * out
		var foot := hip.lerp(hip + Vector3(0, -l * 0.22, swing), out) + Vector3(0, 0, -l * 0.25 * (1.0 - out))
		_tube([hip, foot, foot + Vector3(0, 0, l * 0.1)], [0.025 * l, 0.014 * l, 0.02 * l], 0.6, colors[4], colors[4])


func _swimmer(sim: Sim, colors: Array) -> void:
	var l := sim.body.length_m
	var effort := clampf(0.25 + sim.vel.length() * 0.2 + sim.stroke * 0.5, 0.2, 1.1)
	var points := []
	var radii := []
	var profile := [0.02, 0.075, 0.115, 0.13, 0.125, 0.11, 0.09, 0.066, 0.042, 0.024, 0.016]
	var wave := func(u: float) -> float:
		return sin(_phase - u * 4.2) * pow(u, 1.7) * 0.15 * l * effort - sim.bank * u * u * l * 0.22
	for i in profile.size():
		var u := i / float(profile.size() - 1)
		points.append(Vector3(wave.call(u), 0, l * (0.5 - u)))
		radii.append(float(profile[i]) * l)
	_tube(points, radii, 1.12, colors[0], colors[1])
	_eyes(points[1], 0.08 * l, colors[4])
	# Queue en lame verticale.
	var base: Vector3 = points[10]
	var lead := []
	var trail := []
	var cl := []
	var ct := []
	for i in 9:
		var u := i / 8.0 * 2.0 - 1.0
		var tip_u := 1.14 + 0.08 * u * u
		lead.append(base + Vector3(0, u * 0.03 * l, 0.02 * l))
		trail.append(Vector3(wave.call(tip_u), u * 0.24 * l, l * (0.5 - tip_u - 0.07 * u * u)))
		cl.append(colors[0])
		ct.append(colors[4] if absf(u) > 0.7 else colors[2])
	_sheet(lead, trail, cl, ct)
	# Voile dorsale.
	lead = []
	trail = []
	cl = []
	ct = []
	for i in 7:
		var u := 0.25 + i * 0.09
		var at: Vector3 = Vector3(wave.call(u), l * 0.11 * (1.0 - u * 0.6), l * (0.5 - u))
		lead.append(at)
		trail.append(at + Vector3(0, sin(i / 6.0 * PI) * 0.11 * l, -0.07 * l))
		cl.append(colors[0])
		ct.append(colors[2])
	_sheet(lead, trail, cl, ct)
	# Nageoires : elles gouvernent.
	for s in [-1.0, 1.0]:
		for pair: Array in [[0.22, 0.24], [0.6, 0.14]]:
			var u: float = pair[0]
			var size: float = pair[1]
			var root := Vector3(wave.call(u) + s * l * 0.1, -l * 0.04, l * (0.5 - u))
			var flutter: float = sin(_phase * 0.5 + u * 5.0) * 0.25 + sim.pitch * 0.4 + sim.bank * s * 0.5
			var far := root + Vector3(s * cos(flutter), sin(flutter) - 0.25, -0.55).normalized() * size * l
			_tri(root + Vector3(0, 0, 0.06 * l), far, root - Vector3(0, 0, 0.07 * l), colors[2], colors[4], colors[0])
	tips[0] = to_global(base)
	tips[1] = to_global(base)
