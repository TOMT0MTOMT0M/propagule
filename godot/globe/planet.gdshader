// La Terre vers l'an 6200, tracée au rayon sur un quad plein écran.
// Le trait de côte vient de l'altitude réelle et de `sea_level`, pixel par pixel.
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform sampler2D height_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D color_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// R : terrain enfoncé ou soulevé ; G : glace revenue ; B : Antarctique ouest ; A : cuvette sèche.
uniform sampler2D mask_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D cloud_map : filter_linear_mipmap_anisotropic, repeat_enable;

uniform float sea_level = 9.0;
uniform float inland_level = -43.0; // Mer Rétrécie : 15 m sous le niveau actuel
uniform mat3 to_planet;
uniform vec3 sun_dir = vec3(-0.7, 0.2, 0.6);
uniform float clock = 0.0;
uniform float cloud_amount : hint_range(0.0, 1.0) = 1.0;
// Direction et rayon de chaque lac d'impact. Le premier est parfaitement rond.
uniform vec4 craters[7];

const float TOP = 1.026;
const float SCALE_H = 0.0032;
const vec3 RAYLEIGH = vec3(14.5, 34.0, 83.0);
const vec3 OZONE = vec3(1.6, 4.6, 0.3);
const float MIE = 5.0;
const float SUN = 11.0;
const int STEPS = 14;

float hash(ivec3 c) {
	uvec3 q = uvec3(c + 32768) * uvec3(1597334673u, 3812015801u, 2798796415u);
	uint n = (q.x ^ q.y ^ q.z) * 1597334673u;
	n ^= n >> 15u;
	return float(n * 2246822519u >> 8u) / 16777215.0;
}

float noise(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = p - cell;
	f = f * f * (3.0 - 2.0 * f);
	ivec3 c = ivec3(cell);
	float a = mix(hash(c), hash(c + ivec3(1, 0, 0)), f.x);
	float b = mix(hash(c + ivec3(0, 1, 0)), hash(c + ivec3(1, 1, 0)), f.x);
	float d = mix(hash(c + ivec3(0, 0, 1)), hash(c + ivec3(1, 0, 1)), f.x);
	float e = mix(hash(c + ivec3(0, 1, 1)), hash(c + ivec3(1, 1, 1)), f.x);
	return mix(mix(a, b, f.y), mix(d, e, f.y), f.z) * 2.0 - 1.0;
}

// Bruit fractal dont les octaves plus fines que le pixel s'éteignent.
float fbm(vec3 p, float scale, int octaves, float pixel) {
	float total = 0.0;
	float amp = 0.55;
	for (int i = 0; i < octaves; i++) {
		float keep = 1.0 - smoothstep(0.25, 0.7, pixel * scale);
		if (keep <= 0.0) {
			break;
		}
		total += amp * keep * noise(p * scale + float(i) * 7.7);
		scale *= 2.07;
		amp *= 0.56;
	}
	return total;
}

vec2 to_uv(vec3 p) {
	return vec2(atan(-p.z, p.x) / TAU + 0.5, 0.5 - asin(clamp(p.y, -1.0, 1.0)) / PI);
}

// Épaisseur d'air vers le soleil (approximation de la fonction de Chapman).
float air_to(float radius, float mu) {
	float x = 1.0 / SCALE_H;
	float h = max(radius - 1.0, 0.0) / SCALE_H;
	float c = sqrt(x + h);
	if (mu >= 0.0) {
		return SCALE_H * c / (c * mu + 1.0) * exp(-h);
	}
	float low = sqrt(max(1.0 - mu * mu, 0.0)) * (x + h);
	return SCALE_H * max(2.0 * sqrt(low) * exp(min(x - low, 12.0)) - c / (1.0 - c * mu) * exp(-h), 0.0);
}

vec3 sunlight(float radius, float mu) {
	return exp(-min(air_to(radius, mu) * 1.0, 40.0) * (RAYLEIGH + OZONE + MIE));
}

