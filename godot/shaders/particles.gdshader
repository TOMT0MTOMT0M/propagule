// Particules en suspension, entièrement sur la carte graphique : position, dérive, profondeur.
// Chacune vit dans une « octave » d'échelle : quand la vue recule, elle rapetisse puis s'efface
// pendant qu'une plus grande apparaît. Le champ reste donc plein à tous les paliers.
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform float clock = 0.0;
uniform vec2 screen = vec2(1920.0, 1080.0);
uniform vec2 camera_um = vec2(0.0);
uniform float um_per_px = 0.1;
uniform float octaves = 1.6;
uniform bool current_on = true;
// Couche des débris : flocons organiques, fibres textiles et éclats de plastique usés.
uniform bool debris = false;
// Vestiges : deux ou trois débris humains, bien plus grands (fil synthétique, éclat de verre).
uniform bool vestige = false;
// Reliques en décor, un peu sous le plan : bulles d'oxygène, diatomées, grains de pollen.
uniform bool relics = false;
// Bancs de bâtonnets : COLOR porte la place de chacun dans son banc.
uniform bool rods = false;
uniform float player_px = 140.0; // rayon du joueur à l'écran, au centre

varying flat vec3 v_look; // flou 0..1, opacité, teinte
varying vec2 v_at;
varying flat float v_px;
varying flat vec4 v_debris; // genre, hasard, netteté du bord, angle
varying flat int v_water;

// Hasard en entiers, et les eaux du monde : mêmes fonctions que `backdrop.gdshader`, pour que
// chaque eau ait sa population.
// Hachage : pcg2d de Mark Jarzynski et Marc Olano (MIT, © 2020) : https://github.com/markjarzynski/PCG3D
vec2 hash22(vec2 p) {
	uvec2 v = uvec2(ivec2(floor(p)));
	v = v * 1664525u + 1013904223u;
	v.x += v.y * 1664525u;
	v.y += v.x * 1664525u;
	v ^= v >> 16u;
	v.x += v.y * 1664525u;
	v.y += v.x * 1664525u;
	v ^= v >> 16u;
	return vec2(v) / 4294967295.0;
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(hash22(i).x, hash22(i + vec2(1.0, 0.0)).x, f.x),
			mix(hash22(i + vec2(0.0, 1.0)).x, hash22(i + vec2(1.0, 1.0)).x, f.x), f.y);
}

float water_phase(vec2 at_um) {
	vec2 p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * at_um / 2400.0;
	return (noise(p) + 0.35 * noise(p * 2.3 + 17.0)) * 5.5;
}

// Par eau (lavande, outremer, vert d'eau, rose-mauve, gris perle) : part des grains, des débris,
// des bancs ; parts de flocons et de fibres ; les quatre sortes de reliques.
const float DUST[5] = { 0.75, 0.40, 1.0, 0.60, 0.90 };
const float LITTER[5] = { 0.60, 0.40, 1.0, 0.65, 0.85 };
const float SHOALS[5] = { 0.50, 0.25, 1.0, 0.55, 0.80 };
const vec2 MIXES[5] = { vec2(0.35, 0.60), vec2(0.15, 0.35), vec2(0.72, 0.97), vec2(0.50, 0.90),
		vec2(0.65, 0.78) };
// 0 bulle, 1 diatomée en navette, 2 pollen, 3 diatomée ronde, 4 chaîne, 5 filament cloisonné,
// 6 colonie d'algues, 7 cristaux, 8 spicule.
const int KINDS[20] = {
	3, 0, 8, 1,
	8, 7, 0, 3,
	5, 6, 5, 1,
	2, 6, 0, 2,
	4, 1, 7, 4
};
const float RELIC_PX[9] = { 17.0, 46.0, 21.0, 32.0, 32.0, 88.0, 50.0, 40.0, 56.0 };

