// L'eau remuée par les corps (`landscape/water_stir.gd`) : à inclure dans une nappe, une seule lecture.
// Rend ce qui s'ajoute à la normale, comme les autres rides : `normalize(vec3(lean.x, 1.0, lean.y))`.
uniform sampler2D stir_map : filter_linear, repeat_disable, hint_default_black;
uniform vec4 stir_frame = vec4(0.0, 0.0, 16.0, 0.0); // centre (x, z), côté, actif

// `at` : place dans le monde (x, z) ; `foot` : largeur d'un pixel sur l'eau, `length(fwidth(world.xz))`.
// Au loin, une ride plus fine qu'un pixel scintillerait : elle s'éteint avant.
vec2 water_stir(vec2 at, float foot) {
	vec2 k = (at - stir_frame.xy) / stir_frame.z;
	if (stir_frame.w <= 0.0 || max(abs(k.x), abs(k.y)) > 0.5) {
		return vec2(0.0);
	}
	return textureLod(stir_map, k + 0.5, 0.0).xy * (1.0 - smoothstep(0.05, 0.20, foot));
}
