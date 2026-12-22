shader_type canvas_item;
// Gouttes sur l'objectif : peu nombreuses, elles déforment à peine l'image et coulent lentement.
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float amount = 0.0;

float h(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 aspect = vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	vec2 p = SCREEN_UV * aspect * 7.0;
	vec2 cell = floor(p);
	float seed = h(cell);
	float age = fract(TIME * (0.05 + 0.05 * h(cell + 3.0)) + seed);
	vec2 c = cell + 0.25 + 0.5 * vec2(h(cell + 1.0), h(cell + 2.0));
	c.y += age * age * 0.15;
	vec2 d = (p - c) * vec2(1.0, 0.85);
	float r = 0.04 + 0.09 * h(cell + 5.0);
	float inside = smoothstep(r, r * 0.6, length(d)) * step(seed, amount * 0.22) * (1.0 - age);
	vec2 uv = SCREEN_UV - d / aspect / 7.0 * 1.6 * inside;
	vec3 col = textureLod(screen, uv, inside * 1.2).rgb * (1.0 + inside * 0.12 * smoothstep(0.0, r, d.y));
	COLOR = vec4(col, inside);
}
