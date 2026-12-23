extends RefCounted
## La prise de vue des deux premiers temps : elle tient le plus grand corps que le joueur puisse
## choisir et ne bouge plus d'un choix à l'autre. Un petit corps y paraît petit.

const Plan := preload("res://locomotion/body_plan.gd")
## Ce qui dépasse au-dessus de la tête, en part de la longueur du corps.
const CROWN := 0.12

## Bouts des os (pas des voiles), leur milieu, leur plus grand côté ; vide : rien à tenir.
var points := PackedVector3Array()
var middle := Vector3.ZERO
var span := 1.0


## Tient tous ces corps à la fois : le plus grand à venir et l'ombre du corps hérité.
func hold(recipes: Array[PackedByteArray]) -> void:
	var box := AABB()
	points.clear()
	for recipe in recipes:
		var body := CreatureBody.new()
		if not body.load(recipe):
			continue
		var bones: Dictionary = body.bones()
		var center := (Plan.read(body) as Plan).center.z
		for i in bones["head"].size():
			if bones["veil"][i] != 0:
				continue
			for end: Vector3 in [bones["head"][i], bones["tail"][i]]:
				var point := end - Vector3(0.0, 0.0, center)
				box = AABB(point, Vector3.ZERO) if points.is_empty() else box.expand(point)
				points.append(point)
	if points.is_empty():
		return
	middle = box.get_center()
	span = maxf(box.get_longest_axis_size(), 0.2)
	# Les yeux et les organes dressés dépassent des os de la tête.
	points.append(Vector3(0.0, box.end.y + span * CROWN, box.end.z))
