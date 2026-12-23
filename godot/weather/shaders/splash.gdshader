shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Impacts au sol : quelques gouttelettes filées qui s'écartent et retombent, visibles de près seulement.
#include "common.gdshaderinc"

uniform float reach = 12.0;
uniform float light = 1.0;

varying float life;
varying float show;
varying flat vec2 roll;

void vertex() {
	float id = float(INSTANCE_ID);
	float phase = TIME * 4.5 + wx_hash(vec2(id, 7.0));
	life = fract(phase);
	float turn = mod(floor(phase), 997.0);
	vec2 rnd = vec2(wx_hash(vec2(id, turn)), wx_hash(vec2(turn, id + 0.5)));
	roll = rnd.yx;
	vec3 fwd = -INV_VIEW_MATRIX[2].xyz;
	vec2 center = CAMERA_POSITION_WORLD.xz + fwd.xz * reach * 0.45;
	vec2 xz = center + (rnd - 0.5) * reach;
	vec2 h = textureLod(wx_height_map, wx_uv(xz), 0.0).rg;
	float y = max(max(h.r, h.g), wx_river - 0.45);
	vec3 p = vec3(xz.x, y + wx_snow_depth * wx_snow + 0.008, xz.y);
	vec3 right = INV_VIEW_MATRIX[0].xyz;
	float size = 0.03 + 0.05 * wx_hash(vec2(id, turn + 3.0));
	vec3 world = p + right * VERTEX.x * size + vec3(0.0, 1.0, 0.0) * (VERTEX.y + 0.5) * size * 0.7;
	float d = length(world - CAMERA_POSITION_WORLD);
	show = smoothstep(11.0, 4.0, d) * step(-1000.0, h.r) * wx_dry(p);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float a = 0.0;
	for (int i = 0; i < 4; i++) {
		float fi = float(i);
		vec2 dir = vec2((wx_hash(roll * 31.0 + fi) - 0.5) * 1.7, 0.5 + wx_hash(roll * 17.0 + fi * 3.0));
		vec2 head = vec2(dir.x * life, dir.y * life * (1.0 - life) * 2.0);
		vec2 axis = normalize(vec2(dir.x, dir.y * (1.0 - 2.0 * life) * 2.0)) * 0.13;
		vec2 q = p - head;
		float t = clamp(dot(q, axis) / dot(axis, axis), -1.0, 0.0);
		a += smoothstep(0.10, 0.02, length(q - axis * t)) * (1.0 + t * 0.7);
	}
	ALBEDO = vec3(0.50, 0.56, 0.66) * (light + wx_flash * 3.0);
	ALPHA = clamp(a, 0.0, 1.0) * (1.0 - life * life) * 0.28 * show;
}
