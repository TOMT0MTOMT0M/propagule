shader_type spatial;
render_mode depth_draw_always, cull_disabled;
// Eau du bras mort : monte avec wx_river, se trouble, reçoit les ronds de pluie, gèle.
#include "common.gdshaderinc"

uniform vec4 crater = vec4(0.0);

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += wx_river;
	world.y += wx_river;
}

void fragment() {
	// Un cratère frais reste sec : l'eau n'y vient qu'avec la pluie ou la crue.
	if (crater.w > 0.0 && wx_river < 0.02 && length(world.xz - crater.xy) < crater.z * 1.3) {
		discard;
	}
	float ice = wx_ice;
	float wind = length(wx_wind);
	vec2 p = world.xz;
	vec2 drift = wx_wind.xz * TIME * 0.08 + vec2(0.0, TIME * 0.1);
	vec2 w = vec2(wx_fbm(p * 1.7 - drift) - wx_fbm(p * 1.7 - drift + vec2(0.4, 0.0)), wx_fbm(p * 1.7 - drift) - wx_fbm(p * 1.7 - drift + vec2(0.0, 0.4)));
	w *= (0.06 + wind * 0.022) * (1.0 - ice);
	if (wx_rain > 0.01) {
		w += wx_rings(p, TIME, wx_rain) * 0.5 * (1.0 - ice) * smoothstep(35.0, 10.0, length(VERTEX));
	}
	vec3 n = normalize(vec3(w.x, 1.0, w.y));
	float silt = clamp(wx_river * 3.0, 0.0, 1.0);
	vec3 water = mix(vec3(0.012, 0.022, 0.018), vec3(0.09, 0.065, 0.035), silt);
	float frost = wx_fbm(p * 1.3);
	vec3 sheet = mix(vec3(0.12, 0.17, 0.2), vec3(0.5, 0.56, 0.6), frost);
	float snow = smoothstep(0.55 - wx_snow * 0.3, 0.7, frost) * wx_snow * ice;
	ALBEDO = mix(mix(water, sheet, ice), vec3(0.8, 0.83, 0.87), snow);
	ROUGHNESS = mix(mix(0.03, 0.15, ice), 0.75, snow);
	SPECULAR = 0.5;
	ALPHA = mix(0.9, 1.0, max(ice, silt));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
