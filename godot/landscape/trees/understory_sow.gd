extends RefCounted
## Decides what grows and lies on one block of the forest floor (spec 027). Runs on a worker thread:
## reads its tables and what `Block` was given, writes only in that block; what comes out of a table gets
## its type before any sum or test (docs/technique/gdscript-et-fils.md). Everything comes from the
## trees, the heights, the soils and draws tied to a cell of the world (grids of 1.5, 3 and 12 m,
## all repeating every 1,536 m): never from the order of the blocks. `open_understory.gd` calls it.
##
## The amounts are here, see docs/monde/arbres/sous-bois.md.

## Families of trees: broad leaves, cold forest, dry forest.
enum { BROAD, COLD, DRY }

const Species := preload("species.gd")

const STEP := 1536.0
const SIDE := 48.0
const BLOCKS := 32  # blocks in one step of the origin
const PLANT := 8  # floats per plant of `tree_pool.gd`
## Things counted per block: trunks, stumps, plates, branches, ferns, young trees, colonies.
const KINDS := 7
## Fine ground: side of a chunk, points per side.
const FINE := 192.0
const POINTS := 513
## How far around a point the trees decide what grows there (m).
const AROUND := 15.0
## Grid of the trees' influence, and grid of the soils.
const FIELD := 3.0
const FIELDS := 17
const SOIL := 6.0
const SOILS := 9
const FAMILY := {
	"beech": BROAD,
	"oak": BROAD,
	"hazel": BROAD,
	"holly": BROAD,
	"spruce": COLD,
	"scots": COLD,
	"birch": COLD,
	"holm_oak": DRY,
	"aleppo": DRY,
}
## Young tree found near a grown one.
const CHILD := {
	"beech": "beech",
	"oak": "oak",
	"spruce": "spruce",
	"scots": "spruce",
	"birch": "birch",
	"holm_oak": "holm_oak",
	"aleppo": "holm_oak",
}
## What a hectare of closed wood receives, per family: trunks, stumps, root plates, branches. Plates
## are off (they would be 3.2 and 4.5): the shape reads as a cardboard rock.
const PER_HA := [[13.0, 7.0, 0.0, 66.0], [19.0, 9.0, 0.0, 74.0], [3.5, 1.6, 0.0, 17.0]]
## Share of the draws lost to trunks, slopes and soils: the draw is raised by as much.
const LOST := 1.3
## Where a patch starts and is full, on a noise from 0 to 1: ferns per family, then young trees.
const FERN_PATCH := [Vector2(0.425, 0.50), Vector2(0.61, 0.67)]
const YOUNG_PATCH := [Vector2(0.50, 0.58), Vector2(0.45, 0.54), Vector2(0.50, 0.60)]
## Half width of the paths left open through ferns and young trees, on the noise that draws them.
const PATH := Vector2(0.035, 0.065)
## Steepest ground, as a rise per metre (40 degrees), and largest share of soils that bear nothing.
const STEEP := 0.84
const BARREN := 0.62
## Wood that shows less than this is no obstacle (m), as in `landscape/obstacles.gd`.
const LOW := 0.03


## A piece of the big wood as a body meets it (docs/systemes/collisions-du-decor.md): an oval on the
## ground and its heights. In `outlines`: from the origin of its shape; in a block: from its corner.
class Lump:
	var at := Vector2.ZERO
	## Half axes; `half.x` follows the heading `turn`.
	var half := Vector2.ONE
	var turn := 0.0
	## Ground under its middle, top of the wood there, and share of that top where one can stand.
	var base := 0.0
	var top := 0.0
	var flat := 0.0
	## What a lying trunk climbs per metre along `turn`: it follows the slope, and so does its top.
	var rise := 0.0


class Block:
	var index := Vector2i.ZERO
	var task := -1
	var ready := false
	var asked := 0
	## Taken on the main thread, read by the worker.
	var plants: Array = []  # [corner of the square from the block, its plants]
	var heights := {}  # fine chunk -> its heights
	var soils := PackedFloat32Array()
	## Written by the worker.
	var buffers := {}  # form -> PackedFloat32Array
	var low := 0.0
	var high := 0.0
	## Trunks, stumps and plates: (x, z, radius), from the corner. Only read by the prints.
	var big := PackedVector3Array()
	## The same, as a body meets them.
	var lumps: Array[Lump] = []
	var counts := PackedInt32Array()
	var took := 0
	## Nodes: form -> [full, simple].
	var nodes := {}


