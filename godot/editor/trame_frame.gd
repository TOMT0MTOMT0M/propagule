extends RefCounted
## La prise de vue des deux premiers temps : elle tient le plus grand corps que le joueur puisse
## choisir et ne bouge plus d'un choix à l'autre. Un petit corps y paraît petit.

const Plan := preload("res://locomotion/body_plan.gd")
const Bones := preload("res://editor/trame_bones.gd")
## Ce qui dépasse au-dessus de la tête, en part de la longueur du corps.
const CROWN := 0.12

## Bouts de tous les os, ailes repliées ; milieu et plus grand côté du corps sans ses voiles.
## Vide : rien à tenir.
var points := PackedVector3Array()
var middle := Vector3.ZERO
var span := 1.0


## Tient tous ces corps à la fois : le plus grand à venir et l'ombre du corps hérité.
func hold(recipes: Array[PackedByteArray]) -> void:
	var box := AABB()
	var first := true
	points.clear()
	for recipe in recipes:
		var body := CreatureBody.new()
		if not body.load(recipe):
			continue
		var bones: Dictionary = body.bones()
		var plan: Plan = Plan.read(body)
		var placed := Bones.folded(plan)
		var center := Vector3(0.0, 0.0, plan.center.z)
		for i in bones["head"].size():
			var moved: Transform3D = placed[i] * plan.bones[i].rest.affine_inverse()
			for end: Vector3 in [bones["head"][i], bones["tail"][i]]:
				var point := moved * end - center
				points.append(point)
				if bones["veil"][i] != 0:
					continue
				box = AABB(point, Vector3.ZERO) if first else box.expand(point)
				first = false
	if points.is_empty():
		return
	middle = box.get_center()
	span = maxf(box.get_longest_axis_size(), 0.2)
	# Les yeux et les organes dressés dépassent des os de la tête.
	points.append(Vector3(0.0, box.end.y + span * CROWN, box.end.z))
