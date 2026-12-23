shader_type spatial;
render_mode ambient_light_disabled, specular_schlick_ggx, depth_draw_always, cull_disabled;

#include "ground.gdshaderinc"
#include "trail.gdshaderinc"
#include "atmosphere.gdshaderinc"
#include "sky_baked.gdshaderinc"

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2DArray layer_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray layers : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 sun_dir = vec3(0.0, 0.2, -1.0);
uniform int reflection_steps = 28;
uniform float sky_gain = 1.0;
uniform float ring_light = 1.0; // éclat des ronds de pluie : 1 de jour, posé par shore/day_light.gd
uniform float night_dim = 0.0;
uniform sampler2D flow_map : filter_linear, repeat_disable; // vitesse x z, écume, profondeur (river.gd)

varying vec3 world;

#include "cloud_light.gdshaderinc"

// Le ciel complet dans le reflet : nuages, lune, étoiles, aurore. 0 (profil « bas ») : le seul
// dégradé d'atmosphère.
uniform float sky_reflection = 1.0;
uniform float glint_gain = 0.55; // force du chemin de lune et du scintillement du soleil
global uniform float wx_fog;
varying float sky_time; // `TIME`, pour les fonctions du ciel
varying float glint_spread; // variance des pentes non résolues par la normale
varying float glint_foot; // taille au sol d'un pixel

#define TIME sky_time
#include "night_sky.gdshaderinc"
#undef TIME

// Le relief cache-t-il le ciel dans cette direction ? L'image ne montre pas ce qui dépasse du cadre :
// on le lit dans la carte des hauteurs.
float hill_ahead(vec3 from, vec3 ray) {
	float hide = 0.0;
	float far = 5.0;
	for (int i = 0; i < 8; i++) {
		vec3 p = from + ray * far;
		hide = max(hide, smoothstep(-0.3, 0.5 + far * 0.05, textureLod(map_a, map_uv(p.xz), 0.0).x - p.y));
		far *= 1.6;
	}
	return hide;
}

