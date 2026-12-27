// Fonctions du monde continu, posées par `open_shader.gd` à la place de celles du même nom dans le
// shader du paysage. Tout ce qui dépend d'une position se répète exactement tous les 1 536 m, le pas
// de recentrage de l'origine : la décaler d'un pas ne change rien à l'image.

const float OPEN_STEP = 1536.0;
// La même longueur en unités de matière : les échelles sont des multiples de 1/3,2 par mètre.
const float OPEN_MATTER = 480.0;
// Deux directions du grain fin, arrondies à un nombre entier de motifs par pas (1 418 et 3 898).
const vec2 OPEN_SKEW_X = vec2(0.341917438, 0.939911265);
const vec2 OPEN_SKEW_Y = vec2(-0.939911265, 0.341917438);
const float OPEN_FINE = 192.0;
const float OPEN_WIDE = 768.0;

// Cartes des deux anneaux : 513 points par côté, posés sur les sommets.
uniform sampler2DArray open_a_fine : filter_linear, repeat_disable;
uniform sampler2DArray open_b_fine : filter_linear, repeat_disable;
uniform sampler2DArray open_a_wide : filter_linear, repeat_disable;
uniform sampler2DArray open_b_wide : filter_linear, repeat_disable;
// Coins des deux fenêtres dans le repère de Godot : fine (x, z), moyenne (x, z).
uniform vec4 open_corner;
// Couche de chaque morceau de la fenêtre, -1 s'il manque.
uniform int open_fine_at[25];
uniform int open_wide_at[9];
// Le joueur, vu de dessus.
uniform vec2 open_eye;
// Distances où chaque maillage rejoint le suivant : début et fin, deux fois.
uniform vec4 open_melt = vec4(52.0, 76.0, 200.0, 256.0);
// La dalle dessinée : coin dans son morceau fin (m), finesse (0, 1, 2), couche fine ou -1.
instance uniform vec4 open_tile = vec4(0.0, 0.0, 2.0, -1.0);
// Couche moyenne et coin du morceau fin dans le morceau moyen (m).
instance uniform vec4 open_ring = vec4(0.0);

// Les côtes, par cases de 48 m (`soil_maps.gd`) : part de plage, de galets, de vase, voisinage de la
// mer ; couleur du sable sec, feu.
uniform sampler2D coast_map : hint_default_black, filter_linear, repeat_enable;
uniform sampler2D sand_map : hint_default_black, filter_linear, repeat_enable;
// L'origine de Godot dans la carte du monde (m), est-ouest enroulé.
uniform vec2 open_home;
const vec2 OPEN_WORLD_SIZE = vec2(64512.0, 32256.0);
// Lues au sommet : ces cartes ne varient qu'à l'échelle de la case.
varying vec4 open_coast;
varying vec4 open_sand;
// L'herbe (`soil_maps.gd`) : part couverte, taille, sécheresse, bois ou roseaux. `open_spot` : le point.
uniform sampler2D lawn_map : hint_default_black, filter_linear, repeat_enable;
varying vec4 open_lawn;
varying vec2 open_spot;
// Le sol du pays, loin des rives (`soil_maps.gd`) : terre nue à sec, mousse (positif) ou lichen
// (négatif) ; ce qui la couvre : litière, chaume, pierres, part de sable.
uniform sampler2D earth_map : hint_default_black, filter_linear, repeat_enable;
uniform sampler2D cloak_map : hint_default_black, filter_linear, repeat_enable;
varying vec4 open_earth;
varying vec4 open_cloak;
// Le couvert des arbres et l'emprise de leurs pieds, autour du joueur (`open_shade.gd`).
uniform sampler2D canopy_map : hint_default_black, filter_linear, repeat_enable;
uniform sampler2D trunk_map : hint_default_black, filter_linear, repeat_enable;
const float OPEN_SHADE = 256.0;

// « Hash without Sine » de David Hoskins (MIT, © 2014) : https://www.shadertoy.com/view/4djSRW
float open_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Le bruit du paysage, `pace` cases par mètre, arrondi à un nombre entier de cases par `span`.
float open_noise(vec2 at, vec2 pace, vec2 shift, float span) {
	vec2 n = max(round(pace * span), vec2(1.0));
	vec2 p = at * (n / span) + shift;
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	// Le demi écarte l'arrondi d'une division tombée juste.
	vec2 a = i - n * floor((i + 0.5) / n);
	vec2 b = a + 1.0;
	b -= n * step(n - 0.5, b);
	return mix(mix(open_hash(a), open_hash(vec2(b.x, a.y)), f.x),
		mix(open_hash(vec2(a.x, b.y)), open_hash(b), f.x), f.y);
}

