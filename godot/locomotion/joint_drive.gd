extends RefCounted
## Dernière étape entre la pose voulue et la pose affichée, os par os. C'est LE point de
## remplacement prévu pour un modèle musculaire : `rig.gd` dit où chaque articulation doit aller
## et ce qu'elle porte, ce fichier dit comment elle y va.
##
## Version actuelle, cinématique : l'articulation atteint sa cible dans l'image, et on en déduit
## le tonus de chaque muscle (charge portée et vitesse d'extension) pour le montrer sous la peau.
##
## Un modèle musculaire héritera de ce script et redéfinira `resolve` : pour chaque os, une paire
## fléchisseur-extenseur (force maximale selon la section, bras de levier, longueur) produit un
## couple vers `wanted`, l'articulation l'intègre, et le retard ou l'échec devient visible.
## Contrat : ne jamais déplacer un pied dont `load` est positif ; le corps s'affaisse à la place.

const Plan := preload("body_plan.gd")

## Tonus de 0 à 1 par os, lu par le shader de peau.
var tone := PackedFloat32Array()

var _bend := PackedFloat32Array()


func setup(plan: Plan) -> void:
	tone.resize(plan.bones.size())
	_bend.resize(plan.bones.size())


## `wanted` : pose monde voulue. `load` : part du poids portée par chaque os, de 0 à 1.
## Rend la pose monde à afficher.
func resolve(
	plan: Plan, wanted: Array[Transform3D], load: PackedFloat32Array, delta: float
) -> Array[Transform3D]:
	var blend := 1.0 - exp(-16.0 * delta)
	for i in plan.bones.size():
		var parent := plan.bones[i].parent
		if parent < 0:
			continue
		var bend := wanted[parent].basis.y.angle_to(wanted[i].basis.y)
		var rate := absf(bend - _bend[i]) / delta
		_bend[i] = bend
		var effort := clampf(0.75 * load[i] + 0.06 * rate, 0.0, 1.0)
		tone[i] = lerpf(tone[i], effort, blend)
	return wanted
