// Vent à deux échelles : une houle large qui traverse le paysage, puis le frisson propre à chaque plante.
uniform float wind_power = 1.0;
const vec2 WIND_DIR = vec2(0.86, -0.51);

float wind_gust(vec2 w, float time) {
	float along = dot(w, WIND_DIR);
	float across = dot(w, vec2(-WIND_DIR.y, WIND_DIR.x));
	float swell = sin(along * 0.23 - time * 1.35 + sin(across * 0.17 + time * 0.21) * 1.4);
	float slow = sin(along * 0.041 - time * 0.37 + across * 0.03);
	return clamp(0.52 + 0.33 * swell + 0.25 * slow, 0.0, 1.2);
}

vec2 wind_at(vec2 w, float seed, float time) {
	float shiver = sin(time * (3.1 + seed * 1.9) + seed * 40.0 + dot(w, WIND_DIR) * 0.9);
	return wind_power * (WIND_DIR * (0.08 + 0.26 * wind_gust(w, time)) + vec2(-WIND_DIR.y, WIND_DIR.x) * 0.06 * shiver + WIND_DIR * 0.05 * shiver);
}
