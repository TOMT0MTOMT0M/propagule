shader_type spatial;
render_mode sss_mode_skin, cull_back;
// Peau procédurale d'une créature générée. Tout part de la position de repos (CUSTOM0) et de
// quatre attributs cuits par sommet (CUSTOM1) : motif de réaction-diffusion, dos-ventre,
// finesse des tissus, courbure. Longueurs en mètres de créature.

#include "organic.gdshaderinc"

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

group_uniforms build; // construction dans l'éditeur ; les défauts ne changent rien
uniform float build_front = 2.0; // la membrane gagne du ventre (0) au dos (1) ; 1,5 et plus : finie
uniform float build_reveal = 1.0; // le motif s'étale depuis les foyers ; 1 : partout
uniform vec3 build_foci[5]; // foyers, au repos
uniform float build_span = 1.0; // longueur du corps, mètres

group_uniforms face;
uniform vec4 orbits[8]; // chaque œil : centre au repos, rayon
uniform int orbit_count = 0;
uniform vec4 mouth = vec4(0.0); // z du museau, y de la fente, longueur, pente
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
		float line = mouth.y + mouth.w * back;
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
	depth_under = water_y - (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	vec4 spoke = ray_at[own];
	ray = spoke.w > 0.0 ? vec2(1.0, clamp(distance(CUSTOM0.xyz, spoke.xyz) / spoke.w, 0.0, 1.0)) : vec2(0.0);
}

