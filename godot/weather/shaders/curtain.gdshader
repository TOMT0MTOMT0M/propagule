shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled, fog_disabled;
// Rideaux lointains : deux cylindres de bandes qui défilent remplacent des millions de gouttes.
#include "common.gdshaderinc"

uniform float light = 1.0;
uniform float radius = 30.0;

varying vec3 local;

void vertex() {
	vec3 world = VERTEX + vec3(CAMERA_POSITION_WORLD.x, CAMERA_POSITION_WORLD.y, CAMERA_POSITION_WORLD.z);
	// Le haut du cylindre penche avec le vent.
	world.xz += wx_wind.xz * (world.y - CAMERA_POSITION_WORLD.y) * 0.08;
	local = VERTEX;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	float around = atan(local.z, local.x) * radius;
	float snow = step(wx_rain, wx_snowfall);
	float fall = mix(9.0, 1.0, snow);
	vec2 p = vec2(around, local.y + TIME * fall);
	float streak = wx_noise(p * mix(vec2(7.0, 0.6), vec2(2.5, 2.5), snow));
	float sheet = wx_noise(vec2(around * 0.09 - TIME * length(wx_wind) * 0.12, (local.y + TIME * fall) * 0.03));
	float amount = max(wx_rain, wx_snowfall);
	ALBEDO = mix(vec3(0.42, 0.48, 0.56), vec3(0.7, 0.74, 0.8), snow) * (light + wx_flash * 2.5);
	ALPHA = amount * smoothstep(0.35, 1.0, sheet) * mix(0.6 + 0.4 * smoothstep(0.45, 0.9, streak), smoothstep(0.55, 0.9, streak), snow) * 0.13 * smoothstep(16.0, 2.0, local.y) * smoothstep(-6.0, 1.0, local.y);
}
