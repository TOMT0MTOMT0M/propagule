extends "res://landscape/cover.gd"
## L'herbe du monde ouvert : les tuiles, les touffes et les brins de la rive, tels quels, sur le sol qui
## défile. Seuls changent le shader, fabriqué au chargement (`open_shader.gd`, `build_grass`), et ce qui
## décide de poser une tuile : ici, aucune carte n'est figée.
##
## Les tuiles sont rangées dans le repère du monde (mètres depuis la case 0) et ce nœud se décale d'un
## pas entier avec l'origine : une touffe garde sa place, sa taille et son tirage.

const OpenShader := preload("res://world/open_shader.gd")
const PATCH := "res://world/shaders/open_ground.gdshaderinc"
const BLADES := "res://landscape/shaders/grass.gdshader"
const OURS := "res://world/shaders/open_grass.gdshaderinc"
const STEP := 1536.0
## Points lus par côté pour encadrer la hauteur d'une tuile, et marge (m) pour ce qui passe entre eux.
const PROBES := 5
const ROUGH := 0.6

## Tuiles posées avant que leur sol n'arrive : [famille, premier nœud, tuile].
var _early: Array[Array] = []


func build(
	ground: Node3D,
	trail: Node,
	plants: Texture2DArray,
	plant_detail: Texture2DArray,
	_bark: ShaderMaterial
) -> void:
	_ground = ground
	_trail = trail
	_plants = plants
	_plant_detail = plant_detail
	_rng.seed = 2200
	GRASS = OpenShader.shared(BLADES, PATCH, OURS)
	_blades()
	_ground.moved.connect(_on_moved)
	_ground.laid.connect(_on_laid)


func _grass(reed: float) -> ShaderMaterial:
	var material := super(reed)
	_ground.share(material)
	return material


## L'œil arrive dans le repère de Godot ; les tuiles se comptent dans celui du monde.
func follow(eye: Vector3) -> void:
	if _ground.soil_maps.is_waiting():
		return
	position = _home()
	super(eye - position)
	for material in living:
		material.set_shader_parameter("focus", eye)


func _home() -> Vector3:
	return Vector3(-_ground.anchor.x, 0.0, -_ground.anchor.y) * STEP


## L'origine change au milieu d'une image déjà préparée : l'œil du shader suit aussitôt.
func _on_moved() -> void:
	var shift := position - _home()
	position -= shift
	for material in living:
		var eye: Variant = material.get_shader_parameter("focus")
		if eye != null:
			material.set_shader_parameter("focus", eye - shift)


func _on_laid(_ring: int, _waited: float) -> void:
	var again := _early
	_early = []
	for entry in again:
		var bed: Dictionary = _beds[entry[0]]
		var place: int = entry[1] / QUARTERS
		if place < bed.tiles.size() and bed.tiles[place] == entry[2]:
			_settle(bed, entry[1], entry[2])
			bed.eye = Vector2(INF, INF)


func _lens_fade(eye: Vector3) -> Vector3:
	return super(eye + position)


## Les pieds d'arbres viennent d'`open_shade.gd` ; ni pierre ni gîte ici.
func _footprints(_den: Node3D) -> void:
	pass


func _settle(bed: Dictionary, first: int, tile: Vector2i) -> void:
	var size: float = bed.size
	var corner := Vector2(tile) * size
	bed.tiles[first / QUARTERS] = tile
	var heights := _span(corner, size)
	var lists: Array = bed.lists
	var most := 0.0
	if heights.x > heights.y:
		_early.append([bed.index, first, tile])
	elif heights.y > 0.1:
		most = _reeds_most(corner, size) if bed.of == "reeds" else _share_most(corner, size)
	var source: Array = lists[clampi(ceili((most + 0.02) * 4.0) - 1, 0, lists.size() - 1)]
	# Le shader juge la finesse d'un brin depuis le pied du nœud : il doit être au niveau du sol.
	var level := (heights.x + heights.y) * 0.5
	var part: float = size / SPLIT
	var margin: float = bed.margin
	for quarter in QUARTERS:
		var node: MultiMeshInstance3D = bed.nodes[first + quarter]
		var low := corner + Vector2(quarter % SPLIT, quarter / SPLIT) * part
		var multimesh: MultiMesh = source[quarter].mm
		var dry: bool = most > 0.004 and multimesh.visible_instance_count != 0
		bed.dry[first + quarter] = 1 if dry else 0
		bed.lows[first + quarter] = low
		node.visible = dry
		if not dry:
			continue
		node.multimesh = multimesh
		node.position = Vector3(corner.x, level, corner.y)
		node.custom_aabb = AABB(
			Vector3(
				low.x - corner.x - margin, heights.x - ROUGH - level, low.y - corner.y - margin
			),
			Vector3(
				part + margin * 2.0, heights.y - heights.x + ROUGH * 2.0 + 2.2, part + margin * 2.0
			)
		)


## Hauteurs extrêmes d'une tuile ; x > y si son sol n'est pas encore là.
func _span(corner: Vector2, size: float) -> Vector2:
	var out := Vector2(INF, -INF)
	var from := corner + Vector2(position.x, position.z)
	for j in PROBES:
		for i in PROBES:
			var at := from + Vector2(i, j) * size / (PROBES - 1)
			if _ground._under(at.x, at.y).is_empty():
				return Vector2(INF, -INF)
			var h: float = _ground.height(at.x, at.y)
			out = Vector2(minf(out.x, h), maxf(out.y, h))
	# Entre deux points d'une grande tuile, un creux ou une bosse de plus.
	var slack := size * 0.03
	return out + Vector2(-slack, slack)


## Le plus que l'herbe peut couvrir dans une tuile : `open_share`, plaque la plus drue, clairière.
func _share_most(corner: Vector2, size: float) -> float:
	var out := 0.0
	for lawn in _lawns(corner, size):
		var share := minf(lawn.x * lerpf(1.0, 2.1, clampf(lawn.w, 0.0, 1.0)), 1.0)
		out = maxf(out, share + 2.2 * minf(share, 1.0 - share))
	return minf(out, 1.0)


func _reeds_most(corner: Vector2, size: float) -> float:
	var out := 0.0
	for lawn in _lawns(corner, size):
		out = maxf(out, smoothstep(0.35, 0.85, -lawn.w + 0.02))
	return out


## La carte de l'herbe aux coins de la tuile : elle ne varie qu'à l'échelle de 48 m.
func _lawns(corner: Vector2, size: float) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var spots: Array[Vector2] = [Vector2.ONE * 0.5]
	if size > 8.0:
		spots = [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]
	for spot in spots:
		out.append(_ground.soil_maps.read(corner + spot * size)[2])
	return out
