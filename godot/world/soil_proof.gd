extends SceneTree
## Compare les poids du shader du sol et ceux de `soil.gd`, sur la carte graphique et sans image : le vrai
## code du shader, tel qu'`open_shader.gd` le fabrique, de `float w[5];` à la fin des poids du monde
## ouvert, tourne en calcul sur des points tirés au hasard ; `Soil.roles` refait les mêmes.
##
## Rien ne pousse sous l'eau douce : là où la carte est à -1 ou moins, l'herbe doit valoir zéro des deux côtés.
##
## Le type de sol rendu (`weights_at`, `kind_at`) suit ce que le shader peint loin des côtes : la vase seulement
## dans la terre, jamais dans le sable ni dans la neige. Sur les mêmes points, puis au fond de trois vasques.
##
## `godot --path godot --resolution 200x120 --script res://world/soil_proof.gd` ; rend `SOIL: PASS` ou `SOIL: FAIL`.

const OpenShader := preload("res://world/open_shader.gd")
const Soil := preload("res://world/soil.gd")
const COUNT := 4096
## Écart permis sur un poids. Les poids vont de 0 à 3.
const NEAR := 0.02
## Points où un tirage de bruit tombe juste au bord d'une case, au plus.
const STRAY := 0.01
## Au fond d'une vasque : terre et couverture du pays (`EARTH` et `CLOAK` de `soil_maps.gd`), et le sol attendu.
const BEDS: Array[Array] = [
	["desert", Vector4(0.440, 0.300, 0.180, 0.00), Vector4(0.00, 0.03, 0.50, 1.0), Soil.WET_SAND],
	["ice", Vector4(0.640, 0.690, 0.750, 0.00), Vector4(0.00, 0.00, 0.06, 1.0), Soil.SNOW],
	["forest", Vector4(0.092, 0.071, 0.048, 0.80), Vector4(1.00, 0.10, 0.06, 0.0), Soil.MUD],
]

const HEAD := """#version 450
layout(local_size_x = 64) in;
struct Point { vec4 at; vec4 a; vec4 b; vec4 coast; vec4 lawn; vec4 earth; vec4 cloak; };
layout(set = 0, binding = 0, std430) restrict readonly buffer Points { Point points[]; };
layout(set = 0, binding = 1, std430) restrict writeonly buffer Weights { vec4 out_[]; };
const float OPEN_STEP = 1536.0;
const float site_meadow = 1.0;
const float wx_river = 0.0;
vec4 open_lawn;
vec2 open_spot;
float canopy;
// Le couvert vient du tirage, sans carte.
vec2 open_shade(vec2 at) {
	return vec2(canopy, 1.0);
}
"""


## Un sol fait de tirages : les cartes de chaque point, sans monde.
class Bench:
	extends Node3D

	var soil_maps := self
	var shade := self
	var eye := Vector2.ZERO
	var coast := Vector4.ZERO
	var lawn := Vector4.ZERO
	var earth := Vector4.ZERO
	var cloak := Vector4.ZERO
	var canopy := 0.0
	var map_a := Vector4.ZERO
	var map_b := Vector4.ZERO

	func sample(_x: float, _z: float) -> Vector4:
		return map_a

	func sample_extra(_x: float, _z: float) -> Vector4:
		return map_b

	func water_y(_z: float) -> float:
		return 0.0

	func read(_at: Vector2) -> Array[Vector4]:
		return [coast, Vector4.ZERO, lawn, earth, cloak]

	func canopy_at(_at: Vector2) -> float:
		return canopy

	func world_at(at: Vector2) -> Vector2:
		return at