void vertex() {
	vec4 seed = INSTANCE_CUSTOM; // hasard x, y, octave ; profondeur -1 (loin) à 1 (devant)
	float view_um = um_per_px * screen.y;
	float level = seed.z - log2(view_um / 100.0) / octaves;
	float turn = floor(level);
	float s = level - turn;
	float zoom = exp2(s * octaves);
	float depth = seed.w;
	float parallax = depth < 0.0 ? 1.0 + depth * 0.65 : 1.0 + depth * 0.8;
	float unit = screen.y / 1080.0;
	// Le tour de grille déborde du cadre de la plus grande taille de la couche : ce qui change
	// d'un tour à l'autre change hors de l'image.
	float reach = rods ? 210.0 : (vestige ? 310.0 : (relics ? 120.0 : (debris ? 125.0 : 45.0)));
	vec2 span = (screen + 2.0 * (reach + 60.0) * unit) * zoom;
	vec2 cell_um = span * um_per_px; // constant dans le monde : zoom * um_per_px ne bouge pas
	vec2 wander = vec2(sin(clock * 0.21 + seed.x * 40.0), cos(clock * 0.17 + seed.y * 40.0)) * 1.6;
	vec2 run = (wander + vec2(0.7, 0.35) * clock - camera_um * parallax) / cell_um;
	vec2 lap;
	float qx = seed.x + turn * 0.37 + run.x;
	lap.x = floor(qx);
	// Le décalage en hauteur ne change qu'avec le tour en largeur, donc hors du cadre.
	float shift = hash22(vec2(lap.x, floor(seed.x * 8192.0) + turn * 31.0)).x;
	float qy = seed.y + turn * 0.71 + shift + run.y;
	lap.y = floor(qy);
	vec2 center = screen * 0.5 + (vec2(qx, qy) - lap - 0.5) * span;
	// Qui passe à ce tour-ci : retiré à neuf à chaque tour.
	vec2 key = floor(seed.xy * 8192.0) + lap * vec2(131.0, 197.0) + turn * vec2(1013.0, 379.0);
	vec4 roll = vec4(hash22(key), hash22(key + vec2(9173.0, 3251.0)));
	// L'eau est lue là où la caméra se trouvait quand la particule passait au centre.
	vec2 home = cell_um * (vec2(seed.x, seed.y + shift) + turn * vec2(0.37, 0.71) - lap - 0.5)
			/ parallax;
	int water = int(floor(water_phase(home) + roll.w)) % 5;
	bool present = true;
	if (current_on) {
		// Méandres du courant : les particules voisines dérivent ensemble.
		vec2 at_um = ((center - screen * 0.5) * um_per_px + camera_um * parallax) / 100.0;
		center += screen.y * 0.035 * vec2(
				sin(at_um.y * 3.1 + clock * 0.33) + 0.5 * sin(at_um.x * 4.3 - clock * 0.21),
				cos(at_um.x * 2.7 - clock * 0.27) + 0.5 * cos(at_um.y * 5.1 + clock * 0.24));
	}
	// Agitation brownienne : les grains de l'eau ne tiennent pas en place.
	center += screen.y / 1080.0 * 2.2 * vec2(
			sin(clock * (4.0 + 3.0 * seed.x) + seed.y * 80.0),
			cos(clock * (3.4 + 3.0 * seed.y) + seed.x * 70.0));
	// La mise au point respire : les plans hors foyer s'adoucissent puis se reprennent.
	float blur = clamp(abs(depth) * (1.0 + 0.18 * sin(clock * 0.37)), 0.0, 1.0);
	float grain = 0.6 + 1.1 * roll.x;
	float size = (1.5 * grain * zoom + 30.0 * blur * blur * (0.4 + 0.5 * zoom)) * screen.y / 1080.0;
	v_px = size;
	v_at = VERTEX * 1.3;
	VERTEX = center + VERTEX * 1.3 * size;
	float fade = smoothstep(0.0, 0.2, s) * (1.0 - smoothstep(0.8, 1.0, s));
	v_look = vec3(blur, fade / (1.0 + 11.0 * blur), fract(seed.x * 91.0));
	v_water = water;
	v_debris = vec4(0.0);
	if (rods) {
		vec4 member = COLOR;
		present = roll.y < SHOALS[water];
		float wide = unit * zoom;
		float turning = clock * (0.10 + 0.20 * roll.x) * (roll.z > 0.5 ? 1.0 : -1.0)
				+ roll.z * TAU;
		vec2 place = member.xy - 0.5;
		place = mat2(vec2(cos(turning), sin(turning)), vec2(-sin(turning), cos(turning))) * place;
		vec2 at = center + place * vec2(130.0 + 80.0 * roll.x, 70.0 + 60.0 * roll.z) * wide;
		at += 4.0 * wide * vec2(sin(clock * 5.0 + member.z * 40.0), cos(clock * 4.3 + member.z * 60.0));
		// Au passage du joueur, le banc s'écarte et tourbillonne.
		vec2 gap = at - screen * 0.5;
		float near = 1.0 - smoothstep(player_px, player_px * 3.0, length(gap));
		float swirl = near * 1.1;
		gap = mat2(vec2(cos(swirl), sin(swirl)), vec2(-sin(swirl), cos(swirl))) * gap;
		at = screen * 0.5 + gap + normalize(gap + 1e-3) * near * player_px * 0.55;
		float a = turning + 1.57 + (member.z - 0.5) * 1.4 + 0.25 * sin(clock * 2.0 + member.z * 30.0);
		a = mix(a, atan(gap.y, gap.x) + 1.57, near);
		size = (5.5 + 3.5 * member.w) * wide * (0.75 + 0.5 * roll.z);
		v_at *= vec2(1.0, 0.42);
		v_px = size;
		VERTEX = at + mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * v_at * size;
		v_look = vec3(blur, 0.42 * fade / (1.0 + 2.5 * blur), member.z);
	} else if (relics) {
		int slot = min(int(roll.x * 4.0), 3);
		int kind = KINDS[water * 4 + slot];
		float luck = roll.y;
		present = roll.z < 0.80;
		size = RELIC_PX[kind] * (0.55 + 0.75 * luck) * zoom * unit;
		float a = fract(luck * 7.31 + roll.x * 3.0) * TAU + clock * (luck - 0.5) * 0.10;
		v_px = size;
		VERTEX = center + mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * v_at * size;
		// Tout près, le débris sort du plan net et pâlit : jamais pris pour un objet du jeu.
		float close = smoothstep(55.0, 130.0, size / unit);
		v_look = vec3(blur, fade * mix(0.72, 0.30, smoothstep(0.0, 0.6, blur)) * (1.0 - 0.62 * close), v_look.z);
		v_debris = vec4(float(kind), luck, (1.8 + 9.0 * blur * blur + 5.0 * close) / size, a);
	} else if (debris) {
		float pick = roll.x;
		float luck = roll.y;
		present = vestige || roll.z < LITTER[water];
		float kind = pick < MIXES[water].x ? 0.0 : (pick < MIXES[water].y ? 1.0 : 2.0);
		if (vestige) {
			kind = INSTANCE_ID % 2 == 0 ? 1.0 : 2.0;
		}
		float base = kind < 0.5 ? 9.0 : (kind < 1.5 ? 62.0 : 8.5);
		size = base * (0.6 + 0.8 * luck) * zoom * screen.y / 1080.0 * (vestige ? 2.5 : 1.0);
		float a = fract(luck * 6.7 + pick * 3.0) * TAU + clock * (luck - 0.5) * 0.12;
		v_at = v_at * vec2(1.0, kind > 0.5 && kind < 1.5 ? 0.40 : 1.0);
		v_px = size;
		VERTEX = center + mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * v_at * size;
		v_look = vec3(blur, fade * mix(0.85, 0.22, smoothstep(0.0, 0.7, blur)), v_look.z);
		v_debris = vec4(kind, luck, (1.0 + 13.0 * blur * blur) / size, a);
	} else {
		present = roll.y < DUST[water];
	}
	if (!present) {
		VERTEX = vec2(-100.0);
	}
}

