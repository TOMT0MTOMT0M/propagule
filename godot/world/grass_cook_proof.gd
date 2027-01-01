extends SceneTree
## Même texte, même touffe : le noyau de calcul tiré du shader de l'herbe (`open_shader.gd`, `build_cook`) et
## le vrai `vertex()` donnent-ils la même chose ? 102 400 touffes tirées autour de l'œil, sur six lieux du
## monde ouvert, comparées bit à bit : pousse ou non, hauteur et pente du sol, vigueur, taille, teintes, pied.
##
## `godot --path godot --resolution 640x360 --script res://world/grass_cook_proof.gd -- --world=open --seed=1
##   --quality=2 --no-herds --at=24,23784 --ribbon=run --ribbon-speed=0.0001 --ribbon-length=1000
##   --ribbon-out=<jetable.csv>` ; rend `GRASS-COOK: PASS` ou `GRASS-COOK: FAIL`.
##
## Le témoin est le shader du jeu, coupé juste avant qu'il ne touche au brin : chaque touffe y dessine seize
## pixels, un par valeur, sans perte (32 bits en trois nombres que l'image garde exacts). Il faut donc une
## vraie carte graphique. `open_grass_film.gd --cook` fait la même vérification au passage.

const GRASS := "res://landscape/shaders/grass.gdshader"
const PATCH := "res://world/shaders/open_ground.gdshaderinc"
const OURS := "res://world/shaders/open_grass.gdshaderinc"
const OpenShader := preload("res://world/open_shader.gd")
## Lieux de la graine 1 ; marais et plage sont cherchés (`spots`).
const PLACES := {
	"plaine": Vector2(24, 23784), "toundra": Vector2(48408, 27096), "prairie": Vector2(41472, 25500),
	"foret": Vector2(44544, 21000)
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world: Node3D = load("res://world/open_world.tscn").instantiate()
	root.add_child(world)
	while not world.is_open:
		await process_frame
	var all := spots(world)
	var good := all.size() == 6
	for title: String in all:
		await world.travel(all[title], 0.0)
		good = await Check.new().at(self, world, title) and good
	print("GRASS-COOK: %s (%d lieux)" % ["PASS" if good else "FAIL", all.size()])
	quit(0 if good else 1)


## Les six lieux, en mètres du monde. Le marais : là où la carte de l'herbe est toute en roseaux, un peu
## au-dessus de l'eau. La plage : large bande de sable, au ras de la mer.
static func spots(world: Node3D) -> Dictionary:
	var out := PLACES.duplicate()
	var ground: Node3D = world.land.ground
	var most := {"marais": 0.0, "plage": 0.0}
	for y in range(1500, 31000, 250):
		for x in range(0, 64512, 256):
			var at := Vector2(x, y)
			var coast: Vector4 = ground.soil_maps.read_one(at, 0)
			var lawn: Vector4 = ground.soil_maps.read_one(at, 2)
			# Une plage sans herbe ne prouve rien : sa lisière, où le sable et le pré se partagent le sol.
			var edge := minf(coast.x, coast.w) * smoothstep(0.35, 0.6, lawn.x)
			var told := {"marais": -lawn.w, "plage": edge}
			for title: String in told:
				if told[title] <= maxf(most[title], 0.5):
					continue
				var high: float = ground.source.call("heard", x * 1000, y * 1000).altitude
				if high > 0.5 and high < (6.0 if title == "marais" else 3.5):
					most[title] = told[title]
					out[title] = at
	return out


## Une comparaison, là où l'œil se trouve.
class Check:
	extends RefCounted

	## Seize valeurs par touffe : une rangée d'image en porte `ROW`.
	const EACH := 16
	const ROW := 64
	const NAMES: Array[String] = [
		"cover", "high", "slope.x", "slope.y", "vigor", "tall", "dry", "clump", "burnt", "foot.r",
		"foot.g", "foot.b"
	]
	## Écart permis : hauteur au millimètre, teintes à 1/255. La part couverte ne compte que par la pousse.
	const NEAR := [
		INF, 0.001, 0.001, 0.001, 0.004, 0.004, 0.0039, 0.0039, 0.0039, 0.0039, 0.0039, 0.0039
	]
	## Part des touffes qui peut sortir de ces bornes (le bord d'une case de bruit).
	const STRAY := 0.001
	const MAIN := """#version 450
layout(local_size_x = 64) in;
layout(set = 0, binding = 0, std430) restrict readonly buffer CookIn { vec4 cook_in[]; };
layout(set = 0, binding = 1, std430) restrict writeonly buffer CookOut { uint cook_out[]; };
layout(push_constant, std430) uniform CookPush { vec2 cook_eye; float cook_reed; float cook_none; };
//# body
void main() {
	uint i = gl_GlobalInvocationID.x;
	vec2 at = cook_in[i * 2u].xy;
	vec4 rnd = cook_in[i * 2u + 1u];
	reed = cook_reed;
	vec4 a;
	vec4 b;
	vec4 shore;
	open_spot = at;
	open_lawn = open_tuft_maps(at, a, b, shore);
	// Le poids du couvert des arbres, comme `open_shade` le calcule.
	vec2 shade = vec2(textureLod(canopy_map, at / OPEN_SHADE, 0.0).r, 1.0 - smoothstep(66.0, 86.0, distance(at, cook_eye)));
	OpenTuft tuft = open_tuft(at, rnd, a, b, shore, shade);
	float told[16] = float[16](tuft.cover, tuft.high, tuft.slope.x, tuft.slope.y, tuft.vigor, tuft.tall, tuft.dry, tuft.clump,
			tuft.burnt, tuft.foot.r, tuft.foot.g, tuft.foot.b, float(i), 1.0, at.x, at.y);
	for (int k = 0; k < 16; k++) {
		cook_out[i * 16u + uint(k)] = floatBitsToUint(told[k]);
	}
}
"""
	const PROBE := """
	probe_a = vec4(cover, high, slope);
	probe_b = vec4(vigor, tuft.tall, tuft.dry, tuft.clump);
	probe_c = vec4(tuft.burnt, tuft.foot);
	probe_d = vec4(float(INSTANCE_ID), size, o.x, o.z);
	vec2 probe_at = vec2(float((INSTANCE_ID % 64) * 16), float(INSTANCE_ID / 64)) + UV * vec2(16.0, 1.0);
	POSITION = vec4(probe_at / vec2(1024.0, ROWS) * 2.0 - 1.0, 0.5, 1.0);
}
"""
	const SHOWN := """void fragment() {
	int k = int(UV.x * 16.0);
	float told = k < 4 ? probe_a[k] : (k < 8 ? probe_b[k - 4] : (k < 12 ? probe_c[k - 8] : probe_d[k - 12]));
	uint bits = floatBitsToUint(told);
	ALBEDO = vec3(float(bits >> 21u), float((bits >> 10u) & 2047u), float(bits & 1023u)) / 2048.0;
}
"""

	var _cooked := PackedByteArray()
	var _done := false


	func at(tree: SceneTree, world: Node3D, title: String) -> bool:
		var land: Node3D = world.land
		while not land.ground.is_whole() or not (land.woods == null or land.woods.is_settled()):
			await tree.process_frame
		for i in 60:
			await tree.process_frame
		world.process_mode = Node.PROCESS_MODE_DISABLED
		await tree.process_frame
		var good := true
		for reed: bool in [false, true]:
			good = await _compare(tree, land._cover, title, reed) and good
		world.process_mode = Node.PROCESS_MODE_INHERIT
		return good


	func _compare(tree: SceneTree, cover: Node3D, title: String, reed: bool) -> bool:
		var from: ShaderMaterial = cover._beds[-1 if reed else 0].material
		var eye: Vector2 = from.get_shader_parameter("open_eye")
		var random := RandomNumberGenerator.new()
		random.seed = hash(title)
		var points := PackedFloat32Array()
		for i in ROW * (64 if reed else 256):
			# Moitié près, moitié jusqu'au bout de la portée ; à travers la ceinture de 66 à 86 m.
			var reach := 62.0 if reed else (90.0 if i % 2 == 0 else 190.0)
			var spot := eye + Vector2.from_angle(random.randf() * TAU) * reach * sqrt(random.randf())
			points.append_array(
				[spot.x, spot.y, 0.0, 0.0, random.randf(), random.randf(), random.randf(), random.randf()]
			)
		var name := "%s, %s" % [title, "roseaux" if reed else "herbe"]
		var drawn := await _draw(tree, cover, from, points, reed)
		var cooked := await _cook(tree, from, points, eye, reed)
		if drawn.is_empty() or cooked.is_empty():
			print("  %s : rien a comparer (%d, %d octets)" % [name, drawn.size(), cooked.size()])
			return false
		return _judge(name, points, drawn, cooked)


	func _judge(name: String, points: PackedFloat32Array, a: PackedByteArray, b: PackedByteArray) -> bool:
		var count := points.size() / 8
		var other := 0
		var grown := 0
		var same := 0
		var off := 0
		var worst := PackedFloat64Array()
		worst.resize(NAMES.size())
		for i in count:
			var at := i * EACH * 4
			var draw := points[i * 8 + 4]
			var here := draw <= a.decode_float(at)
			var there := draw <= b.decode_float(at)
			if here != there:
				other += 1
				continue
			grown += int(here)
			var bad := false
			var equal := true
			for k in NAMES.size():
				# La teinte d'une touffe qui ne pousse pas n'est pas calculée.
				if k >= 6 and not here:
					break
				equal = equal and a.decode_u32(at + k * 4) == b.decode_u32(at + k * 4)
				var gap := absf(a.decode_float(at + k * 4) - b.decode_float(at + k * 4))
				worst[k] = maxf(worst[k], gap)
				bad = bad or gap > NEAR[k] or is_nan(gap)
			same += int(equal)
			off += int(bad)
		# Une hauteur fausse d'un millimètre n'est jamais admise ; le reste, une touffe sur mille.
		var good: bool = other <= count * STRAY and off <= count * STRAY and worst[1] <= NEAR[1]
		var told := PackedStringArray()
		for k in NAMES.size():
			told.append("%s %.7f" % [NAMES[k], worst[k]])
		print(
			"  %s %s : %d touffes, %d poussent, %d au sort different, %d hors bornes, %d egales au bit pres"
			% ["ok  " if good else "FAUX", name, count, grown, other, off, same]
		)
		print("       pires ecarts : " + ", ".join(told))
		return good


	## Le vrai `vertex()`, coupé avant le brin.
	func _draw(
		tree: SceneTree, cover: Node3D, from: ShaderMaterial, points: PackedFloat32Array, reed: bool
	) -> PackedByteArray:
		var count := points.size() / 8
		var rows := count / ROW
		var maker := OpenShader.new()
		var code: String = cover.GRASS.code
		var place: Vector2i = maker._find(code, "vertex")
		var head := code.substr(place.x, place.y - place.x)
		var cut := head.find("\tif (rnd.x > cover")
		if cut < 0 or not head.contains("open_tuft("):
			print("  le shader a change de forme")
			return PackedByteArray()
		code = (
			code.left(place.x)
			+ "varying flat vec4 probe_a;\nvarying flat vec4 probe_b;\n"
			+ "varying flat vec4 probe_c;\nvarying flat vec4 probe_d;\n"
			+ head.left(cut)
			+ PROBE.replace("ROWS", "%d.0" % rows)
			+ code.substr(place.y)
		)
		# Trente-deux `varying` au plus par shader : ceux que le brin seul remplit laissent la place aux quatre du témoin.
		for unused: Array in [["vec3", "tint"], ["vec3", "soil"], ["float", "snowy"], ["float", "rise"]]:
			code = code.replace("varying %s %s;" % unused, "")
			code = code.replace("\t%s = %s(0.0);\n" % [unused[1], unused[0]], "")
			code = code.replace("\t%s = 0.0;\n" % unused[1], "")
		place = maker._find(code, "fragment")
		code = code.left(place.x) + SHOWN + code.substr(place.y)
		var shader := Shader.new()
		shader.code = code.replace("render_mode ", "render_mode unshaded, ")
		var material := ShaderMaterial.new()
		material.shader = shader
		for uniform: Dictionary in shader.get_shader_uniform_list():
			material.set_shader_parameter(uniform.name, from.get_shader_parameter(uniform.name))
		# Toutes les touffes sont dans l'anneau : ni la portée ni l'œil ne les écarte.
		material.set_shader_parameter("reed", 1.0 if reed else 0.0)
		material.set_shader_parameter("reach", Vector4(-1.0, 0.0, 1e6, 2e6))
		material.set_shader_parameter("focus", Vector3(1e5, 0.0, 0.0))
		material.set_shader_parameter("clear", 0.3)
		var data := PackedFloat32Array()
		for i in count:
			var p := i * 8
			data.append_array([1.0, 0.0, 0.0, points[p], 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, points[p + 1]])
			data.append_array(points.slice(p + 4, p + 8))
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_custom_data = true
		multimesh.mesh = QuadMesh.new()
		multimesh.instance_count = count
		multimesh.buffer = data
		var node := MultiMeshInstance3D.new()
		node.multimesh = multimesh
		node.material_override = material
		node.custom_aabb = AABB(-Vector3.ONE * 1e5, Vector3.ONE * 2e5)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var view := SubViewport.new()
		view.own_world_3d = true
		view.size = Vector2i(ROW * EACH, rows)
		view.use_hdr_2d = true
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var lens := Camera3D.new()
		lens.environment = Environment.new()
		lens.environment.background_mode = Environment.BG_COLOR
		lens.environment.background_color = Color.BLACK
		view.add_child(node)
		view.add_child(lens)
		tree.root.add_child(view)
		lens.make_current()
		var out := PackedByteArray()
		# Le programme peut n'être prêt qu'après quelques images.
		for i in 300:
			await RenderingServer.frame_post_draw
			if i < 4:
				continue
			out = _decode(view.get_texture().get_image(), rows)
			if not out.is_empty():
				break
		view.queue_free()
		return out


	## Vide tant que chaque touffe n'est pas à sa place dans l'image.
	func _decode(image: Image, rows: int) -> PackedByteArray:
		var out := PackedByteArray()
		out.resize(ROW * rows * EACH * 4)
		# Rien n'est encore dessiné : la treizième valeur ne vaut jamais zéro.
		if _bits(image.get_pixel(13, 0)) == 0:
			return out.slice(0, 0)
		var flipped := _bits(image.get_pixel(12, 0)) != 0
		for y in rows:
			var line := rows - 1 - y if flipped else y
			for x in ROW * EACH:
				out.encode_u32((y * ROW * EACH + x) * 4, _bits(image.get_pixel(x, line)))
			for n in ROW:
				if out.decode_float((y * ROW + n) * EACH * 4 + 48) != float(y * ROW + n):
					return PackedByteArray()
		return out


	func _bits(color: Color) -> int:
		return (roundi(color.r * 2048.0) << 21) | (roundi(color.g * 2048.0) << 10) | roundi(color.b * 2048.0)


	func _cook(
		tree: SceneTree, from: ShaderMaterial, points: PackedFloat32Array, eye: Vector2, reed: bool
	) -> PackedByteArray:
		var told := OpenShader.new().build_cook(GRASS, PATCH, OURS, MAIN, ["reed"], 2)
		if told.is_empty():
			return PackedByteArray()
		var textures: Array[RID] = []
		for entry: Array in told.textures:
			var texture: Texture = from.get_shader_parameter(entry[0])
			if texture == null:
				print("  carte manquante : " + entry[0])
				return PackedByteArray()
			textures.append(texture.get_rid())
		var read := func(name: String) -> Variant:
			var value: Variant = from.get_shader_parameter(name)
			if value == null:
				value = RenderingServer.shader_get_parameter_default(from.shader.get_rid(), name)
			return value
		var values := OpenShader.pack(told.uniforms, read)
		var push := PackedFloat32Array([eye.x, eye.y, 1.0 if reed else 0.0, 0.0]).to_byte_array()
		_done = false
		_cooked = PackedByteArray()
		RenderingServer.call_on_render_thread(
			_dispatch.bind(told, textures, values, points.to_byte_array(), push)
		)
		while not _done:
			await tree.process_frame
		return _cooked


	## Sur le fil de rendu, avec l'appareil principal : les cartes du monde y vivent.
	func _dispatch(
		told: Dictionary,
		textures: Array[RID],
		values: PackedByteArray,
		points: PackedByteArray,
		push: PackedByteArray
	) -> void:
		var device := RenderingServer.get_rendering_device()
		var source := RDShaderSource.new()
		source.source_compute = told.code
		var spirv := device.shader_compile_spirv_from_source(source)
		if spirv.compile_error_compute != "":
			push_error("GRASS-COOK: " + spirv.compile_error_compute)
			_done = true
			return
		var count := points.size() / 32
		var shader := device.shader_create_from_spirv(spirv)
		var owned: Array[RID] = [shader]
		var uniforms: Array[RDUniform] = []
		var buffers: Array[RID] = [
			device.storage_buffer_create(points.size(), points),
			device.storage_buffer_create(count * EACH * 4),
		]
		for k in 2:
			uniforms.append(_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, k, [buffers[k]]))
		for k in textures.size():
			var state := RDSamplerState.new()
			var entry: Array = told.textures[k]
			if entry[1]:
				state.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
				state.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
			var wrap := (
				RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT
				if entry[2]
				else RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
			)
			state.repeat_u = wrap
			state.repeat_v = wrap
			var sampler := device.sampler_create(state)
			owned.append(sampler)
			uniforms.append(
				_uniform(
					RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE,
					2 + k,
					[sampler, RenderingServer.texture_get_rd_texture(textures[k])]
				)
			)
		if not told.uniforms.is_empty():
			buffers.append(device.storage_buffer_create(values.size(), values))
			uniforms.append(
				_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 2 + textures.size(), [buffers[2]])
			)
		var bound := device.uniform_set_create(uniforms, shader, 0)
		var pipeline := device.compute_pipeline_create(shader)
		var list := device.compute_list_begin()
		device.compute_list_bind_compute_pipeline(list, pipeline)
		device.compute_list_bind_uniform_set(list, bound, 0)
		device.compute_list_set_push_constant(list, push, push.size())
		device.compute_list_dispatch(list, count / 64, 1, 1)
		device.compute_list_end()
		_cooked = device.buffer_get_data(buffers[1])
		owned.append_array(buffers)
		for one: RID in [bound, pipeline] + owned:
			device.free_rid(one)
		_done = true


	func _uniform(type: RenderingDevice.UniformType, binding: int, ids: Array) -> RDUniform:
		var out := RDUniform.new()
		out.uniform_type = type
		out.binding = binding
		for id: RID in ids:
			out.add_id(id)
		return out
