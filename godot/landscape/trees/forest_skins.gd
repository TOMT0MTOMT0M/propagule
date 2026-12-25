extends RefCounted
## Wraps any tree material without touching its source: a dithered distance band for the relay
## between levels of detail, or a flat "photo" version (one property of the matter per pass) for the
## silhouettes. Leaves also lose the reflection of the open sky, which they cannot see inside a wood.

const OpenShader := preload("res://world/open_shader.gd")
const Globals := preload("res://weather/globals.gd")
const FAR := "res://landscape/trees/tree_far.gdshader"

## Shared by every material of the woods, set once per frame. `forest_home`: where the origin of Godot
## stands in the world (m); only the swell of the wind reads it. Noises repeat every 1,536 m, the step of
## the origin (same `open_noise` as the ground, world/shaders/open_ground.gdshaderinc).
const HEAD := """
global uniform vec3 forest_eye;
global uniform vec2 forest_home;
const float OPEN_STEP = 1536.0;
const float OPEN_MATTER = 480.0;
float open_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float open_noise(vec2 at, vec2 pace, vec2 shift, float span) {
	vec2 n = max(round(pace * span), vec2(1.0));
	vec2 p = at * (n / span) + shift;
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	vec2 a = i - n * floor((i + 0.5) / n);
	vec2 b = a + 1.0;
	b -= n * step(n - 0.5, b);
	return mix(mix(open_hash(a), open_hash(vec2(b.x, a.y)), f.x),
		mix(open_hash(vec2(a.x, b.y)), open_hash(b), f.x), f.y);
}
"""
## The engine also runs `vertex()` with the matrices of the previous frame, for the motion vectors. When
## the origin has just moved, the eye of that frame is a whole number of steps away: without this, every
## tree would seem to come from far off, and blur for one image.
const LEAP := """
	vec2 forest_leap = PROJECTION_MATRIX[3][3] > 0.5 ? vec2(0.0) : round((INV_VIEW_MATRIX[3].xz - forest_eye.xz) / OPEN_STEP) * OPEN_STEP;
"""
## What a tree reads of its place must not change when the origin moves by 1,536 m, and one correction of
## the light: [only in leaves, text, replacement].
const STEADY := [
	[false, "wind_gust(o.xz, TIME)", "wind_gust(o.xz + forest_home - forest_leap, TIME)"],
	[false, "length(at.xz)", "length(at.xz - forest_eye.xz)"],
	[true, "vec2(0.371, 0.713)", "vec2(0.37109375, 0.712890625)"],
	# A card stands for a whole sprig and has one normal: at a grazing light its mirror rose to that of a
	# single leaf seen edge on, and the sprig turned white against the sun. Its leaves point every way:
	# their mean gleam stays that of a leaf seen from the front, and green shows through.
	[true, "* rim * SPECULAR_AMOUNT", "* min(rim, 0.06) * SPECULAR_AMOUNT"],
	[true, "dot(VERTEX, vec3(2.1, 1.3, 1.7))", "dot(VERTEX - o, vec3(2.1, 1.3, 1.7)) + seed * 50.0"],
]
const DECLARE := """
uniform vec2 forest_in = vec2(-2.0, -1.0);
uniform vec2 forest_out = vec2(100000.0, 100001.0);
varying flat vec2 forest_band;
float forest_dither(vec2 pixel, float time, bool shadow_pass) {
	float hop = shadow_pass ? 0.0 : floor(fract(time * 7.31) * 64.0);
	return fract(52.9829189 * fract(dot(pixel + 5.588238 * hop, vec2(0.06711056, 0.00583715))));
}
"""
const PLACE := """
	float forest_far = distance(forest_eye.xz + forest_leap, MODEL_MATRIX[3].xz);
	forest_band = vec2(smoothstep(forest_in.x, forest_in.y, forest_far), smoothstep(forest_out.x, forest_out.y, forest_far));
	// Every tree is a little slimmer or stouter, taller or shorter than its model (same law as tree_far).
	vec2 forest_foot = MODEL_MATRIX[3].xz;
	vec2 forest_build = mix(vec2(0.84, 0.86), vec2(1.12, 1.14), fract(vec2(dot(forest_foot, vec2(0.755859375, 0.5703125)), dot(forest_foot, vec2(0.412109375, 0.857421875)))));
	VERTEX.xz = forest_foot + (VERTEX.xz - forest_foot) * forest_build.x;
	VERTEX.y = MODEL_MATRIX[3].y + (VERTEX.y - MODEL_MATRIX[3].y) * forest_build.y;
	if (forest_band.x <= 0.0 || forest_band.y >= 1.0) {
		VERTEX = vec3(0.0);
	}
"""
## Trees are not in the global light (SDFGI) nor in the sky probe: under the canopy a leaf would mirror
## the whole bright sky, and turn grey-blue. What it sees there is other leaves. `inner`: crown depth.
const LEAF := """
	{
		float forest_sky = smoothstep(0.45, 1.0, inner);
		// A whole card shares one normal: with a glossy leaf it flashed white at once against the sun.
		ROUGHNESS = mix(max(ROUGHNESS, 0.72), ROUGHNESS, wx_wetness);
		SPECULAR *= mix(0.06, 0.16, forest_sky);
		AO *= mix(0.75, 1.0, forest_sky);
		ALBEDO = mix(vec3(dot(ALBEDO, vec3(0.2126, 0.7152, 0.0722))), ALBEDO, 0.8);
	}
"""
const CUT := """
	{
		float forest_k = forest_dither(FRAGCOORD.xy, TIME, PROJECTION_MATRIX[3][3] > 0.5);
		if (forest_band.y > forest_k || forest_band.x <= forest_k) {
			discard;
		}
	}
"""
## Wood inside the crown (dark vertices, tree_forms.gd) sees little sky: no shadow map tells the card.
const WOOD := "\tfloat forest_wood = COLOR.r;\n"
const PHOTO := """
	// 0: colour, 1: normal, 2: sky seen, light through. Read back as linear values.
	if (forest_pass == 1) {
		ALBEDO = normalize(NORMAL) * 0.5 + 0.5;
	} else if (forest_pass == 2) {
		ALBEDO = vec3(AO * forest_wood, BACKLIGHT.r * 0.5, 0.0);
	}
	EMISSION = vec3(0.0);
"""