// Hachage des hexagones : leur maille revient tous les 864 × 1 008 rangs, soit 480 unités de matière.
// pcg2d de Mark Jarzynski et Marc Olano (MIT, © 2020) : https://github.com/markjarzynski/PCG3D
uvec2 hex_hash(ivec2 id) {
	int turns = (id.y + 16128) / 1008 - 16;
	id.y -= turns * 1008;
	id.x += turns * 504;
	id.x = (id.x + 13824) % 864;
	uvec2 v = uvec2(id) * 1664525u + 1013904223u;
	v.x += v.y * 1664525u;
	v.y += v.x * 1664525u;
	v ^= v >> 16u;
	v.x += v.y * 1664525u;
	v.y += v.x * 1664525u;
	return v ^ (v >> 16u);
}

// Prise lointaine : sa rotation porte sur la position entière, elle est donc prise parmi celles dont
// sinus et cosinus sont des cinquièmes.
vec2 open_far_place(vec2 uv, ivec2 id, float spin, out mat2 turn) {
	vec2 rnd = vec2(hex_hash(id) >> 8u) / 16777216.0;
	float pick = fract(rnd.x * 7.31 + rnd.y * 3.77);
	vec2 way = vec2(1.0, 0.0);
	if (spin > 0.9) {
		int k = int(pick * 12.0);
		int third = k % 3;
		way = third == 0 ? way : (third == 1 ? vec2(0.8, 0.6) : vec2(0.6, 0.8));
		int quarter = k / 3;
		way = quarter == 1 ? vec2(-way.y, way.x) : (quarter == 2 ? -way : (quarter == 3 ? vec2(way.y, -way.x) : way));
	} else if (spin > 0.15) {
		way = pick < 0.333 ? way : vec2(0.8, pick < 0.667 ? 0.6 : -0.6);
	}
	turn = mat2(way, vec2(-way.y, way.x));
	return turn * uv + rnd;
}

// B-spline cubique en quatre lectures filtrées : ni case ni losange. `soil_maps.gd` (`read`) refait
// ce calcul.
vec4 open_wide_read(sampler2D map, vec2 at) {
	vec2 cells = vec2(textureSize(map, 0));
	vec2 spot = (at + open_home) / OPEN_WORLD_SIZE * cells - 0.5;
	vec2 base = floor(spot);
	vec2 t = spot - base;
	vec2 u = 1.0 - t;
	vec2 w0 = u * u * u / 6.0;
	vec2 w1 = (3.0 * t * t * t - 6.0 * t * t + 4.0) / 6.0;
	vec2 w3 = t * t * t / 6.0;
	vec2 low = w0 + w1;
	vec2 high = 1.0 - low;
	vec2 a = (base - 0.5 + w1 / low) / cells;
	vec2 b = (base + 1.5 + w3 / high) / cells;
	return (textureLod(map, a, 0.0) * low.x + textureLod(map, vec2(b.x, a.y), 0.0) * high.x) * low.y
			+ (textureLod(map, vec2(a.x, b.y), 0.0) * low.x + textureLod(map, b, 0.0) * high.x) * high.y;
}

// Le bruit d'une limite entre deux sols, de -0,5 à 0,5 : 30 m, 4 m, 0,5 m.
vec3 open_grain(vec2 at) {
	return vec3(open_noise(at, vec2(0.0335), vec2(83.0), OPEN_STEP),
			open_noise(at, vec2(0.25), vec2(29.0), OPEN_STEP),
			open_noise(at, vec2(2.0), vec2(61.0), OPEN_STEP)) - 0.5;
}

// Une rive à `over` mètres au-dessus de la mer : part de la rive, galets, vase, laisse. Le haut de la
// plage, la crête de galets et la laisse ondulent chacun à leur façon : aucune bande constante. La mer ne
// jette rien loin d'elle : passé une soixantaine de mètres, un sol à la hauteur de la laisse n'en porte pas.
// `open_beach`, `open_country` et `open_weights` ont leur double dans `soil.gd` ; `soil_proof.gd` les compare.
vec4 open_beach(float over, vec4 coast, vec3 grain) {
	float near = smoothstep(0.03, 0.12, coast.w);
	if (near <= 0.0) {
		return vec4(0.0);
	}
	float top = mix(0.55, 2.8, coast.x) * (1.0 + grain.x * 1.1 + grain.y * 0.35);
	float up = over / top;
	float part = near * (1.0 - smoothstep(0.74, 1.22, up + grain.y * 0.46 + grain.z * 0.24));
	float mud = smoothstep(0.42, 0.58, coast.z + grain.x * 0.35 + grain.y * 0.30);
	float ridge = smoothstep(0.30, 0.75, up) * 0.34 - 0.12;
	float stones = smoothstep(0.40, 0.66, coast.y + ridge + grain.x * 0.75 + grain.y * 0.55 + grain.z * 0.20);
	float off = (up - 0.46 - grain.x * 0.36 - grain.y * 0.10) / 0.045;
	float wrack = exp(-off * off) * smoothstep(-0.12, 0.16, grain.y + grain.z * 0.4 + grain.x * 0.3)
			* smoothstep(0.16, 0.34, coast.w);
	return vec4(part, stones * (1.0 - 0.85 * mud), mud, wrack * part * coast.x);
}

