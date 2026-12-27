#include "tone.gdshaderinc"
#include "weather.gdshaderinc"

// Cartes du terrain et couverture végétale, partagées par le sol, les plantes et les objets.
uniform sampler2D map_a : filter_linear, repeat_disable; // hauteur, humidité, ruissellement, roche
uniform sampler2D map_b : filter_linear, repeat_disable; // pente x, pente z, occlusion, taches
uniform float map_size = 384.0;
// Zones de teinte cuites sur l'emprise de `map_a` (tone_bake.gd) : r, g `tone_zones`, b plaques roussies.
uniform sampler2D tone_map : hint_default_black, filter_linear, repeat_disable;
uniform bool tone_baked = false;

// Le lieu (place.gd).
uniform vec3 site_soil = vec3(1.0);
uniform vec3 site_stone = vec3(1.0);
uniform vec3 site_moss = vec3(1.0);
uniform vec3 site_silt = vec3(1.0);
uniform vec3 site_lush = vec3(0.036, 0.074, 0.018);
uniform vec3 site_plain = vec3(0.088, 0.108, 0.032);
uniform vec3 site_straw = vec3(0.168, 0.142, 0.080);
uniform vec3 site_burnt = vec3(0.120, 0.070, 0.036);
uniform vec3 site_woods_a = vec3(0.026, 0.036, 0.013);
uniform vec3 site_woods_b = vec3(0.060, 0.066, 0.022);
uniform float site_meadow = 1.0;
uniform float site_frost = 0.0;
uniform float site_crust = 0.0;
uniform vec3 site_band = vec3(1.0);
// Matières qui jouent « litière » et « limon » au lieu de la couche 0 et 4 (place.gd, `ground_kit`).
uniform int litter_layer = 0;
uniform float litter_scale = 0.62;
uniform vec3 litter_tint = vec3(1.0);
uniform int silt_layer = 4;
uniform float silt_scale = 0.62;
uniform vec3 silt_tint = vec3(1.0);
uniform vec3 site_absorb = vec3(0.85, 0.72, 1.25);
uniform vec3 site_body = vec3(0.020, 0.021, 0.011);
uniform float site_film = 0.0;
uniform float site_scum = 0.0;
uniform vec3 site_shine = vec3(0.0);
uniform vec3 site_sky = vec3(1.0);

// Givre qui ne fond pas : plaques sur les replats, plus larges à mesure que le lieu est froid.
float frost_at(vec3 world, float up) {
	if (site_frost <= 0.0) {
		return 0.0;
	}
	float patchy = tone_noise(world.xz * 0.16) * 0.6 + tone_noise(world.xz * 0.7 + 9.0) * 0.28 + tone_noise(world.xz * 3.1) * 0.12;
	return smoothstep(0.02, 0.10, site_frost * 0.82 - patchy + (up - 0.9) * 0.9);
}

vec2 map_uv(vec2 w) {
	return w / map_size + 0.5;
}

float river_level(float z) {
	return 0.003 * z + wx_river;
}

// Flaque : part d'eau stagnante dans les replats bas. Le sol la dessine, l'herbe s'y couche.
float puddle_at(vec2 w, vec2 slope, float over, float tracked) {
#ifdef OPEN_WORLD
	return open_puddle(w, wx_puddle, over, tracked).x;
#endif
	if (wx_puddle <= 0.001 || over <= 0.0) {
		return 0.0;
	}
	float basin = tone_noise(w * 0.55 + 3.0) * 0.7 + tone_noise(w * 1.9) * 0.3 + tracked * 0.35;
	return smoothstep(0.71 - 0.30 * wx_puddle, 0.75 - 0.30 * wx_puddle, basin) * smoothstep(0.52, 0.14, length(slope));
}

// Part du sol couverte d'herbe : ni roche, ni grève, ni pente raide.
float meadow(vec4 a, vec4 b, float z) {
	float over = a.x - river_level(z);
	float dry_enough = smoothstep(0.30, 0.95, over + (b.w - 0.5) * 0.7);
	float bare = smoothstep(0.20, 0.38, b.w + a.y * 0.25);
	return dry_enough * (1.0 - a.w) * mix(0.28, 1.0, bare) * smoothstep(1.05, 0.55, length(b.xy)) * min(site_meadow, 1.0);
}

// 0 : pré gras, 1 : paille. Le relief décide, l'eau reverdit, plaques et zones cassent l'uniformité.
// `zones` : `tone_zones(w)`, à passer quand l'appelant l'a déjà calculé (cinq bruits).
float meadow_dry_zoned(vec4 a, vec4 b, vec2 w, vec2 zones) {
	float bank = smoothstep(2.2, 0.3, a.x - river_level(w.y));
	return clamp(0.52 - a.y * 1.1 + (b.w - 0.5) * 0.6 + zones.x * 1.1 + zones.y * 1.3 - bank * 0.45, 0.0, 1.0);
}

float meadow_dry(vec4 a, vec4 b, vec2 w) {
	return meadow_dry_zoned(a, b, w, tone_zones(w));
}

// La teinte du pré pour une sécheresse déjà connue (`meadow_dry`) : elle n'est pas recalculée.
// `burnt` : le bruit des plaques roussies, `tone_noise(w * 0.19 + 53.0)` ou le canal b de `tone_map`.
vec3 meadow_tint_burnt(float dry, float burnt) {
	vec3 color = dry < 0.55 ? mix(site_lush, site_plain, dry / 0.55) : mix(site_plain, site_straw, (dry - 0.55) / 0.45);
	// Quelques plaques roussies.
	return mix(color, site_burnt, smoothstep(0.70, 0.86, burnt) * 0.55);
}

vec3 meadow_tint_dry(float dry, vec2 w) {
	return meadow_tint_burnt(dry, tone_noise(w * 0.19 + 53.0));
}

// Sécheresse et teinte du pré en une lecture de la carte cuite au lieu de six bruits ; sans carte,
// les bruits. `uv` : `map_uv(w)`.
vec3 meadow_tint_at(vec4 a, vec4 b, vec2 w, vec2 uv, out float dry) {
	if (!tone_baked) {
		dry = meadow_dry(a, b, w);
		return meadow_tint_dry(dry, w);
	}
	vec3 baked = textureLod(tone_map, uv, 0.0).rgb;
	dry = meadow_dry_zoned(a, b, w, baked.rg);
	return meadow_tint_burnt(dry, baked.b);
}

vec3 meadow_tint(vec4 a, vec4 b, vec2 w) {
	return meadow_tint_dry(meadow_dry(a, b, w), w);
}
