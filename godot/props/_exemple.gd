extends RefCounted
## Example prop: a weathered pebble. Shows the contract every prop follows.
## One file, no dependency on the rest of the game, everything drawn from the seed.

static func build(rng_seed: int) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var root := Node3D.new()
	root.name = "Pebble"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 8
	var segs := 12
	var radius := rng.randf_range(0.03, 0.06)
	var squash := rng.randf_range(0.45, 0.8)
	var tint := Color(0.42, 0.40, 0.38).lerp(Color(0.55, 0.50, 0.44), rng.randf())
	var bump := Vector3(rng.randf() * 9.0, rng.randf() * 9.0, rng.randf() * 9.0)
	var pts: Array = []
	for r in rings + 1:
		var v := float(r) / rings
		var phi := v * PI
		var row: Array = []
		for s in segs + 1:
			var u := float(s) / segs
			var th := u * TAU
			var d := Vector3(sin(phi) * cos(th), cos(phi), sin(phi) * sin(th))
			var k := 1.0 + 0.12 * sin(d.x * 5.0 + bump.x) * sin(d.y * 4.0 + bump.y) * sin(d.z * 6.0 + bump.z)
			row.append(Vector3(d.x * radius * k, d.y * radius * squash * k + radius * squash * 0.85, d.z * radius * k))
		pts.append(row)
	for r in rings:
		for s in segs:
			var a: Vector3 = pts[r][s]
			var b: Vector3 = pts[r][s + 1]
			var c: Vector3 = pts[r + 1][s + 1]
			var d2: Vector3 = pts[r + 1][s]
			for p in [a, c, b, a, d2, c]:  # clockwise = front face in Godot
				st.set_color(tint * (0.8 + 0.2 * clampf(p.y / (radius * 2.0), 0.0, 1.0)))
				st.add_vertex(p)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.9
	mi.material_override = mat
	root.add_child(mi)
	return root