## What the trees make of a block: per point of a grid of 3 m, weight of each family and shade.
class Shelter:
	var weights: Array[PackedFloat32Array] = []
	var cover := PackedFloat32Array()
	## Trunks: x, z, radius, row; and which ones stand near each square of 3 m.
	var trunks: Array[Vector4] = []
	var near := {}

	func read(field: PackedFloat32Array, x: float, z: float) -> float:
		var u := clampf(x / FIELD, 0.0, FIELDS - 1.001)
		var v := clampf(z / FIELD, 0.0, FIELDS - 1.001)
		var at := int(v) * FIELDS + int(u)
		var fu := u - int(u)
		var fv := v - int(v)
		return lerpf(
			lerpf(field[at], field[at + 1], fu),
			lerpf(field[at + FIELDS], field[at + FIELDS + 1], fu),
			fv
		)

	## Room between a circle and the closest trunk or shrub.
	func room(x: float, z: float) -> float:
		var out := INF
		for n: int in near.get(Vector2i(floori(x / FIELD), floori(z / FIELD)), []):
			var t := trunks[n]
			out = minf(out, Vector2(t.x - x, t.y - z).length() - t.z)
		return out


## Shapes that take room: name -> (half length, radius).
var sizes := {}
## What a body meets of them: name -> its `Lump`s (`open_understory.gd` measures the meshes).
var outlines := {}
var world_seed := 1
## Per row of `tree_stock.gd`: family (-1: no influence), young tree, bark, shrub, reach of the
## crown,
## footprint.
var _family := PackedInt32Array()
var _child: Array[String] = []
var _bark := PackedFloat32Array()
var _shrub := PackedByteArray()
var _reach := PackedFloat32Array()
var _foot := PackedFloat32Array()


func read_rows(stock: RefCounted) -> void:
	for row: Dictionary in stock.rows:
		var s: Dictionary = stock.species[row.species]
		_family.append(FAMILY.get(s.id, -1))
		_child.append(CHILD.get(s.id, ""))
		_bark.append(float(Species.BARKS.find(Species.SPECIES[s.id].bark[0])))
		_shrub.append(int(s.shrub))
		_reach.append(row.wide * 0.5)
		_foot.append(row.foot)


func sow(block: Block) -> void:
	var began := Time.get_ticks_usec()
	block.counts.resize(KINDS)
	block.low = INF
	block.high = -INF
	var shelter := _shelter(block)
	_sow_timber(block, shelter)
	_sow_branches(block, shelter)
	_sow_young(block, shelter)
	_sow_ferns(block, shelter)
	if block.low > block.high:
		block.low = 0.0
		block.high = 0.0
	block.took = (Time.get_ticks_usec() - began) / 1000


func _shelter(block: Block) -> Shelter:
	var s := Shelter.new()
	for n in 3:
		s.weights.append(PackedFloat32Array())
		s.weights[n].resize(FIELDS * FIELDS)
	s.cover.resize(FIELDS * FIELDS)
	for entry: Array in block.plants:
		var from: Vector2 = entry[0]
		var data: PackedFloat32Array = entry[1]
		for i in range(0, data.size(), PLANT):
			var x := from.x + data[i]
			var z := from.y + data[i + 2]
			if minf(x, z) < -AROUND or maxf(x, z) > SIDE + AROUND:
				continue
			var row := int(data[i + 5])
			var family := _family[row]
			var shrub: bool = _shrub[row] == 1
			var wide: float = _foot[row] * data[i + 4] * 0.55 if shrub else data[i + 7]
			_stand(s, Vector4(x, z, wide, row))
			if family < 0:
				continue
			var crown: float = 0.0 if shrub else _reach[row] * data[i + 4] + 4.0
			var part := 0.3 if shrub else 1.0
			var u := Vector2i(ceili((x - AROUND) / FIELD), floori((x + AROUND) / FIELD))
			var v := Vector2i(ceili((z - AROUND) / FIELD), floori((z + AROUND) / FIELD))
			for j in range(maxi(v.x, 0), mini(v.y, FIELDS - 1) + 1):
				for k in range(maxi(u.x, 0), mini(u.y, FIELDS - 1) + 1):
					var away := Vector2(k * FIELD - x, j * FIELD - z).length()
					if away >= AROUND:
						continue
					var at := j * FIELDS + k
					s.weights[family][at] += part * (1.0 - away * away / (AROUND * AROUND))
					s.cover[at] += clampf((crown - away) / 8.0, 0.0, 1.0) * 0.45
	for at in s.cover.size():
		s.cover[at] = smoothstep(0.15, 0.9, s.cover[at])
	return s


