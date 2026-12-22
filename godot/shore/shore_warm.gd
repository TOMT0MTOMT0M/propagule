extends RefCounted
## Chauffe des shaders de la rive, dernière étape du chargement : ce qui est caché ou hors champ
## au lever du rideau (chasseurs, éclaboussures, voiles) serait sinon compilé en plein jeu.


static func collect(root: Node, warmup: ShaderWarmup) -> int:
	var seen := {}
	for node: Node in root.find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh = null
		var flags := {}
		var material: Material = node.material_override
		if node is MeshInstance3D:
			mesh = node.mesh
			if mesh == null:
				continue
			if material == null and mesh.get_surface_count() > 0:
				material = node.get_active_material(0)
			flags["skinned"] = node.skin != null
		elif node is MultiMeshInstance3D and node.multimesh != null:
			mesh = node.multimesh.mesh
			if mesh == null:
				continue
			if material == null and mesh.get_surface_count() > 0:
				material = mesh.surface_get_material(0)
			flags["multimesh"] = true
			flags["colors"] = node.multimesh.use_colors
			flags["custom_data"] = node.multimesh.use_custom_data
		else:
			continue
		flags["shadows"] = node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Une paire par shader et par format suffit : les réglages d'une matière ne compilent rien.
		var shader: Variant = material
		if material is ShaderMaterial:
			shader = material.shader
		var key := [shader, flags, mesh.get_surface_count()]
		if seen.has(key):
			continue
		seen[key] = true
		warmup.add(mesh, material, flags)
	return seen.size()
