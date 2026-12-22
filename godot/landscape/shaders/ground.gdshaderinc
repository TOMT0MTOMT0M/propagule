// Cartes du terrain et couverture végétale, partagées par le sol, les plantes et les objets.
uniform sampler2D map_a : filter_linear, repeat_disable; // hauteur, humidité, ruissellement, roche
uniform sampler2D map_b : filter_linear, repeat_disable; // pente x, pente z, occlusion, taches
uniform float map_size = 384.0;

vec2 map_uv(vec2 w) {
	return w / map_size + 0.5;
}

float river_level(float z) {
	return 0.003 * z;
}

// Part du sol couverte d'herbe : ni roche, ni grève, ni pente raide.
float meadow(vec4 a, vec4 b, float z) {
	float over = a.x - river_level(z);
	float dry_enough = smoothstep(0.30, 0.95, over + (b.w - 0.5) * 0.7);
	float bare = smoothstep(0.20, 0.38, b.w + a.y * 0.25);
	return dry_enough * (1.0 - a.w) * mix(0.28, 1.0, bare) * smoothstep(1.05, 0.55, length(b.xy));
}

vec3 meadow_tint(vec4 a, vec4 b) {
	float dry = clamp(0.92 - a.y * 1.4 + (b.w - 0.5) * 0.9, 0.0, 1.0);
	return mix(vec3(0.060, 0.092, 0.022), vec3(0.185, 0.150, 0.062), dry);
}
