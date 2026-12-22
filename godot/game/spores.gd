extends Control
## La récompense d'une réussite : des spores dorées s'élèvent autour du titre, puis s'éteignent.

const COUNT := 70
const SECONDS := 3.2
## Jaune : l'objectif atteint.
const GOLD := preload("res://ui/membrane.gd").GOAL

var _age := 0.0
var _seeds: Array[Vector4] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Hors de la colonne : les spores ne prennent pas de place.
	top_level = true
	var draw_of := RandomNumberGenerator.new()
	draw_of.seed = 5
	for i in COUNT:
		_seeds.append(Vector4(draw_of.randf(), draw_of.randf(), draw_of.randf(), draw_of.randf()))


func _process(delta: float) -> void:
	_age += delta
	queue_redraw()
	if _age > SECONDS + 1.0:
		queue_free()


func _draw() -> void:
	var host: Control = get_parent()
	var from := host.get_global_transform_with_canvas().origin + Vector2(host.size.x * 0.5, 40.0)
	for seed_of in _seeds:
		var life := (_age - seed_of.w * 0.8) / (SECONDS * (0.5 + 0.5 * seed_of.z))
		if life <= 0.0 or life >= 1.0:
			continue
		var side := (seed_of.x - 0.5) * 2.0
		var out := signf(side) * (390.0 + 180.0 * absf(side) + 110.0 * sqrt(life))
		var at := from + Vector2(out, 120.0)
		at.y += (
			240.0 * seed_of.y
			- (110.0 + 190.0 * seed_of.y) * life
			+ sin(life * 9.0 + seed_of.x * 30.0) * 9.0
		)
		var glow := sin(life * PI)
		var wide := 2.5 + 4.0 * seed_of.z
		draw_circle(at, wide * 2.4, Color(GOLD, 0.16 * glow), true, -1.0, true)
		draw_circle(at, wide, Color(GOLD, 0.95 * glow), true, -1.0, true)
