// Peau, première moitié : réglages, fonctions et `vertex`, communs à `skin` (le jeu) et à
// `skin_build` (`SKIN_BUILD` : la construction dans l'éditeur, seule à avoir un `discard`).
// Le contenu de `fragment` est dans `skin_pixel.gdshaderinc`.
// Peau procédurale d'une créature générée. Tout part de la position de repos (CUSTOM0) et de
// quatre attributs cuits par sommet (CUSTOM1) : motif de réaction-diffusion, dos-ventre,
// finesse des tissus, courbure. Longueurs en mètres de créature.

#include "organic.gdshaderinc"
#ifdef SKIN_BITTEN
#include "bite.gdshaderinc"
varying vec3 whole; // la peau d'avant les bouchées, au repos
varying vec3 whole_n; // sa normale, corps posé
// Une carte graphique ne passe que 32 `varying` du sommet au pixel : ces quatre-là voyagent ensemble.
varying vec4 wound_at;
#define bite_sunk wound_at.x // de combien ce point est descendu dans une plaie
#define lean_here wound_at.y // de combien il a maigri
#define open_edge wound_at.z // le bord de la peau partie d'un seul tenant : `open_at`
varying vec4 open_told;
varying vec3 open_axis;
varying vec3 open_grain; // sens de l'os, au repos
#define open_size wound_at.w // de la peau à l'axe du tronc
#endif

uniform float unit_scale = 1.0; // mètres de créature -> unités de scène

group_uniforms pigment;
uniform vec3 color_base : source_color = vec3(0.10, 0.08, 0.06);
uniform vec3 color_mark : source_color = vec3(0.60, 0.42, 0.18);
uniform vec3 color_edge : source_color = vec3(0.03, 0.02, 0.02);
uniform vec3 color_belly : source_color = vec3(0.70, 0.58, 0.48);
uniform float mark_level = 0.5;
uniform float mark_soft = 0.08;
uniform float mark_amount = 1.0;
uniform float edge_amount = 0.6;
uniform float belly_level = 0.32;
uniform float belly_soft = 0.16;
uniform float back_shade = 0.0; // de combien le dos est plus sombre que le flanc
uniform float mottle = 0.35;
uniform float freckles = 0.0;
uniform float mosaic = 0.0; // 1 = une couleur par écaille
// Zones vives des animaux réels (gorge, bas des flancs) : nulles, la peau d'origine.
uniform vec3 color_flush : source_color = vec3(0.0);
uniform float flush_zone = 0.0;

group_uniforms relief;
uniform float fold_size = 0.05;
uniform float fold_depth = 0.0;
uniform float fold_across = 2.0; // > 1 : plis en travers du corps
uniform float plate_size = 0.01;
uniform float head_plates = 1.0; // taille des écailles de la tête, celle du corps valant 1
uniform vec2 nape = vec2(0.0); // z de la nuque au repos, longueur du crâne (0 : pas de tête)
uniform float plate_depth = 0.1; // fraction de la taille
uniform float plate_edge = 0.25;
uniform float plate_tilt = 0.0; // recouvrement des écailles vers la queue
uniform float plate_jitter = 0.9;
uniform float micro_ratio = 4.3;
uniform float micro_depth = 0.08;
uniform float wart_size = 0.02;
uniform float wart_depth = 0.0;
uniform float wart_density = 0.3;

group_uniforms cuticle; // arthropodes (`cuticle.gd`) ; à zéro, rien ne change
uniform float cuticle = 0.0; // 1 : ni écailles ni pavage, des coupures aux seuls segments
uniform float cuticle_grain = 0.0;
uniform float hatch = 0.0; // ponctuation et microrayures
uniform vec3 color_cuff : source_color = vec3(0.0); // liseré au bord des articles
uniform int plate_mark = 0; // sur chaque segment : 1 bande, 2 tache au milieu du dos, 3 deux taches
uniform vec4 shell[80]; // par os : arceaux, coupure au début, à la fin, genre (-1 dos, 1 queue, 0 membre)
uniform vec4 span[80]; // par os : abscisse du début, de la fin, largeur de la coupure à chacun
uniform int host[80]; // os dont la peau suit les coupures : lui-même, ou le tronc pour une hanche soudée
uniform float elytra = -1e9; // avancée où finissent les élytres, au repos
uniform float folium = -1e9; // avancée où finit l'abdomen d'une araignée, au repos

