extends Node3D
## Rivière vivante : radiers et blocs dans le lit, carte d'écoulement (vitesse, écume, profondeur) calculée
## une fois au chargement, lue par le shader d'eau et par `flow_at`. Rendu et lecture seulement : la règle
## « le courant emporte » sera écrite en Rust (la table d'écoulement devra alors venir du serveur).

const Ground := preload("ground.gd")

const HALF_LENGTH := 192.0
const ROWS := 768  # le long du lit, 50 cm
const COLUMNS := 32  # en travers
const SPREAD := 1.5  # la carte couvre ± SPREAD fois la demi-largeur

var texture: ImageTexture
## Montée de l'eau (crue), en mètres ; la météo ou le serveur la fixe.
var rise := 0.0
## x, z, rayon des blocs qui brisent le courant.
var obstacles: Array[Vector3] = []

var _data := PackedFloat32Array()
var _blocks: Array[MeshInstance3D] = []
## Blocs dont le sommet reste sous l'eau.
var _drowned: Array[MeshInstance3D] = []
var _ground: Node3D


func _ready() -> void:
	add_to_group("river_flow")


func build(ground: Node3D, rocks: Array, stone: Material) -> void:
	_ground = ground
	_place(rocks, stone)
	_data.resize(ROWS * COLUMNS * 4)
	for j in ROWS:
		var z := -HALF_LENGTH + (j + 0.5) * HALF_LENGTH * 2.0 / ROWS
		var mid := Ground.river_x(z)
		var half := Ground.river_half(z) * SPREAD
		var level := Ground.water_y(z)
		var depths := PackedFloat32Array()
		var area := 0.0
		var deepest := 0.05
		for i in COLUMNS:
			var x := mid + ((i + 0.5) / COLUMNS * 2.0 - 1.0) * half
			var depth := maxf(level - ground.height(x, z), 0.0)
			depths.append(depth)
			area += depth * half * 2.0 / COLUMNS
			deepest = maxf(deepest, depth)
		var discharge: float = Ground.Place.get_value("discharge")
		var mean := clampf(discharge / maxf(area, 0.2), 0.12 * minf(discharge, 1.0), 1.9)
		var slope := Ground.river_x(z + 0.5) - Ground.river_x(z - 0.5)
		var along := Vector2(-slope, -1.0).normalized()
		# Un rocher trop loin en z l'est aussi à vol d'oiseau : la ligne n'en garde que les proches.
		var close: Array[Vector3] = []
		for rock in obstacles:
			if absf(z - rock.y) <= rock.z * 9.0:
				close.append(rock)
		for i in COLUMNS:
			var x := mid + ((i + 0.5) / COLUMNS * 2.0 - 1.0) * half
			var depth := depths[i]
			var speed := mean * (0.35 + 0.95 * sqrt(depth / deepest)) * smoothstep(0.0, 0.05, depth)
			var flow := along * speed
			var foam := smoothstep(1.0, 2.1, speed) * 0.45
			for rock in close:
				var away := Vector2(x - rock.x, z - rock.y)
				var far := away.length()
				var size: float = rock.z
				if far > size * 9.0:
					continue
				var out := away / maxf(far, 0.01)
				# Contournement d'un cylindre, puis eau morte et sillage blanc derrière.
				var bend := pow(size / maxf(far, size), 2.0)
				flow -= (2.0 * out * flow.dot(out) - flow) * bend
				var behind := away.dot(along)
				var aside := absf(away.dot(Vector2(-along.y, along.x)))
				var wake := (
					exp(-pow(aside / (size * 0.9 + maxf(behind, 0.0) * 0.18), 2.0))
					* smoothstep(0.0, size, behind)
					* exp(-behind / (size * 5.0))
				)
				var bow := (
					exp(-pow((far - size * 1.1) / (size * 0.35), 2.0))
					* smoothstep(0.2, -0.8, out.dot(along))
				)
				flow = (flow * (1.0 - 0.75 * wake)).limit_length(2.4)
				foam = maxf(
					foam, clampf((bow + wake * 0.85) * smoothstep(0.1, 0.6, speed), 0.0, 1.0)
				)
			var at := (j * COLUMNS + i) * 4
			_data[at] = flow.x
			_data[at + 1] = flow.y
			_data[at + 2] = foam
			_data[at + 3] = depth
	var fastest := 0.0
	var frothy := 0
	for cell in ROWS * COLUMNS:
		fastest = maxf(fastest, Vector2(_data[cell * 4], _data[cell * 4 + 1]).length())
		frothy += int(_data[cell * 4 + 2] > 0.3)
	print(
		(
			"LANDSCAPE: river %d obstacles, max %.2f m/s, %d foam cells"
			% [obstacles.size(), fastest, frothy]
		)
	)
	texture = ImageTexture.create_from_image(
		Image.create_from_data(COLUMNS, ROWS, false, Image.FORMAT_RGBAF, _data.to_byte_array())
	)


