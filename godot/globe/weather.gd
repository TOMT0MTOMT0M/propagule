extends RefCounted
## Le temps qu'il fait sur la planète d'une graine : une carte des nuages, calculée une fois pour l'écran
## « Où naître ? ». Un bruit est transporté par des vents, des dépressions et quelques cyclones : d'où
## les spirales, les longs fronts et les grands ciels vides. Le ciel se dégage au-dessus des lieux de
## naissance et des calottes. Même recette que `tools/bake_globe.py`, tirée ici de la graine.

const SIZE := Vector2i(4096, 2048)
const CELLS := Vector2i(1344, 672)
const LOWS := 15
const STORMS := 5

const SOURCE := """#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, std430) restrict readonly buffer Climate { uint climate[]; };
// Tourbillons : direction, rayon (rad) ; puis rotation (rad), cyclone ou non.
layout(set = 0, binding = 1, std430) restrict readonly buffer Whirls { vec4 whirl[]; };
layout(set = 0, binding = 2, std430) restrict readonly buffer Homes { vec4 home[]; };
layout(set = 0, binding = 3, std430) restrict buffer Wind { vec4 wind[]; }; // 1024 x 512
layout(set = 0, binding = 4, std430) restrict buffer Origin { vec4 origin[]; }; // 2048 x 1024
layout(set = 0, binding = 5, std430) restrict writeonly buffer Cloud { float cloud[]; }; // 4096 x 2048
layout(push_constant, std430) uniform Push { int mode; int first_row; int whirls; int homes; float seed; float pad0; float pad1; float pad2; } push;

const float PI = 3.14159265;
const ivec2 WIND = ivec2(1024, 512);
const ivec2 ORIGIN = ivec2(2048, 1024);
const ivec2 CLOUD = ivec2(4096, 2048);

vec3 hash(ivec3 c) {
	uvec3 q = uvec3(c + 32768) * uvec3(1597334673u, 3812015801u, 2798796415u);
	uint n = (q.x ^ q.y ^ q.z) * 1597334673u;
	uvec3 r = uvec3(n ^ (n >> 15u), n * 2246822519u, n * 3266489917u);
	r ^= r >> 13u;
	r *= 1597334673u;
	return vec3(r >> 8u) / 8388607.5 - 1.0;
}

float noise(vec3 p) {
	ivec3 c = ivec3(floor(p));
	vec3 t = p - vec3(c);
	vec3 s = t * t * t * (t * (t * 6.0 - 15.0) + 10.0);
	float sum = 0.0;
	for (int k = 0; k < 8; k++) {
		ivec3 o = ivec3(k & 1, (k >> 1) & 1, k >> 2);
		vec3 w = mix(1.0 - s, s, vec3(o));
		sum += w.x * w.y * w.z * dot(hash(c + o), t - vec3(o));
	}
	return sum * 3.1;
}

float fbm(vec3 p, float scale, int octaves, float gain) {
	float sum = 0.0;
	float amp = 1.0;
	float norm = 0.0;
	p += push.seed * vec3(3.1, 7.7, 5.3);
	for (int k = 0; k < octaves; k++) {
		sum += amp * noise(p * scale + float(k) * 17.3);
		norm += amp * amp;
		amp *= gain;
		scale *= 2.03;
	}
	return sum / sqrt(norm);
}

vec3 sphere(vec2 uv) {
	float lon = (uv.x * 2.0 - 1.0) * PI;
	float lat = (0.5 - uv.y) * PI;
	return vec3(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon));
}

vec2 flat_uv(vec3 p) {
	return vec2(atan(p.z, p.x) / (2.0 * PI) + 0.5, 0.5 - asin(clamp(p.y, -1.0, 1.0)) / PI);
}

float away_from(vec3 p, vec3 spot) {
	return 2.0 * asin(clamp(length(p - spot) * 0.5, 0.0, 1.0));
}

float stream(vec3 p) {
	p = normalize(p);
	float psi = 0.050 * fbm(p, 2.1, 2, 0.35);
	for (int k = 0; k < push.whirls; k++) {
		vec4 at = whirl[k * 2];
		float far = away_from(p, at.xyz) / at.w;
		psi += whirl[k * 2 + 1].x * at.w * at.w * 0.5 * exp(-far * far);
	}
	return psi;
}

vec3 wind_at(vec3 p) {
	vec2 at = flat_uv(p) * vec2(WIND) - 0.5;
	ivec2 base = ivec2(floor(at));
	vec2 t = at - vec2(base);
	vec3 sum = vec3(0.0);
	for (int k = 0; k < 4; k++) {
		ivec2 o = ivec2(k & 1, k >> 1);
		ivec2 c = ivec2((base.x + o.x + WIND.x) % WIND.x, clamp(base.y + o.y, 0, WIND.y - 1));
		vec2 w = mix(1.0 - t, t, vec2(o));
		sum += wind[c.y * WIND.x + c.x].xyz * w.x * w.y;
	}
	return sum;
}

vec3 origin_at(vec2 uv) {
	vec2 at = uv * vec2(ORIGIN) - 0.5;
	ivec2 base = ivec2(floor(at));
	vec2 t = at - vec2(base);
	vec3 sum = vec3(0.0);
	for (int k = 0; k < 4; k++) {
		ivec2 o = ivec2(k & 1, k >> 1);
		ivec2 c = ivec2((base.x + o.x + ORIGIN.x) % ORIGIN.x, clamp(base.y + o.y, 0, ORIGIN.y - 1));
		vec2 w = mix(1.0 - t, t, vec2(o));
		sum += origin[c.y * ORIGIN.x + c.x].xyz * w.x * w.y;
	}
	return normalize(sum);
}

// Part de glace autour d'un point, sur quelques degrés.
float ice_near(vec3 p) {
	vec3 side = normalize(cross(p, abs(p.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	vec3 other = cross(p, side);
	float sum = 0.0;
	float all = 0.0;
	for (int k = 0; k < 25; k++) {
		float ring = k == 0 ? 0.0 : 0.018 * float(1 + (k - 1) / 8);
		float turn = float(k) * 0.785 + ring * 20.0;
		vec2 uv = flat_uv(normalize(p + (side * cos(turn) + other * sin(turn)) * ring));
		const ivec2 CELLS = ivec2(1344, 672);
		ivec2 c = clamp(ivec2(uv * vec2(CELLS)), ivec2(0), CELLS - 1);
		float w = exp(-ring * ring * 500.0);
		sum += (climate[c.y * CELLS.x + c.x] >> 24u) == 0u ? w : 0.0;
		all += w;
	}
	return sum / all;
}

void main() {
	ivec2 here = ivec2(gl_GlobalInvocationID.xy) + ivec2(0, push.first_row);
	if (push.mode == 0) {
		vec3 p = sphere((vec2(here) + 0.5) / vec2(WIND));
		const float E = 0.012;
		vec3 slope = vec3(stream(p + vec3(E, 0, 0)) - stream(p - vec3(E, 0, 0)),
				stream(p + vec3(0, E, 0)) - stream(p - vec3(0, E, 0)),
				stream(p + vec3(0, 0, E)) - stream(p - vec3(0, 0, E))) / (2.0 * E);
		vec3 flow = cross(slope, p);
		// Alizés vers l'ouest, vents d'ouest plus haut.
		float lat = asin(p.y);
		vec3 east = vec3(-p.z, 0.0, p.x) / max(length(p.xz), 0.08);
		flow += east * (0.16 * pow(sin(lat * 3.0), 2.0) - 0.05) * min(length(p.xz) * 4.0, 1.0);
		wind[here.y * WIND.x + here.x] = vec4(flow, 0.0);
	} else if (push.mode == 1) {
		// Remontée du temps : d'où vient l'air de chaque point.
		vec3 p = sphere((vec2(here) + 0.5) / vec2(ORIGIN));
		const int STEPS = 40;
		for (int k = 0; k < STEPS; k++) {
			vec3 half_way = normalize(p - wind_at(p) * (0.4 / float(STEPS)));
			p = normalize(p - wind_at(half_way) * (0.8 / float(STEPS)));
		}
		origin[here.y * ORIGIN.x + here.x] = vec4(p, 0.0);
	} else {
		vec2 uv = (vec2(here) + 0.5) / vec2(CLOUD);
		vec3 start = sphere(uv);
		vec3 p = origin_at(uv);
		// L'air trop étiré donne de longs traits droits : on les efface.
		vec2 e = 1.5 / vec2(ORIGIN);
		float round_lat = max(length(start.xz), 0.05);
		float pull = length(origin_at(uv + vec2(e.x, 0.0)) - origin_at(uv - vec2(e.x, 0.0)))
				/ (2.0 * e.x * 2.0 * PI * round_lat);
		pull = max(pull, length(origin_at(uv + vec2(0.0, e.y)) - origin_at(uv - vec2(0.0, e.y))) / (2.0 * e.y * PI));
		float calm = 1.0 - smoothstep(9.0, 22.0, pull);
		// Équateur, ceintures sèches, routes des dépressions.
		float lat = degrees(asin(start.y));
		float belt = 0.30 * exp(-pow((lat - 5.0) / 8.0, 2.0)) - 0.42 * exp(-pow((abs(lat) - 23.0) / 9.0, 2.0))
				+ 0.40 * exp(-pow((abs(lat) - 52.0) / 13.0, 2.0)) - 0.25 * smoothstep(70.0, 80.0, abs(lat));
		float open_sky = 0.55 * ice_near(start);
		for (int k = 0; k < push.homes; k++) {
			float far = away_from(start, home[k].xyz) / 0.16;
			open_sky = max(open_sky, 0.50 * exp(-far * far));
		}
		float veil = fbm(mix(p, start, 0.25), 8.0, 7, 0.60);
		float fine = fbm(mix(p, start, 0.75), 45.0, 5, 0.68);
		// Entre deux airs qui se frôlent, la carte aurait un bord droit et net : on l'y brouille.
		vec3 east_way = normalize(vec3(-start.z, 0.0, start.x) + vec3(1e-5));
		vec3 north_way = cross(start, east_way);
		const float REACH = 0.035;
		float split = max(length(origin_at(flat_uv(normalize(start + east_way * REACH)))
				- origin_at(flat_uv(normalize(start - east_way * REACH)))),
				length(origin_at(flat_uv(normalize(start + north_way * REACH)))
				- origin_at(flat_uv(normalize(start - north_way * REACH)))));
		float blur = smoothstep(3.0, 7.0, split / REACH) * 0.055;
		float found = 0.0;
		for (int k = 0; k < 16; k++) {
			float ring = blur * sqrt(float(k) / 15.0);
			float turn = float(k) * 2.4;
			vec3 from = origin_at(flat_uv(normalize(start + (east_way * cos(turn) + north_way * sin(turn)) * ring)));
			float shape = 0.85 * fbm(from, 2.4, 3, 0.5) + 0.42 * fbm(mix(from, start, 0.25), 8.0, 7, 0.60);
			shape += 0.22 * fine + 1.15 * belt - 0.25 - 1.7 * open_sky;
			found += 1.0 - exp(-max(shape, 0.0) * 1.05);
		}
		found *= calm / 16.0;
		// Petits cumulus épars, par bancs, sur les mers chaudes.
		float puffs = max(fbm(start, 120.0, 3, 0.55) - 0.9, 0.0) * 0.45;
		puffs *= clamp(noise(start * 5.0 + push.seed) * 0.9 - 0.15, 0.0, 1.0) * (1.0 - smoothstep(35.0, 50.0, abs(lat)));
		found = max(found, puffs * (1.0 - open_sky));
		for (int k = 0; k < push.whirls; k++) {
			if (whirl[k * 2 + 1].y > 0.0) {
				vec3 eye = whirl[k * 2].xyz;
				float far = away_from(start, eye) / whirl[k * 2].w;
				if (far > 3.0) {
					continue;
				}
				// Bras enroulés autour de l'œil, de plus en plus lâches vers le bord.
				vec3 east = normalize(vec3(-eye.z, 0.0, eye.x));
				float turn = atan(dot(start, cross(east, eye)), dot(start, east));
				float side = sign(whirl[k * 2 + 1].x);
				float arm = 0.5 + 0.5 * cos(2.0 * turn + side * 5.5 * log(far + 0.12) + 0.45 * fine + 0.9 * veil);
				float heart = exp(-far * far * 3.0);
				float disc = exp(-far * far * 0.55) * mix(smoothstep(0.15, 0.85, arm), 1.0, heart);
				found = max(found, 0.92 * disc * clamp(0.78 + 0.22 * fine, 0.0, 1.0));
				found *= 1.0 - 0.85 * exp(-far * far * 110.0);
			}
		}
		cloud[here.y * CLOUD.x + here.x] = clamp(found, 0.0, 1.0);
	}
}
"""

