// Le sol et l'eau du satellite : une seule matière pour toutes les grilles, de l'orbite au sol.
shader_type spatial;
render_mode unshaded, cull_back, fog_disabled, shadows_disabled, skip_vertex_transform;

#include "planet_shape.gdshaderinc"
#include "planet_air.gdshaderinc"
#include "planet_color.gdshaderinc"

instance uniform vec4 ring; // pas (m), centre de la grille depuis le point visé (est, sud), moitié (mailles)
instance uniform float melt; // fondu de toute la grille vers la suivante, 0 à 1
uniform int shade_steps = 28;
uniform sampler2D tint_cap : filter_linear, repeat_enable; // mer, banquise : pour les pôles seulement
uniform vec4 glow_at; // lueur du lieu caché : place depuis le point visé (m), rayon (m), force
uniform int view_mode = 0; // contrôle : 1 pentes, 2 hauteurs, 3 couleur sans lumière

varying highp vec2 at;

void vertex() {
	vec2 cell = VERTEX.xz;
	float edge = max(abs(cell.x), abs(cell.y)) / ring.w;
	float morph = max(smoothstep(0.72, 0.94, edge), melt);
	// Au bord, une maille sur deux glisse sur sa voisine : la grille devient celle du niveau suivant.
	cell -= fract(cell * 0.5) * 2.0 * morph;
	at = inside(cell * ring.x + ring.yz);
	float grain;
	float h = ground_height(at, ring.x * (1.0 + morph), grain);
	h = max(h, max(0.0, lake_level(at)));
	VERTEX = (VIEW_MATRIX * vec4(place_of(at, h * height_keep), 1.0)).xyz;
}

// Un rideau autour de chaque pôle, vers 68 degrés, qui ondule et se défait par endroits.
vec3 aurora(vec2 d) {
	float south = (target_at.y + d.y) / WORLD.y;
	float away = min(south, 1.0 - south) * PI;
	if (away > 0.62) {
		return vec3(0.0);
	}
	vec4 slow = noise_lod(d, 0, 1300.0);
	float arc = away - 0.37 - 0.16 * (slow.r - 0.5);
	// Net vers le pôle opposé, longue traîne de l'autre côté, comme un rideau vu d'en haut.
	float curtain = exp(-pow(arc / (arc > 0.0 ? 0.007 : 0.022), 2.0));
	float veil = exp(-pow(arc / 0.06, 2.0));
	float rays = 0.55 + 0.6 * noise_lod(d, 2, 60.0).b;
	return (vec3(0.05, 0.40, 0.23) * curtain * rays + vec3(0.02, 0.05, 0.07) * veil)
			* smoothstep(0.30, 0.65, slow.b) * 0.16;
}

float sun_shadow(vec2 d, float h, float pix, vec3 local, float squeeze) {
	if (local.y < -0.03) {
		return 0.0;
	}
	vec2 toward = vec2(local.x / squeeze, local.z);
	float flat_part = dot(local.xz, local.xz);
	float from = max(pix * 1.5, 0.6);
	float reach = clamp(720.0 / max(local.y, 0.12), 900.0, 5000.0);
	float grow = pow(max(reach / from, 2.0), 1.0 / float(shade_steps));
	float lit = 1.0;
	float t = from;
	float bias = 0.05 + 0.25 * pix;
	for (int i = 0; i < shade_steps; i++) {
		float ray = h + bias + local.y * t + 0.5 * curve * flat_part * t * t;
		float grain;
		float g = ground_height(d + toward * t, max(pix, t * 0.12), grain);
		lit = min(lit, clamp((ray - g) / (t * 0.030 + 0.2 * pix) + 0.35, 0.0, 1.0));
		if (lit <= 0.0 || ray > 720.0) {
			break;
		}
		t *= grow;
	}
	return smoothstep(0.0, 1.0, lit);
}