// Flocons et grains prennent un peu la couleur de leur eau.
const vec3 FLAKES[5] = { vec3(0.95, 0.85, 1.35), vec3(0.70, 0.95, 1.45), vec3(0.95, 1.20, 0.90),
		vec3(1.25, 0.80, 1.20), vec3(1.20, 1.00, 0.85) };
const vec3 MOTES[5] = { vec3(0.20, 0.15, 0.30), vec3(0.08, 0.17, 0.32), vec3(0.10, 0.25, 0.15),
		vec3(0.28, 0.13, 0.24), vec3(0.24, 0.19, 0.13) };

vec4 organic_flake(vec2 at, float luck, float soft) {
	float a = atan(at.y, at.x);
	float edge = 0.78 + 0.16 * sin(3.0 * a + luck * 30.0) + 0.09 * sin(7.0 * a - luck * 50.0)
			+ 0.05 * sin(13.0 * a + luck * 80.0);
	float body = 1.0 - smoothstep(edge - soft - 0.08, edge + soft, length(at));
	vec2 q = at * 5.0 + luck * 20.0;
	float lumps = 0.5 + 0.5 * sin(q.x + 1.7 * sin(q.y * 1.3)) * sin(q.y * 1.4 + 1.3 * sin(q.x * 0.9));
	float cover = body * (0.22 + 0.42 * lumps);
	return vec4(mix(vec3(0.24, 0.19, 0.11), vec3(0.17, 0.20, 0.13), luck) * cover, cover);
}