## La carte des nuages, une fois finie : opacité de 0 à 1, longitude et latitude à plat.
var picture: ImageTexture

var _task := -1


func started() -> bool:
	return _task >= 0 or picture != null


## `climate`, `ground` : couches 1 et 2 de la carte ; `homes` : longitude et latitude des lieux (degrés).
func start(world_seed: int, climate: PackedByteArray, ground: PackedByteArray, homes: PackedVector2Array) -> void:
	_task = WorkerThreadPool.add_task(_bake.bind(world_seed, climate, ground, homes))


func done() -> bool:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		stop()
	return _task < 0


func stop() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


static func _way(lon: float, lat: float) -> Vector3:
	var a := deg_to_rad(lon)
	var b := deg_to_rad(lat)
	return Vector3(cos(b) * cos(a), sin(b), cos(b) * sin(a))


## Dépressions sur les routes du mauvais temps, cyclones sur les mers chaudes, loin des lieux de naissance.
func _whirls(world_seed: int, ground: PackedByteArray, homes: PackedVector2Array) -> PackedFloat32Array:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash([world_seed, "weather"])
	var spots: Array[Vector3] = []
	var out := PackedFloat32Array()
	for k in LOWS + STORMS:
		var storm := k >= LOWS
		for _try in 60:
			var south := dice.randf() < 0.5
			var lon := dice.randf_range(-180.0, 180.0)
			var lat := dice.randf_range(12.0, 26.0) if storm else dice.randf_range(34.0, 62.0)
			var wide := dice.randf_range(4.5, 6.0) if storm else dice.randf_range(8.0, 15.0)
			var turn := dice.randf_range(3.0, 4.0) if storm else dice.randf_range(3.5, 5.5)
			if south:
				lat = -lat
			var way := _way(lon, lat)
			var cell := Vector2i(int((lon + 180.0) / 360.0 * CELLS.x), int((90.0 - lat) / 180.0 * CELLS.y))
			if storm and ground[(cell.y * CELLS.x + cell.x % CELLS.x) * 4] != 1:
				continue
			var gap := 0.30 if storm else 0.36
			if spots.any(func(other: Vector3) -> bool: return other.distance_to(way) < gap):
				continue
			if storm and Array(homes).any(func(home: Vector2) -> bool: return _way(home.x, home.y).distance_to(way) < 0.22):
				continue
			spots.append(way)
			var side := 1.0 if south else -1.0
			out.append_array([way.x, way.y, way.z, deg_to_rad(wide), turn * side, 1.0 if storm else 0.0, 0.0, 0.0])
			break
	return out