group_uniforms armour; // cuirasse d'un tatou ou d'une tortue (`cuticle.gd`) ; à zéro, rien ne change
uniform int armour = 0; // 1 : deux boucliers et des bandes ; 2 : écussons alignés sur le dos
uniform vec4 hull; // au repos : avancée de l'arrière et de l'avant de la coque, hauteur de son axe, son bord
uniform vec4 dome; // demi-largeur, hauteur au-dessus de l'axe, écailles sur un tour, longueur d'une rangée
uniform vec4 bands; // avancée où commencent et finissent les bandes, leur nombre, relief
uniform vec4 naked; // avancée de la nuque, abscisse où la patte s'écaille, anneau de queue
uniform float bare_row = 0.0; // ventre nu d'un tatou : écart de deux rangées de verrues, en mètres ; 0 : rien

group_uniforms coat; // pelage (`fur.gd`) ; à zéro, rien ne change
uniform float fur = 0.0; // 1 : du poil couché à la place des écailles et du grain
uniform vec4 nap[80]; // par os : sens du poil au repos, sa longueur en mètres

group_uniforms surface;
uniform float dry_roughness = 0.7;
uniform float wetness = 0.0;
uniform float bead_size = 0.0; // gouttes d'eau, 0 = aucune
uniform float sheen = 0.0; // reflet structurel des écailles
uniform float scatter = 0.5;
uniform vec3 blood : source_color = vec3(0.75, 0.22, 0.14);
uniform float translucency = 0.5;
uniform vec3 dust_color : source_color = vec3(0.45, 0.36, 0.27);
uniform float dust = 0.0;
uniform float mud_height = 0.0; // hauteur de boue séchée, position posée

group_uniforms heritage; // tout à zéro : la peau d'origine
uniform float lichen = 0.0; // croûte symbiotique sur le dos
uniform float lichen_size = 0.09;
uniform vec3 lichen_color : source_color = vec3(0.36, 0.42, 0.26);
uniform vec3 lichen_dark : source_color = vec3(0.10, 0.15, 0.07);
uniform float lichen_glow = 0.0; // spores pâles, visibles à la brune
uniform float scars = 0.0;
uniform float scar_size = 0.20;
uniform float innards = 0.0; // organes vus au travers des flancs
uniform float face_mask = 0.0; // face nue, couleur d'os
uniform vec3 mask_color : source_color = vec3(0.55, 0.50, 0.42);
uniform float glow = 0.0; // points lumineux des flancs
uniform float glow_size = 0.07;
uniform vec3 glow_color : source_color = vec3(0.2, 0.9, 0.7);

#ifdef SKIN_BUILD
group_uniforms build; // construction dans l'éditeur ; les défauts ne changent rien
uniform float build_front = 2.0; // la membrane gagne du ventre (0) au dos (1) ; 1,5 et plus : finie
uniform float build_reveal = 1.0; // le motif s'étale depuis les foyers ; 1 : partout
uniform vec3 build_foci[5]; // foyers, au repos
uniform float build_span = 1.0; // longueur du corps, mètres
#endif

group_uniforms face;
uniform vec4 orbits[8]; // chaque œil : centre au repos, rayon
uniform int orbit_count = 0;
// Les paupières : le capuchon que `coat.rs::eyelid` cuit autour de chaque œil glisse jusqu'à sa ligne. C'est la
// peau même qui se ferme, avec sa teinte, son poil et ses écailles. Même rang que `orbits`, mesures en rayons.
uniform bool lids_move = false; // faux tant que tous les yeux sont ouverts : rien n'est calculé
uniform vec4 lid_up[8]; // le haut de l'œil au repos ; w : 0 ouvert, 1 fermé
uniform vec3 lid_out[8]; // où il regarde, au repos
uniform vec3 lid_up_now[8]; // les deux mêmes, tels que l'os les porte
uniform vec3 lid_out_now[8];
uniform vec4 mouth = vec4(0.0); // z du museau, y de la fente, longueur, pente
uniform float sculpted = 0.0; // 1 : une tête de la faune, dont la fente et les lèvres sont dans le maillage
uniform vec2 smile = vec2(0.0, 1.0); // ce que la fente entière descend en son milieu, en part de sa longueur (0 : droite) ; part ouverte
uniform float lip_ahead = 0.55; // de combien la fente peinte dépasse la lèvre, en longueurs de bouche ; 0 : trompe ou bec
uniform vec4 muzzle = vec4(0.0); // truffe d'une tête à poil : place, rayon (0 : aucune)
uniform vec4 nostril = vec4(0.0); // position (|x|, y, z), rayon
uniform vec4 siphon = vec4(0.0); // bout de l'avant : centre au repos, rayon ; remplace la gueule

