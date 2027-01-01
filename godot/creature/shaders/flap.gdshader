shader_type spatial;
render_mode cull_disabled;
// Le morceau tenu dans la gueule (spec 054, règle 20) : le cuir et le poil de la bête d'un côté, avec son motif, la chair
// de la plaie de l'autre, le bout en charpie. Maillage et attributs : `scripts/flap.gd`.

#include "organic.gdshaderinc"

uniform vec4 mouth = vec4(0.0);
#include "pigment.gdshaderinc"

uniform vec2 span = vec2(0.10, 0.25); // largeur et longueur, en mètres : le grain ne s'étire pas
// La chair des plaies : mêmes teintes que `skin_bitten.gdshader`, même recette que `bite_pixel.gdshaderinc`.
uniform vec3 meat_red : source_color = vec3(0.308, 0.122, 0.131);
uniform vec3 meat_dark : source_color = vec3(0.202, 0.066, 0.080);
uniform vec3 fascia : source_color = vec3(0.42, 0.345, 0.345);
uniform vec3 suet : source_color = vec3(0.46, 0.380, 0.335);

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
		// Les fibres de la plaie, un peu en biais et qui ondulent : tirées droit d'un bout à l'autre, elles font du bois.
		vec3 f = normalize(vec3(0.28, 1.0, 0.0));
		vec3 from = own + noise_d(own / 0.075 + 3.0).yzw * 0.0060 + noise_d(own / 0.019 + 8.0).yzw * 0.0010;
		float t_f = dot(from, f);
		vec3 c = from - f * t_f;
		vec4 belly_of = noise_d(c / 0.030 + f * t_f / 0.20 + 9.0);
		vec4 bundle = noise_d(c / 0.0060 + f * t_f / 0.050 + 2.0);
		vec4 thread_b = noise_d(c / 0.0020 + f * t_f / 0.022 + 5.0);
		vec4 patchy = noise_d(own / 0.045 + 21.0);
		// Arrachée du fond : la teinte d'une plaie à mi-profondeur.
		vec3 meat = mix(meat_red, meat_dark, clamp(0.45 + belly_of.x * 0.9, 0.0, 1.0));
		meat *= clamp(1.0 + bundle.x * 0.65 + thread_b.x * 0.45, 0.60, 1.22);
		float seam = (1.0 - smoothstep(0.0, 0.040, abs(belly_of.x))) * smoothstep(0.0, 0.3, patchy.x);
		float veil = smoothstep(0.14, 0.40, patchy.x + 0.22 * bundle.x) * 0.26;
		meat = mix(meat, fascia * (1.0 + thread_b.x * 0.5), max(seam * 0.18, veil));
		float pool_b = smoothstep(0.08, 0.34, 0.07 - belly_of.x * 0.6 - bundle.x * 0.5 - patchy.x * 0.3);
		meat *= 1.0 - 0.22 * pool_b;
		if (kind > 0.5) {
			// Un fil : viande ou tendon.
			meat = mix(meat, fascia * 0.9, step(0.5, fract(floor(UV.y) * 0.618)) * 0.7);
		}
		// Le cuir, vu en tranche au bord : derme et gras pâles. Il cède avant le bout.
		float side = min(UV.x, 0.5 - UV.x) * 2.0;
		float hide = kind > 0.5 ? -1.0 : min(side, (0.88 - UV.y) * 1.3) + 0.05 * belly_of.x + 0.04 * bundle.x;
		vec3 leather = tint * (0.94 + 0.14 * thread_b.x + 0.08 * bundle.x);
		leather = mix(leather, leather * vec3(0.62, 0.46, 0.41), soiled);
		meat *= 0.85; // mince et pleine de jour, elle paraîtrait plus vive que la plaie
		float skin_side = smoothstep(0.025, 0.045, hide);
		vec3 col = mix(meat, suet * (0.9 + 0.5 * thread_b.x), smoothstep(-0.045, -0.01, hide) * 0.60);
		ALBEDO = clamp(mix(col, leather, skin_side), vec3(0.003), vec3(0.9));
		vec3 grain = bundle.yzw * 0.17 + thread_b.yzw * 0.10 + belly_of.yzw * 0.12;
		NORMAL = bump(VERTEX, normalize(NORMAL), own, grain * mix(1.0, 0.4, skin_side), 1.0);
		ROUGHNESS = mix(mix(0.64, 0.44, pool_b), 0.78, skin_side);
		SPECULAR = mix(0.27, 0.15, skin_side);
		// Mince et mouillée, la chair prend la lumière des deux faces.
		BACKLIGHT = mix(meat * 0.07, tint * 0.10, skin_side);
	}
}
