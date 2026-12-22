shader_type spatial;
render_mode unshaded, blend_mul, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled;
// Ombres des nuages qui glissent sur le paysage : un voile plein écran multiplie l'image là où le bruit,
// projeté dans l'axe du soleil, fait passer un nuage. Approximation d'écran : un seul shader pour le sol,
// l'herbe, les arbres et l'eau, au prix d'assombrir aussi un peu la lumière du ciel.

#include "tone.gdshaderinc"

uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 sun_dir = vec3(0.0, 0.25, 1.0);
global uniform float wx_cloud;
global uniform vec3 wx_wind;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = textureLod(depth_map, SCREEN_UV, 0.0).r;
	float cast_ = 0.0;
	if (depth > 0.0) {
		vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
		vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.0)).xyz;
		vec2 p = world.xz - sun_dir.xz / max(sun_dir.y, 0.15) * world.y - wx_wind.xz * TIME * 2.5;
		float n = tone_noise(p / 30.0) * 0.6 + tone_noise(p / 13.0 + 11.0) * 0.28 + tone_noise(p / 5.0 + 23.0) * 0.12;
		cast_ = smoothstep(0.50, 0.60, n) * (1.0 - 0.6 * smoothstep(300.0, 1800.0, length(world.xz)));
	}
	// Sous un ciel couvert, il n'y a plus d'ombre portée.
	ALBEDO = mix(vec3(1.0), vec3(0.38, 0.45, 0.62), cast_ * (1.0 - smoothstep(0.1, 0.8, wx_cloud)));
}