// Ce que renvoie un rayon qui ne touche rien. `spread` : angle couvert par le pixel dans le reflet.
vec3 sky_seen(vec3 ray, float spread) {
	float energy = 1.0 / max(night_gain, 0.01);
	vec3 color = vec3(0.0);
	if (night < 0.999 || sky_reflection < 0.5) {
		color = sky_light_baked(ray, sun_dir, 6) * sky_gain;
		if (sky_reflection > 0.5) {
			color = sky_cover(ray, color);
		}
		color *= site_sky * energy;
	}
	if (night > 0.0 && sky_reflection > 0.5) {
		// La lune est bien plus vive que le disque peint au ciel : son image reste nette dans l'eau.
		vec3 dark = night_sky(ray, spread, 7.0);
		if (aurora > 0.0) {
			dark += aurora_mirror(ray) * aurora * aurora_veil();
		}
		color = mix(color, dark, night);
	}
	return color;
}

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
	sky_time = TIME;
	glint_foot = length(fwidth(sun_at.xz));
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
	// Mare calme : pentes serrées, reflet ramassé ; vent, pluie, courant et lointain l'étalent.
	glint_spread = 0.0012 + 0.0011 * min(length(wx_wind.xz), 12.0) + 0.012 * wx_rain + 0.03 * rapid + 0.005 * smoothstep(8.0, 90.0, dist);

	if (CAMERA_POSITION_WORLD.y < world.y) {
		// Vue d'en dessous : droit au-dessus, le ciel entre par une fenêtre ronde qui tremble ;
		// au-delà de l'angle limite, la surface renvoie le fond comme un miroir sombre.
		vec3 up = normalize(world - CAMERA_POSITION_WORLD);
		vec3 bumped = normalize(vec3(r.x * 0.35, 1.0, r.y * 0.35) + (n - vec3(0.0, 1.0, 0.0)) * 2.0);
		float facing = dot(up, bumped);
		float window = smoothstep(0.60, 0.74, facing);
		vec3 out_ray = normalize(vec3(up.x * 1.33, max(facing, 0.05), up.z * 1.33));
		vec3 above = sky_seen(out_ray, length(fwidth(out_ray))) * vec3(0.75, 0.95, 1.0);
		float glint = pow(clamp(1.0 - abs(tone_noise(world.xz * 3.0 + r * 1.5 + TIME * 0.35) - tone_noise(world.xz * 3.7 - r - TIME * 0.28 + 11.0)) * 2.4, 0.0, 1.0), 6.0);
		vec3 mirrored = vec3(0.010, 0.040, 0.042) * (1.0 + 2.5 * glint) * clamp(sky_gain, 0.1, 1.0);
		float rim = smoothstep(0.58, 0.66, facing) * (1.0 - smoothstep(0.66, 0.76, facing));
		ALBEDO = vec3(0.0);
		EMISSION = mix(mirrored, above + glint * 0.10, window) + vec3(0.06, 0.16, 0.16) * rim + vec3(0.2) * splat * ring_light;
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
		sun_specular = 0.0;
		NORMAL = -vn;
	} else {

		// Réfraction : on refuse les points situés devant la surface.
		// Seules les rides décalent : l'inclinaison moyenne tassait le bas de l'image en traînées.
		vec2 tilt = vn.xy - (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xy;
		vec2 bent = SCREEN_UV + tilt * vec2(0.9, -0.9) * clamp(deep, 0.0, 1.0) * 0.18 / max(dist * 0.25, 1.0) * border_fade(SCREEN_UV);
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
		vec3 body = site_body * (1.0 - absorb) * (1.0 - 0.85 * max(night_dim, night * sky_reflection));

		// Reflet : lancer de rayon dans l'image, sinon ciel calculé.
		vec3 ray = reflect(normalize(VERTEX), vn);
		vec3 world_ray = (INV_VIEW_MATRIX * vec4(ray, 0.0)).xyz;
		world_ray.y = abs(world_ray.y);
		vec3 mirror = sky_seen(normalize(world_ray), min(length(fwidth(world_ray)), 0.01));
		float sky_part = 1.0; // ce qui, du reflet, vient du ciel et non de l'image
		if (sky_reflection > 0.5) {
			float hill = hill_ahead(sun_at, normalize(world_ray));
			vec3 bank = mix(vec3(0.040, 0.045, 0.032) / max(night_gain, 0.01), vec3(0.004, 0.006, 0.011), night);
			mirror = mix(mirror, bank, hill);
			sky_part -= hill;
		}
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
				// On resserre le point touché par moitiés : sans cela le bord du reflet fait des marches.
				vec3 short_ = pos - ray * stride / 1.17;
				vec3 long_ = pos;
				for (int j = 0; j < 5; j++) {
					vec3 mid = (short_ + long_) * 0.5;
					vec4 c = PROJECTION_MATRIX * vec4(mid, 1.0);
					if (view_at(c.xy / c.w * 0.5 + 0.5, INV_PROJECTION_MATRIX).z - mid.z > 0.0) {
						long_ = mid;
					} else {
						short_ = mid;
					}
				}
				vec4 at = PROJECTION_MATRIX * vec4(long_, 1.0);
				suv = at.xy / at.w * 0.5 + 0.5;
				// Passé derrière un objet mince, le rayon ne l'a pas vraiment touché : on fond.
				float sure = border_fade(suv) * (1.0 - smoothstep(stride * 0.6, stride * 1.6, view_at(suv, INV_PROJECTION_MATRIX).z - long_.z));
				mirror = mix(mirror, textureLod(screen, suv, 1.0).rgb, sure);
				sky_part *= 1.0 - sure;
				break;
			}
		}
		float fresnel = 0.02 + 0.98 * pow(1.0 - max(dot(vn, VIEW), 0.0), 5.0);
		// La nuit, l'œil s'est habitué au noir : le ciel dans l'eau se lit mieux que ne le dit Fresnel.
		fresnel = mix(fresnel, 0.10 + 0.9 * fresnel, night * sky_reflection);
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
		EMISSION = mix(textureLod(screen, SCREEN_UV, 0.0).rgb, mix(through + body, mirror * (1.0 - 0.45 * wx_cloud * (1.0 - sky_reflection)), fresnel) * (1.0 - foam) + vec3(0.09, 0.12, 0.16) * foam + vec3(0.10, 0.12, 0.14) * splat * ring_light * (1.0 - foam), edge);
		ROUGHNESS = mix(0.09, 0.5, max(foam, rapid * 0.4));
		SPECULAR = 0.5 * edge;
		sun_specular = edge * (1.0 - foam) * clamp(sky_part * 1.3, 0.0, 1.0); // chemin de lumière (light)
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
			sun_specular *= 1.0 - green;
			NORMAL = normalize(mix(NORMAL, normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz), green));
		}
		NORMAL = NORMAL;
	}
}

