extends RefCounted
## Le couvert des arbres et l'emprise de leurs pieds, autour du joueur : deux images lues par l'herbe
## et par le sol, qui se répètent tous les 256 m (six fois par pas de recentrage : l'origine peut
## changer sans qu'un texel bouge). Tirées des arbres semés (`open_woods.gd`), par carrés de 32 m. Un fil
## en remplit les octets, par lots ; le fil principal colle le lot fini et l'envoie une seule fois.

const SIDE := 256.0
const SQUARE := 32.0
## Carrés par côté, et carrés tenus à jour de part et d'autre du joueur : 96 m de sûrs.
const SQUARES := 8
const AROUND := 3
## Carrés d'un lot, au plus : la rangée et la colonne qui entrent quand on marche en biais.
const LOT := 13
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
## Carré du joueur la dernière fois que tout était à jour : rien à chercher tant qu'il y reste.
var _full := NOWHERE
## Le lot en cours dans un fil (-1 : aucun), ses carrés, et ce qu'il remplit : [couvert, pieds] par carré.
var _task := -1
var _keys: Array[Vector2i] = []
var _made: Array = []


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)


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
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return false
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_put(middle)
	if middle == _full:
		return true
	var keys: Array[Vector2i] = []
	var short := false
	for y in range(-AROUND, AROUND + 1):
		for x in range(-AROUND, AROUND + 1):
			var key := middle + Vector2i(x, y)
			if _held[_place(key)] == key:
				continue
			short = true
			if _is_sown(woods, key):
				keys.append(key)
	if not short:
		_full = middle
	if keys.is_empty():
		return true
	if not woods.whole and keys.size() > LOT:
		keys.sort_custom(
			func(a: Vector2i, b: Vector2i) -> bool: return _away(a, middle) < _away(b, middle)
		)
		keys.resize(LOT)
	_keys = keys
	_made = []
	var job := _fill.bind(_plants(woods, keys), woods._shrub, woods._reach, _made)
	if woods.whole:
		job.call()
		_put(middle)
	else:
		_task = WorkerThreadPool.add_task(job, true, "tree shade")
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


## Les arbres de chaque carré et de ses huit voisins, rangée par rangée : des tableaux que le fil peut
## lire, le bassin n'écrit jamais dans les siens.
static func _plants(woods: Node3D, keys: Array[Vector2i]) -> Array:
	var out := []
	for key in keys:
		var nine: Array[PackedFloat32Array] = []
		for j in range(-1, 2):
			for i in range(-1, 2):
				nine.append(woods.pool.buckets.get(key + Vector2i(i, j), PackedFloat32Array()))
		out.append(nine)
	return out


## Colle le lot fini et l'envoie. Un carré que le joueur a quitté entre-temps est jeté : sa place peut
## tenir celui d'en face.
func _put(middle: Vector2i) -> void:
	var stamped := false
	for n in _keys.size():
		var key := _keys[n]
		if maxi(absi(key.x - middle.x), absi(key.y - middle.y)) > AROUND:
			continue
		var slot := Vector2i(posmod(key.x, SQUARES), posmod(key.y, SQUARES))
		_paste(_canopy, _made[n][0], CELLS, slot)
		_paste(_trunks, _made[n][1], DOTS, slot)
		_held[_place(key)] = key
		stamped = true
	_keys = []
	_made = []
	if stamped:
		canopy.update(_canopy)
		trunks.update(_trunks)


## Dans un fil : ne touche qu'à ses arguments.
static func _fill(
	plants: Array, shrub: PackedByteArray, reach: PackedFloat32Array, out: Array
) -> void:
	for nine: Array[PackedFloat32Array] in plants:
		out.append(_square(nine, shrub, reach))


## Les octets d'un carré : [couvert, pieds].
static func _square(
	nine: Array[PackedFloat32Array], shrub: PackedByteArray, reach: PackedFloat32Array
) -> Array[PackedByteArray]:
	var feet := PackedByteArray()
	feet.resize(DOTS * DOTS)
	# Deux cases de marge pour la moyenne.
	var wide := CELLS + 4
	var cover := PackedFloat32Array()
	cover.resize(wide * wide)
	for j in range(-1, 2):
		for i in range(-1, 2):
			var data := nine[(j + 1) * 3 + i + 1]
			for at in range(0, data.size(), Pool.STRIDE):
				var row := int(data[at + 5])
				var x := data[at] + i * SQUARE
				var z := data[at + 2] + j * SQUARE
				if shrub[row] == 1:
					continue
				_foot(feet, x, z, data[at + 7] * 1.25 + 0.05)
				_crown(cover, wide, x, z, reach[row] * data[at + 4])
	var cells := PackedByteArray()
	cells.resize(CELLS * CELLS)
	for y in CELLS:
		for x in CELLS:
			var sum := 0.0
			for k in 25:
				sum += minf(cover[(y + k / 5) * wide + x + k % 5], 1.0)
			cells[y * CELLS + x] = int(255.0 * smoothstep(0.15, 0.8, sum / 25.0))
	return [cells, feet]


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
