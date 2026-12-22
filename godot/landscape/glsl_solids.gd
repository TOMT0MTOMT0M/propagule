extends RefCounted
## Champs de distance des rochers (0) et des vestiges en béton : dalle (1), massif où un profilé a laissé
## son empreinte (2), pan de mur (3). L'acier lui-même a disparu.

const SOURCE := """#version 450
layout(local_size_x = 4, local_size_y = 4, local_size_z = 4) in;
layout(set = 0, binding = 0, std430) restrict writeonly buffer Field { float field[]; };
layout(push_constant, std430) uniform Params { ivec3 dims; int kind; vec3 cell; float seed; } p;

uint pcg(uint v) { uint s = v * 747796405u + 2891336453u; uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u; return (w >> 22u) ^ w; }
float hash(ivec3 c) { return float(pcg(uint(c.x) + pcg(uint(c.y) + pcg(uint(c.z) + uint(p.seed * 131.0))))) / 4294967295.0; }
float noise(vec3 x) {
	ivec3 i = ivec3(floor(x)); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	float v = 0.0;
	for (int k = 0; k < 8; k++) {
		ivec3 o = ivec3(k & 1, (k >> 1) & 1, k >> 2);
		vec3 w = mix(1.0 - f, f, vec3(o));
		v += hash(i + o) * w.x * w.y * w.z;
	}
	return v * 2.0 - 1.0;
}
float fbm(vec3 x, int n) { float s = 0.0, w = 0.5; for (int i = 0; i < n; i++) { s += w * noise(x); x = x * 2.03 + 11.7; w *= 0.5; } return s; }
float smax(float a, float b, float k) { float h = max(k - abs(a - b), 0.0) / k; return max(a, b) + h * h * k * 0.25; }
float box(vec3 q, vec3 b) { vec3 d = abs(q) - b; return length(max(d, 0.0)) + min(max(d.x, max(d.y, d.z)), 0.0); }
vec3 dir(int i) {
	float z = hash(ivec3(i, 5, 1)) * 2.0 - 1.0, t = hash(ivec3(i, 9, 2)) * 6.2831853, r = sqrt(1.0 - z * z);
	return vec3(r * cos(t), z, r * sin(t));
}

// Bloc tombé puis usé : arêtes émoussées, base plate qui s'élargit, à peine litée.
float rock(vec3 q) {
	q += 0.11 * vec3(fbm(q * 1.2, 3), fbm(q * 1.2 + 7.0, 3), fbm(q * 1.2 + 13.0, 3));
	// La jupe : le pied s'évase et s'enfonce, il ne rentre pas sous le bloc.
	q.xz /= 1.0 + 0.30 * smoothstep(0.10, -0.55, q.y);
	float d = length(q / vec3(1.0, 0.72, 0.85)) * 0.85 - 0.84;
	for (int i = 0; i < 10; i++) d = smax(d, dot(q, dir(i)) - 0.46 - 0.34 * hash(ivec3(i, 3, 3)), 0.2);
	d = smax(d, -q.y - 0.50, 0.04);
	float strata = q.y * 6.0 + fbm(q * 1.5, 3) * 2.0;
	d += 0.010 * abs(fract(strata) * 2.0 - 1.0) + 0.075 * fbm(q * 2.3, 4) + 0.008 * fbm(q * 9.0, 2);
	float crack = abs(fbm(q * 1.4 + 31.0, 3));
	return d + 0.022 * (1.0 - smoothstep(0.0, 0.07, crack));
}

// Galet roulé : un ellipsoïde aplati, à peine cabossé.
float pebble(vec3 q) {
	q += 0.10 * vec3(fbm(q * 1.1, 2), fbm(q * 1.1 + 7.0, 2), fbm(q * 1.1 + 13.0, 2));
	vec3 r = vec3(0.92, 0.55, 0.74);
	float k0 = length(q / r), k1 = length(q / (r * r));
	float d = k0 * (k0 - 1.0) / max(k1, 1e-4);
	for (int i = 0; i < 4; i++) d = smax(d, dot(q, dir(i)) - 0.55 - 0.3 * hash(ivec3(i, 3, 3)), 0.28);
	return d + 0.012 * fbm(q * 5.0, 3);
}

// Cassure du béton : chaque éclat est un plan incliné au hasard, les arêtes tombent aux limites des cellules.
float chips(vec3 q, float size) {
	vec3 x = q / size; ivec3 i = ivec3(floor(x)); vec3 f = fract(x); float best = 9.0; ivec3 id = i; vec3 off = vec3(0.0);
	for (int k = 0; k < 27; k++) {
		ivec3 o = ivec3(k % 3, (k / 3) % 3, k / 9) - 1, c = i + o; vec3 r = vec3(o) + vec3(hash(c), hash(c + 31), hash(c + 67)) - f;
		float d = dot(r, r); if (d < best) { best = d; id = c; off = r; }
	}
	vec3 n = vec3(hash(id + 101), hash(id + 131), hash(id + 171)) * 2.0 - 1.0;
	return (dot(-off, n) * 0.8 + (hash(id + 201) - 0.5) * 0.9) * size;
}
float shatter(vec3 q) { return chips(q, 0.55) * 0.55 + chips(q + 5.0, 0.21) * 0.4 + chips(q + 9.0, 0.085) * 0.3; }

float worn(vec3 q, float d) {
	float spall = fbm(q * 1.5 + 4.0, 3) + chips(q, 0.16) * 0.8;
	d += 0.042 * step(0.23, spall) * smoothstep(0.20, 0.30, spall);
	return d + 0.004 * fbm(q * 11.0, 3);
}
float bars(vec2 a, float step_) { return length(vec2(abs(fract(a.x / step_) - 0.5) * step_, a.y)) - 0.015; }

float slab(vec3 q) {
	float d = box(q, vec3(2.1, 0.17, 1.45)); float jag = shatter(q * vec3(1.0, 0.7, 1.0));
	d = max(d, dot(q.xz, normalize(vec2(0.85, 0.5))) - 1.50 + jag * 0.8);
	d = max(d, dot(q.xz, normalize(vec2(-0.7, 0.7))) - 1.55 + jag * 0.8);
	d = max(d, dot(q.xz, normalize(vec2(-0.3, -1.0))) - 1.20 + jag * 0.8);
	float f1 = abs(q.x * 0.8 + q.z * 0.35 + 0.25 + 0.5 * jag + 0.18 * fbm(vec3(q.xz * 1.7, 5.0), 3)) - 0.022;
	float f2 = abs(q.z * 0.9 - q.x * 0.3 - 0.2 + 0.5 * jag) - 0.014;
	if (q.x * 0.8 + q.z * 0.35 + 0.25 + 0.5 * jag < 0.0) f2 = 1.0;
	d = max(d, -f1); d = max(d, -f2);
	d = worn(q, d);
	return max(d, -min(bars(q.xy, 0.42), bars(vec2(q.z, q.y - 0.02), 0.42)));
}

float footing(vec3 q) {
	float jag = shatter(q);
	float d = box(q, vec3(1.45, 0.42, 0.42));
	d = max(d, q.y * 0.9 + q.x * 0.22 - 0.33 + jag * 0.28);
	d = max(d, abs(q.x + 0.15 * q.z) - 1.18 + jag * 0.35);
	d = max(d, q.z * 0.8 + q.y * 0.55 - 0.44 + jag * 0.2);
	d = worn(q, d);
	// Le profilé noyé dans la masse : son vide en double T, ouvert sur le dessus.
	vec3 v = q; v.y -= 0.16; v.yz += 0.006 * vec2(fbm(q * 6.0, 3), fbm(q * 6.0 + 3.0, 3));
	float gone = min(box(v, vec3(3.0, 0.20, 0.030)), box(vec3(v.x, abs(v.y) - 0.20, v.z), vec3(3.0, 0.030, 0.13)));
	return max(d, -gone);
}

float wall(vec3 q) {
	float jag = shatter(q * vec3(1.0, 1.0, 0.6));
	float d = box(q, vec3(2.3, 1.5, 0.17));
	float top = 0.72 - 0.30 * q.x + 0.35 * fbm(vec3(q.x * 0.9, 0.0, 3.0), 3);
	d = max(d, (q.y - top + jag * 1.1) * 0.75);
	// Baie d'origine : deux bords droits, le linteau est tombé.
	float bay = box(q - vec3(0.55, 1.0, 0.0), vec3(0.52, 1.05, 0.6)) + jag * 0.12;
	d = max(d, -bay);
	d = max(d, (abs(q.x) - 1.95 + jag * 0.9) * 0.85);
	float crack = abs(q.x + 0.75 + q.y * 0.35 + jag * 0.35) - 0.012;
	d = max(d, -crack);
	d = worn(q, d);
	return max(d, -min(bars(q.xz, 0.46), bars(vec2(q.y, q.z - 0.02), 0.50)));
}

void main() {
	ivec3 c = ivec3(gl_GlobalInvocationID);
	if (any(greaterThanEqual(c, p.dims))) return;
	vec3 q = (vec3(c) - vec3(p.dims - 1) * 0.5) * p.cell;
	float d = p.kind == 0 ? rock(q) : p.kind == 1 ? slab(q) : p.kind == 2 ? footing(q) : p.kind == 3 ? wall(q) : pebble(q);
	field[(c.z * p.dims.y + c.y) * p.dims.x + c.x] = d;
}
"""
