extends RefCounted
## Matières répétables calculées. Les couches 0, 2, 3, 4, 5 et 7 viennent maintenant de scans CC0 (`textures/`).
## 0 litière, 1 mousse, 2 roche, 3 galets, 4 limon, 5 béton, 6 rouille, 7 écorce, 8 rides d'eau,
## 9 terre craquelée, 10 gravier fin (ces deux-là seulement si le lieu les demande, `ground_kit`),
## 11 sable, 12 chaume couché (le monde ouvert seulement, `gpu_bake.gd`, `least_mats`) : leur teinte
## vient du shader.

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

// Mousse : coussins inégaux, puis des pousses en étoile semées au hasard par-dessus (aucune grille lisible).
float shoots(vec2 uv, int per, int s, out float pick) {
	vec2 x = uv * float(per); ivec2 i = ivec2(floor(x)); float best = 0.0; pick = 0.0;
	for (int y = -1; y <= 1; y++) for (int z = -1; z <= 1; z++) {
		ivec2 o = i + ivec2(z, y), c = wrap(o, per);
		for (int k = 0; k < 2; k++) {
			vec2 d = x - vec2(o) - vec2(hash(c, s + k * 7), hash(c, s + 1 + k * 7));
			float spin = hash(c, s + 2 + k * 7) * 6.2831853, a = atan(d.y, d.x) + spin;
			float arm = 0.45 + 0.55 * pow(abs(cos(a * 2.5)), 1.5);
			float r = length(d) / ((0.55 + 0.5 * hash(c, s + 3 + k * 7)) * arm);
			float v = (1.0 - r * r) * (0.55 + 0.45 * hash(c, s + 4 + k * 7));
			if (v > best) { best = v; pick = hash(c, s + 5 + k * 7); }
		}
	}
	return best;
}
float moss(vec2 uv, out float hue) {
	vec2 w = warp(uv, 5, 0.09, 4);
	vec3 big = cells(w, 5, 2), small = cells(warp(uv, 11, 0.04, 14), 12, 22);
	float a = sqrt(max(1.0 - big.x * big.x * (1.6 + 1.6 * big.z), 0.0));
	float b = sqrt(max(1.0 - small.x * small.x * (2.4 + 2.0 * small.z), 0.0)) * 0.7;
	float dome = max(a * (0.65 + 0.35 * big.z), b);
	hue = a > b ? big.z : small.z;
	vec2 j = warp(uv, 23, 0.012, 31);
	float q, q2; float t = max(shoots(j, 38, 41, q), shoots(warp(uv, 31, 0.008, 51), 61, 71, q2) * 0.85);
	return clamp(0.10 + 0.52 * dome + 0.30 * t * (0.4 + 0.6 * dome) + 0.14 * fbm(uv, 9, 6, 7), 0.0, 1.0);
}

// Cailloux anguleux de 2 à 7 cm, à dessus presque plat, semés inégalement : hauteur et tirage.
void gravel(vec2 uv, out float tone_, out float lay) {
	vec3 a = cells(warp(uv, 13, 0.020, 91), 23, 92), b = cells(warp(uv, 29, 0.008, 95), 57, 96);
	float thick = smoothstep(-0.25, 0.25, fbm(uv, 4, 4, 93));
	float big = fract(a.z * 5.7) > 0.88 - 0.45 * thick ? smoothstep(0.03, 0.30, a.y + 0.20 * fbm(uv, 40, 3, 97)) : 0.0;
	float mid = fract(b.z * 3.1) > 0.70 - 0.30 * thick ? smoothstep(0.05, 0.35, b.y + 0.25 * fbm(uv, 90, 3, 98)) : 0.0;
	lay = max(big > 0.0 ? 0.40 + 0.40 * big : 0.0, mid > 0.0 ? 0.36 + 0.28 * mid : 0.0);
	tone_ = fract((big > 0.3 ? a.z : b.z) * 7.3);
}