// Humidité du sol sur une plage : le jusant laisse le sable sombre jusque sous la laisse, sec au-dessus.
float open_damp(float damp, float over, vec4 soil, vec4 coast, vec3 grain) {
	float line = (0.46 + grain.x * 0.36) * mix(0.55, 2.8, coast.x) * (1.0 + grain.x * 1.1 + grain.y * 0.35);
	float left = 1.0 - smoothstep(0.25, 0.70, over / line + grain.y * 0.3 + grain.z * 0.12);
	return mix(damp, 0.6 + 0.4 * left, soil.x);
}

// Les cinq rôles du sol (0 litière, 1 mousse, 2 roche, 3 galets, 4 limon ou sable) et l'herbe.
void open_weights(inout float w[5], inout float grass, vec4 soil, vec4 coast, vec3 grain) {
	float part = soil.x;
	float keep = 1.0 - part;
	w[0] = w[0] * keep + soil.w * 1.5;
	w[1] *= keep * keep;
	// Côte nue : la roche affleure entre les galets.
	w[2] += 1.1 * part * (1.0 - coast.x) * (1.0 - soil.z) * smoothstep(-0.10, 0.25, grain.x + grain.y * 0.5);
	// Des galets épars percent le sable, par plaques.
	w[3] = mix(w[3], 0.30 + 0.34 * smoothstep(0.0, 0.35, grain.y) + 1.3 * soil.y, part);
	w[4] = mix(w[4], 1.1 - 0.95 * soil.y, part);
	grass *= keep;
}

// Le sol du pays, avant celui de la rive. La litière tombe sous les arbres et là seulement ; le chaume
// s'amasse au pied de l'herbe ; terre nue et pierres se partagent le reste, en plaques. Rend la litière et
// le chaume. Double dans `soil.gd` (`_country`).
vec2 open_country(inout float w[5], float grass, vec4 cloak, float moss, vec2 shade, vec3 grain) {
	float hold = 2.0 * w[0];
	float worn = grain.x * 0.7 + grain.y * 0.8 + grain.z * 0.5;
	float fall = mix(cloak.x * 0.75, smoothstep(0.06, 0.50, shade.x + grain.y * 0.30) * (0.35 + 0.65 * cloak.x) + 0.20 * cloak.x, shade.y);
	fall = clamp(fall + worn * 3.0 * min(fall, 1.0 - fall), 0.0, 1.0);
	float straw = cloak.y * mix(0.60, 1.12, grass);
	straw = clamp(straw + (grain.y * 1.0 + grain.z * 0.9 - grain.x * 0.4) * 3.0 * min(straw, 1.0 - straw), 0.0, 1.0) * (1.0 - fall);
	w[0] = hold * 1.05 * (fall + straw);
	w[1] = w[1] * abs(moss) + hold * 1.15 * max(-moss, 0.0) * smoothstep(-0.22, 0.16, grain.y * 0.8 + grain.x * 0.6 - grain.z * 0.4);
	// La taïga garde son tapis de mousse entre les arbres.
	w[1] += hold * 0.95 * smoothstep(0.82, 1.0, moss) * smoothstep(-0.20, 0.14, grain.y * 0.8 - grain.x * 0.6 + grain.z * 0.4) * (1.0 - 0.6 * fall);
	w[3] += hold * 1.5 * smoothstep(0.34, 0.80, cloak.z + (grain.z * 0.7 - grain.y * 0.9 + grain.x * 0.5) * 0.9) * (1.0 - 0.7 * fall);
	w[4] += hold * (1.0 - 0.80 * (fall + straw));
	return vec2(fall, straw);
}

