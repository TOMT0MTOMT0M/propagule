shader_type spatial;
render_mode cull_disabled;
// Le lambeau tenu dans la gueule (spec 054, règle 20) : chair d'un côté, cuir de l'autre. Le maillage vient de
// `locomotion/mouthful.gd` ; face avant : le cuir. UV : en travers, puis de la gueule au bout libre, de 0 à 1.

#include "organic.gdshaderinc"

uniform vec2 span = vec2(0.10, 0.25); // largeur et longueur, en mètres : le grain ne s'étire pas
uniform vec3 hide_tint : source_color = vec3(0.30, 0.24, 0.18);
uniform vec3 meat_red : source_color = vec3(0.415, 0.145, 0.115);
uniform vec3 meat_dark : source_color = vec3(0.265, 0.060, 0.049);
uniform vec3 fascia : source_color = vec3(0.58, 0.45, 0.41);

void fragment() {
	vec3 p = vec3((UV.x - 0.5) * span.x, UV.y * span.y, FRONT_FACING ? 0.0 : 0.4);
	// Les faisceaux filent le long du lambeau : c'est le sens où il a été tiré.
	vec4 belly_of = noise_d(p * vec3(1.0, 0.12, 1.0) / 0.026 + 3.0);
	vec4 bundle = noise_d(p * vec3(1.0, 0.08, 1.0) / 0.0055 + 7.0);
	vec3 col = mix(meat_red, meat_dark, clamp(0.35 + belly_of.x * 0.9, 0.0, 1.0));
	col *= max(1.0 + bundle.x * 0.6, 0.6);
	col = mix(col, fascia, smoothstep(0.20, 0.45, belly_of.x + 0.2 * bundle.x) * 0.40);
	float rough = 0.48;
	if (FRONT_FACING) {
		// Le cuir, souillé près de la gueule et sur ses bords.
		float fine = noise_d(p / 0.004).x;
		vec3 leather = hide_tint * (1.0 + 0.35 * fine + 0.3 * belly_of.x);
		float rim = smoothstep(0.34, 0.50, abs(UV.x - 0.5) + 0.10 * bundle.x);
		float soiled = clamp(0.35 + 0.8 * belly_of.x + rim + 0.3 * (1.0 - UV.y), 0.0, 1.0);
		col = mix(leather, col * 0.55, soiled * 0.8);
		rough = mix(0.75, 0.55, soiled);
	}
	vec3 grain = (TANGENT * bundle.y + BINORMAL * bundle.z * 0.1) * 0.16;
	NORMAL = normalize(NORMAL - grain);
	ALBEDO = clamp(col, vec3(0.003), vec3(0.9));
	ROUGHNESS = rough;
	SPECULAR = 0.28;
}
