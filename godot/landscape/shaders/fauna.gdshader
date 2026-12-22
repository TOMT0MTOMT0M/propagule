shader_type spatial;
render_mode cull_disabled, unshaded, world_vertex_coords, shadows_disabled;
// Pollen qui dérive et moucherons en essaim, dans une boîte repliée autour de la caméra.
// Rien n'est calculé côté processeur.

#include "ground.gdshaderinc"

uniform vec3 focus = vec3(0.0);
uniform float box = 4.0;
uniform bool midge = false;

varying float fade;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec4 rnd = INSTANCE_CUSTOM;
	vec3 wind = vec3(wx_wind.x, 0.0, wx_wind.z);
	vec3 home;
	if (midge) {
		// Neuf moucherons par essaim, qui dansent autour d'un même centre.
		float swarm = floor(rnd.x * 9.0);
		vec3 heart = vec3(wx_cell(vec2(swarm, 1.0)), 0.0, wx_cell(vec2(swarm, 2.0))) * box * 2.0;
		home = heart + (vec3(sin(TIME * (3.0 + 4.0 * rnd.y) + rnd.z * 40.0), sin(TIME * (5.0 + 3.0 * rnd.z) + rnd.w * 40.0), cos(TIME * (4.0 + 3.0 * rnd.w) + rnd.y * 40.0))) * 0.10;
	} else {
		home = rnd.xyz * box * 2.0 + wind * TIME * 0.12 + vec3(sin(TIME * 0.6 + rnd.w * 30.0), sin(TIME * 0.45 + rnd.x * 30.0), cos(TIME * 0.5 + rnd.y * 30.0)) * 0.15;
	}
	vec2 at = focus.xz + mod(home.xz - focus.xz + box, box * 2.0) - box;
	float floor_ = max(textureLod(map_a, map_uv(at), 0.0).x, river_level(at.y));
	float high = midge ? 0.25 + 0.5 * wx_cell(vec2(floor(rnd.x * 9.0), 3.0)) + (home.y) : 0.05 + mod(home.y, box * 0.45);
	vec3 p = vec3(at.x, floor_ + high, at.y);
	float d = distance(p, CAMERA_POSITION_WORLD);
	float size = (midge ? 0.0028 : 0.0028) * (0.6 + 0.8 * rnd.w);
	// Ni sous la pluie ni sous la neige, et rien collé à l'objectif.
	fade = smoothstep(box, box * 0.6, d) * smoothstep(0.15, 0.45, d) * (1.0 - max(wx_rain, wx_snow));
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec2 q = (UV - 0.5) * vec2(midge ? 1.7 : 1.0, 1.0);
	VERTEX = p + (right * q.x - up * q.y) * size * 2.0 * step(0.01, fade);
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	ALPHA = smoothstep(1.0, 0.3, r) * fade * (midge ? 0.75 : 0.7);
	ALBEDO = midge ? vec3(0.015, 0.012, 0.008) : vec3(1.15, 0.95, 0.55) * (1.0 - 0.5 * wx_cloud);
}
