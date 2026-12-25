// L'air, le soleil, les étoiles, les nuages et la réponse de la pellicule, communs au sol et au ciel.
// Repris de `globe/planet.gdshader` (étoiles, reflet, épaisseur d'air), refait pour une planète
// qui se déroule : l'épaisseur optique à la verticale ne change jamais, seule la hauteur
// d'échelle `air_scale` change avec l'altitude de l'œil. Vu d'en haut, le sol garde donc sa teinte.

uniform vec3 sun_dir = vec3(-0.3, 0.8, -0.3);
uniform float air_scale = 160.0; // hauteur d'échelle (m)
uniform float cloud_amount : hint_range(0.0, 1.0) = 0.0;
uniform float film_gain = 1.75; // exposition
uniform float star_gain = 1.0;
uniform float cloud_high = 820.0; // altitude des nuages (m) : juste au-dessus du plus haut sommet montré
uniform bool cloud_masses = false; // écran d'ouverture : grandes masses enroulées, au lieu de bancs effilochés
uniform float moon = 0.0; // nuit de l'écran d'ouverture : lune, vivant des côtes, lueur du limbe ; 0, nuit vraie
uniform vec2 noise_from[7]; // point visé dans chaque échelle de bruit
uniform sampler2D noise_map : filter_linear_mipmap_anisotropic, repeat_enable; // quatre bruits, moyenne 0,5

const vec3 RAYLEIGH = vec3(0.019, 0.046, 0.108);
const vec3 MIE = vec3(0.020);
const vec3 SUN = vec3(3.30, 3.18, 3.00);
const vec3 SKY = vec3(0.19, 0.25, 0.34);
const vec3 MOONLIGHT = vec3(0.35, 0.50, 0.80);
const int AIR_STEPS = 12;
// Tours de chaque échelle de bruit autour du monde : 21 km, 5,9 km, 1,4 km, 305 m, 68 m, 15 m, 3,4 m.
const float TURNS[7] = {3.0, 11.0, 47.0, 211.0, 953.0, 4219.0, 18701.0};

// Chaque échelle est tournée : les répétitions ne s'alignent ni entre elles ni sur la carte.
const vec2 LEAN[7] = {vec2(1.0, 0.0), vec2(1.0, 0.0), vec2(0.921, 0.390), vec2(0.697, -0.717), vec2(0.454, 0.891),
	vec2(0.878, -0.479), vec2(0.326, 0.945)};

vec2 noise_uv(vec2 d, int scale) {
	vec2 k = LEAN[scale];
	return noise_from[scale] + vec2(d.x * k.x - d.y * k.y, d.x * k.y + d.y * k.x) * (TURNS[scale] / 64512.0);
}

float hash(ivec3 c) {
	uvec3 q = uvec3(c + 32768) * uvec3(1597334673u, 3812015801u, 2798796415u);
	uint n = (q.x ^ q.y ^ q.z) * 1597334673u;
	n ^= n >> 15u;
	return float(n * 2246822519u >> 8u) / 16777215.0;
}

// Près d'un pôle, la carte plane s'étire sans fin : le bruit s'y lit sur la sphère, vue de dessus.
// x, y : place autour du pôle (m) ; z : part de cette lecture, 0 sous 74 degrés, 1 après 79.
vec3 around_pole(vec2 d) {
	float south = (target_at.y + d.y) / WORLD.y;
	float away = min(south, 1.0 - south) * PI;
	float share = smoothstep(0.2793, 0.1920, away);
	if (share <= 0.0) {
		return vec3(0.0);
	}
	float turn = (target_at.x + d.x) / WORLD.x * TAU;
	vec2 p = away * WORLD.x / TAU * vec2(cos(turn), sin(turn));
	return vec3(p + (south > 0.5 ? 9000.0 : 0.0), share);
}

vec4 noise_at(vec2 d, int scale) {
	vec4 n = texture(noise_map, noise_uv(d, scale));
	vec3 cap = around_pole(d);
	return cap.z > 0.0 ? mix(n, texture(noise_map, cap.xy * (TURNS[scale] / 64512.0)), cap.z) : n;
}

vec4 noise_lod(vec2 d, int scale, float size) {
	float turn = TURNS[scale] / 64512.0;
	float lod = log2(max(size * turn * 512.0, 1.0));
	vec4 n = textureLod(noise_map, noise_uv(d, scale), lod);
	vec3 cap = around_pole(d);
	return cap.z > 0.0 ? mix(n, textureLod(noise_map, cap.xy * turn, lod), cap.z) : n;
}