func _stand(s: Shelter, trunk: Vector4) -> void:
	var n := s.trunks.size()
	s.trunks.append(trunk)
	var reach := trunk.z + 1.5
	for z in range(floori((trunk.y - reach) / FIELD), floori((trunk.y + reach) / FIELD) + 1):
		for x in range(floori((trunk.x - reach) / FIELD), floori((trunk.x + reach) / FIELD) + 1):
			var key := Vector2i(x, z)
			if not s.near.has(key):
				s.near[key] = PackedInt32Array()
			s.near[key].append(n)


## How much of a wood stands here, 0 to 1, and its main family: (share, family).
func _wood_at(s: Shelter, x: float, z: float) -> Vector2:
	var best := BROAD
	var total := 0.0
	var top := -1.0
	for family in 3:
		var w := s.read(s.weights[family], x, z)
		total += w
		if w > top:
			top = w
			best = family
	# A dry wood is thin by nature.
	var full := smoothstep(0.4, 1.8, total) if best == DRY else smoothstep(1.2, 4.0, total)
	return Vector2(full, best)


## The closest grown tree: its row, or -1.
func _neighbour(s: Shelter, x: float, z: float) -> int:
	var best := INF
	var out := -1
	for t in s.trunks:
		if t.w < 0.0 or _shrub[int(t.w)] == 1:
			continue
		var d := (t.x - x) * (t.x - x) + (t.y - z) * (t.y - z)
		if d < best:
			best = d
			out = int(t.w)
	return out


## Height of the fine ground, from the corner of the block.
func _height(block: Block, x: float, z: float) -> float:
	var inside := Vector2(posmod(block.index.x, 4), posmod(block.index.y, 4)) * SIDE
	var spot := (inside + Vector2(x, z)) / FINE
	var chunk := spot.floor()
	var heights: PackedFloat32Array = block.heights[Vector2i(chunk)]
	var at := (spot - chunk) * (POINTS - 1)
	var i := mini(int(at.x), POINTS - 2)
	var j := mini(int(at.y), POINTS - 2)
	var u := at.x - i
	var v := at.y - j
	var n := j * POINTS + i
	return lerpf(
		lerpf(heights[n], heights[n + 1], u),
		lerpf(heights[n + POINTS], heights[n + POINTS + 1], u),
		v
	)


## Slope over one metre: (rise along x, rise along z).
func _slope(block: Block, x: float, z: float) -> Vector2:
	return Vector2(
		_height(block, x + 0.5, z) - _height(block, x - 0.5, z),
		_height(block, x, z + 0.5) - _height(block, x, z - 0.5)
	)


## Share of the soils that bear nothing.
static func _barren(block: Block, x: float, z: float) -> float:
	var u := clampf(x / SOIL, 0.0, SOILS - 1.001)
	var v := clampf(z / SOIL, 0.0, SOILS - 1.001)
	var at := int(v) * SOILS + int(u)
	var s := block.soils
	return lerpf(
		lerpf(s[at], s[at + 1], u - int(u)),
		lerpf(s[at + SOILS], s[at + SOILS + 1], u - int(u)),
		v - int(v)
	)


## A draw from 0 to 1, tied to a cell of the world: same seed, same cell, same draw.
func _draw(cell: Vector2i, salt: int) -> float:
	var h := cell.x * 374761393 + cell.y * 668265263 + salt * 1442695041 + world_seed * 97531
	h &= 0xffffffff
	h = ((h ^ (h >> 15)) * 2246822519) & 0xffffffff
	h = ((h ^ (h >> 13)) * 3266489917) & 0xffffffff
	return float(h ^ (h >> 16)) / 4294967296.0


