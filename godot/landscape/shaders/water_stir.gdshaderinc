// L'eau remuée par les corps (`landscape/water_stir.gd`) : à inclure dans une nappe, une seule lecture.
// `water_stir` rend ce qui s'ajoute à la normale, comme les autres rides :
// `normalize(vec3(lean.x, 1.0, lean.y))`. `water_stirred` rend tout ce que porte la carte.
uniform sampler2D stir_map : filter_linear, repeat_disable, hint_default_black;
uniform vec4 stir_frame = vec4(0.0, 0.0, 16.0, 0.0); // centre (x, z), côté, actif
uniform float stir_focus = 0.0; // la lumière que les ondes rassemblent au fond : 0 sans soleil

// `at` : place dans le monde (x, z) ; `foot` : largeur d'un pixel sur l'eau, `length(fwidth(world.xz))`.
// Au loin, une ride plus fine qu'un pixel scintillerait : elle s'éteint avant.
// Rend la pente (x, y), la part d'eau blanchie (z) et la bosse de la surface en 1/m (w).
vec4 water_stirred(vec2 at, float foot) {
	vec2 k = (at - stir_frame.xy) / stir_frame.z;
	if (stir_frame.w <= 0.0 || max(abs(k.x), abs(k.y)) > 0.5) {
		return vec4(0.0);
	}
	vec4 found = textureLod(stir_map, k + 0.5, 0.0);
	float near = 1.0 - smoothstep(0.05, 0.20, foot);
	return vec4(found.xy * near, found.z, found.w * near);
}

vec2 water_stir(vec2 at, float foot) {
	return water_stirred(at, foot).xy;
}

// « Hash without Sine » de David Hoskins (MIT, © 2014) : https://www.shadertoy.com/view/4djSRW
float stir_hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1130));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 57.31);
}

float stir_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = p - cell;
	f = f * f * (3.0 - 2.0 * f);
	float low = mix(stir_hash(cell), stir_hash(cell + vec2(1.0, 0.0)), f.x);
	float high = mix(stir_hash(cell + vec2(0.0, 1.0)), stir_hash(cell + vec2(1.0, 1.0)), f.x);
	return mix(low, high, f.y);
}

// Ce que l'écume couvre ici, de 0 à 1 : des paquets de bulles, pas un voile. `part` : le z de `water_stirred`.
float stir_froth(vec2 at, float part, float foot) {
	if (part <= 0.002) {
		return 0.0;
	}
	float fine = mix(stir_noise(at * 113.0), 0.5, smoothstep(0.4, 1.2, foot * 113.0));
	float lace = stir_noise(at * 14.0) * 0.40 + stir_noise(at * 43.0) * 0.35 + fine * 0.25;
	return part * smoothstep(0.66 - 0.6 * part, 0.90 - 0.6 * part, lace);
}

// Une crête est une lentille : elle serre la lumière sur le fond à `sunk` m sous elle, un creux l'écarte.
float stir_light(float bump, float sunk) {
	return mix(1.0, clamp(1.0 / max(1.0 - 0.25 * min(sunk, 1.5) * bump, 0.3), 0.6, 2.2), stir_focus);
}
