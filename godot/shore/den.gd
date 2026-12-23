extends Node3D
## Le gîte : quatre rochers du paysage et une dalle posée dessus, ouverts vers la rivière.
## Décor ; la règle ne connaît que son emplacement.

const SEARCH := [-62.0, -58.0, -66.0, -54.0, -70.0, -50.0]
const BARE := 3.2
## Le jour dans l'abri, sans ombre ni source visible : ce qui entre par la bouche, puis ce que le
## sol renvoie vers le plafond et le fond. Presque sans atténuation : aucune tache claire ne
## trahit une lampe. Couleur, force de jour, couleur et force de nuit, portée, place (vers
## l'entrée, hauteur).
const DOOR_LIGHT := {
	"day": Color(0.90, 0.96, 1.0),
	"force": 2.6,
	"dark": Color(0.52, 0.66, 1.0),
	"glimmer": 0.22,
	"range": 5.2,
	"along": 2.1,
	"high": 1.0,
}
const FLOOR_LIGHT := {
	"day": Color(1.0, 0.92, 0.78),
	"force": 1.7,
	"dark": Color(0.45, 0.62, 0.95),
	"glimmer": 0.15,
	"range": 3.6,
	"along": 0.3,
	"high": 0.12,
}
## Un froid à peine visible sur la paroi du fond, sinon noire.
const BACK_LIGHT := {
	"day": Color(0.62, 0.76, 1.0),
	"force": 0.55,
	"dark": Color(0.42, 0.58, 1.0),
	"glimmer": 0.10,
	"range": 3.0,
	"along": -0.9,
	"high": 0.9,
}
## Pour les corps seuls (`BODIES`) : le visage et les pattes, vus du fond, puis un liseré venu de
## l'entrée. Le décor ne les reçoit pas, donc rien ne trahit une lampe.
const FACE_LIGHT := {
	"day": Color(0.70, 0.82, 1.0),
	"force": 0.9,
	"dark": Color(0.45, 0.60, 1.0),
	"glimmer": 0.22,
	"range": 4.0,
	"along": -1.5,
	"high": 0.7,
	"bodies": true,
}
const RIM_LIGHT := {
	"day": Color(0.92, 0.97, 1.0),
	"force": 1.8,
	"dark": Color(0.55, 0.70, 1.0),
	"glimmer": 0.5,
	"range": 4.5,
	"along": 1.9,
	"high": 1.7,
	"bodies": true,
}
const LIGHTS := [DOOR_LIGHT, FLOOR_LIGHT, BACK_LIGHT, FACE_LIGHT, RIM_LIGHT]
## Calque que portent les corps (voir `shore_stage.gd`).
const BODIES := 1 << 10
const Room := preload("res://shore/den_room.gd")

var place := Vector2.ZERO
## Direction de l'entrée, dans le plan.
var mouth := Vector2.RIGHT

## Place libre pour l'œil de la caméra.
var room := Room.new()

var _lights: Array[OmniLight3D] = []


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
	land.clear_brush(place + mouth * 1.2, BARE)
	for kind: Dictionary in LIGHTS:
		_light(kind)
	if not land.build_shelter(self):
		_pile(land)
	room.build(
		self,
		func(at: Vector3) -> float:
			return land.ground.height(position.x + at.x, position.z + at.z) - position.y
	)


## Sans gîte propre au lieu : des rochers et une dalle.
func _pile(land: Node3D) -> void:
	var level := position.y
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


## Nuit de 0 à 1 : l'appoint baisse et bleuit avec le jour.
func daylight(night: float) -> void:
	for i in _lights.size():
		var kind: Dictionary = LIGHTS[i]
		_lights[i].light_energy = lerpf(kind["force"], kind["glimmer"], night)
		_lights[i].light_color = (kind["day"] as Color).lerp(kind["dark"], night)


func _light(kind: Dictionary) -> void:
	var light := OmniLight3D.new()
	light.light_color = kind["day"]
	light.light_energy = kind["force"]
	light.light_specular = 0.0
	light.light_indirect_energy = 0.0
	light.light_volumetric_fog_energy = 0.0
	light.omni_range = kind["range"]
	light.omni_attenuation = 0.1
	light.shadow_enabled = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = 14.0
	light.distance_fade_length = 6.0
	if kind.has("bodies"):
		light.light_cull_mask = BODIES
	light.position = Vector3(mouth.x * kind["along"], kind["high"], mouth.y * kind["along"])
	add_child(light)
	_lights.append(light)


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
