extends RefCounted
## PROVISOIRE, à remplacer par la liste du paysage (à exposer à côté de `PROFILES` dans
## `landscape/landscape_proof.gd`).
##
## Les réglages d'image sont rangés par `VideoSettings` (`bake/video.gd`). Chaque effet
## ci-dessous va de 0 (Bas) à 3 (Ultra) ; la scène qui le possède lit
## `VideoSettings.value(clé, VideoSettings.preset_index())`.

const LEVEL_NAMES: Array[String] = ["Bas", "Moyen", "Élevé", "Ultra"]
## [clé, mots affichés]
const EFFECTS: Array = [
	["shadows", "Ombres"],
	["grass", "Herbe"],
	["clouds", "Nuages"],
	["effects", "Effets"],
]
