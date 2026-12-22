extends Node2D
## La cellule à l'écran : `cell.gdshader` pour le corps, `organelles.gdshader` pour les
## organites qu'il ne connaît pas. L'affichage rejoint la forme avec un léger ressort.

const CellForm := preload("res://kyste/cell_form.gd")
const CELL_SHADER := preload("res://shaders/cell.gdshader")
const ORGANELLE_SHADER := preload("res://kyste/organelles.gdshader")

const ANGLES := 256
const PIGMENT := Color(0.08, 0.40, 1.05)
## Genre -> forme de `cell.gdshader`.
const BODY_SHAPES := {&"beater": 0, &"retort": 1, &"garner": 2, &"ember": 3}
## Genre -> forme de `organelles.gdshader`.
const EXTRA_SHAPES := {&"taster": 0, &"fringe": 1, &"creel": 2}
const STIFFNESS := 340.0
const DAMPING := 23.0

## Ce qui est dessiné : la forme visée, à un ressort près.
var shown := CellForm.new()
var effort := 0.35

var _speeds := PackedFloat32Array()
var _clock := 0.0
var _beat := 0.0
var _body := MultiMeshInstance2D.new()
var _extras := MultiMeshInstance2D.new()
var _outline: ImageTexture
var _places: ImageTexture


func _init() -> void:
	_speeds.resize(CellForm.KNOTS)
	var blank := Image.create_empty(ANGLES, 1, false, Image.FORMAT_RF)
	_outline = ImageTexture.create_from_image(blank)
	blank = Image.create_empty(CellForm.MAX_ORGANELLES * 2 + 1, 1, false, Image.FORMAT_RGBAF)
	_places = ImageTexture.create_from_image(blank)
	_setup(_body, CELL_SHADER, 2.2, 1)
	_body.material.set_shader_parameter("outline_tex", _outline)
	_body.material.set_shader_parameter("organelle_tex", _places)
	_body.multimesh.set_instance_transform_2d(0, Transform2D.IDENTITY)
	_setup(_extras, ORGANELLE_SHADER, 1.7, CellForm.MAX_ORGANELLES)


func snap(form: CellForm) -> void:
	shown = form.copy()
	_speeds.fill(0.0)


## `radius_um` ne règle que la finesse du grain dessiné.
func advance(form: CellForm, delta: float, radius_um: float) -> void:
	_clock += delta
	_beat = fmod(_beat + delta * (1.5 + 15.0 * effort), TAU)
	var step := minf(delta, 0.025)
	for i in CellForm.KNOTS:
		_speeds[i] += ((form.rim[i] - shown.rim[i]) * STIFFNESS - _speeds[i] * DAMPING) * step
		shown.rim[i] += _speeds[i] * step
	_follow_organelles(form, 1.0 - exp(-20.0 * delta))
	_write_outline()
	_write_organelles()
	_body.multimesh.set_instance_color(0, Color(PIGMENT, radius_um))
	_body.multimesh.set_instance_custom_data(0, Color(0.0, effort, _beat, 0.0))
	for node in [_body, _extras]:
		node.material.set_shader_parameter("clock", _clock)


## Chaque organite dessiné rejoint le plus proche de même genre ; un nouveau bourgeonne.
func _follow_organelles(form: CellForm, follow: float) -> void:
	var before := shown.organelles.duplicate()
	var after: Array[Dictionary] = []
	for item in form.organelles:
		var at := form.position_of(item)
		var nearest := -1
		var gap := INF
		for i in before.size():
			var distance := shown.position_of(before[i]).distance_to(at)
			if before[i]["kind"] == item["kind"] and distance < gap:
				nearest = i
				gap = distance
		var next := item.duplicate()
		if nearest < 0:
			next["size"] = item["size"] * 0.25
		else:
			var old: Dictionary = before.pop_at(nearest)
			# Près du centre, la direction n'a plus de sens : on ne la lisse pas.
			if old["depth"] > 0.1 and item["depth"] > 0.1:
				next["bearing"] = lerp_angle(old["bearing"], item["bearing"], follow)
			next["depth"] = lerpf(old["depth"], item["depth"], follow)
			next["size"] = lerpf(old["size"], item["size"], follow)
			next["lean"] = lerp_angle(old["lean"], item["lean"], follow)
		after.append(next)
	shown.organelles = after


func _write_outline() -> void:
	var radii := PackedFloat32Array()
	radii.resize(ANGLES)
	for i in ANGLES:
		radii[i] = shown.radius_at(TAU * i / ANGLES)
	var bytes := radii.to_byte_array()
	_outline.update(Image.create_from_data(ANGLES, 1, false, Image.FORMAT_RF, bytes))


func _write_organelles() -> void:
	var wide := CellForm.MAX_ORGANELLES * 2 + 1
	var image := Image.create_empty(wide, 1, false, Image.FORMAT_RGBAF)
	var bodies := 0
	var extras := 0
	for i in shown.organelles.size():
		var item := shown.organelles[i]
		var kind: StringName = item["kind"]
		var at := shown.position_of(item)
		var angle := CellForm.angle_of(item)
		if BODY_SHAPES.has(kind):
			image.set_pixel(1 + bodies * 2, 0, Color(at.x, at.y, item["size"], angle))
			image.set_pixel(2 + bodies * 2, 0, Color(BODY_SHAPES[kind], i * 0.618, 0.0, 0.0))
			bodies += 1
			continue
		var place := Transform2D(angle, Vector2.ONE * float(item["size"]), 0.0, at)
		_extras.multimesh.set_instance_transform_2d(extras, place)
		var bed := _bed_under(at, angle, item)
		var data := Color(EXTRA_SHAPES[kind], i * 1.7, effort, bed.y)
		_extras.multimesh.set_instance_custom_data(extras, data)
		_extras.multimesh.set_instance_color(extras, Color(bed.x, 0.0, 0.0))
		extras += 1
	image.set_pixel(0, 0, Color(bodies, 0.0, 0.0, 0.0))
	_places.update(image)
	_extras.multimesh.visible_instance_count = extras


## Pente et courbure de la membrane sous un organite, dans son repère.
func _bed_under(at: Vector2, angle: float, item: Dictionary) -> Vector2:
	var size: float = item["size"]
	var step := size * 0.8 / shown.radius_at(item["bearing"])
	var sides: Array[Vector2] = []
	for way: float in [1.0, -1.0]:
		var bearing: float = item["bearing"] + step * way
		var rim := Vector2.from_angle(bearing) * shown.radius_at(bearing)
		sides.append((rim - at).rotated(-angle) / size)
	var left := sides[0]
	var right := sides[1]
	var bend := (left.x / left.y - right.x / right.y) / (left.y - right.y)
	return Vector2(left.x / left.y - bend * left.y, bend).clampf(-1.2, 1.2)


func _setup(node: MultiMeshInstance2D, shader: Shader, half: float, count: int) -> void:
	var made := ShaderMaterial.new()
	made.shader = shader
	node.material = made
	node.multimesh = quads(half, count)
	add_child(node)


static func quads(half: float, count: int) -> MultiMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector2Array(
		[Vector2(-half, -half), Vector2(half, -half), Vector2(half, half), Vector2(-half, half)]
	)
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_2D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = mesh
	multimesh.instance_count = count
	return multimesh