// Épaisseur d'air vers le soleil, en atmosphères verticales (fonction de Chapman approchée).
float air_toward(float high, float mu) {
	float x = min(1.0 / max(curve * air_scale, 1e-9), 1e5);
	float h = max(high, 0.0) / air_scale;
	float c = sqrt(x + h);
	if (mu >= 0.0) {
		return c / (c * mu + 1.0) * exp(-h);
	}
	float low = sqrt(max(1.0 - mu * mu, 0.0)) * (x + h);
	return max(2.0 * sqrt(low) * exp(min(x - low, 12.0)) - c / (1.0 - c * mu) * exp(-h), 0.0);
}

vec3 sun_through(float high, float mu) {
	return exp(-min(air_toward(high, mu), 200.0) * (RAYLEIGH + MIE));
}

vec3 sky_light(float mu) {
	return SKY * smoothstep(-0.12, 0.45, mu) + vec3(0.0010, 0.0015, 0.0028);
}

// Part de nuit sous un soleil à la hauteur `mu`.
float nightfall(float mu) {
	return smoothstep(0.02, -0.16, mu);
}

// Entrée et sortie d'une coquille à l'altitude `high`. x > y : manquée.
vec2 shell(vec3 ro, vec3 rd, float high) {
	float b = rd.y + curve * dot(ro, rd);
	float c = 2.0 * ro.y + curve * dot(ro, ro) - (2.0 * high + curve * high * high);
	float disc = b * b - curve * c;
	if (disc < 0.0 || (c > 0.0 && b >= 0.0)) {
		return vec2(1.0, -1.0);
	}
	float root = sqrt(disc);
	if (c > 0.0) {
		return vec2(c / (root - b), min((root - b) / max(curve, 1e-9), 4e5));
	}
	return vec2(0.0, min(-c / max(b + root, 1e-7), 4e5));
}

// L'air entre l'œil et `far` : éteint `col`, ajoute la lumière diffusée. Rend la lumière ajoutée.
vec3 through_air(vec3 ro, vec3 rd, float far, bool grounded, inout vec3 col) {
	vec2 span = shell(ro, rd, air_scale * 8.0);
	if (span.x > span.y || span.x > far) {
		return vec3(0.0);
	}
	float to = min(span.y, far);
	float mu = dot(rd, sun_dir);
	float broad = 0.0597 * (1.0 + mu * mu);
	const float g = 0.72;
	float narrow = 0.0796 * (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * mu, 1.5);
	vec3 gathered = vec3(0.0);
	float crossed = 0.0;
	float before = span.x;
	for (int i = 0; i < AIR_STEPS; i++) {
		float s = (float(i) + 1.0) / float(AIR_STEPS);
		// Les pas se serrent là où l'air est épais : au sol vu d'en haut, à l'œil vu d'en bas.
		s = span.x > 0.0 ? (grounded ? 1.0 - (1.0 - s) * (1.0 - s) : s) : s * s;
		float next = mix(span.x, to, s);
		vec3 at = ro + rd * mix(before, next, 0.5);
		float high = altitude_of(at);
		float amount = exp(-max(high, 0.0) / air_scale) * (next - before) / air_scale;
		vec3 out_way = exp(-(crossed + amount * 0.5) * (RAYLEIGH + MIE));
		vec3 up = normalize(at * curve + vec3(0.0, 1.0, 0.0));
		float up_sun = dot(up, sun_dir);
		vec3 in_way = sun_through(high, up_sun);
		gathered += out_way * amount * (in_way * SUN * (RAYLEIGH * broad + MIE * narrow)
				+ sky_light(up_sun) * (RAYLEIGH + MIE) * 0.30);
		if (moon > 0.0) {
			// Lueur propre de la haute atmosphère : une fine lisière, là où le soleil ne donne plus.
			float layer = (high / air_scale - 5.0) / 1.3;
			gathered += vec3(0.08, 0.26, 0.24) * exp(-layer * layer) * (next - before) / air_scale
					* 0.0005 * moon * nightfall(up_sun);
		}
		crossed += amount;
		before = next;
	}
	col = col * exp(-crossed * (RAYLEIGH + MIE)) + gathered;
	return gathered;
}

vec3 stars(vec3 rd, float pixel) {
	vec3 col = vec3(0.0);
	for (int layer = 0; layer < 2; layer++) {
		float scale = layer == 0 ? 60.0 : 135.0;
		ivec3 c = ivec3(floor(rd * scale));
		if (hash(c + layer * 91) > 0.965) {
			vec3 spot = vec3(hash(c + 11), hash(c + 23), hash(c + 37)) * 0.7 + 0.15;
			vec3 dir = normalize(vec3(c) + spot);
			float away = length(rd - dir) / max(pixel, 0.0004);
			float power = pow(hash(c + 53), 12.0) * 1.6 + 0.02;
			col += mix(vec3(1.0, 0.78, 0.55), vec3(0.62, 0.78, 1.0), hash(c + 71)) * power * star_gain * exp(-away * away * 2.2);
		}
	}
	return col;
}