// Partie entière de x : la couche, 64 de plus pour l'anneau moyen. Le reste : la place dans la carte.
vec2 map_uv(vec2 w) {
	vec2 q = (w - open_corner.xy) / OPEN_FINE;
	ivec2 c = ivec2(floor(q));
	if (all(greaterThanEqual(c, ivec2(0))) && all(lessThan(c, ivec2(5)))) {
		int layer = open_fine_at[c.y * 5 + c.x];
		if (layer >= 0) {
			vec2 at = ((q - vec2(c)) * 512.0 + 0.5) / 513.0;
			return vec2(float(layer) + at.x, at.y);
		}
	}
	q = clamp((w - open_corner.zw) / OPEN_WIDE, vec2(0.0), vec2(2.99999));
	c = ivec2(floor(q));
	vec2 at = ((q - vec2(c)) * 512.0 + 0.5) / 513.0;
	return vec2(64.0 + float(max(open_wide_at[c.y * 3 + c.x], 0)) + at.x, at.y);
}

vec4 open_lod_a(vec2 uv, float lod) {
	float layer = floor(uv.x);
	vec2 at = vec2(uv.x - layer, uv.y);
	return layer < 64.0 ? textureLod(open_a_fine, vec3(at, layer), 0.0) : textureLod(open_a_wide, vec3(at, layer - 64.0), 0.0);
}

vec4 open_lod_b(vec2 uv, float lod) {
	float layer = floor(uv.x);
	vec2 at = vec2(uv.x - layer, uv.y);
	return layer < 64.0 ? textureLod(open_b_fine, vec3(at, layer), 0.0) : textureLod(open_b_wide, vec3(at, layer - 64.0), 0.0);
}

vec4 open_tex_a(vec2 uv) {
	return open_lod_a(uv, 0.0);
}

vec4 open_tex_b(vec2 uv) {
	return open_lod_b(uv, 0.0);
}

// Ni rivière ni lac dans le ruban : la mer, à zéro.
float river_level(float z) {
	return 0.0;
}

// Couvert des arbres au-dessus d'un point, et poids de cette lecture : la carte s'arrête à 96 m du joueur.
vec2 open_shade(vec2 at) {
	return vec2(textureLod(canopy_map, at / OPEN_SHADE, 0.0).r, 1.0 - smoothstep(66.0, 86.0, distance(at, open_eye)));
}

// Les flaques d'une longue pluie : eau libre, bord mouillé (0 à 1 chacun), puis profondeur (0 à 1, pleine à 5 cm).
// `full` : `wx_puddle`. L'eau tient là
// où le sol, à 1,5 m à la ronde, remonte de tous côtés ; un bruit de quelques centimètres y découpe ce que la carte
// (un point tous les 37 cm) ne dit pas. Plus rien passé 5 à 6,5 % de pente, ni au loin. La litière, le sable et le
// pied des arbres boivent. Le sol dessine l'eau, l'herbe s'y couche : un seul calcul, par `puddle_at`.
const float PUDDLE_REACH = 1.5;

vec3 open_puddle(vec2 at, float full, float over, float tracked) {
	float away = distance(at, open_eye);
	if (full <= 0.001 || over <= 0.0 || away > 150.0) {
		return vec3(0.0);
	}
	float east = open_lod_a(map_uv(at + vec2(PUDDLE_REACH, 0.0)), 0.0).x;
	float west = open_lod_a(map_uv(at - vec2(PUDDLE_REACH, 0.0)), 0.0).x;
	float south = open_lod_a(map_uv(at + vec2(0.0, PUDDLE_REACH)), 0.0).x;
	float north = open_lod_a(map_uv(at - vec2(0.0, PUDDLE_REACH)), 0.0).x;
	float fall = length(vec2(east - west, south - north)) / (2.0 * PUDDLE_REACH);
	if (fall > 0.065) {
		return vec3(0.0);
	}
	vec4 here = open_lod_a(map_uv(at), 0.0);
	// Creux sous les quatre points d'autour (m), moins ce que la pente laisse filer.
	float hollow = (east + west + south + north) * 0.25 - here.x - 0.3 * PUDDLE_REACH * fall;
	float grain = open_noise(at, vec2(0.8), vec2(3.0), OPEN_STEP) * 0.50 + open_noise(at, vec2(1.9), vec2(0.0), OPEN_STEP) * 0.35
			+ open_noise(at, vec2(5.3), vec2(11.0), OPEN_STEP) * 0.15;
	float deep = hollow + 0.12 * (grain - 0.5) + 0.02 * tracked - mix(0.055, 0.004, full) - 0.10 * (1.0 - smoothstep(0.0, 0.15, full));
	if (deep < -0.07) {
		return vec3(0.0);
	}
	// De près, des mottes de 4 à 11 cm percent et creusent le bord : ni courbe lisse, ni trait.
	deep += 0.006;
	if (away < 40.0) {
		float clods = open_noise(at, vec2(9.0), vec2(31.0), OPEN_STEP) * 0.6 + open_noise(at, vec2(24.0), vec2(53.0), OPEN_STEP) * 0.4;
		deep += 0.036 * (clods - 0.5) * (1.0 - smoothstep(12.0, 40.0, away));
	}
	vec4 cloak = textureLod(cloak_map, (at + open_home) / OPEN_WORLD_SIZE, 0.0);
	vec4 coast = textureLod(coast_map, (at + open_home) / OPEN_WORLD_SIZE, 0.0);
	vec2 shade = open_shade(at);
	float beach = smoothstep(0.03, 0.12, coast.w) * (1.0 - smoothstep(0.8, 1.4, over / mix(0.55, 2.8, coast.x)));
	float soak = max(max(shade.x * shade.y, cloak.x * 0.8), max(cloak.w * 0.8, beach));
	deep -= 0.10 * soak + 0.10 * smoothstep(0.050, 0.065, fall) + 0.10 * smoothstep(90.0, 150.0, away);
	// Une vasque a déjà son eau.
	deep -= 0.10 * smoothstep(0.0, 0.05, -here.y);
	// Le bord : un halo pâle, puis 5 à 10 cm de boue gorgée, un quart plus sombre que la terre autour.
	float damp = 0.25 * smoothstep(-0.046, -0.026, deep) + 0.75 * smoothstep(-0.028, -0.008, deep);
	// Un film d'abord, qui laisse voir la boue, puis la nappe.
	return vec3(smoothstep(0.0, 0.022, deep), damp, clamp(deep / 0.05, 0.0, 1.0));
}