// Repas : nuls hors repas. `jaw` : ouverture (rad) et décalage de côté (m) autour de la charnière,
// donnée posée ; `gulp` : centre au repos de la gorgée et hauteur du renflement (m).
uniform vec2 jaw = vec2(0.0);
uniform int jaw_bone = -1;
uniform vec3 jaw_hinge = vec3(0.0);
uniform vec3 jaw_axis = vec3(1.0, 0.0, 0.0);
uniform vec4 gulp = vec4(0.0);
uniform vec4 gulp_axis = vec4(0.0, 0.0, 1.0, 0.05); // axe de la gorge, étalement
uniform float gulp_reach = 0.2;

group_uniforms life;
uniform float breath = 0.0; // mètres, à la cage thoracique (UV.x)
uniform float squash = 0.0; // réception d'un saut : la chair s'étale puis rentre, mètres
uniform vec2 jolt = vec2(0.0); // ébranlement à l'impact : déplacement vertical (m), force 0..1
uniform float soak = 0.0; // trempé à 1 ; sèche du dos vers le ventre
uniform float water_y = -1e9; // surface de l'eau, monde
uniform float night = 0.0;
uniform vec4 lag[80]; // retard des chairs de chaque os, mètres
uniform vec4 joint_near[80]; // articulations de chaque os : place au repos, flexion en radians
uniform vec4 joint_far[80];
uniform float joint_reach = 0.08; // étendue des fronces autour d'une articulation
uniform float tone[80]; // tonus de chaque os ; UV2 = os dominant, gonflement en mètres
uniform vec4 ray_at[80]; // os d'un rayon d'aile : racine du rayon au repos, longueur ; 0 sinon

varying vec3 rest;
varying vec4 baked;
varying float height;
varying vec3 limb; // axe de l'os porteur
varying float depth_under; // mètres sous la surface
varying flat int own_bone;
varying vec4 path; // abscisse sur la colonne, sur le membre, puis part des poids de chacun
varying vec3 onward; // sens des abscisses croissantes
varying vec4 knot; // articulation la plus proche, force des fronces
varying vec2 ray; // part de rayon d'aile (0 ou 1), place de la racine (0) au bout (1)

// Un détail s'efface quand sa cellule passe de deux pixels à un seul.
float cell_fade(float px, float size) {
	return 1.0 - smoothstep(0.5, 1.0, px / size);
}

// Une bande de tatou : écailles allongées dans le sens du corps, bord arrière posé sur la suivante.
// Rend le relief en mètres, le sillon, et l'usure claire du bord.
vec3 band_at(float along, float pitch, float around, float width) {
	float f = fract(along);
	float side = (0.5 - abs(fract(around) - 0.5)) * width;
	float groove = smoothstep(0.0, 0.16 * width, side);
	float step_up = smoothstep(0.0, 0.08, f);
	float h = bands.w * ((1.0 - f) * step_up + 0.30 * groove);
	float seam = max(1.0 - smoothstep(0.02, 0.12, f), (1.0 - groove) * 0.45);
	return vec3(h, seam, smoothstep(0.08, 0.14, f) * (1.0 - smoothstep(0.2, 0.42, f)));
}

