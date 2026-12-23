shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Chasse-neige et embruns : des voiles bas, effilochés, qui courent au ras du sol par grand vent.
// Demande la carte des hauteurs : sans décor, ils ne se dessinent pas.
#include "common.gdshaderinc"

uniform vec3 box = vec3(44.0, 1.0, 44.0);
uniform float light = 1.0;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest;

varying float fade;
varying flat float seed_x;
varying vec3 at;

void vertex() {
	float id = float(INSTANCE_ID);
	vec3 seed = vec3(wx_hash(vec2(id, 21.0)), wx_hash(vec2(id, 22.0)), wx_hash(vec2(id, 23.0)));
	seed_x = seed.x * 40.0;
	vec2 wind = wx_wind.xz;
	vec2 xz = seed.xz * box.x + wind * (0.45 + 0.25 * seed.y) * TIME;
	vec2 center = CAMERA_POSITION_WORLD.xz - INV_VIEW_MATRIX[2].xz * box.x * 0.3;
	xz = mod(xz - center + box.x * 0.5, box.x) + center - box.x * 0.5;
	float ground = textureLod(wx_height_map, wx_uv(xz), 0.0).r;
	float high = 0.18 + 0.5 * seed.y * seed.y;
	vec3 p = vec3(xz.x, ground + wx_snow_depth * wx_snow + high * 0.35, xz.y);
	vec3 along = normalize(vec3(wind.x, 0.0001, wind.y));
	vec3 to_cam = normalize(CAMERA_POSITION_WORLD - p);
	// Vu dans l'axe du vent, le voile garde une largeur.
	along = normalize(mix(INV_VIEW_MATRIX[0].xyz, along, 1.0 - abs(dot(along, to_cam))));
	vec3 world = p + along * VERTEX.x * (1.8 + 2.5 * seed.z) + vec3(0.0, VERTEX.y * high, 0.0);
	float d = length(CAMERA_POSITION_WORLD - p);
	fade = smoothstep(1.5, 5.0, d) * smoothstep(box.x * 0.6, box.x * 0.25, d) * step(-1000.0, ground);
	fade *= smoothstep(6.0, 14.0, length(wx_wind)) * max(wx_snow, wx_rain * 0.6);
	at = world;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float strands = wx_fbm(vec2(UV.x * 4.0 - TIME * 2.5 + seed_x, UV.y * 7.0 + wx_noise(vec2(UV.x * 3.0, seed_x)) * 2.0));
	float shape = max(1.0 - dot(p, p), 0.0);
	float raw = textureLod(depth_map, SCREEN_UV, 0.0).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float soft = clamp((VERTEX.z - behind.z / behind.w) / 0.25, 0.0, 1.0);
	float snowy = step(wx_rain, wx_snow);
	ALBEDO = mix(vec3(0.5, 0.55, 0.62), vec3(0.93, 0.95, 1.0), snowy) * (light + wx_flash * 2.0);
	ALPHA = shape * smoothstep(0.35, 0.8, strands) * soft * fade * mix(0.22, 0.36, snowy) * wx_dry(at);
}
