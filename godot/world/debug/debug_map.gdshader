shader_type canvas_item;
// La carte à plat du monde de debug : les teintes des biomes du satellite (`satellite/tints.gd`),
// un ombrage du relief, la mer, les lacs et les rivières.

uniform sampler2D soil_tint : filter_linear, repeat_enable;
uniform sampler2D leaf_tint : filter_linear, repeat_enable;
uniform sampler2D growth_tint : filter_linear, repeat_enable;
uniform sampler2D ground_map : filter_nearest, repeat_enable;
uniform sampler2D height_map : filter_linear, repeat_enable;
/** Coin et taille de la vue, en parts de la carte. */
uniform vec2 view_from = vec2(0.0);
uniform vec2 view_size = vec2(1.0);

const vec2 CELLS = vec2(1344.0, 672.0);

void fragment() {
	vec2 at = view_from + UV * view_size;
	float h = texture(height_map, at).r;
	float east = texture(height_map, at + vec2(1.0 / CELLS.x, 0.0)).r;
	float south = texture(height_map, at + vec2(0.0, 1.0 / CELLS.y)).r;
	float shade = clamp(1.0 + ((h - east) + (h - south)) * 0.012, 0.5, 1.5);
	int water = int(texture(ground_map, at).r * 255.0 + 0.5);
	vec4 soil = texture(soil_tint, at);
	vec3 col = mix(soil.rgb, texture(leaf_tint, at).rgb, clamp(texture(growth_tint, at).x, 0.0, 1.0));
	col *= shade;
	if (water == 1) {
		col = mix(vec3(0.030, 0.085, 0.150), vec3(0.005, 0.020, 0.055), clamp(-h / 60.0, 0.0, 1.0));
		col = mix(col, vec3(0.70, 0.75, 0.80), soil.a);
	} else if (water == 2) {
		col = vec3(0.035, 0.130, 0.230);
	} else if (water == 3) {
		col = vec3(0.050, 0.150, 0.260);
	}
	COLOR = vec4(pow(col * 1.9, vec3(1.0 / 2.2)), 1.0);
}