// La cuirasse en un point du repos : relief en mètres, sillon, clarté de l'écaille. `px`, mètres par pixel :
// au loin, un joint de tortue s'élargit au pixel et pâlit d'autant.
vec3 armour_at(vec3 p, float px) {
	if (armour == 1) {
		float turn = atan(p.x, p.y - hull.z) / TAU;
		float width = TAU * dome.x / dome.z;
		float along = (p.z - bands.x) / (bands.y - bands.x);
		if (along > 0.0 && along < 1.0) {
			float pitch = (bands.y - bands.x) / bands.z;
			return band_at(along * bands.z, pitch, turn * dome.z, width);
		}
		// Un bouclier : de petites écailles rondes, en rangées décalées d'une demi-écaille.
		float row = (p.z - (along <= 0.0 ? bands.x : bands.y)) / dome.w;
		// Vers la queue le tour se resserre : deux fois moins d'écailles, au changement de rangée.
		float count = p.z - fract(row) * dome.w < hull.x + 0.75 * dome.x ? dome.z * 0.5 : dome.z;
		float slot = turn * count + 0.5 * mod(floor(row), 2.0);
		float d = length(vec2(fract(row) - 0.5, fract(slot) - 0.5));
		float bead = 1.0 - smoothstep(0.18, 0.56, d);
		return vec3(bead * bands.w * 0.42, smoothstep(0.40, 0.62, d), bead * 0.35);
	}
	// Tortue : cinq plaques au milieu du dos, quatre de chaque côté en quinconce, une rangée au bord.
	float half_long = (hull.y - hull.x) * 0.5;
	vec3 q = normalize(vec3(p.x / dome.x, (p.y - hull.z) / dome.y, (p.z - hull.x) / half_long - 1.0));
	const float EDGE = 0.24;
	float d;
	if (q.y < EDGE) {
		float slot = fract(atan(q.x, q.z) / PI * 12.0);
		d = min(min(slot, 1.0 - slot) * PI / 12.0 * half_long, (EDGE - q.y) * dome.y);
	} else {
		float u = 0.5 + 0.5 * clamp(q.z / 0.97, -1.0, 1.0);
		float f = fract(u * 5.0);
		float border = 0.42 - 0.12 * abs(f - 0.5) * 2.0;
		float lat = abs(q.x);
		float cross_seam;
		if (lat < border) {
			// Les deux bouts vont jusqu'à la rangée du bord.
			float k = clamp(u * 5.0, 0.5, 4.5);
			cross_seam = min(fract(k), 1.0 - fract(k));
		} else {
			float k = clamp(u * 5.0 - 0.5, 0.5, 3.5);
			cross_seam = min(fract(k), 1.0 - fract(k));
		}
		d = min(cross_seam * 0.4 * half_long, min(abs(lat - border) * dome.x, (q.y - EDGE) * dome.y));
	}
	float wide = dome.w;
	float plate = smoothstep(0.0, wide, d);
	// Stries d'accroissement, parallèles au bord, de plus en plus faibles vers le centre.
	float rings = sin(d / wide * 5.2) * exp(-d / (wide * 4.0)) * smoothstep(wide * 0.6, wide * 1.4, d);
	float heart = smoothstep(wide * 1.5, wide * 6.0, d);
	float line = max(wide * 0.8, px * 1.5);
	float seam = (1.0 - smoothstep(line * 0.19, line, d)) * wide * 0.8 / line;
	return vec3(bands.w * (plate + 0.035 * rings + 0.6 * heart), seam, heart);
}

// Les verrues d'un ventre nu, en rangées travers mal tenues. `at` : place en travers et le long du corps, en écarts
// de rangée ; `rare` : part des verrues qui manquent ici. Rend la pente (xy), la bosse, son pied.
vec4 bare_warts(vec2 at, float rare) {
	const float SPREAD = 1.25; // écart moyen de deux verrues d'une rangée
	float own = floor(at.y);
	float across = at.x / SPREAD + hash3(ivec3(int(own), 7, 29)).x;
	float slot = floor(across);
	vec3 h = hash3(ivec3(int(own), int(slot), 31));
	if (h.z < rare) {
		return vec4(0.0);
	}
	vec3 form = hash3(ivec3(int(own), int(slot), 37));
	vec2 q = vec2((across - slot - 0.5 - (h.x - 0.5) * 0.5) * SPREAD, at.y - own - 0.5 - (h.y - 0.5) * 0.4);
	// Jamais tout à fait rondes : serrées dans un sens, de biais.
	q = vec2(q.x * mix(0.9, 1.35, form.y), q.y + q.x * (form.z - 0.5) * 0.7);
	float radius = mix(0.08, 0.19, form.x);
	float u = length(q) / radius;
	float bell = max(1.0 - u * u, 0.0);
	return vec4(-0.9 * bell * q / radius, bell, smoothstep(0.6, 1.0, u) * (1.0 - smoothstep(1.0, 1.5, u)));
}

vec3 turn_about(vec3 v, vec3 axis, float angle) {
	float c = cos(angle);
	return v * c + cross(axis, v) * sin(angle) + axis * dot(axis, v) * (1.0 - c);
}

