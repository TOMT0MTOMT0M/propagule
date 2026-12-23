shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
// Distant tree: one card facing the eye, photographs from eight azimuths, lit through its normal map.
// The card never casts a shadow: the shade of the closed wood is computed (lower crown in the dark).
// Instance basis: x = width, y = height of the photographed cell (m). Custom: yaw, atlas row,
// crowding (0 alone, 1 closed wood), distance beyond which this plant is not drawn.

uniform sampler2D shots : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D shot_normals : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 grid = vec2(8.0, 6.0);
uniform vec3 forest_eye = vec3(0.0);
uniform vec2 forest_out = vec2(70.0, 94.0);
uniform float gain = 0.91;
uniform float shade_floor = 0.45; // light left at the foot of a crowded tree
uniform vec3 through = vec3(0.90, 0.84, 0.32);

varying flat vec4 frames; // two views, blend, row
varying flat vec3 mood;
varying flat float crowd;
varying flat vec3 card_x;
varying flat vec3 card_z;
varying flat float band;
varying float sunned;

#include "res://landscape/shaders/wind.gdshaderinc"
#include "res://landscape/shaders/cloud_light.gdshaderinc"

// Same tint law as foliage.gdshader, taken at the mean sprig draw.
vec3 tint_at(vec2 o) {
	float seed = fract(dot(o, vec2(0.371, 0.713)));
	float drawn = clamp(fract(seed * 7.7) * 0.65 + 0.175, 0.0, 1.0);
	vec3 shade = mix(vec3(1.0), mix(vec3(0.70, 0.88, 0.82), vec3(1.42, 1.14, 0.66), drawn), 0.28);
	vec2 zones = tone_zones(o);
	return shade * mix(vec3(0.72, 0.90, 0.88), vec3(1.30, 1.08, 0.74), clamp(0.5 + zones.y * 1.3 + zones.x * 0.5, 0.0, 1.0));
}

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float wide = length(MODEL_MATRIX[0].xyz);
	float tall = length(MODEL_MATRIX[1].xyz);
	vec3 toward = forest_eye - o;
	vec3 z = normalize(vec3(toward.x, 0.0, toward.z) + vec3(0.0, 0.0, 1e-5));
	vec3 x = normalize(cross(vec3(0.0, 1.0, 0.0), z));
	float above = clamp(normalize(toward - vec3(0.0, tall * 0.5, 0.0)).y, 0.0, 0.8);
	vec3 tilt = normalize(vec3(0.0, 1.0, 0.0) - z * above * 0.8);
	vec2 q = vec2(UV.x - 0.5, 1.0 - UV.y);
	VERTEX = o + x * q.x * wide + tilt * (q.y - 0.025) * tall;
	float gust = wind_gust(o.xz, TIME);
	VERTEX.xz += wind_dir() * gust * q.y * q.y * tall * 0.006 * wind_power * wind_force();
	NORMAL = z;
	card_x = x;
	card_z = z;
	float turn = (atan(z.x, z.z) - INSTANCE_CUSTOM.x * 6.2831853) / 6.2831853 * grid.x;
	float low = floor(turn);
	frames = vec4(mod(low, grid.x), mod(low + 1.0, grid.x), turn - low, INSTANCE_CUSTOM.y);
	mood = tint_at(o.xz) / tint_at(vec2(0.0));
	crowd = INSTANCE_CUSTOM.z;
	float d = distance(forest_eye.xz, o.xz);
	band = smoothstep(forest_out.x, forest_out.y, d);
	if (band <= 0.0 || d > INSTANCE_CUSTOM.w) {
		VERTEX = vec3(0.0);
	}
}

void fragment() {
	sun_at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Complement of the near meshes' dither (forest_skins.gd): they relay without a hole.
	float dither = lod_dither(FRAGCOORD.xy, TIME, PROJECTION_MATRIX[3][3] > 0.5);
	float view_pick = fract(dither * 7.13 + 0.37);
	float frame = view_pick < frames.z ? frames.y : frames.x;
	vec2 inside = clamp(UV, vec2(0.004), vec2(0.996));
	vec2 uv = (vec2(frame, frames.w) + inside) / grid;
	// The view is drawn per pixel: explicit gradients, or the GPU falls back to the smallest mip.
	vec2 dx = dFdx(UV) / grid;
	vec2 dy = dFdy(UV) / grid;
	vec4 c = textureGrad(shots, uv, dx, dy);
	vec4 n = textureGrad(shot_normals, uv, dx, dy);
	vec2 px = max(fwidth(UV) * 256.0, vec2(1.0));
	ALPHA = dither < band ? clamp(c.a * (1.0 + 0.22 * log2(max(px.x, px.y))), 0.0, 1.0) : 0.0;
	ALPHA_SCISSOR_THRESHOLD = 0.40;
	vec3 color = c.rgb / max(c.a, 0.05) * 0.4;
	vec3 m = normalize(n.rgb / max(n.a, 0.05) * 2.0 - 1.0 + vec3(0.0, 0.0, 1e-4));
	vec3 world_n = card_x * m.x + vec3(0.0, 1.0, 0.0) * m.y + card_z * m.z;
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
	float high = smoothstep(0.15, 0.85, 1.0 - UV.y);
	sunned = mix(1.0, mix(shade_floor, 1.0, high), crowd);
	float white = snow_cover(sun_at, world_n.y + 0.25);
	ALBEDO = mix(color * mood * gain * (1.0 - 0.25 * wx_wetness), SNOW_TINT, white);
	BACKLIGHT = through * (1.0 - white) * sunned;
	ROUGHNESS = 0.75;
	SPECULAR = 0.2;
	AO = sunned;
	AO_LIGHT_AFFECT = 0.3;
}

void light() {
	float facing = dot(NORMAL, LIGHT);
	float front = clamp((facing + 0.30) / 1.30, 0.0, 1.0);
	float behind = clamp(0.45 - facing * 0.55, 0.0, 1.0);
	float forward = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 5.0);
	vec3 power = LIGHT_COLOR * ATTENUATION / PI;
	if (LIGHT_IS_DIRECTIONAL) {
		power *= cloud_sun(sun_at, mat3(INV_VIEW_MATRIX) * LIGHT, TIME) * sunned;
	}
	DIFFUSE_LIGHT += power * (front * 0.88 + BACKLIGHT * (behind * 0.55 + forward * 1.5));
}
