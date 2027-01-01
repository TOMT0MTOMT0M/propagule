shader_type spatial;
// Le morceau tenu dans la gueule (spec 054, règle 20) : cuir d'un côté, chair de l'autre. Maillage : `scripts/flap.gd`,
// dont les UV disent le côté (en travers, cuir de 0 à 0,5) et l'éloignement de la gueule (0 à 1).

#include "organic.gdshaderinc"

uniform vec2 span = vec2(0.10, 0.25); // largeur et longueur, en mètres : le grain ne s'étire pas
uniform vec3 hide_tint : source_color = vec3(0.30, 0.24, 0.18);
uniform vec3 meat_red : source_color = vec3(0.415, 0.145, 0.115);
uniform vec3 meat_dark : source_color = vec3(0.265, 0.060, 0.049);
uniform vec3 fascia : source_color = vec3(0.58, 0.45, 0.41);

void fragment() {
	vec3 p = vec3(cos(UV.x * TAU) * 0.5 * span.x, UV.y * span.y, sin(UV.x * TAU) * 0.3 * span.x);
	// Les faisceaux filent le long du morceau : c'est le sens où il a été tiré.
	vec4 belly_of = noise_d(p * vec3(1.0, 0.16, 1.0) / 0.026 + 3.0);
	vec4 bundle = noise_d(p * vec3(1.0, 0.10, 1.0) / 0.0055 + 7.0);
	vec3 col = mix(meat_red, meat_dark, clamp(0.45 + belly_of.x * 0.9, 0.0, 1.0));
	col *= max(1.0 + bundle.x * 0.7, 0.55);
	float veil = smoothstep(0.18, 0.42, belly_of.x + 0.25 * bundle.x) * 0.40;
	veil = max(veil, (1.0 - smoothstep(0.0, 0.05, abs(belly_of.x))) * 0.30);
	col = mix(col, fascia, veil);
	float rough = 0.50;
	// Le cuir s'arrête avant le bout, en déchirure, et un peu de derme pâle le borde.
	float side = min(UV.x, 0.5 - UV.x) * 2.0; // 0 au bord, 0,5 au milieu du cuir ; négatif sur la chair
	float hide = min(side, (0.86 - UV.y) * 1.2) + 0.10 * belly_of.x + 0.05 * bundle.x;
	float fine = noise_d(p * vec3(1.0, 0.35, 1.0) / 0.0035).x;
	vec3 leather = hide_tint * (1.0 + 0.55 * fine + 0.25 * belly_of.x);
	float soiled = clamp(0.20 + 0.7 * belly_of.x + 0.35 * (1.0 - UV.y), 0.0, 1.0);
	leather = mix(leather, leather * vec3(0.34, 0.20, 0.17), soiled);
	col = mix(col, fascia * 0.9, smoothstep(0.0, 0.03, hide));
	col = mix(col, leather, smoothstep(0.04, 0.07, hide));
	rough = mix(rough, 0.72, smoothstep(0.04, 0.07, hide));
	vec3 grain = (TANGENT * bundle.y + BINORMAL * bundle.z * 0.1) * 0.20;
	NORMAL = normalize(NORMAL - grain);
	ALBEDO = clamp(col, vec3(0.003), vec3(0.9));
	ROUGHNESS = rough;
	SPECULAR = 0.28;
}
