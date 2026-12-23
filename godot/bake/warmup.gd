class_name ShaderWarmup
extends Node
## Chauffe des shaders : dessine pour de vrai, derrière un rideau posé ailleurs, un exemplaire
## de chaque couple maillage + matière, pour compiler les pipelines avant le jeu.
## Les exemplaires sont libérés après dessin. Les matières et maillages restent référencés tant
## que ce nœud vit : un shader libéré perd ses pipelines. Le garder pour la session.
## Les réglages de qualité (MSAA, ombres, effets) doivent être appliqués avant `run`.

signal progress(done: int, total: int)

## Part de la hauteur de l'écran occupée par un exemplaire.
const ITEM_SCREEN_FRACTION := 0.04
const COLUMNS := 8
const MAX_CULL_MARGIN := 16384.0
const CANVAS_SIZE := 4.0

## Nombre de couples chauffés par image.
var per_frame := 8

var _pending: Array[Dictionary] = []
var _kept: Array[Resource] = []
var _running := false


## `flags` : `shadows`, `skinned`, `multimesh` (avec `colors`, `custom_data`), `overlay`.
func add(mesh: Mesh, material: Material, flags := {}) -> void:
	if mesh == null:
		push_warning("ShaderWarmup.add: null mesh, pair ignored")
		return
	_pending.append(
		{"kind": &"mesh", "mesh": mesh, "material": material, "flags": flags.duplicate()}
	)


## Met en file tout ce que `root` et ses descendants sauront dessiner, caché ou hors champ
## compris : maillages, multi-maillages, particules, autres géométries et matières de toile à
## shader. Un couple par shader et format de maillage : les réglages d'une matière ne compilent
## rien. Les nœuds sont lus, jamais déplacés. Rend le nombre de couples ajoutés.
##
## Les pipelines dépendent de la vue (MSAA, fond transparent, environnement) : pour une
## `SubViewport`, mettre le nœud de chauffe dedans.
func add_tree(root: Node) -> int:
	if root == null:
		push_warning("ShaderWarmup.add_tree: null root ignored")
		return 0
	var before := _pending.size()
	var seen := {}
	for node: Node in [root] + root.find_children("*", "", true, false):
		if node == self or is_ancestor_of(node):
			continue
		if node is GeometryInstance3D:
			_add_geometry(node, seen)
		elif node is CanvasItem and node.material is ShaderMaterial:
			var key := [&"canvas", node.material.shader]
			if not seen.has(key):
				seen[key] = true
				add_canvas(node.material)
	return _pending.size() - before


func add_scene(scene: PackedScene) -> void:
	if scene == null:
		push_warning("ShaderWarmup.add_scene: null scene ignored")
		return
	_pending.append({"kind": &"scene", "scene": scene})


## Adopte le nœud : il est retiré de son parent et sera libéré par la chauffe.
func add_node(node: Node3D) -> void:
	if node == null:
		push_warning("ShaderWarmup.add_node: null node ignored")
		return
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	_pending.append({"kind": &"node", "node": node})


func add_canvas(material: Material) -> void:
	if material == null:
		push_warning("ShaderWarmup.add_canvas: null material ignored")
		return
	_pending.append({"kind": &"canvas", "material": material})


static func compilations() -> Dictionary:
	var keys := {
		"canvas": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS,
		"mesh": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
		"surface": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
		"draw": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
		"specialization": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION,
	}
	var result := {}
	for key: String in keys:
		result[key] = RenderingServer.get_rendering_info(keys[key])
	return result


