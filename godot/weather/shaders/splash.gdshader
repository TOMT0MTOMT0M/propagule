shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Impacts au sol : un petit éclat en couronne et un rond qui s'ouvre, posés par la carte des hauteurs.
#include "common.gdshaderinc"

uniform float reach = 18.0;
uniform float light = 1.0;

varying float life;
varying float show;

void vertex() {
	float id = float(INSTANCE_ID);
	float phase = TIME * 3.2 + wx_hash(vec2(id, 7.0));
	life = fract(phase);
	float turn = floor(phase);
	vec2 rnd = vec2(wx_hash(vec2(id, turn)), wx_hash(vec2(turn, id + 0.5)));
	vec3 fwd = -INV_VIEW_MATRIX[2].xyz;
	vec2 center = CAMERA_POSITION_WORLD.xz + fwd.xz * reach * 0.55;
	vec2 xz = center + (rnd - 0.5) * reach;
	vec2 h = textureLod(wx_height_map, wx_uv(xz), 0.0).rg;
	float y = max(max(h.r, h.g), wx_river - 0.35);
	vec3 p = vec3(xz.x, y + wx_snow_depth * wx_snow + 0.015, xz.y);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	float size = 0.03 + 0.05 * life;
	vec3 world = p + right * VERTEX.x * size + vec3(0.0, 1.0, 0.0) * (VERTEX.y + 0.5) * size * 0.9;
	show = step(length(xz - CAMERA_POSITION_WORLD.xz), reach);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	// Couronne : quelques gouttelettes qui s'écartent et retombent.
	float a = 0.0;
	for (int i = -2; i <= 2; i++) {
		vec2 q = vec2(float(i) * 0.38 * life * 1.2, sin(life * PI) * (0.75 - 0.12 * float(i * i)));
		a += smoothstep(0.11, 0.02, length(p - q));
	}
	ALBEDO = vec3(0.7, 0.76, 0.85) * (light + wx_flash * 3.0);
	ALPHA = clamp(a, 0.0, 1.0) * (1.0 - life) * 0.55 * show;
}
