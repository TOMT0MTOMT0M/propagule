shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled, fog_disabled;
// Rideaux lointains : deux cylindres de voiles qui passent remplacent des millions de gouttes.
#include "common.gdshaderinc"

uniform float light = 1.0;
uniform float radius = 30.0;

varying vec3 local;

void vertex() {
	vec3 world = VERTEX + CAMERA_POSITION_WORLD;
	// Le haut du cylindre penche avec le vent.
	world.xz += wx_wind.xz * (world.y - CAMERA_POSITION_WORLD.y) * 0.04;
	local = VERTEX;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	float around = atan(local.z, local.x) * radius;
	float snow = step(wx_rain, wx_snowfall);
	float fall = mix(9.0, 1.0, snow);
	float wind = length(wx_wind);
	// Bouffées : deux tailles de masses qui défilent et se déforment, jamais des bandes régulières.
	vec2 warp = vec2(wx_fbm(vec2(around * 0.11, local.y * 0.15 + TIME * 0.2)), wx_fbm(vec2(around * 0.07 + 31.0, local.y * 0.2)));
	float sheet = wx_fbm(vec2(around * 0.1 - TIME * wind * 0.12, local.y * 0.09 + TIME * fall * 0.02) + warp * 1.8);
	float grain = wx_noise(vec2(around, local.y + TIME * fall) * mix(vec2(9.0, 0.7), vec2(3.0, 3.0), snow) + warp * 6.0);
	float amount = max(wx_rain, wx_snowfall);
	float gale = smoothstep(5.0, 15.0, wind);
	ALBEDO = mix(vec3(0.42, 0.48, 0.56), vec3(0.74, 0.78, 0.85), snow) * (light + wx_flash * 2.5);
	ALPHA = amount * smoothstep(0.42 - 0.08 * gale, 0.8, sheet) * mix(0.8 + 0.2 * grain, 0.5 + 0.7 * smoothstep(0.5, 0.9, grain), snow)
		* mix(0.16, mix(0.24, 0.17, snow), gale) * smoothstep(14.0, 1.0, local.y) * smoothstep(-6.0, 0.0, local.y);
}