func _initialize() -> void:
	var code: String = (
		OpenShader
		. new()
		. build(
			"res://landscape/shaders/terrain.gdshader",
			"res://world/shaders/open_ground.gdshaderinc"
		)
		. code
	)
	var points := PackedFloat32Array()
	var random := RandomNumberGenerator.new()
	random.seed = 11
	for i in COUNT:
		for value: float in [
			random.randf_range(-1000.0, 1000.0),
			random.randf_range(-1000.0, 1000.0),
			random.randf(),
			0.0,
			random.randf_range(-0.01, 4.0),
			random.randf_range(-2.0, 1.0),
			random.randf(),
			maxf(random.randf_range(-1.0, 1.0), 0.0),
			random.randf_range(-0.6, 0.6),
			random.randf_range(-0.6, 0.6),
			1.0,
			random.randf(),
			random.randf(),
			random.randf(),
			random.randf(),
			random.randf_range(0.0, 0.5),
			random.randf(),
			random.randf(),
			random.randf(),
			random.randf_range(-1.0, 1.0),
			random.randf(),
			random.randf(),
			random.randf(),
			random.randf_range(-1.0, 1.0),
			random.randf(),
			random.randf(),
			random.randf(),
			random.randf(),
		]:
			points.append(value)
	var got := _run(_kernel(code), points)
	if got.is_empty():
		print("SOIL: FAIL (no compute)")
		quit(1)
		return
	var bench := Bench.new()
	var soil := Soil.new(bench)
	var worst := 0.0
	var off := 0
	var other := 0
	var drowned := 0.0
	var inland := 0
	var painted := 0
	for i in COUNT:
		var v := func(k: int) -> Vector4:
			var j := i * 28 + k * 4
			return Vector4(points[j], points[j + 1], points[j + 2], points[j + 3])
		var at: Vector4 = v.call(0)
		var a: Vector4 = v.call(1)
		bench.coast = v.call(3)
		bench.lawn = v.call(4)
		bench.earth = v.call(5)
		bench.cloak = v.call(6)
		bench.canopy = at.z
		bench.eye = Vector2(at.x, at.y)
		var mine: Array = soil.roles(Vector2(at.x, at.y), a, v.call(2), a.x)
		var gap := 0.0
		var best := 0
		var theirs := 0
		for k in 5:
			gap = maxf(gap, absf(mine[0][k] - got[i * 12 + k]))
			best = k if mine[0][k] > mine[0][best] else best
			theirs = k if got[i * 12 + k] > got[i * 12 + theirs] else theirs
		gap = maxf(gap, absf(mine[2] - got[i * 12 + 5]))
		if a.y <= -1.0:
			drowned = maxf(drowned, maxf(mine[2], got[i * 12 + 5]))
		for k in 4:
			gap = maxf(gap, absf(mine[1][k] - got[i * 12 + 8 + k]))
		if got[i * 12 + 8] == 0.0:
			bench.map_a = a
			bench.map_b = v.call(2)
			inland += 1
			painted += int(_is_misnamed(soil, bench, Vector2(at.x, at.y), got[i * 12 + 7]))
		worst = maxf(worst, gap)
		off += int(gap > NEAR)
		other += int(best != theirs)
	var beds := _beds(soil, bench)
	bench.free()
	var good := off <= COUNT * STRAY and other <= COUNT * STRAY and drowned == 0.0
	good = good and inland > 0 and painted <= inland * STRAY and beds.is_empty()
	print("SOIL KINDS: %d of %d inland points misnamed, beds %s" % [painted, inland, "ok" if beds.is_empty() else ", ".join(beds)])
	print(
		(
			"SOIL: %s %d points, worst gap %.4f, %d beyond %.2f, %d with another main soil, grass under water %.4f"
			% ["PASS" if good else "FAIL", COUNT, worst, off, NEAR, other, drowned]
		)
	)
	quit(0 if good else 1)


## Loin des côtes, le rôle 4 se partage comme le shader le peint (`loam`, `snowy` et `dune` de
## `terrain_body.gdshaderinc`). `pool` : la part mouillée que le shader a trouvée.
func _is_misnamed(soil: Soil, bench: Bench, at: Vector2, pool: float) -> bool:
	var shares := soil.weights_at(at)
	var ground := 0.0
	for kind: int in [Soil.SNOW, Soil.DRY_SAND, Soil.WET_SAND, Soil.MUD, Soil.BARE_EARTH, Soil.ASH]:
		ground += shares[kind]
	if ground < 0.001:
		return false
	var soaked := maxf(1.0 - smoothstep(0.10, 0.42, bench.map_a.x), pool)
	var white := smoothstep(0.45, 0.60, minf(bench.earth.x, bench.earth.z))
	var sand := (1.0 - white) * bench.cloak.w
	var earth := (1.0 - white) * (1.0 - bench.cloak.w)
	return (
		absf(shares[Soil.SNOW] / ground - white) > NEAR
		or absf(shares[Soil.WET_SAND] / ground - sand * soaked) > NEAR
		or absf(shares[Soil.DRY_SAND] / ground - sand * (1.0 - soaked)) > NEAR
		or absf(shares[Soil.MUD] / ground - earth * soaked) > NEAR
	)


