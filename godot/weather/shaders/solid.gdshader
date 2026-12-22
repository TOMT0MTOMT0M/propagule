shader_type spatial;
// Rochers, béton et troncs : se mouillent, se couvrent de neige sur le dessus.
#include "common.gdshaderinc"

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tiles = 0.5;
uniform vec3 tint = vec3(1.0);
uniform float bend = 0.0; // troncs : souplesse au vent

varying vec3 world;
varying vec3 world_normal;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float sway = bend * max(world.y, 0.0) * max(world.y, 0.0) * 0.0022 * (0.7 + 0.3 * sin(TIME * 1.3 + world.x) + 0.5 * wx_gust);
	vec3 push = wx_wind * sway * 0.35;
	float snow = wx_snow_mask(world, world_normal);
	push.y += snow * wx_snow_depth * 0.6;
	VERTEX += (inverse(MODEL_MATRIX) * vec4(push, 0.0)).xyz;
	world += push;
}

void fragment() {
	vec3 geo = normalize(world_normal);
	vec3 w = pow(abs(geo), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 p = world * tiles;
	vec4 col = texture(albedo_map, p.zy) * w.x + texture(albedo_map, p.xz) * w.y + texture(albedo_map, p.xy) * w.z;
	vec4 det = texture(detail_map, p.zy) * w.x + texture(detail_map, p.xz) * w.y + texture(detail_map, p.xy) * w.z;
	vec2 bump = (det.xy * 2.0 - 1.0) * vec2(1.0, -1.0);
	vec3 n = normalize(geo + vec3(bump.x, bump.y * 0.5, bump.y) * 0.6);
	float open = wx_open(world);
	float wet = wx_wetness * mix(0.25, 1.0, open);
	vec3 albedo = col.rgb * tint * mix(1.0, 0.5, wet);
	float rough = mix(det.z, 0.34, wet * smoothstep(0.1, 0.7, geo.y + 0.3));
	// Filets d'eau sur les faces verticales.
	float run = smoothstep(0.62, 0.8, wx_noise(vec2((world.x + world.z) * 14.0, world.y * 1.5 + TIME * 1.6))) * wx_rain * open * (1.0 - abs(geo.y));
	rough = mix(rough, 0.2, run);
	float snow = wx_snow_mask(world, normalize(mix(geo, n, 0.4)));
	ALBEDO = mix(albedo, vec3(0.80, 0.83, 0.87), snow);
	ROUGHNESS = mix(rough, 0.72, snow);
	AO = mix(det.w, 1.0, snow);
	BACKLIGHT = vec3(0.2, 0.26, 0.36) * snow;
	SPECULAR = 0.4;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(mix(n, geo, snow)), 0.0)).xyz);
}
