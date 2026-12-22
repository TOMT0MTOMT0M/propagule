shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Onde de choc dans l'air : une bulle qui ne se voit qu'à son bord, par la déformation du fond.
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float strength = 1.0;

void fragment() {
	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0);
	float edge = rim * smoothstep(0.0, 0.25, abs(dot(NORMAL, VIEW)));
	vec2 push = NORMAL.xy * edge * strength * 0.05;
	ALBEDO = textureLod(screen, SCREEN_UV - push, 0.0).rgb * (1.0 + edge * strength * 0.35);
	ALPHA = clamp(edge * strength * 3.0, 0.0, 1.0);
}