## The origin of Godot moves (open world): every noise repeats with its step, like those of the ground
## there. On a fixed ground, as on the bench, the noises stay those of the ground: tints and shadows of
## clouds match it. To be set before the first material.
static var drifting := false
static var _shaders := {}
static var _told := false


## Declares the shared parameters: before any of these shaders is built.
static func ensure() -> void:
	if _told:
		return
	_told = true
	Globals.ensure()
	RenderingServer.global_shader_parameter_add("forest_eye", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3.ZERO)
	RenderingServer.global_shader_parameter_add("forest_home", RenderingServer.GLOBAL_VAR_TYPE_VEC2, Vector2.ZERO)


## Where the eye is, and where the origin of Godot stands in the world.
static func look(eye: Vector3) -> void:
	RenderingServer.global_shader_parameter_set("forest_eye", eye)


static func settle(home: Vector2) -> void:
	RenderingServer.global_shader_parameter_set("forest_home", home)


## The material of the silhouettes.
static func far() -> ShaderMaterial:
	if not _shaders.has("far"):
		var shader := Shader.new()
		var code := _steady(FAR).replace("uniform vec3 forest_eye = vec3(0.0);\n", "")
		code = code.replace("vec3 toward = forest_eye - o;", "vec3 toward = forest_eye + vec3(forest_leap.x, 0.0, forest_leap.y) - o;")
		shader.code = code.replace("distance(forest_eye.xz, o.xz)", "distance(forest_eye.xz + forest_leap, o.xz)")
		if code.contains("forest_eye - o") or shader.code.contains("(forest_eye.xz, o.xz)"):
			push_error("OPEN SHADER: the eye of tree_far.gdshader is read in a new way")
		_shaders["far"] = shader
	var out := ShaderMaterial.new()
	out.shader = _shaders["far"]
	return out


