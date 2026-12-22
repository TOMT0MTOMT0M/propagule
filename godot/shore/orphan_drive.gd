extends "res://locomotion/joint_drive.gd"
## Rustine pour les corps tirés : `body_plan.gd` ne suit qu'une chaîne par racine de membre. Une
## seconde paire de pattes sur le même bassin n'est alors posée par personne, reste à l'origine du
## monde et étire la peau jusque-là. Ici, chaque os oublié copie le mouvement de son jumeau (l'os
## posé au même rang, sous le même parent). À retirer quand `body_plan.gd` lira les deux chaînes.

## Os oublié -> jumeau posé (-1 : il suit son parent).
var _twins := {}
var _looked := false


## À appeler après chaque pose à neuf du corps (`move_to` remplace le squelette de calcul).
static func ensure(body: Node3D) -> void:
	var rig: RefCounted = body.rig
	if rig.drive.has_meta(&"orphans"):
		return
	var drive: RefCounted = load("res://shore/orphan_drive.gd").new()
	drive.set_meta(&"orphans", true)
	drive.setup(body.plan)
	rig.drive = drive


func resolve(
	plan: Plan, wanted: Array[Transform3D], load: PackedFloat32Array, delta: float
) -> Array[Transform3D]:
	if not _looked:
		_looked = true
		_find(plan, wanted)
	for i: int in _twins:
		var bone := plan.bones[i]
		var parent := plan.bones[bone.parent]
		var carried := _turn(plan, wanted, bone.parent)
		var turn := carried
		var twin: int = _twins[i]
		if twin >= 0:
			turn = _turn(plan, wanted, twin)
		var at := wanted[bone.parent].origin + carried * (bone.head - parent.head)
		wanted[i] = Transform3D(turn * bone.rest.basis, at)
	return super(plan, wanted, load, delta)


func _turn(plan: Plan, wanted: Array[Transform3D], i: int) -> Basis:
	return wanted[i].basis.orthonormalized() * plan.bones[i].rest.basis.inverse()


## Un os que la première pose a laissé vide est un os oublié. Les parents précèdent les enfants.
func _find(plan: Plan, wanted: Array[Transform3D]) -> void:
	for i in plan.bones.size():
		if wanted[i] != Transform3D.IDENTITY or plan.bones[i].parent < 0:
			continue
		var parent := plan.bones[i].parent
		var under: int = _twins.get(parent, parent)
		var twin := -1
		for j in plan.bones.size():
			var other := plan.bones[j]
			if j != i and other.parent == under and other.side == plan.bones[i].side:
				if not _twins.has(j) and wanted[j] != Transform3D.IDENTITY:
					twin = j
					break
		_twins[i] = twin
