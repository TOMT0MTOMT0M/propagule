extends Node
## Qui remplit les cascades du soleil ? Compte les triangles et les appels de la passe d'ombre sur
## la rive en « élevé », puis retire l'ombre d'une famille à la fois (herbe par famille de tuiles,
## arbres, sol, sous-bois, reliefs, restes, rivière, créature) et recompte. Outil de comptage :
## aucun temps mesuré (seule `dir-technique` mesure), aucune coupure n'est un réglage du jeu.
##
## `godot --path godot res://tools/shadow_count.tscn [-- --turn=degrés --shot=fichier.png]`

const SETTLE := 90

var _proof: Node
var _port: RID
var _cases: Array = []
var _case := -1
var _wait := 0
var _off: Array = []
var _base := Vector2i.ZERO
var _shot := ""


func _ready() -> void:
	var turn := 0.0
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--turn="):
			turn = deg_to_rad(float(argument.get_slice("=", 1)))
		elif argument.begins_with("--shot="):
			_shot = argument.get_slice("=", 1)
	get_window().size = Vector2i(1920, 1080)
	_proof = load("res://scenes/landscape_proof.tscn").instantiate()
	add_child(_proof)
	while _proof.get("_profile").is_empty():
		await get_tree().process_frame
	_proof.set_quality(2)
	_proof.walker.driven = false
	if turn != 0.0:
		_proof.walker.rotate_y(turn)
	_port = get_viewport().get_viewport_rid()
	var cover: Node = _proof.get("_cover")
	var taken := {}
	for bed: Dictionary in cover.get("_beds"):
		if bed.shade != 0:
			_cases.append(["herbe : " + bed.name, bed.nodes.duplicate()])
		for node: Node in bed.nodes:
			taken[node] = true
	for lod: Dictionary in cover.get("_lods"):
		for key: String in ["fine", "rough", "dark"]:
			for node: Node in lod[key]:
				taken[node] = true
	var trees: Array = []
	for lod: Dictionary in cover.get("_lods"):
		trees.append_array(lod.rough)
		trees.append_array(lod.dark)
	_cases.append(["arbres et arbustes", trees])
	_cases.append(["couvert : le reste", _casters(cover, taken)])
	for key: String in ["ground", "undergrowth", "_features", "_remains", "river", "walker"]:
		var holder: Variant = _proof.get(key)
		if holder is Node:
			_cases.append([key, _casters(holder, {})])
	_wait = SETTLE * 4


func _casters(root: Node, skip: Dictionary) -> Array:
	var found: Array = []
	var queue: Array[Node] = [root]
	while not queue.is_empty():
		var node: Node = queue.pop_back()
		queue.append_array(node.get_children())
		if node is GeometryInstance3D and not skip.has(node):
			if node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				found.append(node)
	return found


func _count() -> Vector2i:
	var kind := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW
	return Vector2i(
		RenderingServer.viewport_get_render_info(
			_port, kind, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME
		),
		RenderingServer.viewport_get_render_info(
			_port, kind, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
		)
	)


func _process(_delta: float) -> void:
	if _port == RID() or _wait < 0:
		return
	_wait -= 1
	if _wait > 0:
		return
	var seen := _count()
	if _case < 0:
		_base = seen
		print("SHADOW reference: %.3f M triangles, %d draws" % [seen.x / 1e6, seen.y])
		if not _shot.is_empty():
			get_viewport().get_texture().get_image().save_png(_shot)
	else:
		var gone := _base - seen
		print(
			(
				"SHADOW %s: -%.3f M triangles (%.0f %%), -%d draws, %d nodes"
				% [
					_cases[_case][0],
					gone.x / 1e6,
					100.0 * gone.x / maxf(_base.x, 1),
					gone.y,
					_off.size()
				]
			)
		)
		for pair: Array in _off:
			if is_instance_valid(pair[0]):
				pair[0].cast_shadow = pair[1]
	_off.clear()
	_case += 1
	if _case >= _cases.size():
		_wait = -1
		get_tree().quit()
		return
	for node: Variant in _cases[_case][1]:
		if is_instance_valid(node) and node is GeometryInstance3D:
			_off.append([node, node.cast_shadow])
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wait = SETTLE