// Part du sol que l'herbe couvre selon le pays : clairsemée sous les arbres, drue dans les clairières,
// en plaques partout. Double dans `soil.gd` (`_lawn`).
float open_share(vec4 lawn, vec2 shade, float broad, float fine) {
	float share = lawn.x * mix(1.0, mix(2.1, 0.30, shade.x), clamp(lawn.w, 0.0, 1.0) * shade.y);
	share = min(share, 1.0);
	return clamp(share + (broad * 0.62 + fine * 0.38 - 0.5) * 4.4 * min(share, 1.0 - share), 0.0, 1.0);
}

// Autour d'une vasque, la carte porte un nombre négatif à la place de l'humidité (`pools.rs`) : de 0 à -1
// la berge, de plus en plus mouillée ; de -1 à -2 le fond. Rend la part de vase mouillée ; son bord ondule.
float open_pool(float damp, vec3 grain) {
	float near = max(-damp, 0.0);
	return smoothstep(0.0, 0.12, near) * smoothstep(0.12, 0.55, near + grain.z * 0.55 + grain.y * 0.20);
}

// La vase prend la place de la litière, de la mousse et de l'herbe ; roche et cailloux percent encore.
void open_drench(inout float w[5], inout float grass, float pool) {
	w[0] *= 1.0 - pool;
	w[1] *= 1.0 - pool;
	w[3] *= 1.0 - 0.55 * pool;
	w[4] = mix(w[4], 1.2, pool);
	grass *= 1.0 - pool;
}

// L'humidité que lit la teinte de l'herbe : la berge, négative dans la carte, est mouillée et non sèche.
float open_moist(float damp) {
	return damp >= 0.0 ? damp : mix(0.30, 0.75, smoothstep(0.0, 0.5, -damp));
}

// Ce qui pousse encore : de plus en plus rare sur la berge, rien dans l'eau.
float open_dry_land(float damp) {
	return 1.0 - smoothstep(0.05, 0.55, -damp);
}

// Même sens que sur la rive : ni roche, ni grève, ni pente raide ; en plus, le pays. `shade` :
// `open_shade(open_spot)`, que le sol relit pour sa litière.
float open_meadow(vec4 a, vec4 b, float z, vec2 shade) {
	float over = a.x - river_level(z);
	float slope = length(b.xy);
	float share = smoothstep(0.30, 0.95, over + (b.w - 0.5) * 0.7) * (1.0 - a.w) * (1.0 - smoothstep(0.42, 0.72, slope));
	share *= open_dry_land(a.y);
	if (share <= 0.0) {
		return 0.0;
	}
	share *= mix(0.45, 1.0, smoothstep(0.20, 0.38, b.w + a.y * 0.25));
	return share * open_share(open_lawn, shade, open_noise(open_spot, vec2(0.14), vec2(5.0), OPEN_STEP),
			open_noise(open_spot, vec2(0.62), vec2(41.0), OPEN_STEP));
}

float meadow(vec4 a, vec4 b, float z) {
	return open_meadow(a, b, z, open_shade(open_spot));
}