## Les fonds de `BEDS` qui rendent un autre sol que l'attendu ; vide si tout va bien.
func _beds(soil: Soil, bench: Bench) -> PackedStringArray:
	var wrong := PackedStringArray()
	bench.map_a = Vector4(5.0, -1.5, 0.0, 0.0)
	bench.map_b = Vector4(0.0, 0.0, 1.0, 0.5)
	bench.coast = Vector4.ZERO
	bench.lawn = Vector4(0.5, 1.0, 0.5, 0.0)
	bench.canopy = 0.0
	for bed in BEDS:
		bench.earth = bed[1]
		bench.cloak = bed[2]
		for i in 64:
			var kind := soil.kind_at(Vector2(i * 7.3, i * 3.1))
			if kind != bed[3]:
				wrong.append("%s: %s" % [bed[0], Soil.name_of(kind)])
				break
	return wrong


## Le noyau : les fonctions du shader dont les poids ont besoin, puis le morceau de `fragment`.
func _kernel(code: String) -> String:
	var out := HEAD
	for name: String in [
		"open_hash",
		"open_noise",
		"open_grain",
		"open_beach",
		"open_damp",
		"open_country",
		"open_weights",
		"open_pool",
		"open_drench",
		"open_dry_land",
		"river_level",
		"open_share",
		"open_meadow"
	]:
		var from := RegEx.create_from_string("(?m)^\\w+ %s\\(" % name).search(code)
		if from == null:
			push_error("SOIL: no function " + name)
			return ""
		var start := from.get_start()
		out += code.substr(start, code.find("\n}", start) + 2 - start) + "\n"
	var first := code.find("float w[5];")
	var weights := code.substr(first, code.find("vec3 color_sum", first) - first)
	# Ce qui ne sert qu'à la teinte ou au profil « ultra » n'a pas de place ici.
	for cut: Array in [["#ifdef SALT_CRUST", "#endif"], ["float blot =", "#ifdef OPEN_WORLD"]]:
		var at := weights.find(cut[0])
		var end := weights.find(cut[1], at)
		if at < 0 or end < 0:
			push_error("SOIL: the shader has changed around " + cut[0])
			return ""
		weights = weights.left(at) + weights.substr(end + String(cut[1]).length())
	weights = weights.replace("#endif", "")
	out += (
		"""
// La couche du rôle 4 : un choix de grain, sans effet sur les poids.
ivec3 open_layers(vec4 soil, vec4 cloak, vec2 cover, vec2 at) {
	return ivec3(0);
}

void main() {
	uint i = gl_GlobalInvocationID.x;
	vec3 world = vec3(points[i].at.x, 0.0, points[i].at.y);
	vec4 a = points[i].a;
	vec4 b = points[i].b;
	vec4 open_coast = points[i].coast;
	vec4 open_earth = points[i].earth;
	vec4 open_cloak = points[i].cloak;
	float over = a.x;
	float damp = a.y;
	open_spot = world.xz;
	open_lawn = points[i].lawn;
	canopy = points[i].at.z;
	vec2 open_under = open_shade(open_spot);
	float grass = open_meadow(a, b, world.z, open_under);
	vec4 toned = vec4(0.5);
	float blot = 0.5;
	%s
	out_[i * 3u] = vec4(w[0], w[1], w[2], w[3]);
	out_[i * 3u + 1u] = vec4(w[4], grass, damp, open_wet);
	out_[i * 3u + 2u] = open_soil;
}
"""
		% weights
	)
	return out


func _run(kernel: String, points: PackedFloat32Array) -> PackedFloat32Array:
	var device := RenderingServer.create_local_rendering_device()
	if device == null or kernel.is_empty():
		return PackedFloat32Array()
	var source := RDShaderSource.new()
	source.source_compute = kernel
	var spirv := device.shader_compile_spirv_from_source(source)
	if spirv.compile_error_compute != "":
		push_error("SOIL: " + spirv.compile_error_compute)
		device.free()
		return PackedFloat32Array()
	var shader := device.shader_create_from_spirv(spirv)
	var pipeline := device.compute_pipeline_create(shader)
	var bytes := points.to_byte_array()
	var buffers: Array[RID] = [
		device.storage_buffer_create(bytes.size(), bytes), device.storage_buffer_create(COUNT * 48)
	]
	var uniforms: Array[RDUniform] = []
	for k in 2:
		var one := RDUniform.new()
		one.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		one.binding = k
		one.add_id(buffers[k])
		uniforms.append(one)
	var bound := device.uniform_set_create(uniforms, shader, 0)
	var list := device.compute_list_begin()
	device.compute_list_bind_compute_pipeline(list, pipeline)
	device.compute_list_bind_uniform_set(list, bound, 0)
	device.compute_list_dispatch(list, COUNT / 64, 1, 1)
	device.compute_list_end()
	device.submit()
	device.sync()
	var out := device.buffer_get_data(buffers[1]).to_float32_array()
	for one: RID in [bound, pipeline, shader] + buffers:
		device.free_rid(one)
	device.free()
	return out