func _bake(world_seed: int, climate: PackedByteArray, ground: PackedByteArray, homes: PackedVector2Array) -> void:
	var device := RenderingServer.create_local_rendering_device()
	if device == null:
		return
	var source := RDShaderSource.new()
	source.source_compute = SOURCE
	var spirv := device.shader_compile_spirv_from_source(source)
	if spirv.compile_error_compute != "":
		push_error("GLOBE: the weather does not compile: " + spirv.compile_error_compute)
		device.free()
		return
	var shader := device.shader_create_from_spirv(spirv)
	var pipeline := device.compute_pipeline_create(shader)
	var whirls := _whirls(world_seed, ground, homes)
	var ways := PackedFloat32Array()
	for home in homes:
		var way := _way(home.x, home.y)
		ways.append_array([way.x, way.y, way.z, 0.0])
	var buffers: Array[RID] = [
		device.storage_buffer_create(climate.size(), climate),
		device.storage_buffer_create(whirls.size() * 4, whirls.to_byte_array()),
		device.storage_buffer_create(ways.size() * 4, ways.to_byte_array()),
		device.storage_buffer_create(1024 * 512 * 16),
		device.storage_buffer_create(2048 * 1024 * 16),
		device.storage_buffer_create(SIZE.x * SIZE.y * 4),
	]
	var uniforms: Array[RDUniform] = []
	for k in buffers.size():
		var one := RDUniform.new()
		one.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
		one.binding = k
		one.add_id(buffers[k])
		uniforms.append(one)
	var bound := device.uniform_set_create(uniforms, shader, 0)
	var push := PackedByteArray()
	push.resize(32)
	push.encode_s32(8, whirls.size() / 8)
	push.encode_s32(12, homes.size())
	push.encode_float(16, fposmod(world_seed * 0.6180339, 1.0) * 40.0)
	for mode in 3:
		var size: Vector2i = [Vector2i(1024, 512), Vector2i(2048, 1024), SIZE][mode]
		# Par bandes : une soumission trop longue bloquerait l'image.
		for row in range(0, size.y, 128):
			push.encode_s32(0, mode)
			push.encode_s32(4, row)
			var list := device.compute_list_begin()
			device.compute_list_bind_compute_pipeline(list, pipeline)
			device.compute_list_bind_uniform_set(list, bound, 0)
			device.compute_list_set_push_constant(list, push, push.size())
			device.compute_list_dispatch(list, size.x / 8, 16, 1)
			device.compute_list_end()
			device.submit()
			device.sync()
	var made := Image.create_from_data(SIZE.x, SIZE.y, false, Image.FORMAT_RF, device.buffer_get_data(buffers[5]))
	made.convert(Image.FORMAT_L8)
	made.generate_mipmaps()
	picture = ImageTexture.create_from_image(made)
	for one: RID in [bound, pipeline, shader] + buffers:
		device.free_rid(one)
	device.free()
