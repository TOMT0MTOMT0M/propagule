extends RefCounted
## Climat par site et par saison (printemps, été, automne, hiver).
## Poids des temps, dans l'ordre : clair, nuageux, couvert, précipitation, tempête, orage, brouillard.
## La précipitation tombe en neige quand la température passe sous 1 °C. Valeurs inventées pour le jeu,
## d'après le tableau des sites de docs/propositions/monde.md (à régler).

const KINDS := ["clear", "cloudy", "overcast", "precip", "storm", "thunder", "fog"]

const SITES := {
	"rues_basses": {"lat": 30.0, "temp": [16.0, 27.0, 19.0, 6.0], "amp": 4.0, "weights": [[25, 25, 18, 18, 3, 5, 6], [22, 22, 10, 20, 8, 16, 2], [34, 28, 14, 12, 4, 3, 5], [26, 24, 24, 14, 3, 0, 9]]},
	"mare_de_fonte": {"lat": 62.0, "temp": [-6.0, 2.0, -5.0, -18.0], "amp": 3.0, "weights": [[28, 22, 20, 18, 8, 0, 4], [36, 26, 18, 12, 4, 0, 4], [20, 22, 24, 20, 10, 0, 4], [24, 18, 20, 20, 16, 0, 2]]},
	"fosse_rouge": {"lat": 38.0, "temp": [15.0, 29.0, 18.0, 7.0], "amp": 8.0, "weights": [[40, 30, 12, 10, 2, 3, 3], [72, 18, 4, 1, 1, 4, 0], [40, 26, 16, 12, 2, 2, 2], [32, 26, 20, 16, 4, 0, 2]]},
	"cheminees": {"lat": 65.0, "temp": [3.0, 11.0, 5.0, -2.0], "amp": 2.0, "weights": [[14, 24, 28, 20, 8, 0, 6], [18, 28, 26, 18, 4, 0, 6], [8, 18, 30, 24, 16, 1, 3], [10, 16, 28, 26, 18, 0, 2]]},
	"saumure": {"lat": -77.0, "temp": [-30.0, -12.0, -28.0, -40.0], "amp": 2.0, "weights": [[55, 18, 10, 6, 10, 0, 1], [60, 20, 10, 6, 4, 0, 0], [50, 18, 12, 8, 12, 0, 0], [52, 16, 10, 6, 16, 0, 0]]},
	"marais_affaisse": {"lat": 29.0, "temp": [24.0, 30.0, 25.0, 15.0], "amp": 4.0, "weights": [[20, 26, 14, 18, 3, 11, 8], [14, 20, 10, 22, 10, 22, 2], [22, 24, 14, 18, 8, 8, 6], [20, 22, 22, 16, 2, 2, 16]]},
	"lagon_blanc": {"lat": 26.0, "temp": [30.0, 41.0, 33.0, 21.0], "amp": 7.0, "weights": [[76, 14, 4, 2, 2, 0, 2], [86, 8, 1, 0, 4, 1, 0], [78, 14, 4, 1, 2, 0, 1], [55, 24, 10, 6, 1, 1, 3]]},
	"nappe_irisee": {"lat": 43.0, "temp": [12.0, 26.0, 14.0, -1.0], "amp": 6.0, "weights": [[34, 28, 16, 12, 5, 2, 3], [58, 24, 8, 4, 2, 3, 1], [32, 26, 20, 12, 4, 0, 6], [24, 22, 28, 14, 6, 0, 6]]},
	"lac_deux_eaux": {"lat": -2.0, "temp": [22.0, 21.0, 23.0, 23.0], "amp": 6.0, "weights": [[18, 24, 16, 24, 2, 12, 4], [44, 30, 12, 6, 1, 2, 5], [20, 26, 16, 22, 2, 10, 4], [28, 30, 14, 16, 1, 7, 4]]},
	"anneau_muet": {"lat": 56.0, "temp": [2.0, 15.0, 3.0, -17.0], "amp": 5.0, "weights": [[26, 24, 22, 16, 4, 1, 7], [32, 28, 16, 14, 2, 5, 3], [18, 22, 28, 18, 6, 0, 8], [32, 20, 20, 18, 8, 0, 2]]},
}


static func pick(site: String, season: int, rng: RandomNumberGenerator) -> String:
	var weights: Array = SITES[site].weights[season]
	var total := 0
	for weight: int in weights:
		total += weight
	var roll := rng.randi_range(1, total)
	for index in weights.size():
		roll -= int(weights[index])
		if roll <= 0:
			return KINDS[index]
	return KINDS[0]