void fragment() {
	vec3 ro = INV_VIEW_MATRIX[3].xyz;
	vec3 here = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float far = length(here - ro);
	vec3 rd = (here - ro) / far;
	vec2 d = at;
	Frame f = frame_at(d);
	float pix = far * pixel_angle / sqrt(clamp(-dot(rd, f.up), 0.05, 1.0));

	// Relief au pixel : différences centrées sur les hauteurs vraies.
	float grain;
	float skip;
	float h = ground_height(d, pix, grain);
	float e = max(pix, grain);
	vec2 sx = vec2(e / f.squeeze, 0.0);
	vec2 sz = vec2(0.0, e);
	vec2 tilt = vec2(ground_height(d + sx, pix, skip) - ground_height(d - sx, pix, skip),
			ground_height(d + sz, pix, skip) - ground_height(d - sz, pix, skip)) / (2.0 * e);
	float w = max(48.0, pix);
	vec2 wx = vec2(w / f.squeeze, 0.0);
	vec2 wz = vec2(0.0, w);
	float hx0 = ground_height(d - wx, w, skip);
	float hx1 = ground_height(d + wx, w, skip);
	float hz0 = ground_height(d - wz, w, skip);
	float hz1 = ground_height(d + wz, w, skip);
	float broad = length(vec2(hx1 - hx0, hz1 - hz0)) / (2.0 * w);
	float slope = length(tilt);

	vec3 local = vec3(dot(sun_dir, f.east), dot(sun_dir, f.up), -dot(sun_dir, f.north));
	float level = max(0.0, lake_level(d));
	bool sea = level <= 0.0;
	float hollow = (hx0 + hx1 + hz0 + hz1) * 0.25 - h;
	float pit = hollow * min(1.0, 48.0 / w);
	Land land = land_at(d, h, h - level, !sea, pix, broad, slope, pit, local, f.squeeze);
	vec3 normal = normalize(vec3(-tilt.x, 1.0, -tilt.y));
	float flat_ice = 0.0;

	// Eau : la mer au niveau 0, chaque lac au sien, la rivière dans son lit.
	float depth = level - h;
	float soft = max(slope * pix, 0.04);
	float water = smoothstep(-soft, soft, depth);

	// Autour des pôles, la banquise de la carte est découpée en quartiers : son bord se retrace sur la sphère.
	float cap = around_pole(d).z * (1.0 - smoothstep(0.0, 0.2, drowned(d)));
	if (cap > 0.0) {
		vec2 seen = smooth_read(tint_cap, map_uv(d)).rg;
		float at_sea = smoothstep(0.42, 0.58, seen.r) * cap;
		float hold = mix(1.0 - water, seen.g / max(seen.r, 0.05), cap) + (noise_at(d, 1).g - 0.5) * 0.45
				+ (noise_at(d, 2).b - 0.5) * 0.40 + (noise_at(d, 3).g - 0.5) * 0.25;
		float frozen = smoothstep(0.47, 0.53, hold);
		water = mix(water, 1.0 - frozen, at_sea);
		depth = mix(depth, 40.0, at_sea);
		float lead = smoothstep(0.10, 0.03, abs(noise_at(d, 3).r - 0.5)) * 0.35; // chenaux regelés
		land.color = mix(land.color, vec3(0.66, 0.71, 0.77) * (1.0 - lead) * (0.9 + 0.2 * noise_at(d, 2).a), at_sea);
		land.stream *= 1.0 - at_sea;
		normal = normalize(mix(normal, vec3(0.0, 1.0, 0.0), at_sea * 0.9));
		flat_ice = at_sea;
	}

	// Lumière.
	float up_sun = local.y;
	vec3 beam = sun_through(max(h, level), up_sun) * SUN * smoothstep(-0.03, 0.05, up_sun);
	float shadow = mix(sun_shadow(d, max(h, level), pix, local, f.squeeze), 1.0, flat_ice);
	if (cloud_amount > 0.0) {
		vec2 toward = vec2(local.x / f.squeeze, local.z) * cloud_high / max(up_sun, 0.15);
		shadow *= 1.0 - 0.72 * cloud_cover(d + toward, max(pix, 20.0));
	}
	// Occlusion large : un creux voit moins de ciel que la crête.
	float open = clamp(1.0 - 0.012 * hollow, 0.62, 1.15) * (0.55 + 0.45 * normal.y);
	vec3 sky = sky_light(up_sun) * 1.7;
	float facing = max(dot(normal, local), 0.0);
	// Une paroi à l'ombre reçoit la lumière de la paroi d'en face : une gorge n'est jamais noire.
	float wall = max(smoothstep(0.80, 1.6, slope), smoothstep(4.0, 13.0, pit));
	vec3 bounce = beam * max(up_sun, 0.0) * vec3(0.26, 0.225, 0.18) * wall * (1.0 - facing * shadow);
	vec3 col = land.color / PI * (beam * facing * shadow + sky * open + bounce);

	// Fond vu à travers l'eau, puis l'eau elle-même.
	vec4 n2 = noise_at(d, 2);
	vec4 n3 = noise_at(d, 3);
	vec4 n5 = noise_at(d, 5);
	vec4 n6 = noise_at(d, 6);
	float deep = max(depth, 0.0);
	vec3 fade = sea ? vec3(0.170, 0.046, 0.034) : vec3(0.230, 0.110, 0.140);
	// Fond : vase, algues et roche ; du sable clair seulement devant une plage.
	float pale = clamp(land.sandy * 1.1 + 0.10 + (n2.g - 0.5) * 0.35 + (n3.b - 0.5) * 0.35, 0.0, 1.0);
	vec3 bed = mix(vec3(0.066, 0.076, 0.046), vec3(0.255, 0.225, 0.155), pale);
	vec3 body = sea ? vec3(0.0040, 0.0165, 0.0400) : vec3(0.0075, 0.0165, 0.0170);
	body *= 1.0 + 0.35 * (noise_at(d, 0).g - 0.5) + 0.25 * (noise_at(d, 1).r - 0.5);
	vec3 seen = exp(-2.0 * fade * deep);
	vec3 wet = bed * 0.75 * seen + body * (1.0 - exp(-2.6 * fade * deep));
	if (sea) {
		float surf = smoothstep(1.3, 0.25, deep) * clamp(0.10 + 0.30 * land.sandy + (n5.g - 0.5) * 0.9 + (n6.g - 0.5) * 0.6, 0.0, 1.0);
		wet = mix(wet, vec3(0.60), surf * 0.35);
	}
	vec3 lit_water = wet / PI * (beam * max(up_sun, 0.0) * mix(0.45, 1.0, shadow) + sky);
	float waves = smoothstep(0.5, 0.08, pix);
	vec3 swell = normalize(vec3(((n5.r - 0.5) * 0.035 + (n6.r - 0.5) * 0.045) * waves, 1.0,
			((n5.b - 0.5) * 0.035 + (n6.b - 0.5) * 0.045) * waves));
	vec3 view = vec3(-dot(rd, f.east), -dot(rd, f.up), dot(rd, f.north));
	float rough = 0.40 + 0.08 * (n2.b - 0.5) + 0.06 * (noise_at(d, 1).g - 0.5);
	vec3 shine = beam * shadow * glint(swell, view, local, rough) * 0.42;
	float mirror = 0.02 + 0.98 * pow(1.0 - clamp(dot(swell, view), 0.0, 1.0), 5.0);
	shine += sky * 0.5 * mirror;
	lit_water += shine;
	col = mix(col, lit_water, water);

	float river = land.stream * (1.0 - water);
	if (river > 0.0) {
		// La même eau que les lacs, moins profonde : on y voit le fond.
		const vec3 FADE = vec3(0.230, 0.110, 0.140);
		vec3 through = exp(-2.0 * FADE * land.stream_depth);
		vec3 flow = mix(vec3(0.034, 0.038, 0.024), vec3(0.085, 0.078, 0.054), n3.b) * 0.75 * through
				+ vec3(0.0075, 0.0165, 0.0170) * (1.0 - exp(-2.6 * FADE * land.stream_depth));
		col = mix(col, flow / PI * (beam * max(up_sun, 0.0) * mix(0.45, 1.0, shadow) + sky * open) + shine * 0.7, river);
	}
	if (moon > 0.0) {
		// Aucune ville. Un peu de lune, et le vivant qui luit près des côtes.
		float night = moon * nightfall(up_sun);
		vec3 from_moon = normalize(view + vec3(-0.55, 0.0, -0.35));
		// Neige et sable ne ressortent pas plus que le reste : la lune éclaire peu.
		vec3 dim = land.color / (1.0 + 5.0 * dot(land.color, vec3(0.3, 0.6, 0.1)));
		vec3 pale_land = dim * 0.17 * max(dot(normal, from_moon), 0.0) + 0.0016;
		col *= mix(1.0, smoothstep(0.0, 0.24, up_sun), moon);
		col += mix(pale_land, wet * 0.12 + 0.0026, water) * MOONLIGHT * night;
		if (sea) {
			float threads = max(1.0 - 4.5 * abs(n2.r - 0.5), 0.0) * smoothstep(0.35, 0.95, noise_at(d, 1).b)
					* smoothstep(0.74, 0.94, 0.7 * noise_at(d, 0).b + 0.3 * noise_at(d, 1).a);
			col += vec3(0.020, 0.290, 0.560) * threads * exp(-deep / 14.0) * water * (1.0 - flat_ice) * night * 0.5;
		}
	}
	if (view_mode == 1) {
		col = normal.xzy * 0.5 + 0.5;
	} else if (view_mode == 2) {
		col = vec3(fract(h / 50.0), h / 700.0, water);
	} else if (view_mode == 3) {
		col = land.color;
	} else {
		through_air(ro, rd, far, true, col);
		clouds_over(ro, rd, far, col);
		if (moon > 0.0) {
			col += aurora(d) * nightfall(up_sun) * moon;
		}
		if (glow_at.w > 0.0) {
			vec2 away = (d - glow_at.xy) * vec2(f.squeeze, 1.0) / glow_at.z;
			float spot = exp(-2.6 * dot(away, away)) + 0.12 * exp(-0.7 * dot(away, away));
			col += vec3(0.020, 0.230, 0.140) * spot * glow_at.w * nightfall(up_sun);
		}
		col = developed(col);
	}
	ALBEDO = col;
}