// Fibre textile : un fil translucide, donc deux bords sombres et une âme claire.
vec4 fibre(vec2 at, float luck, float soft, float px, vec3 dye, float time) {
	float p1 = luck * 30.0 + time * 0.11;
	float mid = 0.16 * sin(2.3 * at.x + p1) + 0.07 * sin(5.2 * at.x - p1 * 1.7);
	float slope = 0.37 * cos(2.3 * at.x + p1) + 0.36 * cos(5.2 * at.x - p1 * 1.7);
	float d = abs(at.y - mid) / sqrt(1.0 + slope * slope);
	float width = 1.3 / px * (1.0 + luck);
	float ends = 1.0 - smoothstep(0.97 - soft, 1.0 + soft, abs(at.x));
	float body = (1.0 - smoothstep(width - soft * 0.5, width + soft, d)) * ends;
	body *= min(1.0, width / soft + 0.15);
	float core = 1.0 - smoothstep(0.0, width * 0.8 + soft * 0.4, d);
	return vec4(dye * (0.36 + 0.30 * core) * body, body * 0.55) * 0.75;
}

// Éclat de plastique : polygone plat à arêtes vives, à peine teinté.
vec4 shard(vec2 at, float luck, float soft, vec3 dye, float turned) {
	float d = -1.0;
	vec2 facing = vec2(0.0);
	for (int k = 0; k < 5; k++) {
		float a = (float(k) + 0.55 * sin(luck * 90.0 + float(k) * 2.4)) * TAU / 5.0;
		vec2 n = vec2(cos(a), sin(a));
		float side = dot(at, n) - (0.62 + 0.24 * sin(luck * 70.0 + float(k) * 3.1));
		if (side > d) {
			d = side;
			facing = n;
		}
	}
	float body = 1.0 - smoothstep(-soft, soft, d);
	float edge = body * exp(-pow((d + 0.09) / (0.07 + soft), 2.0));
	float c = cos(turned);
	float s = sin(turned);
	float lit = dot(facing, vec2(-0.72 * c - 0.69 * s, 0.72 * s - 0.69 * c));
	float cover = body * 0.26 + edge * (0.35 - 0.20 * lit);
	return vec4(dye * cover * 0.75 + vec3(0.9) * edge * max(lit, 0.0) * 0.55, cover);
}

