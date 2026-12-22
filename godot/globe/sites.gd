extends RefCounted
## Sites de départ, d'après `docs/propositions/monde.md` (section 4).
## Longitudes et latitudes provisoires. Le site caché n'est pas listé ici, exprès.

const ALL := [
	{
		"id": &"low_streets",
		"name": "Les Rues-Basses",
		"place": "Côte de Chine orientale",
		"at": Vector2(121.0, 31.0),
		"temperature": "18 °C",
		"salt": 2,
		"light": 3,
		"hard": 1,
		"level": "Facile",
	},
	{
		"id": &"meltwater_pool",
		"name": "La Mare de Fonte",
		"place": "Calotte du Couchant",
		"at": Vector2(8.3, 61.6),
		"temperature": "0 à 2 °C",
		"salt": 0,
		"light": 5,
		"hard": 2,
		"level": "Moyenne",
	},
	{
		"id": &"red_pit",
		"name": "La Fosse Rouge",
		"place": "Collines Rouges",
		"at": Vector2(-6.6, 37.7),
		"temperature": "17 °C",
		"salt": 2,
		"light": 3,
		"hard": 3,
		"level": "Difficile",
	},
	{
		"id": &"chimneys",
		"name": "Les Cheminées",
		"place": "Fjord de la Dorsale",
		"at": Vector2(-18.2, 66.1),
		"temperature": "5 à 70 °C",
		"salt": 3,
		"light": 0,
		"hard": 2,
		"level": "Moyenne",
	},
	{
		"id": &"brine",
		"name": "La Saumure",
		"place": "Continent Fendu",
		"at": Vector2(161.9, -77.4),
		"temperature": "−10 °C",
		"salt": 5,
		"light": 0,
		"hard": 4,
		"level": "Très difficile",
	},
	{
		"id": &"sunken_marsh",
		"name": "Le Marais Affaissé",
		"place": "Golfe du Mexique",
		"at": Vector2(-91.0, 30.4),
		"temperature": "26 °C",
		"salt": 1,
		"light": 2,
		"hard": 2,
		"level": "Moyenne",
	},
	{
		"id": &"white_lagoon",
		"name": "Le Lagon Blanc",
		"place": "Golfe Blanc",
		"at": Vector2(52.3, 24.0),
		"temperature": "30 à 45 °C",
		"salt": 4,
		"light": 5,
		"hard": 2,
		"level": "Moyenne",
	},
	{
		"id": &"iridescent_slick",
		"name": "La Nappe Irisée",
		"place": "Rive de la Mer Rétrécie",
		"at": Vector2(49.9, 40.4),
		"temperature": "15 °C",
		"salt": 2,
		"light": 2,
		"hard": 3,
		"level": "Difficile",
	},
	{
		"id": &"two_water_lake",
		"name": "Le Lac à Deux Eaux",
		"place": "Fossé Vert",
		"at": Vector2(29.2, -2.0),
		"temperature": "24 °C",
		"salt": 1,
		"light": 4,
		"hard": 3,
		"level": "Difficile",
	},
]


## Direction depuis le centre du globe, dans le repère de `planet.gdshader`.
static func direction(place: Vector2) -> Vector3:
	var lon := deg_to_rad(place.x)
	var lat := deg_to_rad(place.y)
	return Vector3(cos(lat) * cos(lon), sin(lat), -cos(lat) * sin(lon))
