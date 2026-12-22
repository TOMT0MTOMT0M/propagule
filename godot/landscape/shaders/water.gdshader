shader_type spatial;
render_mode ambient_light_disabled, specular_schlick_ggx, depth_draw_always, cull_disabled;

#include "ground.gdshaderinc"
#include "trail.gdshaderinc"
#include "atmosphere.gdshaderinc"

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2DArray layer_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray layers : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 sun_dir = vec3(0.0, 0.2, -1.0);
uniform int reflection_steps = 28;
uniform float sky_gain = 1.0;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float river_slope(float z) {
	return 0.253 * cos(z * 0.0023) + 0.299 * cos(z * 0.023 + 0.6) + 0.285 * cos(z * 0.057 + 1.7);
}

vec2 ripple(vec2 p) {
	return texture(layer_detail, vec3(p, 8.0)).xy * 2.0 - 1.0;
}

float border_fade(vec2 uv) {
	vec2 k = smoothstep(vec2(0.0), vec2(0.10), uv) * smoothstep(vec2(1.0), vec2(0.90), uv);
	return k.x * k.y;
}

vec3 view_at(vec2 uv, mat4 inv_proj) {
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, textureLod(depth_map, uv, 0.0).r, 1.0);
	return v.xyz / v.w;
}

void fragment() {
	vec2 flow = normalize(vec2(-river_slope(world.z), -1.0));
	float bed = texture(map_a, map_uv(world.xz)).x;
	float deep = max(world.y - bed, 0.0);
	float speed = 0.20 + 0.35 * smoothstep(0.0, 0.7, deep);
	// Deux phases décalées : l'écoulement avance sans jamais étirer le motif.
	float t0 = fract(TIME * 0.35);
	float t1 = fract(TIME * 0.35 + 0.5);
	float k = abs(t0 * 2.0 - 1.0);
	vec2 r = vec2(0.0);
	r += mix(ripple(world.xz * 0.21 - flow * speed * t0 * 0.6), ripple(world.xz * 0.21 - flow * speed * t1 * 0.6 + 0.37), k) * 0.6;
	r += mix(ripple(world.xz * 0.73 - flow * speed * t0 * 2.0 + 0.2), ripple(world.xz * 0.73 - flow * speed * t1 * 2.0 + 0.7), k) * 0.4;
	float dist = length(VERTEX);
	float calm = mix(0.055, 0.02, smoothstep(10.0, 120.0, dist)) * (0.5 + 0.9 * smoothstep(0.5, 0.05, deep));
	vec3 n = normalize(vec3(r.x * calm, 1.0, r.y * calm));
	// Ondes laissées par la créature (trail.gd) : elles inclinent la surface et accrochent le ciel.
	float held = trail_mask(world.xz);
	float crest = 0.0;
	if (held > 0.0) {
		vec2 at = world.xz / trail_frame.z;
		vec2 e = vec2(1.0 / 512.0, 0.0);
		vec2 g = vec2(texture(waves, at + e.xy).r - texture(waves, at - e.xy).r, texture(waves, at + e.yx).r - texture(waves, at - e.yx).r);
		g = clamp(g, vec2(-1.2), vec2(1.2)) * held;
		n = normalize(n - vec3(g.x, 0.0, g.y) * 0.42);
		crest = smoothstep(0.35, 1.1, texture(waves, at).r * held);
	}
	vec3 vn = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	// Réfraction : on refuse les points situés devant la surface.
	vec2 bent = SCREEN_UV + vn.xy * vec2(0.5, 0.5) * clamp(deep, 0.0, 1.0) * 0.18 / max(dist * 0.25, 1.0) * border_fade(SCREEN_UV);
	vec3 floor_view = view_at(bent, INV_PROJECTION_MATRIX);
	if (floor_view.z > VERTEX.z) {
		bent = SCREEN_UV;
		floor_view = view_at(bent, INV_PROJECTION_MATRIX);
	}
	float path = clamp(distance(floor_view, VERTEX), 0.0, 30.0);
	vec3 absorb = exp(-path * vec3(0.85, 0.72, 1.25));
	vec3 through = textureLod(screen, bent, 0.0).rgb * absorb;
	vec3 body = vec3(0.020, 0.021, 0.011) * (1.0 - absorb);

	// Reflet : lancer de rayon dans l'image, sinon ciel calculé.
	vec3 ray = reflect(normalize(VERTEX), vn);
	vec3 world_ray = (INV_VIEW_MATRIX * vec4(ray, 0.0)).xyz;
	world_ray.y = abs(world_ray.y);
	vec3 mirror = sky_light(world_ray, sun_dir, 6) * sky_gain;
	float stride = 0.10 + dist * 0.02;
	vec3 pos = VERTEX + ray * stride * fract(52.98 * fract(dot(FRAGCOORD.xy, vec2(0.0671, 0.00584))));
	for (int i = 0; i < reflection_steps; i++) {
		pos += ray * stride;
		stride *= 1.17;
		vec4 clip = PROJECTION_MATRIX * vec4(pos, 1.0);
		vec2 suv = clip.xy / clip.w * 0.5 + 0.5;
		if (clip.w <= 0.0 || any(lessThan(suv, vec2(0.0))) || any(greaterThan(suv, vec2(1.0)))) {
			break;
		}
		float gap = view_at(suv, INV_PROJECTION_MATRIX).z - pos.z;
		if (gap > 0.0 && gap < stride * 2.2) {
			mirror = mix(mirror, textureLod(screen, suv, 1.0).rgb, border_fade(suv));
			break;
		}
	}
	float fresnel = 0.02 + 0.98 * pow(1.0 - max(dot(vn, VIEW), 0.0), 5.0);
	// Écume rare, sur les hauts-fonds et au ras des berges.
	float froth = texture(layers, vec3(world.xz * 0.9 - flow * speed * t0 * 0.7, 3.0)).a * (1.0 - k) + texture(layers, vec3(world.xz * 0.9 - flow * speed * t1 * 0.7 + 0.4, 3.0)).a * k;
	float foam = smoothstep(0.62, 0.95, froth) * smoothstep(0.10, 0.02, deep) * 0.35;
	foam = max(foam, crest * (0.25 + 0.6 * froth));
	float edge = smoothstep(0.0, 0.035, path);
	ALBEDO = vec3(0.35) * foam;
	EMISSION = mix(textureLod(screen, SCREEN_UV, 0.0).rgb, mix(through + body, mirror, fresnel) * (1.0 - foam), edge);
	ROUGHNESS = 0.09;
	SPECULAR = 0.5 * edge;
	NORMAL = vn;
}