float meadow_dry_zoned(vec4 a, vec4 b, vec2 w, vec2 zones) {
	// Un pays sec reste paille presque partout : le relief n'y reverdit que par exception.
	float sway = (0.45 - open_moist(a.y)) * 0.55 + (b.w - 0.5) * 0.4 + zones.x * 0.7 + zones.y * 0.8;
	return clamp(open_lawn.z + sway * (1.0 - 0.6 * open_lawn.z * open_lawn.z), 0.0, 1.0);
}

// Vers la plage, l'herbe jaunit et rapetisse bien avant de s'arrêter.
vec4 open_parched(vec4 lawn, vec4 coast, float over) {
	float salt = smoothstep(0.03, 0.12, coast.w) * (1.0 - smoothstep(1.0, 2.6, over / mix(0.55, 2.8, coast.x)));
	return vec4(lawn.x, lawn.y * mix(1.0, 0.62, salt), min(lawn.z + 0.55 * salt, 1.0), lawn.w);
}

//# late
// Matières : un ou deux motifs par 1,6 m, pour qu'un pas de recentrage en compte un nombre entier.
float role_scale(int role) {
	float scale = role == 0 ? litter_scale : (role == 4 ? silt_scale : (role == 2 ? 0.33 : 0.62));
	return max(round(scale * 3.2), 1.0) / 3.2;
}

// La laisse de mer : 1, des rubans d'algues et d'herbes marines séchés (la couche du chaume) ; 0, les feuilles
// mortes des bois, comme avant (`--wrack=leaves`).
uniform float open_wrack_reed = 1.0;

// Les couches des rôles 0 (litière, chaume ou laisse), 3 (galets, ou gravier anguleux loin des rives) et 4 (sable,
// ou terre et vase) en ce point. Deux matières qui se partagent un rôle passent de l'une à l'autre sans
// saut de teinte (`open_dye`) ; leur grain se mêle en mouchetures sur toute la transition.
ivec3 open_layers(vec4 soil, vec4 cloak, vec2 cover, vec2 at) {
	float fleck = open_noise(at, vec2(12.0), vec2(17.0), OPEN_STEP) * 0.55
			+ open_noise(at, vec2(40.0), vec2(47.0), OPEN_STEP) * 0.45;
	float pick = 0.05 + 0.9 * fleck;
	float beach = smoothstep(0.0, 0.25, soil.x);
	float wrack = smoothstep(0.0, 0.1, soil.w);
	bool stalks = cover.y * (1.0 - wrack) > (cover.x + cover.y) * (1.0 - pick) || wrack * open_wrack_reed > pick;
	return ivec3(stalks ? 12 : litter_layer,
			beach > pick ? 3 : 10,
			mix(1.0 - cloak.w, soil.z, beach) < pick ? 11 : silt_layer);
}

int open_role(int role, ivec3 picked) {
	return role == 0 ? picked.x : (role == 3 ? picked.y : (role == 4 ? picked.z : role_layer(role)));
}

vec3 open_mean(int layer) {
	return textureLod(layers, vec3(0.5, 0.5, float(layer)), 12.0).rgb;
}

// Teinte d'une matière : le grain de la couche, divisé par sa moyenne, autour de la couleur que donne la
// carte, celle du pays puis celle de la rive. De loin, il ne reste que cette couleur : elle suit donc la
// matière de près. La litière garde la sienne.
vec3 open_dye(int role, vec3 color, vec4 soil, ivec3 picked) {
	if (role == 0) {
		float wrack = smoothstep(0.0, 0.15, soil.w);
		if (picked.x == 12) {
			// Le chaume : doré en pays sec, gris-brun ailleurs, sali par la terre qu'il couvre.
			vec3 straw = mix(vec3(0.120, 0.098, 0.064), vec3(0.235, 0.178, 0.100), smoothstep(0.25, 0.95, open_lawn.z));
			straw = mix(straw, open_earth.rgb, 0.22);
			// La laisse : rubans presque noirs, gris-beige là où le soleil les a blanchis, par paquets.
			float reed = wrack * open_wrack_reed;
			if (reed > 0.0) {
				float faded = smoothstep(0.40, 0.72, open_noise(open_spot, vec2(1.7), vec2(11.0), OPEN_STEP));
				straw = mix(straw, mix(vec3(0.052, 0.042, 0.030), vec3(0.150, 0.128, 0.098), faded), reed);
				wrack -= reed;
			}
			color *= straw / (open_mean(12) * site_soil * litter_tint);
		}
		return color * mix(vec3(1.0), vec3(0.50, 0.50, 0.40), wrack);
	}
	if (role == 1) {
		// Le lichen de la toundra : croûtes pâles, et par taches la mousse rousse et l'arbrisseau ras.
		float pale = clamp(-open_earth.a * 1.6, 0.0, 1.0);
		if (pale <= 0.0) {
			return color;
		}
		float lum = dot(color, vec3(0.2126, 0.7152, 0.0722)) / dot(open_mean(1) * 1.45 * site_moss, vec3(0.2126, 0.7152, 0.0722));
		float kind = open_noise(open_spot, vec2(0.9), vec2(7.0), OPEN_STEP) * 0.6 + open_noise(open_spot, vec2(3.7), vec2(37.0), OPEN_STEP) * 0.4;
		vec3 mat = mix(vec3(0.225, 0.218, 0.165), vec3(0.086, 0.060, 0.038), smoothstep(0.52, 0.72, kind));
		mat = mix(mat, vec3(0.078, 0.080, 0.036), smoothstep(0.42, 0.28, kind));
		return mix(color, mix(1.0, lum, 0.75) * mat, pale);
	}
	if (role == 3) {
		vec3 shore = mix(vec3(0.172, 0.163, 0.148), open_sand.rgb * 0.8, 0.45) * mix(1.0, 0.5, open_sand.a);
		// Dans les terres : la pierre du pays, pâle au maquis, vernie et sombre sur le sable du désert.
		vec3 inland = mix(vec3(0.150, 0.143, 0.132), open_earth.rgb * mix(1.25, 0.50, open_cloak.w), 0.70);
		return color / (open_mean(picked.y) * mix(site_stone, site_silt, 0.5)) * mix(inland, shore, soil.x);
	}
	vec3 mean = open_mean(picked.z) * site_silt * silt_tint;
	return color / mean * mix(open_earth.rgb, mix(open_sand.rgb, vec3(0.098, 0.083, 0.060), soil.z), soil.x);
}