## Smooth noise from 0 to 1, of mesh `pitch` (a divisor of 1,536 m), at a place of the block.
func _noise(block: Block, x: float, z: float, pitch: float, salt: int) -> float:
	var turn := int(STEP / pitch)
	var spot := Vector2(posmod(block.index.x, BLOCKS), posmod(block.index.y, BLOCKS)) * SIDE
	spot = (spot + Vector2(x, z)) / pitch
	var i := Vector2i(spot.floor())
	var f := spot - spot.floor()
	f = f * f * (Vector2.ONE * 3.0 - f * 2.0)
	var a := Vector2i(posmod(i.x, turn), posmod(i.y, turn))
	var b := Vector2i((a.x + 1) % turn, (a.y + 1) % turn)
	return lerpf(
		lerpf(_draw(a, salt), _draw(Vector2i(b.x, a.y), salt), f.x),
		lerpf(_draw(Vector2i(a.x, b.y), salt), _draw(b, salt), f.x),
		f.y
	)


## The cell (n % side, n / side) of a block, counted over the whole step.
static func _cell(block: Block, n: int, side: int) -> Vector2i:
	return (
		Vector2i(posmod(block.index.x, BLOCKS), posmod(block.index.y, BLOCKS)) * side
		+ Vector2i(n % side, n / side)
	)


func _add(block: Block, title: StringName, place: Transform3D, extra: Color) -> void:
	var b := place.basis
	var o := place.origin
	if not block.buffers.has(title):
		block.buffers[title] = PackedFloat32Array()
	block.buffers[title].append_array(
		PackedFloat32Array(
			[
				b.x.x,
				b.y.x,
				b.z.x,
				o.x,
				b.x.y,
				b.y.y,
				b.z.y,
				o.y,
				b.x.z,
				b.y.z,
				b.z.z,
				o.z,
				extra.r,
				extra.g,
				extra.b,
				extra.a
			]
		)
	)
	block.low = minf(block.low, o.y)
	block.high = maxf(block.high, o.y)


## Open ground through the low storey: winding lines, never closed by ferns or young trees.
func _path(block: Block, x: float, z: float) -> float:
	var line := absf(
		_noise(block, x, z, 24.0, 71) - 0.5 + (_noise(block, x, z, 6.0, 72) - 0.5) * 0.12
	)
	return smoothstep(PATH.x, PATH.y, line)


## Trunks, stumps and root plates: one at most per square of 12 m.
func _sow_timber(block: Block, s: Shelter) -> void:
	const CELL := 12.0
	const CELLS := 4
	var share := CELL * CELL / 1.0e4 * LOST
	for n in CELLS * CELLS:
		var cell := _cell(block, n, CELLS)
		var x := (n % CELLS + _draw(cell, 1)) * CELL
		var z := (n / CELLS + _draw(cell, 2)) * CELL
		var wood := _wood_at(s, x, z)
		var rates: Array = PER_HA[int(wood.y)]
		var trunks: float = rates[0]
		var stumps: float = rates[1]
		var plates: float = rates[2]
		var draw := _draw(cell, 3) / maxf(share * wood.x, 1e-6)
		if draw > trunks + stumps + plates or _barren(block, x, z) > BARREN:
			continue
		var row := _neighbour(s, x, z)
		if row < 0:
			continue
		var worn := _draw(cell, 4)
		var damp: float = (
			0.06 if int(wood.y) == DRY else lerpf(0.66, 1.05, _noise(block, x, z, 48.0, 5))
		)
		if int(wood.y) == DRY:
			worn = lerpf(0.75, 1.1, worn)
		var look := Color(_bark[row], damp, lerpf(0.05, 0.95, worn), _draw(cell, 6))
		if draw < stumps:
			var title := &"stump_a" if _draw(cell, 7) < 0.55 else &"stump_b"
			_add_stump(
				block, s, title, x, z, _draw(cell, 8), lerpf(0.8, 1.35, _draw(cell, 9)), look
			)
		elif draw < stumps + plates:
			look.b *= 0.4
			_add_lying(block, s, &"plate", cell, x, z, lerpf(0.85, 1.15, _draw(cell, 9)), look, 2)
		else:
			var pick := _draw(cell, 7)
			var title := &"trunk_a" if pick < 0.42 else (&"trunk_b" if pick < 0.7 else &"trunk_c")
			_add_lying(block, s, title, cell, x, z, lerpf(0.85, 1.25, _draw(cell, 9)), look, 0)