## Vitesse de l'eau (m/s, monde) au point donné ; nulle hors de l'eau.
func flow_at(at: Vector3) -> Vector3:
	if _data.is_empty() or absf(at.z) >= HALF_LENGTH - 0.5:
		return Vector3.ZERO
	var u := (at.x - Ground.river_x(at.z)) / (Ground.river_half(at.z) * SPREAD) * 0.5 + 0.5
	if u <= 0.0 or u >= 1.0 or at.y > Ground.water_y(at.z) + rise + 0.05:
		return Vector3.ZERO
	var fx := clampf(u * COLUMNS - 0.5, 0.0, COLUMNS - 1.001)
	var fz := clampf((at.z + HALF_LENGTH) / (HALF_LENGTH * 2.0) * ROWS - 0.5, 0.0, ROWS - 1.001)
	var i := int(fx)
	var j := int(fz)
	var out := Vector2.ZERO
	var depth := 0.0
	for k in 4:
		var ox := k & 1
		var oz := k >> 1
		var w := (fx - i if ox == 1 else 1.0 - fx + i) * (fz - j if oz == 1 else 1.0 - fz + j)
		var cell := ((j + oz) * COLUMNS + i + ox) * 4
		out += Vector2(_data[cell], _data[cell + 1]) * w
		depth += _data[cell + 3] * w
	if depth + rise <= 0.0:
		return Vector3.ZERO
	return Vector3(out.x, 0.0, out.y) * (1.0 + rise * 1.4)


## Blocs sur les radiers, puis quelques pierres isolées dans le lit.
func _place(rocks: Array, stone: Material) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4100
	var spots: Array[Vector3] = []
	for riffle: float in Ground.RIFFLES:
		for i in roundi(16.0 * float(Ground.Place.get_value("river_rocks"))):
			var z := riffle + rng.randf_range(-2.6, 2.6)
			var x := Ground.river_x(z) + rng.randf_range(-0.9, 0.9) * Ground.river_half(z)
			spots.append(Vector3(x, z, rng.randf_range(0.14, 0.46)))
	for i in roundi(130.0 * float(Ground.Place.get_value("river_rocks"))):
		var z := rng.randf_range(-70.0, 70.0)
		var x := Ground.river_x(z) + rng.randf_range(-0.95, 0.95) * Ground.river_half(z)
		spots.append(Vector3(x, z, rng.randf_range(0.08, 0.5)))
	for i in spots.size():
		var spot := spots[i]
		var floor_: float = _ground.height(spot.x, spot.y)
		if floor_ > Ground.water_y(spot.y) + 0.1:
			continue
		var node := MeshInstance3D.new()
		node.mesh = rocks[i % rocks.size()]
		node.material_override = stone
		var basis := Basis.from_euler(
			Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))
		)
		node.transform = Transform3D(
			basis.scaled(Vector3(1.0, rng.randf_range(0.6, 0.9), 1.0) * spot.z),
			Vector3(spot.x, floor_ + spot.z * 0.22, spot.y)
		)
		node.visibility_range_end = clampf(spot.z * 300.0, 30.0, 150.0)
		add_child(node)
		_blocks.append(node)
		if node.position.y + spot.z * 0.6 < Ground.water_y(spot.y) - 0.05:
			_drowned.append(node)
		# Seul ce qui affleure brise la surface.
		if node.position.y + spot.z * 0.6 > Ground.water_y(spot.y) - 0.05:
			obstacles.append(spot)


## Géométrie selon le profil : ombre des blocs noyés, finesse de tous les blocs.
func set_geometry(drowned_shadows: bool, detail: float) -> void:
	for node in _blocks:
		node.lod_bias = detail
	for node in _drowned:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if drowned_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
