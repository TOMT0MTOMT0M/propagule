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
uniform sampler2D flow_map : filter_linear, repeat_disable; // vitesse x z, écume, profondeur (river.gd)

varying vec3 world;

void vertex() {
	VERTEX.y += wx_river;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec4 flow_here(vec2 w) {
	float mid = 110.0 * sin(w.y * 0.0023) + 13.0 * sin(w.y * 0.023 + 0.6) + 5.0 * sin(w.y * 0.057 + 1.7);
	float half_ = (5.2 + 1.6 * sin(w.y * 0.041)) * 1.5;
	vec2 at = vec2((w.x - mid) / half_ * 0.5 + 0.5, w.y / 384.0 + 0.5);
	if (at.y < 0.0 || at.y > 1.0) {
		return vec4(0.0, -0.4, 0.0, 1.0);
	}
	return textureLod(flow_map, at, 0.0);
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
	float bed = texture(map_a, map_uv(world.xz)).x;
	float deep = max(world.y - bed, 0.0);
	vec4 stream = flow_here(world.xz);
	vec2 vel = stream.xy * (1.0 + wx_river * 1.4);
	float speed = length(vel);
	float rapid = smoothstep(0.55, 1.25, speed);
	// Deux phases décalées : l'écoulement avance sans jamais étirer le motif.
	float phase = tone_noise(world.xz * 0.6) * 0.6;
	float t0 = fract(TIME * 0.7 + phase);
	float t1 = fract(TIME * 0.7 + phase + 0.5);
	float k = abs(t0 * 2.0 - 1.0);
	vec2 d0 = vel * (t0 - 0.5) * 1.4;
	vec2 d1 = vel * (t1 - 0.5) * 1.4;
	vec2 r = vec2(0.0);
	r += mix(ripple((world.xz - d0) * 0.23), ripple((world.xz - d1) * 0.23 + 0.37), k) * 0.55;
	r += mix(ripple((world.xz - d0) * 0.81 + 0.2), ripple((world.xz - d1) * 0.81 + 0.7), k) * 0.45;
	float dist = length(VERTEX);
	float calm = mix(0.045, 0.018, smoothstep(10.0, 120.0, dist)) * (0.5 + 0.7 * smoothstep(0.1, 0.6, speed));
	calm += (rapid * 0.20 + stream.z * 0.14) / (1.0 + dist * 0.04);
	vec3 n = normalize(vec3(r.x * calm, 1.0, r.y * calm));
	if (wx_rain > 0.01 && dist < 18.0) {
		vec2 ring = rain_rings(world.xz, TIME, wx_rain) * 0.20 * smoothstep(18.0, 8.0, dist);
		n = normalize(n + vec3(ring.x, 0.0, ring.y));
	}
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
	// Écume : aux obstacles et dans les rapides (carte d'écoulement), advectée par le courant.
	float froth = mix(texture(layers, vec3((world.xz - d0) * 1.3, 3.0)).a, texture(layers, vec3((world.xz - d1) * 1.3 + 0.4, 3.0)).a, k);
	float lace = mix(tone_noise((world.xz - d0) * 7.0), tone_noise((world.xz - d1) * 7.0 + 5.0), k);
	float fleck = mix(tone_noise((world.xz - d0) * 23.0), tone_noise((world.xz - d1) * 23.0 + 9.0), k);
	float churn = froth * 0.25 + lace * 0.40 + fleck * 0.35;
	float foam = smoothstep(0.78 - 0.30 * stream.z, 0.90 - 0.28 * stream.z, churn + 0.04) * smoothstep(0.05, 0.3, stream.z) * 0.85;
	foam = max(foam, smoothstep(0.62, 0.9, churn) * smoothstep(0.10, 0.02, deep) * 0.3);
	foam = max(foam, crest * (0.25 + 0.6 * froth));
	float ragged = 0.5 + tone_noise(world.xz * 3.1 + vec2(TIME * 0.3, 0.0));
	float edge = smoothstep(0.0, 0.12 * ragged, path);
	ALBEDO = vec3(0.62) * foam;
	EMISSION = mix(textureLod(screen, SCREEN_UV, 0.0).rgb, mix(through + body, mirror * (1.0 - 0.45 * wx_cloud), fresnel) * (1.0 - foam), edge);
	ROUGHNESS = mix(0.09, 0.5, max(foam, rapid * 0.4));
	SPECULAR = 0.5 * edge;
	NORMAL = vn;
}
