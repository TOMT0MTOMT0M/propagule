extends RefCounted
## Ce que le menu dit d'une vie du monde ouvert qu'il ne peut pas ouvrir, ou qu'on va remplacer. Une
## carte par cas ; `game.gd` la montre et suit le choix.

const ResultCard := preload("res://game/result_card.gd")
const HELD := "Un autre programme tient le fichier de cette partie."
const BUSY := HELD + " Rien n'est perdu : réessaie bientôt."
const SLOW := "Il met trop longtemps à répondre."
## Pourquoi le monde ouvert a rendu la place au menu (`open_world.gd`, `refusal`).
const REFUSALS := {
	&"busy": BUSY,
	&"spoiled": "Cette vie est abîmée : tu ne peux plus la reprendre. Rien n'est effacé.",
	&"blind": "La carte graphique de cette machine ne sait pas le dessiner. Ta partie est intacte.",
	&"late": SLOW + " Ta dernière sauvegarde est intacte : tu peux réessayer.",
}
const CLOSED := "Le monde ouvert reste fermé"
const HOME := [&"home", "Menu principal", &"back"]
## Au menu, sous le nom d'une lignée.
const SPOILED := "Cette vie ne se lit plus"
## En haut du menu : c'est la copie d'avant qui s'ouvrira.
const OLDER := "Ta dernière sauvegarde est abîmée : tu reprends celle d'avant."
const OLDER_WORLD := "Monde ouvert : ta dernière sauvegarde est abîmée, tu reprends celle d'avant."


## La vie d'une lignée ne se lit plus. `before` : ce qu'elle a encore, sa cellule ou sa rive. Le
## menu a la main : y repartir met la vie abîmée de côté.
static func spoiled_life(before: Dictionary) -> ResultCard:
	var words := "La vie de ta lignée dans le monde ouvert est abîmée : tu ne peux plus la reprendre."
	var ways := [HOME]
	match before.get("age", ""):
		"cell":
			words += " Tu peux repartir de sa cellule, d'avant le monde ouvert."
			ways = [HOME, [&"before", "Reprendre la cellule", &"resume"]]
		"shore":
			words += " Tu peux repartir de sa vie sur la rive, d'avant le monde ouvert."
			ways = [HOME, [&"before", "Repartir de la rive", &"resume"]]
	return ResultCard.new("Vie abîmée", words + " Rien n'est effacé.", [], ways)


## La vie sans lignée ne se lit plus.
static func spoiled_world() -> ResultCard:
	var words := "Ta vie dans le monde ouvert est abîmée : tu ne peux plus la reprendre."
	words += " Rien n'est effacé. « Monde ouvert », au menu, en commence une autre."
	return ResultCard.new("Vie abîmée", words, [], [HOME])


## Une autre vie va prendre la place de celle qui attend. `day` : où elle en est, 0 si on ne sait
## pas. Le choix qui ne coûte rien a la main.
static func replaced(day: int) -> ResultCard:
	var words := "Tu as une vie dans le monde ouvert"
	words += "." if day < 1 else ", au jour %d." % day
	words += " Si tu en commences une autre, tu ne pourras plus la reprendre."
	var ways := [
		[&"home", "Retour", &"back"],
		[&"fresh", "Commencer une autre vie", &"seed"],
	]
	return ResultCard.new("Une vie t'attend déjà", words, [], ways)


## Le monde ouvert ne s'est pas ouvert.
static func refused(why: StringName) -> ResultCard:
	return ResultCard.new(CLOSED, REFUSALS[why], [], [HOME])


## La même chose sans menu où revenir (`MONDE-OUVERT.cmd`) : la carte, puis on quitte.
static func refused_alone(tree: SceneTree, why: StringName) -> void:
	var ui: CanvasLayer = load("res://game/game_ui.gd").new()
	tree.root.add_child(ui)
	var card := ResultCard.new(CLOSED, REFUSALS[why], [], [[&"quit", "Quitter", &"quit"]])
	card.chosen.connect(func(_id: StringName) -> void: tree.quit())
	ui.present(card)
