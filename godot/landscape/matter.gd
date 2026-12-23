extends RefCounted
## Matières et blocs irréguliers partagés par les signes d'un lieu et les gîtes : sel, glace, neige,
## gravats. Rien n'y est droit ni uni : grain, salissure et bords déchiquetés.

const Shapes := preload("shapes.gd")
const IceShader := preload("shaders/ice.gdshader")
const DenEarthShader := preload("shaders/den_earth.gdshader")

static var _grain: ImageTexture


static func _noise(seed_: int, frequency: float, size := 512) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.seed = seed_
	noise.frequency = frequency
	noise.fractal_octaves = 5
	var out := NoiseTexture2D.new()
	out.noise = noise
	out.width = size
	out.height = size
	out.seamless = true
	out.generate_mipmaps = true
	return out


## Matière minérale projetée en repère du monde : `stain` vers `clean` selon un bruit, et un relief.
static func mineral(clean: Color, stain: Color, rough: float, tiles: float, bumps: float) -> StandardMaterial3D:
	var out := StandardMaterial3D.new()
	var tone := _noise(12, 0.006)
	var ramp := Gradient.new()
	ramp.set_color(0, stain)
	ramp.set_color(1, clean)
	ramp.set_offset(0, 0.28)
	ramp.set_offset(1, 0.62)
	tone.color_ramp = ramp
	out.albedo_texture = tone
	out.uv1_triplanar = true
	out.uv1_world_triplanar = true
	out.uv1_scale = Vector3.ONE * tiles
	var normal := _noise(31, 0.03)
	normal.as_normal_map = true
	normal.bump_strength = 6.0
	out.normal_enabled = true
	out.normal_texture = normal
	out.normal_scale = bumps
	out.roughness = rough
	return out


static func salt() -> StandardMaterial3D:
	var out := mineral(Color(0.64, 0.60, 0.54), Color(0.30, 0.24, 0.17), 0.5, 0.55, 1.6)
	out.backlight_enabled = true
	out.backlight = Color(0.42, 0.32, 0.24)
	return out


## Parois calculées d'un gîte (shaders/den_*.gdshader) : `at`, son centre au niveau du plancher ;
## `mouth`, le sens de l'entrée.
static func den_wall(shader: Shader, at: Vector3, mouth: Vector3) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = shader
	out.set_shader_parameter("den_at", at)
	out.set_shader_parameter("den_mouth", mouth)
	return out


## Glace altérée, blanche en surface ; le bleu vient de l'épaisseur (shaders/ice.gdshader). Elle lit
## la couleur de sommet comme une forme (creux, envers), pas comme une teinte.
static func ice() -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = IceShader
	var normal := _noise(31, 0.03)
	normal.as_normal_map = true
	normal.bump_strength = 6.0
	out.set_shader_parameter("grain", _ice_grain())
	out.set_shader_parameter("bumps", normal)
	return out


## Trois bruits rangés dans une image : taches (rouge), fentes (vert), grain (bleu).
static func _ice_grain() -> ImageTexture:
	if _grain != null:
		return _grain
	const SIZE := 512
	var channels: Array[PackedByteArray] = []
	for k in 3:
		var noise := FastNoiseLite.new()
		noise.seed = 41 + k
		noise.frequency = [0.006, 0.009, 0.09][k]
		noise.fractal_octaves = [5, 1, 3][k]
		if k == 1:
			noise.noise_type = FastNoiseLite.TYPE_CELLULAR
			noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
			noise.domain_warp_enabled = true
			noise.domain_warp_amplitude = 18.0
			noise.domain_warp_frequency = 0.02
		channels.append(noise.get_seamless_image(SIZE, SIZE).get_data())
	var data := PackedByteArray()
	data.resize(SIZE * SIZE * 3)
	for i in SIZE * SIZE:
		for k in 3:
			data[i * 3 + k] = channels[k][i]
	var image := Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RGB8, data)
	image.generate_mipmaps()
	_grain = ImageTexture.create_from_image(image)
	return _grain