func _add_stump(
	block: Block,
	s: Shelter,
	title: StringName,
	x: float,
	z: float,
	turn: float,
	size: float,
	look: Color
) -> void:
	var slope := _slope(block, x, z)
	if slope.length() > STEEP or s.room(x, z) < 0.5 * size:
		return
	var room: Vector2 = sizes[title]
	var place := Transform3D(Basis(Vector3.UP, turn * TAU).scaled(Vector3.ONE * size), Vector3.ZERO)
	place.origin = Vector3(x, _height(block, x, z) - 0.03 - slope.length() * 0.18 * size, z)
	_add(block, title, place, look)
	_file(block, title, place)
	block.big.append(Vector3(x, z, room.y * size))
	_stand(s, Vector4(x, z, 0.4 * size, -1))
	block.counts[1] += 1


## Lays a trunk where the ground carries it: a few headings, down the slope first, and the one that
## leaves the least room under the wood. Nothing if none fits.
func _add_lying(
	block: Block,
	s: Shelter,
	title: StringName,
	cell: Vector2i,
	x: float,
	z: float,
	size: float,
	look: Color,
	count: int
) -> void:
	var room: Vector2 = sizes[title]
	var half := room.x * size
	var thick := room.y * size
	var slope := _slope(block, x, z)
	if slope.length() > STEEP:
		return
	var down := atan2(-slope.y, -slope.x)
	var free := smoothstep(0.25, 0.08, slope.length())
	var best := INF
	var chosen := Vector3.ZERO  # heading, middle height, rise per metre
	for turn in 5:
		var draw := _draw(cell, 20 + turn) - 0.5
		# Trees fall down a slope, or slide along it; on flat ground, anywhere.
		var heading := down + draw * lerpf(1.1, TAU, free)
		var way := Vector2(cos(heading), sin(heading))
		var heights := PackedFloat32Array()
		var clear := true
		for k in 9:
			var p := Vector2(x, z) + way * half * (k / 4.0 - 1.0)
			heights.append(_height(block, p.x, p.y))
			clear = clear and s.room(p.x, p.y) > thick + 0.12
		if not clear:
			continue
		var rise := (heights[8] - heights[0]) * 0.65 + (heights[6] - heights[2]) * 0.7
		rise /= half * 2.0
		var over := -INF
		var under := INF
		for k in 9:
			var gap := heights[k] - rise * half * (k / 4.0 - 1.0)
			over = maxf(over, gap)
			under = minf(under, gap)
		if over - under < best:
			best = over - under
			# As low as the hollows ask, as long as the humps do not swallow it.
			chosen = Vector3(heading, maxf(under + thick * 0.10, over - thick * 1.05), rise)
	if best > thick * 1.15:
		return
	var way := Vector3(cos(chosen.x), chosen.z, sin(chosen.x)).normalized()
	var side := way.cross(Vector3.UP).normalized()
	var place := Transform3D(
		Basis(way, side.cross(way), side).scaled(Vector3.ONE * size), Vector3(x, chosen.y, z)
	)
	_add(block, title, place, look)
	_file(block, title, place)
	block.counts[count] += 1
	var reach := int(half * 2.0)
	for k in reach + 1:
		var p := Vector2(x, z) + Vector2(way.x, way.z) * (k - reach * 0.5)
		block.big.append(Vector3(p.x, p.y, thick))
		_stand(s, Vector4(p.x, p.y, thick, -1))
	if count == 2:
		var p := Vector2(x, z) - Vector2(way.x, way.z) * half
		block.big.append(Vector3(p.x, p.y, thick * 4.0))
		_stand(s, Vector4(p.x, p.y, thick * 4.5, -1))


