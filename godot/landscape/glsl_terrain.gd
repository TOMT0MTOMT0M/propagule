extends RefCounted
## Relief : bruit de départ, puis incision par les cours d'eau (loi de puissance, schéma implicite),
## éboulement au-delà d'une pente limite et fluage des versants. Écrit pour PROPAGULE.
## `river_x`, `river_half` et `water_y` ont leur double en GDScript dans `ground.gd`.

const Place := preload("place.gd")


static func source() -> String:
	var meander: Vector3 = Place.get_value("meander")
	var width: Vector2 = Place.get_value("width")
	var lake: Vector2 = Place.get_value("round")
	var noise: Vector2 = Place.get_value("noise")
	var lines := "#version 450\n"
	lines += "const vec3 MEANDER = vec3(%f, %f, %f);\n" % [meander.x, meander.y, meander.z]
	lines += "const vec2 WIDTH = vec2(%f, %f);\n" % [width.x, width.y]
	lines += "const vec2 LAKE = vec2(%f, %f);\n" % [lake.x, lake.y]
	lines += "const vec2 SEED = vec2(%f, %f);\n" % [noise.x, noise.y]
	for key: String in ["open_down", "open_up", "peaks", "open", "hills", "cut", "beach", "terrace", "pools", "bare", "bed", "shape"]:
		lines += "const float S_%s = %f;\n" % [key.to_upper(), Place.get_value(key)]
	return lines + SOURCE


