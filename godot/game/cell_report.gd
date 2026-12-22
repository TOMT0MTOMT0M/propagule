extends RefCounted
## La carte du bilan de la phase cellule, composée à partir des chiffres lus dans le monde.

const GameUi := preload("res://game/game_ui.gd")
const ResultCard := preload("res://game/result_card.gd")
const World := preload("res://game/game_world.gd")
## Le joueur reste ambre.
const PLAYER_INK := Color(1.0, 0.72, 0.30)


## `all` : le bilan de toute la phase ; `ranking` : le classement rendu par le monde.
static func card(all: Dictionary, ranking: Array) -> ResultCard:
	var food: Array = all["food"]
	var seconds := int(all["seconds"])
	var kept := {}
	for kind: int in all["organelles"]:
		var title: String = GameUi.DraftCards.NAMES[int(kind)]
		kept[title] = kept.get(title, 0) + 1
	var organelles := PackedStringArray()
	for title: String in kept:
		organelles.append(title if kept[title] == 1 else "%s x%d" % [title, kept[title]])
	var deaths: int = all["deaths"]
	var lost: int = all["lost"]
	var rows := [
		["Durée", "%d min %02d s" % [seconds / 60, seconds % 60]],
		["Organites", ", ".join(organelles) if organelles.size() > 0 else "aucun"],
		["Frôlements", str(int(all["grazed"]))],
		[
			"Morts",
			"aucune" if deaths == 0 else "%d, %s" % [deaths, _lost_words(lost)],
		],
	]
	var eaten: int = food[0] + food[1] + food[2] + food[3]
	var figures := [
		[str(eaten), _counted(eaten, "grain")],
		[str(int(all["prey"])), _counted(int(all["prey"]), "proie")],
		[str(int(all["divisions"])), _counted(int(all["divisions"]), "division")],
	]
	return ResultCard.new(
		"Une lignée tient",
		"Ta forme est transmise. L'eau est devenue trop petite pour ce qui vient.",
		rows,
		[[&"leave", "Sortir de l'eau", &"climb"], [&"stay", "Rester encore", &"resume"]],
		figures,
		_entries(ranking),
		true
	)


## Bilan de toute la phase : cette séance (`now`), plus celles d'avant la reprise (`past`).
static func merged(now: Dictionary, past: Dictionary) -> Dictionary:
	var all := {}
	for key: String in now:
		if key == "food":
			var sum: Array[int] = [0, 0, 0, 0]
			var old: Array = past.get("food", sum)
			for i in sum.size():
				sum[i] = now["food"][i] + int(old[i])
			all["food"] = sum
		elif key == "organelles":
			var kept: Array = past.get("organelles", []).duplicate()
			kept.append_array(Array(now["organelles"]))
			all["organelles"] = kept
		else:
			all[key] = now[key] + past.get(key, 0)
	return all


static func _lost_words(lost: int) -> String:
	return "sans rien perdre" if lost == 0 else GameUi.Catalog.many(lost, "palier") + " perdus"


static func _entries(ranking: Array) -> Array:
	var entries := []
	for entry: Dictionary in ranking:
		var mine: bool = entry["owner"] <= 1
		(
			entries
			. append(
				{
					"name": "Toi" if mine else World.Lineages.title(entry["owner"]),
					"points": entry["points"],
					"color": PLAYER_INK if mine else World.Lineages.ink(entry["owner"]),
					"mine": mine,
				}
			)
		)
	return entries


static func _counted(how_many: int, word: String) -> String:
	return word if how_many < 2 else word + "s"