float fold_field(vec3 p, out vec3 grad) {
	vec3 k = vec3(1.0, 1.0, fold_across) / fold_size;
	vec4 warp = noise_d(p * k * 0.45 + 11.3);
	vec4 a = noise_d(p * k + warp.x * 1.3);
	vec4 b = noise_d(p * k * 2.3 + 37.1 + warp.x * 1.8);
	float ca = exp(-a.x * a.x * 90.0), cb = exp(-b.x * b.x * 60.0);
	grad = (180.0 * a.x * ca * a.yzw + 120.0 * 0.45 * 2.3 * b.x * cb * b.yzw) * k;
	return -(ca + 0.45 * cb);
}

// L'amande du capuchon : le sinus des angles d'`eyelid` (0,98 au coin, 0,46 en haut, 0,58 en bas ; plus ronde sous des
// paupières fines).
uniform vec3 lid_open = vec3(0.83, 0.447, 0.548);

float lid_arch(float x) {
	float u = clamp(x / lid_open.x, -1.0, 1.0);
	return sqrt(max(1.0 - u * u, 0.0));
}

// La ligne des cils, paupières closes : une seule courbe, creusée vers le bas.
float lid_seam(float x) {
	return -0.30 * lid_arch(x);
}

// La fente de la bouche à cette distance du museau : sa pente, et la courbe de `smile`. Ce que la peau peint et ce que la
// mâchoire ouvre suivent la même ligne.
float slit_height(float back) {
	float run = clamp(back / mouth.z, 0.0, 1.0);
	return mouth.y + mouth.w * back - mouth.z * smile.x * 4.0 * run * (1.0 - run * smile.y);
}

void close_lids(vec3 at, inout vec3 posed, inout vec3 normal, inout vec3 still) {
	for (int i = 0; i < orbit_count; i++) {
		float shut = lid_up[i].w;
		vec3 off = (at - orbits[i].xyz) / orbits[i].w;
		float away = length(off);
		if (shut <= 0.0 || away > 1.5) {
			continue;
		}
		vec3 up = lid_up[i].xyz, out_way = lid_out[i], fore = cross(up, out_way);
		vec3 d = vec3(dot(off, fore), dot(off, up), dot(off, out_way)) / max(away, 1e-4);
		float arch = lid_arch(d.x), seam = lid_seam(d.x);
		// Chaque paupière s'étire de sa racine à son bord : le bord fait tout le chemin, la racine aucun.
		float top = lid_open.y * arch, low = -lid_open.z * arch;
		float goal = d.y > seam
				? max(d.y + (seam - top) * clamp((0.95 - d.y) / (0.95 - top), 0.0, 1.0), seam)
				: min(d.y + (seam - low) * clamp((0.95 + d.y) / (0.95 + low), 0.0, 1.0), seam);
		float held = shut * (1.0 - smoothstep(1.2, 1.5, away)) * smoothstep(0.05, 0.35, d.z);
		// Derrière le plan de l'œil, rien ne bouge : `to` y serait de l'autre côté, et la peau sautait à chaque clignement.
		if (held <= 0.0) {
			continue;
		}
		float y = mix(d.y, goal, held);
		vec3 to = vec3(d.x, y, sqrt(max(1.0 - d.x * d.x - y * y, 0.0)));
		// Le bord passe devant le globe, jamais dessous.
		vec3 step_by = (to * max(away, mix(away, 1.05, held)) - d * away) * orbits[i].w;
		still += fore * step_by.x + up * step_by.y + out_way * step_by.z;
		vec3 up_now = lid_up_now[i], out_now = lid_out_now[i], fore_now = cross(up_now, out_now);
		posed += fore_now * step_by.x + up_now * step_by.y + out_now * step_by.z;
		normal = normalize(mix(normal, fore_now * to.x + up_now * to.y + out_now * to.z, held * 0.85));
	}
}

