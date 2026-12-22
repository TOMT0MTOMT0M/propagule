shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Traits de pluie : un nombre fixe de quads replié dans une boîte qui suit la caméra.
#include "common.gdshaderinc"

uniform vec3 box = vec3(24.0, 16.0, 24.0);
uniform float light = 1.0;

varying float fade;

void vertex() {
	float id = float(INSTANCE_ID);
	vec3 seed = vec3(wx_hash(vec2(id, 1.0)), wx_hash(vec2(id, 2.0)), wx_hash(vec2(id, 3.0)));
	vec3 vel = vec3(wx_wind.x * 0.75, -8.0 - 2.0 * wx_hash(vec2(id, 4.0)), wx_wind.z * 0.75);
	vec3 p = seed * box + vel * TIME;
	vec3 center = CAMERA_POSITION_WORLD - INV_VIEW_MATRIX[2].xyz * box.x * 0.4;
	p = mod(p - center + box * 0.5, box) + center - box * 0.5;
	vec3 along = normalize(vel);
	vec3 to_cam = CAMERA_POSITION_WORLD - p;
	vec3 side = normalize(cross(along, to_cam));
	float len = 0.18 + 0.2 * seed.y;
	vec3 world = p + side * VERTEX.x * 0.008 + along * VERTEX.y * len;
	float d = length(to_cam);
	fade = smoothstep(0.5, 1.8, d) * smoothstep(box.x * 0.7, box.x * 0.25, d) * wx_open(p);
	float ground = textureLod(wx_height_map, wx_uv(p.xz), 0.0).r;
	fade *= step(ground, p.y);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	float edge = 1.0 - abs(UV.x * 2.0 - 1.0);
	ALBEDO = vec3(0.55, 0.62, 0.72) * (light + wx_flash * 3.0);
	ALPHA = edge * sin(UV.y * PI) * fade * 0.34;
}
