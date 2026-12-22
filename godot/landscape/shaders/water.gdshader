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
uniform float night_dim = 0.0;
uniform sampler2D flow_map : filter_linear, repeat_disable; // vitesse x z, écume, profondeur (river.gd)

varying vec3 world;

#include "cloud_light.gdshaderinc"

void vertex() {
	VERTEX.y += wx_river;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

uniform vec3 meander = vec3(110.0, 13.0, 5.0);
uniform vec2 width = vec2(5.2, 1.6);
uniform vec2 opening = vec2(0.0);
uniform vec2 lake = vec2(0.0);

vec4 flow_here(vec2 w) {
	float mid = meander.x * sin(w.y * 0.0023) + meander.y * sin(w.y * 0.023 + 0.6) + meander.z * sin(w.y * 0.057 + 1.7);
	float half_ = width.x + width.y * sin(w.y * 0.041) + opening.x * smoothstep(16.0, 60.0, w.y) + opening.y * (1.0 - smoothstep(-128.0, -84.0, w.y));
	half_ = max(half_, sqrt(max(lake.x * lake.x - (w.y - lake.y) * (w.y - lake.y), 0.0))) * 1.5;
	vec2 at = vec2((w.x - mid) / half_ * 0.5 + 0.5, w.y / 384.0 + 0.5);
	if (at.y < 0.0 || at.y > 1.0) {
		return vec4(0.0, -0.4, 0.0, 1.0);
	}
	return textureLod(flow_map, at, 0.0);
}

float river_slope(float z) {
	return meander.x * 0.0023 * cos(z * 0.0023) + meander.y * 0.023 * cos(z * 0.023 + 0.6) + meander.z * 0.057 * cos(z * 0.057 + 1.7);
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
	sun_at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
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
	float splat = 0.0; // crête des ronds de pluie, éclaircie pour rester lisible sous FSR
	if (wx_rain > 0.01 && dist < 30.0) {
		vec2 ring = rain_rings(world.xz, TIME, wx_rain) + rain_rings(world.xz * 1.9 + 7.3, TIME * 1.15, wx_rain) * 0.7;
		float near_ = smoothstep(30.0, 10.0, dist);
		n = normalize(n + vec3(ring.x, 0.0, ring.y) * 0.45 * near_);
		splat = smoothstep(0.15, 0.9, length(ring)) * near_;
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

	if (CAMERA_POSITION_WORLD.y < world.y) {
		// Vue d'en dessous : droit au-dessus, le ciel entre par une fenêtre ronde qui tremble ;
		// au-delà de l'angle limite, la surface renvoie le fond comme un miroir sombre.
		vec3 up = normalize(world - CAMERA_POSITION_WORLD);
		vec3 bumped = normalize(vec3(r.x * 0.35, 1.0, r.y * 0.35) + (n - vec3(0.0, 1.0, 0.0)) * 2.0);
		float facing = dot(up, bumped);
		float window = smoothstep(0.60, 0.74, facing);
		vec3 out_ray = normalize(vec3(up.x * 1.33, max(facing, 0.05), up.z * 1.33));
		vec3 above = sky_light(out_ray, sun_dir, 3) * sky_gain * vec3(0.75, 0.95, 1.0);
		float glint = pow(clamp(1.0 - abs(tone_noise(world.xz * 3.0 + r * 1.5 + TIME * 0.35) - tone_noise(world.xz * 3.7 - r - TIME * 0.28 + 11.0)) * 2.4, 0.0, 1.0), 6.0);
		vec3 mirrored = vec3(0.010, 0.040, 0.042) * (1.0 + 2.5 * glint) * clamp(sky_gain, 0.1, 1.0);
		float rim = smoothstep(0.58, 0.66, facing) * (1.0 - smoothstep(0.66, 0.76, facing));
		ALBEDO = vec3(0.0);
		EMISSION = mix(mirrored, above + glint * 0.10, window) + vec3(0.06, 0.16, 0.16) * rim + vec3(0.2) * splat;
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
		sun_specular = 0.0;
		NORMAL = -vn;
	} else {

		// Réfraction : on refuse les points situés devant la surface.
		vec2 bent = SCREEN_UV + vn.xy * vec2(0.5, 0.5) * clamp(deep, 0.0, 1.0) * 0.18 / max(dist * 0.25, 1.0) * border_fade(SCREEN_UV);
		vec3 floor_view = view_at(bent, INV_PROJECTION_MATRIX);
		if (floor_view.z > VERTEX.z) {
			bent = SCREEN_UV;
			floor_view = view_at(bent, INV_PROJECTION_MATRIX);
		}
		float path = clamp(distance(floor_view, VERTEX), 0.0, 30.0);
		vec3 absorb = exp(-path * site_absorb);
		vec3 through = textureLod(screen, bent, 0.0).rgb * absorb;
		// Caustiques : deux bruits qui glissent ; leurs lignes de rencontre concentrent le soleil sur le fond.
		vec3 floor_world = (INV_VIEW_MATRIX * vec4(floor_view, 1.0)).xyz;
		float sunk = world.y - floor_world.y;
		if (sunk > 0.0 && sunk < 0.9 && dist < 25.0) {
			vec2 q = floor_world.xz * 4.2 + r * 0.6;
			float a1 = tone_noise(q + vec2(TIME * 0.55, TIME * 0.31));
			float a2 = tone_noise(q * 1.31 + vec2(-TIME * 0.43, TIME * 0.49) + 19.0);
			float web = pow(clamp(1.0 - abs(a1 - a2) * 2.6, 0.0, 1.0), 7.0);
			float shallow = smoothstep(0.02, 0.10, sunk) * smoothstep(0.9, 0.25, sunk) * smoothstep(25.0, 8.0, dist);
			through *= 1.0 + (web * 1.5 - 0.18) * shallow * (1.0 - wx_cloud);
		}
		vec3 body = site_body * (1.0 - absorb) * (1.0 - 0.85 * night_dim);

		// Reflet : lancer de rayon dans l'image, sinon ciel calculé.
		vec3 ray = reflect(normalize(VERTEX), vn);
		vec3 world_ray = (INV_VIEW_MATRIX * vec4(ray, 0.0)).xyz;
		world_ray.y = abs(world_ray.y);
		vec3 mirror = sky_light(world_ray, sun_dir, 6) * sky_gain * site_sky;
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
		// Écume : aux obstacles et dans les rapides (carte d'écoulement), étirée et portée par le courant.
		float froth = mix(texture(layers, vec3((world.xz - d0) * 1.3, 3.0)).a, texture(layers, vec3((world.xz - d1) * 1.3 + 0.4, 3.0)).a, k);
		vec2 along = -normalize(vec2(river_slope(world.z), 1.0));
		mat2 stretch = mat2(vec2(-along.y * 13.0, along.x * 4.0), vec2(along.x * 13.0, along.y * 4.0));
		// Filets allongés qui filent dans le sens du courant : défilement continu, deux phases fondues.
		vec2 s0 = stretch * (world.xz - d0 * 1.5);
		vec2 s1 = stretch * (world.xz - d1 * 1.5);
		float lace = mix(tone_noise(s0), tone_noise(s1 + 5.0), k);
		float fleck = mix(tone_noise((world.xz - d0) * 23.0), tone_noise((world.xz - d1) * 23.0 + 9.0), k);
		float churn = clamp((froth * 0.2 + lace * 0.5 + fleck * 0.3 - 0.5) * 1.9 + 0.5, 0.0, 1.0);
		float force = clamp(max(stream.z * 1.4, rapid * 0.45), 0.0, 1.0);
		float foam = smoothstep(0.76 - 0.55 * force, 0.96 - 0.48 * force, churn) * smoothstep(0.04, 0.25, force);
		// Des paquets, pas des bandes : la mousse se rompt en amas et en bulles.
		float clump = mix(tone_noise((world.xz - d0) * 2.3 + 3.0), tone_noise((world.xz - d1) * 2.3 + 31.0), k);
		foam *= smoothstep(0.30, 0.68, clump) * (0.35 + 0.65 * smoothstep(0.30, 0.70, fleck));
		// Collerette autour de ce qui perce la surface : mince épaisseur d'eau là où le lit est pourtant profond.
		float collar = smoothstep(0.20, 0.03, sunk) * smoothstep(0.015, 0.07, deep - sunk) * step(0.0, sunk);
		foam = max(foam, collar * smoothstep(0.25, 0.70, churn + 0.08) * smoothstep(0.02, 0.3, speed));
		foam = max(foam, smoothstep(0.62, 0.9, churn) * smoothstep(0.10, 0.02, deep) * 0.3);
		foam = max(foam, crest * (0.25 + 0.6 * froth));
		float ragged = 0.5 + tone_noise(world.xz * 3.1 + vec2(TIME * 0.3, 0.0));
		float edge = smoothstep(0.0, 0.12 * ragged, path);
		ALBEDO = vec3(0.82, 0.86, 0.92) * foam;
		EMISSION = mix(textureLod(screen, SCREEN_UV, 0.0).rgb, mix(through + body, mirror * (1.0 - 0.45 * wx_cloud), fresnel) * (1.0 - foam) + vec3(0.09, 0.12, 0.16) * foam + vec3(0.10, 0.12, 0.14) * splat * (1.0 - foam), edge);
		ROUGHNESS = mix(0.09, 0.5, max(foam, rapid * 0.4));
		SPECULAR = 0.5 * edge;
		sun_specular = SPECULAR;
		if (site_shine != vec3(0.0)) {
			// Le fond du lac rond bat, très bas, sous l'eau noire.
			float slow = tone_noise(floor_world.xz * 0.11 + vec2(TIME * 0.03, 0.0));
			float veins = smoothstep(0.09, 0.0, abs(tone_noise(floor_world.xz * 0.31 + slow * 2.0) - 0.5));
			float beat = pow(0.5 + 0.5 * sin(TIME * 0.45), 2.0);
			EMISSION += site_shine * veins * smoothstep(0.45, 0.75, slow) * smoothstep(0.4, 2.0, deep) * (0.25 + 0.75 * beat) * (1.0 - foam);
		}
		if (site_film > 0.0) {
			// Film d'huile : couleurs d'interférence par plaques, portées par le courant.
			vec2 p = world.xz * 0.55 - vel * TIME * 0.12;
			vec2 warp = vec2(tone_noise(p * 0.9), tone_noise(p * 0.9 + 31.0)) * 2.6;
			float thick = tone_noise(p + warp) * 0.72 + tone_noise((p + warp) * 3.1) * 0.28;
			float slick = smoothstep(0.42, 0.60, tone_noise(p * 0.33 + warp * 0.4 + 5.0)) * site_film * edge;
			vec3 hue = 0.5 + 0.5 * cos(6.2831853 * (thick * 3.4 + vec3(0.0, 0.33, 0.67)));
			EMISSION = mix(EMISSION, EMISSION * 0.55 + hue * mirror * 0.75 + hue * 0.022, slick);
			ROUGHNESS = mix(ROUGHNESS, 0.04, slick);
		}
		if (site_scum > 0.0) {
			// Lentilles d'eau : des radeaux de petites feuilles sur l'eau morte.
			float raft = tone_noise(world.xz * 0.23 + 3.0) * 0.65 + tone_noise(world.xz * 0.9) * 0.35;
			float near_bank = smoothstep(1.3, 0.15, deep);
			float cover = smoothstep(0.66 - 0.2 * site_scum, 0.74 - 0.2 * site_scum, raft + near_bank * 0.22);
			float leaf = smoothstep(0.62, 0.30, abs(tone_noise(world.xz * 21.0) - 0.62) * 2.0 + tone_noise(world.xz * 47.0) * 0.25);
			leaf = mix(leaf, 0.62, smoothstep(8.0, 30.0, dist));
			float green = cover * leaf * edge * step(0.02, deep);
			ALBEDO = mix(ALBEDO, mix(vec3(0.055, 0.105, 0.006), vec3(0.16, 0.22, 0.012), tone_noise(world.xz * 33.0)), green);
			EMISSION *= 1.0 - green;
			ROUGHNESS = mix(ROUGHNESS, 0.65, green);
			SPECULAR *= 1.0 - 0.7 * green;
			NORMAL = normalize(mix(NORMAL, normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz), green));
		}
		NORMAL = NORMAL;
	}
}

#include "surface_light.gdshaderinc"