// Bulle de gaz : au microscope, une paroi presque noire et un coeur qui concentre la lampe.
vec4 bubble(vec2 at, float soft) {
	float d = length(at);
	float body = 1.0 - smoothstep(0.95 - soft, 0.95 + soft, d);
	float wall = body * smoothstep(0.55 - soft, 0.80, d);
	float heart = body * exp(-pow(length(at - vec2(0.10, 0.10)) / 0.26, 2.0));
	float inner = exp(-pow((d - 0.48) / (0.04 + soft), 2.0)) * body;
	float cover = wall * 0.85 + body * 0.06 + inner * 0.18;
	return vec4(vec3(0.07, 0.14, 0.17) * cover + vec3(0.95, 0.98, 0.92) * heart * 0.8, cover);
}

// Diatomée : frustule de silice en navette, fente centrale, stries fines, deux plastes.
vec4 diatom(vec2 at, float soft) {
	float half_width = 0.30 * (1.0 - pow(min(abs(at.x), 1.0), 2.0));
	float d = abs(at.y) - half_width;
	float body = (1.0 - smoothstep(-soft, soft, d)) * step(abs(at.x), 1.0);
	float wall = exp(-pow((d + 0.02) / (0.025 + soft), 2.0)) * step(abs(at.x), 0.99);
	float striae = body * smoothstep(0.4, 0.9, sin(at.x * 52.0)) * smoothstep(0.05, 0.14, abs(at.y))
			* (1.0 - smoothstep(0.03, 0.09, soft));
	float slit = body * exp(-pow(at.y / (0.018 + soft), 2.0)) * smoothstep(0.08, 0.16, abs(at.x));
	float plast = body * exp(-pow((abs(at.x) - 0.42) / 0.24, 2.0) - pow(at.y / 0.13, 2.0));
	float cover = min(body * 0.14 + wall * 0.75 + striae * 0.30 + slit * 0.5 + plast * 0.4, 1.0);
	vec3 tone = mix(vec3(0.16, 0.24, 0.20), vec3(0.28, 0.33, 0.16), clamp(plast * 2.0, 0.0, 1.0));
	return vec4(tone * cover + vec3(0.9, 0.94, 0.9) * body * exp(-pow((d + 0.07) / 0.03, 2.0)) * 0.3, cover);
}

// Grain de pollen : exine épaisse hérissée de pointes, pores ronds.
vec4 pollen(vec2 at, float luck, float soft) {
	float a = atan(at.y, at.x);
	float spikes = pow(abs(sin(a * (8.0 + floor(luck * 5.0)))), 6.0);
	float d = length(at) - 0.68 - 0.09 * spikes;
	float body = 1.0 - smoothstep(-soft, soft, d);
	float wall = body * smoothstep(-0.24, -0.08, d);
	float pores = 0.0;
	for (int k = 0; k < 3; k++) {
		float b = float(k) * 2.1 + luck * 30.0;
		pores += exp(-pow((length(at - vec2(cos(b), sin(b)) * 0.34) - 0.11) / (0.03 + soft), 2.0));
	}
	float grain = 0.5 + 0.5 * sin(at.x * 23.0 + sin(at.y * 17.0)) * sin(at.y * 21.0);
	float cover = min(body * (0.22 + 0.16 * grain) + wall * 0.55 + pores * body * 0.3, 1.0);
	float shine = body * exp(-dot(at + vec2(0.18), at + vec2(0.18)) * 9.0);
	return vec4(vec3(0.34, 0.30, 0.22) * cover + vec3(0.92, 0.93, 0.86) * shine * 0.3, cover);
}

