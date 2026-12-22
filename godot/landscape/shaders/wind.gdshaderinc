// Vent : une houle large qui traverse le pré, plus un frisson propre à chaque plante.
uniform float wind_power = 1.0;
const vec2 WIND_DIR = vec2(0.86, -0.51);

vec2 wind_at(vec2 w, float seed, float time) {
	float along = dot(w, WIND_DIR);
	float across = dot(w, vec2(-WIND_DIR.y, WIND_DIR.x));
	float swell = sin(along * 0.23 - time * 1.35 + sin(across * 0.17 + time * 0.21) * 1.4);
	float gust = 0.55 + 0.45 * swell;
	float shiver = sin(time * (3.1 + seed * 1.9) + seed * 40.0 + along * 0.9);
	return wind_power * (WIND_DIR * (0.10 + 0.24 * gust) + vec2(-WIND_DIR.y, WIND_DIR.x) * 0.06 * shiver + WIND_DIR * 0.05 * shiver);
}
