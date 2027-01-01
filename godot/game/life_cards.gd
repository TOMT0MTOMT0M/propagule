extends RefCounted
## Ce que le menu dit d'une vie du monde ouvert qu'il ne peut pas ouvrir, ou qu'on va remplacer. Une
## carte par cas ; `game.gd` la montre et suit le choix.

const ResultCard := preload("res://game/result_card.gd")
const BUSY_TITLE := "Partie déjà ouverte"
const BUSY := (
	"Cette partie est ouverte ailleurs. Rien n'est perdu :"
	+ " ferme l'autre fenêtre du jeu, puis réessaie."
)
const SPOILED_TITLE := "Sauvegarde abîmée"
const NEWER_TITLE := "Version plus récente"
const NEWER := (
	"Cette partie vient d'une version plus récente du jeu. Rien n'est perdu :"
	+ " mets le jeu à jour pour la reprendre."
)
## Pourquoi le monde ouvert a rendu la place au menu (`open_world.gd`, `refusal`).
const REFUSALS := {
	&"busy": BUSY,
	&"newer": NEWER,
	&"spoiled":
	"Tu ne peux plus reprendre cette vie. Rien n'est effacé, et tu peux en commencer une autre.",
	&"blind":
	(
		"Ta carte graphique n'arrive pas à l'afficher. Ta partie est intacte :"
		+ " mets à jour le pilote de la carte, puis réessaie."
	),
	&"late":
	"Il n'a pas fini de se préparer. Ta dernière sauvegarde est intacte : tu peux réessayer.",
	&"bodiless":
	"La peau de ta créature n'a pas pu se former. Ta partie est intacte : tu peux réessayer.",
}
const TITLES := {
	&"busy": BUSY_TITLE,
	&"newer": NEWER_TITLE,
	&"spoiled": SPOILED_TITLE,
	&"blind": "Le monde ouvert ne s'affiche pas",
	&"late": "Le monde ouvert tarde trop",
	&"bodiless": "Ta créature n'a pas de corps",
}
const HOME := [&"home", "Menu principal", &"back"]
## Au menu, sous le nom d'une lignée.
const SPOILED := SPOILED_TITLE
const BUSY_HERE := "Ouverte ailleurs"
## En haut du menu : c'est la copie d'avant qui s'ouvrira.
const OLDER := "Ta dernière sauvegarde est abîmée : tu reprends celle d'avant."
const OLDER_WORLD := "Monde ouvert : ta dernière sauvegarde est abîmée, tu reprends celle d'avant."


## La vie d'une lignée ne se lit plus. `before` : ce qu'elle a encore, sa cellule ou sa rive. Le
## menu a la main : y repartir met la vie abîmée de côté.
static func spoiled_life(before: Dictionary) -> ResultCard:
	var words := "Tu ne peux plus reprendre la vie de ta lignée dans le monde ouvert."
	var ways := [HOME]
	match before.get("age", ""):
		"cell":
			words += " Tu peux repartir de sa cellule, d'avant le monde ouvert."
			ways = [HOME, [&"before", "Reprendre la cellule", &"resume"]]
		"shore":
			words += " Tu peux repartir de sa vie sur la rive, d'avant le monde ouvert."
			ways = [HOME, [&"before", "Repartir de la rive", &"resume"]]
	return ResultCard.new(SPOILED_TITLE, words + " Rien n'est effacé.", [], ways)


## La vie sans lignée ne se lit plus.
static func spoiled_world() -> ResultCard:
	var words := "Tu ne peux plus reprendre ta vie dans le monde ouvert."
	words += " Rien n'est effacé. « Monde ouvert », au menu, en commence une autre."
	return ResultCard.new(SPOILED_TITLE, words, [], [HOME])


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
	return ResultCard.new(TITLES[why], REFUSALS[why], [], [HOME])


## La même chose sans menu où revenir (`MONDE-OUVERT.cmd`) : la carte, puis on quitte.
static func refused_alone(tree: SceneTree, why: StringName) -> void:
	var ui: CanvasLayer = load("res://game/game_ui.gd").new()
	tree.root.add_child(ui)
	var card := ResultCard.new(TITLES[why], REFUSALS[why], [], [[&"quit", "Quitter", &"quit"]])
	card.chosen.connect(func(_id: StringName) -> void: tree.quit())
	ui.present(card)