// Diatomée ronde : couvercle de verre, couronne, stries rayonnantes et aréoles.
vec4 wheel(vec2 at, float luck, float soft) {
	float d = length(at);
	float a = atan(at.y, at.x);
	float body = 1.0 - smoothstep(0.90 - soft, 0.90 + soft, d);
	float rim = exp(-pow((d - 0.86) / (0.035 + soft), 2.0));
	float inner = exp(-pow((d - 0.36) / (0.025 + soft), 2.0));
	float crisp = 1.0 - smoothstep(0.03, 0.09, soft);
	float spokes = body * smoothstep(0.40, 0.55, d) * (1.0 - smoothstep(0.72, 0.82, d))
			* smoothstep(0.3, 0.9, sin(a * (22.0 + floor(luck * 10.0)))) * crisp;
	float dots = (1.0 - smoothstep(0.25, 0.55, length(fract(at * 7.0) - 0.5)))
			* (1.0 - smoothstep(0.26, 0.34, d)) * crisp;
	float cover = min(body * 0.13 + rim * 0.65 + inner * 0.30 + spokes * 0.34 + dots * 0.32, 1.0);
	float shine = body * exp(-dot(at + vec2(0.34), at + vec2(0.34)) * 7.0);
	return vec4(vec3(0.19, 0.24, 0.34) * cover + vec3(0.92, 0.94, 0.98) * shine * 0.30, cover);
}

// Chaîne de diatomées : des frustules accolés côte à côte, un peu de travers.
vec4 chain(vec2 at, float luck, float soft) {
	float x = at.x * 4.2;
	float n = clamp(floor(x + 4.0), 0.0, 7.0);
	float u = x + 4.0 - n - 0.5;
	float y = at.y - 0.07 * sin(n * 1.7 + luck * 20.0) - 0.10 * sin(at.x * 2.0 + luck * 9.0);
	float tall = 0.34 + 0.05 * sin(n * 5.3 + luck * 40.0);
	vec2 q = abs(vec2(u / 4.2, y)) - vec2(0.040, tall - 0.07);
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.072;
	float body = (1.0 - smoothstep(-soft, soft, d)) * (1.0 - smoothstep(0.92, 0.96, abs(at.x)));
	float wall = body * exp(-pow((d + 0.02) / (0.02 + soft), 2.0));
	float plast = body * exp(-pow(u / 0.22, 2.0) - pow((abs(y) - tall * 0.45) / 0.12, 2.0));
	float cover = min(body * 0.12 + wall * 0.45 + plast * 0.34, 1.0);
	return vec4(mix(vec3(0.24, 0.30, 0.34), vec3(0.27, 0.36, 0.22), clamp(plast * 2.0, 0.0, 1.0))
			* cover, cover) * 0.85;
}

// Filament vert cloisonné : une file de cellules pâles, chacune avec son plaste en ruban.
vec4 strand(vec2 at, float luck, float soft) {
	float p = luck * 30.0;
	float mid = 0.14 * sin(2.1 * at.x + p) + 0.05 * sin(4.7 * at.x - p);
	float slope = 0.29 * cos(2.1 * at.x + p) + 0.24 * cos(4.7 * at.x - p);
	float away = (at.y - mid) / sqrt(1.0 + slope * slope);
	float cell = fract(at.x * 5.5 + luck * 7.0) - 0.5;
	float width = 0.085 * (1.0 - 0.16 * smoothstep(0.30, 0.50, abs(cell)));
	float d = max(abs(away) - width, abs(at.x) - 0.98);
	float body = 1.0 - smoothstep(-soft, soft, d);
	float wall = body * exp(-pow((d + 0.012) / (0.014 + soft), 2.0));
	float septum = body * exp(-pow((abs(cell) - 0.5) / (0.05 + soft * 4.0), 2.0));
	float band = body * exp(-pow((away - 0.04 * sin(cell * 9.0 + p)) / (0.03 + soft), 2.0));
	float cover = min(body * 0.22 + wall * 0.50 + septum * 0.45 + band * 0.34, 1.0);
	return vec4(vec3(0.17, 0.31, 0.24) * cover, cover) * 0.9;
}

