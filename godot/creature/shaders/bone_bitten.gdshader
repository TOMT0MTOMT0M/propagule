shader_type spatial;
// Un os au fond d'une plaie (spec 054) : ivoire terni, encore couvert par places d'un film de chair et de sang.

#include "organic.gdshaderinc"

uniform vec3 ivory : source_color = vec3(0.53, 0.435, 0.380);
uniform vec3 film_tone : source_color = vec3(0.235, 0.095, 0.100);

varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec4 broad = noise_d(local / 0.030);
	vec4 streak = noise_d(local * vec3(1.0, 0.18, 1.0) / 0.006 + 5.0);
	vec4 pore = noise_d(local / 0.0022 + 9.0);
	// À demi pris dans la chair : le film remonte par les flancs de l'os et laisse le dessus à nu.
	float flank = 1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float film = smoothstep(-0.20, 0.26, broad.x + 0.45 * streak.x + (flank - 0.35) * 0.55);
	vec3 col = ivory * (1.0 + 0.40 * streak.x + 0.20 * pore.x + 0.45 * noise_d(local / 0.055 + 31.0).x);
	col = mix(col, film_tone * (1.0 + 0.5 * streak.x), film * 0.80);
	NORMAL = bump(VERTEX, normalize(NORMAL), local, streak.yzw * 0.10 + pore.yzw * 0.05, 1.0);
	ALBEDO = col;
	ROUGHNESS = mix(0.55, 0.34, film);
	SPECULAR = 0.16;
}
