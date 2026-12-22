#include "tone.gdshaderinc"
#include "weather.gdshaderinc"

// Cartes du terrain et couverture végétale, partagées par le sol, les plantes et les objets.
uniform sampler2D map_a : filter_linear, repeat_disable; // hauteur, humidité, ruissellement, roche
uniform sampler2D map_b : filter_linear, repeat_disable; // pente x, pente z, occlusion, taches
uniform float map_size = 384.0;

vec2 map_uv(vec2 w) {
	return w / map_size + 0.5;
}

float river_level(float z) {
	return 0.003 * z + wx_river;
}

// Flaque : part d'eau stagnante dans les replats bas. Le sol la dessine, l'herbe s'y couche.
float puddle_at(vec2 w, vec2 slope, float over, float tracked) {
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
	return dry_enough * (1.0 - a.w) * mix(0.28, 1.0, bare) * smoothstep(1.05, 0.55, length(b.xy));
}

// 0 : pré gras, 1 : paille. Le relief décide, l'eau reverdit, plaques et zones cassent l'uniformité.
float meadow_dry(vec4 a, vec4 b, vec2 w) {
	vec2 zones = tone_zones(w);
	float bank = smoothstep(2.2, 0.3, a.x - river_level(w.y));
	return clamp(0.52 - a.y * 1.1 + (b.w - 0.5) * 0.6 + zones.x * 1.1 + zones.y * 1.3 - bank * 0.45, 0.0, 1.0);
}

vec3 meadow_tint(vec4 a, vec4 b, vec2 w) {
	float dry = meadow_dry(a, b, w);
	vec3 lush = vec3(0.036, 0.074, 0.018);
	vec3 plain = vec3(0.088, 0.108, 0.032);
	vec3 straw = vec3(0.168, 0.142, 0.080);
	vec3 color = dry < 0.55 ? mix(lush, plain, dry / 0.55) : mix(plain, straw, (dry - 0.55) / 0.45);
	// Quelques plaques roussies.
	return mix(color, vec3(0.120, 0.070, 0.036), smoothstep(0.70, 0.86, tone_noise(w * 0.19 + 53.0)) * 0.55);
}
