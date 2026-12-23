extends Node3D
## Le gîte : quatre rochers du paysage et une dalle posée dessus, ouverts vers la rivière.
## Décor ; la règle ne connaît que son emplacement.

const SEARCH := [-62.0, -58.0, -66.0, -54.0, -70.0, -50.0]
const BARE := 3.2
## Jour renvoyé par le sol à l'intérieur : lumière d'appoint sans ombre, de jour puis de nuit.
const BOUNCE_TONE := Color(1.0, 0.93, 0.82)
const BOUNCE_DAY := 2.4
const BOUNCE_NIGHT := 0.25

var place := Vector2.ZERO
## Direction de l'entrée, dans le plan.
var mouth := Vector2.RIGHT

var _bounce: OmniLight3D


func build(land: Node3D) -> void:
	settle(land)
	furnish(land)


## Cherche un replat sec sur la rive d'en face, loin en aval. Séparé de `furnish` pour que la rive
## puisse rendre une image entre les deux au chargement.
func settle(land: Node3D) -> void:
	place = _find(land)
	mouth = Vector2(signf(land.ground.river_x(place.y) - place.x), 0.0)
	var level: float = land.ground.height(place.x, place.y)
	position = Vector3(place.x, level, place.y)


## Dégage le sol et pose le gîte ; après `settle`.
func furnish(land: Node3D) -> void:
	var level := position.y
	land.clear_brush(place + mouth * 1.2, BARE)
	_light_inside()
	if land.build_shelter(self):
		return
	var stone: Material = land._remains.material(2, 0.5, 0.50, 0.35, 0.10, 0.9)
	var side := mouth.orthogonal()
	var walls := [
		[-mouth * 1.75, 1.15, 0.4],
		[side * 1.6 - mouth * 0.45, 1.05, 1.9],
		[-side * 1.6 - mouth * 0.45, 1.10, 3.3],
		[side * 1.75 + mouth * 1.0, 0.55, 5.0],
		[-side * 1.9 + mouth * 0.8, 0.40, 2.2],
	]
	for i in walls.size():
		var at: Vector2 = walls[i][0]
		var size: float = walls[i][1]
		var under: float = land.ground.height(place.x + at.x, place.y + at.y) - level
		var turn := Basis(Vector3.UP, walls[i][2]).scaled(Vector3(size, size * 1.15, size))
		_stone(land, stone, i, turn, Vector3(at.x, under + size * 0.35, at.y))
		land.add_block(place + at, size * 0.62)
	var lid := Basis(Vector3(0.0, 0.0, 1.0), 0.07).scaled(Vector3(1.85, 0.42, 2.15))
	_stone(land, stone, 1, lid, Vector3(-mouth.x * 0.55, 1.28, 0.0))


## Nuit de 0 à 1 : l'appoint baisse avec le jour.
func daylight(night: float) -> void:
	if _bounce != null:
		_bounce.light_energy = lerpf(BOUNCE_DAY, BOUNCE_NIGHT, night)


## Basse et près de l'entrée, d'où vient le jour ; éteinte par la distance.
func _light_inside() -> void:
	_bounce = OmniLight3D.new()
	_bounce.light_color = BOUNCE_TONE
	_bounce.light_energy = BOUNCE_DAY
	_bounce.light_specular = 0.0
	_bounce.light_indirect_energy = 0.0
	_bounce.light_volumetric_fog_energy = 0.0
	_bounce.omni_range = 3.2
	_bounce.omni_attenuation = 0.6
	_bounce.shadow_enabled = false
	_bounce.distance_fade_enabled = true
	_bounce.distance_fade_begin = 14.0
	_bounce.distance_fade_length = 6.0
	_bounce.position = Vector3(mouth.x * 0.6, 0.95, mouth.y * 0.6)
	add_child(_bounce)


func _stone(land: Node3D, skin: Material, index: int, turn: Basis, at: Vector3) -> void:
	var node := MeshInstance3D.new()
	node.mesh = land._remains.rocks[index % land._remains.rocks.size()]
	node.material_override = skin
	node.transform = Transform3D(turn, at)
	add_child(node)


func _find(land: Node3D) -> Vector2:
	var best := Vector2.ZERO
	var worth := -INF
	for z: float in SEARCH:
		for step in 14:
			var x: float = land.ground.river_x(z) - land.ground.river_half(z) - 6.0 - step
			var at := Vector2(x, z)
			var dry: float = land.ground.height(x, z) - land.ground.water_y(z)
			var score: float = land.ground.normal(x, z).y * 40.0 - step * 0.15
			score -= at.distance_to(land.clear_of(at, 3.2)) * 4.0
			score -= 30.0 if dry < 0.8 else 0.0
			score -= maxf(5.0 - land.tree_gap(at), 0.0) * 3.0
			if score > worth:
				worth = score
				best = at
	return best