const SOURCE := """
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, std430) restrict buffer Src { vec4 a[]; };
layout(set = 0, binding = 1, std430) restrict buffer Dst { vec4 b[]; };
layout(set = 0, binding = 2, std430) restrict readonly buffer Guide { vec4 guide[]; };
layout(set = 0, binding = 3, std430) restrict buffer Extra { vec4 extra[]; };
layout(push_constant, std430) uniform Params {
	int mode; int res; float size; int guide_res; float guide_size; float k; float uplift; float pad;
} p;

const ivec2 OFF[8] = ivec2[8](ivec2(1,0), ivec2(1,1), ivec2(0,1), ivec2(-1,1), ivec2(-1,0), ivec2(-1,-1), ivec2(0,-1), ivec2(1,-1));

uint pcg(uint v) { uint s = v * 747796405u + 2891336453u; uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u; return (w >> 22u) ^ w; }
float hash(ivec2 c) { return float(pcg(uint(c.x) + pcg(uint(c.y)))) / 4294967295.0; }
vec2 grad(ivec2 c) { float t = hash(c) * 6.2831853; return vec2(cos(t), sin(t)); }
float noise(vec2 x) {
	ivec2 i = ivec2(floor(x)); vec2 f = fract(x);
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return 1.5 * mix(mix(dot(grad(i), f), dot(grad(i + ivec2(1,0)), f - vec2(1,0)), u.x),
		mix(dot(grad(i + ivec2(0,1)), f - vec2(0,1)), dot(grad(i + ivec2(1,1)), f - vec2(1,1)), u.x), u.y);
}
float fbm(vec2 x, int n) {
	float s = 0.0, w = 0.5;
	for (int i = 0; i < n; i++) { s += w * noise(x); x = mat2(1.6, 1.2, -1.2, 1.6) * x + 17.3; w *= 0.5; }
	return s;
}
float river_x(float z) { return MEANDER.x * sin(z * 0.0023) + MEANDER.y * sin(z * 0.023 + 0.6) + MEANDER.z * sin(z * 0.057 + 1.7); }
float river_half(float z) {
	float h = WIDTH.x + WIDTH.y * sin(z * 0.041) + S_OPEN_DOWN * smoothstep(16.0, 60.0, z) + S_OPEN_UP * (1.0 - smoothstep(-128.0, -84.0, z));
	return max(h, sqrt(max(LAKE.x * LAKE.x - (z - LAKE.y) * (z - LAKE.y), 0.0)));
}
// Gradins : des replats et des ressauts, comme une roche qui casse par bancs.
float terraced(float h) {
	if (S_TERRACE <= 0.0) return h;
	float s = h / S_TERRACE;
	return (floor(s) + smoothstep(0.62, 0.96, fract(s))) * S_TERRACE;
}
float water_y(float z) { return 0.003 * z; }
int id(ivec2 c) { c = clamp(c, ivec2(0), ivec2(p.res - 1)); return c.y * p.res + c.x; }
vec2 world(ivec2 c) { return (vec2(c) + 0.5) / float(p.res) * p.size - p.size * 0.5; }

vec4 cubic(float t) {
	vec4 n = vec4(1.0, 2.0, 3.0, 4.0) - t; vec4 s = n * n * n;
	float x = s.x, y = s.y - 4.0 * s.x, z = s.z - 4.0 * s.y + 6.0 * s.x;
	return vec4(x, y, z, 6.0 - x - y - z) / 6.0;
}
float guide_height(vec2 w) {
	vec2 g = (w / p.guide_size + 0.5) * float(p.guide_res) - 0.5;
	ivec2 i = ivec2(floor(g)); vec4 cx = cubic(fract(g.x)), cy = cubic(fract(g.y));
	float h = 0.0;
	for (int y = 0; y < 4; y++) for (int x = 0; x < 4; x++) {
		ivec2 c = clamp(i + ivec2(x - 1, y - 1), ivec2(0), ivec2(p.guide_res - 1));
		h += guide[c.y * p.guide_res + c.x].x * cx[x] * cy[y];
	}
	return h;
}

// La forme propre au lieu, en mètres ajoutés loin de l'eau (`d` : distance à la rive).
float shaped(vec2 w, float d) {
	if (S_SHAPE == 1.0) {
		// Buttes à gradins francs et falaises.
		float n = fbm(w * 0.017 + SEED * 3.0, 4);
		n += fbm(w * 0.11, 3) * 0.035;
		return (smoothstep(0.0, 0.018, n) * 8.0 + smoothstep(0.13, 0.142, n) * 7.0 + smoothstep(0.25, 0.26, n) * 5.0) * smoothstep(17.0, 26.0, d) * (1.0 + fbm(w * 0.3, 3) * 0.12);
	}
	if (S_SHAPE == 2.0) {
		// Fjord : deux parois abruptes serrent l'eau.
		float wall = smoothstep(26.0, 50.0, d + fbm(w * 0.028 + SEED, 4) * 22.0);
		return wall * (30.0 + fbm(w * 0.02, 4) * 18.0 + abs(fbm(w * 0.09 + 3.0, 3)) * 9.0);
	}
	if (S_SHAPE == 3.0) {
		// Rift : des versants qui montent haut, ravinés.
		float side = smoothstep(34.0, 120.0, d + fbm(w * 0.02 + SEED, 3) * 26.0);
		return side * side * (52.0 + fbm(w * 0.05, 4) * 16.0);
	}
	if (S_SHAPE == 4.0) {
		// Roches moutonnées : des dos ronds usés par la glace.
		return pow(smoothstep(-0.02, 0.30, fbm(w * 0.030 + SEED * 2.0, 2)), 1.6) * 8.5 * smoothstep(8.0, 24.0, d) * (1.0 + fbm(w * 0.13, 4) * 0.7);
	}
	if (S_SHAPE == 5.0) {
		// Dunes en bourrelets parallèles.
		float crest = 1.0 - abs(sin(dot(w, vec2(0.11, 0.065)) + fbm(w * 0.025 + SEED, 3) * 7.0));
		return crest * crest * 3.6 * smoothstep(8.0, 24.0, d);
	}
	if (S_SHAPE == 6.0) {
		// L'ourlet d'un cratère, parfaitement rond.
		float r = length(w - vec2(river_x(LAKE.y), LAKE.y));
		return 17.0 * exp(-pow((r - LAKE.x - 108.0) / 22.0, 2.0)) * (1.0 + fbm(w * 0.06, 4) * 0.45);
	}
	if (S_SHAPE == 7.0) {
		// Tertres rectangulaires : les quartiers ensevelis.
		vec2 cell = abs(fract(w / 27.0 + fbm(w * 0.01, 2) * 0.12) - 0.5);
		float block = smoothstep(0.36, 0.27, max(cell.x, cell.y));
		return block * 2.6 * step(0.42, hash(ivec2(floor(w / 27.0)))) * smoothstep(9.0, 20.0, d);
	}
	return 0.0;
}

void init_macro(ivec2 c) {
	vec2 w = world(c);
	float d = abs(w.x - river_x(w.y)) - 9.0;
	float warp = fbm(w * 0.0011 + SEED + 3.0, 4);
	float env = smoothstep(30.0, S_OPEN, d + warp * min(500.0, S_OPEN * 0.4));
	float ridge = 1.0 - abs(fbm(w * 0.0009 + SEED + warp * 0.7, 6)) * 2.2;
	float h = water_y(w.y) + 2.2 + env * (150.0 * ridge + 130.0 * env) * S_PEAKS + fbm(w * 0.012 + SEED, 5) * mix(2.0, 26.0, env) * S_HILLS;
	h = water_y(w.y) + terraced(h - water_y(w.y)) + shaped(w, d);
	float fixed_cell = 0.0;
	if (d < 0.0) { h = water_y(w.y) - 1.6; fixed_cell = 1.0; }
	b[id(c)] = vec4(h, 0.0, -1.0, fixed_cell > 0.5 ? -1.0 : env * (0.6 + 0.8 * clamp(0.5 + fbm(w * 0.0006 + 9.0, 3), 0.0, 1.0)));
}

void init_near(ivec2 c) {
	vec2 w = world(c);
	float side = sign(w.x - river_x(w.y));
	vec2 q = w + SEED * 7.0;
	float e = abs(w.x - river_x(w.y)) - river_half(w.y) + fbm(q * 0.13, 4) * 2.4;
	// Une rive est rongée (talus raide), l'autre s'étale en grève, et cela alterne.
	float steep = smoothstep(-0.25, 0.35, side * sin(w.y * 0.023 + 0.6) + fbm(q * 0.03 + 40.0, 3) * 0.7);
	float bed = -S_BED * smoothstep(0.4, -4.5, e) + fbm(q * 0.35, 4) * 0.35;
	float beach = S_BEACH * e + 0.9 * smoothstep(5.0, 13.0, e);
	float cut = S_CUT * smoothstep(0.0, 2.6, e) + 0.03 * e;
	float rise = smoothstep(4.0, 34.0, e) * (fbm(q * 0.022 + 7.0, 5) * 6.5 + 1.0) * S_HILLS;
	rise = mix(rise, terraced(rise), smoothstep(10.0, 18.0, e));
	float land = mix(beach, cut, steep) + rise + smoothstep(1.0, 8.0, e) * fbm(q * 0.14 + 2.0, 4) * 0.9 * min(S_HILLS + 0.25, 1.0);
	// Trous d'eau d'un delta : le sol passe sous la nappe par taches.
	float hollow = smoothstep(0.04, 0.20, fbm(q * 0.052 + 91.0, 4)) * smoothstep(3.0, 9.0, e) * S_POOLS;
	land = mix(land, -0.42 + fbm(q * 0.4, 3) * 0.2, hollow);
	float h = water_y(w.y) + (e < 0.0 ? bed : land);
	h = mix(h, guide_height(w) + fbm(q * 0.05, 5) * 3.0 * S_HILLS, smoothstep(40.0, 130.0, e));
	b[id(c)] = vec4(h, 0.0, -1.0, e < -0.5 ? -1.0 : 0.0);
}

void erode(ivec2 c) {
	float dx = p.size / float(p.res);
	vec4 s = a[id(c)];
	float h = s.x, best = 0.0, low = 1e9, hr = h, dr = dx, area = dx * dx, mean = 0.0;
	int rec = -1;
	for (int k = 0; k < 8; k++) {
		ivec2 n = c + OFF[k];
		if (any(lessThan(n, ivec2(0))) || any(greaterThanEqual(n, ivec2(p.res)))) { mean += h; continue; }
		vec4 q = a[id(n)];
		float dist = dx * ((k & 1) == 1 ? 1.41421356 : 1.0);
		// Un peu de hasard dans le choix du receveur : sinon les ravines suivent la grille.
		float slope = (h - q.x) / dist * (0.7 + 0.6 * hash(c * 8 + ivec2(k, 91)));
		if (slope > best) { best = slope; rec = k; hr = q.x; dr = dist; }
		if (int(q.z) == ((k + 4) & 7)) area += q.y;
		low = min(low, q.x); mean += q.x;
	}
	mean /= 8.0;
	area = min(area, p.size * p.size);
	bool edge = c.x == 0 || c.y == 0 || c.x == p.res - 1 || c.y == p.res - 1;
	if (!edge && s.w >= 0.0) {
		h += p.uplift * s.w;
		if (rec >= 0) {
			float cc = p.k * sqrt(area) / dr;
			h = (h + cc * hr) / (1.0 + cc);
			vec2 w = world(c);
			float limit = p.uplift > 0.0 ? 0.75 + 0.55 * clamp(0.5 + fbm(w * 0.004, 4) * 1.4, 0.0, 1.0) : 1.35;
			h = min(h, hr + dr * limit);
		} else {
			h = max(h, low + dx * 0.002);
		}
		h += (mean - h) * (p.uplift > 0.0 ? 0.012 : 0.02);
	}
	b[id(c)] = vec4(h, area, float(rec), s.w);
}

void settle(ivec2 c) {
	vec4 s = a[id(c)];
	vec2 w = world(c);
	float h = s.x;
	if (p.uplift <= 0.0) {
		float above = smoothstep(-0.2, 0.8, h - water_y(w.y));
		h += above * (fbm(w * 0.9, 4) * 0.16 + max(0.0, fbm(w * 2.3 + 5.0, 2)) * 0.16) + (1.0 - above) * fbm(w * 1.4, 3) * 0.12;
		// Le guide (grande carte) porte déjà la forme : on ne l'ajoute qu'à la part proche.
		float e = abs(w.x - river_x(w.y)) - river_half(w.y);
		h += shaped(w, e) * (1.0 - smoothstep(40.0, 130.0, e)) * above;
		vec2 m = p.size * 0.5 - abs(w);
		h = mix(guide_height(w), h, smoothstep(2.0, 42.0, min(m.x, m.y)));
	}
	b[id(c)] = vec4(h, s.y, s.z, s.w);
}

void derive(ivec2 c) {
	float dx = p.size / float(p.res);
	vec4 s = a[id(c)];
	vec2 w = world(c);
	vec2 g = vec2(a[id(c + ivec2(1,0))].x - a[id(c - ivec2(1,0))].x, a[id(c + ivec2(0,1))].x - a[id(c - ivec2(0,1))].x) / (2.0 * dx);
	float occ = 0.0, wide = 0.0;
	for (int k = 0; k < 8; k++) {
		float horizon = 0.0, r = 1.0;
		for (int i = 0; i < 9; i++) {
			ivec2 n = c + ivec2(round(vec2(OFF[k]) * r));
			float dist = length(vec2(OFF[k])) * round(r) * dx;
			float dh = a[id(n)].x - s.x;
			horizon = max(horizon, dh / sqrt(dh * dh + dist * dist));
			if (i == 5) wide += dh / dist;
			r *= 1.65;
		}
		occ += horizon;
	}
	float ao = clamp(1.0 - occ / 8.0, 0.0, 1.0);
	float flow = clamp(log(max(s.y, 1.0)) / log(p.uplift > 0.0 ? 4e6 : 6e3), 0.0, 1.0);
	float over = s.x - water_y(w.y);
	float moist = 0.75 * exp(-max(over, 0.0) / 1.6) + 0.35 * flow + clamp(wide / 8.0, -0.3, 0.5) * 0.9 + fbm(w * 0.045 + 21.0, 4) * 0.7 + 0.12;
	float slope = length(g);
	float rock = smoothstep(0.62, 1.05, slope + fbm(w * 0.21, 4) * 0.45);
	rock = max(rock, S_BARE * smoothstep(-0.05, 0.22, fbm(w * 0.075 + SEED, 4)) * smoothstep(0.1, 0.8, over));
	b[id(c)] = vec4(s.x, clamp(moist, 0.0, 1.0), flow, rock);
	extra[id(c)] = vec4(g, ao, clamp(0.5 + fbm(w * 0.06 + 70.0, 4) * 1.5, 0.0, 1.0));
}

void main() {
	ivec2 c = ivec2(gl_GlobalInvocationID.xy);
	if (c.x >= p.res || c.y >= p.res) return;
	if (p.mode == 0) init_macro(c);
	else if (p.mode == 1) init_near(c);
	else if (p.mode == 2) erode(c);
	else if (p.mode == 3) settle(c);
	else derive(c);
}
"""
