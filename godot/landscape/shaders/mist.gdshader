shader_type fog;
// Brume en nappes : épaisse sur l'eau et dans les creux, nulle sur les buttes, étirée par le vent.

#include "ground.gdshaderinc"

uniform float strength = 0.018;
// L'œil : la nappe s'efface près de lui, pour ne pas voiler ce qu'on joue.
uniform vec3 eye = vec3(0.0, -1000.0, 0.0);

float swirl(vec3 p) {
	float low = tone_noise(p.xz * 0.045 + p.y * 0.21);
	float fine = tone_noise(p.xz * 0.16 - p.y * 0.47 + 9.0);
	return low * 0.68 + fine * 0.32;
}

void fog() {
	vec2 w = WORLD_POSITION.xz;
	vec2 uv = map_uv(w);
	float land = textureLod(map_a, uv, 0.0).x;
	float level = river_level(w.y);
	float up = WORLD_POSITION.y - max(land, level);
	float over = WORLD_POSITION.y - level;
	vec3 drift = WORLD_POSITION - vec3(TIME * 0.35, 0.0, TIME * 0.12);
	float body = smoothstep(0.38, 0.72, swirl(drift));
	// Nappe collée à l'eau, puis un second banc plus mince, détaché, au-dessus du lit.
	float hollow = smoothstep(2.6, 0.2, land - level);
	float sheet = exp(-max(up, 0.0) * 1.5) * hollow;
	float shelf = exp(-pow((over - 3.4 - 0.8 * swirl(drift * 0.4)) / 0.5, 2.0)) * smoothstep(4.5, 1.0, land - level) * 0.35;
	float edge = smoothstep(0.5, 0.42, max(abs(uv.x - 0.5), abs(uv.y - 0.5)));
	DENSITY = strength * (sheet * (0.25 + 1.1 * body) + shelf * body) * edge * step(-0.3, up);
	DENSITY *= smoothstep(4.0, 22.0, distance(WORLD_POSITION, eye));
	ALBEDO = vec3(0.93, 0.95, 0.98);
}
