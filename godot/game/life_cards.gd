extends RefCounted
## Ce que le menu dit d'une vie du monde ouvert qu'il ne peut pas ouvrir, ou qu'on va remplacer. Une
## carte par cas ; `game.gd` la montre et suit le choix.

const ResultCard := preload("res://game/result_card.gd")
const BUSY := "Un autre programme tient le fichier de cette partie. Rien n'est perdu : réessaie bientôt."
## Pourquoi le monde ouvert a rendu la place au menu (`open_world.gd`, `refusal`).
const REFUSALS := {
	&"busy": BUSY,
	&"spoiled": "Cette vie ne se lit plus. Ses fichiers sont gardés.",
	&"blind": "La carte graphique de cette machine ne sait pas le dessiner. Ta partie est intacte.",
}
const HOME := [&"home", "Menu principal", &"back"]
## Au menu, sous le nom d'une lignée.
const SPOILED := "Cette vie ne se lit plus"
## En haut du menu : c'est la copie d'avant qui s'ouvrira.
const OLDER := "Ta dernière sauvegarde est abîmée : tu reprends celle d'avant."
const OLDER_WORLD := "Monde ouvert : ta dernière sauvegarde est abîmée, tu reprends celle d'avant."


## La vie d'une lignée ne se lit plus. `before` : ce qu'elle a encore, sa cellule ou sa rive.
static func spoiled_life(before: Dictionary) -> ResultCard:
	var words := "La vie de ta lignée dans le monde ouvert ne se lit plus. Ses fichiers sont gardés."
	var ways := [HOME]
	match before.get("age", ""):
		"cell":
			words += " Sa cellule, elle, se lit encore."
			ways = [[&"before", "Reprendre la cellule", &"resume"], HOME]
		"shore":
			words += " Sa vie sur la rive, elle, se lit encore."
			ways = [[&"before", "Repartir de la rive", &"resume"], HOME]
	return ResultCard.new("Vie abîmée", words, [], ways)


## La vie sans lignée ne se lit plus.
static func spoiled_world() -> ResultCard:
	var words := "Cette vie dans le monde ouvert ne se lit plus. Ses fichiers sont gardés."
	words += " « Monde ouvert », au menu, en commence une autre."
	return ResultCard.new("Vie abîmée", words, [], [HOME])


## Le monde ouvert ne s'est pas ouvert.
static func refused(why: StringName) -> ResultCard:
	return ResultCard.new("Le monde ouvert reste fermé", REFUSALS[why], [], [HOME])