## Same look, but drawn only between the two bands (metres from the eye, horizontal).
static func faded(source: ShaderMaterial) -> ShaderMaterial:
	var key := [source.shader, "fade"]
	if not _shaders.has(key):
		var code := _steady(source.shader.resource_path)
		code = _wrap(code, "void vertex()", "", PLACE)
		code = _wrap(code, "void fragment()", CUT, LEAF if _is_leaf(code) else "")
		code = code.insert(code.find("void vertex()"), DECLARE)
		var shader := Shader.new()
		shader.code = code
		_shaders[key] = shader
	return _copy(source, _shaders[key])


static func photo(source: ShaderMaterial, pass_: int) -> ShaderMaterial:
	var key := [source.shader, "photo"]
	if not _shaders.has(key):
		var code := _steady(source.shader.resource_path)
		if code.find("render_mode") < 0:
			code = code.replace("shader_type spatial;", "shader_type spatial;\nrender_mode unshaded, fog_disabled;")
		else:
			code = code.replace("render_mode ", "render_mode unshaded, fog_disabled, ")
		code = _wrap(code, "void fragment()", "\n\tAO = 1.0;\n\tBACKLIGHT = vec3(0.0);\n", (LEAF + "\tfloat forest_wood = 1.0;\n" if _is_leaf(code) else WOOD) + PHOTO)
		code = code.insert(code.find("void fragment()"), "uniform int forest_pass = 0;\n")
		var shader := Shader.new()
		shader.code = code
		_shaders[key] = shader
	var skin := _copy(source, _shaders[key])
	skin.set_shader_parameter("forest_pass", pass_)
	skin.set_shader_parameter("wind_power", 0.0)
	return skin


static func _is_leaf(code: String) -> bool:
	return code.contains("plant_detail")


static func _copy(source: ShaderMaterial, shader: Shader) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = shader
	for uniform: Dictionary in source.shader.get_shader_uniform_list():
		var value: Variant = source.get_shader_parameter(uniform.name)
		if value != null:
			out.set_shader_parameter(uniform.name, value)
	return out


## The code of a shader, includes unfolded, whose every pattern repeats with the step of the origin.
static func _steady(path: String) -> String:
	ensure()
	var maker := OpenShader.new()
	var code := maker._unfold(path)
	for title: String in OpenShader.NOISES if drifting else []:
		code = maker._reword(code, title)
	for entry: Array in STEADY:
		if entry[0] and not _is_leaf(code):
			continue
		if not code.contains(entry[1]):
			maker.faults.append("'%s' not found in %s" % [entry[1], path])
		code = code.replace(entry[1], entry[2])
	for fault in maker.faults:
		push_error("OPEN SHADER: " + fault)
	if code.find("void vertex()") < 0:
		code = code.replace("void fragment()", "void vertex() {\n}\n\nvoid fragment()")
	var head := RegEx.create_from_string("(?m)^render_mode[^;]*;").search(code)
	return _wrap(code.insert(head.get_end(), "\n" + HEAD), "void vertex()", LEAP, "")


## Inserts `first` at the start and `last` at the end of the body of the function `head`.
static func _wrap(code: String, head: String, first: String, last: String) -> String:
	var open := code.find("{", code.find(head))
	var depth := 0
	var i := open
	while i < code.length():
		var c := code[i]
		if c == "/" and code.substr(i, 2) == "//":
			i = code.find("\n", i)
			continue
		if c == "{":
			depth += 1
		elif c == "}":
			depth -= 1
			if depth == 0:
				break
		i += 1
	return code.substr(0, open + 1) + first + code.substr(open + 1, i - open - 1) + last + code.substr(i)
