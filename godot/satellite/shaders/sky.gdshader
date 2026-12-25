// Ce que l'on voit au-delà de la planète : étoiles et noir en orbite, ciel vu d'en bas. Même air que le sol.
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, skip_vertex_transform;

#include "planet_shape.gdshaderinc"
#include "planet_air.gdshaderinc"

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.0, 1.0); // plan lointain (profondeur inversée)
}

// La mer au-delà de la carte. Déroulée, la planète s'arrête à ses pôles, et l'on en verrait le bord, de
// biais. Les mêmes termes que l'eau profonde de `ground.gdshader`.
vec3 sea_beyond(vec3 ro, vec3 rd, float far) {
	vec3 at = ro + rd * far;
	vec3 up = normalize(at * curve + vec3(0.0, 1.0, 0.0));
	vec2 d = map_under(at);
	Frame f = frame_at(d);
	float pix = far * pixel_angle / sqrt(clamp(-dot(rd, up), 0.05, 1.0));
	vec3 local = vec3(dot(sun_dir, f.east), dot(sun_dir, up), -dot(sun_dir, f.north));
	vec3 view = vec3(-dot(rd, f.east), -dot(rd, up), dot(rd, f.north));
	vec3 beam = sun_through(0.0, local.y) * SUN * smoothstep(-0.03, 0.05, local.y);
	vec3 light = sky_light(local.y) * 1.7;
	vec4 n1 = noise_lod(d, 1, pix);
	vec3 wet = vec3(0.0040, 0.0165, 0.0400);
	wet *= 1.0 + 0.35 * (noise_lod(d, 0, pix).g - 0.5) + 0.25 * (n1.r - 0.5);
	vec3 col = wet / PI * (beam * max(local.y, 0.0) + light);
	float rough = 0.40 + 0.08 * (noise_lod(d, 2, pix).b - 0.5) + 0.06 * (n1.g - 0.5);
	col += beam * glint(vec3(0.0, 1.0, 0.0), view, local, rough) * 0.42;
	col += light * 0.5 * (0.02 + 0.98 * pow(1.0 - clamp(view.y, 0.0, 1.0), 5.0));
	if (moon > 0.0) {
		col *= mix(1.0, smoothstep(0.0, 0.24, local.y), moon);
		col += (wet * 0.12 + 0.0026) * MOONLIGHT * moon * nightfall(local.y);
	}
	through_air(ro, rd, far, true, col);
	clouds_over(ro, rd, far, col);
	return col;
}

void fragment() {
	vec4 far = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 0.5, 1.0);
	vec3 rd = normalize((INV_VIEW_MATRIX * vec4(far.xyz / far.w, 0.0)).xyz);
	vec3 ro = INV_VIEW_MATRIX[3].xyz;
	// En orbite, la carte couvre toute la sphère : rien à prolonger.
	vec2 span = curve * WORLD.x < 0.999 * TAU && ro.y > 0.0 ? shell(ro, rd, 0.0) : vec2(1.0, -1.0);
	vec3 col = vec3(0.0);
	if (span.x > 0.0 && span.x <= span.y) {
		col = sea_beyond(ro, rd, min(span.x, 4e5));
	} else {
		vec3 added = through_air(ro, rd, 4e5, false, col);
		float glare = dot(added, vec3(0.3, 0.6, 0.1));
		col += stars(rd, pixel_angle) * exp(-glare * 90.0);
		float disc = smoothstep(0.99996, 0.99999, dot(rd, sun_dir));
		col += SUN * 6.0 * disc;
		clouds_over(ro, rd, 4e5, col);
	}
	ALBEDO = developed(col);
}
