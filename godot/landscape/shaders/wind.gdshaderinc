// Vent à deux échelles : une houle large qui traverse le paysage, puis le frisson propre à chaque plante.
// Direction et force viennent de la météo (`wx_wind`, `wx_gust`).
#include "weather.gdshaderinc"

uniform float wind_power = 1.0;

float wind_gust(vec2 w, float time) {
	vec2 dir = wind_dir();
	float along = dot(w, dir);
	float across = dot(w, vec2(-dir.y, dir.x));
	float swell = sin(along * 0.23 - time * 1.35 + sin(across * 0.17 + time * 0.21) * 1.4);
	float slow = sin(along * 0.041 - time * 0.37 + across * 0.03);
	return clamp(0.52 + 0.33 * swell + 0.25 * slow, 0.0, 1.2);
}

vec2 wind_at(vec2 w, float seed, float time) {
	vec2 dir = wind_dir();
	float force = wind_force();
	float shiver = sin(time * (3.1 + seed * 1.9) * (0.7 + 0.3 * force) + seed * 40.0 + dot(w, dir) * 0.9);
	vec2 push = wind_power * force * (dir * (0.08 + 0.26 * wind_gust(w, time)) + vec2(-dir.y, dir.x) * 0.06 * shiver + dir * 0.05 * shiver);
	return push * min(1.0, 0.55 / max(length(push), 0.001));
}
