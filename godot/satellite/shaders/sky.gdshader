// Ce que l'on voit au-delà de la planète : étoiles et noir en orbite, ciel vu d'en bas. Même air que le sol.
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;

#include "planet_shape.gdshaderinc"
#include "planet_air.gdshaderinc"

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.0, 1.0); // plan lointain (profondeur inversée)
}

void fragment() {
	vec4 far = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 0.5, 1.0);
	vec3 rd = normalize((INV_VIEW_MATRIX * vec4(far.xyz / far.w, 0.0)).xyz);
	vec3 ro = INV_VIEW_MATRIX[3].xyz;
	vec3 col = vec3(0.0);
	vec3 added = through_air(ro, rd, 4e5, false, col);
	float glare = dot(added, vec3(0.3, 0.6, 0.1));
	col += stars(rd, pixel_angle) * exp(-glare * 90.0);
	float disc = smoothstep(0.99996, 0.99999, dot(rd, sun_dir));
	col += SUN * 6.0 * disc;
	clouds_over(ro, rd, 4e5, col);
	ALBEDO = developed(col);
}
