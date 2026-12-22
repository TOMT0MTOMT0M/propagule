// La Terre d'un seul tenant, de l'espace au ras de l'eau. Unité : le kilomètre.
// L'origine est le point visé, au niveau de la mer ; Y monte. Toutes les octaves de relief
// valent zéro à l'origine : il y a donc toujours une côte sous la caméra, à toute altitude.

uniform vec3 cam = vec3(0.0, 9000.0, 0.0);
uniform mat3 view_basis;
uniform vec3 sun_dir = vec3(0.0, 0.2, -0.98);
uniform float clock = 0.0;
uniform float tan_half = 0.5; // tangente du demi-angle vertical
uniform float exposure = 1.0;
uniform float cloud_volume = 0.0; // 0 : nappe vue de loin, 1 : nuages en épaisseur

// Terre réelle (NASA Blue Marble) : couleur des terres, distance à la côte en alpha.
uniform sampler2D earth_map : filter_linear_mipmap, repeat_enable;
uniform mat3 to_globe; // repère local vers repère terrestre
// Sols photographiés du ciel (Poly Haven).
uniform sampler2D sand_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D moss_map : filter_linear_mipmap_anisotropic, repeat_enable;
// Houle calculée par FFT (dossier `ocean`), en mètres.
uniform sampler2DArray sea_shift : filter_linear, repeat_enable;
uniform sampler2DArray sea_slope : filter_linear, repeat_enable;
uniform bool sea_ready = false;

// Le lieu choisi (landscape/place.gd).
uniform vec3 site_ground = vec3(1.0);
uniform vec3 site_leaf = vec3(1.0);
uniform vec3 site_sea = vec3(1.0);
uniform float site_woods = 0.93;
uniform float site_rocks = 1.0;
uniform float site_snow = 0.0;
uniform float site_hills = 0.0; // relief autour du point d'arrivée, en km
uniform float site_lake = 0.0; // largeur de l'eau avant la rive d'en face, en km ; 0 : la mer
uniform float site_marsh = 0.0;
uniform float site_shallow = 0.0;
uniform float site_clouds = 0.0;
uniform float site_ruins = 1.0;
uniform float site_round = 0.0; // rayon d'un lac parfaitement rond, en km

const vec3 TILES = vec3(97.0, 31.0, 9.7);
const float R = 6371.0;
const vec3 BETA_R = vec3(0.0058, 0.0135, 0.0331);
const float BETA_M = 0.0045;
const float AIR_TOP = 90.0;
const float CLOUD_LOW = 1.5;
const float CLOUD_TOP = 4.6;
// Sous cette altitude (au coeur des nuages), le relief prend sa vraie hauteur.
const float RELIEF_BELOW = 3.6;

uint mix_bits(uint h) {
	h = (h ^ (h >> 15u)) * 0x2c1b3c6du;
	h = (h ^ (h >> 12u)) * 0x297a2d39u;
	return h ^ (h >> 15u);
}

uint cell_hash(ivec3 i) {
	return mix_bits(uint(i.x) * 0x8da6b343u + uint(i.y) * 0xd8163841u + uint(i.z) * 0xcb1ab31fu);
}

float slope3(ivec3 i, vec3 f) {
	uint h = cell_hash(i);
	return dot(vec3(uvec3(h, h >> 10u, h >> 20u) & uvec3(1023u)) / 511.5 - 1.0, f);
}

float noise3(vec3 p) {
	vec3 fl = floor(p);
	ivec3 i = ivec3(fl);
	vec3 f = p - fl;
	vec3 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	ivec2 e = ivec2(0, 1);
	float a = mix(slope3(i, f), slope3(i + e.yxx, f - vec3(1.0, 0.0, 0.0)), u.x);
	float b = mix(slope3(i + e.xyx, f - vec3(0.0, 1.0, 0.0)), slope3(i + e.yyx, f - vec3(1.0, 1.0, 0.0)), u.x);
	float c = mix(slope3(i + e.xxy, f - vec3(0.0, 0.0, 1.0)), slope3(i + e.yxy, f - vec3(1.0, 0.0, 1.0)), u.x);
	float d = mix(slope3(i + e.xyy, f - vec3(0.0, 1.0, 1.0)), slope3(i + e.yyy, f - vec3(1.0)), u.x);
	return mix(mix(a, b, u.y), mix(c, d, u.y), u.z);
}

// Tranche y = 0 de noise3 : même relief, moitié moins cher.
float noise2(vec2 p) {
	vec2 fl = floor(p);
	ivec3 i = ivec3(int(fl.x), 0, int(fl.y));
	vec2 f = p - fl;
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	ivec2 e = ivec2(0, 1);
	float a = mix(slope3(i, vec3(f.x, 0.0, f.y)), slope3(i + e.yxx, vec3(f.x - 1.0, 0.0, f.y)), u.x);
	float b = mix(slope3(i + e.xxy, vec3(f.x, 0.0, f.y - 1.0)), slope3(i + e.yxy, vec3(f.x - 1.0, 0.0, f.y - 1.0)), u.x);
	return mix(a, b, u.y);
}

