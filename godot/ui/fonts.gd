extends RefCounted
## Polices de l'interface. La source est `membrane_theme.tres` : police par défaut et police
## de chaque variation de `Label`. `-- --fonts=<nom>` les remplace au lancement, pour comparer.

## Paire du jeu : une clé de `PAIRS`, celle qui est écrite dans le thème.
const PAIR := &"bricolage"

const THEME := preload("res://ui/membrane_theme.tres")
const DIR := "res://ui/fonts/"
## `title` et ses axes variables (`optical` : corps optique réglable) ; `body` : texte.
const PAIRS := {
	&"bricolage":
	{
		"title": "bricolagegrotesque/BricolageGrotesque.ttf",
		"axes": {"wght": 650, "wdth": 100},
		"optical": true,
		"body": "atkinsonhyperlegiblenext/AtkinsonHyperlegibleNext.ttf",
	},
	&"youngserif":
	{
		"title": "youngserif/YoungSerif.ttf",
		"axes": {},
		"body": "atkinsonhyperlegiblenext/AtkinsonHyperlegibleNext.ttf",
	},
	&"unbounded":
	{
		"title": "unbounded/Unbounded.ttf",
		"axes": {"wght": 500},
		"body": "onest/Onest.ttf",
	},
}
## Variations de `Label` du thème. Titres : corps optique, approche en pixels.
## Textes : graisse, approche.
const TITLES := {&"ScreenTitle": [96.0, -1], &"CardTitle": [32.0, 0]}
const TEXTS := {&"Lead": [450, 0], &"Value": [650, 0], &"Detail": [500, 0], &"Small": [500, 0]}
const BODY_WEIGHT := 450


static func pair() -> StringName:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--fonts="):
			var wanted := StringName(argument.trim_prefix("--fonts="))
			if PAIRS.has(wanted):
				return wanted
	return PAIR


## Sans effet avec la paire du jeu : le thème la porte déjà.
static func dress(theme: Theme) -> void:
	var wanted := pair()
	if wanted == PAIR:
		return
	theme.default_font = make(wanted, &"Body")
	for role: StringName in TITLES.keys() + TEXTS.keys():
		theme.set_font("font", role, make(wanted, role))


## Police d'un rôle, pour ce qui se dessine à la main : `Body` ou une variation du thème.
static func face(role: StringName) -> Font:
	dress(THEME)
	if role == &"Body":
		return THEME.default_font
	return THEME.get_font("font", role)


static func make(of: StringName, role: StringName) -> FontVariation:
	var chosen: Dictionary = PAIRS[of]
	var server := TextServerManager.get_primary_interface()
	var made := FontVariation.new()
	var axes := {}
	if TITLES.has(role):
		made.base_font = load(DIR + chosen["title"])
		for axis: String in chosen["axes"]:
			axes[server.name_to_tag(axis)] = chosen["axes"][axis]
		if chosen.get("optical", false):
			axes[server.name_to_tag("opsz")] = TITLES[role][0]
		made.spacing_glyph = TITLES[role][1]
	else:
		made.base_font = load(DIR + chosen["body"])
		var text: Array = TEXTS.get(role, [BODY_WEIGHT, 0])
		axes[server.name_to_tag("wght")] = text[0]
		# Chiffres à chasse fixe : un compte à rebours ne tremble pas.
		made.opentype_features = {server.name_to_tag("tnum"): 1}
		made.spacing_glyph = text[1]
	made.variation_opentype = axes
	return made