// Chaume : tiges mortes couchées en désordre, tassées par le vent dans un sens qui tourne lentement. Rend
// la hauteur de la plus haute, son tirage, et la part de la largeur (0 : le bord, 1 : le dos).
float stems(vec2 uv, int per, int s, float lay, out float pick, out float back) {
	vec2 x = uv * float(per); ivec2 i = ivec2(floor(x)); float best = 0.0; pick = 0.0; back = 0.0;
	for (int y = -1; y <= 1; y++) for (int z = -1; z <= 1; z++) {
		ivec2 o = i + ivec2(z, y), c = wrap(o, per);
		float comb = 5.0 * noise((vec2(c) + 0.5) / float(per), 2, s + 90);
		for (int k = 0; k < 9; k++) {
			int q = s + k * 9;
			vec2 d = x - vec2(o) - vec2(hash(c, q), hash(c, q + 1));
			float t = comb + (hash(c, q + 2) - 0.5) * 2.6, half_ = 0.40 + 0.55 * hash(c, q + 3);
			float along = dot(d, vec2(cos(t), sin(t)));
			float off = dot(d, vec2(-sin(t), cos(t))) + (hash(c, q + 4) - 0.5) * 0.22 * along * along;
			if (abs(along) > half_) continue;
			float wide = (0.0145 + 0.0190 * hash(c, q + 5)) * float(per) / 14.0 * (1.0 - 0.6 * abs(along) / half_);
			float r = abs(off) / wide;
			if (r > 1.0) continue;
			float v = lay * (0.45 + 0.55 * hash(c, q + 6)) * (0.70 + 0.30 * sqrt(1.0 - r * r)) * (1.0 - 0.25 * along / half_);
			if (v > best) { best = v; pick = hash(c, q + 7); back = 1.0 - r; }
		}
	}
	return best;
}
float thatch(vec2 uv, out float pick, out float back) {
	float p0, b0, p1, b1, p2, b2;
	float top = stems(uv, 9, 201, 1.00, p0, b0), mid = stems(uv, 14, 261, 0.78, p1, b1), low = stems(uv, 21, 321, 0.55, p2, b2);
	float best = max(top, max(mid, low));
	pick = best == top ? p0 : (best == mid ? p1 : p2);
	back = best == top ? b0 : (best == mid ? b1 : b2);
	return best * smoothstep(-0.55, 0.05, fbm(uv, 5, 4, 381));
}

