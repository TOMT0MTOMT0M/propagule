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
varying vec4 knot; // articulation la plus proche, force des fronces
varying vec2 ray; // part de rayon d'aile (0 ou 1), place de la racine (0) au bout (1)

// Un détail s'efface quand sa cellule passe de deux pixels à un seul.
float cell_fade(float px, float size) {
	return 1.0 - smoothstep(0.5, 1.0, px / size);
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

	if (knot.w > 0.01) {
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

	// 2. Plaques ou écailles.
	float border; vec3 slope; vec3 to; vec3 rnd;
	cells((rest + slow.yzw * plate_size * 0.35) / plate_size, plate_jitter, border, slope, to, rnd);
	float fade = 1.0 - smoothstep(0.22, 0.6, px / plate_size);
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
	float micro_fade = 1.0 - smoothstep(0.22, 0.6, px / micro);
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
		dirt = dust * clamp(up * (0.45 + broad.x * 1.3) + crease * 0.45 + slow.x * 0.35, 0.0, 1.0);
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
	float damp = smoothstep(0.0, 0.3, soak - dorsal * 0.45) * (1.0 - under);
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
	float run_fade = cell_fade(px, 0.03);
	if (soaked > 0.01 && run_fade > 0.0) {
		float line = noise_d(vec3(rest.x * 30.0, rest.y * 5.0 + TIME * 0.35, rest.z * 30.0)).x;
		run = smoothstep(0.075, 0.015, abs(line - 0.08)) * soaked * run_fade
				* smoothstep(0.2, 0.45, dorsal) * (1.0 - smoothstep(0.8, 0.98, dorsal));
	}
	// L'eau noie le grain : le reflet s'élargit en plages au lieu de pétiller.
	grad *= 1.0 - max(film * 0.35, soaked * (0.4 + 0.3 * pool));
	vec3 n = bump(VERTEX, geo_n, rest, mix(grad, bead_grad, bead), unit_scale);
	// Un pixel ne regarde jamais l'envers de la peau.
	n = normalize(n + VIEW * max(0.0, 0.04 - dot(n, VIEW)));

	col = mix(col, vec3(0.78, 0.50, 0.42), build_edge * build_edge * 0.9);
	film = max(film, build_edge);
	lost *= 1.0 - build_edge;
	float rough = dry_roughness + micro_tone * 0.10 + slow.x * 0.12 + crease * 0.12 - wart_top * 0.05;
	rough = mix(rough, 0.95, dirt);
	film *= 1.0 - crust;
	rough = mix(rough, 0.92, crust);
	rough = mix(rough, 0.20 + 0.10 * abs(slow.x), film);
	rough = mix(rough, 0.05, bead);
	rough = sqrt(rough * rough + lost * lost * 0.35 * (1.0 - film * 0.5));

	col *= mix(1.0, 0.72, film * (1.0 - soaked)); // une surface mouillée est plus sombre
	col *= mix(1.0, 0.8, bead);
	// Trempée, la peau fonce franchement et sa couleur se sature.
	float grey = dot(col, vec3(0.25, 0.65, 0.10));
	col = mix(col, max(mix(vec3(grey), col, 1.35), vec3(0.0)) * 0.36, soaked);
	rough = mix(rough, mix(0.30, 0.15, pool) + 0.04 * abs(mid.x), soaked * (1.0 - crust));
	rough = mix(rough, 0.08, run);
	// Sous l'eau, l'absorption écrase tout : on relève la peau sans la faire luire.
	col = mix(col, col * 1.35 + vec3(0.003, 0.006, 0.006), under);
	if (sheen > 0.0) {
		float facing = clamp(dot(n, VIEW), 0.0, 1.0);
		vec3 film_tint = 0.5 + 0.5 * cos(6.2832 * (facing * 0.9 + rnd.x * 0.18 + vec3(0.62, 0.36, 0.10)));
		col = mix(col, col * (0.55 + film_tint * 1.1), sheen * t * (1.0 - belly * 0.6));
	}

	ALBEDO = clamp(col, vec3(0.003), vec3(0.9));
	// Le ciel dans l'eau : une large plage claire sur le contour du dessus, éteinte la nuit.
	float water_on = max(max(soaked * (0.45 + 0.55 * pool), bead), run) * (1.0 - crust);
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
	CLEARCOAT = film * mix(0.7, 0.15 + 0.55 * pool, soaked);
	CLEARCOAT_ROUGHNESS = mix(0.12, 0.18, soaked);
	AO = (1.0 - crease * 0.45) * (1.0 - hollow * 0.35) * (1.0 - shade * 0.7);
	AO_LIGHT_AFFECT = 0.45;
	SSS_STRENGTH = scatter * (0.45 + 0.55 * thin) * (1.0 - dirt);
	BACKLIGHT = blood * (col + 0.06) * translucency * thin * thin * (1.0 - dirt) * 0.7;
}
