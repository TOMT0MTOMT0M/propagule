extends RefCounted
## Matières répétables (0 à 8) et découpes végétales (16 à 21), entièrement calculées.
## 0 litière, 1 mousse, 2 roche, 3 galets, 4 limon, 5 béton, 6 rouille, 7 écorce, 8 rides d'eau.
## 16 fronde, 17 rameau feuillu, 18 lierre, 19 conifère lointain, 20 feuillu lointain, 21 trèfle.

const SOURCE := """#version 450
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, std430) restrict writeonly buffer Color { uint color[]; };
layout(set = 0, binding = 1, std430) restrict writeonly buffer Detail { uint detail[]; };
layout(push_constant, std430) uniform Params { int kind; int res; int pad0; int pad1; } p;

uint pcg(uint v) { uint s = v * 747796405u + 2891336453u; uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u; return (w >> 22u) ^ w; }
float hash(ivec2 c, int s) { return float(pcg(uint(c.x) + pcg(uint(c.y) + pcg(uint(s))))) / 4294967295.0; }
float h1(int i, int s) { return hash(ivec2(i, 77), s); }
ivec2 wrap(ivec2 c, int per) { return ((c % per) + per) % per; }
float noise(vec2 uv, int per, int s) {
	vec2 x = uv * float(per); ivec2 i = ivec2(floor(x)); vec2 f = fract(x); vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float r = 0.0;
	for (int k = 0; k < 4; k++) {
		ivec2 o = ivec2(k & 1, k >> 1); float t = hash(wrap(i + o, per), s) * 6.2831853;
		vec2 w = mix(1.0 - u, u, vec2(o));
		r += dot(vec2(cos(t), sin(t)), f - vec2(o)) * w.x * w.y;
	}
	return r * 1.5;
}
float fbm(vec2 uv, int per, int n, int s) { float r = 0.0, w = 0.5; for (int i = 0; i < n; i++) { r += w * noise(uv, per, s + i); per *= 2; w *= 0.5; } return r; }
// x : distance au plus proche, y : écart avec le second (bord), z : tirage de la cellule.
vec3 cells(vec2 uv, int per, int s) {
	vec2 x = uv * float(per); ivec2 i = ivec2(floor(x)); vec2 f = fract(x);
	float a = 9.0, b = 9.0, q = 0.0;
	for (int y = -1; y <= 1; y++) for (int z = -1; z <= 1; z++) {
		ivec2 o = ivec2(z, y), c = wrap(i + o, per);
		vec2 d = vec2(o) + 0.15 + 0.7 * vec2(hash(c, s), hash(c, s + 1)) - f;
		float l = length(d);
		if (l < a) { b = a; a = l; q = hash(c, s + 2); } else b = min(b, l);
	}
	return vec3(a, b - a, q);
}
vec2 warp(vec2 uv, int per, float amount, int s) { return uv + amount * vec2(fbm(uv, per, 4, s), fbm(uv, per, 4, s + 20)); }
float leaf_litter(vec2 uv, int per, int s, out float pick) {
	vec2 x = uv * float(per); ivec2 i = ivec2(floor(x)); float best = 0.0; pick = 0.0;
	for (int y = -1; y <= 1; y++) for (int z = -1; z <= 1; z++) {
		ivec2 o = i + ivec2(z, y), c = wrap(o, per);
		if (hash(c, s + 5) > 0.72) continue;
		vec2 d = x - vec2(o) - vec2(hash(c, s), hash(c, s + 1)); float t = hash(c, s + 2) * 6.2831853;
		d = mat2(cos(t), sin(t), -sin(t), cos(t)) * d / (0.45 + 0.4 * hash(c, s + 3));
		float e = 1.0 - abs(d.y) / max(0.36 * (1.0 - d.x * d.x), 0.001);
		if (abs(d.x) < 1.0 && e > 0.0) {
			float v = 0.35 + 0.65 * hash(c, s + 4) + 0.2 * abs(d.y) - 0.12 * smoothstep(0.08, 0.0, abs(d.y));
			if (v > best) { best = v; pick = hash(c, s + 6); }
		}
	}
	return best;
}

float height(vec2 uv) {
	if (p.kind == 0) {
		float q; float l = max(leaf_litter(uv, 14, 3, q), leaf_litter(uv, 26, 33, q) * 0.7);
		float crumbs = cells(uv, 70, 9).x;
		return clamp(0.32 + 0.3 * fbm(uv, 6, 7, 1) + 0.12 * (0.6 - crumbs) + 0.42 * l * smoothstep(-0.25, 0.2, fbm(uv, 4, 4, 60)), 0.0, 1.0);
	}
	if (p.kind == 1) {
		vec3 c = cells(warp(uv, 8, 0.03, 4), 13, 2); vec3 t = cells(warp(uv, 16, 0.01, 8), 110, 5);
		return clamp(0.62 - 0.45 * c.x * c.x + 0.22 * (0.7 - t.x) + 0.3 * fbm(uv, 10, 5, 7), 0.0, 1.0);
	}
	if (p.kind == 2) {
		vec2 w = warp(uv, 4, 0.12, 1);
		float bed = noise(w * vec2(1.0, 1.0), 5, 9) + 0.5 * fbm(w, 9, 7, 3);
		vec3 c = cells(warp(uv, 6, 0.08, 40), 7, 12);
		return clamp(0.55 + 0.42 * bed - 0.28 * (1.0 - smoothstep(0.0, 0.07, c.y)) + 0.10 * fbm(uv, 64, 4, 30) + 0.12 * (c.z - 0.5), 0.0, 1.0);
	}
	if (p.kind == 3) {
		vec3 a = cells(warp(uv, 6, 0.02, 3), 11, 4), b = cells(warp(uv, 9, 0.012, 13), 29, 14), c = cells(uv, 90, 24);
		float big = a.z > 0.35 ? sqrt(smoothstep(0.02, 0.55, a.y)) * (0.55 + 0.45 * a.z) : 0.0;
		float mid = sqrt(smoothstep(0.02, 0.5, b.y)) * (0.35 + 0.25 * b.z);
		return clamp(max(max(big, mid), 0.14 + 0.16 * (1.0 - c.x)) + 0.04 * fbm(uv, 40, 4, 2), 0.0, 1.0);
	}
	if (p.kind == 4) {
		float r = sin((uv.y * 26.0 + fbm(uv, 4, 4, 2) * 5.0) * 6.2831853) * 0.5 + 0.5;
		return clamp(0.4 + 0.025 * r + 0.34 * fbm(uv, 5, 7, 5), 0.0, 1.0);
	}
	if (p.kind == 5) {
		vec3 agg = cells(warp(uv, 20, 0.004, 5), 120, 3), pore = cells(uv, 37, 8); float lost = smoothstep(-0.05, 0.25, fbm(uv, 4, 6, 12));
		float line = abs(fbm(warp(uv, 5, 0.04, 70), 3, 5, 50));
		return clamp(0.66 + 0.12 * fbm(uv, 5, 7, 1) - lost * (0.15 - 0.10 * smoothstep(0.0, 0.5, agg.y) * agg.z) - 0.3 * smoothstep(0.16, 0.06, pore.x) * step(0.7, pore.z) - 0.32 * smoothstep(0.012, 0.0, line), 0.0, 1.0);
	}
	if (p.kind == 6) {
		vec3 fl = cells(warp(uv, 7, 0.06, 2), 12, 6);
		return clamp(0.5 + 0.35 * fbm(uv, 7, 7, 1) + 0.22 * (fl.z - 0.5) - 0.16 * smoothstep(0.09, 0.0, fl.y) + 0.08 * (0.5 - cells(uv, 100, 6).x), 0.0, 1.0);
	}
	if (p.kind == 7) {
		vec2 w = warp(uv, 6, 0.05, 1); float r = abs(noise(vec2(w.x * 1.0, w.y * 0.25 + 0.0), 16, 3)) * 1.6 + 0.4 * abs(noise(vec2(w.x, w.y * 0.5), 32, 5));
		return clamp(smoothstep(0.02, 0.55, r) * 0.8 + 0.2 * fbm(uv, 24, 5, 9) + 0.08, 0.0, 1.0);
	}
	return clamp(0.5 + 0.42 * fbm(warp(uv, 4, 0.05, 1), 5, 6, 3) + 0.16 * (1.0 - abs(fbm(uv, 9, 5, 9)) * 3.0), 0.0, 1.0);
}

void surface(vec2 uv, float h, out vec3 c, out float rough) {
	float m = fbm(uv, 5, 5, 90) + 0.5, f = fbm(uv, 60, 4, 95) + 0.5; rough = 0.92; c = vec3(0.3);
	if (p.kind == 0) {
		float q, q2; float l = leaf_litter(uv, 14, 3, q), l2 = leaf_litter(uv, 26, 33, q2);
		vec3 soil = mix(vec3(0.040, 0.032, 0.022), vec3(0.098, 0.079, 0.055), clamp(h * 1.2 - 0.1 + 0.4 * (f - 0.5), 0.0, 1.0));
		vec3 dead = mix(vec3(0.11, 0.062, 0.030), vec3(0.27, 0.185, 0.095), l > l2 ? q : q2);
		float on = step(0.01, max(l, l2 * 0.7)) * smoothstep(-0.25, 0.2, fbm(uv, 4, 4, 60));
		c = mix(soil, dead * (0.6 + 0.6 * f), on); rough = mix(0.95, 0.72, on);
	} else if (p.kind == 1) {
		c = mix(vec3(0.022, 0.034, 0.010), vec3(0.115, 0.135, 0.030), smoothstep(0.25, 0.85, h)) * (0.65 + 0.7 * f);
		c = mix(c, vec3(0.16, 0.13, 0.05), 0.35 * smoothstep(0.55, 0.85, m)); rough = 0.96;
	} else if (p.kind == 2) {
		c = mix(vec3(0.10, 0.095, 0.088), vec3(0.29, 0.275, 0.25), clamp(h * 0.9 + 0.5 * (f - 0.5), 0.0, 1.0));
		c = mix(c, vec3(0.27, 0.20, 0.13), 0.45 * smoothstep(0.5, 0.8, m));
		float li = smoothstep(0.12, 0.2, fbm(warp(uv, 9, 0.03, 5), 9, 5, 44)); c = mix(c, vec3(0.36, 0.37, 0.30), li * 0.55); rough = 0.86;
	} else if (p.kind == 3) {
		vec3 a = cells(warp(uv, 6, 0.02, 3), 11, 4), b = cells(warp(uv, 9, 0.012, 13), 29, 14); float t = a.z > 0.35 && h > 0.5 ? a.z * 3.7 : b.z * 2.3; t = fract(t * 3.1);
		c = mix(vec3(0.13, 0.125, 0.12), vec3(0.33, 0.29, 0.235), t); c = mix(c, vec3(0.22, 0.135, 0.095), step(0.86, t));
		c *= (0.45 + 0.65 * smoothstep(0.1, 0.55, h)) * (0.8 + 0.4 * f); rough = 0.75;
	} else if (p.kind == 4) {
		c = mix(vec3(0.082, 0.068, 0.050), vec3(0.185, 0.158, 0.118), clamp(h + 0.4 * (m - 0.5), 0.0, 1.0)); rough = 0.85;
	} else if (p.kind == 5) {
		c = mix(vec3(0.105, 0.102, 0.093), vec3(0.255, 0.248, 0.225), clamp(h * 1.1 - 0.1 + 0.6 * (m - 0.5), 0.0, 1.0)) * (0.8 + 0.4 * f);
		vec3 agg = cells(warp(uv, 20, 0.004, 5), 120, 3); c = mix(c, c * mix(vec3(0.7, 0.62, 0.52), vec3(1.25), agg.z), smoothstep(-0.05, 0.25, fbm(uv, 4, 6, 12)) * 0.8); rough = 0.9;
	} else if (p.kind == 6) {
		c = mix(vec3(0.050, 0.022, 0.014), vec3(0.25, 0.095, 0.032), smoothstep(0.25, 0.75, h + 0.4 * (f - 0.5)));
		c = mix(c, vec3(0.33, 0.165, 0.065), 0.7 * smoothstep(0.62, 0.85, m)); c = mix(c, vec3(0.045, 0.035, 0.034), 0.8 * smoothstep(0.42, 0.25, m)); rough = 0.88;
	} else if (p.kind == 7) {
		c = mix(vec3(0.035, 0.027, 0.021), vec3(0.19, 0.16, 0.13), h) * (0.75 + 0.5 * f); c = mix(c, vec3(0.13, 0.15, 0.09), 0.35 * smoothstep(0.55, 0.8, m)); rough = 0.93;
	}
}

bool leaf(vec2 q, vec2 at, float ang, float len, float wid, out vec2 l) {
	q -= at; l = vec2(q.x * cos(ang) + q.y * sin(ang), -q.x * sin(ang) + q.y * cos(ang)) / len;
	return l.x > 0.0 && l.x < 1.0 && abs(l.y) < wid * pow(sin(3.14159 * pow(l.x, 0.75)), 0.8);
}
float seg(vec2 q, vec2 a, vec2 b) { vec2 d = b - a; return length(q - a - d * clamp(dot(q - a, d) / dot(d, d), 0.0, 1.0)); }

void plant(vec2 uv, out vec4 c, out vec4 n) {
	float grain = noise(uv, 90, 3) * 0.5 + 0.5; n = vec4(0.5, 0.5, 0.7, 1.0);
	if (p.kind == 16) {
		c = vec4(0.075, 0.125, 0.026, 0.0); vec2 q = vec2(uv.x - 0.5, 1.0 - uv.y); float x = abs(q.x);
		float v = q.y - x * 0.42; float k = 25.0; float id = floor(v * k), f = fract(v * k), vi = (id + 0.5) / k;
		float len = 0.47 * pow(max(1.0 - vi, 0.0), 0.75) * smoothstep(-0.02, 0.2, vi) * (0.92 + 0.12 * h1(int(id) + (q.x > 0.0 ? 50 : 0), 2)); float al = x / max(len, 0.001);
		float half_w = 0.46 * (1.0 - pow(min(al, 1.0), 2.2)) * (0.62 + 0.38 * abs(sin(al * 6.2831853 * max(len, 0.03) * 13.0)));
		if (vi > 0.0 && vi < 0.99 && al < 1.0 && abs(f - 0.5) < half_w) { c.a = 1.0; float rib = smoothstep(0.05, 0.0, abs(f - 0.5)); c.rgb *= 0.72 + 0.5 * grain + 0.35 * rib + 0.25 * al; n.xy = vec2(0.5, 0.5 + 0.35 * (f - 0.5) * 2.0); }
		if (x < 0.006 * (1.3 - q.y) && q.y < 0.985) c = vec4(0.13, 0.10, 0.04, 1.0);
	} else if (p.kind == 17 || p.kind == 18 || p.kind == 21) {
		bool ivy = p.kind == 18, clo = p.kind == 21; vec3 base = ivy ? vec3(0.034, 0.066, 0.018) : clo ? vec3(0.06, 0.105, 0.024) : vec3(0.070, 0.105, 0.024);
		c = vec4(base, 0.0); vec2 q = vec2(uv.x, 1.0 - uv.y);
		if (!clo) for (int b = 0; b < 5; b++) {
			vec2 s = vec2(0.5, 0.02 + 0.16 * float(b)), e = b == 0 ? vec2(0.52, 0.93) : s + vec2((b & 1) == 1 ? 0.33 : -0.33, 0.27) * (1.1 - 0.12 * float(b));
			if (seg(q, s, e) < 0.0045) c = vec4(0.085, 0.060, 0.035, 1.0);
		}
		int count = clo ? 58 : ivy ? 34 : 120;
		for (int i = 0; i < count; i++) {
			float r0 = h1(i, 1), r1 = h1(i, 2), r2 = h1(i, 3), r3 = h1(i, 4); vec2 at; float ang;
			if (clo) { at = vec2(0.14 + 0.72 * r0, 0.14 + 0.72 * r1); ang = r2 * 6.28; }
			else {
				int b = i % 5; vec2 s = vec2(0.5, 0.02 + 0.16 * float(b)), e = b == 0 ? vec2(0.52, 0.93) : s + vec2((b & 1) == 1 ? 0.33 : -0.33, 0.27) * (1.1 - 0.12 * float(b));
				float t = 0.15 + 0.85 * (float(i / 5) + r0 * 0.7) / float(count / 5); at = mix(s, e, t); ang = atan(e.y - s.y, e.x - s.x) + ((i / 5 & 1) == 0 ? 0.85 : -0.85) * (0.6 + 0.7 * r2);
			}
			vec2 l; bool hit = false;
			if (ivy || clo) {
				vec2 d = q - at; float a = atan(d.y, d.x) - ang, r = length(d) / ((ivy ? 0.070 : 0.052) * (0.65 + 0.6 * r3));
				float edge = ivy ? 0.62 + 0.38 * pow(abs(cos(a * 2.5)), 0.8) * (0.7 + 0.3 * cos(a)) : 0.55 + 0.45 * pow(abs(cos(a * 1.5)), 0.6);
				hit = r < edge; l = vec2(r, sin(a * (ivy ? 2.5 : 1.5)) * r * 0.4);
			} else hit = leaf(q, at, ang, 0.078 * (0.7 + 0.55 * r3), 0.27, l);
			if (hit) {
				float vein = smoothstep(0.05, 0.0, abs(l.y)) * 0.35 + 0.12 * smoothstep(0.6, 1.0, sin((l.x + abs(l.y) * 0.8) * 42.0));
				vec3 t = mix(base * vec3(0.62, 0.72, 0.6), base * vec3(1.55, 1.25, 1.0), r1); if (r2 > 0.975 && !clo) t = vec3(0.16, 0.115, 0.03);
				c = vec4(t * (0.78 + 0.3 * grain + vein), 1.0); n.xy = 0.5 + 0.38 * vec2(cos(ang + 1.57), -sin(ang + 1.57)) * (l.y * 2.0 + (r0 - 0.5)); n.z = ivy ? 0.5 : 0.62;
			}
		}
	} else if (p.kind == 19) {
		float v = 1.0 - uv.y, x = abs(uv.x - 0.5); c = vec4(0.022, 0.034, 0.013, 0.0);
		float layer = fract(v * 17.0 + noise(uv, 5, 2) * 0.8 + x * 2.4); float w = 0.40 * pow(1.0 - v, 0.85) * (0.55 + 0.45 * layer) * (0.8 + 0.5 * noise(uv, 9, 8)) + 0.004;
		if (v > 0.06 && x < w + 0.02 * noise(uv, 60, 9) && noise(uv, 40, 6) > -0.32 - 0.4 * (1.0 - x / w)) c.a = 1.0;
		if (x < 0.008 && v < 0.9) c = vec4(0.04, 0.03, 0.02, 1.0);
		c.rgb *= 0.45 + 1.1 * (1.0 - layer) * (0.6 + 0.8 * grain); n.x = 0.5 + 0.45 * (uv.x - 0.5) / max(w, 0.02) * 0.8;
	} else {
		c = vec4(0.055, 0.075, 0.020, 0.0); vec2 q = vec2(uv.x, 1.0 - uv.y); if (abs(q.x - 0.5 + 0.03 * noise(uv, 5, 2)) < 0.014 && q.y < 0.6) c = vec4(0.05, 0.04, 0.03, 1.0);
		for (int i = 0; i < 26; i++) {
			float t = h1(i, 1) * 6.2831853, r = sqrt(h1(i, 2)); vec2 o = vec2(0.5, 0.6) + r * vec2(cos(t) * 0.30, sin(t) * 0.27); float s = 0.075 + 0.055 * h1(i, 3); vec2 d = (q - o) / s;
			if (length(d) < 1.0 + 0.5 * noise(uv, 26, 4) + 0.4 * noise(uv, 60, 14)) { c = vec4(vec3(0.055, 0.075, 0.020) * (0.5 + 0.45 * d.y + 0.4 * h1(i, 4) + 0.5 * grain), 1.0); n.xy = 0.5 + 0.35 * vec2(d.x * 0.5 + (o.x - 0.5) * 2.0, d.y * 0.6); }
		}
	}
}

vec3 to_srgb(vec3 c) { c = clamp(c, 0.0, 1.0); return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c)); }
void main() {
	ivec2 c = ivec2(gl_GlobalInvocationID.xy);
	if (c.x >= p.res || c.y >= p.res) return;
	vec2 uv = (vec2(c) + 0.5) / float(p.res); vec4 col, det;
	if (p.kind >= 16) { plant(uv, col, det); }
	else {
		float e = 1.0 / float(p.res), h = height(uv); float hx = height(uv + vec2(e, 0.0)), hy = height(uv + vec2(0.0, e)); vec3 rgb; float rough;
		surface(uv, h, rgb, rough); col = vec4(rgb, h);
		vec3 n = normalize(vec3((h - hx) * 26.0, (h - hy) * 26.0, 1.0));
		det = vec4(n.xy * 0.5 + 0.5, rough, clamp(0.45 + h * 0.75, 0.0, 1.0));
	}
	col.rgb = to_srgb(col.rgb);
	color[c.y * p.res + c.x] = packUnorm4x8(col); detail[c.y * p.res + c.x] = packUnorm4x8(det);
}
"""