float height(vec2 uv) {
	if (p.kind == 0) {
		float q; float l = max(leaf_litter(uv, 14, 3, q), leaf_litter(uv, 26, 33, q) * 0.7);
		float crumbs = cells(uv, 70, 9).x;
		return clamp(0.32 + 0.3 * fbm(uv, 6, 7, 1) + 0.12 * (0.6 - crumbs) + 0.42 * l * smoothstep(-0.25, 0.2, fbm(uv, 4, 4, 60)), 0.0, 1.0);
	}
	if (p.kind == 1) {
		float hue; return moss(uv, hue);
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
	if (p.kind == 9) {
		// Terre séchée : polygones à bords relevés, fentes, puis fentes plus fines et miettes.
		vec3 c = cells(warp(uv, 7, 0.05, 81), 7, 82), f = cells(warp(uv, 17, 0.022, 85), 19, 86);
		float crack = smoothstep(0.09, 0.015, c.y), hair = smoothstep(0.07, 0.01, f.y) * smoothstep(-0.1, 0.2, fbm(uv, 6, 4, 90));
		float curl = smoothstep(0.30, 0.10, c.y) * (1.0 - crack);
		float crumbs = sqrt(max(1.0 - cells(uv, 58, 87).x * 2.2, 0.0));
		return clamp(0.56 + 0.20 * fbm(uv, 6, 7, 83) + 0.10 * curl + 0.05 * crumbs + 0.05 * (c.z - 0.5) - 0.48 * crack - 0.18 * hair, 0.0, 1.0);
	}
	if (p.kind == 10) {
		float tone_, lay; gravel(uv, tone_, lay);
		float earth = 0.36 + 0.16 * fbm(uv, 7, 7, 94) + 0.025 * sqrt(max(1.0 - cells(warp(uv, 40, 0.01, 79), 96, 99).x * 2.4, 0.0));
		return clamp(max(earth, lay), 0.0, 1.0);
	}
	if (p.kind == 11) {
		// Sable sec foulé par le vent : bosses molles de 10 à 30 cm, creux de quelques centimètres, grains.
		float soft_ = fbm(warp(uv, 5, 0.05, 110), 6, 3, 111), dent = fbm(warp(uv, 9, 0.02, 115), 17, 3, 116);
		vec3 bit = cells(uv, 61, 120);
		float crumb = fract(bit.z * 9.7) > 0.93 ? smoothstep(0.30, 0.10, bit.x) : 0.0;
		return clamp(0.50 + 0.30 * soft_ + 0.10 * dent + 0.016 * noise(uv, 230, 122) + 0.014 * noise(uv, 410, 123) + 0.10 * crumb, 0.0, 1.0);
	}
	if (p.kind == 12) {
		float pick, back; float l = thatch(uv, pick, back);
		return clamp(max(0.16 + 0.16 * fbm(uv, 7, 7, 391), 0.10 + 0.86 * l), 0.0, 1.0);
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
		float hue; moss(uv, hue);
		c = mix(vec3(0.010, 0.016, 0.004), vec3(0.075, 0.110, 0.018), smoothstep(0.18, 0.62, h));
		c = mix(c, mix(vec3(0.175, 0.215, 0.030), vec3(0.22, 0.175, 0.045), smoothstep(0.6, 0.9, hue)), smoothstep(0.55, 0.92, h));
		c *= (0.7 + 0.6 * f) * (0.75 + 0.5 * hue); rough = 0.96;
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
	} else if (p.kind == 9) {
		c = mix(vec3(0.070, 0.050, 0.036), vec3(0.165, 0.128, 0.092), clamp(h * 1.3 - 0.25 + 0.5 * (f - 0.5), 0.0, 1.0));
		c = mix(c, vec3(0.19, 0.165, 0.130), 0.6 * smoothstep(0.52, 0.80, m));
		c *= mix(0.42, 1.0, smoothstep(0.12, 0.46, h)) * (0.85 + 0.3 * f); rough = 0.93;
	} else if (p.kind == 10) {
		float t, lay; gravel(uv, t, lay);
		vec3 stone = mix(vec3(0.060, 0.056, 0.052), vec3(0.200, 0.172, 0.138), t);
		stone = mix(stone, vec3(0.140, 0.088, 0.058), step(0.90, t));
		vec3 earth = mix(vec3(0.068, 0.055, 0.045), vec3(0.132, 0.112, 0.092), clamp(0.5 + 1.4 * fbm(uv, 11, 5, 89) + 0.5 * (f - 0.5), 0.0, 1.0));
		float on = smoothstep(0.42, 0.52, lay);
		c = mix(earth, stone, on) * (0.75 + 0.5 * f); rough = mix(0.95, 0.80, on);
	} else if (p.kind == 11) {
		// Autour de 0,3 : le shader divise par la moyenne. Grains sombres, éclats de coquille.
		vec3 bit = cells(uv, 61, 120);
		float grain = noise(uv, 330, 125) * 0.5 + noise(uv, 512, 126) * 0.5;
		c = mix(vec3(0.275, 0.272, 0.266), vec3(0.325, 0.326, 0.328), smoothstep(0.35, 0.65, h)) * (1.0 + 0.30 * grain);
		c = mix(c, mix(vec3(0.12, 0.11, 0.10), vec3(0.52, 0.50, 0.46), fract(bit.z * 31.0)), fract(bit.z * 9.7) > 0.93 ? smoothstep(0.26, 0.14, bit.x) : 0.0);
		rough = 0.94;
	} else if (p.kind == 12) {
		// Paille claire ou grise sur débris bruns ; divisée par sa moyenne dans le shader.
		float pick, back; float l = thatch(uv, pick, back);
		vec3 bit = cells(warp(uv, 31, 0.006, 395), 83, 396);
		vec3 crumbs = mix(vec3(0.060, 0.045, 0.030), vec3(0.165, 0.122, 0.076), clamp(f * 0.7 + 0.45 * bit.z - 0.35 * smoothstep(0.25, 0.0, bit.y), 0.0, 1.0));
		vec3 stem = mix(vec3(0.165, 0.130, 0.084), vec3(0.360, 0.285, 0.175), pick * pick);
		stem = mix(stem, vec3(0.205, 0.178, 0.138), step(0.72, fract(pick * 7.7)));
		c = mix(crumbs, stem * (0.55 + 0.45 * smoothstep(0.0, 0.7, back)) * (0.45 + 0.65 * l), step(0.02, l) * smoothstep(0.10, 0.30, l));
		rough = mix(0.95, 0.72, step(0.02, l));
	} else if (p.kind == 7) {
		c = mix(vec3(0.035, 0.027, 0.021), vec3(0.19, 0.16, 0.13), h) * (0.75 + 0.5 * f); c = mix(c, vec3(0.13, 0.15, 0.09), 0.35 * smoothstep(0.55, 0.8, m)); rough = 0.93;
	}
}

vec3 to_srgb(vec3 c) { c = clamp(c, 0.0, 1.0); return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c)); }
void main() {
	ivec2 c = ivec2(gl_GlobalInvocationID.xy);
	if (c.x >= p.res || c.y >= p.res) return;
	vec2 uv = (vec2(c) + 0.5) / float(p.res); vec4 col, det;
	{
		float e = 1.0 / float(p.res), h = height(uv); float hx = height(uv + vec2(e, 0.0)), hy = height(uv + vec2(0.0, e)); vec3 rgb; float rough;
		surface(uv, h, rgb, rough); col = vec4(rgb, h);
		vec3 n = normalize(vec3((h - hx) * 26.0, (h - hy) * 26.0, 1.0));
		det = vec4(n.xy * 0.5 + 0.5, rough, clamp(0.45 + h * 0.75, 0.0, 1.0));
	}
	col.rgb = to_srgb(col.rgb);
	color[c.y * p.res + c.x] = packUnorm4x8(col); detail[c.y * p.res + c.x] = packUnorm4x8(det);
}
"""
