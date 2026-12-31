extends RefCounted
## Wraps any tree material without touching its source: a dithered distance band for the relay
## between levels of detail, or a flat "photo" version (one property of the matter per pass) for the
## silhouettes. Leaves also lose the reflection of the open sky, which they cannot see inside a wood.

const OpenShader := preload("res://world/open_shader.gd")
const Globals := preload("res://weather/globals.gd")
const Outlines := preload("leaf_outlines.gd")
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
## The leaves of a tree that only casts a shadow: what `foliage.gdshader` keeps or cuts, and nothing else. Same
## alpha, same reduction, same edge and same relay screen as its `fragment()`. `vertex()` stays that of the
## leaf one sees: the wind moves both alike.
const SHADE := """
	float cut_gap = forest_band.y > 0.0 ? forest_dither(FRAGCOORD.xy, TIME, PROJECTION_MATRIX[3][3] > 0.5) : 1.0;
	vec3 plane = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	float edge = smoothstep(edge_fade.x, edge_fade.y, abs(dot(plane, VIEW)));
	vec2 px = max(fwidth(UV) * 1024.0, vec2(1.0));
	float cut = clamp(texture(plants, vec3(UV, layer)).a * (1.0 + mip_gain * log2(max(px.x, px.y))), 0.0, 1.0) * edge;
	ALPHA = forest_band.y > cut_gap ? 0.0 : cut;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
"""
## Cards cut close to their leaf (tree_shades.gd): each corner of the outline lies in one half of the card, of which it
## knows the three corners, a, b, c. `shade_map`: the part of the map one cascade draws in (px). `card_side`: that of the
## picture of the leaf. Read from too far for the outline, the card takes its four corners back.
const TIGHT_READS := "uniform vec2 shade_map = vec2(4096.0);\nuniform float card_side = 1024.0;\n"
const TIGHT := """
	vec3 card_b = mat3(MODEL_MATRIX) * CUSTOM0.xyz;
	vec3 card_c = mat3(MODEL_MATRIX) * CUSTOM1.xyz;
	vec3 card_a = VERTEX - card_b * CUSTOM0.w - card_c * CUSTOM1.w;
	vec3 card_normal = NORMAL;
	float card_give = COLOR.g;
	vec2 card_at = vec2(CUSTOM0.w, CUSTOM1.w);
	if (card_side * 2.0 > min(length(card_b), length(card_c)) * abs(PROJECTION_MATRIX[0][0]) * min(shade_map.x, shade_map.y) * exp2(TIGHT_LAST)) {
		card_at = vec2(float(abs(COLOR.r - 0.5) < 0.25), float(COLOR.r > 0.75));
		UV = UV2;
	}
	VERTEX = card_a + card_b * card_at.x + card_c * card_at.y;
	vec3 card_place[3];
"""
## The wind moves the four corners of the card one sees, and nothing between: here the same lines, for the three
## corners, then the share of each. From the first line of `foliage.gdshader` to move the leaf to the last. The engine
## leaves in `NORMAL` the scale of the tree, or its inverse on a slope (`LEAN_CODE`): b and c take that of a.
const GUSTS := ["\t\tVERTEX.xz += dir * gust * h * h", "\t\tVERTEX += NORMAL * flutter"]
const GUSTS_FROM := """		vec3 card_sum = vec3(0.0);
		for (int card_n = 0; card_n < 3; card_n++) {
		VERTEX = card_a + (card_n == 1 ? card_b : vec3(0.0)) + (card_n == 2 ? card_c : vec3(0.0));
		NORMAL = card_n == 0 ? card_normal : normalize(MODEL_NORMAL_MATRIX * (card_n == 1 ? CUSTOM2.xyz : CUSTOM3.xyz)) * length(card_normal);
		COLOR.g = card_n == 0 ? card_give : (card_n == 1 ? CUSTOM2.w : CUSTOM3.w);
		h = max(VERTEX.y - o.y, 0.0);
"""
const GUSTS_TO := """		card_place[card_n] = VERTEX;
		card_sum += VERTEX * (card_n == 0 ? 1.0 - card_at.x - card_at.y : (card_n == 1 ? card_at.x : card_at.y));
		}
		VERTEX = card_sum;
"""
## A flat card has one plane, so how edge on it is seen can be told once per triangle. The engine takes the light for a
## point even here (`VIEW` is the way to the centre of the map, not that of the sun): it is not one value per card, but
## the distance from that point to the plane of the card is. The outline knows the three corners once moved
## (`card_place`); its triangles start with a corner that belongs to one half only (tree_shades.gd).
## Then the scale of the picture (`leaf_gain`): the map is seen straight, without perspective, so it is one value per
## triangle too. It is counted in points of the map (`shade_map`), whatever the size of the picture. Last, a half of a card
## seen so edge on that no texel of it can reach the threshold (0.42) is folded onto its fold, where it covers nothing. No
## point of it is nearer to the light than its nearest corner less its longest side.
const CARD_READS := "varying flat float leaf_off;\nvarying flat float leaf_gain;\n"
const CARD_PLANE := """
	vec3 card_p = mat3(VIEW_MATRIX) * ((card_place[1] - card_place[0]) * forest_build.xyx);
	vec3 card_q = mat3(VIEW_MATRIX) * ((card_place[2] - card_place[0]) * forest_build.xyx);
	vec3 card_plane = cross(card_p, card_q);
	leaf_off = abs(dot(card_plane, (VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz)) / max(length(card_plane), 1e-12);

	vec2 card_px = abs(vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1])) * shade_map * 0.5;
	vec2 card_s = card_p.xy * card_px;
	vec2 card_t = card_q.xy * card_px;
	float card_face = max(abs(card_s.x * card_t.y - card_s.y * card_t.x), 1e-6);
	float card_reads = card_side * max(abs(card_s.x) + abs(card_s.y), abs(card_t.x) + abs(card_t.y)) / card_face;
	leaf_gain = 1.0 + mip_gain * log2(max(card_reads, 1.0));

	vec3 card_seen = (VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - card_p * card_at.x - card_q * card_at.y;
	float card_near = min(length(card_seen), min(length(card_seen + card_p), length(card_seen + card_q))) - max(length(card_p), length(card_q));
	if (forest_band.x > 0.0 && forest_band.y < 1.0 && card_at.x + card_at.y < 0.9999 && card_near > 0.0
			&& smoothstep(edge_fade.x, edge_fade.y, leaf_off / card_near) < 0.40) {
		VERTEX += ((card_place[1] - card_place[0]) * (1.0 - card_at.x) - (card_place[2] - card_place[0]) * card_at.y) * forest_build.xyx;
	}
"""
## `SHADE` for these cards: the edge and the scale come from the corners.
const SHADE_CARD := """
	float cut_gap = forest_band.y > 0.0 ? forest_dither(FRAGCOORD.xy, TIME, PROJECTION_MATRIX[3][3] > 0.5) : 1.0;
	float edge = smoothstep(edge_fade.x, edge_fade.y, leaf_off / length(VERTEX));
	float cut = clamp(texture(plants, vec3(UV, layer)).a * leaf_gain, 0.0, 1.0) * edge;
	ALPHA = forest_band.y > cut_gap ? 0.0 : cut;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
"""
## What a tree nearer than the band of the relay does without, in both: the screen.
const SMOOTH := [["	float cut_gap = forest_band.y > 0.0 ? forest_dither(FRAGCOORD.xy, TIME, PROJECTION_MATRIX[3][3] > 0.5) : 1.0;\n", ""],
		["forest_band.y > cut_gap ? 0.0 : cut", "cut"]]
