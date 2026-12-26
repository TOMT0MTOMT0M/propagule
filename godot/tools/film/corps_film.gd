extends RefCounted
## Le corps d'essai d'un joueur déjà grand : corps hérité gardé tel quel, robe rousse à rayures,
## iris gris-bleu, des voiles et des ailes qui battent (`Burst`). Recettes et robe gardées telles quelles
## depuis le 26/12/2026 : ne pas les éditer à la main.
##
##   const Corps := preload("res://tools/film/corps_film.gd")
##   Corps.vie("user://essai.sav.monde")     # écrit une vie neuve, efface l'ancienne
##   load("res://world/open_world.gd").launch = {"record": "user://essai.sav.monde"}
##   change_scene_to_file("res://world/open_world.tscn")
##
## Exemple complet : `jeu_pas.gd`.
## `lieu` place le corps d'emblée : [est m, sud m, cap de boussole en degrés]. Sinon : `--at=x,y`.

const CELLULE := "UFBHQwEE//DWvKaWjoyQmKSyvsS+sqqyvsS+sqSYkIyOlqa81vAAbP9kegCU/2SGAQCWKgADAAAuAA=="
const CORPS := "UFBHTAMe/wAAAAh/qgAjADYAYAAeFAAPM31ADzOAQAAAAAAAAAAAAAAAAAAAAAAIgXgAHQAVAGAAHhQADzN9QA8zgEAAAAAAAAAAAAAAAAABAP8AB4F4ABUADwBgAB4UAA8zfUAPM4BAAAAAAAAAAAAAAAAAAgD/AAaBeAAPAAoAYAAeFAAPM31ADzOAQAAAAAAAAAAAAAAAAAMA/wAFgXgACgAGAGAAHhQADzN9QA8zgEAEHgCqAAAAAAAAAAAAAP8AC3+qADYAQwBgAB4UAA8zfUAPM4BAAAAAAAAAAAAAAAGCBQD/ABR/0gBDADoAYAAeFAAPM31ADzOAQAAAAAAAAAAAAAAAAAYA/wAPfzQAOgA5AGAAHhQADzN9QA8zgEAAAAAAAAAAAAAAAAAHAP8AAH80ADkANQBgAB4UAA8zfUAPM4BAAAAAAAAAAAAAAAAACAOWf38AhQAMABEAYANsFAAAM31ADzOAQAAAAAAAAAAAAAAAAAYDKH9H9u0AHgASAJYAbBQA/zxYPD88WjwBVAFUAQAAAAAAAAAKAf9/FCo1ARIACwCWAWwUACk8WDwUPFo8Ae4B7gEAAAAAAAAACwH/EfuB0AIGAAQAyAFsFAAEPFg8BDxaPAEAALABAAAAAAAAAAsB/0f8gXUDBgAEAMgBbBQABDxYPAQ8WjwBAAAcAQAAAAAAAAALAf9/ANaABAYABADIAWwUAAQ8WDwEPFo8AQAAuwEAAAAAAAAACwH/fwMUNwMJAAUAyAFsFAAEPFg8BDxaPAEAADcBAAAAAAAAAA8B/38D9ZMCBQADAMgBbBQABDxYPAQ8WjwBNwEwAgAAAAAAAAALAf9//Y4PBAYABADIAWwUAAQ8WDwEPFo8AQAALQEAAAAAAAAABQPIf8ARPgAmACAAYANsFAFJLZKqGDyAPAAAAAAAAAAAAAAAABIB/zWBQrkAHgARAGAAbBQBSS2Sqhg8gDwAAAAAAAAAAAAAAAATAf8IgefOABEACwBgAWwUAUktkqoYPIA8AAAAAAAAAAAAAAAAFAH/CN9/PgAMAAgAYAFsFAFJLZKqGDyAPAAAAAAAAx8OIwAAAAADPH8134YAEgAKAJYAbBQAPjxYPA88WjwBrwCvAAAAAAAAAAAWAf8mAIFeAQYABADIAWwUAAQ8WDwEPFo8AQAAmgAAAAAAAAAAFgH/aAOBnAEGAAQAyAFsFAAEPFg8BDxaPAEAAI4AAAAAAAAAABYB/38Iy7ABCQAEAMgBbBQABDxYPAQ8WjwBAADMAAAAAAAAAAAAA3h/wO8+ACYAIABgA2wUAUktkqoYPIA8AAAAAAAAAAAAAAAAGgH/NYEAuQAeABEAYABsFAFJLZKqGDyAPAAAAAAAAAAAAAAAABsB/wiBpc4AEQALAGABbBQBSS2Sqhg8gDwAAAAAAAAAAAAAAAAcAf8I338+AAwACABgAWwUAUktkqoYPIA8AAAAAAADHw4jAAAAAAMBCIKAQgAAAghLICUAAQIIWgASAAA="
const TRAME := {
	"budget": 105,
	"bytes": "AQD/AABk/wAAZAEAAAAAAAAAAAAAAAAAAAAAAAAAAAA=",
	"leanings": {"diet": 1, "easy_mouth": false, "gift": 0, "night": 100},
	"life":
	{
		"charged": 0,
		"ember": false,
		"fled": 0,
		"grain_matter": 130000,
		"prey_matter": 0,
		"reserves": 50,
		"retort": false,
		"sought": 0,
		"surplus": false,
		"tier": 3
	},
	"price": 60,
	"robe": {"down": 0, "iris": 4, "pattern": 3, "tint": 2},
	"upkeep": 0
}


static func vie(chemin: String, graine := 1, lieu := []) -> bool:
	for bout: String in ["", ".bak"]:
		if FileAccess.file_exists(chemin + bout):
			DirAccess.remove_absolute(chemin + bout)
	var monde: GDScript = load("res://world/open_world.gd")
	var dit := {
		"age": monde.AGE,
		"version": monde.SAVE_VERSION,
		"planet": monde.planet(),
		"seed": str(graine),
		"site": "white_lagoon",
		"lineage": 0,
		"temper": 1,
		"cell": CELLULE,
		"born": CORPS,
		"body": CORPS,
		"trame": TRAME,
	}
	if lieu.size() == 3:
		dit["x_mm"] = int(lieu[0] * 1000.0)
		dit["y_mm"] = int(lieu[1] * 1000.0)
		# Le cap du jeu : 0 vers le sud, un quart de tour vers l'est.
		dit["heading"] = deg_to_rad(180.0 - float(lieu[2]))
	return monde.book(chemin).write(dit)


## Pour un banc hors du monde : `creature.grow(Corps.recette(), Corps.robe())`.
static func recette() -> PackedByteArray:
	return Marshalls.base64_to_raw(CORPS)


static func robe() -> Dictionary:
	return load("res://game/trame_passage.gd").coat_of(
		Marshalls.base64_to_raw(CELLULE), TRAME["robe"]
	)
