extends Node2D
## Preuve de rendu : un milieu sans soleil, où toute la lumière vient du vivant.
## Technique et coût : `docs/perf/abyss-proof.md`. Faux monde : `abyss_world.gd`.
##
## Arguments après `--` : `--seed=N`, `--demo` (direction automatique), `--pace=0..1` (allure
## en démo), `--view=N` (hauteur vue, en micromètres), `--soft-flash` (éclairs réduits).

const AbyssWorld := preload("res://abyss/abyss_world.gd")
const GROUND_BAKE := preload("res://abyss/ground_bake.gdshader")
const GROUND := preload("res://abyss/ground.gdshader")
const CELLS := preload("res://abyss/cells.gdshader")
const MICROBES := preload("res://abyss/microbes.gdshader")
const MOTES := preload("res://abyss/motes.gdshader")
const FIELD_FADE := preload("res://abyss/field_fade.gdshader")
const FIELD_STAMP := preload("res://abyss/field_stamp.gdshader")
const FIELD_GLOW := preload("res://abyss/field_glow.gdshader")
const BLUR := preload("res://abyss/blur.gdshader")
const DEVELOP := preload("res://abyss/develop.gdshader")

const LIGHT_SIZE := Vector2i(480, 270)
const NEAR_SIZE := Vector2i(240, 135)
const WIDE_SIZE := Vector2i(120, 68)
const FIELD_SIZE := Vector2i(640, 360)
const BAKE_SIZE := Vector2i(2048, 2048)
## Mêmes valeurs que dans `abyss_common.gdshaderinc`.
const FIELD_SPAN := Vector2(240.0, 135.0)
const AGITATION_TAU := 1.1

const MICROBE_COUNT := 5200
const MOTE_COUNT := 1300
const CELL_EXTENT := 2.4
const STICK_DEADZONE := 0.18

var _world := AbyssWorld.new()
var _options := {}
var _clock := 0.0
var _camera := Vector2.ZERO
var _view_height := 90.0
var _alarms := 0
var _shared: Array[ShaderMaterial] = []

var _scene_view: SubViewport
var _light_view: SubViewport
var _field_view: SubViewport
var _cell_mesh: MultiMesh
var _stamp_mesh: MultiMesh
var _fade: ShaderMaterial
var _output := ColorRect.new()


func _ready() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=")
		_options[parts[0]] = parts[1] if parts.size() > 1 else ""
	_view_height = float(_options.get("view", "90"))
	_world.start(int(_options.get("seed", "7")))
	_build()
	_refresh(0.0)


func _process(delta: float) -> void:
	_clock += delta
	_world.wish = _wanted_direction()
	_world.tick(delta)
	if _world.alarm_count != _alarms:
		_alarms = _world.alarm_count
		print("ABYSS_PROOF: alarm at %.2f s" % _clock)
	_refresh(delta)


func _wanted_direction() -> Vector2:
	if _options.has("demo"):
		var pace := float(_options.get("pace", "0.3"))
		return Vector2.from_angle(-0.15 + 0.95 * sin(_clock * 0.9 - 0.6)) * pace
	var wish := Vector2.ZERO
	# Touches physiques : W A S D sur la carte, donc Z Q S D sur un clavier français.
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		wish.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		wish.x += 1.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		wish.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		wish.y += 1.0
	for pad in Input.get_connected_joypads():
		var x := Input.get_joy_axis(pad, JOY_AXIS_LEFT_X)
		var stick := Vector2(x, Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y))
		if stick.length() > STICK_DEADZONE:
			wish += stick
	return wish.limit_length(1.0)


