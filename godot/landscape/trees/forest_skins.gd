extends RefCounted
## Wraps any tree material without touching its source: a dithered distance band for the relay
## between levels of detail, or a flat "photo" version (albedo or normals) for the silhouettes.

const DECLARE := """
uniform vec3 forest_eye = vec3(0.0);
uniform vec2 forest_in = vec2(-2.0, -1.0);
uniform vec2 forest_out = vec2(100000.0, 100001.0);
varying flat vec2 forest_band;
float forest_dither(vec2 pixel, float time, bool shadow_pass) {
	float hop = shadow_pass ? 0.0 : floor(fract(time * 7.31) * 64.0);
	return fract(52.9829189 * fract(dot(pixel + 5.588238 * hop, vec2(0.06711056, 0.00583715))));
}
"""
const PLACE := """
	float forest_far = distance(forest_eye.xz, MODEL_MATRIX[3].xz);
	forest_band = vec2(smoothstep(forest_in.x, forest_in.y, forest_far), smoothstep(forest_out.x, forest_out.y, forest_far));
	if (forest_band.x <= 0.0 || forest_band.y >= 1.0) {
		VERTEX = vec3(0.0);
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
const PHOTO := """
	if (forest_normal_pass) {
		ALBEDO = normalize(NORMAL) * 0.5 + 0.5;
	} else {
		ALBEDO = ALBEDO * mix(1.0, AO, 0.5) / 0.4;
	}
	EMISSION = vec3(0.0);
"""

static var _shaders := {}


## Same look, but drawn only between the two bands (metres from the eye, horizontal).
static func faded(source: ShaderMaterial) -> ShaderMaterial:
	var key := [source.shader, "fade"]
	if not _shaders.has(key):
		var code := _absolute(source.shader)
		if code.find("void vertex()") < 0:
			code = code.replace("void fragment()", "void vertex() {\n}\n\nvoid fragment()")
		code = _wrap(code, "void vertex()", "", PLACE)
		code = _wrap(code, "void fragment()", CUT, "")
		code = code.insert(code.find("void vertex()"), DECLARE)
		var shader := Shader.new()
		shader.code = code
		_shaders[key] = shader
	return _copy(source, _shaders[key])


static func photo(source: ShaderMaterial, as_normal: bool) -> ShaderMaterial:
	var key := [source.shader, "photo"]
	if not _shaders.has(key):
		var code := _absolute(source.shader)
		if code.find("render_mode") < 0:
			code = code.replace("shader_type spatial;", "shader_type spatial;\nrender_mode unshaded, fog_disabled;")
		else:
			code = code.replace("render_mode ", "render_mode unshaded, fog_disabled, ")
		code = _wrap(code, "void fragment()", "\n\tAO = 1.0;\n", PHOTO)
		code = code.insert(code.find("void fragment()"), "uniform bool forest_normal_pass = false;\n")
		var shader := Shader.new()
		shader.code = code
		_shaders[key] = shader
	var skin := _copy(source, _shaders[key])
	skin.set_shader_parameter("forest_normal_pass", as_normal)
	skin.set_shader_parameter("wind_power", 0.0)
	return skin


static func _copy(source: ShaderMaterial, shader: Shader) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.shader = shader
	for uniform: Dictionary in source.shader.get_shader_uniform_list():
		var value: Variant = source.get_shader_parameter(uniform.name)
		if value != null:
			out.set_shader_parameter(uniform.name, value)
	return out


## A shader built from code has no folder: relative includes must become absolute.
static func _absolute(shader: Shader) -> String:
	var code := shader.code
	var folder := shader.resource_path.get_base_dir()
	var find := RegEx.create_from_string("#include \"(?!res://)([^\"]+)\"")
	for found in find.search_all(code):
		code = code.replace(found.get_string(0), "#include \"%s/%s\"" % [folder, found.get_string(1)])
	return code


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
