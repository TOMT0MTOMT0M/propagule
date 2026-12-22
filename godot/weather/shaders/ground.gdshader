shader_type spatial;
// Sol d'essai : matières scannées (CC0, voir THIRD_PARTY.md) et tout ce que la météo y dépose.
#include "common.gdshaderinc"

uniform sampler2D grass_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_d : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_d : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_c : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_d : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 crater = vec4(0.0, 0.0, 0.0, 0.0); // x, z, rayon, force
uniform float crater_heat = 0.0;

varying vec3 world;
varying vec3 world_normal;
varying float basin;

float crater_shape(vec2 w) {
	if (crater.w <= 0.0) {
		return 0.0;
	}
	float d = length(w - crater.xy) / crater.z + (wx_noise(w * 2.0) - 0.5) * 0.25;
	return crater.w * (-0.75 * smoothstep(1.0, 0.0, d) + 0.3 * exp(-(d - 1.05) * (d - 1.05) * 22.0));
}

float surface_lift(vec3 w, vec3 n, float hollow) {
	float snow = wx_snow_mask(w, n);
	float track = textureLod(wx_track_map, wx_uv(w.xz), 0.0).r;
	float deep = wx_snow_depth * snow * (1.0 + 0.5 * wx_fbm(w.xz * 0.5) + hollow);
	return deep * (1.0 - 0.85 * track) - track * 0.02 * wx_wetness + crater_shape(w.xz);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	basin = COLOR.r;
	float e = 0.14;
	float lift = surface_lift(world, world_normal, basin);
	float lx = surface_lift(world + vec3(e, 0.0, 0.0), world_normal, basin);
	float lz = surface_lift(world + vec3(0.0, 0.0, e), world_normal, basin);
	VERTEX.y += lift;
	world.y += lift;
	world_normal = normalize(world_normal - vec3(lx - lift, 0.0, lz - lift) / e * 0.8);
}

