extends RefCounted
## Ce qu'on peut trouver dans chaque couche de la Strate. Des données : chaque trouvaille suit un
## compteur du profil. Les couches suivent l'ordre de `Catalog.LAYERS` ; les parures y sont à part.

## [nom, indice tant qu'on ne l'a pas, ce qu'on lit une fois trouvé, compteur, teinte]
const LAYERS := {
	0:
	[
		["La miette", "Ce qui flotte partout.", "Mangée au moins une fois", "ate.crumb", "d8c48a"],
		["La fibre", "Longue et coriace.", "Mangée au moins une fois", "ate.fiber", "9fb56a"],
		["La goutte", "Ronde et grasse.", "Mangée au moins une fois", "ate.drop", "e8b060"],
		["La perle", "Rare, et dure à digérer.", "Mangée au moins une fois", "ate.pearl", "cdb8ee"],
		["La proie", "Plus petite que toi.", "Engloutie", "ate.prey", "8fc8c0"],
		["La chasseuse", "Elle t'a vue la première.", "Croisée de trop près", "grazed", "6c7fae"],
		["La grande", "On ne lui échappe pas deux fois.", "Elle t'a avalée", "deaths.hunter", "4d5c8a"],
		["La rivale", "Une autre lignée a faim.", "Elle t'a avalée", "deaths.rival", "7aa0c8"],
	],
	1:
	[
		["Une première fin", "Toute lignée en connaît une.", "Une cellule perdue", "deaths", "8a8578"],
		["La sœur retrouvée", "Elle te ressemble encore.", "Recroisée vivante", "sister_met", "e4f6ee"],
		["La nuit intacte", "Dormir sans une marque.", "Un jour et une nuit sans être mordue", "clean_night", "9ea8dc"],
		["Les traces de fuite", "Courir plus vite qu'elle.", "Une bête qui chargeait a renoncé", "fled", "a8b878"],
		["Le premier gîte", "Là où l'on s'endort.", "Une nuit dormie jusqu'à l'aube", "den", "b89468"],
	],
	2:
	[
		["Le battant", "Il pousse.", "Porté par ta lignée", "organ.0", "c7ded0"],
		["La cornue", "Elle digère.", "Portée par ta lignée", "organ.1", "d08a58"],
		["Le grenier", "Il garde pour les jours maigres.", "Porté par ta lignée", "organ.2", "e2d070"],
		["La braise", "Elle donne l'élan.", "Portée par ta lignée", "organ.3", "c8704c"],
		["Le Kyste", "Une coque, à l'abri.", "Formé une fois", "kyste", "bfe6d8"],
		["Le premier souffle", "Au bout de l'eau.", "Tu as respiré", "breath", "ffe2a0"],
	],
}

const Sites := preload("res://globe/sites.gd")
const Catalog := preload("res://game/progress/catalog.gd")
const Profile := preload("res://game/progress/profile.gd")


## Les trouvailles d'une couche : { name, how, won, tone, id }. La couche des parures rend les
## dépôts du catalogue, celle des lieux les neuf sites de la planète.
static func of(layer: int, profile: Profile) -> Array:
	var found := []
	if layer == 3:
		for deposit in Catalog.DEPOSITS:
			found.append({"id": deposit["id"], "won": profile.unlocked.has(deposit["id"])})
	elif layer == 4:
		for site: Dictionary in Sites.ALL:
			var won := profile.count("place.%s" % site["id"]) > 0
			found.append(
				{
					"name": site["name"],
					"how": "Ta lignée y a marché" if won else "Une terre encore sans traces.",
					"won": won,
					"tone": Color("bcd8b0"),
				}
			)
	else:
		for row: Array in LAYERS[layer]:
			var won := profile.count(row[3]) > 0
			found.append(
				{"name": row[0], "how": row[2] if won else row[1], "won": won, "tone": Color(row[4])}
			)
	return found


## Part de tout ce qui est trouvé, toutes couches confondues.
static func percent(profile: Profile) -> int:
	var won := 0
	var all := 0
	for layer in Catalog.LAYERS.size():
		for find: Dictionary in of(layer, profile):
			all += 1
			won += 1 if find["won"] else 0
	return roundi(100.0 * won / all)
