shader_type spatial;
render_mode cull_disabled, world_vertex_coords, diffuse_lambert_wrap, specular_schlick_ggx;

#include "ground.gdshaderinc"
#include "wind.gdshaderinc"

uniform vec3 focus = vec3(0.0); // caméra
uniform vec4 walker = vec4(0.0, 0.0, 0.0, 0.5); // position et rayon de la créature
uniform vec4 reach = vec4(0.0, 0.0, 18.0, 26.0); // apparition, disparition
uniform float reed = 0.0;
uniform vec3 tip_color : source_color = vec3(0.57, 0.53, 0.36);

varying vec3 tint;
varying float up_blade;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vec4 rnd = INSTANCE_CUSTOM;
	vec2 uv = map_uv(o.xz);
	vec4 a = textureLod(map_a, uv, 0.0);
	vec4 b = textureLod(map_b, uv, 0.0);
	float over = a.x - river_level(o.z);
	float cover = meadow(a, b, o.z);
	if (reed > 0.5) {
		cover = smoothstep(-0.30, -0.05, over) * smoothstep(0.42, 0.12, over) * smoothstep(0.50, 0.62, b.w) * (1.0 - a.w);
	}
	float d = distance(focus.xz, o.xz) * (0.88 + 0.24 * rnd.y);
	float size = smoothstep(reach.x, reach.y + 0.001, d) * (1.0 - smoothstep(reach.z, reach.w, d));
	if (rnd.x > cover || size < 0.02) {
		VERTEX = o - vec3(0.0, 500.0, 0.0);
	} else {
		vec3 local = (VERTEX - o) * size;
		float vigor = 0.55 + 0.6 * a.y + 0.55 * (b.w - 0.4) + 0.25 * rnd.z;
		local.y *= mix(clamp(vigor, 0.35, 1.35), 1.0, reed);
		float t = UV.y;
		vec2 push = wind_at(o.xz, rnd.z, TIME) * t * t;
		vec2 away = o.xz - walker.xz;
		float near = smoothstep(walker.w + 0.38, walker.w * 0.5, length(away));
		push += normalize(away + 1e-4) * near * t * 1.1;
		float tall = max(local.y, 0.0);
		local.xz += push * tall * 1.6;
		local.y -= dot(push, push) * tall * 0.9;
		VERTEX = vec3(o.x + local.x, a.x + local.y + dot(b.xy, local.xz) - 0.015, o.z + local.z);
		vec3 ground_n = normalize(vec3(-b.x, 1.0, -b.y));
		NORMAL = normalize(mix(NORMAL, ground_n, 0.55));
		vec3 fresh = meadow_tint(a, b) * (0.7 + 0.65 * rnd.w);
		float straw = step(0.92 - 0.24 * (1.0 - a.y), fract(rnd.w * 7.3 + COLOR.r));
		tint = mix(fresh, tip_color * (0.45 + 0.35 * rnd.z), max(straw * 0.65, t * t * 0.22));
		tint = mix(tint, mix(vec3(0.075, 0.098, 0.030), tip_color * 0.6, t * 0.45), reed);
		up_blade = t;
	}
}

void fragment() {
	float root = smoothstep(0.0, 0.65, up_blade);
	ALBEDO = tint * mix(0.55, 1.05, root);
	BACKLIGHT = tint * vec3(1.0, 1.08, 0.58) * 0.85 * root;
	ROUGHNESS = 0.62;
	SPECULAR = 0.22 * root;
	AO = mix(0.45, 1.0, root);
	AO_LIGHT_AFFECT = 0.5;
	if (!FRONT_FACING) {
		NORMAL = normalize(mix(-NORMAL, NORMAL, 0.65));
	}
}