void fragment() {
	vec3 geo = normalize(world_normal);
	vec2 uv = world.xz * 0.45;
	float blend = wx_fbm(world.xz * 0.23);
	float to_mud = clamp(smoothstep(0.42, 0.62, blend) + basin * 2.0, 0.0, 1.0);
	float to_stone = smoothstep(0.82, 0.62, geo.y) + smoothstep(0.28, 0.0, world.y + 0.25);
	to_stone = clamp(to_stone, 0.0, 1.0);
	vec4 g = texture(grass_c, uv);
	vec4 gd = texture(grass_d, uv);
	vec4 m = texture(mud_c, uv * 0.8);
	vec4 md = texture(mud_d, uv * 0.8);
	vec4 s = texture(stone_c, uv * 1.3);
	vec4 sd = texture(stone_d, uv * 1.3);
	vec4 col = mix(g, m, to_mud);
	vec4 det = mix(gd, md, to_mud);
	col = mix(col, s, to_stone);
	det = mix(det, sd, to_stone);
	vec3 albedo = col.rgb * mix(0.8, 1.15, wx_fbm(world.xz * 0.11));
	float rough = det.z;
	vec2 bump = (det.xy * 2.0 - 1.0) * vec2(1.0, -1.0);
	float ao = det.w;
	vec3 n = normalize(geo + vec3(bump.x, 0.0, bump.y) * 0.8);
	float open = wx_open(world);
	float wet = wx_wetness * open;
	// Mouillé : l'albédo baisse (eau dans les pores), la surface devient lisse dans les bas du relief.
	float film = wet * smoothstep(0.55, 0.2, col.a) * smoothstep(0.93, 0.995, geo.y);
	albedo *= mix(1.0, 0.48, wet);
	rough = mix(rough, 0.34, wet);
	rough = mix(rough, 0.12, film);
	n = normalize(mix(n, geo, film * 0.8));
	float spec = 0.4;

	// Flaques : les creux (COLOR.r) se remplissent, le relief de la matière dessine la berge.
	float level = basin - (1.0 - wx_puddle) * 0.85 - 0.04 + (0.5 - col.a) * 0.22 + (wx_noise(world.xz * 3.0) - 0.5) * 0.1;
	float pool = smoothstep(0.0, 0.05, level) * step(0.001, wx_puddle);
	float shore = smoothstep(-0.16, 0.02, level) * step(0.001, wx_puddle);
	albedo *= 1.0 - shore * 0.3;
	rough = mix(rough, 0.15, shore);

	float snow = wx_snow_mask(world, geo);
	float track = textureLod(wx_track_map, wx_uv(world.xz), 0.0).r;
	// L'herbe et les cailloux percent tant que la couche est mince.
	float poke = smoothstep(0.55, 0.9, col.a) * (1.0 - smoothstep(0.03, 0.14, wx_snow_depth));
	snow *= (1.0 - poke) * (1.0 - pool * (1.0 - wx_ice));
	float thin = 1.0 - smoothstep(0.55, 0.95, track) * (1.0 - smoothstep(0.08, 0.2, wx_snow_depth));
	snow *= mix(1.0, 0.35, 1.0 - thin);

	vec2 rings = vec2(0.0);
	if (wx_rain > 0.01 && (pool > 0.0 || film > 0.05) && open > 0.5) {
		rings = wx_rings(world.xz, TIME, wx_rain) * smoothstep(30.0, 8.0, length(VERTEX));
	}
	if (pool > 0.0) {
		vec2 ripple = vec2(wx_noise(world.xz * 5.0 + wx_wind.xz * TIME * 0.6), wx_noise(world.xz * 5.0 + 9.0 - wx_wind.xz * TIME * 0.5)) - 0.5;
		vec3 flat_n = normalize(vec3(rings.x * 0.55 + ripple.x * 0.004 * length(wx_wind), 1.0, rings.y * 0.55 + ripple.y * 0.004 * length(wx_wind)));
		float ice = wx_ice;
		vec3 water = mix(albedo * 0.55, vec3(0.19, 0.23, 0.27) + wx_noise(world.xz * 9.0) * 0.07, ice);
		albedo = mix(albedo, water, pool);
		rough = mix(rough, mix(0.015, 0.12 + 0.2 * wx_noise(world.xz * 4.0), ice), pool);
		n = normalize(mix(n, mix(flat_n, geo, ice), pool));
		spec = mix(spec, 0.5, pool);
		ao = mix(ao, 1.0, pool);
	}
	n = normalize(n + vec3(rings.x, 0.0, rings.y) * film * 0.25);

	vec3 glint = vec3(0.0);
	vec3 back = vec3(0.0);
	if (snow > 0.0) {
		float grain = wx_noise(world.xz * 60.0);
		vec3 snow_albedo = vec3(0.80, 0.83, 0.87) * (0.93 + 0.07 * grain) * mix(1.0, 0.9, wet * step(0.0, wx_temp - 0.5));
		float dent = smoothstep(0.05, 0.8, track);
		snow_albedo *= mix(vec3(1.0), vec3(0.72, 0.80, 0.92), dent);
		vec2 wave = vec2(wx_noise(world.xz * 2.2), wx_noise(world.xz * 2.2 + 31.0)) - 0.5;
		vec3 snow_n = normalize(geo + vec3(wave.x, 0.0, wave.y) * 0.22 + vec3(grain - 0.5, 0.0, wx_noise(world.xz * 60.0 + 5.0) - 0.5) * 0.12);
		albedo = mix(albedo, snow_albedo, snow);
		rough = mix(rough, mix(0.72, 0.35, step(0.5, wx_temp)), snow);
		n = normalize(mix(n, snow_n, snow));
		ao = mix(ao, 1.0, snow * 0.85);
		spec = mix(spec, 0.35, snow);
		back = vec3(0.22, 0.28, 0.40) * snow;
		// Scintillement : de rares cristaux orientés pour renvoyer le soleil vers l'oeil.
		vec2 cell = floor(world.xz * 140.0);
		vec3 facet = normalize(vec3(wx_hash(cell) - 0.5, 0.35, wx_hash(cell + 3.7) - 0.5));
		vec3 eye = normalize(CAMERA_POSITION_WORLD - world);
		float spark = step(0.90, dot(facet, eye)) * step(0.985, wx_hash(cell + 11.0));
		glint = vec3(2.2, 2.4, 2.8) * spark * snow * (1.0 - wx_cloud * 0.9) * smoothstep(18.0, 3.0, length(VERTEX)) * open;
	}
	// Cratère : terre brûlée, braises qui s'éteignent.
	if (crater.w > 0.0) {
		float d = length(world.xz - crater.xy) / crater.z + (wx_noise(world.xz * 3.0) - 0.5) * 0.5;
		float burnt = smoothstep(2.1, 0.8, d);
		albedo = mix(albedo, vec3(0.025, 0.022, 0.02) * (0.5 + col.a), burnt * 0.9);
		rough = mix(rough, 0.9, burnt);
		glint += vec3(1.4, 0.3, 0.03) * crater_heat * smoothstep(0.8, 0.1, d) * smoothstep(0.7, 0.9, wx_noise(world.xz * 17.0 + TIME * 0.2));
	}

	ALBEDO = albedo;
	ROUGHNESS = rough;
	SPECULAR = spec;
	AO = ao;
	BACKLIGHT = back;
	EMISSION = glint;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
