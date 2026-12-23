shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Traits de pluie : un nombre fixe de quads replié dans une boîte qui suit la caméra.
// Une goutte fait 2 mm et file 1/60 s ; plus fine qu'un pixel, elle garde un pixel et perd en opacité.
#include "common.gdshaderinc"

uniform vec3 box = vec3(14.0, 10.0, 14.0);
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
	float d = length(to_cam);
	vec3 side = normalize(cross(along, to_cam));
	// Obturateur d'un trentième : la goutte se lit comme un trait.
	float depth = wx_hash(vec2(id, 5.0));
	float len = length(vel) / 48.0 * (0.35 + 1.3 * depth * depth);
	float pixel = d * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	// Assez large pour survivre à la mise à l'échelle temporelle, qui efface les traits d'un pixel.
	float width = max(0.0016, pixel * 1.05);
	vec3 world = p + side * VERTEX.x * width + along * VERTEX.y * len;
	fade = (0.3 + 0.7 * wx_hash(vec2(id, 6.0))) * smoothstep(0.9, 4.0, d) * smoothstep(box.x * 0.75, box.x * 0.3, d) * wx_open(p);
	fade *= clamp(sqrt(0.003 / width) * 1.3, 0.55, 1.0);
	// Sous les rafales le trait s'allonge : il s'éclaircit d'autant, sinon le rideau bouche la vue.
	fade *= clamp(9.5 / length(vel), 0.6, 1.0);
	float ground = textureLod(wx_height_map, wx_uv(p.xz), 0.0).r;
	fade *= step(ground, p.y) * wx_dry(p);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	float edge = 1.0 - abs(UV.x * 2.0 - 1.0);
	ALBEDO = vec3(0.66, 0.72, 0.82) * (light + wx_flash * 3.0);
	ALPHA = edge * sin(UV.y * PI) * fade * 0.56;
}
