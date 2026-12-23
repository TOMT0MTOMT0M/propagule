shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_always, cull_back, shadows_disabled;
// L'ombre du corps hérité autour du corps choisi : un contour pâle, presque rien au milieu. Elle
// ne se lit que là où le corps choisi ne la remplit pas.

uniform vec3 tone : source_color = vec3(0.62, 0.92, 0.90);
uniform float strength = 0.0;

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.2);
	ALBEDO = tone;
	ALPHA = (0.07 + rim * 0.55) * strength;
}
