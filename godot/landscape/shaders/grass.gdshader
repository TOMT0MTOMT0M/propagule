shader_type spatial;
render_mode cull_disabled, world_vertex_coords;

#include "ground.gdshaderinc"
#include "wind.gdshaderinc"
#include "trail.gdshaderinc"

uniform vec3 focus = vec3(0.0); // caméra
uniform vec4 reach = vec4(0.0, 0.0, 18.0, 26.0); // apparition, disparition
uniform float reed = 0.0;
uniform float clear = 0.3;
uniform float dew = 0.0; // rosée, petites créatures seulement
uniform vec3 tip_color : source_color = vec3(0.58, 0.55, 0.40);

varying vec3 tint;
varying float up_blade;
varying float crush;
varying vec3 world;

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
	size *= mix(0.25, 1.0, smoothstep(clear * 0.5, clear * 1.6, distance(focus.xz, o.xz)));
	if (rnd.x > cover || size < 0.02) {
		VERTEX = o - vec3(0.0, 500.0, 0.0);
	} else {
		vec3 local = (VERTEX - o) * size;
		float vigor = 0.42 + 0.75 * a.y + 0.9 * (b.w - 0.4) + 0.35 * rnd.z;
		local.y *= mix(clamp(vigor, 0.28, 1.4), 1.0, reed);
		float t = UV.y;
		vec4 mark = trail_at(o.xz);
		crush = mark.g;
		vec2 push = wind_at(o.xz, rnd.z, TIME) * t * t * (1.0 - 0.8 * crush);
		float tall = max(local.y, 0.0);
		local.xz += push * tall * 1.6;
		local.y -= dot(push, push) * tall * 0.9;
		// Couchée au passage : le brin pivote vers le sens de la marche puis se relève (trail.gd).
		float lean = crush * (1.05 + 0.35 * rnd.y);
		local.xz += mark.ba * tall * sin(lean);
		local.y = mix(local.y, local.y * cos(lean) + 0.012, step(0.001, crush));
		VERTEX = vec3(o.x + local.x, a.x + local.y + dot(b.xy, local.xz) - 0.015, o.z + local.z);
		vec3 ground_n = normalize(vec3(-b.x, 1.0, -b.y));
		NORMAL = normalize(mix(NORMAL, ground_n, 0.5));
		float dry = meadow_dry(a, b, o.xz);
		// Une touffe partage sa teinte ; le brin n'y ajoute qu'un écart faible.
		float clump = tone_noise(o.xz * 1.9 + 11.0);
		vec3 fresh = meadow_tint(a, b, o.xz) * (0.62 + 0.62 * clump) * (0.82 + 0.36 * rnd.w);
		fresh = mix(fresh, fresh * vec3(0.78, 1.04, 1.10), smoothstep(0.55, 0.85, clump) * (1.0 - dry));
		float straw = step(0.97 - 0.34 * dry, fract(rnd.w * 7.3 + COLOR.r));
		tint = mix(fresh, tip_color * (0.45 + 0.35 * rnd.z), max(straw * 0.6, t * t * (0.05 + 0.20 * dry)));
		tint = mix(tint, mix(vec3(0.075, 0.098, 0.030), tip_color * 0.6, t * 0.45), reed);
		up_blade = t;
		world = VERTEX;
	}
}

void fragment() {
	float root = smoothstep(0.0, 0.75, up_blade);
	// Nervure centrale et stries : invisibles de loin, utiles au ras du sol.
	float rib = 1.0 - 0.28 * smoothstep(0.16, 0.02, abs(UV.x - 0.5)) + 0.10 * sin(UV.x * 60.0);
	float close = smoothstep(2.5, 0.8, -VERTEX.z);
	ALBEDO = tint * mix(0.40, 1.05, root) * mix(1.0, rib, close) * (1.0 - 0.18 * crush);
	BACKLIGHT = vec3(1.30, 1.36, 0.52) * root * mix(1.0, 0.72 + 0.4 * rib, close);
	ROUGHNESS = 0.50;
	SPECULAR = 0.35 * root;
	AO = mix(0.22, 1.0, root);
	AO_LIGHT_AFFECT = 0.65;
	vec3 blade_n = FRONT_FACING ? NORMAL : -NORMAL;
	NORMAL = blade_n;
	if (dew > 0.0) {
		// Fines gouttes : de petits points très lisses, répartis le long du brin.
		vec2 cell = vec2(UV.x * 2.0, UV.y * 38.0);
		vec2 id = floor(cell);
		float pick = fract(sin(dot(id + floor(world.xz * 40.0), vec2(12.9898, 78.233))) * 43758.5453);
		float drop = smoothstep(0.42, 0.25, length(fract(cell) - 0.5)) * step(0.80, pick) * dew * close;
		ROUGHNESS = mix(ROUGHNESS, 0.06, drop);
		SPECULAR = mix(SPECULAR, 1.0, drop);
		ALBEDO *= 1.0 - 0.3 * drop;
		EMISSION = vec3(0.10, 0.11, 0.12) * drop;
		NORMAL = normalize(NORMAL + vec3((fract(cell) - 0.5) * vec2(2.4, -2.4), 0.0) * drop);
	}
}

#include "leaf_light.gdshaderinc"