// Colonie d'algues : une sphère de gelée semée de petites cellules, serrées vers le bord.
vec4 colony(vec2 at, float luck, float soft) {
	float d = length(at);
	float body = 1.0 - smoothstep(0.92 - soft, 0.92 + soft, d);
	// La grille s'élargit au centre, comme des points posés sur une boule.
	vec2 q = at * (4.6 + 2.4 * d * d) + luck * 19.0;
	vec2 i = floor(q);
	vec2 f = q - i - 0.5 - (hash22(i) - 0.5) * 0.4;
	float bead = (1.0 - smoothstep(0.20, 0.30 + soft * 6.0, length(f))) * body;
	float skin = exp(-pow((d - 0.90) / (0.025 + soft), 2.0));
	float cover = min(body * 0.10 + bead * (0.34 + 0.24 * d) + skin * 0.34, 1.0);
	float shine = body * exp(-dot(at + vec2(0.36), at + vec2(0.36)) * 8.0);
	return vec4(vec3(0.16, 0.32, 0.28) * cover + vec3(0.9, 0.97, 0.94) * shine * 0.25, cover);
}

// Cristaux : trois prismes à pans, un pan éclairé, un pan dans l'ombre.
vec4 crystals(vec2 at, float luck, float soft) {
	vec4 made = vec4(0.0);
	for (int k = 0; k < 3; k++) {
		float f = float(k);
		float a = luck * 20.0 + f * 1.25;
		vec2 v = at - vec2(cos(f * 2.3 + luck * 9.0), sin(f * 2.3 + luck * 9.0)) * 0.22;
		v = mat2(vec2(cos(a), -sin(a)), vec2(sin(a), cos(a))) * v;
		float len = 0.62 - 0.13 * f;
		float wide = 0.17 - 0.025 * f;
		float d = max(abs(v.y) - wide, (abs(v.x) - len) * 0.6 + abs(v.y) * 0.8);
		float body = 1.0 - smoothstep(-soft, soft, d);
		float edge = body * exp(-pow((d + 0.015) / (0.018 + soft), 2.0));
		float ridge = body * exp(-pow(v.y / (0.012 + soft), 2.0));
		float lit = step(0.0, v.y);
		float cover = min(body * (0.20 + 0.20 * (1.0 - lit)) + edge * 0.55 + ridge * 0.25, 1.0);
		vec3 tone = vec3(0.29, 0.33, 0.39) * cover + vec3(0.88, 0.90, 1.0) * body * lit * 0.22;
		made = made * (1.0 - cover) + vec4(tone, cover);
	}
	return made * 0.75;
}

// Spicule d'éponge : trois aiguilles de verre soudées, avec leur canal au milieu.
vec4 spicule(vec2 at, float luck, float soft) {
	float cover = 0.0;
	float core = 0.0;
	for (int k = 0; k < 3; k++) {
		float a = float(k) * TAU / 3.0 + 0.3 * sin(luck * 50.0 + float(k) * 4.0);
		vec2 way = vec2(cos(a), sin(a));
		float len = k == 0 ? 0.96 : 0.45 + 0.30 * fract(luck * (3.0 + float(k)));
		float along = clamp(dot(at, way), 0.0, len);
		float d = length(at - way * along) - 0.055 * (1.0 - along / len);
		float body = (1.0 - smoothstep(-soft, soft, d)) * (1.0 - smoothstep(len * 0.9, len, along));
		cover = max(cover, body);
		core = max(core, exp(-pow(length(at - way * along) / (0.010 + soft * 0.6), 2.0))
				* (1.0 - smoothstep(len * 0.6, len * 0.9, along)));
	}
	float a = cover * (0.62 - 0.30 * core);
	return vec4(vec3(0.21, 0.26, 0.38) * a + vec3(0.9, 0.95, 1.0) * core * cover * 0.30, a);
}

