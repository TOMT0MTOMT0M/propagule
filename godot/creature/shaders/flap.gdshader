shader_type spatial;
render_mode cull_disabled;
// Le morceau tenu dans la gueule (spec 054, règle 20) : le cuir et le poil de la bête d'un côté, avec son motif, la chair
// de la plaie de l'autre, le bout en charpie. Maillage et attributs : `scripts/flap.gd`.

#include "organic.gdshaderinc"

uniform vec4 mouth = vec4(0.0);
#include "pigment.gdshaderinc"

uniform vec2 span = vec2(0.10, 0.25); // largeur et longueur, en mètres : le grain ne s'étire pas
// La chair du fond des plaies : mêmes teintes, même recette que `bite_pixel.gdshaderinc`.
uniform vec3 meat_red : source_color = vec3(0.415, 0.145, 0.115);
uniform vec3 meat_dark : source_color = vec3(0.265, 0.060, 0.049);
uniform vec3 fascia : source_color = vec3(0.58, 0.45, 0.41);
uniform vec3 suet : source_color = vec3(0.62, 0.51, 0.42);

varying vec3 own;
varying vec4 coat; // place au repos, motif

void vertex() {
	own = vec3(cos(UV.x * TAU) * 0.5 * span.x, UV.y * span.y, sin(UV.x * TAU) * 0.3 * span.x);
	coat = CUSTOM0;
}

void fragment() {
	float kind = UV2.x;
	vec3 tint = pigment_at(coat.xyz, coat.w, UV2.y, 0.0);
	// Salie contre la gueule et par petites taches ; ailleurs, la robe de la bête se lit.
	float soiled = max(1.0 - smoothstep(0.0, 0.16, UV.y), 0.7 * smoothstep(0.22, 0.40, noise_d(own / 0.018 + 3.0).x));
	if (kind > 1.5) {
		// Un poil : sa racine dans l'ombre, sali près de la gueule.
		vec3 hair = tint * mix(0.70, 1.12, UV.x);
		ALBEDO = mix(hair, hair * vec3(0.62, 0.46, 0.41), soiled);
		ROUGHNESS = 0.80;
		SPECULAR = 0.12;
		BACKLIGHT = tint * 0.5;
	} else {
		vec3 f = vec3(0.0, 1.0, 0.0);
		vec3 c = own - f * own.y;
		vec4 belly_of = noise_d(c / 0.030 + f * own.y / 0.30 + 9.0);
		vec4 bundle = noise_d(c / 0.0060 + f * own.y / 0.075 + 2.0);
		vec4 thread_b = noise_d(c / 0.0020 + f * own.y / 0.030 + 5.0);
		vec4 patchy = noise_d(own / 0.045 + 21.0);
		vec3 meat = mix(meat_red, meat_dark, clamp(0.15 + belly_of.x * 0.9, 0.0, 1.0));
		meat *= max(1.0 + bundle.x * 0.70 + thread_b.x * 0.50, 0.62);
		float seam = (1.0 - smoothstep(0.0, 0.050, abs(belly_of.x))) * smoothstep(-0.25, 0.2, patchy.x);
		float veil = smoothstep(0.10, 0.40, patchy.x + 0.25 * bundle.x) * 0.35;
		meat = mix(meat, fascia * (1.0 + thread_b.x * 0.5), max(seam * 0.30, veil));
		if (kind > 0.5) {
			// Un fil : viande ou tendon.
			meat = mix(meat, fascia * 0.9, step(0.5, fract(floor(UV.y) * 0.618)) * 0.7);
		}
		// Le cuir, vu en tranche au bord : derme et gras pâles. Il cède avant le bout.
		float side = min(UV.x, 0.5 - UV.x) * 2.0;
		float hide = kind > 0.5 ? -1.0 : min(side, (0.88 - UV.y) * 1.3) + 0.05 * belly_of.x + 0.04 * bundle.x;
		vec3 leather = tint * (0.88 + 0.35 * thread_b.x + 0.2 * bundle.x);
		leather = mix(leather, leather * vec3(0.62, 0.46, 0.41), soiled);
		meat *= 0.80; // mince et pleine de jour, elle paraîtrait plus vive que la plaie
		float skin_side = smoothstep(0.025, 0.045, hide);
		vec3 col = mix(meat, suet * (0.9 + 0.5 * thread_b.x), smoothstep(-0.045, -0.01, hide) * 0.75);
		ALBEDO = clamp(mix(col, leather, skin_side), vec3(0.003), vec3(0.9));
		vec3 grain = bundle.yzw * 0.17 + thread_b.yzw * 0.10 + belly_of.yzw * 0.12;
		NORMAL = bump(VERTEX, normalize(NORMAL), own, grain * mix(1.0, 0.4, skin_side), 1.0);
		ROUGHNESS = mix(0.50, 0.78, skin_side);
		SPECULAR = mix(0.32, 0.15, skin_side);
		// Mince et mouillée, la chair prend la lumière des deux faces.
		BACKLIGHT = mix(meat * 0.28, tint * 0.10, skin_side);
	}
}