void fragment() {
	vec3 geo_n = normalize(NORMAL);
	float build_edge = 0.0;
	if (build_front < 1.5) {
		float order = baked.y + noise_d(rest / (build_span * 0.11)).x * 0.26 + noise_d(rest / (build_span * 0.04)).x * 0.04;
		if (UV.y < 0.0) {
			order = -UV.y; // rayon d'aile : de la racine vers le bout
		}
		float over = build_front - order;
		if (over < 0.0) {
			discard;
		}
		build_edge = 1.0 - smoothstep(0.0, 0.13, over);
	}
	float px = max(length(dFdx(rest)), length(dFdy(rest))); // mètres par pixel
	float pattern = baked.x, dorsal = baked.y, thin = baked.z, curve = baked.w;
	vec3 mirrored = vec3(abs(rest.x), rest.yz);
	vec3 grad = vec3(0.0);
	float lost = 0.0; // relief trop fin pour le pixel : il devient de la rugosité
	float crease = 0.0;

	// Domaine légèrement tordu, pour casser toute régularité.
	vec4 slow = noise_d(rest / (plate_size * 9.0));
	vec4 broad = noise_d(rest / (plate_size * 38.0) + 5.7);
	vec4 mid = noise_d(rest / (plate_size * 3.1) + 71.0);

	// 1. Plis.
	if (fold_depth > 0.0) {
		vec3 g;
		float h = fold_field(rest, g);
		float zone = 0.35 + 0.65 * smoothstep(-0.25, 0.3, broad.x) + 0.8 * thin * (1.0 - dorsal);
		grad += g * fold_depth * zone;
		crease += clamp(-h, 0.0, 1.0) * 0.75 * min(zone, 1.0);
	}

	if (knot.w > 0.01 && cuticle <= 0.0 && fur <= 0.0) {
		// Des plis fins en travers du membre, serrés contre l'articulation et rompus par endroits :
		// larges, réguliers et noirs, ils cerclaient la patte d'anneaux.
		vec3 axis = normalize(limb);
		float far = dot(rest - knot.xyz, axis);
		vec4 stray = noise_d(rest / (joint_reach * 0.4));
		float turn = far * 44.0 / (joint_reach * 5.0) * 4.2 + stray.x * 4.0;
		float broken = smoothstep(-0.25, 0.35, noise_d(rest / (joint_reach * 0.22) + 7.3).x);
		float seen = (1.0 - smoothstep(0.1, 0.5, px / (joint_reach * 0.12))) * broken * knot.w;
		grad += axis * cos(turn) * 0.4 * seen;
		crease += pow(0.5 - 0.5 * sin(turn), 4.0) * 0.3 * seen;
	}

	// Où va quoi sur un corps cuirassé : la coque, puis de petites écailles sur la tête, le bas des pattes et la
	// queue. Le reste est nu.
	float tiles = 1.0 - max(cuticle, fur);
	float shield = 0.0;
	float shield_seam = 0.0;
	float shield_tone = 0.0;
	if (armour > 0) {
		float width = armour == 1 ? dome.w : dome.w * 1.5;
		float ends = smoothstep(hull.x - width, hull.x, rest.z) * (1.0 - smoothstep(hull.y, hull.y + width, rest.z));
		float turn = abs(atan(rest.x, rest.y - hull.z));
		float rim = 1.0 - smoothstep(hull.w - 0.05, hull.w, turn);
		shield = ends * rim * smoothstep(0.35, 0.6, path.z);
		float scaly = smoothstep(naked.x, naked.x + width * 2.0, rest.z) * smoothstep(0.25, 0.45, dorsal);
		scaly = max(scaly, smoothstep(0.5, 0.8, path.w) * smoothstep(naked.y, naked.y * 1.25, path.y));
		float behind = 1.0 - smoothstep(hull.x - width * 2.0, hull.x - width, rest.z);
		tiles = max(scaly, behind) * (1.0 - shield);
		// Sous le pixel, un dessin net scintille en marche : il se fond dans sa valeur moyenne.
		float seen = cell_fade(px, dome.w * 0.5);
		if (shield > 0.0) {
			vec3 here = armour_at(rest, px);
			if (seen > 0.0) {
				float e = max(px, dome.w * 0.03);
				vec3 rise = vec3(armour_at(rest + vec3(e, 0.0, 0.0), px).x, armour_at(rest + vec3(0.0, e, 0.0), px).x,
						armour_at(rest + vec3(0.0, 0.0, e), px).x) - here.x;
				grad += clamp(rise / e, vec3(-1.4), vec3(1.4)) * shield * seen;
			}
			vec2 mean = vec2(here.y, 0.25);
			if (armour == 1) {
				// Les bandes, bien plus larges que les écailles, se lisent plus loin qu'elles : une onde douce.
				float along = (rest.z - bands.x) / (bands.y - bands.x);
				float inside = step(0.0, along) * step(along, 1.0);
				float wave = cos(TAU * along * bands.z) * cell_fade(px, (bands.y - bands.x) / bands.z * 0.4);
				mean = vec2(0.17 + 0.17 * inside * wave, 0.17);
			}
			shield_seam = mix(mean.x, here.y, seen) * shield;
			shield_tone = mix(mean.y, here.z, seen) * shield;
			lost += 0.12 * shield * (1.0 - seen);
		}
		// Le bord de la coque, une ligne nette.
		float lip = smoothstep(hull.w - 0.10, hull.w - 0.04, turn) * rim * ends * smoothstep(0.35, 0.6, path.z);
		shield_seam = max(shield_seam, lip * 0.7 * cell_fade(px, dome.x * 0.06));
		if (naked.z > 0.0 && behind > 0.0) {
			// La queue : des anneaux.
			float f = fract(path.x / naked.z);
			float ring_seen = cell_fade(px, naked.z * 0.12);
			float ring = mix(0.45, smoothstep(0.0, 0.10, f) * (1.0 - f), ring_seen);
			float gap = mix(0.07, 1.0 - smoothstep(0.02, 0.12, f), ring_seen);
			grad += normalize(onward + vec3(1e-6)) * (smoothstep(0.0, 0.05, f) * (1.0 - smoothstep(0.05, 0.14, f)) * 0.7 - 0.12)
					* behind * path.z * ring_seen;
			shield_seam = max(shield_seam, gap * behind * path.z * 0.8);
			shield_tone = max(shield_tone, ring * 0.3 * behind * path.z);
		}
		crease += shield_seam * 0.8;
	}

	// 2. Plaques ou écailles.
	float border = 1.0; vec3 slope = vec3(0.0); vec3 to = vec3(0.0); vec3 rnd = vec3(0.5);
	if (cuticle < 1.0 && fur < 1.0) {
		cells((rest + slow.yzw * plate_size * 0.35) / plate_size, plate_jitter, border, slope, to, rnd);
	}
	float fade = (1.0 - smoothstep(0.22, 0.6, px / plate_size)) * tiles;
	float t = clamp(border / plate_edge, 0.0, 1.0);
	float belly_flat = mix(0.55, 1.0, smoothstep(0.2, 0.6, dorsal));
	float depth = plate_depth * belly_flat * (0.75 + 0.5 * rnd.x);
	grad += slope * depth * 2.0 * (1.0 - t) / plate_edge * fade;
	grad += (vec3(0.0, 0.0, -1.0) * plate_tilt + (rnd - 0.5) * plate_tilt * 0.9) * fade * belly_flat;
	float groove = pow(1.0 - t, 3.0);
	crease += groove * fade * clamp(plate_depth * 5.0, 0.0, 1.0);
	lost += depth * (1.0 - fade);

	// 3. Grain fin de l'épiderme.
	float micro = plate_size / micro_ratio;
	float micro_fade = (1.0 - smoothstep(0.22, 0.6, px / micro)) * (1.0 - max(cuticle, fur));
	float micro_tone = 0.0;
	if (micro_fade > 0.0) {
		float mb; vec3 ms; vec3 mt; vec3 mr;
		cells(rest / micro + 19.0, 1.0, mb, ms, mt, mr);
		float m = clamp(mb / 0.3, 0.0, 1.0);
		grad += ms * micro_depth * 2.0 * (1.0 - m) / 0.3 * micro_fade * mix(1.0, 0.4, groove);
		crease += pow(1.0 - m, 3.0) * micro_fade * micro_depth * 1.6;
		micro_tone = (mr.y - 0.5) * micro_fade;
	}
	lost += micro_depth * (1.0 - micro_fade);

	// 4. Verrues ou tubercules : une cellule sur quelques-unes gonfle, avec un pore au sommet.
	float wart_top = 0.0;
	float wart_fade = cell_fade(px, wart_size);
	if (wart_depth > 0.0 && wart_fade > 0.0) {
		float wb; vec3 ws; vec3 wt; vec3 wr;
		cells(rest / wart_size + 3.0, 0.8, wb, ws, wt, wr);
		float on = step(1.0 - wart_density * smoothstep(0.25, 0.8, dorsal), wr.x);
		float radius = mix(0.25, 0.46, wr.y);
		float q = length(wt) / radius;
		if (q < 1.0 && on > 0.0) {
			float bell = 1.0 - q * q;
			grad += -4.0 * wart_depth * bell * wt / (radius * radius) * wart_fade;
			float pore = smoothstep(0.28, 0.05, q) * step(0.6, wr.z);
			crease += pore * 0.6 * wart_fade;
			wart_top = bell * wart_fade;
		}
	}

	// 4 bis. Poil couché : un bruit étiré dans le sens du poil, par échantillons mis bout à bout. Deux
	// tailles, le poil et la mèche ; chacune s'efface quand elle passe sous le pixel.
	float strands = 0.0;
	if (fur > 0.0) {
		vec3 skin_n = normalize(cross(dFdx(rest), dFdy(rest)));
		vec3 comb = onward - skin_n * dot(onward, skin_n);
		comb /= max(length(comb), 1e-3);
		float lock = clamp(path.x * 0.28, 0.0035, 0.014);
		float lock_seen = cell_fade(px, lock * 1.4);
		float hair_seen = cell_fade(px, 0.0045);
		vec3 lean = vec3(0.0);
		if (lock_seen > 0.0) {
			for (int k = -2; k <= 2; k++) {
				vec4 s = noise_d(rest / lock + comb * float(k) * 0.9);
				strands += s.x * 0.34 * lock_seen;
				lean += s.yzw * 0.09 * lock_seen;
			}
		}
		if (hair_seen > 0.0) {
			for (int k = -2; k <= 2; k++) {
				vec4 s = noise_d(rest / 0.0022 + comb * float(k) * 0.9 + 17.0);
				strands += s.x * 0.30 * hair_seen;
				lean += s.yzw * 0.06 * hair_seen;
			}
		}
		grad += (lean - comb * dot(lean, comb)) * fur;
		crease += clamp(-strands, 0.0, 1.0) * 0.45 * fur;
	}

	// 5. Cuticule : arceaux du dos qui se recouvrent vers l'arrière, étuis des pattes, élytres.
	float membrane = 0.0;
	float cuff = 0.0;
	float shaded = 0.0; // bord arrière de la plaque
	float stamp = 0.0; // sa bande ou sa tache
	float scuff = 0.0; // éclat inégal
	float wing = 0.0; // élytres
	if (cuticle > 0.0) {
		vec4 cut = shell[own_bone], reach = span[own_bone];
		bool leg = cut.w == 0.0;
		float s = leg ? path.y : path.x;
		// Là où membre et tronc se partagent la peau, aucune coupure.
		float hold = smoothstep(0.55, 0.85, leg ? path.w : path.z);
		float len = reach.y - reach.x;
		float arcs = max(cut.x, 1.0);
		float pitch = max(abs(len) / arcs, 1e-4);
		float k = clamp(round((s - reach.x) / len * arcs), 0.0, arcs);
		float on = (k < 0.5 ? cut.y : (k > arcs - 0.5 ? cut.z : 1.0)) * hold;
		float ahead = s - mix(reach.x, reach.y, k / arcs);
		float wide = mix(reach.z, reach.w, k / arcs);
		vec3 axis = normalize(onward + vec3(1e-6));
		float d = abs(ahead) / wide;
		if (cut.w < 0.0) {
			// Un arceau monte à peine vers l'arrière, s'arrondit, et couvre le début du suivant.
			float seen = on * cell_fade(px, wide * 0.5);
			float back = -ahead / wide;
			membrane = smoothstep(-0.05, 0.10, back) * (1.0 - smoothstep(0.35, 0.8, back)) * seen;
			cuff = smoothstep(-0.8, -0.55, back) * (1.0 - smoothstep(-0.25, -0.05, back)) * seen;
			float lip = smoothstep(-0.5, 0.0, back) * (1.0 - smoothstep(0.0, 0.3, back));
			float swell = (1.0 - smoothstep(-0.5, 0.0, back)) * (1.0 - smoothstep(0.0, 0.5 * pitch, ahead));
			grad += axis * (1.3 * lip - 0.16 * swell * step(0.0, ahead)) * seen;
			shaded = (1.0 - smoothstep(0.0, 0.5 * pitch, ahead)) * step(0.0, ahead) * on;
		} else {
			// Un étui : il s'arrête, la peau souple et sombre passe en creux.
			float seen = on * cell_fade(px, wide);
			membrane = (1.0 - smoothstep(0.55, 0.85, d)) * seen;
			cuff = smoothstep(0.85, 1.0, d) * (1.0 - smoothstep(1.5, 1.9, d)) * seen;
			grad += axis * sign(ahead) * smoothstep(0.4, 0.7, d) * (1.0 - smoothstep(0.8, 1.1, d)) * 1.1 * seen;
			shaded = 0.6 * (1.0 - smoothstep(0.0, 0.35 * pitch, abs(ahead))) * on;
		}
		// 0 au milieu de la plaque, 1 à ses bords.
		float off = 1.0 - 2.0 * min(abs(ahead) / pitch, 0.5) + mid.x * 0.10;
		// Passé le bout de l'os, on est déjà au bord : la bande ne reprend pas. Une tache, elle, enjambe.
		float past = max(-(s - reach.x) / len, (s - reach.y) / len) * arcs;
		float inner = max(off, smoothstep(0.0, 0.08, past));
		float both = cut.y * cut.z * hold;
		float top = smoothstep(0.45, 0.7, dorsal);
		if (plate_mark == 1 || (leg && plate_mark == 3)) {
			stamp = (1.0 - smoothstep(0.30, 0.55, inner)) * both * (leg ? 0.7 : 1.0);
		} else if (plate_mark > 1 && !leg) {
			float side = plate_mark == 2 ? rest.x : abs(rest.x) - 0.55 * pitch;
			float round_off = length(vec2(off * 0.5, side / pitch)) + mid.x * 0.03;
			stamp = (1.0 - smoothstep(0.17, 0.25, round_off)) * both * top;
		}
		if (rest.z < elytra) {
			// Deux élytres : une suture droite au milieu du dos, du pronotum à la pointe, et des stries.
			float line = joint_reach * 0.045;
			float seam = 1.0 - smoothstep(0.3, 1.0, abs(rest.x) / line);
			seam *= smoothstep(0.4, 0.55, dorsal) * cell_fade(px, line) * smoothstep(0.55, 0.85, path.z);
			membrane = max(membrane, seam * 0.9);
			grad.x += sign(rest.x) * seam * 0.7;
			float stria = joint_reach * 0.30;
			float turn = fract(abs(rest.x) / stria) - 0.5;
			float groove_at = 1.0 - smoothstep(0.0, 0.20, abs(turn));
			groove_at *= smoothstep(0.45, 0.7, dorsal) * cell_fade(px, stria * 0.16) * smoothstep(0.55, 0.85, path.z);
			grad.x += sign(rest.x) * sign(turn) * groove_at * 0.13;
			crease += groove_at * 0.10;
			wing = smoothstep(0.55, 0.85, path.z);
		}
		if (rest.z < folium) {
			// Le dos d'une araignée : une file de losanges flous, inégaux.
			float lobe = 0.5 + 0.5 * cos(TAU * (rest.z / (joint_reach * 1.7) + broad.x * 0.35));
			float half_width = max(joint_reach * (0.26 + 0.60 * lobe + 0.45 * mid.x), 0.02 * joint_reach);
			stamp = (1.0 - smoothstep(0.35, 1.25, abs(rest.x) / half_width)) * smoothstep(0.55, 0.85, dorsal) * 0.8;
		}
		crease += membrane * 0.7;
		if (hatch > 0.0) {
			// Ponctuation : des piqûres éparses. Rayures : de fines lignes de niveau, étirées.
			float pit = joint_reach * 0.10;
			float pit_fade = cell_fade(px, pit * 0.4) * (1.0 - membrane);
			if (pit_fade > 0.0) {
				float pb; vec3 ps; vec3 pt; vec3 pr;
				cells(rest / pit + 7.0, 0.9, pb, ps, pt, pr);
				float q = length(pt) / mix(0.12, 0.24, pr.y);
				if (q < 1.0 && pr.x > 0.35) {
					grad += pt / max(length(pt), 1e-4) * q * (1.0 - q) * 2.6 * hatch * pit_fade;
					crease += (1.0 - q) * 0.16 * hatch * pit_fade;
				}
			}
			vec3 brush = vec3(3.1, 2.3, 0.35) / (joint_reach * 0.5);
			vec4 mark_at = noise_d(rest * brush + slow.x * 0.8);
			float scratch = (1.0 - smoothstep(0.0, 0.035, abs(mark_at.x))) * smoothstep(0.0, 0.3, mid.x + broad.x);
			scratch *= cell_fade(px, joint_reach * 0.02) * hatch;
			grad += mark_at.yzw * sign(mark_at.x) * 0.05 * scratch;
			scuff = scratch * 0.18 + (broad.x * 0.34 + mid.x * 0.26 + smoothstep(0.05, 0.3, slow.x) * 0.16) * hatch;
		}
		if (cuticle_grain > 0.0) {
			float fine = joint_reach * 0.045;
			float grain_fade = cell_fade(px, fine);
			grad += noise_d(rest / fine).yzw * cuticle_grain * (1.0 - membrane) * grain_fade;
			lost += cuticle_grain * 0.3 * (1.0 - grain_fade);
		}
	}

	// Motif : valeur au centre de l'écaille, retrouvée par les dérivées écran.
	vec3 rx = dFdx(rest), ry = dFdy(rest);
	vec2 dp = vec2(dFdx(pattern), dFdy(pattern)), dd = vec2(dFdx(dorsal), dFdy(dorsal));
	float xx = dot(rx, rx), yy = dot(ry, ry), xy = dot(rx, ry);
	vec3 off = to * plate_size * mosaic * fade;
	vec2 rhs = vec2(dot(off, rx), dot(off, ry));
	vec2 st = vec2(yy * rhs.x - xy * rhs.y, xx * rhs.y - xy * rhs.x) / max(xx * yy - xy * xy, 1e-20);
	float pat = pattern - clamp(dot(st, dp), -0.35, 0.35) + mid.x * 0.10 + (rnd.y - 0.5) * 0.22 * mosaic * fade;
	float dor = dorsal - clamp(dot(st, dd), -0.2, 0.2) + slow.x * 0.10;

	float mark = smoothstep(mark_level - mark_soft, mark_level + mark_soft, pat);
	float edge_rim = exp(-pow((pat - mark_level + mark_soft * 1.6) / (mark_soft * 1.8 + 0.03), 2.0));
	float belly = 1.0 - smoothstep(belly_level - belly_soft, belly_level + belly_soft, dor);
	vec3 col = color_base * (1.0 + broad.x * mottle * 1.4 + mid.x * mottle);
	col = mix(col, color_edge, edge_rim * edge_amount * (1.0 - belly));
	col = mix(col, color_mark * (1.0 + slow.x * mottle), mark * mark_amount * (1.0 - belly * 0.75));
	col = mix(col, color_belly * (1.0 + slow.x * mottle * 0.6), belly * mix(1.0, 0.55, mark * mark_amount));
	float spot = smoothstep(0.30, 0.42, mid.x) * freckles;
	col = mix(col, color_edge, spot * (0.4 + 0.6 * belly));
	if (flush_zone > 0.0) {
		// Gorge et bande au bas des flancs, au bord bruité ; dos plus dense, bouts sombres.
		float level = dor + broad.x * 0.12 + mid.x * 0.07;
		float flank = exp(-pow((level - belly_level - 0.13) / 0.15, 2.0)) * smoothstep(-0.35, 0.25, broad.x + mid.x);
		// Une patte ou un mât croise la même hauteur que le flanc : la touche vive n'y monte pas.
		flank *= 1.0 - smoothstep(0.2, 0.5, thin);
		float throat = 0.0;
		if (mouth.z > 0.0) {
			throat = smoothstep(mouth.x - mouth.z * 3.2, mouth.x - mouth.z * 1.7, rest.z + mid.x * mouth.z * 0.4)
					* (1.0 - smoothstep(0.32, 0.62, level));
			// Ni sur un mât d'œil, qui monte au-dessus de la gueule.
			throat *= 1.0 - smoothstep(0.35, 0.8, (rest.y - mouth.y) / mouth.z);
		}
		float vivid = clamp(max(flank * 0.25, throat), 0.0, 1.0) * flush_zone;
		col = mix(col, color_flush * (1.0 + slow.x * 0.35), vivid * (1.0 - mark * mark_amount * 0.45));
		float back = smoothstep(0.62, 0.92, level) * flush_zone;
		col *= mix(vec3(1.0), col / max(max(col.r, max(col.g, col.b)), 1e-4) * 0.45 + 0.55, back * 0.6);
		float tips = smoothstep(0.55, 0.9, thin + mid.x * 0.15) * (1.0 - throat) * flush_zone;
		col = mix(col, color_edge, tips * 0.45);
	}
	col *= 1.0 + (rnd.z - 0.5) * 0.30 * fade + micro_tone * 0.22;
	col *= mix(vec3(1.0), vec3(1.10, 1.02, 0.92), wart_top * 0.8);
	col *= 1.0 + clamp(strands, -0.6, 0.6) * 0.55 * fur;

	if (armour > 0) {
		// La coque, un ton plus sombre que la peau nue ; l'écaille usée plus claire, le sillon plus sombre.
		col *= mix(1.0, 0.80, shield);
		col *= 1.0 + shield_tone * 0.30;
		col = mix(col, color_edge, shield_seam * 0.45);
	}
	if (cuticle > 0.0) {
		// Le dos plus sombre que les flancs, le bord arrière plus sombre que le milieu de la plaque.
		col *= mix(1.22, 0.74, smoothstep(0.25, 0.85, dorsal + slow.x * 0.12));
		col = mix(col, color_mark * (1.0 + mid.x * 0.4), stamp * 0.8);
		col *= 1.0 - 0.42 * shaded;
		// Les élytres plus sombres que le pronotum.
		col *= 1.0 - 0.42 * wing;
		col = mix(col, color_cuff, cuff * 0.6);
		col = mix(col, color_edge * 0.45, membrane);
	}

	// Sang sous les tissus fins et les zones claires.
	float flush = thin * thin * 0.28 + belly * 0.12;
	col = mix(col, col * (0.6 + blood * 1.3), flush * scatter);

	if (face_mask > 0.0 && mouth.z > 0.0) {
		float front = smoothstep(mouth.x - mouth.z * 1.55, mouth.x - mouth.z * 1.15, rest.z + mid.x * mouth.z * 0.35);
		col = mix(col, mask_color * (1.0 + slow.x * 0.35) * (1.0 - groove * 0.35), front * face_mask);
	}
	if (innards > 0.0) {
		vec4 gut = noise_d(mirrored / (plate_size * 17.0) + 31.0);
		vec4 gut2 = noise_d(mirrored / (plate_size * 8.0) + 13.0 + gut.x);
		float window = (1.0 - smoothstep(0.45, 0.75, dorsal)) * smoothstep(0.1, 0.5, thin + 0.25);
		float mass = smoothstep(0.02, 0.22, gut.x) * window * innards;
		col = mix(col, vec3(0.10, 0.015, 0.035), mass * 0.8);
		col = mix(col, vec3(0.05, 0.06, 0.12), smoothstep(0.045, 0.0, abs(gut2.x)) * window * innards * 0.75);
	}
	if (scars > 0.0) {
		vec3 q = rest / scar_size;
		vec4 bend = noise_d(q * 0.8 + 19.0);
		vec4 cut = noise_d(q * vec3(3.2, 0.9, 1.1) + bend.x * 1.6 + 7.0);
		float where = smoothstep(0.10, 0.25, noise_d(q * 0.55 + 43.0).x);
		float scar = smoothstep(0.034, 0.008, abs(cut.x)) * where * scars * smoothstep(0.2, 0.4, dorsal);
		col = mix(col, vec3(0.42, 0.29, 0.27) * (1.0 + mid.x * 0.4), scar * 0.8);
		grad += cut.yzw * sign(cut.x) * vec3(3.2, 0.9, 1.1) / scar_size * scar * 0.004;
	}
	float crust = 0.0;
	float spore = 0.0;
	if (lichen > 0.0) {
		vec4 a = noise_d(rest / lichen_size);
		vec4 b = noise_d(rest / (lichen_size * 0.28) + 9.0);
		vec4 c = noise_d(rest / (lichen_size * 0.09) + 3.0);
		float zone = smoothstep(0.52, 0.86, dorsal + a.x * 0.35) * lichen;
		crust = smoothstep(0.02, 0.10, a.x * 0.8 + b.x * 0.5 + zone - 0.72) * step(0.05, zone);
		vec3 growth = mix(lichen_dark, lichen_color, smoothstep(-0.25, 0.3, b.x + c.x * 0.7));
		growth = mix(growth, lichen_color * 1.7, smoothstep(0.22, 0.38, c.x) * 0.6);
		col = mix(col, growth, crust);
		spore = smoothstep(0.30, 0.44, c.x) * crust * lichen_glow;
		grad += (b.yzw / (lichen_size * 0.28) * 0.006 + c.yzw / (lichen_size * 0.09) * 0.003) * lichen_size * crust * 3.0;
	}
	float lamp = 0.0;
	if (glow > 0.0) {
		float band = smoothstep(0.24, 0.36, dorsal) * (1.0 - smoothstep(0.56, 0.72, dorsal));
		float body_only = mouth.z > 0.0 ? 1.0 - smoothstep(mouth.x - mouth.z * 2.0, mouth.x - mouth.z * 1.5, rest.z) : 1.0;
		// Trop loin pour un point par pixel : il reste la lueur moyenne du flanc, sans les points.
		float lamp_fade = cell_fade(px, glow_size);
		float spark = 0.04;
		float pulse = 0.65;
		if (lamp_fade > 0.0) {
			float gb; vec3 gs; vec3 gt; vec3 gr;
			cells(mirrored / glow_size + 27.0, 0.75, gb, gs, gt, gr);
			float dot_size = mix(0.16, 0.34, gr.y);
			float point = (1.0 - smoothstep(dot_size * 0.55, dot_size, length(gt))) * step(0.45, gr.x);
			spark = mix(spark, point, lamp_fade);
			pulse += 0.35 * sin(TIME * 1.3 + rest.z * 5.0 + gr.z * 2.0) * lamp_fade;
		}
		lamp = spark * band * body_only;
		col = mix(col, glow_color * 0.7, lamp);
		lamp *= glow * pulse;
	}

	// Bouche, narines, tour des yeux.
	float shade = 0.0;
	float lip_wet = 0.0;
	float gullet = 0.0; // fond de la gueule ouverte
	if (siphon.w > 0.0) {
		// Fente verticale aux lèvres plissées, cernée de clair : ni narines ni gueule.
		vec3 at = (rest - siphon.xyz) / siphon.w;
		// Seulement le bout : en remontant sur les côtés, le clair ferait un chanfrein.
		float deep = 1.0 - smoothstep(0.45, 0.75, -at.z);
		float tall = at.y / 1.2;
		float spindle = sqrt(max(1.0 - tall * tall, 0.0)) * deep;
		float side = abs(at.x) + 0.04 * sin(at.y * 7.0);
		float wave = at.y * 19.0 + side * 5.0 + sign(at.x) * 1.6;
		float pleat = sin(wave);
		// Deux lèvres claires, côtelées, au bord festonné.
		float wide = (0.47 + 0.11 * pleat) * spindle;
		float inside = step(0.001, spindle);
		float pale = (1.0 - smoothstep(wide - 0.05, wide + 0.04, side)) * inside;
		float rim = (1.0 - smoothstep(0.04, 0.16, abs(side - wide - 0.11))) * smoothstep(0.0, 0.3, spindle);
		col = mix(col, color_edge * 0.3, rim * 0.95);
		// Lèvres sombres, à peine éclaircies : un bout pâle se lisait comme un museau blanc.
		col = mix(col, col * 0.58 * (1.0 + mid.x * 0.25), pale);
		float gape = (0.11 + 0.10 * max(pleat, 0.0)) * spindle;
		float cut = (1.0 - smoothstep(gape, gape + 0.04, side)) * inside;
		float fold = smoothstep(0.25, 0.85, -pleat) * pale;
		shade = max(shade, max(cut, fold * 0.85));
		grad.x += sign(at.x) * (cut - 0.6 * rim) * 1.3;
		grad.y += cos(wave) * pale * 0.9;
		crease *= 1.0 - pale * 0.7;
		lip_wet = max(lip_wet, max(cut, pale * 0.4));
	}
	if (mouth.z > 0.0 && siphon.w <= 0.0) {
		float back = mouth.x - rest.z;
		float run = clamp(back / mouth.z, 0.0, 1.0);
		float line = mouth.y + mouth.w * back + mouth.z * (0.06 * sin(run * 4.5) + 0.012 * mid.x);
		float w = mouth.z * 0.022;
		float d = (rest.y - line) / w;
		float open = 1.0 - smoothstep(0.86, 1.0, back / mouth.z);
		float cut = exp(-d * d) * open;
		grad.y += 2.0 * d * cut * 1.1;
		float lip = exp(-pow(abs(d) - 2.6, 2.0) * 0.5) * open;
		grad.y += -sign(d) * (abs(d) - 2.6) * lip * 0.35;
		shade = max(shade, cut);
		lip_wet = max(lip_wet, exp(-d * d * 0.12) * open);
		if (jaw.x > 0.0) {
			// L'intérieur, là où la gueule s'ouvre : sombre et humide.
			float gap = (rest.y - line) / (mouth.z * 0.07);
			// La fente peinte se prolonge devant le museau : l'intérieur, non.
			float ahead = smoothstep(-0.3, -0.05, back / mouth.z);
			float inside = exp(-gap * gap) * open * ahead * clamp(jaw.x * 6.0, 0.0, 1.0);
			shade = max(shade, inside);
			lip_wet = max(lip_wet, inside);
			gullet = inside;
		}
	}
	if (nostril.w > 0.0) {
		vec3 v = (mirrored - nostril.xyz) / nostril.w * vec3(1.0, 1.35, 0.8);
		float q = length(v);
		vec3 dir = v / max(q, 1e-4) * vec3(sign(rest.x), 1.0, 1.0);
		float pit = 1.0 - smoothstep(0.55, 1.0, q);
		float ring = exp(-pow((q - 1.45) * 2.6, 2.0));
		grad += dir * (2.2 * pit * q - (q - 1.45) * ring * 1.6);
		shade = max(shade, pit);
		lip_wet = max(lip_wet, ring * 0.6);
	}
	if (orbit_count > 0) {
		// L'œil le plus proche, en rayons de cet œil : chacun a son orbite.
		float q = 1e6;
		vec3 from_eye = vec3(0.0, 1.0, 0.0);
		for (int i = 0; i < orbit_count; i++) {
			vec3 d = rest - orbits[i].xyz;
			float at = length(d) / orbits[i].w;
			if (at < q) {
				q = at;
				from_eye = d;
			}
		}
		float ring = 1.0 - smoothstep(1.02, 1.22, q);
		float halo = 1.0 - smoothstep(1.1, 2.4, q);
		// Rides concentriques autour de l'orbite.
		vec3 dir = normalize(from_eye);
		grad += dir * sin(q * 21.0 + mid.x * 5.0) * 0.30 * halo * smoothstep(1.12, 1.3, q);
		col = mix(col, color_edge * 1.3, halo * 0.45);
		// Un cerne, pas un anneau noir : paupière close, on ne doit pas lire un cercle.
		shade = max(shade, ring * 0.45);
		lip_wet = max(lip_wet, ring);
	}

	if (build_reveal < 1.0) {
		// Peau encore sans pigment hors des foyers.
		float near = 1e6;
		for (int i = 0; i < 5; i++) {
			near = min(near, distance(rest, build_foci[i]));
		}
		near += (noise_d(rest / (build_span * 0.05) + 3.0).x * 0.09 + mid.x * 0.02) * build_span;
		float spread = smoothstep(-0.03, 0.03, build_reveal * build_span * 0.62 - near);
		vec3 bare = mix(vec3(0.40, 0.20, 0.17), vec3(0.55, 0.36, 0.30), clamp(pattern + slow.x, 0.0, 1.0) * 0.6);
		col = mix(bare, col, spread);
		lamp *= spread;
		spore *= spread;
	}
	crease = clamp(crease, 0.0, 1.0);
	float hollow = clamp((0.5 - curve) * 1.6, 0.0, 1.0);
	vec3 deep = col * mix(vec3(0.38), blood * 0.55, 0.25 * scatter);
	col = mix(col, deep, crease * 0.66);
	col = mix(col, color_edge * 0.35, shade * 0.92);
	col = mix(col, blood * 0.07, gullet * 0.85);

	// Poussière dans les creux et sur le dos, boue sèche sur les membres.
	float dirt = 0.0;
	if (dust > 0.0) {
		float up = smoothstep(0.55, 0.95, dorsal);
		dirt = dust * clamp(up * (0.45 + broad.x * 1.3) + crease * 0.45 + slow.x * 0.35 + membrane * 1.5, 0.0, 1.0);
		float splash = height + mud_height * (broad.x * 0.8 + slow.x * 0.35);
		float mud = 1.0 - smoothstep(mud_height * 0.62, mud_height, splash);
		dirt = max(dirt, mud * step(0.001, mud_height) * (0.80 + 0.35 * mid.x) * (1.0 - 0.35 * crease));
		dirt = clamp(dirt, 0.0, 0.95) * (1.0 - lip_wet);
		col = mix(col, dust_color * (1.0 + slow.x * 0.5 + micro_tone * 0.3) * (1.0 - crease * 0.35), dirt);
	}

	// Un rayon d'aile est un tube très fin : le motif du corps s'y répéterait en pointillé. Il
	// s'efface sur le premier tiers, puis le rayon reste uni, à peine plus clair vers le bout.
	float plain = ray.x * smoothstep(0.02, 0.33, ray.y / max(ray.x, 1e-3));
	if (plain > 0.0) {
		col = mix(col, color_base * mix(0.62, 0.85, ray.y / max(ray.x, 1e-3)), plain);
		grad *= 1.0 - 0.85 * plain;
		lamp *= 1.0 - plain;
	}

	// Eau : film continu, plus épais dans les creux, et gouttes.
	float film = wetness * smoothstep(-0.45, 0.25, broad.x + hollow * 0.4 + 0.15);
	film = max(film, lip_wet * 0.75);
	float under = smoothstep(-0.02, 0.10, depth_under);
	// Le dos sèche d'abord, par grandes plaques ; le ventre, les plis et les creux en dernier.
	float upward = smoothstep(-0.5, 0.8, (mat3(INV_VIEW_MATRIX) * geo_n).y);
	float dries = mix(dorsal, upward, 0.55) - crease * 0.3 - hollow * 0.15;
	float soaked = smoothstep(-0.02, 0.09, soak - dries * 0.92 + broad.x * 0.10 + slow.x * 0.03)
			* smoothstep(0.02, 0.12, soak) * (1.0 - under);
	// L'eau tient par nappes : lisses là où elle reste, satinées autour.
	float pool = smoothstep(-0.12, 0.16, mid.x + broad.x * 0.6 + hollow * 0.2);
	film = max(film, soaked * (1.0 - dirt * 0.6));
	float bead = 0.0;
	vec3 bead_grad = vec3(0.0);
	// Trempée, toute peau porte des gouttes ; elles restent un peu après le film.
	// Un pelage boit l'eau : ni goutte posée, ni filet, ni vernis, seulement des mèches sombres et collées.
	float damp = smoothstep(0.0, 0.3, soak - dorsal * 0.45) * (1.0 - under) * (1.0 - fur);
	float bead_at = bead_size > 0.0 ? bead_size : plate_size * 0.9;
	float bead_fade = bead_size > 0.0 || damp > 0.0 ? cell_fade(px, bead_at) : 0.0;
	if (bead_size <= 0.0) {
		bead_fade *= damp;
	}
	if (bead_fade > 0.0) {
		float bb; vec3 bs; vec3 bt; vec3 br;
		cells(rest / bead_at + 47.0, 0.9, bb, bs, bt, br);
		float radius = mix(0.12, 0.44, br.y * br.y);
		float q = length(bt) / radius;
		if (q < 1.0 && br.x > 0.45) {
			bead = smoothstep(1.0, 0.85, q) * bead_fade;
			bead_grad = -bt / radius * 1.1 / sqrt(max(1.0 - q * q * 0.75, 0.1));
		}
	}
	// Ruissellement : de fins filets qui descendent les flancs.
	float run = 0.0;
	float run_fade = cell_fade(px, 0.03) * (1.0 - fur);
	if (soaked > 0.01 && run_fade > 0.0) {
		float line = noise_d(vec3(rest.x * 30.0, rest.y * 5.0 + TIME * 0.35, rest.z * 30.0)).x;
		run = smoothstep(0.075, 0.015, abs(line - 0.08)) * soaked * run_fade
				* smoothstep(0.2, 0.45, dorsal) * (1.0 - smoothstep(0.8, 0.98, dorsal));
	}
	// L'eau noie le grain : le reflet s'élargit en plages au lieu de pétiller.
	grad *= 1.0 - max(film * 0.35, soaked * (0.4 + 0.3 * pool)) * (1.0 - fur);
	vec3 n = bump(VERTEX, geo_n, rest, mix(grad, bead_grad, bead), unit_scale);
	// Un pixel ne regarde jamais l'envers de la peau.
	n = normalize(n + VIEW * max(0.0, 0.04 - dot(n, VIEW)));

	col = mix(col, vec3(0.78, 0.50, 0.42), build_edge * build_edge * 0.9);
	film = max(film, build_edge);
	lost *= 1.0 - build_edge;
	float rough = dry_roughness + micro_tone * 0.10 + slow.x * 0.12 + crease * 0.12 - wart_top * 0.05;
	rough = mix(max(rough + scuff, min(rough, 0.17)), 0.75, membrane);
	rough = mix(rough, 0.95, dirt);
	film *= 1.0 - crust;
	rough = mix(rough, 0.92, crust);
	rough = mix(rough, 0.20 + 0.10 * abs(slow.x), film);
	rough = mix(rough, 0.05, bead);
	rough = sqrt(rough * rough + lost * lost * 0.35 * (1.0 - film * 0.5));

	col *= mix(1.0, 0.72, film * (1.0 - soaked)); // une surface mouillée est plus sombre
	col *= mix(1.0, 0.8, bead);
	// Trempée, la peau perd la moitié de sa clarté et sa couleur se sature.
	float grey = dot(col, vec3(0.25, 0.65, 0.10));
	col = mix(col, max(mix(vec3(grey), col, mix(1.35, 1.12, fur)), vec3(0.0)) * 0.5, soaked);
	rough = mix(rough, mix(0.30, 0.15, pool) + 0.04 * abs(mid.x), soaked * (1.0 - crust));
	rough = mix(rough, 0.08, run);
	rough = mix(rough, max(rough, 0.48), fur);
	// Sous l'eau, l'absorption écrase tout : on relève la peau sans la faire luire.
	col = mix(col, col * 1.35 + vec3(0.003, 0.006, 0.006), under);
	if (sheen > 0.0) {
		float facing = clamp(dot(n, VIEW), 0.0, 1.0);
		vec3 film_tint = 0.5 + 0.5 * cos(6.2832 * (facing * 0.9 + rnd.x * 0.18 + vec3(0.62, 0.36, 0.10)));
		col = mix(col, col * (0.55 + film_tint * 1.1), sheen * t * (1.0 - belly * 0.6));
	}

	ALBEDO = clamp(col, vec3(0.003), vec3(0.9));
	// Le ciel dans l'eau : une large plage claire sur le contour du dessus, éteinte la nuit.
	float water_on = max(max(soaked * (0.45 + 0.55 * pool), bead), run) * (1.0 - crust) * (1.0 - 0.75 * fur);
	vec3 mirror = vec3(0.0);
	if (water_on > 0.0) {
		// Normale presque lisse : à 6 m le reflet doit tenir en une plage, pas en grains.
		vec3 wn = normalize(mat3(INV_VIEW_MATRIX) * normalize(mix(geo_n, n, 0.35)));
		vec3 wv = normalize(mat3(INV_VIEW_MATRIX) * VIEW);
		float sky = smoothstep(-0.05, 0.75, reflect(-wv, wn).y);
		float fresnel = 0.03 + pow(1.0 - clamp(dot(wn, wv), 0.0, 1.0), 3.0) * 0.9;
		float crown = pow(clamp(wn.y, 0.0, 1.0), 6.0) * pool * soaked * 0.025;
		mirror = vec3(0.50, 0.60, 0.74) * (sky * fresnel * 0.55 + crown) * water_on * (1.0 - 0.95 * night);
	}
	if (water_on > 0.0) {
		// Le mouillé brille : une lueur douce là où l'eau renvoie le haut du ciel, jamais une plaque.
		vec3 gn = normalize(mat3(INV_VIEW_MATRIX) * n);
		float up = reflect(-normalize(mat3(INV_VIEW_MATRIX) * VIEW), gn).y;
		mirror += vec3(0.80, 0.88, 1.0) * smoothstep(0.62, 1.0, up) * mix(0.55, 1.0, pool)
				* water_on * 0.09 * (1.0 - 0.95 * night);
	}
	float rim = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
	EMISSION = glow_color * lamp + vec3(0.55, 0.85, 0.30) * spore + mirror
			+ (col * 0.22 + vec3(0.025, 0.085, 0.085) * rim) * under * (1.0 - 0.85 * night);
	NORMAL = n;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	SPECULAR = mix(0.42, 0.55 - 0.15 * soaked + 0.2 * soaked * pool, film) * (1.0 - crease * 0.6) * (1.0 - shade * 0.7);
	// Le vernis suit la forme lisse du corps : trempé, il donne le grand reflet du soleil.
	CLEARCOAT = film * mix(0.7, 0.15 + 0.55 * pool, soaked) * (1.0 - fur);
	CLEARCOAT_ROUGHNESS = mix(0.12, 0.18, soaked);
	AO = (1.0 - crease * 0.45) * (1.0 - hollow * 0.35) * (1.0 - shade * 0.7);
	AO_LIGHT_AFFECT = 0.45;
	SSS_STRENGTH = scatter * (0.45 + 0.55 * thin) * (1.0 - dirt);
	BACKLIGHT = blood * (col + 0.06) * translucency * thin * thin * (1.0 - dirt) * 0.7;
}
