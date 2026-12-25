extends Node3D
## Des grilles carrées emboîtées autour du point visé, dont le pas double à chaque niveau (0,375 m à
## 384 m). Le shader pose chaque sommet ; ici, on ne fait que placer et choisir les grilles.

const HALF := 128
const HOLE := 62
const LEVELS := 11
## Un pas de grille pour 512 mètres d'altitude par mètre : un triangle fait 2 à 5 pixels.
const FINENESS := 512.0

var _full := _grid(0)
var _ring := _grid(HOLE)
var _nodes: Array[MeshInstance3D] = []


func build(material: Material) -> void:
	for level in LEVELS:
		var node := MeshInstance3D.new()
		node.mesh = _ring
		node.material_override = material
		node.custom_aabb = AABB(Vector3.ONE * -2e5, Vector3.ONE * 4e5)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_nodes.append(node)


## `x`, `y` : point visé (m) ; `high` : altitude au-dessus du sol.
func follow(x: float, y: float, high: float) -> void:
	var fine := clampf(log(maxf(high, 1.0) / FINENESS / 0.375) / log(2.0), 0.0, LEVELS - 1.0)
	var first := mini(int(fine), LEVELS - 1)
	for level in LEVELS:
		var node := _nodes[level]
		node.visible = level >= first
		if not node.visible:
			continue
		node.mesh = _full if level == first else _ring
		var pitch := 0.375 * (1 << level)
		# Calé sur deux mailles du monde : les sommets ne glissent jamais sur le sol.
		var from := Vector2(
			roundf(x / pitch / 2.0) * pitch * 2.0 - x, roundf(y / pitch / 2.0) * pitch * 2.0 - y
		)
		node.set_instance_shader_parameter("ring", Vector4(pitch, from.x, from.y, HALF))
		var melt := fine - first if level == first and level < LEVELS - 1 else 0.0
		node.set_instance_shader_parameter("melt", melt)


static func _grid(hole: int) -> ArrayMesh:
	var side := HALF * 2 + 1
	var points := PackedVector3Array()
	points.resize(side * side)
	for j in side:
		for i in side:
			points[j * side + i] = Vector3(i - HALF, 0.0, j - HALF)
	var order := PackedInt32Array()
	for j in side - 1:
		for i in side - 1:
			if hole > 0 and mini(i, j) >= HALF - hole and maxi(i, j) < HALF + hole:
				continue
			var a := j * side + i
			# La diagonale alterne : le repli d'une maille sur deux ne retourne aucun triangle.
			if (i + j) & 1 == 0:
				order.append_array([a, a + 1, a + side + 1, a, a + side + 1, a + side])
			else:
				order.append_array([a, a + 1, a + side, a + 1, a + side + 1, a + side])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
