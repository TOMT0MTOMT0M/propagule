shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, depth_test_disabled, cull_front, shadows_disabled, fog_disabled;
// Le sang bu par le sol, au pied d'une carcasse (spec 054, règle 20) : il multiplie ce qui est déjà dessiné, sable, terre
// ou herbe, au soleil comme à l'ombre. Une boîte plate posée par `scripts/wound_spill.gd` ; la place se lit dans la
// profondeur, si bien que la tache épouse le relief.

#include "organic.gdshaderinc"

uniform sampler2D depth_drawn : hint_depth_texture, repeat_disable, filter_nearest;
// Ce qui reste de la lumière du sol. Plus de bleu que de vert : sur la paille jaune, l'inverse donne de l'orange vif.
uniform vec3 soaked : source_color = vec3(0.40, 0.29, 0.325);
uniform float number = 0.0;

void fragment() {
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_drawn, SCREEN_UV).r, 1.0);
	vec3 spot = (inverse(MODEL_MATRIX) * INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.0)).xyz;
	vec2 size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[2].xyz));
	vec2 p = spot.xz * size;
	float far = length(spot.xz) * 2.0;
	float amount = 0.0;
	if (far < 1.0 && abs(spot.y) < 0.5) {
		// Un bord en lobes, puis en franges : il a suivi les creux du sol.
		float lobes = noise_d(vec3(p / 0.13, number)).x;
		float fringe = noise_d(vec3(p / 0.035, number + 9.0)).x;
		float grit = noise_d(vec3(p / 0.008, number + 21.0)).x;
		float reach = far * 1.28 + 0.62 * lobes + 0.24 * fringe;
		amount = 1.0 - smoothstep(0.62, 0.92, reach + 0.10 * grit);
		amount *= 0.80 + 0.20 * smoothstep(-0.1, 0.5, 0.45 - reach); // plus chargé au milieu
		amount *= 1.0 - smoothstep(0.90, 1.0, far);
		amount *= 1.0 - smoothstep(0.30, 0.50, abs(spot.y));
		amount *= 1.0 - smoothstep(22.0, 30.0, -view.z / view.w);
	}
	ALBEDO = mix(vec3(1.0), soaked, amount);
}
