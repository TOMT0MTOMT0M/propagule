extends Node2D
## Zones sombres et lumière du vivant (décision 19). Un voile assombrit le monde par endroits,
## puis certaines cellules et nourritures y luisent. Dessin seulement : aucune règle.
## Le noeud porte le voile ; `night`, qui suit le repère du monde, porte les lueurs.

const DUSK_SHADER := preload("res://shaders/dusk.gdshader")
const GLOW_SHADER := preload("res://shaders/glow.gdshader")

## Écart entre deux zones sombres, en micromètres.
const PERIOD_UM := 700.0
## Part des autres cellules et de la nourriture qui luisent dans le noir.
const GLOWING_CELLS := 0.4
const GLOWING_FOOD := 0.3
const MAX_GLOWS := 320
## Lueurs froides : ni rouge-orangé (danger) ni jaune (objectifs).
const GLOWS: Array[Color] = [
	Color(0.20, 0.85, 1.0), Color(0.25, 1.0, 0.62), Color(0.42, 0.52, 1.0), Color(0.72, 0.45, 1.0)
]

## Obscurité minimale partout (`--dusk=`), pour les captures et les réglages.
var floor_dark := 0.0
var period_um := PERIOD_UM

var night := Node2D.new()
var glows := MultiMeshInstance2D.new()

var _veil := ColorRect.new()
var _count := 0


func _init(quads: MultiMesh, darkest: float, period: float) -> void:
	floor_dark = darkest
	period_um = period
	_veil.material = _material(DUSK_SHADER)
	_veil.material.set_shader_parameter("floor_dark", floor_dark)
	_veil.material.set_shader_parameter("period_um", period_um)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_veil)
	add_child(night)
	quads.instance_count = MAX_GLOWS
	quads.visible_instance_count = 0
	glows.multimesh = quads
	glows.material = _material(GLOW_SHADER)
	night.add_child(glows)


func fit(world: Node2D, screen: Vector2, um_per_px: float) -> void:
	night.position = world.position
	night.scale = world.scale
	_veil.size = screen
	_veil.material.set_shader_parameter("screen", screen)
	_veil.material.set_shader_parameter("um_per_px", um_per_px)


## Zones sombres du monde, comme dans `dusk.gdshader`.
func dark_at(at: Vector2) -> float:
	var p := at * TAU / period_um
	var a := sin(p.x + 1.3 * sin(p.y * 0.7) + 2.0)
	var b := sin(p.y * 0.83 + 1.7 * sin(p.x * 0.6) + 4.0)
	return maxf(smoothstep(0.05, 0.75, a * b), floor_dark)


## Début d'une image : place le voile, vide les lueurs.
func begin(camera: Vector2, player_radius: float) -> void:
	_veil.material.set_shader_parameter("camera_um", camera)
	_veil.material.set_shader_parameter("player_um", camera)
	_veil.material.set_shader_parameter("player_radius_um", player_radius)
	_count = 0


func add_cell(id: int, species: int, at: Vector2, heading: float, radius: float) -> void:
	var luck := fposmod(id * 0.618034, 1.0)
	var dark := dark_at(at)
	if luck < GLOWING_CELLS and dark >= 0.05:
		var data := Color(luck / GLOWING_CELLS, dark, 1.0, 0.0)
		_add(Transform2D(heading, Vector2.ONE * radius, 0.0, at), data, GLOWS[species % 4])


func add_food(key: Vector2i, at: Vector2, size: float) -> void:
	var luck := fposmod(hash(key) * 0.000137, 1.0)
	var dark := dark_at(at)
	if luck < GLOWING_FOOD and dark >= 0.05:
		var data := Color(luck, dark * 0.75, 0.0, 0.0)
		_add(Transform2D(0.0, Vector2.ONE * size, 0.0, at), data, GLOWS[int(luck * 40.0) % 2])


func finish() -> void:
	glows.multimesh.visible_instance_count = _count


func _add(place: Transform2D, data: Color, tone: Color) -> void:
	if _count >= MAX_GLOWS:
		return
	glows.multimesh.set_instance_transform_2d(_count, place)
	glows.multimesh.set_instance_color(_count, tone)
	glows.multimesh.set_instance_custom_data(_count, data)
	_count += 1


func _material(shader: Shader) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = shader
	return made
