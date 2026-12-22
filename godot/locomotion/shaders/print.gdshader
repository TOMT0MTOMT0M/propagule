shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Empreinte : terre tassée, trois doigts vers l'avant (+Z de l'instance).

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float d = length(p * vec2(1.0, 1.15) + vec2(0.0, 0.25)) - 0.38;
	for (int i = -1; i <= 1; i++) {
		vec2 dir = vec2(float(i) * 0.5, 0.86);
		vec2 q = p - dir * clamp(dot(p, dir), 0.0, 0.75);
		d = min(d, length(q) - 0.15);
	}
	ALBEDO = vec3(0.045, 0.032, 0.022);
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
	ALPHA = smoothstep(0.10, -0.08, d) * 0.72 * COLOR.a;
}