func _build() -> void:
	_field_view = _viewport(FIELD_SIZE)
	# Effacé une fois, puis jamais : la cible garde la mémoire des images précédentes.
	_field_view.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	_light_view = _viewport(LIGHT_SIZE)
	var near := _blur_pair(_light_view.get_texture(), NEAR_SIZE)
	var wide := _blur_pair(near, WIDE_SIZE)
	_scene_view = _viewport(Vector2i(1920, 1080))
	var field := _field_view.get_texture()

	_fade = _material(FIELD_FADE)
	_field_view.add_child(_sheet(_fade, FIELD_SPAN))
	_stamp_mesh = _multimesh(1.0)
	_field_view.add_child(_instances(_stamp_mesh, _material(FIELD_STAMP)))

	var glow := _shared_material(FIELD_GLOW, {"field_tex": field})
	_light_view.add_child(_backdrop(glow, LIGHT_SIZE))
	var ground := _shared_material(GROUND, {"near_tex": near, "wide_tex": wide})
	_scene_view.add_child(_backdrop(ground, _scene_view.size))
	_bake_ground(ground)

	# Les mêmes maillages passent deux fois : image nette, puis émission seule en petit.
	var microbes := _seeded(MICROBE_COUNT, 31)
	var motes := _seeded(MOTE_COUNT, 47)
	_cell_mesh = _multimesh(CELL_EXTENT)
	var lit := {"near_tex": near, "wide_tex": wide}
	var stirred := {"near_tex": near, "field_tex": field}
	_scene_view.add_child(_instances(_cell_mesh, _shared_material(CELLS, lit)))
	_scene_view.add_child(_instances(microbes, _shared_material(MICROBES, stirred)))
	_scene_view.add_child(_instances(motes, _shared_material(MOTES, lit)))
	lit["light_pass"] = true
	stirred["light_pass"] = true
	_light_view.add_child(_instances(_cell_mesh, _shared_material(CELLS, lit)))
	_light_view.add_child(_instances(microbes, _shared_material(MICROBES, stirred)))

	var screen := {"scene_tex": _scene_view.get_texture(), "near_tex": near, "wide_tex": wide}
	_output.material = _shared_material(DEVELOP, screen)
	add_child(_output)


func _refresh(delta: float) -> void:
	var screen := get_viewport_rect().size
	_output.size = screen
	if _scene_view.size != Vector2i(screen):
		_scene_view.size = Vector2i(screen)
	var view := Vector2(_view_height * screen.x / screen.y, _view_height)
	_camera = _world.player["pos"]
	for target: SubViewport in [_scene_view, _light_view]:
		var zoom := Vector2(target.size) / view
		target.canvas_transform = Transform2D(0.0, zoom, 0.0, (view * 0.5 - _camera) * zoom)
	_field_view.canvas_transform = Transform2D(
		0.0, Vector2(FIELD_SIZE) / FIELD_SPAN, 0.0, Vector2.ZERO
	)
	for shared in _shared:
		shared.set_shader_parameter("clock", _clock)
		shared.set_shader_parameter("camera_um", _camera)
		shared.set_shader_parameter("view_um", view)
	_fade.set_shader_parameter("forget", 1.0 - exp(-delta / AGITATION_TAU))
	_draw_cells()
	_stamp_wakes(delta)


func _draw_cells() -> void:
	var order := _world.cells.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["radius"] > b["radius"])
	_reserve(_cell_mesh, order.size())
	var flash_scale := 0.3 if _options.has("soft-flash") else 1.0
	for i in order.size():
		var cell: Dictionary = order[i]
		var size: Vector2 = Vector2.ONE * cell["radius"]
		_cell_mesh.set_instance_transform_2d(
			i, Transform2D(cell["heading"], size, 0.0, cell["pos"])
		)
		var data := Color(
			cell["species"] + cell["seed"],
			cell["beat"],
			cell["effort"],
			cell["flash"] * flash_scale
		)
		_cell_mesh.set_instance_custom_data(i, data)


## Chaque nageuse marque l'eau derrière elle. Quatre copies : le champ se referme sur lui-même.
func _stamp_wakes(delta: float) -> void:
	_reserve(_stamp_mesh, _world.cells.size() * 4)
	var slot := 0
	for cell: Dictionary in _world.cells:
		var back: Vector2 = Vector2.from_angle(cell["heading"]) * cell["radius"]
		var at: Vector2 = (cell["pos"] - back * 0.75).posmodv(FIELD_SPAN)
		var speed: float = cell["velocity"].length()
		var shear := smoothstep(7.0, 24.0, speed)
		var strength := 1.0 - exp(-delta * 26.0 * shear)
		var size: Vector2 = Vector2(1.25, 1.45) * cell["radius"]
		for copy in 4:
			var shift := Vector2(copy % 2, copy >> 1) * FIELD_SPAN
			shift.x *= -1.0 if at.x > FIELD_SPAN.x * 0.5 else 1.0
			shift.y *= -1.0 if at.y > FIELD_SPAN.y * 0.5 else 1.0
			var place := Transform2D(cell["heading"], size, 0.0, at + shift)
			_stamp_mesh.set_instance_transform_2d(slot, place)
			_stamp_mesh.set_instance_custom_data(slot, Color(strength, 0.0, 0.0, 0.0))
			slot += 1


