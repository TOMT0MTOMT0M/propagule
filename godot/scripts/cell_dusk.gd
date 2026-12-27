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
	var p := at / (period_um * 0.42)
	var bend := 0.34 * Vector2(sin(p.y * 2.3 + 1.0), sin(p.x * 1.9 + 4.0))
	p += bend + 0.13 * Vector2(sin(p.y * 5.3 + 2.0), sin(p.x * 6.1))
	var turned := Vector2(0.8 * p.x - 0.6 * p.y, 0.6 * p.x + 0.8 * p.y)
	var other := Vector2(0.28 * p.x - 0.96 * p.y, 0.96 * p.x + 0.28 * p.y)
	var v := 0.50 * _noise(turned) + 0.32 * _noise(other * 1.7 + Vector2(19.0, 7.0))
	v += 0.18 * _noise(p * 3.9 + Vector2(5.0, 43.0))
	return maxf(smoothstep(0.500, 0.716, v), floor_dark)


## Même bruit que le shader : hasard en entiers, sur 32 bits.
## pcg2d de Mark Jarzynski et Marc Olano (MIT, © 2020) : https://github.com/markjarzynski/PCG3D
static func _hash(x: int, y: int) -> float:
	var vx := (x * 1664525 + 1013904223) & 0xFFFFFFFF
	var vy := (y * 1664525 + 1013904223) & 0xFFFFFFFF
	for turn in 2:
		vx = (vx + vy * 1664525) & 0xFFFFFFFF
		vy = (vy + vx * 1664525) & 0xFFFFFFFF
		vx ^= vx >> 16
		vy ^= vy >> 16
	return vx / 4294967295.0


static func _noise(p: Vector2) -> float:
	var x := floori(p.x)
	var y := floori(p.y)
	var f := p - Vector2(x, y)
	f = f * f * f * (f * (f * 6.0 - Vector2(15.0, 15.0)) + Vector2(10.0, 10.0))
	var top := lerpf(_hash(x, y), _hash(x + 1, y), f.x)
	return lerpf(top, lerpf(_hash(x, y + 1), _hash(x + 1, y + 1), f.x), f.y)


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