## Print (`leaf_print`) of what `SHADE` and `GUSTS` were written from. When it changes, bring `SHADE` and `GUSTS` in line
## with `foliage.gdshader` and `CUT`, compare the shadow maps with `--leaf-shade=off`, then write the new one here.
const LEAF_PRINT := "b2bcb519f598fdb8d54b8a4ac90ffbee"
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


## The same leaf, for a tree that only casts a shadow. `tight`: for the meshes of `tree_shades.gd` whose cards are cut
## close. `smooth`: for a tree nearer than the band of the relay, no screen.
static func shade(source: ShaderMaterial, tight: bool, smooth := false) -> ShaderMaterial:
	var key := [source.shader, "tight" if tight else "shade", smooth]
	if not _shaders.has(key):
		check(source.shader.code)
		var code := _steady(source.shader.resource_path)
		var body := SHADE_CARD if tight else SHADE
		for swap: Array in SMOOTH if smooth else []:
			body = body.replace(swap[0], swap[1])
		if tight:
			code = _wind_alone(_by_corner(code))
			code = _wrap(code, "void vertex()", TIGHT.replace("TIGHT_LAST", "%.1f" % (Outlines.LAST - 0.5)), PLACE + CARD_PLANE)
		else:
			code = _wrap(code, "void vertex()", "", PLACE)
		code = _emptied(_emptied(code, "void fragment()", body), "void light()", "")
		code = code.insert(code.find("void vertex()"), DECLARE + (TIGHT_READS + CARD_READS if tight else ""))
		var shader := Shader.new()
		shader.code = code
		_shaders[key] = shader
	return _copy(source, _shaders[key])


