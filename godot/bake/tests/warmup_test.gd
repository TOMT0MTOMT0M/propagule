extends Node
## Test fenêtré de ShaderWarmup (`--headless` ne dessine rien).

const SPATIAL_SHADER := """
shader_type spatial;
uniform vec3 tint : source_color = vec3(0.2, 0.7, 0.4);
void fragment() {
	ALBEDO = tint * (0.5 + 0.5 * fract(UV.x * 7.0));
	ROUGHNESS = 0.4;
}
"""


class ErrorCounter:
	extends Logger
	var count := 0

	func _log_error(
		_function: String,
		_file: String,
		_line: int,
		_code: String,
		_rationale: String,
		_editor_notify: bool,
		error_type: int,
		_backtraces: Array[ScriptBacktrace]
	) -> void:
		if error_type != Logger.ERROR_TYPE_WARNING:
			count += 1


var _errors := ErrorCounter.new()


func _ready() -> void:
	OS.add_logger(_errors)
	# Garde-fou : la fenêtre ne doit jamais rester ouverte.
	get_tree().create_timer(30.0).timeout.connect(
		func() -> void:
			print("WARMUP: FAIL (timeout)")
			get_tree().quit(1)
	)

	var shader := Shader.new()
	shader.code = SPATIAL_SHADER
	var custom := ShaderMaterial.new()
	custom.shader = shader
	var standard := StandardMaterial3D.new()
	standard.albedo_color = Color(0.8, 0.3, 0.2)
	standard.clearcoat_enabled = true

	var particles := GPUParticles3D.new()
	var process := ParticleProcessMaterial.new()
	process.gravity = Vector3(0.0, -1.0, 0.0)
	particles.process_material = process
	particles.draw_pass_1 = QuadMesh.new()
	particles.amount = 16

	var canvas_shader := Shader.new()
	canvas_shader.code = "shader_type canvas_item;\nvoid fragment() { COLOR = vec4(UV, 0.0, 1.0); }"
	var canvas_material := ShaderMaterial.new()
	canvas_material.shader = canvas_shader

	var warmup := ShaderWarmup.new()
	warmup.per_frame = 3
	add_child(warmup)
	var box := BoxMesh.new()
	var sphere := SphereMesh.new()
	warmup.add(box, custom, {"shadows": true})
	warmup.add(sphere, standard)
	warmup.add_node(particles)
	warmup.add(box, custom, {"multimesh": true, "shadows": true})
	warmup.add(sphere, standard, {"skinned": true, "shadows": true})
	warmup.add(box, standard, {"overlay": true})
	warmup.add_canvas(canvas_material)
	var expected := 7
	# `add_tree` : un doublon ne compte qu'une fois, le caché et la toile comptent.
	var scenery := Node.new()
	add_child(scenery)
	var cylinder := CylinderMesh.new()
	for i in 2:
		var twin := MeshInstance3D.new()
		twin.mesh = cylinder
		twin.material_override = standard
		twin.visible = false
		scenery.add_child(twin)
	var sparks := GPUParticles3D.new()
	sparks.process_material = process
	sparks.draw_pass_1 = QuadMesh.new()
	scenery.add_child(sparks)
	var panel := ColorRect.new()
	panel.material = canvas_material
	panel.visible = false
	scenery.add_child(panel)
	var found := warmup.add_tree(scenery)
	expected += 3
	if found != 3 or scenery.get_child_count() != 4:
		push_error("add_tree: %d pairs, %d children" % [found, scenery.get_child_count()])
	scenery.queue_free()

	var steps: Array[String] = []
	warmup.progress.connect(
		func(done: int, total: int) -> void: steps.append("%d/%d" % [done, total])
	)

	var before := ShaderWarmup.compilations()
	var warmed: int = await warmup.run()
	await get_tree().process_frame
	var after := ShaderWarmup.compilations()

	# Second passage : les mêmes couples ne doivent plus rien compiler à l'affichage.
	warmup.add(box, custom, {"shadows": true})
	warmup.add(sphere, standard)
	await warmup.run()
	var again := ShaderWarmup.compilations()

	print("warmed: %d/%d, steps: %s" % [warmed, expected, ", ".join(steps)])
	print("compilations before: ", before)
	print("compilations after:  ", after)
	print("compilations again:  ", again)

	var compiled: bool = after.surface + after.mesh > before.surface + before.mesh
	var stable: bool = (
		again.surface == after.surface and again.mesh == after.mesh and again.draw == after.draw
	)
	await get_tree().process_frame
	var released: bool = warmup.get_child_count() == 0
	if warmed == expected and compiled and stable and released and _errors.count == 0:
		print("WARMUP: PASS")
	else:
		print(
			(
				"WARMUP: FAIL (warmed=%d compiled=%s stable=%s errors=%d released=%s)"
				% [warmed, compiled, stable, _errors.count, released]
			)
		)
	OS.remove_logger(_errors)
	get_tree().quit()
