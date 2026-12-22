extends "res://scripts/cell_proof.gd"
## Bande-annonce : la scène cellule, pilotée seule vers la nourriture la plus proche.
## `-- --mock --demo` ne suffit pas (la nage y suit une courbe fixe).

var _aim := Vector2.RIGHT


func _wanted_direction() -> Vector2:
	var me: Dictionary = _source.call("player")
	var best := Vector2.RIGHT
	var score := INF
	for at: Vector2 in _source.call("food"):
		var gap: Vector2 = at - me["pos"]
		# Devant de préférence : moins de demi-tours.
		var cost: float = gap.length() * (2.0 - _aim.dot(gap.normalized()))
		if cost < score:
			score = cost
			best = gap.normalized()
	for cell: Dictionary in _source.call("cells"):
		if cell["id"] == me["id"] or cell["radius"] <= me["radius"]:
			continue
		var gap: Vector2 = me["pos"] - cell["pos"]
		var room: float = gap.length() - cell["radius"] - me["radius"]
		if room < me["radius"]:
			best += gap.normalized() * (1.0 - maxf(room, 0.0) / me["radius"])
	_aim = _aim.lerp(best.normalized(), 0.2).normalized()
	return _aim