// Diffus de Burley comme le reste du décor ; le reflet direct du soleil ou de la lune (la même
// lumière) suit la distribution gaussienne des pentes de l'eau et s'étire en chemin scintillant.
void light() {
	vec3 sun = LIGHT_COLOR * ATTENUATION;
	float veil = 1.0;
	if (LIGHT_IS_DIRECTIONAL) {
		sun *= cloud_sun(sun_at, mat3(INV_VIEW_MATRIX) * LIGHT, TIME);
		// Voilé ou sous la pluie, l'astre n'a plus de reflet net.
		veil = (1.0 - smoothstep(0.2, 0.8, wx_cloud)) * (1.0 - 0.95 * smoothstep(0.0, 0.35, wx_rain));
	}
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float nv = max(dot(NORMAL, VIEW), 1e-4);
	vec3 h = normalize(VIEW + LIGHT);
	float lh = clamp(dot(LIGHT, h), 0.0, 1.0);
	float fd90 = 2.0 * lh * lh * ROUGHNESS - 0.5;
	float burley = (1.0 + fd90 * pow(1.0 - nv, 5.0)) * (1.0 + fd90 * pow(1.0 - nl, 5.0)) * nl / PI;
	DIFFUSE_LIGHT += sun * burley;
	if (nl > 0.0 && sun_specular > 0.0 && veil > 0.0) {
		vec3 hw = mat3(INV_VIEW_MATRIX) * h;
		vec3 nw = mat3(INV_VIEW_MATRIX) * NORMAL;
		float hy = max(hw.y, 0.05);
		// Clapot fin, étiré en travers du regard vers l'astre : ses crêtes donnent des éclats couchés.
		// Trop petit pour le pixel, il revient dans la largeur de la distribution.
		vec3 toward = mat3(INV_VIEW_MATRIX) * LIGHT;
		vec2 ahead = normalize(toward.xz + vec2(1e-4, 0.0));
		// Déformé par un bruit large : des crêtes qui se courbent et se rompent, pas des barreaux.
		vec2 warp = vec2(tone_noise(sun_at.xz * 1.3 + TIME * 0.11), tone_noise(sun_at.xz * 1.7 + 19.0 - TIME * 0.09));
		vec2 q = vec2(dot(sun_at.xz, vec2(-ahead.y, ahead.x)) * 3.1, dot(sun_at.xz, ahead) * 8.0) + warp * vec2(2.5, 4.5);
		float seen = smoothstep(0.07, 0.015, glint_foot);
		vec2 chop = vec2(tone_noise(q + TIME * vec2(0.5, 0.9)) - tone_noise(q * 1.9 - TIME * vec2(0.7, 0.6) + 31.0),
				tone_noise(q * 0.8 - TIME * vec2(0.3, 0.8) + 7.0) - tone_noise(q * 2.3 + TIME * vec2(0.6, 0.4) + 53.0));
		// Près de l'œil, un grain plus fin rompt les grands éclats en traits.
		chop += 0.55 * (vec2(tone_noise(q * 2.7 + TIME * vec2(0.9, 1.3) + 71.0), tone_noise(q * 3.1 - TIME * vec2(1.1, 0.8) + 89.0)) - 0.5)
				* smoothstep(0.02, 0.005, glint_foot);
		vec2 slope = nw.xz / max(nw.y, 0.2) - hw.xz / hy + chop * sqrt(glint_spread) * 2.6 * seen;
		float gap = dot(slope, slope);
		float spread = glint_spread * mix(1.0, 0.16, seen);
		// Des éclats serrés sur les facettes bien tournées, et un halo doux dessous.
		float facets = exp(-gap / spread) / spread + 0.07 * exp(-gap / (glint_spread * 3.0)) / glint_spread;
		float fresnel = 0.02 + 0.98 * pow(1.0 - lh, 5.0);
		float shine = fresnel * facets / (4.0 * PI * hy * hy * hy * hy * max(nv, 0.1));
		// Plafond doux : un bord franc se lirait comme un défaut.
		SPECULAR_LIGHT += sun * (0.5 * shine / (0.5 + shine)) * glint_gain * veil * sun_specular * SPECULAR_AMOUNT;
	}
}
