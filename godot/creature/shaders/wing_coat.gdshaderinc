// La robe de la voilure : les motifs choisis dans la Trame (`editor/trame_robe.gd`), dessinés sur
// la toile, et sa couleur. À inclure après `organic.gdshaderinc`.
// `p` : coordonnées en mètres continues d'un panneau à l'autre (x : en travers des rayons,
// y : de l'attache au bord). `wobble` : bruit lent, qui déforme les contours.

uniform int motif = 0; // 0 hérité, 1 uni, 2 taches, 3 rayures, 4 marbrures, 5 mouchetures
uniform vec3 hide_color : source_color = vec3(0.10, 0.08, 0.06);
// 1 : la toile suit la robe de la peau (et non les couleurs propres d'une lignée).
uniform float hide_pull = 1.0;

vec3 vivid(vec3 c, float k) {
	float l = dot(c, vec3(0.21, 0.72, 0.07));
	return max(mix(vec3(l), c, k), vec3(0.0));
}

// Distance au point le plus proche et au second, sur une grille décalée.
vec2 dots(vec2 p, float jitter, out float draw) {
	ivec2 base = ivec2(floor(p));
	vec2 f = fract(p);
	float d1 = 9.0, d2 = 9.0;
	draw = 0.0;
	for (int y = -1; y <= 1; y++)
	for (int x = -1; x <= 1; x++) {
		vec3 h = hash3(ivec3(base + ivec2(x, y), 17));
		float d = length(vec2(float(x), float(y)) + 0.5 + (h.xy - 0.5) * jitter - f);
		if (d < d1) { d2 = d1; d1 = d; draw = h.z; }
		else if (d < d2) { d2 = d; }
	}
	return vec2(d1, d2);
}

// Le fond de la toile : ramené vers la peau, jamais plus clair qu'aux trois quarts d'elle
// (luminance linéaire 0,30 en Sable), dense et sombre à la racine, inégal comme une membrane.
vec3 coat_ground(vec3 cloth, float v, float slow, float quick) {
	vec3 col = mix(cloth, hide_color, 0.8 * hide_pull);
	col = vivid(col, 1.0 + 0.2 * smoothstep(0.7, 1.0, v));
	const vec3 LUMA = vec3(0.21, 0.72, 0.07);
	float cap = 0.75 * dot(hide_color, LUMA);
	col *= mix(1.0, min(1.0, cap / max(dot(col, LUMA), 1e-4)), hide_pull);
	col *= mix(0.6, 1.0, smoothstep(0.02, 0.5, v + 0.2 * slow));
	return col * clamp(1.0 + 0.45 * quick + 0.22 * slow, 0.7, 1.2);
}

// Le bord externe, assombri et déchiré, large de 5 à 12 % de l'aile.
float coat_margin(float v, float slow, float quick) {
	float wide = clamp(0.085 + 0.09 * slow + 0.05 * quick, 0.05, 0.12);
	float soft = 0.012 + fwidth(v);
	return smoothstep(1.0 - wide - soft, 1.0 - wide + soft, v);
}

// Trois tons autour d'un contour : `s` positif dedans. x : demi-ton, y : marque, z : liseré.
vec3 tones(float s, float soft, float halo) {
	return vec3(smoothstep(-halo - soft, soft, s), smoothstep(-soft, soft, s),
			1.0 - smoothstep(0.0, soft + 0.035, abs(s)));
}

// Le motif en `p`, `v` de l'attache (0) au bord libre (1) : serré et fondu près du corps, il
// s'ouvre et s'estompe vers le bout. `slow` et `quick` (les bruits des veines) en déchirent les
// bords. Plus petit que le pixel, il devient sa moyenne.
// `furl` (aile repliée) : des formes plus grandes et plus franches, qui se lisent encore entre les
// plis ; des ronds rares, des bandes larges.
vec3 coat_mark(vec2 p, float v, float slow, float quick, float furl) {
	float px = length(fwidth(p));
	float draw;
	vec2 q = p + vec2(0.035 * quick + 0.025 * slow, 0.045 * slow - 0.02 * quick);
	float thin = mix(1.0 - 0.3 * smoothstep(0.65, 1.0, v), 1.0, furl);
	v = mix(v, 0.35, furl);
	vec3 t = vec3(0.0);
	vec3 mean = vec3(0.0);
	float tiny = 0.0;
	if (motif == 2) { // ronds espacés
		float cell = 0.34;
		float d = dots(q / cell, 0.4, draw).x;
		t = tones(mix(0.42, 0.17, v) * (0.7 + 0.6 * draw) - d, 0.7 * px / cell + 0.02, 0.11)
				* step(0.4 * furl, draw);
		mean = vec3(0.35, 0.22, 0.0);
		tiny = smoothstep(0.25, 0.6, px / cell);
	} else if (motif == 3) { // bandes en travers des rayons
		float period = 0.28;
		float w = (q.y - 0.10 * q.y * q.y) / period + (slow * 0.35 + 0.10 * sin(q.x * 7.0)) * (1.0 - 0.7 * furl);
		t = tones(sin(6.2832 * w) - mix(mix(-0.45, 0.70, v), 0.1, furl), 2.2 * px / period + 0.12, 0.45 - 0.3 * furl);
		mean = vec3(0.55, 0.40, 0.0);
		tiny = smoothstep(0.2, 0.45, px / period);
	} else if (motif == 4) { // filet sombre à mailles claires
		float cell = 0.19;
		vec2 d = dots(q / cell + slow * vec2(0.45, -0.35), 0.85, draw);
		t = tones(mix(0.30, 0.07, v) - (d.y - d.x), px / cell + 0.035, 0.14);
		mean = vec3(0.42, 0.26, 0.0);
		tiny = smoothstep(0.2, 0.5, px / cell);
	} else if (motif == 5) { // points fins et serrés
		float cell = 0.065;
		float d = dots(q / cell, 0.9, draw).x;
		t = tones(mix(0.42, 0.17, v) * (0.55 + 0.9 * draw) - d, 0.7 * px / cell + 0.04, 0.12)
				* step(mix(0.02, 0.45, v), draw);
		mean = vec3(0.34, 0.22, 0.0);
		tiny = smoothstep(0.3, 0.7, px / cell);
	}
	return mix(t, mean, tiny) * thin;
}

// Pose les trois tons sur la toile ; `keep` : ce que les nervures en laissent.
vec3 coat_paint(vec3 col, vec3 mark_col, vec3 t) {
	col = mix(col, mix(col, mark_col, 0.5), t.x);
	col = mix(col, mark_col, 0.8 * t.y);
	return col * (1.0 - 0.18 * t.z);
}

// Ocelle : cœur sombre, halo d'un ton plus clair de la toile elle-même (jamais blanc), la lueur en
// touche. `d` : distance au centre ; `force` baisse de moitié sous un motif choisi. Rend le halo.
float coat_eye(inout vec3 col, float d, float force, vec3 mark_col, vec3 glow_col) {
	float k = force * (motif > 0 ? 0.5 : 1.0);
	float core = smoothstep(0.10, 0.02, d);
	float halo = smoothstep(0.27, 0.11, d) * (1.0 - core);
	col = mix(col, mix(col * 1.5, glow_col, 0.08), 0.7 * halo * k);
	col = mix(col, mark_col, 0.8 * core * k);
	return halo * k;
}
