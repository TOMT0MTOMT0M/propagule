shader_type spatial;
render_mode cull_disabled, world_vertex_coords, diffuse_lambert_wrap, specular_schlick_ggx;

#include "ground.gdshaderinc"
#include "wind.gdshaderinc"

uniform sampler2DArray plants : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray plant_detail : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float layer = 0.0;
uniform bool scatter = false; // posé sur le terrain par le shader
uniform float niche = 0.0; // 0 : sous-bois humide, 1 : tapis bas
uniform vec3 focus = vec3(0.0);
uniform vec4 walker = vec4(0.0, 0.0, 0.0, 0.5);
uniform vec2 reach = vec2(40.0, 55.0);
uniform float sway = 1.0;
uniform float translucency = 0.8;
uniform vec3 tint : source_color = vec3(1.0);
uniform float variation = 0.35;

varying vec3 shade;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float seed = fract(dot(o.xz, vec2(0.371, 0.713)));
	vec4 rnd = scatter ? INSTANCE_CUSTOM : vec4(0.0, seed, seed, fract(seed * 7.7));
	shade = mix(vec3(1.0), mix(vec3(0.72, 0.85, 0.80), vec3(1.45, 1.18, 0.75), rnd.w), variation) * mix(0.55, 1.0, COLOR.r);
	if (scatter) {
		vec2 uv = map_uv(o.xz);
		vec4 a = textureLod(map_a, uv, 0.0);
		vec4 b = textureLod(map_b, uv, 0.0);
		float cover = meadow(a, b, o.z);
		if (niche < 0.5) {
			cover *= smoothstep(0.42, 0.72, a.y + (b.w - 0.5) * 0.55);
		} else {
			cover = cover * 0.5 + smoothstep(0.3, 0.6, a.y) * smoothstep(0.35, 0.8, a.x - river_level(o.z)) * (1.0 - a.w) * 0.6;
		}
		float d = distance(focus.xz, o.xz) * (0.88 + 0.24 * rnd.y);
		float size = 1.0 - smoothstep(reach.x, reach.y, d);
		if (rnd.x > cover || size < 0.02) {
			VERTEX = o - vec3(0.0, 500.0, 0.0);
		} else {
			vec3 local = (VERTEX - o) * size;
			vec2 push = wind_at(o.xz, rnd.z, TIME) * sway;
			vec2 away = o.xz - walker.xz;
			push += normalize(away + 1e-4) * smoothstep(walker.w + 0.5, walker.w * 0.5, length(away)) * 0.7;
			local.xz += push * max(local.y, 0.0);
			VERTEX = vec3(o.x + local.x, a.x + local.y + dot(b.xy, local.xz) - 0.01, o.z + local.z);
			NORMAL = normalize(mix(NORMAL, vec3(-b.x, 1.0, -b.y), 0.4));
		}
	} else {
		float h = max(VERTEX.y - o.y, 0.0);
		vec2 push = wind_at(VERTEX.xz * 0.6, fract(VERTEX.x * 1.7 + VERTEX.z), TIME) * sway;
		VERTEX.xz += push * COLOR.g * 0.18 + push * h * 0.006;
	}
}

void fragment() {
	vec4 c = texture(plants, vec3(UV, layer));
	vec4 n = texture(plant_detail, vec3(UV, layer));
	// Les mipmaps rongent la découpe : on la regonfle avec la distance.
	vec2 px = max(fwidth(UV) * 512.0, vec2(1.0));
	ALPHA = clamp(c.a * (1.0 + 0.14 * log2(max(px.x, px.y))), 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	vec3 color = c.rgb * tint * shade;
	ALBEDO = color;
	BACKLIGHT = color * vec3(1.35, 1.2, 0.55) * translucency;
	ROUGHNESS = n.z;
	SPECULAR = 0.3;
	vec2 tilt = (n.xy * 2.0 - 1.0) * 0.8;
	NORMAL = normalize(NORMAL + vec3(tilt, 0.0));
	AO = mix(0.6, 1.0, shade.g);
}
