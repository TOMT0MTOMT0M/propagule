shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_always, cull_back, shadows_disabled;
// L'ombre du corps hérité : un contour pâle et un voile à peine visible. Toujours DERRIÈRE
// l'animal : là où la scène montre quelque chose au-dessus du sol, l'ombre ne dessine rien.

uniform vec3 tone : source_color = vec3(0.62, 0.92, 0.90);
uniform float strength = 0.0;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

void fragment() {
	float depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	// Profondeur inversée : 0 est le lointain, rien n'y a été dessiné.
	if (depth > 0.0) {
		vec4 seen = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
		float height = (INV_VIEW_MATRIX * vec4(seen.xyz / seen.w, 1.0)).y;
		if (height > 0.012) {
			discard;
		}
	}
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, 3.0);
	ALBEDO = tone;
	ALPHA = (0.04 + rim * 0.5) * strength;
}