void vertex() {
	rest = CUSTOM0.xyz;
	baked = CUSTOM1;
	height = VERTEX.y;
	// Ventre et gorge ballottent, le dos à peine.
	ivec4 held = ivec4(CUSTOM2 + 0.5);
	vec3 loose = lag[held.x].xyz * CUSTOM3.x + lag[held.y].xyz * CUSTOM3.y
			+ lag[held.z].xyz * CUSTOM3.z + lag[held.w].xyz * CUSTOM3.w;
	// À l'impact, les flancs et les cuisses suivent aussi, pas seulement le dessous.
	VERTEX += loose * max(1.0 - smoothstep(0.15, 0.55, CUSTOM1.y), jolt.y * 0.8);
	// Autour d'une articulation pliée, la peau glisse sur le muscle et se fronce.
	int own = int(UV2.x + 0.5);
	own_bone = own;
	if (fur > 0.0) {
		// Un corps à poil n'a ni cuticule ni cuirasse : les mêmes sorties portent le sens et la longueur du poil.
		vec4 way = nap[held.x] * CUSTOM3.x + nap[held.y] * CUSTOM3.y + nap[held.z] * CUSTOM3.z + nap[held.w] * CUSTOM3.w;
		onward = way.xyz;
		path = vec4(way.w, 0.0, 0.0, 0.0);
	} else if (cuticle > 0.0 || armour > 0) {
		// L'abscisse le long des os, mêlée par les poids : continue d'un os à l'autre.
		own_bone = host[own];
		vec2 sum = vec2(0.0), pull = vec2(0.0);
		ivec4 near_by = ivec4(CUSTOM2 + 0.5);
		for (int k = 0; k < 4; k++) {
			int b = host[near_by[k]];
			vec3 from = joint_near[b].xyz, to = joint_far[b].xyz - from;
			float t = clamp(dot(CUSTOM0.xyz - from, to) / max(dot(to, to), 1e-8), -1.0, 2.0);
			int kind = shell[b].w == 0.0 ? 1 : 0;
			sum[kind] += CUSTOM3[k] * mix(span[b].x, span[b].y, t);
			pull[kind] += CUSTOM3[k];
		}
		path = vec4(sum / max(pull, vec2(1e-5)), pull);
		vec3 way = joint_far[own_bone].xyz - joint_near[own_bone].xyz;
		onward = way * sign(span[own_bone].y - span[own_bone].x) / max(length(way), 1e-4);
	}
	vec4 a = joint_near[own], b = joint_far[own];
	float to_a = distance(rest, a.xyz), to_b = distance(rest, b.xyz);
	knot = to_a < to_b ? a : b;
	limb = (b.xyz - a.xyz) / max(distance(a.xyz, b.xyz), 1e-4);
	float reach = min(joint_reach, 0.55 * distance(a.xyz, b.xyz));
	knot.w = clamp(knot.w * 1.9, 0.0, 1.0) * (1.0 - smoothstep(0.3, 1.0, abs(dot(rest - knot.xyz, limb)) / reach));
	rest += (rest - knot.xyz) * knot.w * 0.16;
	VERTEX += NORMAL * (breath * UV.x * (1.0 - 0.9 * smoothstep(0.35, 0.75, CUSTOM1.y)) + tone[int(UV2.x + 0.5)] * UV2.y);
	if (fold_depth > 0.0) {
		vec3 g;
		VERTEX += NORMAL * fold_field(rest, g) * fold_depth * 0.8;
	}
	// Le flanc s'élargit et les gros muscles (cuisses) s'écrasent en bourrelet.
	float meat = max(UV.x, clamp(UV2.y * 60.0, 0.0, 0.8));
	VERTEX += NORMAL * squash * meat * (1.0 - 0.6 * CUSTOM1.y);
	// Le ventre, la gorge et les cuisses tombent puis rebondissent ; l'échine tient.
	float soft = meat * (1.0 - smoothstep(0.45, 0.75, CUSTOM1.y));
	VERTEX.y += jolt.x * soft;
	// Il s'étale en tombant ; au rebond il rentre à peine, sans se creuser.
	VERTEX += NORMAL * max(-jolt.x * 0.55, -jolt.x * 0.2) * soft;
	if (jaw != vec2(0.0) && mouth.z > 0.0) {
		// La mâchoire du bas : sous la fente, devant la charnière, portée par l'os de la bouche.
		float carried = CUSTOM3.x * float(held.x == jaw_bone) + CUSTOM3.y * float(held.y == jaw_bone)
				+ CUSTOM3.z * float(held.z == jaw_bone) + CUSTOM3.w * float(held.w == jaw_bone);
		vec3 at = CUSTOM0.xyz;
		float back = mouth.x - at.z;
		float line = slit_height(back);
		float soft = mouth.z * 0.05;
		float lower = (1.0 - smoothstep(line - soft, line + soft, at.y))
				* smoothstep(line - mouth.z * 0.9, line - mouth.z * 0.45, at.y)
				* (1.0 - smoothstep(mouth.z * 0.6, mouth.z * 1.1, back))
				* smoothstep(0.1, 0.6, carried);
		VERTEX = jaw_hinge + turn_about(VERTEX - jaw_hinge, jaw_axis, jaw.x * lower);
		NORMAL = turn_about(NORMAL, jaw_axis, jaw.x * lower);
		VERTEX += jaw_axis * jaw.y * lower;
	}
	if (gulp.w > 0.0) {
		vec3 off = CUSTOM0.xyz - gulp.xyz;
		float along = dot(off, gulp_axis.xyz);
		float across = length(off - gulp_axis.xyz * along);
		float bulge = exp(-along * along / (gulp_axis.w * gulp_axis.w))
				* (1.0 - smoothstep(gulp_reach * 0.7, gulp_reach, across))
				* (1.0 - smoothstep(0.35, 0.65, CUSTOM1.y));
		VERTEX += NORMAL * gulp.w * bulge;
	}
	if (lids_move) {
		vec3 posed = VERTEX, normal = NORMAL, still = rest;
		close_lids(CUSTOM0.xyz, posed, normal, still);
		VERTEX = posed;
		NORMAL = normal;
		rest = still;
	}
#ifdef SKIN_BITTEN
	whole = CUSTOM0.xyz;
	whole_n = NORMAL;
	vec3 bite_move = vec3(0.0);
	int bite_held;
	float bite_gone;
	vec2 bite_q;
	float bite_torn, bite_bed;
	float bite_in = bite_edge(whole, NORMAL, bite_held, bite_gone, bite_q, bite_torn, bite_bed);
	bite_sunk = 0.0;
	if (bite_held >= 0) {
		// Une bouche plus petite que la maille n'a presque aucun sommet : son dessin vient du pixel, le relief s'efface.
		float fits = smoothstep(0.7, 1.7, min(bite_ahead[bite_held].w, bite_wide[bite_held].x) / max(bite_grain[bite_held].w, 1e-4));
		vec3 glide = fits > 0.3 ? bite_slide(bite_held, bite_q, bite_in) : vec3(1.0);
		if (length(glide) < 0.60 * bite_grain[bite_held].w) {
			// Un sommet tout près du bord glisse dessus : la paroi part de la déchirure, pas d'une arête plus loin.
			whole += glide;
			bite_move = bite_posed(bite_held, glide);
		} else if (bite_in > 0.0) {
			bite_sunk = bite_gone * mix(0.25, 1.0, fits);
		}
	}
	vec3 dip;
	lean_here = lean_sink(CUSTOM0.xyz, held, CUSTOM3, dip);
	VERTEX -= NORMAL * lean_here;
	open_edge = -1.0;
	if (open_most > 0.0) {
		vec4 told;
		vec3 along_way;
		float size;
		open_edge = open_at(CUSTOM0.xyz, whole_n.y, held, CUSTOM3, told, along_way, size);
		open_told = told;
		open_axis = along_way;
		open_grain = vec3(0.0);
		for (int k = 0; k < 4; k++) {
			vec3 run_by = lean_tail[held[k]].xyz - lean_head[held[k]].xyz;
			open_grain += CUSTOM3[k] * run_by * (dot(run_by, open_grain) < 0.0 ? -1.0 : 1.0);
		}
		open_size = size;
		// La chair d'alentour est partie aussi : les bouchées n'y sont plus des trous.
		float flat_by = smoothstep(-0.01, 0.05, open_edge);
		bite_sunk *= 1.0 - flat_by;
		bite_move *= 1.0 - flat_by;
	}
	if (bite_sunk > 0.0) {
		// Le fond d'un creux ne maigrit pas : il est déjà à l'os.
		bite_move -= bite_posed(bite_held, bite_out[bite_held].xyz) * max(bite_sunk - lean_here, 0.0);
	}
	// Une plaie ne pousse jamais la peau au-delà de la peau saine.
	VERTEX += bite_move - whole_n * max(dot(bite_move, whole_n), 0.0);
	NORMAL = normalize(NORMAL + dip);
	vec3 pull_slope;
	VERTEX += bite_pull(CUSTOM0.xyz, VERTEX, NORMAL, pull_slope);
	NORMAL = normalize(NORMAL - pull_slope);
#endif
	depth_under = water_y - (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	vec4 spoke = ray_at[own];
	ray = spoke.w > 0.0 ? vec2(1.0, clamp(distance(CUSTOM0.xyz, spoke.xyz) / spoke.w, 0.0, 1.0)) : vec2(0.0);
}
