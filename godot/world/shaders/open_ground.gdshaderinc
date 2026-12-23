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

//# late
// Matières : un ou deux motifs par 1,6 m, pour qu'un pas de recentrage en compte un nombre entier.
float role_scale(int role) {
	float scale = role == 0 ? litter_scale : (role == 4 ? silt_scale : (role == 2 ? 0.33 : 0.62));
	return max(round(scale * 3.2), 1.0) / 3.2;
}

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
	vec2 g = open_lod_b(map_uv(world.xz), 0.0).xy;
	NORMAL = normalize(vec3(-g.x, 1.0, -g.y));
}

