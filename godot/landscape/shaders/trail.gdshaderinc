// Carte de déformation autour de la créature (trail.gd) : r empreinte, g herbe couchée, ba sens du couché.
uniform sampler2D trail : filter_linear, repeat_enable;
uniform sampler2D waves : filter_linear, repeat_enable;
uniform vec4 trail_frame = vec4(0.0, 0.0, 16.0, 0.0); // centre, côté, actif

float trail_mask(vec2 w) {
	vec2 k = abs(w - trail_frame.xy) / (trail_frame.z * 0.5);
	return smoothstep(0.99, 0.88, max(k.x, k.y)) * trail_frame.w;
}

vec4 trail_at(vec2 w) {
	float m = trail_mask(w);
	return m > 0.0 ? textureLod(trail, w / trail_frame.z, 0.0) * vec4(m, m, 1.0, 1.0) : vec4(0.0);
}