vec3 stars(vec3 rd, float pixel) {
	vec3 col = vec3(0.0);
	for (int layer = 0; layer < 2; layer++) {
		float scale = layer == 0 ? 60.0 : 135.0;
		vec3 q = rd * scale;
		ivec3 c = ivec3(floor(q));
		float pick = hash(c + layer * 91);
		if (pick > 0.93) {
			vec3 spot = vec3(hash(c + 11), hash(c + 23), hash(c + 37)) * 0.7 + 0.15;
			vec3 dir = normalize((vec3(c) + spot));
			float away = length(rd - dir) / max(pixel, 0.0004);
			float power = pow(hash(c + 53), 12.0) * 3.0 + 0.03;
			vec3 tint = mix(vec3(1.0, 0.78, 0.55), vec3(0.62, 0.78, 1.0), hash(c + 71));
			col += tint * power * exp(-away * away * 2.2);
		}
	}
	vec3 axis = normalize(vec3(0.45, 0.80, 0.38));
	float band = exp(-pow(dot(rd, axis) / 0.20, 2.0));
	float dust = fbm(rd, 3.0, 5, pixel);
	col += vec3(0.012, 0.011, 0.014) * band * smoothstep(-0.5, 0.7, dust);
	return col;
}

float relief(vec3 p, vec2 uv, vec2 gx, vec2 gy, float pixel) {
	float h = textureGrad(height_map, uv, gx, gy).r;
	float rough = h > 0.0 ? 4.0 + min(h * 0.16, 260.0) : 5.0;
	return h + rough * fbm(p, 210.0, 4, pixel);
}

float crater_field(vec3 p, out float ring, out float halo) {
	float lake = 0.0;
	ring = 0.0;
	halo = 0.0;
	for (int i = 0; i < 7; i++) {
		float far = length(p - craters[i].xyz) / craters[i].w;
		if (far > 5.0) {
			continue;
		}
		if (i > 0) {
			far += 0.32 * noise(p * 1.6 / craters[i].w) + 0.12 * noise(p * 4.0 / craters[i].w);
		}
		float soft = max(fwidth(far), 0.03);
		lake = max(lake, 1.0 - smoothstep(1.0 - soft, 1.0 + soft, far));
		float strong = i == 0 ? 1.0 : 0.45;
		ring = max(ring, strong * exp(-pow((far - 1.22) / 0.16, 2.0)));
		halo = max(halo, strong * exp(-pow(far / 2.6, 2.0)));
	}
	return lake;
}

float glint(vec3 n, vec3 v, vec3 l, float rough) {
	vec3 h = normalize(v + l);
	float a = rough * rough;
	float nh = max(dot(n, h), 0.0);
	float d = nh * nh * (a * a - 1.0) + 1.0;
	float fresnel = 0.02 + 0.98 * pow(1.0 - max(dot(v, h), 0.0), 5.0);
	return a * a / (PI * d * d) * fresnel * 0.25 / max(max(dot(n, v), 0.08), 0.08);
}

vec3 aurora(vec3 p) {
	vec3 pole = vec3(0.048, 0.987, 0.154);
	float side = sign(p.y);
	float away = acos(clamp(dot(p * side, pole), -1.0, 1.0));
	float wave = 0.045 * noise(p * 5.0 + clock * 0.02) + 0.016 * noise(p * 19.0 - clock * 0.05);
	float arc = away - 0.37 - wave;
	float curtain = exp(-pow(arc / 0.011, 2.0)) + 0.45 * exp(-pow((arc + 0.045) / 0.008, 2.0));
	float veil = exp(-pow(arc / 0.05, 2.0)) * 0.16;
	float rays = 0.5 + 0.5 * noise(p * 95.0 + vec3(clock * 0.15));
	float gaps = smoothstep(-0.35, 0.5, noise(p * 3.3 + 4.0 + clock * 0.01));
	vec3 light = vec3(0.10, 0.95, 0.42) * curtain * (0.35 + rays) + vec3(0.32, 0.30, 0.60) * veil;
	return light * gaps * 0.26;
}

