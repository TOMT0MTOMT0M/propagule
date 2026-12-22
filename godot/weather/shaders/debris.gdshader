shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Feuilles arrachées par la tempête : de petits éclats sombres qui culbutent avec le vent.
#include "common.gdshaderinc"

uniform vec3 box = vec3(30.0, 7.0, 30.0);
uniform float light = 1.0;

varying flat float tone;

void vertex() {
	float id = float(INSTANCE_ID);
	vec3 seed = vec3(wx_hash(vec2(id, 31.0)), wx_hash(vec2(id, 32.0)), wx_hash(vec2(id, 33.0)));
	tone = wx_hash(vec2(id, 34.0));
	vec3 vel = vec3(wx_wind.x, -0.7 - seed.y, wx_wind.z) * (0.55 + 0.4 * tone);
	vec3 p = seed * box + vel * TIME;
	float t = TIME * (2.0 + 3.0 * tone) + seed.x * 30.0;
	p += vec3(sin(t * 0.7), sin(t) * 1.3, cos(t * 0.9)) * 0.35;
	vec3 center = CAMERA_POSITION_WORLD - INV_VIEW_MATRIX[2].xyz * box.x * 0.4;
	p = mod(p - center + box * 0.5, box) + center - box * 0.5;
	float turn = t * 2.0;
	vec3 a = normalize(vec3(cos(turn), sin(turn * 0.7), sin(turn)));
	vec3 b = normalize(cross(a, vec3(sin(turn * 1.3), 1.0, 0.2)));
	float ground = textureLod(wx_height_map, wx_uv(p.xz), 0.0).r;
	float shown = step(ground, p.y) * step(0.6, length(CAMERA_POSITION_WORLD - p)) * wx_open(p);
	vec3 world = p + (a * VERTEX.x * 0.07 + b * VERTEX.y * 0.035) * shown;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	if (dot(p, p) > 1.0) {
		discard;
	}
	ALBEDO = mix(vec3(0.035, 0.045, 0.02), vec3(0.14, 0.09, 0.03), tone) * (light + wx_flash * 2.0);
}