void fragment() {
	if (relics) {
		float soft = v_debris.z;
		float luck = v_debris.y;
		vec4 made;
		switch (int(v_debris.x + 0.5)) {
			case 0: made = bubble(v_at, soft); break;
			case 1: made = diatom(v_at, soft); break;
			case 2: made = pollen(v_at, luck, soft); break;
			case 3: made = wheel(v_at, luck, soft); break;
			case 4: made = chain(v_at, luck, soft); break;
			case 5: made = strand(v_at, luck, soft); break;
			case 6: made = colony(v_at, luck, soft); break;
			case 7: made = crystals(v_at, luck, soft); break;
			default: made = spicule(v_at, luck, soft); break;
		}
		COLOR = made * v_look.y;
	} else if (rods) {
		float soft = 1.2 / v_px + 0.25 * v_look.x;
		float d = length(vec2(max(abs(v_at.x) - 0.75, 0.0), v_at.y)) - 0.27;
		float body = 1.0 - smoothstep(-soft, soft, d);
		float wall = body * exp(-pow((d + 0.07) / (0.08 + soft * 0.5), 2.0));
		float a = body * 0.24 + wall * 0.55;
		vec3 core = vec3(0.86, 0.95, 0.84) * body * (1.0 - smoothstep(-0.20, -0.02, d)) * 0.34;
		COLOR = vec4(vec3(0.10, 0.20, 0.19) * a + core, a) * v_look.y;
	} else if (debris) {
		float luck = v_debris.y;
		float soft = v_debris.z;
		// Teintures passées par les siècles : bleu, rose, blanc laiteux.
		float hue = fract(luck * 11.0);
		vec3 dye = hue < 0.45 ? vec3(0.33, 0.45, 0.55)
				: (hue < 0.70 ? vec3(0.46, 0.38, 0.52) : vec3(0.66, 0.70, 0.70));
		if (vestige) {
			// Verre roulé vert bouteille, fil bleu passé.
			dye = v_debris.x < 1.5 ? vec3(0.22, 0.42, 0.62) : vec3(0.30, 0.56, 0.42);
		}
		vec4 made;
		if (v_debris.x < 0.5) {
			made = organic_flake(v_at, luck, soft);
			made.rgb *= FLAKES[v_water];
		} else if (v_debris.x < 1.5) {
			made = fibre(v_at, luck, soft, v_px, dye, clock);
		} else {
			made = shard(v_at, luck, soft, dye, v_debris.w);
			if (vestige) {
				// Éclat colonisé : un voile vert par plaques, et des bactéries posées dessus.
				float inside = smoothstep(0.02, 0.2, made.a);
				float patch = smoothstep(0.05, 0.6, sin(v_at.x * 4.3 + luck * 20.0)
						* sin(v_at.y * 5.1 - luck * 9.0) + 0.3 * sin(v_at.x * 11.0 + v_at.y * 7.0));
				vec2 cell = fract(v_at * 6.0 + 0.3 * sin(v_at.yx * 9.0)) - 0.5;
				float bug = (1.0 - smoothstep(0.10, 0.26, length(cell * vec2(1.0, 2.0)))) * patch;
				float film = inside * min(patch * 0.55 + bug * 0.6, 1.0);
				made = made * (1.0 - film) + vec4(mix(vec3(0.16, 0.34, 0.16), vec3(0.08, 0.16, 0.10), bug), 1.0) * film;
			}
		}
		COLOR = made * v_look.y;
	} else {
		float d = length(v_at);
		float edge = max(1.4 / v_px, 0.10 + 0.25 * v_look.x);
		float disc = 1.0 - smoothstep(1.0 - edge, 1.0 + edge * 0.4, d);
		// Hors foyer, un grain devient un disque pâle cerclé ; au foyer, un point sombre à coeur clair.
		float ring = exp(-pow((d - 0.80) / 0.16, 2.0));
		float dark = disc * mix(0.75, 0.42, v_look.x) + ring * 0.25;
		float bright = disc * mix(exp(-d * d * 7.0) * 0.8, 0.30, smoothstep(0.0, 0.5, v_look.x));
		vec3 warm = mix(vec3(0.10, 0.17, 0.17), MOTES[v_water], v_look.z);
		float a = clamp(dark, 0.0, 1.0);
		COLOR = vec4(warm * a + vec3(0.95, 0.97, 0.86) * bright, a) * v_look.y * 0.7;
	}
}