## Le fond est cuit une fois, puis relu comme une simple texture avec ses réductions.
func _bake_ground(target: ShaderMaterial) -> void:
	var oven := _viewport(BAKE_SIZE)
	oven.render_target_update_mode = SubViewport.UPDATE_ONCE
	oven.add_child(_sheet(_material(GROUND_BAKE), BAKE_SIZE))
	await RenderingServer.frame_post_draw
	var image := oven.get_texture().get_image()
	image.generate_mipmaps()
	target.set_shader_parameter("ground_tex", ImageTexture.create_from_image(image))
	oven.queue_free()


func _blur_pair(source: Texture2D, size: Vector2i) -> Texture2D:
	for direction: Vector2 in [Vector2(1.0, 0.0), Vector2(0.0, 1.0)]:
		var pass_view := _viewport(size)
		var made := _material(BLUR)
		made.set_shader_parameter("source_tex", source)
		made.set_shader_parameter("step_uv", direction / Vector2(size))
		pass_view.add_child(_sheet(made, size))
		source = pass_view.get_texture()
	return source


func _viewport(size: Vector2i) -> SubViewport:
	var made := SubViewport.new()
	made.size = size
	made.disable_3d = true
	made.use_hdr_2d = true
	made.transparent_bg = true
	made.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(made)
	return made


func _sheet(shader_material: ShaderMaterial, size: Vector2) -> ColorRect:
	var sheet := ColorRect.new()
	sheet.size = size
	sheet.material = shader_material
	return sheet


## Plein cadre, hors de la caméra : une couche à part ignore la transformation du monde.
func _backdrop(shader_material: ShaderMaterial, size: Vector2) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = -1
	var sheet := _sheet(shader_material, size)
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(sheet)
	return layer


func _instances(mesh: MultiMesh, shader_material: ShaderMaterial) -> MultiMeshInstance2D:
	var node := MultiMeshInstance2D.new()
	node.multimesh = mesh
	node.material = shader_material
	# Les positions se calculent dans le shader : sans ce cadre, Godot écarterait la couche.
	var everywhere := Rect2(-1e6, -1e6, 2e6, 2e6)
	RenderingServer.canvas_item_set_custom_rect(node.get_canvas_item(), true, everywhere)
	return node


func _seeded(count: int, run_seed: int) -> MultiMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed
	var made := _multimesh(1.0)
	made.instance_count = count
	for i in count:
		made.set_instance_transform_2d(i, Transform2D.IDENTITY)
		var luck := Color(rng.randf(), rng.randf(), rng.randf(), rng.randf())
		made.set_instance_custom_data(i, luck)
	return made


func _reserve(mesh: MultiMesh, count: int) -> void:
	if mesh.instance_count < count:
		mesh.instance_count = count
	mesh.visible_instance_count = count


func _multimesh(half: float) -> MultiMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector2Array(
		[Vector2(-half, -half), Vector2(half, -half), Vector2(half, half), Vector2(-half, half)]
	)
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var quad := ArrayMesh.new()
	quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var made := MultiMesh.new()
	made.transform_format = MultiMesh.TRANSFORM_2D
	made.use_custom_data = true
	made.mesh = quad
	return made


func _material(shader: Shader) -> ShaderMaterial:
	var made := ShaderMaterial.new()
	made.shader = shader
	return made


func _shared_material(shader: Shader, parameters: Dictionary) -> ShaderMaterial:
	var made := _material(shader)
	for key: String in parameters:
		made.set_shader_parameter(key, parameters[key])
	_shared.append(made)
	return made