vec3 surface(vec3 world, vec3 rd, float pixel, vec2 gx, vec2 gy, vec2 uv) {
	vec3 p = to_planet * world;
	vec3 sun = to_planet * sun_dir;
	vec3 view = -(to_planet * rd);
	float lat = degrees(asin(clamp(p.y, -1.0, 1.0)));
	float lon = (uv.x - 0.5) * 360.0;
	vec4 mask = textureLod(mask_map, uv, 0.0);
	vec4 paint = textureGrad(color_map, uv, gx, gy);
	float mid = fbm(p, 34.0, 5, pixel);
	float broad = fbm(p, 7.0, 3, pixel);

	// Altitude, relief et normale.
	float reach = max(pixel, 0.0012);
	vec3 east = normalize(vec3(p.z, 0.0, -p.x) + vec3(1e-6, 0.0, 0.0));
	vec3 north = cross(p, east);
	north *= sign(north.y + 1e-6);
	float h = relief(p, uv, gx, gy, pixel);
	vec3 pe = normalize(p + east * reach);
	vec3 pn = normalize(p + north * reach);
	float he = relief(pe, to_uv(pe), gx, gy, pixel);
	float hn = relief(pn, to_uv(pn), gx, gy, pixel);
	float change = (mask.r - 0.5) * 64.0 - mask.b * 1250.0 * (0.75 + 0.6 * broad + 0.4 * mid);
	float ground = h + change;

	// Niveau de l'eau : la mer, la Mer Rétrécie, ou rien dans une cuvette sans passage.
	// `dry` ne compte que sous le niveau de la mer : sinon le contour du masque se verrait au sol.
	bool dry = mask.a > 0.5 && ground < sea_level;
	bool caspian = lon > 46.0 && lon < 55.5 && lat > 36.0 && lat < 48.0;
	float level = dry ? (caspian ? inland_level : -20000.0) : sea_level;
	float depth = level - ground;
	float edge = clamp(fwidth(ground), 0.4, 40.0);
	float sea = smoothstep(-edge, edge, depth);
	if (mask.a > 0.5 && !caspian) {
		sea = 0.0;
	}
	float ring;
	float halo;
	float pit = crater_field(p, ring, halo) * (1.0 - sea);
	float lake = smoothstep(0.35, 0.65, (1.0 - paint.a) * 2.0) * (1.0 - sea);
	float water = max(max(sea, lake), pit);

	// Terre : couleur réelle, champs effacés, forêt revenue, tropiques morcelés.
	vec3 land = paint.rgb;
	float bright = dot(land, vec3(0.3, 0.6, 0.1));
	float white = smoothstep(0.42, 0.70, min(land.r, land.b));
	float green = smoothstep(-0.01, 0.05, land.g - land.r) + smoothstep(0.16, 0.05, bright) * 0.6;
	green = clamp(green, 0.0, 1.0) * (1.0 - white);
	float tamed = smoothstep(24.0, 34.0, abs(lat)) * (1.0 - smoothstep(56.0, 64.0, abs(lat)));
	vec3 forest = mix(vec3(0.020, 0.046, 0.013), vec3(0.052, 0.082, 0.024), 0.5 + 0.7 * mid);
	float regrown = tamed * smoothstep(0.30, 0.12, bright) * smoothstep(-0.6, 0.4, broad + 0.5 * mid);
	land = mix(land * 1.25, forest, 0.62 * regrown * (1.0 - white));
	float tropic = 1.0 - smoothstep(9.0, 17.0, abs(lat + 1.0));
	float broken = tropic * green * smoothstep(-0.02, 0.28, broad + 0.55 * mid + lat * 0.012);
	land = mix(land, vec3(0.115, 0.105, 0.040), 0.55 * broken);
	land *= 1.0 + 0.40 * mid + 0.22 * fbm(p, 420.0, 3, pixel);
	float shore = (1.0 - sea) * exp(-max(-depth, 0.0) / 5.0) * (1.0 - white);
	land = mix(land, vec3(0.105, 0.098, 0.060), 0.55 * shore);
	if (caspian) {
		// Fond mis à sec : sel et vase claire.
		float bare = smoothstep(-24.0, -30.0, ground);
		land = mix(land, vec3(0.42, 0.39, 0.33) * (1.0 + 0.4 * mid), 0.75 * bare);
	}
	land = mix(land, vec3(0.150, 0.125, 0.092), halo * 0.6);
	land = mix(land, vec3(0.30, 0.27, 0.22), ring * 0.85);

	// Glace : calottes revenues autour de l'Atlantique nord, neige des hauteurs voisines.
	float cap = mask.g + max(ground, 0.0) / 5200.0 + 0.16 * broad + 0.20 * mid;
	float ice = smoothstep(0.50, 0.62, cap) * smoothstep(0.12, 0.3, mask.g);
	ice *= smoothstep(120.0, -10.0, depth);
	ice = max(ice, mask.b * (1.0 - sea));
	white = max(white, ice);
	land = mix(land, vec3(0.74, 0.79, 0.85) * (1.0 + 0.10 * mid), white);
	water *= 1.0 - ice;

	// Eau : bleu profond au large, turquoise ou vaseuse sur les plaines noyées.
	float shallow = max(depth, 0.0);
	vec3 silt = mix(vec3(0.055, 0.105, 0.085), vec3(0.030, 0.150, 0.160), smoothstep(38.0, 24.0, abs(lat)));
	vec3 deep = mix(vec3(0.0035, 0.016, 0.046), vec3(0.005, 0.024, 0.040), 0.5 + broad);
	vec3 wet = mix(deep, silt, 0.80 * exp(-shallow / 26.0) + 0.14 * exp(-shallow / 160.0));
	wet = mix(wet, vec3(0.006, 0.020, 0.030), max(lake, pit));
	float tide = abs(lat) + (lat > 0.0 ? 14.0 * exp(-pow((lon + 4.0) / 34.0, 2.0)) : 9.0);
	float pack = smoothstep(75.5, 78.5, tide + 4.5 * broad + 4.0 * mid) * sea;
	float leads = smoothstep(0.02, 0.10, abs(fbm(p + 0.004 * mid, 58.0, 4, pixel)));
	pack *= mix(0.35, 1.0, leads);
	wet = mix(wet, vec3(0.62, 0.69, 0.76), pack);

	float slope = mix(0.0000018, 0.0000009, white) * (1.0 - water) / reach;
	vec3 normal = normalize(p - (east * (he - h) + north * (hn - h)) * slope);

	// Nuages : une couche qui dérive, son ombre portée et son propre relief.
	float turn = clock * 0.0011;
	vec3 warp = vec3(noise(p * 24.0 + clock * 0.012), 0.0, noise(p * 24.0 - clock * 0.012 + 9.0)) * 0.0035;
	vec3 up = normalize(p + warp);
	vec2 drift = vec2(turn, 0.0);
	float dense = textureGrad(cloud_map, to_uv(up) + drift, gx, gy).r;
	vec3 flat_sun = sun - p * dot(sun, p);
	float shade = textureGrad(cloud_map, to_uv(normalize(up + flat_sun * 0.0075)) + drift, gx, gy).r;
	float puff = fbm(p, 150.0, 5, pixel);
	dense = clamp(dense * (1.0 + 0.30 * puff) - 0.03 * (1.0 - puff), 0.0, 1.0) * cloud_amount;
	// Le ciel reste ouvert au-dessus du lac parfaitement rond.
	float clearing = smoothstep(0.045, 0.110, length(p - craters[0].xyz) + 0.02 * mid);
	dense *= clearing;
	shade *= clearing;
	float cover = smoothstep(0.03, 0.80, dense);
	cover = cover * (0.55 + 0.45 * cover);

	// Lumière.
	float up_sun = dot(p, sun);
	vec3 beam = sunlight(1.0, up_sun) * SUN;
	float lit = max(dot(normal, sun), 0.0) * smoothstep(-0.02, 0.06, up_sun);
	float shadow = 1.0 - 0.72 * smoothstep(0.05, 0.75, shade) * cloud_amount;
	vec3 sky = vec3(0.10, 0.17, 0.30) * SUN * 0.10 * smoothstep(-0.10, 0.35, up_sun);
	vec3 col = mix(land, wet, water) / PI * (beam * lit * shadow + sky);
	float ripple = 0.27 + 0.05 * broad + 0.03 * mid;
	float shine = glint(p, view, sun, sqrt(ripple)) * water * (1.0 - pack) * max(up_sun, 0.0);
	col += beam * shine * shadow * 1.5;
	float bulge = clamp(1.0 - 1.5 * (shade - dense), 0.45, 1.25) * (0.92 + 0.12 * puff);
	vec3 cloud = vec3(0.88) / PI * (beam * max(up_sun, 0.0) * bulge + sky * 1.6);

	// Nuit : aucune ville. Un peu de lune, et le vivant qui luit près des côtes.
	float night = smoothstep(0.02, -0.16, up_sun);
	vec3 moon = vec3(0.35, 0.50, 0.80) * (0.35 + 0.65 * max(dot(p, view), 0.0)) * night;
	col += mix(land * 0.16 + 0.0035, wet * 0.30 + 0.0012, water) * moon;
	cloud += moon * 0.060;
	if (night > 0.0) {
		float coast = exp(-shallow / 90.0) * sea * (1.0 - pack);
		float threads = 1.0 - abs(fbm(p + 0.012 * vec3(mid, broad, -mid), 46.0, 5, pixel)) * 3.2;
		float bloom = smoothstep(-0.6, 1.0, threads) * smoothstep(-0.6, 1.0, threads) * smoothstep(-0.12, 0.40, broad + 0.25 * mid);
		col += vec3(0.020, 0.290, 0.560) * coast * bloom * night * 0.75;
	}
	col = mix(col, cloud, cover);
	// Au fond du lac trop rond, une lueur qui bat. Rien d'autre ne la signale.
	float deep_far = length(p - craters[0].xyz) / craters[0].w;
	if (night > 0.0 && deep_far < 2.0) {
		float beat = 0.30 + 0.70 * pow(0.5 + 0.5 * sin(clock * 0.45), 3.0);
		float spot = exp(-deep_far * deep_far * 2.6) + 0.12 * exp(-deep_far * deep_far * 0.7);
		col += vec3(0.020, 0.230, 0.140) * spot * night * beat * (0.75 + 0.5 * noise(p * 900.0 + clock * 0.05));
	}
	if (abs(lat) > 45.0) {
		col += aurora(p) * night;
	}
	return col;
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	vec4 far = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 1.0, 1.0);
	vec3 rd = normalize((INV_VIEW_MATRIX * vec4(far.xyz / far.w, 0.0)).xyz);
	vec3 ro = INV_VIEW_MATRIX[3].xyz;
	float spread = length(fwidth(rd)) * 0.7;

	float along = -dot(ro, rd);
	vec3 closest = ro + rd * along;
	float miss = length(closest);
	float hit = along - sqrt(max(1.0 - miss * miss, 0.0));
	bool ground = miss < 1.0;

	// Calculé hors du test pour garder des dérivées propres au bord.
	vec3 world = normalize(ro + rd * hit);
	vec3 p = to_planet * world;
	vec2 uv = to_uv(p);
	vec2 gx = dFdx(uv);
	vec2 gy = dFdy(uv);
	gx.x -= round(gx.x);
	gy.x -= round(gy.x);

	vec3 col;
	if (ground) {
		float tilt = max(-dot(world, rd), 0.12);
		col = surface(world, rd, hit * spread / sqrt(tilt), gx, gy, uv);
	} else {
		col = stars(rd, spread);
	}

	if (miss < TOP) {
		float half_air = sqrt(TOP * TOP - miss * miss);
		float from = max(along - half_air, 0.0);
		float to = ground ? hit : along + half_air;
		float mu = dot(rd, sun_dir);
		float rayleigh_phase = 0.0597 * (1.0 + mu * mu);
		float g = 0.76;
		float mie_phase = 0.0796 * (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * mu, 1.5);
		vec3 gathered = vec3(0.0);
		vec3 airglow = vec3(0.0);
		float crossed = 0.0;
		float before = from;
		for (int i = 0; i < STEPS; i++) {
			float s = (float(i) + 1.0) / float(STEPS);
			float next = mix(from, to, ground ? 1.0 - (1.0 - s) * (1.0 - s) : s);
			vec3 at = ro + rd * mix(before, next, 0.5);
			float radius = length(at);
			float high = radius - 1.0;
			float amount = exp(-max(high, 0.0) / SCALE_H) * (next - before);
			vec3 out_way = exp(-(crossed + amount * 0.5) * (RAYLEIGH + OZONE + MIE));
			vec3 in_way = sunlight(radius, dot(at, sun_dir) / radius);
			gathered += out_way * in_way * amount * (RAYLEIGH * rayleigh_phase + MIE * mie_phase);
			airglow += vec3(0.10, 0.34, 0.16) * exp(-pow((high - 0.0165) / 0.0028, 2.0)) * (next - before);
			crossed += amount;
			before = next;
		}
		col = col * exp(-crossed * (RAYLEIGH + OZONE + MIE)) + gathered * SUN * 0.80 + airglow * 0.055;
	}
	ALBEDO = max(col, vec3(0.0));
}