## The bark of a tree that only casts a shadow, nearer than the band of the relay: nothing to work out per texel.
static func bark_shade(source: ShaderMaterial) -> ShaderMaterial:
	var key := [source.shader, "bark"]
	if not _shaders.has(key):
		var code := _wrap(_steady(source.shader.resource_path), "void vertex()", "", PLACE)
		code = _emptied(code, "void fragment()", "")
		if code.contains("void light()"):
			code = _emptied(code, "void light()", "")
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


static func check(code: String) -> bool:
	var now := leaf_print(code)
	if now != LEAF_PRINT:
		push_error("FOREST SKINS: the cut or the wind of foliage.gdshader has changed (print %s), the shadow of the trees may no longer follow the leaf" % now)
	return now == LEAF_PRINT


## All that moves a leaf (`vertex()`) and all that cuts it (`fragment()` down to the threshold, any later line that
## touches `ALPHA` or discards, and `CUT`), without comments nor spaces.
static func leaf_print(code: String) -> String:
	code = RegEx.create_from_string("//[^\\n]*").sub(code, "", true)
	var vertex := code.find("void vertex()")
	var fragment := code.find("void fragment()")
	var end := code.find("\n}", fragment)
	var below := code.find("\n", code.find("ALPHA_SCISSOR_THRESHOLD", fragment))
	var copied := code.substr(vertex, code.find("\n}", vertex) - vertex) + code.substr(fragment, below - fragment)
	for line in code.substr(below, end - below).split("\n"):
		if line.contains("ALPHA") or line.contains("discard"):
			copied += line
	return RegEx.create_from_string("\\s+").sub(copied + CUT, "", true).md5_text()


static func _by_corner(code: String) -> String:
	var from := code.find(GUSTS[0])
	var last := code.find(GUSTS[1], from)
	if from < 0 or last < 0:
		push_error("FOREST SKINS: the wind of foliage.gdshader has changed, the shadow no longer follows it")
		return code
	var to := code.find("\n", last) + 1
	return code.substr(0, from) + GUSTS_FROM + code.substr(from, to - from) + GUSTS_TO + code.substr(to)


## Of `vertex()`, only what moves the leaf: no tint, no plant scattered on the ground, nothing handed to the texels.
static func _wind_alone(code: String) -> String:
	var from := code.find("\n", code.find("\tfloat seed = ", code.find("void vertex()"))) + 1
	var wind := code.find("\t\tfloat h = max(", from)
	var end := code.find(GUSTS_TO, wind) + GUSTS_TO.length()
	var close := code.find("\n}", end) + 1
	if from <= 0 or wind < 0 or end < GUSTS_TO.length() or close <= 0:
		push_error("FOREST SKINS: vertex() of foliage.gdshader has changed, the shadow keeps it whole")
		return code
	code = code.substr(0, from) + code.substr(wind, end - wind) + code.substr(close)
	return RegEx.create_from_string("(?m)^varying \\w+ (shade|inner|seen|rise);.*\\n").sub(code, "", true)


## The function `head`, written over several lines, with another body.
static func _emptied(code: String, head: String, body: String) -> String:
	var from := code.find("{", code.find(head)) + 1
	return code.substr(0, from) + body + code.substr(code.find("\n}", from) + 1)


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
