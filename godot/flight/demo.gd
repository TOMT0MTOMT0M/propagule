extends RefCounted
## Pilote automatique : la suite de plans du film de 30 s, et les captures.

const Sim := preload("sim.gd")

## durée, corps, position (y = hauteur au-dessus du sol si `agl`), cap, vitesse.
const SHOTS := [
	{"name": "decollage", "time": 4.5, "body": 0, "at": Vector3(10, 0.1, -172), "agl": true, "heading": 0.0, "speed": 0.0, "snap": [1.9]},
	{"name": "plane", "time": 5.0, "body": 1, "at": Vector3(70, 62, -168), "heading": -0.55, "speed": 17.0, "snap": [2.6]},
	{"name": "virage", "time": 4.0, "body": 2, "at": Vector3(150, 40, 15), "heading": -0.4, "speed": 12.0, "snap": [2.2]},
	{"name": "pique", "time": 4.5, "body": 0, "at": Vector3(-6, 85, -105), "heading": 0.05, "speed": 13.0, "snap": [2.3]},
	{"name": "plongeon", "time": 3.5, "body": 0, "at": Vector3(2, 11, -52), "heading": 0.0, "speed": 14.0, "snap": [0.95, 1.5]},
	{"name": "nage", "time": 5.0, "body": 3, "at": Vector3(-35, -8, -55), "heading": 0.75, "speed": 3.0, "snap": [2.2]},
	{"name": "bond", "time": 3.5, "body": 3, "at": Vector3(-10, -7, -5), "heading": 0.4, "speed": 4.0, "snap": [1.5]},
]

var folder := ""
var done := false
var orbit := 0.0
var zoom := 1.0
var _index := -1
var _t := 0.0
var _snapped := 0


func drive(host: Node, sim: Sim, dt: float) -> Dictionary:
	_t += dt
	if _index < 0 or _t >= float(SHOTS[_index].time):
		_index += 1
		_t = 0.0
		_snapped = 0
		if _index >= SHOTS.size():
			done = true
			_index = SHOTS.size() - 1
		else:
			var shot: Dictionary = SHOTS[_index]
			var at: Vector3 = shot.at
			if shot.has("agl"):
				at.y += sim.terrain.height(at.x, at.z)
			host.select(shot.body)
			host.place(at, shot.heading, shot.speed)
			if shot.name == "plongeon":
				sim.vel.y = -5.0
			if shot.name == "pique":
				sim.pitch = -0.2
	var input := {"turn": 0.0, "pitch": 0.0, "flap": false, "tuck": false, "brake": false}
	var t := _t
	orbit = 0.0
	zoom = 1.0
	match SHOTS[_index].name:
		"decollage":
			orbit = lerpf(0.9, 0.25, smoothstep(0.0, 3.5, t))
			if t < 0.8:
				input.pitch = -1.0
			input.flap = (t > 0.6 and t < 0.9) or t > 0.98
			if sim.mode == Sim.AIR and t > 1.0:
				input.pitch = 0.25
		"plane":
			orbit = 0.55
			zoom = 0.85
			input.turn = 0.12 if t > 1.5 else 0.0
			input.pitch = 0.05
		"virage":
			orbit = -0.25
			input.turn = 0.85 if t > 0.5 else 0.0
			input.flap = t > 3.0
			input.pitch = 0.12
		"pique":
			orbit = 0.3
			input.tuck = t > 0.5 and t < 3.0
			input.pitch = -0.3 if t < 2.9 else 0.55
		"plongeon":
			orbit = 0.9
			zoom = 0.95
			input.tuck = sim.mode == Sim.AIR and t > 0.25
			input.pitch = -0.5 if t < 1.6 else 0.3
			input.flap = sim.mode == Sim.WATER and t > 1.7
		"nage":
			orbit = 0.7 * sin(t * 0.5) + 0.5
			zoom = 0.8
			input.flap = fposmod(t, 1.0) < 0.75
			input.turn = 0.45 * sin(t * 1.4)
			input.pitch = 0.2 * sin(t * 1.1) - 0.05
		"bond":
			orbit = 1.15
			zoom = 1.25
			input.flap = sim.mode != Sim.AIR
			input.pitch = 0.75 if sim.mode == Sim.WATER and t < 2.2 else -0.3
	return input


func capture(host: Node) -> void:
	var shot: Dictionary = SHOTS[_index]
	var marks: Array = shot.snap
	if done or _snapped >= marks.size() or _t < float(marks[_snapped]):
		return
	var suffix := "" if _snapped == 0 else "-%d" % (_snapped + 1)
	_snapped += 1
	await RenderingServer.frame_post_draw
	var image := host.get_viewport().get_texture().get_image()
	var path := "%s/%s%s.png" % [folder, shot.name, suffix]
	image.save_png(path)
	print("FLIGHT: %s mode=%d pos=%s speed=%.1f" % [path, host._sim.mode, host._sim.pos.round(), host._sim.vel.length()])
