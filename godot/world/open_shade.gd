extends RefCounted
## Le couvert des arbres et l'emprise de leurs pieds, autour du joueur : deux images lues par l'herbe
## et par le sol, qui se répètent tous les 256 m (six fois par pas de recentrage : l'origine peut
## changer sans qu'un texel bouge). Tirées des arbres semés (`open_woods.gd`), par carrés de 32 m, un
## par image de jeu ; tout d'un coup au chargement.

const SIDE := 256.0
const SQUARE := 32.0
## Carrés par côté, et carrés tenus à jour de part et d'autre du joueur : 96 m de sûrs.
const SQUARES := 8
const AROUND := 3
## Couvert : une case de 4 m. Pieds : 20 cm.
const CELL := 4.0
const CELLS := 8
const DOT := 0.2
const DOTS := 160
## Carrés de 32 m dans un morceau moyen.
const PER_CHUNK := 24
const NOWHERE := Vector2i(1 << 30, 0)
const Pool := preload("res://landscape/trees/tree_pool.gd")

var canopy: ImageTexture
var trunks: ImageTexture
## Le joueur, repère de Godot : la lecture s'arrête à 86 m de lui.
var eye := Vector2.ZERO

var _canopy := Image.create_empty(SQUARES * CELLS, SQUARES * CELLS, false, Image.FORMAT_L8)
var _trunks := Image.create_empty(SQUARES * DOTS, SQUARES * DOTS, false, Image.FORMAT_L8)
## Carré du monde que tient chaque place.
var _held: Array[Vector2i] = []


func _init() -> void:
	canopy = ImageTexture.create_from_image(_canopy)
	trunks = ImageTexture.create_from_image(_trunks)
	_held.resize(SQUARES * SQUARES)
	_held.fill(NOWHERE)


## `at` : le joueur, repère de Godot ; `anchor` : l'origine, en pas de 1 536 m. Vrai si tout est à jour.
func follow(at: Vector2, anchor: Vector2i, woods: Node3D) -> bool:
	eye = at
	if woods == null:
		return true
	var middle := Vector2i((eye / SQUARE).floor()) + anchor * 48
	var best := NOWHERE
	for y in range(-AROUND, AROUND + 1):
		for x in range(-AROUND, AROUND + 1):
			var key := middle + Vector2i(x, y)
			if _held[_place(key)] == key or not _is_sown(woods, key):
				continue
			if woods.whole:
				_stamp(woods, key)
				best = key
			elif best == NOWHERE or _away(key, middle) < _away(best, middle):
				best = key
	if best == NOWHERE:
		return true
	if not woods.whole:
		_stamp(woods, best)
	canopy.update(_canopy)
	trunks.update(_trunks)
	return false


## Couvert au-dessus d'un point (repère de Godot), 0 à 1, comme le shader le lit.
func canopy_at(at: Vector2) -> float:
	var wide := SQUARES * CELLS
	var p := at / CELL - Vector2.ONE * 0.5
	var base := p.floor()
	var t := p - base
	var out := 0.0
	for k in 4:
		var x := posmod(int(base.x) + (k & 1), wide)
		var y := posmod(int(base.y) + (k >> 1), wide)
		out += (
			_canopy.get_pixel(x, y).r
			* (t.x if k & 1 else 1.0 - t.x)
			* (t.y if k >> 1 else 1.0 - t.y)
		)
	return out


static func _place(key: Vector2i) -> int:
	return posmod(key.y, SQUARES) * SQUARES + posmod(key.x, SQUARES)


static func _away(key: Vector2i, middle: Vector2i) -> int:
	return (key - middle).length_squared()


## Les arbres du carré et de ses voisins sont connus.
func _is_sown(woods: Node3D, key: Vector2i) -> bool:
	for corner: Vector2i in [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]:
		var plot: Variant = woods._plots.get(Vector2i((Vector2(key + corner) / PER_CHUNK).floor()))
		if plot == null or not plot.laid:
			return false
	return true


func _stamp(woods: Node3D, key: Vector2i) -> void:
	var slot := Vector2i(posmod(key.x, SQUARES), posmod(key.y, SQUARES))
	var feet := PackedByteArray()
	feet.resize(DOTS * DOTS)
	# Deux cases de marge pour la moyenne.
	var wide := CELLS + 4
	var cover := PackedFloat32Array()
	cover.resize(wide * wide)
	for j in range(-1, 2):
		for i in range(-1, 2):
			var data: PackedFloat32Array = woods.pool.buckets.get(
				key + Vector2i(i, j), PackedFloat32Array()
			)
			for at in range(0, data.size(), Pool.STRIDE):
				var row := int(data[at + 5])
				var x := data[at] + i * SQUARE
				var z := data[at + 2] + j * SQUARE
				if woods._shrub[row] == 1:
					continue
				_foot(feet, x, z, data[at + 7] * 1.25 + 0.05)
				_crown(cover, wide, x, z, woods._reach[row] * data[at + 4])
	var cells := PackedByteArray()
	cells.resize(CELLS * CELLS)
	for y in CELLS:
		for x in CELLS:
			var sum := 0.0
			for k in 25:
				sum += minf(cover[(y + k / 5) * wide + x + k % 5], 1.0)
			cells[y * CELLS + x] = int(255.0 * smoothstep(0.15, 0.8, sum / 25.0))
	_paste(_canopy, cells, CELLS, slot)
	_paste(_trunks, feet, DOTS, slot)
	_held[_place(key)] = key


static func _paste(onto: Image, bytes: PackedByteArray, side: int, slot: Vector2i) -> void:
	var piece := Image.create_from_data(side, side, false, Image.FORMAT_L8, bytes)
	onto.blit_rect(piece, Rect2i(0, 0, side, side), slot * side)


## Un pied : plein jusqu'à `radius`, puis un bord d'un texel.
static func _foot(feet: PackedByteArray, x: float, z: float, radius: float) -> void:
	var reach := radius + DOT
	for j in range(maxi(int((z - reach) / DOT), 0), mini(int((z + reach) / DOT) + 1, DOTS)):
		for i in range(maxi(int((x - reach) / DOT), 0), mini(int((x + reach) / DOT) + 1, DOTS)):
			var away := Vector2((i + 0.5) * DOT - x, (j + 0.5) * DOT - z).length()
			var share := clampf((radius - away) / DOT + 1.0, 0.0, 1.0)
			feet[j * DOTS + i] = maxi(feet[j * DOTS + i], int(255.0 * share))


## Même compte que les bois (`open_woods.gd`, `_canopy`).
static func _crown(cover: PackedFloat32Array, wide: int, x: float, z: float, radius: float) -> void:
	var cx := x / CELL + 2.0
	var cz := z / CELL + 2.0
	var reach := ceili(radius / CELL)
	for j in range(maxi(floori(cz) - reach, 0), mini(floori(cz) + reach + 1, wide)):
		for i in range(maxi(floori(cx) - reach, 0), mini(floori(cx) + reach + 1, wide)):
			var away := Vector2(cx - i - 0.5, cz - j - 0.5).length() * CELL
			cover[j * wide + i] += clampf((radius + 2.0 - away) / CELL, 0.0, 1.0) * 0.45