## Coroutine : le nœud doit être dans l'arbre. Rend le nombre de couples chauffés.
func run(frames := 2) -> int:
	if _running or not is_inside_tree():
		push_warning("ShaderWarmup.run: already running or outside the tree")
		return 0
	# Sans affichage, `frame_post_draw` ne vient jamais : on n'attend pas.
	if DisplayServer.get_name() == "headless":
		push_warning("ShaderWarmup.run: headless display, nothing can be compiled")
		return 0
	_running = true
	var queue := _pending
	_pending = []
	var total := queue.size()
	var done := 0

	var stage := Node.new()
	stage.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(stage)
	var camera := _setup_camera(stage)
	_setup_light(stage, camera)
	var canvas := CanvasLayer.new()
	canvas.layer = -1
	stage.add_child(canvas)

	var batch_size := maxi(per_frame, 1)
	while done < total:
		var batch: Array[Node] = []
		var count := mini(batch_size, total - done)
		for i in count:
			var item: Dictionary = queue[done + i]
			# La caméra du jeu a pu être remplacée pendant une attente.
			if not is_instance_valid(camera) or not camera.is_inside_tree():
				camera = _setup_camera(stage)
			var spawned := _spawn(item, i, stage, canvas, camera)
			if spawned != null:
				batch.append(spawned)
		for _frame in maxi(frames, 1):
			await RenderingServer.frame_post_draw
		for node in batch:
			if is_instance_valid(node):
				node.queue_free()
		done += count
		progress.emit(done, total)

	stage.queue_free()
	_running = false
	return done


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		# Nœuds adoptés mais jamais dessinés : sans parent, ils fuiraient.
		for item in _pending:
			if item.kind == &"node" and is_instance_valid(item.node):
				item.node.free()


func _add_geometry(node: GeometryInstance3D, seen: Dictionary) -> void:
	var mesh: Mesh = null
	var material := node.material_override
	var flags := {"shadows": node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF}
	if node is MeshInstance3D:
		mesh = node.mesh
		if mesh == null:
			return
		flags["skinned"] = node.skin != null
	elif node is MultiMeshInstance3D:
		if node.multimesh == null or node.multimesh.mesh == null:
			return
		mesh = node.multimesh.mesh
		flags["multimesh"] = true
		flags["colors"] = node.multimesh.use_colors
		flags["custom_data"] = node.multimesh.use_custom_data
	else:
		# Particules, étiquettes, images en volume : une copie sans enfants, dessinée telle quelle.
		var key := [node.get_class(), _shader_of(material), _shader_of(node.material_overlay)]
		if node is GPUParticles3D:
			key.append(_shader_of(node.process_material))
			for i in node.draw_passes:
				var drawn: Mesh = node.get_draw_pass_mesh(i)
				key.append_array(_surfaces(drawn, null))
		if not seen.has(key):
			seen[key] = true
			var copy: Node3D = node.duplicate(0)
			for child in copy.get_children():
				child.free()
			add_node(copy)
		return
	# Sans matière commune à toutes les surfaces, l'exemplaire garde celles du maillage.
	if material == null and node is MeshInstance3D and mesh.get_surface_count() == 1:
		material = node.get_active_material(0)
	var key := [_shader_of(material), flags]
	key.append_array(_surfaces(mesh, material))
	if not seen.has(key):
		seen[key] = true
		add(mesh, material, flags)
	if node.material_overlay != null:
		var overlaid := flags.duplicate()
		overlaid["overlay"] = true
		var over := [_shader_of(node.material_overlay), overlaid]
		over.append_array(_surfaces(mesh, node.material_overlay))
		if not seen.has(over):
			seen[over] = true
			add(mesh, node.material_overlay, overlaid)


## Ce qui distingue les surfaces d'un maillage pour le moteur : leur format, et leur shader
## quand `material` ne les remplace pas.
func _surfaces(mesh: Mesh, material: Material) -> Array:
	var found := []
	if mesh == null:
		return found
	for i in mesh.get_surface_count():
		found.append((mesh as ArrayMesh).surface_get_format(i) if mesh is ArrayMesh else 0)
		if material == null:
			found.append(_shader_of(mesh.surface_get_material(i)))
	return found


## La matière elle-même, sauf pour une matière à shader : seul le shader compte.
func _shader_of(material: Material) -> Variant:
	if material is ShaderMaterial:
		return material.shader
	return material


func _setup_camera(stage: Node) -> Camera3D:
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		return camera
	camera = Camera3D.new()
	stage.add_child(camera)
	camera.make_current()
	return camera