// La vase d'une vasque : des mottes inégales au bord franc, et non les rides du limon. Rend leur hauteur (0 à 1).
float open_clods(vec2 at) {
	float lump = open_noise(at, vec2(2.3), vec2(19.0), OPEN_STEP) * 0.26 + open_noise(at, vec2(8.0), vec2(43.0), OPEN_STEP) * 0.40
			+ open_noise(at, vec2(21.0), vec2(73.0), OPEN_STEP) * 0.34;
	return smoothstep(0.30, 0.70, lump);
}

// Part du fond et de la berge clairs d'une vasque ou d'un lac : 1, ou 0 pour ceux d'avant, presque noirs partout (`--pool-bed=off`).
uniform float open_bed_lit = 1.0;

// Sa teinte avant que l'eau la fonce : un brun terne, à peine teinté par la terre du pays, presque noir au ras de
// l'eau (`damp` = -1) et plus clair vers l'herbe. Une terre déjà sombre fonce deux fois moins : l'eau qui la
// trempe la noircit encore ensuite. `color` : le sol dessous, dont elle garde le grain.
vec3 open_mire(vec3 color, float clod, float damp) {
	const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);
	float land = max(dot(open_earth.rgb, LUMA), 0.001);
	float grain = clamp(dot(color, LUMA) / land, 0.35, 1.70);
	vec3 umber = mix(vec3(1.17, 0.98, 0.80) * land, open_earth.rgb, 0.25);
	float edge = mix(mix(0.45, 0.85, open_bed_lit), 0.45, smoothstep(0.09, 0.24, land));
	return umber * grain * mix(1.10, edge, smoothstep(0.35, 1.0, -damp)) * (0.65 + 0.70 * clod);
}

// Part du fond mat sous l'eau : 1, ou 0 pour le fond d'avant, qui luisait au soleil (`--matte-bed=off`).
uniform float open_bed_matte = 1.0;

// Le fond d'une vasque ou d'un lac, couvert de vase dès qu'il est profond : sans elle, l'eau vue d'en haut n'est qu'une tache
// sur un sable pâle. Une terre sombre, déjà foncée par l'eau, n'en perd qu'un cinquième : plus, l'eau vue d'en
// haut est noire au lieu de laisser voir son fond.
float open_bed(float damp) {
	float pale = smoothstep(0.09, 0.24, dot(open_earth.rgb, vec3(0.2126, 0.7152, 0.0722)));
	float least = mix(0.38, 0.80, open_bed_lit * (1.0 - pale));
	return 1.0 - (1.0 - least) * smoothstep(1.02, 1.70, -damp);
}

// Le pied du pré : là où l'herbe est sèche, la mousse laisse voir chaume et terre.
vec3 open_turf(vec3 moss, float grass) {
	float lum = dot(moss, vec3(0.2126, 0.7152, 0.0722));
	return mix(moss, lum * vec3(1.42, 1.02, 0.52), smoothstep(0.05, 0.5, grass) * smoothstep(0.15, 0.65, open_lawn.z) * 0.85);
}