float hash_px(vec2 p) {
	return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

// Terre à droite, mer à gauche autour du point d'arrivée.
float shore_tilt(vec2 p) {
	// Chaque lieu découpe sa côte à sa façon, sauf au point d'arrivée lui-même.
	float cut = smoothstep(0.08, 0.7, length(p));
	vec2 seed = vec2(site_woods * 37.0 + site_snow * 53.0, site_rocks * 29.0 + site_hills * 71.0 + site_marsh * 11.0);
	float h = 0.07 * (p.x + cut * (0.55 * noise2(p / 1.25 + seed) + 0.22 * noise2(p / 0.43 + seed.yx)));
	if (site_lake > 0.0) {
		// Une rive en face : le sol remonte au-delà de la largeur du lac.
		float over = -p.x - site_lake - 0.12 * noise2(p / 0.7) - 0.05 * noise2(p / 0.23);
		h = mix(h, abs(h) * 0.4 + 0.004, smoothstep(0.0, 0.12, over));
	}
	if (site_round > 0.0) {
		// Trop rond pour être né tout seul.
		h = 0.07 * (length(p + vec2(site_round, 0.0)) - site_round);
	}
	if (site_marsh > 0.0) {
		h -= site_marsh * 0.04 * smoothstep(-0.25, 0.15, noise2(p / 0.19 + 8.0) + 0.5 * noise2(p / 0.07)) * smoothstep(0.03, 0.15, length(p));
	}
	if (site_hills > 0.0) {
		// Des massifs isolés, ravinés par des octaves fines : pas des bourrelets réguliers.
		vec2 bent = p + 0.5 * vec2(noise2(p / 1.3), noise2(p / 1.3 + 17.0));
		float mass = noise2(bent / 3.1 + 31.0) + 0.45 * noise2(bent / 1.1) + 0.22 * noise2(bent / 0.43) + 0.11 * noise2(bent / 0.17);
		h += site_hills * 0.9 * pow(max(mass + 0.05, 0.0), 1.5) * smoothstep(0.45, 2.6, length(p));
	}
	return h * exp(-dot(p, p) / 500.0);
}

float octave_height(float wave) {
	return min(0.15 * pow(wave, 0.4), 0.05 * wave);
}

vec4 earth_at(vec3 p, float foot) {
	vec3 g = normalize(to_globe * (p + vec3(0.0, R, 0.0)));
	vec2 uv = vec2(atan(g.y, g.x) / TAU + 0.5, 0.5 - asin(clamp(g.z, -1.0, 1.0)) / PI);
	return textureLod(earth_map, uv, max(log2(foot / 9.8), 0.0));
}

// Vu de haut : la vraie côte, un peu mangée par la mer et brouillée ; le détail et les
// abords du point d'arrivée sont inventés, et identiques au relief proche.
float land_far(vec3 p, float foot, float coast) {
	float away = smoothstep(25.0, 110.0, length(p));
	float h = shore_tilt(p.xz) + away * ((coast - 0.5) * 3.2 - 0.05);
	h += away * 0.55 * (noise3(p / 151.0 + 3.0) + 0.6 * noise3(p / 67.0));
	float wave = 35.0;
	for (int k = 0; k < 10; k++) {
		if (wave < foot * 1.5) {
			break;
		}
		h += octave_height(wave) * noise3(p / wave) * 1.5;
		p.xz = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p.xz;
		wave *= 0.49;
	}
	return h;
}

float land_near(vec2 p, float foot) {
	float h = shore_tilt(p) - dot(p, p) / (2.0 * R);
	float wave = 35.0;
	for (int k = 0; k < 13; k++) {
		if (wave < foot * 1.5) {
			break;
		}
		h += octave_height(wave) * noise2(p / wave) * 1.5;
		p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p;
		wave *= 0.49;
	}
	return h;
}

// --- Rochers et arbres : des dômes tirés au sort, un par case --------------------------------

// Hauteur (mètres) ; `luck` : hasard du dôme touché.
float domes(vec2 m, float size, float fill, float tall, int salt, inout float luck) {
	vec2 q = m / size;
	vec2 fl = floor(q);
	uint h = cell_hash(ivec3(int(fl.x), salt, int(fl.y)));
	vec4 roll = vec4(uvec4(h, h >> 8u, h >> 16u, h >> 24u) & uvec4(255u)) / 255.0;
	if (roll.x > fill) {
		return 0.0;
	}
	float wide = 0.30 + 0.16 * roll.y;
	vec2 at = wide + (1.0 - 2.0 * wide) * roll.zw;
	float d = length(q - fl - at) / wide;
	if (d >= 1.0) {
		return 0.0;
	}
	luck = roll.w;
	return tall * (0.55 + 0.45 * roll.y) * sqrt(1.0 - d * d);
}

// Un arbre par case : couronne déchiquetée, feuillu en boule bosselée ou résineux pointu.
float crowns(vec2 m, vec2 q_m, float size, float fill, float tall, int salt, float ragged, inout float luck) {
	vec2 q = q_m / size;
	vec2 fl = floor(q);
	uint h = cell_hash(ivec3(int(fl.x), salt, int(fl.y)));
	vec4 roll = vec4(uvec4(h, h >> 8u, h >> 16u, h >> 24u) & uvec4(255u)) / 255.0;
	if (roll.x > fill) {
		return 0.0;
	}
	float wide = 0.28 + 0.15 * roll.y;
	vec2 at = wide + (1.0 - 2.0 * wide) * roll.zw;
	bool pine = roll.w > 0.52;
	float d = length(q - fl - at) / (wide * (pine ? 0.85 : 1.0)) * (1.0 + ragged * (pine ? 0.45 : 0.32));
	if (d >= 1.0) {
		return 0.0;
	}
	luck = roll.w;
	float high = tall * (0.55 + 0.45 * roll.y);
	if (pine) {
		return high * (1.55 * pow(1.0 - d, 0.85) + 0.12);
	}
	return high * (0.35 + 0.65 * sqrt(1.0 - d * d));
}

float woodland(vec2 p, float h) {
	float wood = noise2(p / 0.31) + 0.7 * noise2(p / 0.09 + 4.0) + 0.3 * noise2(p / 0.033);
	return smoothstep(-0.22, 0.26, wood + min((h - 0.007) * 5.0, 0.12) - (1.0 - min(site_woods, 0.93)) * 0.7) * site_woods;
}

// Ce qui dépasse du sol, en km. `kind` : 0 sol, 1 rocher, 2 feuillage.
float cover_height(vec2 p, float h, float foot, out int kind, out float luck) {
	kind = 0;
	luck = 0.0;
	vec2 m = p * 1000.0;
	m += vec2(noise2(m / 19.0), noise2(m / 19.0 + 50.0)) * 9.0 + vec2(noise2(m / 6.1 + 20.0), noise2(m / 6.1 + 70.0)) * 2.2;
	vec2 turned = mat2(vec2(0.77, 0.64), vec2(-0.64, 0.77)) * m;
	float top = 0.0;
	if (h > 0.007 && foot < 0.004) {
		float fill = woodland(p, h);
		if (site_woods <= 0.0) {
			fill = -1.0;
		}
		float leaves = 1.1 * noise2(m / 1.9) + 0.6 * noise2(m / 0.7);
		float ragged = noise2(m / 1.15 + 11.0) + 0.6 * noise2(m / 0.43);
		float a = crowns(m, m, 8.3, fill, 6.4, 11, ragged, luck);
		float b = crowns(m, turned + 3.0, 6.4, fill, 5.0, 12, ragged, luck);
		float c = domes(turned.yx, 3.1, fill * 0.9 + 0.06, 1.7, 13, luck);
		top = max(max(a, b), max(c, crowns(m, turned - 9.0, 15.0, fill * 0.35, 9.5, 14, ragged, luck)));
		if (top > 0.0) {
			top += leaves * min(top, 1.9);
			kind = 2;
		}
	}
	if (h < 0.016 && h > -0.004 && foot < 0.002) {
		float stony = smoothstep(-0.12, 0.2, noise2(p / 0.17 + 9.0) + 0.3 * noise2(p / 0.05)) * site_rocks;
		float a = domes(turned, 11.0, stony * 0.75, 4.2, 21, luck);
		float b = domes(m, 4.3, stony * 0.75, 1.8, 22, luck);
		float c = domes(turned.yx, 1.5, stony * 0.8 + 0.04 * site_rocks, 0.55, 23, luck);
		float rock = max(a, max(b, c));
		if (rock > 0.0) {
			rock *= 0.80 + 0.5 * noise2(m / 1.7) + 0.35 * abs(noise2(m / 0.55));
		}
		if (rock > top) {
			top = rock;
			kind = 1;
		}
	}
	return top * 0.001;
}

float ground_height(vec2 p, float foot) {
	float h = land_near(p, foot);
	int kind;
	float luck;
	return h + cover_height(p, h, foot, kind, luck);
}

// --- Air ---------------------------------------------------------------------------------

float height_at(vec3 p) {
	float r = length(vec3(p.x, p.y + R, p.z));
	return (p.y * (2.0 * R + p.y) + dot(p.xz, p.xz)) / (R + r);
}

// Épaisseur d'air vers une direction (approximation de Chapman).
float chapman(float x, float h, float c) {
	float s = sqrt(x + h);
	if (c >= 0.0) {
		return s / (s * c + 1.0) * exp(-h);
	}
	float x0 = sqrt(max(1.0 - c * c, 0.0)) * (x + h);
	return min(2.0 * sqrt(x0) * exp(min(x - x0, 60.0)) - s / (1.0 - s * c) * exp(-h), 1e6);
}

vec3 sun_through_air(vec3 p) {
	float h = max(height_at(p), 0.0);
	float c = dot(normalize(p + vec3(0.0, R, 0.0)), sun_dir);
	float ray = chapman(R / 8.0, h / 8.0, c) * 8.0;
	float mie = chapman(R / 1.3, h / 1.3, c) * 1.3;
	return exp(-(BETA_R * ray + BETA_M * mie));
}

// Entrée et sortie d'une sphère à l'altitude `top` ; x > y si le rayon la manque.
vec2 shell(vec3 ro, vec3 rd, float top) {
	float b = (R + ro.y) * rd.y + dot(ro.xz, rd.xz);
	float c = (ro.y - top) * (2.0 * R + ro.y + top) + dot(ro.xz, ro.xz);
	float disc = b * b - c;
	if (disc < 0.0) {
		return vec2(1.0, -1.0);
	}
	disc = sqrt(disc);
	float far = b > 0.0 ? -b - disc : -b + disc;
	float other = c / far;
	return vec2(min(far, other), max(far, other));
}

// Lumière ajoutée par l'air entre la caméra et t_end ; `through` : ce qui en traverse.
vec3 air(vec3 ro, vec3 rd, float t_end, int steps, out vec3 through) {
	through = vec3(1.0);
	vec2 span = shell(ro, rd, AIR_TOP);
	span = vec2(max(span.x, 0.0), min(span.y, t_end));
	if (span.y <= span.x) {
		return vec3(0.0);
	}
	float mu = dot(rd, sun_dir);
	float phase_r = 0.0597 * (1.0 + mu * mu);
	float g = 0.76;
	float phase_m = 0.0796 * (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * mu, 1.5);
	bool within = ro.y < AIR_TOP;
	vec3 sum = vec3(0.0);
	vec2 depth = vec2(0.0);
	float before = 0.0;
	for (int i = 0; i < steps; i++) {
		float u = (float(i) + 1.0) / float(steps);
		float edge = within ? u * u : u;
		float dt = (edge - before) * (span.y - span.x);
		vec3 p = ro + rd * (span.x + mix(before, edge, 0.5) * (span.y - span.x));
		before = edge;
		float h = max(height_at(p), 0.0);
		vec2 rho = exp(-h / vec2(8.0, 1.3)) * dt;
		vec3 half_way = exp(-(BETA_R * (depth.x + rho.x * 0.5) + BETA_M * (depth.y + rho.y * 0.5)));
		depth += rho;
		vec3 lit = sun_through_air(p);
		// Le second terme remplace la lumière diffusée plusieurs fois.
		vec3 glow = BETA_R * rho.x * (phase_r * lit + 0.012 * sqrt(lit));
		glow += BETA_M * rho.y * (phase_m * lit + 0.012 * sqrt(lit));
		sum += half_way * glow;
	}
	through = exp(-(BETA_R * depth.x + BETA_M * depth.y));
	return sum * 22.0;
}

vec3 sun_disc(vec3 rd) {
	float c = dot(rd, sun_dir);
	return vec3(1.0, 0.86, 0.66) * (smoothstep(0.99993, 0.99997, c) * 60.0 + exp((c - 1.0) * 1800.0) * 1.2);
}

// --- Nuages ------------------------------------------------------------------------------

// Couverture à grande échelle : bancs, trouées et enroulements.
float cloud_cover(vec3 p, float foot) {
	vec3 q = p + vec3(310.0, 0.0, -170.0);
	q += 620.0 * vec3(noise3(q / 1900.0), 0.0, noise3(q / 1900.0 + 7.3));
	q += 90.0 * vec3(noise3(q / 330.0 + 3.1), 0.0, noise3(q / 330.0 + 9.7));
	float f = 0.0;
	float wave = 1500.0;
	float size = 0.75;
	for (int k = 0; k < 10; k++) {
		if (wave < foot * 1.5) {
			break;
		}
		f += size * noise3(q / wave);
		q.xz = mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * q.xz;
		wave *= 0.47;
		size *= 0.62;
	}
	float home = exp(-dot(p.xz, p.xz) / 900.0);
	return f + 0.01 + site_clouds * exp(-dot(p.xz, p.xz) / 250000.0) + max(0.26 + site_clouds, 0.02) * home;
}

float cloud_density(vec3 p, float h, float cover) {
	float level = (h - CLOUD_LOW) / (CLOUD_TOP - CLOUD_LOW);
	if (level <= 0.0 || level >= 1.0) {
		return 0.0;
	}
	vec3 q = p + vec3(0.02, 0.0, 0.012) * clock;
	float f = 0.55 * noise3(q / 4.3) + 0.30 * noise3(q / 1.7 + 5.0);
	f += 0.17 * noise3(q / 0.71) + 0.09 * noise3(q / 0.29);
	float shape = smoothstep(0.0, 0.18, level) * (1.0 - level * 0.75);
	return clamp((cover * 1.5 + f * 1.25 + 0.02) * shape - 0.10 - 0.12 * level, 0.0, 0.5) * 9.0;
}

// Rend couleur prémultipliée et opacité ; `mean_t` : distance moyenne.
vec4 cloud_layer(vec3 ro, vec3 rd, float t_end, float dither, int steps, out float mean_t) {
	mean_t = t_end;
	vec2 top = shell(ro, rd, CLOUD_TOP);
	if (top.y <= 0.0 || top.x > top.y) {
		return vec4(0.0);
	}
	float t0 = max(top.x, 0.0);
	float t1 = min(top.y, t_end);
	vec2 low = shell(ro, rd, CLOUD_LOW);
	if (low.x < low.y) {
		if (ro.y < CLOUD_LOW) {
			t0 = max(t0, low.y);
		} else if (low.x > 0.0) {
			t1 = min(t1, low.x);
		}
	}
	t1 = min(t1, t0 + 45.0);
	if (t1 <= t0) {
		return vec4(0.0);
	}
	float cover0 = cloud_cover(ro + rd * t0, 8.0);
	float cover1 = cloud_cover(ro + rd * t1, 8.0);
	float mu = dot(rd, sun_dir);
	float phase = 0.35 + 0.9 * pow(max(mu, 0.0), 6.0) + 0.5 * pow(max(mu, 0.0), 40.0);
	vec3 light = sun_through_air(ro + rd * t0 + vec3(0.0, 1.0, 0.0)) * 5.0;
	vec4 sum = vec4(0.0);
	mean_t = 0.0;
	float before = 0.0;
	for (int i = 0; i < steps; i++) {
		float u = (float(i) + dither) / float(steps);
		// Pas serrés près de l'oeil : on traverse la couche sans la voir en tranches.
		u = ro.y < CLOUD_TOP + 2.0 ? u * u : u;
		float t = mix(t0, t1, u);
		float dt = (u - before) * (t1 - t0);
		before = u;
		vec3 p = ro + rd * t;
		float h = height_at(p);
		float cover = mix(cover0, cover1, u);
		float rho = cloud_density(p, h, cover);
		if (rho < 0.01) {
			continue;
		}
		float shade = cloud_density(p + sun_dir * 0.5, h + 0.25, cover) * 0.5;
		shade += cloud_density(p + sun_dir * 1.6, h + 0.6, cover) * 1.1;
		float level = clamp((h - CLOUD_LOW) / (CLOUD_TOP - CLOUD_LOW), 0.0, 1.0);
		vec3 lit = light * phase * (exp(-shade * 1.1) + 0.28 * exp(-shade * 0.22));
		lit += mix(vec3(0.20, 0.24, 0.31), vec3(0.42, 0.52, 0.70), level) * 0.75;
		float a = (1.0 - exp(-rho * dt * 1.6)) * (1.0 - sum.a);
		sum += vec4(lit * a, a);
		mean_t += t * a;
		if (sum.a > 0.985) {
			break;
		}
	}
	mean_t /= max(sum.a, 1e-4);
	return sum;
}

// --- Vestiges : les piles d'un pont qui s'avançait dans la mer ---------------------------

const vec3 BRIDGE = vec3(0.10, 0.0, -0.62);
const vec2 BRIDGE_AXIS = vec2(-0.93, -0.3676);

float slab(vec3 ro, vec3 rd, vec3 mid, vec3 half_size, float best, inout vec3 n) {
	vec3 inv = 1.0 / rd;
	vec3 a = (mid - ro) * inv;
	vec3 b = abs(inv) * half_size;
	vec3 near = a - b;
	vec3 far = a + b;
	float t = max(near.x, max(near.y, near.z));
	if (t < 0.0 || t > min(far.x, min(far.y, far.z)) || t > best) {
		return best;
	}
	n = -sign(rd) * step(vec3(t), near);
	return t;
}

float ruins(vec3 ro, vec3 rd, float best, out vec3 normal, out vec3 at) {
	mat3 turn = mat3(vec3(BRIDGE_AXIS.x, 0.0, -BRIDGE_AXIS.y), vec3(0.0, 1.0, 0.0), vec3(BRIDGE_AXIS.y, 0.0, BRIDGE_AXIS.x));
	vec3 o = turn * (ro - BRIDGE);
	vec3 d = turn * rd;
	vec3 n = vec3(0.0, 1.0, 0.0);
	float t = best;
	for (int i = 0; i < 9; i++) {
		float k = float(i);
		float luck = fract(sin(k * 12.9898 + 2.0) * 43758.5453);
		float tall = 0.034 * (i == 3 || i == 6 ? 0.28 : 0.45 + 0.55 * luck);
		float lean = (luck - 0.5) * 0.13 * (i > 3 ? 1.6 : 0.4);
		// Un cisaillement garde les rayons droits : la pile penche sans rien coûter.
		vec3 so = vec3(o.x - lean * o.y, o.yz);
		vec3 sd = vec3(d.x - lean * d.y, d.yz);
		t = slab(so, sd, vec3(k * 0.052, tall * 0.5, 0.0), vec3(0.0022, tall * 0.5, 0.0062), t, n);
		if (i == 1 || i == 4 || i == 5) {
			// Un chapiteau rongé tient encore sur quelques piles.
			t = slab(so, sd, vec3(k * 0.052 + 0.0006, tall, 0.001), vec3(0.0029, 0.0010, 0.0076), t, n);
		}
	}
	normal = n * turn;
	at = o + d * t;
	return t;
}

// --- Surfaces ----------------------------------------------------------------------------

vec3 tone(vec3 photo) {
	return pow(photo, vec3(2.2));
}

// Une photo répétée se voit : deux échelles tournées l'une sur l'autre la cassent.
vec3 photo_ground(sampler2D map, vec2 m, float size, float foot_m) {
	float lod = max(log2(foot_m * 1024.0 / size), 0.0);
	vec3 a = tone(textureLod(map, m / size, lod).rgb);
	vec2 turned = mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * m;
	vec3 b = tone(textureLod(map, turned / (size * 3.7), max(lod - 1.9, 0.0)).rgb);
	return mix(a, b, 0.45);
}

vec3 near_ground(vec2 p, float h, vec3 n, int kind, float luck, float foot) {
	vec2 m = p * 1000.0;
	float foot_m = foot * 1000.0;
	float patchy = noise2(p / 0.21) + 0.5 * noise2(p / 0.037);
	vec3 rock = photo_ground(rock_map, m, 23.0, foot_m);
	rock = mix(rock, vec3(dot(rock, vec3(0.33))), 0.45) * mix(vec3(1.0), site_ground, 0.8);
	float white = smoothstep(0.62, 0.30, noise2(p / 0.047) * 0.5 + noise2(p / 0.013) * 0.25 + 0.5 - (site_snow - 0.5)) * step(0.001, site_snow) * step(0.002, h);
	if (kind == 2) {
		// Feuillage : une teinte par arbre, plus sombre au creux.
		vec3 leaf = mix(vec3(0.030, 0.050, 0.014), vec3(0.085, 0.092, 0.024), luck);
		leaf = mix(leaf, vec3(0.022, 0.042, 0.022), step(0.52, luck));
		leaf = mix(leaf, vec3(0.105, 0.070, 0.026), smoothstep(0.90, 1.0, luck));
		return leaf * site_leaf * (1.1 + 1.1 * noise2(m / 0.8) + 0.4 * noise2(m / 0.27));
	}
	if (kind == 1) {
		vec3 weed = mix(rock * 0.8, vec3(0.030, 0.034, 0.012), 0.75 * smoothstep(0.0026, 0.0004, h));
		return mix(weed * (0.8 + 0.6 * luck), vec3(0.62, 0.68, 0.76), white * 0.8);
	}
	vec3 sand = photo_ground(sand_map, m, 17.0, foot_m) * vec3(0.62, 0.54, 0.43);
	vec3 moss = photo_ground(moss_map, m, 13.0, foot_m) * vec3(1.25, 1.25, 0.95);
	vec3 heath = mix(moss, moss * vec3(1.9, 1.35, 0.8) + vec3(0.02, 0.014, 0.004), smoothstep(-0.2, 0.4, patchy));
	// Sous-bois : même teinte que les cimes, pour que la forêt garde sa couleur de loin.
	heath = mix(heath, vec3(0.040, 0.050, 0.016), 0.8 * woodland(p, h) * step(0.007, h));
	float shore = smoothstep(0.0045, 0.0085, h + 0.0035 * patchy);
	vec3 c = mix(sand, heath, shore) * site_ground;
	// Lagune : presque tout est sable clair et sel.
	c = mix(c, vec3(0.46, 0.42, 0.34) * (0.8 + 0.5 * noise2(p / 0.031)), site_shallow * smoothstep(-0.45, 0.15, noise2(p / 0.19) + 0.5 * noise2(p / 0.053)));
	c = mix(c, rock, smoothstep(0.92, 0.72, n.y));
	return mix(c, vec3(0.62, 0.68, 0.76), white * smoothstep(0.6, 0.85, n.y));
}

vec3 far_ground(vec3 p, vec3 photo, float h, float foot) {
	float wet = clamp(0.5 + 0.9 * (noise3(p / 90.0) + 0.6 * noise3(p / 21.0)), 0.0, 1.0);
	vec3 made = mix(vec3(0.110, 0.088, 0.050), vec3(0.034, 0.050, 0.020), smoothstep(0.25, 0.65, wet));
	vec3 real = tone(photo) * 0.85;
	real = mix(real, made, 0.18);
	vec3 c = mix(made, real, smoothstep(30.0, 160.0, length(p)));
	float home = exp(-dot(p.xz, p.xz) / 3600.0);
	// Vu de haut, le lieu a sa couleur propre : sol du site, bois selon ce qu'il en porte.
	float patches = noise3(p / 2.3) + 0.6 * noise3(p / 0.71) + 0.35 * noise3(p / 0.23);
	vec3 local = vec3(0.105, 0.082, 0.046) * site_ground * clamp(1.0 + 0.55 * patches, 0.45, 1.7);
	local = mix(local, vec3(0.026, 0.042, 0.015) * site_leaf, clamp(site_woods, 0.0, 1.0) * smoothstep(-0.35, 0.25, patches + noise3(p / 6.0) + site_woods - 0.7));
	// Croûtes et hauts-fonds à sec d'une lagune.
	local = mix(local, vec3(0.50, 0.46, 0.38), site_shallow * smoothstep(0.15, 0.55, noise3(p / 1.7) + 0.5 * noise3(p / 0.4)));
	c = mix(c, local, home * smoothstep(0.02, 0.2, abs(site_ground.x - 1.0) + abs(site_ground.z - 1.0) + (1.0 - min(site_woods, 0.93)) + site_shallow));
	c = mix(c, vec3(0.62, 0.68, 0.74), home * site_snow * smoothstep(-0.5, 0.4, noise3(p / 9.0) + noise3(p / 3.1) * 0.5));
	// La glace est revenue sur les hautes terres du nord.
	vec3 g = normalize(to_globe * (p + vec3(0.0, R, 0.0)));
	float cold = abs(g.z) + 0.05 * noise3(p / 260.0) + 0.03 * noise3(p / 70.0);
	return mix(c, vec3(0.62, 0.68, 0.74), smoothstep(0.835, 0.875, cold));
}

vec3 wave_normal(vec2 metres, float foot, out float rough) {
	vec2 slope = vec2(0.0);
	float lost = 0.0;
	float wave = 19.0;
	float angle = 0.4;
	// Risées : la houle se renforce et retombe par plaques, sans motif régulier.
	float gust = clamp(0.75 + 1.1 * noise2(metres / 83.0) + 0.6 * noise2(metres / 23.0 + 5.0), 0.15, 1.6);
	vec2 bend = 14.0 * vec2(noise2(metres / 47.0), noise2(metres / 47.0 + 31.7));
	for (int k = 0; k < 9; k++) {
		vec2 dir = vec2(sin(angle), cos(angle));
		float kn = TAU / wave;
		float keep = 1.0 - smoothstep(0.18, 0.5, foot / wave);
		float steep = 0.044 + 0.012 * sin(float(k) * 2.1);
		steep *= gust;
		float ph = dot(metres + bend * min(wave * 0.09, 1.0), dir) * kn;
		ph += clock * sqrt(9.8 * kn) + float(k) * 1.7;
		slope += dir * cos(ph) * steep * keep;
		lost += steep * steep * (1.0 - keep);
		wave *= 0.60;
		angle += 0.62 + 0.9 * sin(float(k) * 3.3);
		bend = mat2(vec2(0.6, 0.8), vec2(-0.8, 0.6)) * bend;
	}
	rough = sqrt(lost + 0.00012);
	return normalize(vec3(-slope.x, 1.0, -slope.y));
}

// Hauteur de la houle, en mètres. Les vagues sont décalées à l'horizontale par la FFT : on
// remonte d'abord d'où vient la crête.
float swell(vec2 m) {
	vec2 from = m;
	vec3 d = vec3(0.0);
	for (int i = 0; i < 2; i++) {
		d = textureLod(sea_shift, vec3(from / TILES.x, 0.0), 0.0).xyz;
		d += textureLod(sea_shift, vec3(from / TILES.y, 1.0), 0.0).xyz * 0.75;
		from = m - d.xz;
	}
	return d.y * 0.6;
}

// Pente (x, z) et écume (w) de la houle ; ce qui est plus fin que le pixel devient rugosité.
vec3 swell_slope(vec2 m, float foot_m, inout float rough) {
	vec3 sum = vec3(0.0);
	for (int i = 0; i < 3; i++) {
		float keep = 1.0 - smoothstep(0.005, 0.035, foot_m / TILES[i]);
		vec4 s = textureLod(sea_slope, vec3(m / TILES[i], float(i)), 0.0);
		sum += s.xyw * vec3(vec2(i == 2 ? 0.22 : 0.42), 1.0) * keep;
		rough += (1.0 - keep) * 0.028;
	}
	return sum;
}

// Écume du rivage : rouleaux parallèles à la côte, déchirés en dentelle. `deep` en mètres.
float surf(vec2 m, float deep, float foot_m) {
	float drift = noise2(m / 31.0) * 1.5 + noise2(m / 9.0) * 0.5;
	float phase = deep * 0.62 + drift + clock * 0.13;
	float roll = pow(0.5 + 0.5 * sin(phase * TAU), 5.0) * smoothstep(3.6, 0.8, deep);
	float edge = smoothstep(0.75, 0.05, deep + 0.35 * sin(clock * 0.8 + drift * 4.0));
	float fine = 1.0 - smoothstep(0.2, 1.2, foot_m);
	vec2 flow = m + vec2(0.0, clock * 0.25);
	float lace = abs(noise2(flow / 1.3)) + 0.6 * abs(noise2(flow / 0.47 + 3.0));
	lace = mix(0.6, 1.0 - smoothstep(0.05, 0.42, lace), fine);
	return clamp(max(roll, edge) * (0.35 + lace), 0.0, 1.0) * (1.0 - 0.85 * smoothstep(0.6, 3.0, foot_m));
}

vec3 water_color(vec3 p, vec3 rd, vec3 up, float foot, float bed, vec3 lit, bool fine) {
	float rough = 0.13;
	float foam = 0.0;
	vec3 n = up;
	if (foot >= 0.03) {
		float open_sea = smoothstep(0.03, 2.0, foot);
		rough += open_sea * (0.11 + 0.10 * noise3(p / 240.0) + 0.05 * noise3(p / 61.0));
	}
	if (foot < 0.03) {
		float spread = foot * 1000.0 * (1.0 + 0.25 / max(-rd.y, 0.05));
		float coarse;
		vec3 wind = wave_normal(p.xz * 1000.0, spread, coarse);
		rough = coarse;
		if (sea_ready) {
			// De près la houle FFT, de loin des trains de vagues que le pixel sait encore montrer.
			float close = 1.0 - smoothstep(0.4, 6.0, spread);
			float scatter = 0.022;
			vec3 slope = swell_slope(p.xz * 1000.0, spread * 0.6, scatter);
			float lace = smoothstep(0.05, 0.45, abs(noise2(p.xz * 1000.0 / 0.11)));
			foam = clamp(slope.z * 0.8 - 0.2, 0.0, 1.0) * close * lace * 0.7;
			wind = normalize(mix(wind, normalize(vec3(-slope.x, 1.0, -slope.y)), close));
			rough = mix(coarse, scatter, close);
		}
		n = normalize(wind + up - vec3(0.0, 1.0, 0.0));
	}
	float facing = clamp(-dot(rd, n), 0.0, 1.0);
	float fresnel = 0.02 + 0.98 * pow(1.0 - facing, 5.0) / (1.0 + 5.0 * rough);
	vec3 bounce = reflect(rd, n);
	bounce.y = abs(bounce.y) + 0.004;
	bounce = normalize(bounce);
	vec3 body = mix(vec3(0.004, 0.020, 0.036), vec3(0.008, 0.045, 0.055), smoothstep(-0.05, -0.004, bed));
	float here = exp(-dot(p.xz, p.xz) / 900.0);
	body *= mix(vec3(1.0), site_sea, here);
	body = mix(body, vec3(0.03, 0.26, 0.23), site_shallow * here * smoothstep(-0.03, -0.001, bed));
	if (foot < 0.03) {
		// Hauts-fonds : le sable se voit à travers l'eau, et le rouge s'éteint le premier.
		float deep = max(-bed, 0.0) * 1000.0;
		vec3 floor_color = tone(textureLod(sand_map, p.xz * 1000.0 / 17.0, max(log2(foot * 1000.0 * 60.0), 0.0)).rgb);
		body = mix(body, floor_color * 0.55, exp(-deep * vec3(0.62, 0.26, 0.23)));
	}
	vec3 sky = vec3(0.12, 0.18, 0.27) * (0.25 + lit);
	if (!fine) {
		vec3 unused;
		sky = air(vec3(0.0, 0.002, 0.0), bounce, 1e6, 3, unused);
	} else {
		vec3 unused;
		sky = air(vec3(0.0, 0.002, 0.0), bounce, 1e6, 5, unused);
		vec3 rn;
		vec3 rat;
		if (site_ruins > 0.5 && ruins(p + vec3(0.0, 0.0002, 0.0), bounce, 3.0, rn, rat) < 3.0) {
			sky *= 0.22;
		} else {
			// Les collines d'en face se reflètent aussi.
			// Direction adoucie : sinon chaque ride découpe un îlot sombre.
			vec3 calm = reflect(rd, normalize(mix(up, n, 0.1)));
			calm.y = abs(calm.y) + 0.002;
			float s = 0.03;
			float hidden = 0.0;
			for (int i = 0; i < 12; i++) {
				vec3 q = p + calm * s;
				// Bord fondu : un test net dessinait des marches le long de la rive.
				float over = land_near(q.xz, 0.12) - max(q.y, 0.005);
				hidden = max(hidden, smoothstep(-0.0025 - s * 0.006, 0.0025 + s * 0.006, over) * exp(-s * 0.09));
				if (hidden > 0.97) {
					break;
				}
				s *= 1.5;
			}
			sky = mix(sky, vec3(0.020, 0.026, 0.018), hidden);
		}
	}
	vec3 half_way = normalize(sun_dir - rd);
	float nh = max(dot(n, half_way), 1e-3);
	float width = rough * rough * 2.0 + 0.0006;
	float glint = exp((nh * nh - 1.0) / (nh * nh * width)) / (PI * width * nh * nh * nh * nh);
	float day = max(dot(up, sun_dir), 0.0);
	vec3 color = body * (0.4 + 3.2 * day) * (0.12 + lit * 3.0) + sky * fresnel;
	color += lit * min(glint * 0.02 * (1.0 + 5.0 * fresnel) / max(facing, 0.12), 14.0);
	// Crêtes traversées par le soleil bas : un vert clair, à contre-jour seulement.
	color += vec3(0.010, 0.060, 0.045) * lit * pow(max(dot(rd, sun_dir), 0.0), 3.0) * clamp(0.25 - n.z * 2.0, 0.0, 1.0) * float(fine);
	if (fine && foot < 0.03) {
		foam = max(foam, surf(p.xz * 1000.0, -bed * 1000.0, foot * 1000.0));
		color = mix(color, vec3(0.62, 0.66, 0.70) * (0.30 + lit * 1.2), foam * 0.9);
	}
	return color;
}

// 1 entre quelques dizaines et quelques centaines de kilomètres d'altitude.
float middle(float alt) {
	return smoothstep(45.0, 130.0, alt) * (1.0 - smoothstep(900.0, 2600.0, alt));
}

// Bancs de brume et petits amas, en kilomètres.
float banks(vec3 p, float foot) {
	float f = noise3(p / 61.0 + 2.0) + 0.55 * noise3(p / 23.0) + 0.30 * noise3(p / 8.7 + 4.0);
	f += 0.17 * noise3(p / 3.3) * (1.0 - smoothstep(0.6, 2.0, foot));
	return smoothstep(0.12, 0.62, f);
}

// Tout ce qu'on voit dans une direction. `foot_angle` : angle couvert par un pixel.
vec3 world(vec3 ro, vec3 rd, float foot_angle, float dither, bool fine) {
	vec2 sea = shell(ro, rd, 0.0);
	float t = sea.x < sea.y && sea.x > 0.0 ? sea.x : 1e6;
	vec3 color = vec3(0.0);
	bool low = ro.y < RELIEF_BELOW;
	bool land = false;
	float graze = 1.0; // passage le plus près d'une crête, en pixels
	float graze_s = 0.0;
	if (low) {
		float s = 0.0004;
		float last_s = s;
		float limit = min(t, 50.0);
		int tries = fine ? 130 : 56;
		for (int i = 0; i < tries; i++) {
			vec3 q = ro + rd * s;
			if (s > limit || (q.y > 2.2 && rd.y > 0.0)) {
				break;
			}
			float bare = land_near(q.xz, max(s * 0.004, 0.012));
			float gap = q.y - bare;
			if (fine && gap < 0.009 && s < 2.5) {
				int kind;
				float luck;
				gap -= cover_height(q.xz, bare, s * foot_angle, kind, luck);
			}
			if (fine && s > 0.25 && bare > 0.012 && gap < graze * s * foot_angle * 1.6) {
				graze = max(gap / (s * foot_angle * 1.6), 0.0);
				graze_s = s;
			}
			if (gap < s * 0.0008) {
				land = true;
				if (fine) {
					// Dichotomie : efface les marches laissées par le pas de la marche.
					for (int j = 0; j < 5; j++) {
						float mid = 0.5 * (last_s + s);
						vec3 w = ro + rd * mid;
						float under = mid < 2.5 ? ground_height(w.xz, mid * foot_angle) : land_near(w.xz, mid * 0.004);
						if (w.y < under) {
							s = mid;
						} else {
							last_s = mid;
						}
					}
				}
				t = s;
				break;
			}
			last_s = s;
			s += max(gap * 0.5, s * (fine && gap < 0.012 && s < 2.5 ? 0.005 : 0.024) + 0.00015);
		}
	}
	if (low && fine && !land && sea_ready && ro.y < 0.06 && rd.y < 0.0) {
		// Au ras de l'eau, on cherche la vraie crête et non le plan moyen.
		float crest = 0.0009;
		float from = max((ro.y - crest) / -rd.y, 0.0002);
		float to = min((ro.y + crest) / -rd.y, from + 0.4);
		float last = from;
		for (int i = 0; i < 30; i++) {
			float s = mix(from, to, pow(float(i) / 29.0, 2.0));
			vec3 q = ro + rd * s;
			if (q.y < swell(q.xz * 1000.0) * 0.001) {
				float a = last;
				float b = s;
				for (int j = 0; j < 4; j++) {
					float mid = 0.5 * (a + b);
					vec3 w = ro + rd * mid;
					if (w.y < swell(w.xz * 1000.0) * 0.001) {
						b = mid;
					} else {
						a = mid;
					}
				}
				t = b;
				break;
			}
			last = s;
		}
	}
	vec3 p = ro + rd * t;
	vec3 up = normalize(p + vec3(0.0, R, 0.0));
	float foot = t * foot_angle;
	vec3 rn;
	vec3 rat;
	float nearest = min(t, 6.0);
	float rt = low && site_ruins > 0.5 ? ruins(ro, rd, nearest, rn, rat) : 1e7;
	if (low && rt < nearest) {
		t = rt;
		p = ro + rd * t;
		vec3 lit = sun_through_air(p);
		vec2 face = vec2(rat.x + rat.z, rat.y);
		float stain = noise2(face * vec2(900.0, 117.0)) + 0.6 * noise2(face * 2600.0);
		vec3 base = mix(vec3(0.17, 0.155, 0.135), vec3(0.055, 0.050, 0.042), smoothstep(-0.25, 0.35, stain));
		float green = smoothstep(-0.05, 0.25, stain + rn.y * 0.8 + 0.5 - 0.5 * smoothstep(0.0, 0.006, rat.y));
		base = mix(base, vec3(0.035, 0.052, 0.018), green);
		vec3 fill = vec3(0.55, 0.62, 0.75) * (0.55 + 0.35 * rn.y);
		color = base * (lit * 5.0 * max(dot(rn, sun_dir), 0.0) + fill);
	} else if (t < 1e6) {
		vec3 lit = sun_through_air(p);
		vec3 toward = normalize(sun_dir - up * dot(sun_dir, up) + 1e-5);
		float e = max(foot * 1.5, 0.004);
		float h;
		vec3 color_far = vec3(0.0);
		vec3 n = up;
		float side = 0.0;
		float shore = 1.0; // part de terre dans le pixel
		if (!low) {
			vec4 photo = earth_at(p, foot);
			h = land_far(p, foot, photo.a);
			// La côte se découpe sur un relief moins fin que celui de l'ombrage : à l'échelle
			// d'un pixel, ses dentelures dessinaient des marches.
			float coast_h = land_far(p, foot * 3.5, photo.a);
			float steep = abs(earth_at(p + toward * e, foot).a - photo.a);
			steep += abs(earth_at(p + cross(up, toward) * e, foot).a - photo.a);
			float blend = clamp(steep * 2.2 + foot * 0.006, 0.02, 0.35);
			shore = smoothstep(-blend, blend, coast_h);
			if (shore > 0.0) {
				float ahead = land_far(p + toward * e, foot, photo.a);
				// En descendant, le soleil rasant creuse le relief.
				side = dot(up, sun_dir) - (ahead - h) / e * (0.7 + 2.3 * middle(ro.y));
				color_far = far_ground(p, photo.rgb, h, foot);
			}
		} else {
			h = land_near(p.xz, land ? foot : max(foot, 0.006));
		}
		if (land) {
			int kind;
			float luck;
			float lift = cover_height(p.xz, h, foot, kind, luck);
			float d = max(foot * 1.2, 0.00025);
			float here = h + lift;
			float hx = ground_height(p.xz + vec2(d, 0.0), foot);
			float hz = ground_height(p.xz + vec2(0.0, d), foot);
			n = normalize(vec3(here - hx, d, here - hz));
			vec3 base = near_ground(p.xz, h, n, kind, luck, foot);
			// Sable mouillé : plus sombre, et il reflète le ciel.
			float wet = kind == 2 ? 0.0 : 1.0 - smoothstep(0.0004, 0.0019, h + 0.0007 * noise2(p.xz / 0.014));
			base *= 1.0 - 0.55 * wet;
			float shade = 1.0;
			if (fine) {
				float s = 0.0012;
				for (int i = 0; i < 16; i++) {
					vec3 q = p + vec3(0.0, 0.0002, 0.0) + sun_dir * s;
					float gap = q.y - (s < 0.12 ? ground_height(q.xz, foot) : land_near(q.xz, 0.02));
					shade = min(shade, clamp(0.5 + gap / (s * 0.05), 0.0, 1.0));
					s *= 1.42;
				}
			}
			float open = kind == 0 ? 1.0 : clamp(0.35 + lift * 190.0, 0.35, 1.0);
			vec3 sky = vec3(0.42, 0.52, 0.70) * (0.10 + 0.75 * lit.g) * (0.55 + 0.45 * n.y) * open;
			color = base * (lit * 5.5 * max(dot(n, sun_dir), 0.0) * shade + sky);
			if (kind == 2) {
				float crest = smoothstep(0.0015, 0.0085, lift);
				color *= 0.55 + 0.75 * crest;
				// La lumière traverse le haut des couronnes.
				color += base * vec3(1.15, 1.25, 0.6) * (lit * 2.6 + 0.12) * crest * crest;
			}
			// Contre-jour : le bord des feuillages et des herbes s'allume.
			float back = pow(max(dot(rd, sun_dir), 0.0), 4.0) * pow(1.0 - max(-dot(rd, n), 0.0), 2.0);
			color += base * lit * back * shade * (kind == 2 ? 7.0 : 2.5);
			float mirror = wet * (0.04 + 0.7 * pow(1.0 - max(-dot(rd, up), 0.0), 5.0));
			color += (vec3(0.45, 0.42, 0.38) * lit + 0.05) * mirror;
		} else if (!low && shore > 0.0) {
			color = color_far * (lit * 5.5 * max(side, 0.0) + vec3(0.30, 0.38, 0.52) * (0.05 + 0.9 * lit.g));
			if (shore < 1.0) {
				color = mix(water_color(p, rd, up, foot, min(h, 0.0), lit, false), color, shore);
			}
		} else {
			color = water_color(p, rd, up, foot, h, lit, fine && low);
		}
	}
	// Nuages vus de loin : une nappe posée sur la surface, avec son ombre.
	if (!low && cloud_volume < 1.0 && t < 1e6) {
		vec3 toward = normalize(sun_dir - up * dot(sun_dir, up) + 1e-5);
		float cover = cloud_cover(p, foot);
		float e = max(foot * 2.0, 9.0);
		float ahead = cloud_cover(p + toward * e, foot);
		float a = smoothstep(0.02, 0.42, cover);
		float shadow = smoothstep(0.05, 0.45, ahead);
		vec3 lit = sun_through_air(p + up * 6.0);
		float relief = clamp(1.0 + (cover - ahead) * 2.4, 0.25, 1.7);
		vec3 white = lit * 2.9 * (max(dot(up, sun_dir), 0.0) * 0.85 + 0.09) * relief;
		white += vec3(0.05, 0.07, 0.10) * lit.g;
		float keep = 1.0 - cloud_volume;
		color = mix(color * (1.0 - 0.5 * shadow * keep), white, a * 0.94 * keep);
	}
	float mid_way = !low && t < 1e6 ? middle(ro.y) : 0.0;
	if (mid_way > 0.0) {
		// Deux couches : des amas clairs et, décalée loin du soleil, leur ombre portée.
		vec3 toward = normalize(sun_dir - up * dot(sun_dir, up) + 1e-5);
		float puff = banks(p, foot);
		float shadow = banks(p + toward * 11.0, foot);
		vec3 lit = sun_through_air(p + up * 4.0);
		color *= 1.0 - 0.55 * shadow * mid_way;
		float edge = clamp(1.0 + (puff - banks(p + toward * 3.0, foot)) * 1.8, 0.35, 1.8);
		vec3 white = lit * vec3(1.15, 1.02, 0.90) * edge * 0.75 + vec3(0.030, 0.042, 0.065);
		color = mix(color, white, puff * 0.82 * mid_way);
	}
	vec3 through;
	vec3 veil = air(ro, rd, t, fine ? 12 : 6, through);
	if (t < 1e6) {
		// Vu de haut, un voile bleu trop fort effacerait le relief : on le perce un peu.
		float clear = 0.55 * smoothstep(8.0, 60.0, ro.y) + 0.20 * middle(ro.y);
		veil *= 1.0 - clear;
		through = pow(through, vec3(1.0 - clear));
	}
	color = color * through + veil;
	if (t >= 1e6) {
		color += sun_disc(rd) * through;
	}
	// Bord des crêtes : couverture partielle du pixel, sinon elles se découpent en marches.
	if (!land && graze < 1.0) {
		vec3 lit = sun_through_air(ro + rd * graze_s);
		vec3 ridge_through;
		vec3 ridge_veil = air(ro, rd, graze_s, 6, ridge_through);
		vec3 ridge = vec3(0.028, 0.034, 0.015) * (lit * 2.0 + 0.35);
		color = mix(color, ridge * ridge_through + ridge_veil, 1.0 - graze);
	}
	if (cloud_volume > 0.0) {
		float mean_t;
		vec4 cloud = cloud_layer(ro, rd, t, dither, fine ? 36 : 12, mean_t);
		float haze = exp(-mean_t * 0.018);
		vec3 above = color * (1.0 - cloud.a) + cloud.rgb * haze + veil * cloud.a * (1.0 - haze);
		color = mix(color, above, cloud_volume);
	}
	return color;
}

vec3 develop(vec3 c) {
	c *= exposure;
	c = (c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14);
	return pow(clamp(c, 0.0, 1.0), vec3(1.0 / 2.2));
}