## Sans soleil à ombres, les variantes de la passe d'ombre ne seraient pas compilées.
func _setup_light(stage: Node, camera: Camera3D) -> void:
	var world := camera.get_world_3d()
	for node in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
		var light := node as DirectionalLight3D
		if light.shadow_enabled and light.is_visible_in_tree() and light.get_world_3d() == world:
			return
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	stage.add_child(sun)


func _spawn(
	item: Dictionary, slot: int, stage: Node, canvas: CanvasLayer, camera: Camera3D
) -> Node:
	match item.kind:
		&"canvas":
			_kept.append(item.material)
			var rect := ColorRect.new()
			rect.material = item.material
			rect.size = Vector2(CANVAS_SIZE, CANVAS_SIZE)
			rect.position = Vector2(slot % COLUMNS, floorf(slot / float(COLUMNS))) * CANVAS_SIZE
			canvas.add_child(rect)
			return rect
		&"mesh":
			_kept.append(item.mesh)
			if item.material != null:
				_kept.append(item.material)
			var exemplar := _build_exemplar(item.mesh, item.material, item.flags)
			stage.add_child(exemplar)
			_place(exemplar, slot, camera)
			return exemplar
		&"scene":
			_kept.append(item.scene)
			var instance: Node = item.scene.instantiate()
			stage.add_child(instance)
			_wake(instance)
			if instance is Node3D:
				_place(instance, slot, camera)
			return instance
		&"node":
			var node: Node3D = item.node
			if not is_instance_valid(node):
				return null
			_keep_materials(node)
			stage.add_child(node)
			_wake(node)
			_place(node, slot, camera)
			return node
	return null