static func snow() -> StandardMaterial3D:
	var out := mineral(Color(0.70, 0.75, 0.84), Color(0.46, 0.48, 0.50), 0.8, 0.8, 0.7)
	out.backlight_enabled = true
	out.backlight = Color(0.18, 0.24, 0.34)
	return out


## Bloc cabossé : une sphère dont chaque direction est poussée par un bruit, à facettes si `sharp`.
static func lump(seed_: int, rough: float, sharp := false, rings := 14, sides := 20) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_
	noise.frequency = 0.5
	noise.fractal_octaves = 3
	var points: Array[Vector3] = []
	for j in rings + 1:
		var lat := PI * j / rings
		for i in sides + 1:
			var lon := TAU * (i % sides) / sides
			var n := Vector3(sin(lat) * cos(lon), cos(lat), sin(lat) * sin(lon))
			var far := 1.0 + rough * noise.get_noise_3dv(n * 1.2) * 2.2
			if sharp:
				far = snappedf(far, 0.16)
			points.append(n * far)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1 if sharp else 0)
	for j in rings:
		for i in sides:
			var a := j * (sides + 1) + i
			for k: int in [a, a + sides + 1, a + 1, a + 1, a + sides + 1, a + sides + 2]:
				tool.set_color(Color.WHITE)
				tool.add_vertex(points[k])
	tool.index()
	tool.generate_normals()
	return tool.commit()


## Plaque au bord déchiqueté, bombée au milieu : croûte de sel ou glaçon. Rayon 1, épaisseur `tall`.
static func crust(seed_: int, tall: float) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = seed_
	noise.frequency = 0.9
	noise.fractal_octaves = 4
	var sides := 40
	var b := Shapes.Builder.new()
	var rings := [[0.0, 1.0], [0.45, 0.85], [0.8, 0.75], [1.0, 0.45], [1.03, 0.0]]
	for r in rings.size():
		for i in sides + 1:
			var a := TAU * (i % sides) / sides
			var dir := Vector2(cos(a), sin(a))
			var far: float = 1.0 + noise.get_noise_2dv(dir * 1.7) * 1.3 + noise.get_noise_2dv(dir * 7.0) * 0.35
			var at := dir * far * float(rings[r][0])
			var up: float = tall * float(rings[r][1]) * (1.0 + noise.get_noise_2dv(at * 3.0) * 1.1)
			var out := Vector3(dir.x, 0.0, dir.y) * smoothstep(0.5, 1.0, float(rings[r][0]))
			b.point(Vector3(at.x, up, at.y), (Vector3.UP + out).normalized(), Vector2.ZERO)
	for r in rings.size() - 1:
		for i in sides:
			var a := r * (sides + 1) + i
			b.triangle(a, a + 1, a + sides + 1)
			b.triangle(a + 1, a + sides + 2, a + sides + 1)
	return b.commit(ArrayMesh.new())


## Grappe de cubes de sel soudés de travers sur une semelle : rayon à peu près 1.
static func crystals(rng: RandomNumberGenerator) -> ArrayMesh:
	var tool := SurfaceTool.new()
	var cube := BoxMesh.new()
	for k in 46:
		var turn := rng.randf() * TAU
		var far := sqrt(rng.randf())
		var size := lerpf(0.42, 0.07, far) * rng.randf_range(0.5, 1.3)
		var basis := Basis.from_euler(Vector3(rng.randfn() * 0.6, rng.randf() * TAU, rng.randfn() * 0.6))
		var at := Vector3(cos(turn) * far, (1.0 - far) * rng.randf_range(0.05, 0.45), sin(turn) * far)
		tool.append_from(cube, 0, Transform3D(basis.scaled_local(Vector3(size, size * rng.randf_range(0.6, 1.5), size)), at))
	tool.append_from(crust(rng.randi(), 0.16), 0, Transform3D(Basis.from_scale(Vector3(1.25, 1.0, 1.25)), Vector3(0.0, -0.05, 0.0)))
	return tool.commit()