## Notes what a body meets of a shape laid at `place`: nothing where the ground swallows it.
func _file(block: Block, title: StringName, place: Transform3D) -> void:
	var size := place.basis.y.length()
	var way := Vector2(place.basis.x.x, place.basis.x.z)
	# Of the tilt: 1 on the flat.
	var lean := place.basis.y.y / size
	# Runs on workers: every term typed (docs/technique/gdscript-et-fils.md).
	var parts: Array = outlines.get(title, [])
	for part: Lump in parts:
		# At mid height: a tilted trunk is not above its foot.
		var middle := place * Vector3(part.at.x, part.top * 0.5, part.at.y)
		var lump := Lump.new()
		lump.at = Vector2(middle.x, middle.z)
		lump.half = Vector2(part.half.x * way.length(), part.half.y * size)
		lump.turn = way.angle() + part.turn
		lump.base = _height(block, middle.x, middle.z)
		lump.flat = part.flat
		if part.flat > 0.0:
			# Straight up from the axis to the bark of a tilted trunk.
			lump.top = middle.y + part.top * size * 0.5 / lean
			lump.rise = place.basis.x.y / way.length()
		else:
			lump.top = middle.y + part.top * size * 0.5 * lean
		if lump.top - lump.base > LOW:
			block.lumps.append(lump)


## Branches near the trees; under cold forests, dry twigs by patches.
func _sow_branches(block: Block, s: Shelter) -> void:
	const CELL := 3.0
	const CELLS := 16
	for n in CELLS * CELLS:
		var cell := _cell(block, n, CELLS)
		var x := (n % CELLS + _draw(cell, 31)) * CELL
		var z := (n / CELLS + _draw(cell, 32)) * CELL
		var wood := _wood_at(s, x, z)
		var family := int(wood.y)
		var draw := _draw(cell, 33)
		var rate: float = PER_HA[family][3]
		var chance := rate * CELL * CELL / 1.0e4 * LOST * wood.x
		var twigs := 0.0
		if family == COLD:
			twigs = 0.40 * wood.x * smoothstep(0.42, 0.62, _noise(block, x, z, 8.0, 34))
		if draw > chance + twigs or _barren(block, x, z) > BARREN or s.room(x, z) < 0.15:
			continue
		var slope := _slope(block, x, z)
		var row := _neighbour(s, x, z)
		if slope.length() > STEEP or row < 0:
			continue
		var up := Vector3(-slope.x, 1.0, -slope.y).normalized()
		var turn := _draw(cell, 35) * TAU
		var way := Vector3(cos(turn), 0.0, sin(turn))
		way = (way - up * way.dot(up)).normalized()
		var size := lerpf(0.75, 1.3, _draw(cell, 36))
		var basis := Basis(way, up, way.cross(up)).scaled(Vector3.ONE * size)
		var place := Transform3D(basis, Vector3(x, _height(block, x, z) - 0.008, z))
		var worn := lerpf(0.75, 1.1, _draw(cell, 37)) if family == DRY else _draw(cell, 37) * 0.8
		var moss := 0.45 if family == BROAD else 0.12
		var look := Color(_bark[row], moss * _draw(cell, 38), worn, _draw(cell, 39))
		if draw < chance:
			_add(
				block,
				[&"branch_a", &"branch_b", &"branch_c"][int(_draw(cell, 40) * 2.999)],
				place,
				look
			)
			block.counts[3] += 1
		else:
			_add(block, &"litter", place, look)


