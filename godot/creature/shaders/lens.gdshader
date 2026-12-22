shader_type canvas_item;
// Fin de chaîne photographique : vignettage léger et grain fin.
uniform sampler2D screen : hint_screen_texture, filter_nearest;

float rand(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
	vec2 q = (SCREEN_UV - 0.5) * vec2(1.0, 0.72);
	c *= 1.0 - dot(q, q) * 0.85;
	float g = rand(FRAGCOORD.xy) + rand(FRAGCOORD.xy + 17.3) - 1.0;
	COLOR = vec4(c + g * 0.012, 1.0);
}