float glint(vec3 n, vec3 v, vec3 l, float rough) {
	vec3 h = normalize(v + l);
	float a = rough * rough;
	float nh = max(dot(n, h), 0.0);
	float d = nh * nh * (a * a - 1.0) + 1.0;
	float fresnel = 0.02 + 0.98 * pow(1.0 - max(dot(v, h), 0.0), 5.0);
	return a * a / (PI * d * d) * fresnel * 0.25 / max(max(dot(n, v), 0.08), 0.08);
}

// Part de ciel couvert au-dessus d'un point de la carte.
float cloud_cover(vec2 d, float size) {
	if (cloud_amount <= 0.0) {
		return 0.0;
	}
	if (cloud_masses) {
		// Le vent lit un bruit flou : net, il hacherait les masses en filaments.
		vec2 wind = (noise_lod(d, 0, max(size, 1000.0)).ba - 0.5) * vec2(3600.0, 1800.0);
		vec2 curl = (noise_lod(d, 1, max(size, 260.0)).ba - 0.5) * vec2(520.0, 320.0);
		vec2 rolled = d + wind + curl;
		float mass = noise_lod(rolled, 0, max(size, 120.0)).r;
		float bank = noise_lod(rolled, 1, max(size, 40.0)).g;
		vec2 torn = d + 0.45 * (wind + curl); // les franges s'étirent moins que les masses
		float tuft = 0.6 * noise_lod(torn, 2, size).r + 0.4 * noise_lod(torn, 3, size).g;
		float all = 0.44 * mass + 0.32 * bank + 0.24 * tuft;
		float from = 0.86 - 0.50 * cloud_amount;
		return smoothstep(from - 0.04, from + 0.30, all);
	}
	// Étirés par le vent, d'est en ouest ; grandes masses, puis bourgeons, puis franges.
	vec4 wide = noise_lod(d, 0, size);
	vec2 blown = d + (noise_lod(d, 1, size).ba - 0.5) * vec2(1500.0, 700.0);
	float mid = noise_lod(blown, 1, size).g;
	float fine = noise_lod(blown, 2, size).r;
	float fringe = noise_lod(blown, 3, size).g;
	float body = 0.42 * wide.r + 0.37 * mid + 0.15 * fine + 0.06 * fringe;
	float edge = 0.88 - 0.44 * cloud_amount;
	return smoothstep(edge - 0.15, edge + 0.36, body);
}

// Point de la carte sous un point de l'espace, en mètres depuis le point visé.
vec2 map_under(vec3 p) {
	if (curve < 1e-7) {
		return p.xz;
	}
	vec3 up = normalize(p * curve + vec3(0.0, 1.0, 0.0));
	float s0 = sin(base_lat);
	float c0 = cos(base_lat);
	float f = asin(clamp(-up.z * c0 + up.y * s0, -1.0, 1.0));
	return vec2(atan(up.x, up.y * c0 + up.z * s0), base_lat - f) / curve;
}

// Les nuages devant ce que l'on voit, posés après l'air : ils sont au-dessus de sa partie épaisse.
void clouds_over(vec3 ro, vec3 rd, float far, inout vec3 col) {
	if (cloud_amount <= 0.0) {
		return;
	}
	vec2 span = shell(ro, rd, cloud_high);
	if (span.x > span.y || span.x <= 0.0 || span.x > far) {
		return;
	}
	vec3 at = ro + rd * span.x;
	vec3 up = normalize(at * curve + vec3(0.0, 1.0, 0.0));
	vec2 d = map_under(at);
	float size = span.x * pixel_angle / sqrt(max(-dot(rd, up), 0.1));
	// Au limbe, une couche sans épaisseur se verrait de profil.
	float cover = cloud_cover(d, size) * smoothstep(0.02, 0.30, -dot(rd, up));
	if (cover <= 0.0) {
		return;
	}
	Frame f = frame_at(d);
	vec2 toward = vec2(dot(sun_dir, f.east) / f.squeeze, -dot(sun_dir, f.north));
	float shade = cloud_cover(d + toward * 260.0, size) + 0.5 * cloud_cover(d + toward * 90.0, size);
	float up_sun = dot(up, sun_dir);
	vec3 lit = sun_through(cloud_high, up_sun) * SUN * smoothstep(-0.05, 0.35, up_sun) * exp(-0.55 * shade);
	vec3 white = 0.80 / PI * (lit * 1.05 + sky_light(up_sun) * 2.4);
	white += MOONLIGHT * 0.060 * moon * nightfall(up_sun);
	col = mix(col, white, cover * (0.30 + 0.65 * cover));
}

// Réponse de la pellicule : tout sort d'ici déjà fini, l'environnement ne retouche rien.
vec3 developed(vec3 col) {
	col = 1.0 - exp(-max(col, vec3(0.0)) * film_gain);
	return mix(col, col * col * (3.0 - 2.0 * col), 0.55);
}