// La couche de pluie qu'une flaque renvoie : à l'horizon (`a` : part du reflet calculé ici, le reste au moteur), puis au
// zénith. Posé par `weather/open_sky.gd`. Le moteur seul rend le même ciel, plus flou au loin.
uniform vec4 pool_sky_low = vec4(0.0);
uniform vec3 pool_sky_high = vec3(0.0);

// Ce que l'eau renvoie du ciel, et la part de lumière que cela retire au fond (Fresnel, indice de l'eau : 2 % vue
// d'en haut, 26 % à 14 degrés, la moitié à 7). `to_eye` : vers l'œil ; `shade` : `open_shade`.
vec4 open_mirror(vec3 to_eye, vec3 up, vec2 shade) {
	float bare = 1.0 - clamp(dot(up, to_eye), 0.0, 1.0);
	float share = 0.02 + 0.98 * bare * bare * bare * bare * bare;
	vec3 above = mix(pool_sky_low.rgb, pool_sky_high, sqrt(max(reflect(-to_eye, up).y, 0.0)));
	return vec4(above * share * (1.0 - 0.85 * shade.x * shade.y), share);
}

// Dans `fragment`, seul code qui suit : la couche d'un rôle dépend du point.
#define role_layer(role) open_role(role, open_picked)

// Hauteur en un point de la grille, `q` en mètres dans le morceau fin.
float open_point(vec2 q) {
	if (open_tile.w >= 0.0) {
		return texelFetch(open_a_fine, ivec3(min(ivec2(round(q / 0.375)), ivec2(512)), int(open_tile.w)), 0).x;
	}
	return texelFetch(open_a_wide, ivec3(min(ivec2(round((q + open_ring.yz) / 1.5)), ivec2(512)), int(open_ring.x)), 0).x;
}

// La même sur les triangles d'une grille de pas `pitch`, coupés comme ceux du maillage.
float open_facet(vec2 q, float pitch) {
	vec2 c = floor(q / pitch + 0.0001);
	vec2 f = q / pitch - c;
	float right = open_point((c + vec2(1.0, 0.0)) * pitch);
	float down = open_point((c + vec2(0.0, 1.0)) * pitch);
	if (f.x + f.y <= 1.0) {
		float near = open_point(c * pitch);
		return near + (right - near) * f.x + (down - near) * f.y;
	}
	float far = open_point((c + vec2(1.0)) * pitch);
	return far + (down - far) * (1.0 - f.x) + (right - far) * (1.0 - f.y);
}

void vertex() {
	vec2 q = open_tile.xy + VERTEX.xz;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	macro = vec2(open_noise(world.xz, vec2(0.05), vec2(71.0), OPEN_STEP), open_noise(world.xz, vec2(0.0065), vec2(13.0), OPEN_STEP));
	// À l'image d'un recentrage, le moteur rejoue ce code avec l'ancienne place pour ses vecteurs de
	// mouvement : la distance au joueur se lit modulo le pas.
	vec2 away = world.xz - open_eye;
	float far = length(away - OPEN_STEP * round(away / OPEN_STEP));
	float height;
	if (open_tile.z < 0.5) {
		float melt = smoothstep(open_melt.x, open_melt.y, far);
		if (open_tile.w < 0.0) {
			height = open_facet(q, 1.5);
		} else {
			height = open_point(q);
			if (melt > 0.0) {
				height = mix(height, open_facet(q, 1.5), melt);
			}
		}
	} else {
		height = open_point(q);
		float melt = open_tile.z < 1.5 ? smoothstep(open_melt.z, open_melt.w, far) : 0.0;
		if (melt > 0.0) {
			height = mix(height, open_facet(q, 6.0), melt);
		}
	}
	world.y = height - UV2.x;
	world.y += snow_height(world.xz) * (1.0 - snow_patched(world.xz));
	VERTEX.y = world.y;
	open_spot = world.xz;
	open_coast = vec4(0.0);
	open_sand = vec4(0.0);
	open_lawn = vec4(0.0);
	open_earth = vec4(0.0);
	open_cloak = vec4(0.0);
	// Les cartes du pays, vingt lectures : une ombre n'a que faire de la couleur du sol.
	if (!IN_SHADOW_PASS) {
		open_coast = open_wide_read(coast_map, world.xz);
		open_sand = open_wide_read(sand_map, world.xz);
		open_lawn = open_parched(open_wide_read(lawn_map, world.xz), open_coast, height);
		open_earth = open_wide_read(earth_map, world.xz);
		open_cloak = open_wide_read(cloak_map, world.xz);
	}
	vec2 g = open_lod_b(map_uv(world.xz), 0.0).xy;
	NORMAL = normalize(vec3(-g.x, 1.0, -g.y));
}

