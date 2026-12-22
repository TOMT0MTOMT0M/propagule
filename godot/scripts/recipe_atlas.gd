extends RefCounted
## Range chaque recette rencontrée dans deux petites textures lues par `cell.gdshader` :
## une ligne par recette, contour en rayons polaires d'un côté, organites de l'autre.

const ANGLES := 256
const ROWS := 128
const MAX_ORGANELLES := 16

## Genre d'organite du pont -> forme dessinée par le shader
## (0 battant, 1 poche digestive, 2 réserve, 3 noyau, 4 vésicule quelconque).
const SHAPE_OF_KIND := {0: 0, 1: 1, 2: 2, 3: 3}
const SHAPE_UNKNOWN := 4

var outline_texture: ImageTexture
var organelle_texture: ImageTexture

var _outlines := Image.create_empty(ANGLES, ROWS, false, Image.FORMAT_RF)
var _organelles := Image.create_empty(MAX_ORGANELLES * 2 + 1, ROWS, false, Image.FORMAT_RGBAF)
var _row_of := {}
var _dirty := false


func _init() -> void:
	outline_texture = ImageTexture.create_from_image(_outlines)
	organelle_texture = ImageTexture.create_from_image(_organelles)


## Ligne de la recette ; la fabrique au premier passage.
func row(recipe: PackedByteArray, source: Object) -> int:
	if _row_of.has(recipe):
		return _row_of[recipe]
	if _row_of.size() >= ROWS:
		# Atlas plein : on repart de zéro, les lignes utiles reviennent dès cette image.
		_row_of.clear()
	var index := _row_of.size()
	_row_of[recipe] = index
	_write_outline(index, source.call("cell_outline", recipe, ANGLES))
	_write_organelles(index, source.call("cell_organelles", recipe))
	_dirty = true
	return index


func flush() -> void:
	if _dirty:
		outline_texture.update(_outlines)
		organelle_texture.update(_organelles)
		_dirty = false


## Rééchantillonne à angles réguliers, puis lisse un peu : aucune facette ne doit survivre,
## même si la recette ne porte que quelques dizaines de rayons.
func _write_outline(index: int, points: PackedVector2Array) -> void:
	var radii := PackedFloat32Array()
	radii.resize(ANGLES)
	radii.fill(1.0)
	var count := points.size()
	for i in count:
		var a := points[i]
		var b := points[(i + 1) % count]
		var from := fposmod(a.angle(), TAU) / TAU * ANGLES
		var span := angle_difference(a.angle(), b.angle()) / TAU * ANGLES
		if absf(span) < 0.0001:
			continue
		var low := minf(from, from + span)
		var high := maxf(from, from + span)
		for step in range(ceili(low), floori(high) + 1):
			var t := (float(step) - from) / span
			radii[posmod(step, ANGLES)] = lerpf(a.length(), b.length(), t)
	for i in ANGLES:
		var sum := 0.0
		var total := 0.0
		for k in range(-5, 6):
			var weight := exp(-k * k / 8.0)
			sum += radii[posmod(i + k, ANGLES)] * weight
			total += weight
		_outlines.set_pixel(i, index, Color(sum / total, 0.0, 0.0))


func _write_organelles(index: int, list: Array) -> void:
	var count := mini(list.size(), MAX_ORGANELLES)
	_organelles.set_pixel(0, index, Color(count, 0.0, 0.0, 0.0))
	for i in count:
		var item: Dictionary = list[i]
		var at: Vector2 = item["pos"]
		var shape: int = SHAPE_OF_KIND.get(item["kind"], SHAPE_UNKNOWN)
		_organelles.set_pixel(1 + i * 2, index, Color(at.x, at.y, item["size"], item["angle"]))
		_organelles.set_pixel(2 + i * 2, index, Color(shape, i * 0.618 + index * 0.37, 0.0, 0.0))
