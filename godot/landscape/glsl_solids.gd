extends RefCounted
## Champs de distance des rochers (0) et des vestiges : dalle (1), poutre (2), pan de mur (3).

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

float rock(vec3 q) {
	q += 0.12 * vec3(fbm(q * 1.3, 3), fbm(q * 1.3 + 7.0, 3), fbm(q * 1.3 + 13.0, 3));
	float d = length(q / vec3(1.0, 0.72, 0.85)) * 0.85 - 0.86;
	for (int i = 0; i < 13; i++) d = smax(d, dot(q, dir(i)) - 0.42 - 0.34 * hash(ivec3(i, 3, 3)), 0.07);
	float strata = q.y * 7.0 + fbm(q * 1.5, 3) * 2.0;
	d += 0.022 * abs(fract(strata) * 2.0 - 1.0) + 0.09 * fbm(q * 2.6, 5);
	float crack = abs(fbm(q * 1.4 + 31.0, 3));
	return d + 0.05 * (1.0 - smoothstep(0.0, 0.05, crack));
}

float worn(vec3 q, float d) {
	float spall = fbm(q * 1.9 + 4.0, 4);
	d += 0.035 * smoothstep(0.20, 0.27, spall) + 0.014 * fbm(q * 7.0, 4);
	return d;
}

float slab(vec3 q) {
	float d = box(q, vec3(2.1, 0.17, 1.45)) - 0.015;
	vec2 e = q.xz + 0.28 * vec2(fbm(vec3(q.xz * 1.6, 0.3), 5), fbm(vec3(q.xz * 1.6, 8.3), 5));
	d = max(d, dot(e, normalize(vec2(0.85, 0.5))) - 1.55);
	d = max(d, dot(e, normalize(vec2(-0.7, 0.7))) - 1.62);
	d = max(d, dot(e, normalize(vec2(-0.3, -1.0))) - 1.28);
	// Deux fractures qui traversent, et un réseau plus fin en surface.
	float f1 = abs(e.x * 0.8 + e.y * 0.35 + 0.25 + 0.25 * fbm(vec3(q.xz * 2.2, 5.0), 4)) - 0.025 - 0.02 * noise(q * 3.0);
	float f2 = abs(e.y * 0.9 - e.x * 0.3 - 0.2 + 0.3 * fbm(vec3(q.xz * 1.8, 15.0), 4)) - 0.018;
	if (e.x * 0.8 + e.y * 0.35 + 0.25 < 0.0) f2 = 1.0;
	d = smax(d, -f1, 0.05); d = smax(d, -f2, 0.04);
	float fine = abs(fbm(vec3(q.xz * 1.7, 25.0), 4)) * 0.6;
	d += 0.035 * (1.0 - smoothstep(0.0, 0.03, fine)) * smoothstep(0.0, 0.1, q.y);
	return worn(q, d);
}

float beam(vec3 q) {
	q.y += 0.018 * q.x * q.x; q.z += 0.03 * sin(q.x * 1.3);
	float eat = fbm(vec3(q.x * 2.4, q.y * 5.0, 1.0), 4);
	float t = 0.018 + 0.006 * noise(q * vec3(5.0, 14.0, 14.0));
	float d = box(q, vec3(2.05, 0.2, t));
	float lip = 0.13 - 0.07 * smoothstep(0.1, 0.5, fbm(vec3(q.x * 2.1, sign(q.y) * 4.0, sign(q.z) * 3.0), 4));
	d = min(d, box(vec3(q.x, abs(q.y) - 0.2, q.z), vec3(2.05, t, lip)));
	d = max(d, 0.10 * (eat - 0.24) * (1.0 - smoothstep(0.12, 0.17, abs(q.y))) * 4.0);
	d = max(d, abs(q.x + 0.2 * fbm(vec3(q.yz * 6.0, 2.0), 3)) - 1.93);
	return d + 0.004 * fbm(q * 16.0, 3);
}

float wall(vec3 q) {
	float d = box(q, vec3(2.3, 1.5, 0.15)) - 0.01;
	float top = 0.75 - 0.42 * q.x + 0.75 * fbm(vec3(q.x * 1.2, 0.0, 3.0), 5) + 0.12 * step(0.4, fract(q.x * 1.3)) + 0.05 * noise(q * 9.0);
	d = max(d, (q.y - top) * 0.7);
	float hole = box(q - vec3(-0.75, 0.1, 0.0), vec3(0.42, 0.55, 0.6)) - 0.02 + 0.18 * fbm(q * 2.2 + 9.0, 4);
	d = smax(d, -hole, 0.05);
	d = max(d, (abs(q.x + 0.35 * fbm(vec3(q.y * 1.4, 4.0, 1.0), 4)) - 2.05) * 0.8);
	float crack = abs(fbm(vec3(q.xy * 0.9, 45.0), 4)) * 0.8;
	d += 0.05 * (1.0 - smoothstep(0.0, 0.03, crack));
	return worn(q, d);
}

void main() {
	ivec3 c = ivec3(gl_GlobalInvocationID);
	if (any(greaterThanEqual(c, p.dims))) return;
	vec3 q = (vec3(c) - vec3(p.dims - 1) * 0.5) * p.cell;
	float d = p.kind == 0 ? rock(q) : p.kind == 1 ? slab(q) : p.kind == 2 ? beam(q) : wall(q);
	field[(c.z * p.dims.y + c.y) * p.dims.x + c.x] = d;
}
"""
