extends RefCounted
## Ce qu'on peut entendre vivre dans chacun des douze biomes (spec 024, règle 5). Une valeur par
## biome, dans l'ordre de la carte : glace, toundra, taïga, forêt tempérée, forêt de pluie, prairie,
## maquis, savane, désert, marais, côte, volcan. Les corps qui appellent et les familles de la vie
## proche sont ceux de la rive (`world_ambience.gd`). Aucune règle de jeu ne lit ces nombres.

const NAMES: Array[String] = [
	"glace",
	"toundra",
	"taiga",
	"foret_temperee",
	"foret_de_pluie",
	"prairie",
	"maquis",
	"savane",
	"desert",
	"marais",
	"cote",
	"volcan",
]
const ICE := 0
const TUNDRA := 1
const PRAIRIE := 5
const SAVANNA := 7
const DESERT := 8
const MARSH := 9
const VOLCANIC := 11
const MAQUIS := 6

## Poids des corps qui appellent le jour : échassier, sac, siffleur, stridulant.
const DAY_KINDS: Array[String] = ["echassier", "sac", "siffleur", "stridulant"]
const DAY := [
	[0, 0, 0, 0],
	[2, 1, 0, 0],
	[1, 2, 4, 0],
	[0, 2, 8, 1],
	[2, 2, 6, 6],
	[0, 1, 4, 6],
	[0, 0, 2, 10],
	[2, 4, 0, 6],
	[0, 0, 0, 2],
	[8, 0, 2, 4],
	[6, 1, 0, 0],
	[0, 2, 0, 0],
]
## Et la nuit : nocturne, stridulant.
const NIGHT_KINDS: Array[String] = ["nocturne", "stridulant"]
const NIGHT := [
	[0, 0],
	[2, 0],
	[4, 0],
	[4, 2],
	[4, 6],
	[1, 6],
	[1, 6],
	[4, 4],
	[2, 0],
	[4, 4],
	[2, 0],
	[2, 0],
]
## Fréquence des appels (1 : celle de la rive) ; 0 : personne.
const CALL_RATE := [0.0, 0.35, 0.7, 1.0, 1.5, 0.8, 1.0, 0.8, 0.12, 1.2, 0.6, 0.08]
## Vie proche : poids des pépiements, bourdonnements, froissements, clapotis.
const LIFE_KINDS: Array[String] = ["life_peep", "life_buzz", "life_rustle", "life_plop"]
const LIFE := [
	[0.0, 0.0, 0.0, 0.0],
	[0.4, 0.2, 0.3, 0.5],
	[0.8, 0.5, 1.2, 0.4],
	[1.3, 0.8, 1.2, 0.5],
	[1.5, 1.2, 1.3, 1.0],
	[0.8, 1.6, 0.6, 0.2],
	[0.4, 1.5, 1.1, 0.0],
	[0.5, 1.3, 0.6, 0.0],
	[0.0, 0.3, 0.2, 0.0],
	[0.8, 1.0, 0.8, 2.0],
	[0.5, 0.3, 0.3, 1.2],
	[0.0, 0.0, 0.1, 0.0],
]
## Fréquence de la vie proche (1 : celle de la rive) ; 0 : rien.
const LIFE_RATE := [0.0, 0.3, 0.8, 1.0, 1.4, 0.9, 1.0, 0.8, 0.12, 1.2, 0.6, 0.08]
## L'insecte près de l'oreille.
const FLY := [0.0, 0.1, 0.4, 0.8, 1.0, 1.2, 1.5, 1.0, 0.1, 1.0, 0.3, 0.0]
## Herbe qui chante au vent, à découvert.
const GRASS := [0.0, 0.55, 0.45, 0.5, 0.4, 1.0, 0.45, 0.75, 0.05, 0.8, 0.6, 0.0]
## Pierre nue ou sol minéral au vent.
const BARE := [0.6, 0.25, 0.0, 0.0, 0.0, 0.0, 0.1, 0.05, 0.0, 0.0, 0.15, 0.8]
## Sable qui file au vent.
const SAND := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.1, 1.0, 0.0, 0.12, 0.0]
## Entre ces altitudes (m), la vie se raréfie jusqu'au silence.
const THIN_AIR := Vector2(1400.0, 2300.0)
const WHEEL := 20


static func mix(shares: PackedFloat32Array, column: Array) -> float:
	var out := 0.0
	for i in mini(shares.size(), column.size()):
		out += shares[i] * float(column[i])
	return out


## Liste de tirage de `WHEEL` places, à la proportion des poids mêlés par les parts des biomes.
## Vide quand personne ne chante là.
static func callers(
	shares: PackedFloat32Array, table: Array, kinds: Array[String]
) -> Array[String]:
	var weights := PackedFloat32Array()
	weights.resize(kinds.size())
	var total := 0.0
	for i in mini(shares.size(), table.size()):
		for k in kinds.size():
			var weight: float = shares[i] * float(table[i][k])
			weights[k] += weight
			total += weight
	var out: Array[String] = []
	if total < 0.05:
		return out
	for k in kinds.size():
		for n in roundi(WHEEL * weights[k] / total):
			out.append(kinds[k])
	return out


static func life_weights(shares: PackedFloat32Array) -> Dictionary:
	var out := {}
	for k in LIFE_KINDS.size():
		var sum := 0.0
		for i in mini(shares.size(), LIFE.size()):
			sum += shares[i] * float(LIFE[i][k])
		out[LIFE_KINDS[k]] = sum
	return out