## Young trees where light comes in: gaps and edges, by patches, of the kind of the closest tree.
func _sow_young(block: Block, s: Shelter) -> void:
	const CELL := 1.5
	const CELLS := 32
	for n in CELLS * CELLS:
		var cell := _cell(block, n, CELLS)
		var draw := _draw(cell, 51)
		if draw > 0.30:
			continue
		var x := (n % CELLS + _draw(cell, 52)) * CELL
		var z := (n / CELLS + _draw(cell, 53)) * CELL
		var wood := _wood_at(s, x, z)
		var family := int(wood.y)
		var light := smoothstep(0.92, 0.45, s.read(s.cover, x, z))
		var patch := _noise(block, x, z, 12.0, 54) * 0.7 + _noise(block, x, z, 4.0, 55) * 0.3
		var edge: Vector2 = YOUNG_PATCH[family]
		var most: float = [0.20, 0.24, 0.09][family]
		var chance := most * wood.x * light
		chance *= smoothstep(edge.x, edge.y, patch) * _path(block, x, z)
		if draw > chance or _barren(block, x, z) > BARREN or s.room(x, z) < 0.5:
			continue
		var slope := _slope(block, x, z).length()
		var row := _neighbour(s, x, z)
		if slope > STEEP or row < 0 or _child[row] == "":
			continue
		var size := lerpf(0.82, 1.18, _draw(cell, 56))
		var tall := int(_draw(cell, 57) < smoothstep(0.1, 0.9, light) * 0.55)
		var place := Transform3D(
			Basis(Vector3.UP, _draw(cell, 58) * TAU).scaled(Vector3.ONE * size), Vector3.ZERO
		)
		place.origin = Vector3(x, _height(block, x, z) - 0.02 - 0.03 * slope, z)
		_add(
			block,
			StringName("%s_%d" % [_child[row], tall]),
			place,
			Color(lerpf(0.8, 1.0, light), 1, 1, 1)
		)
		_stand(s, Vector4(x, z, 0.3, -1))
		block.counts[5] += 1


## Ferns: wide crowns by patches under broad leaves, small colonies here and there under a cold
## forest.
func _sow_ferns(block: Block, s: Shelter) -> void:
	const CELL := 1.5
	const CELLS := 32
	for n in CELLS * CELLS:
		var cell := _cell(block, n, CELLS)
		var x := (n % CELLS + lerpf(0.1, 0.9, _draw(cell, 61))) * CELL
		var z := (n / CELLS + lerpf(0.1, 0.9, _draw(cell, 62))) * CELL
		var wood := _wood_at(s, x, z)
		var family := int(wood.y)
		if family == DRY or wood.x < 0.05:
			continue
		var patch := _noise(block, x, z, 12.0, 63) * 0.62 + _noise(block, x, z, 4.0, 64) * 0.38
		var edge: Vector2 = FERN_PATCH[family]
		var full := smoothstep(edge.x, edge.y, patch)
		var chance := 0.94 * full * wood.x * _path(block, x, z)
		if _draw(cell, 65) > chance or _barren(block, x, z) > BARREN or s.room(x, z) < 0.12:
			continue
		var slope := _slope(block, x, z)
		if slope.length() > STEEP:
			continue
		var cover := s.read(s.cover, x, z)
		# The heart of a patch is taller than its rim; half light makes them tall and pale.
		var size := lerpf(0.62, 1.05, full) * lerpf(1.22, 0.95, cover)
		var title := &"colony"
		if family == BROAD:
			title = _fern(block, cell, x, z, full, cover)
		size *= lerpf(0.62, 1.28, pow(_draw(cell, 66), 1.2))
		var up := Vector3(-slope.x, 2.5, -slope.y).normalized()
		var turn := Basis(Vector3.UP, _draw(cell, 70) * TAU)
		var basis := Basis(Quaternion(Vector3.UP, up)) * turn
		var place := Transform3D(
			basis.scaled(Vector3.ONE * size), Vector3(x, _height(block, x, z) - 0.03, z)
		)
		var tone := Color(lerpf(1.0, 0.84, cover), 1.0, lerpf(1.0, 0.7, cover), 1.0)
		_add(block, title, place, tone)
		block.counts[4 if family == BROAD else 6] += 1


## Age and kind of one fern: the young on the rim and in the light, the old in the heart and the
## shade; one kind leads in each patch, and its green deepens with the shade.
func _fern(
	block: Block, cell: Vector2i, x: float, z: float, full: float, cover: float
) -> StringName:
	var age := _draw(cell, 69)
	if age < lerpf(0.42, 0.16, full):
		return &"fern_young"
	if age > 1.0 - lerpf(0.06, 0.26, cover) * full:
		return &"fern_old"
	if _noise(block, x, z, 16.0, 67) + (_draw(cell, 68) - 0.5) * 0.25 < 0.42:
		return &"fern_c"
	var dark := _draw(cell, 67)
	if dark < smoothstep(0.35, 1.0, cover) * 0.6:
		return &"fern_deep"
	return &"fern_a" if dark < 0.7 else &"fern_b"