func _build_exemplar(mesh: Mesh, material: Material, flags: Dictionary) -> Node3D:
	var overlay: bool = flags.get("overlay", false)
	var shadows := (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if flags.get("shadows", false)
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	var instance: GeometryInstance3D
	var root: Node3D
	if flags.get("multimesh", false):
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = flags.get("colors", false)
		multi.use_custom_data = flags.get("custom_data", false)
		multi.mesh = mesh
		multi.instance_count = 1
		multi.set_instance_transform(0, Transform3D.IDENTITY)
		if multi.use_colors:
			multi.set_instance_color(0, Color.WHITE)
		var multi_instance := MultiMeshInstance3D.new()
		multi_instance.multimesh = multi
		if not overlay:
			multi_instance.material_override = material
		instance = multi_instance
		root = multi_instance
	else:
		var mesh_instance := MeshInstance3D.new()
		instance = mesh_instance
		root = mesh_instance
		var drawn := mesh
		if flags.get("skinned", false):
			drawn = _with_weights(mesh)
			var skeleton := Skeleton3D.new()
			for bone in _bone_count(drawn):
				skeleton.add_bone("bone_%d" % bone)
			skeleton.add_child(mesh_instance)
			mesh_instance.skeleton = NodePath("..")
			mesh_instance.skin = skeleton.create_skin_from_rest_transforms()
			root = skeleton
		mesh_instance.mesh = drawn
		if not overlay and material != null:
			for surface in drawn.get_surface_count():
				mesh_instance.set_surface_override_material(surface, material)
	if overlay:
		instance.material_overlay = material
	instance.cast_shadow = shadows
	_never_cull(instance)
	return root


## Ajoute des poids factices à un maillage qui n'en a pas (même format pour le reste).
func _with_weights(mesh: Mesh) -> Mesh:
	var weighted := ArrayMesh.new()
	var changed := false
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var primitive := Mesh.PRIMITIVE_TRIANGLES
		var format := 0
		if mesh is ArrayMesh:
			primitive = mesh.surface_get_primitive_type(surface)
			format = mesh.surface_get_format(surface)
		if arrays[Mesh.ARRAY_BONES] == null:
			var vertex_count: int = arrays[Mesh.ARRAY_VERTEX].size()
			var bones := PackedInt32Array()
			bones.resize(vertex_count * 4)
			var weights := PackedFloat32Array()
			weights.resize(vertex_count * 4)
			for vertex in vertex_count:
				weights[vertex * 4] = 1.0
			arrays[Mesh.ARRAY_BONES] = bones
			arrays[Mesh.ARRAY_WEIGHTS] = weights
			changed = true
		var custom_mask := 0
		for shift: int in [
			Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT,
			Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT,
			Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT,
			Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT,
		]:
			custom_mask |= Mesh.ARRAY_FORMAT_CUSTOM_MASK << shift
		var kept_flags := custom_mask | Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		weighted.add_surface_from_arrays(primitive, arrays, [], {}, format & kept_flags)
		weighted.surface_set_material(surface, mesh.surface_get_material(surface))
	return weighted if changed else mesh


func _bone_count(mesh: Mesh) -> int:
	var highest := 0
	for surface in mesh.get_surface_count():
		var bones: Variant = mesh.surface_get_arrays(surface)[Mesh.ARRAY_BONES]
		if bones != null:
			for bone: int in bones:
				highest = maxi(highest, bone)
	return highest + 1


## Un nœud caché ne compile rien : tout montrer, faire émettre les particules.
func _wake(node: Node) -> void:
	for child: Node in [node] + node.find_children("*", "", true, false):
		if child is Node3D or child is CanvasItem or child is CanvasLayer:
			child.visible = true
		if child is GPUParticles3D or child is CPUParticles3D:
			child.emitting = true
		if child is GeometryInstance3D:
			_never_cull(child)


func _never_cull(instance: GeometryInstance3D) -> void:
	instance.extra_cull_margin = MAX_CULL_MARGIN
	instance.ignore_occlusion_culling = true
	instance.visibility_range_begin = 0.0
	instance.visibility_range_end = 0.0


func _keep_materials(node: Node) -> void:
	for child: Node in [node] + node.find_children("*", "", true, false):
		if child is GeometryInstance3D:
			_keep(child.material_override)
			_keep(child.material_overlay)
		if child is MeshInstance3D:
			_keep(child.mesh)
			for surface in child.get_surface_override_material_count():
				_keep(child.get_surface_override_material(surface))
		if child is MultiMeshInstance3D:
			_keep(child.multimesh)
		if child is GPUParticles3D:
			_keep(child.process_material)
			for draw_pass in child.draw_passes:
				_keep(child.get_draw_pass_mesh(draw_pass))


func _keep(resource: Resource) -> void:
	if resource != null:
		_kept.append(resource)


## Range l'exemplaire, minuscule, dans le champ de la caméra.
func _place(node: Node3D, slot: int, camera: Camera3D) -> void:
	var screen := camera.get_viewport().get_visible_rect().size
	var step := screen.y * ITEM_SCREEN_FRACTION * 1.5
	var column := slot % COLUMNS
	var row := floori(slot / float(COLUMNS))
	var point := screen * 0.5 + Vector2(column - (COLUMNS - 1) * 0.5, row) * step
	point = point.clamp(Vector2.ZERO, screen)
	var depth := clampf(camera.near * 4.0, minf(1.0, camera.far * 0.5), camera.far * 0.5)
	var centre := camera.project_position(point, depth)
	var above := camera.project_position(
		point - Vector2(0.0, screen.y * ITEM_SCREEN_FRACTION), depth
	)
	var size := centre.distance_to(above)

	node.global_transform = Transform3D.IDENTITY
	var bounds := _bounds(node)
	var factor := 1.0
	if bounds.get_longest_axis_size() > 0.0:
		factor = size / bounds.get_longest_axis_size()
	var basis := Basis.from_scale(Vector3.ONE * factor)
	node.global_transform = Transform3D(basis, centre - basis * bounds.get_center())


func _bounds(node: Node3D) -> AABB:
	var merged := AABB()
	var found := false
	for child: Node in [node] + node.find_children("*", "VisualInstance3D", true, false):
		if child is VisualInstance3D and not child is Light3D:
			var box: AABB = child.global_transform * child.get_aabb()
			merged = merged.merge(box) if found else box
			found = true
	return merged
