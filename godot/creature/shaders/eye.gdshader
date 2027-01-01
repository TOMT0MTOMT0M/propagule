shader_type spatial;
render_mode cull_back;
// Œil et ses paupières. Axe optique = +Z local, sphère de rayon 1. `shell` = 0 : le globe, iris
// peint sous une cornée ; 1 : la coque de peau percée en amande (paupières et arcade), qui
// recouvre le globe et se referme au clignement.

#include "organic.gdshaderinc"

uniform float shell = 0.0;
uniform vec3 iris_inner : source_color = vec3(0.55, 0.33, 0.08);
uniform vec3 iris_outer : source_color = vec3(0.16, 0.08, 0.03);
uniform vec3 sclera : source_color = vec3(0.10, 0.07, 0.05);
uniform vec2 pupil = vec2(0.22, 0.12); // demi-axes horizontal, vertical : fente, barre ou rond
uniform float iris_size = 0.72;
uniform vec3 lid_color : source_color = vec3(0.12, 0.09, 0.07);
uniform float lid = 0.0; // 0 ouvert, 1 fermé
uniform float lid_side = 0.0; // 1 : la paupière se ferme de côté
uniform float shine = 0.0; // tapis réfléchissant, pour les yeux de nuit
uniform vec3 shine_tone : source_color = vec3(0.45, 0.95, 0.55);
uniform float night = 0.0; // 0 jour, 1 nuit : seul moment où le tapis répond
uniform float glow = 0.0; // lueur propre de l'iris, pour qu'un œil lointain reste un point clair

// La paupière est un morceau de la peau voisine : mêmes réglages que `skin.gdshader` (copiés
// par `living_skin.gd`), et mêmes écailles, prises à la position de repos de la tête.
group_uniforms hide;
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
uniform float back_shade = 0.0;
uniform float fur = 0.0;
uniform float plate_size = 0.01;
uniform float head_plates = 1.0;
uniform float plate_depth = 0.1;
uniform float plate_edge = 0.25;
uniform float plate_tilt = 0.0;
uniform float plate_jitter = 0.9;
uniform float micro_ratio = 4.3;
uniform float micro_depth = 0.08;
uniform float dry_roughness = 0.7;
uniform float scatter = 0.5;
uniform vec3 blood : source_color = vec3(0.75, 0.22, 0.14);
uniform float face_mask = 0.0;
uniform vec3 mask_color : source_color = vec3(0.55, 0.50, 0.42);
uniform float soak = 0.0;
uniform float unit_scale = 1.0;
uniform vec4 mouth = vec4(0.0);
uniform vec4 coat_here = vec4(0.5, 0.7, 0.0, 0.5); // attributs cuits de la peau autour de l'œil
uniform vec3 dorsal_slope = vec3(0.0); // de combien `coat_here.y` change par mètre, au repos
uniform mat4 rest_place = mat4(1.0); // du repère de l'œil au repos du corps
// 1 : la peau du corps porte une paupière qui se ferme par-dessus (`skin_body.gdshaderinc`) ; la coque s'efface
// dessous à mesure, et une seule surface reste à voir. 0 : la coque se ferme seule (œil sans capuchon).
uniform float hooded = 0.0;
uniform float halo = 0.30; // cerne sombre que la peau porte autour de chaque œil
group_uniforms;

// Demi-largeur et demi-hauteurs de la fente des paupières, en rayons.
const float WIDE = 0.86;
const float SKY_LEFT = 0.24; // ce qui reste du ciel dans la cornée, 0,5 : un miroir d'eau
const float HIGH = 0.50;
const float LOW = 0.46;

// Hauteur, en rayons, où les deux paupières se rejoignent.
const float MEET = -0.21;
// Paupières plus écartées : 0 pour un œil ordinaire.
uniform float gape = 0.0;

varying vec3 local;
varying vec3 rest;
varying float eye_radius; // rayon du globe dans le monde
varying float spark; // part du soleil que la cornée renvoie : éteinte sous la paupière du haut et dans la larme

vec2 lid_plane(vec3 p) {
	vec2 q = mix(p.xy, vec2(p.y, p.x), lid_side);
	// La fente fermée penche à peine ; davantage, elle se lisait comme la fente d'une vis.
	q.y -= 0.05 * q.x * lid;
	return q;
}

float arch_at(float x) {
	float u = clamp(x / WIDE, -1.0, 1.0);
	return sqrt(max(1.0 - u * u, 0.0));
}

// Distance (rayons) hors de l'amande ouverte ; négative dedans.
float outside(vec3 p) {
	vec2 q = lid_plane(p);
	float arch = arch_at(q.x);
	float top = mix(HIGH * (1.0 + gape), MEET, lid) * arch;
	float low = mix(-LOW * (1.0 + gape), MEET, lid) * arch;
	float d = max(q.y - top, low - q.y);
	return max(d, abs(q.x) - WIDE);
}

// Hauteur de la paupière au-dessus du globe, en rayons, à la direction `p` et à la distance `d` de
// son bord. Au bord, elle passe sous la surface du globe : aucun jour entre les deux, de quelque côté
// qu'on regarde. Puis l'ourlet s'arrondit, le pli de la paupière du haut le suit, et la peau
// redescend vers la joue.
float lid_rise(vec3 p, float d) {
	float hem = smoothstep(-0.05, 0.09, d) * mix(0.115, 0.05, lid);
	float tuck = max(smoothstep(0.20, 0.75, d), 1.0 - smoothstep(0.10, 0.50, p.z)) * 0.045;
	float upper = smoothstep(0.0, 0.45, lid_plane(p).y);
	float to_furrow = (d - 0.15) * 16.0;
	float to_brow = (d - 0.27) * 6.0;
	float furrow = exp(-to_furrow * to_furrow) * 0.022 * (1.0 - lid);
	float brow = exp(-to_brow * to_brow) * mix(0.075, 0.03, lid);
	// Fermée, les deux bords se touchent au-dessus du globe, jamais dessous.
	return mix(-0.035, 0.015, lid) + hem - tuck * (1.0 - 0.7 * lid) + upper * (brow - furrow);
}

void vertex() {
	local = VERTEX;
	eye_radius = length(MODEL_MATRIX[0].xyz);
	if (shell > 0.5) {
		vec3 p = normalize(VERTEX);
		float d = outside(p);
		float r = 1.0 + lid_rise(p, d);
		// Fermée, elle s'étale sur le pourtour : son bord passe sous la peau, on ne lit pas de disque.
		r += 0.17 * lid * (1.0 - smoothstep(0.45, 0.95, p.z));
		r = mix(r, 0.96, hooded * smoothstep(0.0, 0.5, lid));
		// L'arrière rentre dans la tête, toujours autour du globe.
		r = mix(0.93, r, smoothstep(-0.25, 0.2, p.z));
		float wrinkle = noise_d(p * 7.0).x * 0.04 * smoothstep(0.1, 0.4, d);
		VERTEX = p * (r + wrinkle);
		// La sphère seule : le relief de l'ourlet et du pli s'ajoute par pixel.
		NORMAL = p;
		// Fermée, la paupière prend la lumière comme la joue : presque à plat.
		NORMAL = normalize(mix(NORMAL, vec3(0.0, 0.0, 1.0), 0.45 * lid * smoothstep(0.0, 0.5, p.z)));
	} else {
		// Le dos du globe se retire : au bout d'un pédoncule, il dépassait sous la paupière.
		VERTEX *= mix(0.84, 1.0, smoothstep(-0.10, 0.35, VERTEX.z));
		VERTEX *= 1.0 - 0.07 * hooded * smoothstep(0.0, 0.5, lid);
	}
	// L'œil clos garde son volume : le maillage du corps porte le relief des paupières ouvertes, et une
	// coque aplatie passait dessous ; l'ombre sous ce rebord dessinait deux traits noirs, un bouton.
	if (shell > 0.5) {
		// La peau glisse : le grain de la paupière descend (ou remonte) avec elle.
		vec2 q = lid_plane(normalize(local));
		float arch = arch_at(q.x);
		float upper = smoothstep(MEET - 0.05, MEET + 0.05, q.y);
		float travel = mix(MEET + LOW, HIGH - MEET, upper) * arch * mix(-1.0, 1.0, upper);
		float held = 1.0 - smoothstep(0.55, 1.0, abs(q.y - MEET));
		vec3 slid = VERTEX + vec3(0.0, travel * held * lid, 0.0);
		rest = (rest_place * vec4(slid, 1.0)).xyz;
	}
}

// Normale d'une surface soulevée de `height` mètres : comme `bump`, sur une hauteur déjà connue.
vec3 relief(vec3 view_pos, vec3 n, float height) {
	vec3 sx = dFdx(view_pos), sy = dFdy(view_pos);
	vec3 r1 = cross(sy, n), r2 = cross(n, sx);
	float det = dot(sx, r1);
	vec3 raised = abs(det) * n - sign(det) * (dFdx(height) * r1 + dFdy(height) * r2);
	float size = length(raised);
	return size > 1e-20 ? raised / size : n;
}

void fragment() {
	vec3 p = normalize(local);
	float d_lid = outside(p);
	spark = 1.0;
	if (shell > 0.5) {
		if (d_lid < 0.0 && p.z > 0.0) {
			discard;
		}
		// Le même calcul que la peau (`skin.gdshader`), pour que les écailles se raccordent.
		float px = max(length(dFdx(rest)), length(dFdy(rest)));
		vec4 slow = noise_d(rest / (plate_size * 9.0));
		vec4 broad = noise_d(rest / (plate_size * 38.0) + 5.7);
		vec4 mid = noise_d(rest / (plate_size * 3.1) + 71.0);
		float border = 1.0; vec3 slope = vec3(0.0); vec3 to = vec3(0.0); vec3 rnd = vec3(0.5);
		// L'œil est sur la tête : la taille de ses écailles, comme sur la joue.
		float tile = plate_size * head_plates;
		float fade = 1.0 - smoothstep(0.22, 0.6, px / tile);
		float micro = tile / micro_ratio;
		float micro_fade = 1.0 - smoothstep(0.22, 0.6, px / micro);
		// Comme la peau : sous le pixel, les écailles ne se calculent plus.
		if (fade > 0.0 || micro_fade > 0.0 || (face_mask > 0.0 && mouth.z > 0.0)) {
			cells((rest + slow.yzw * plate_size * 0.35) / tile, plate_jitter, border, slope, to, rnd);
		}
		float t = clamp(border / plate_edge, 0.0, 1.0);
		float depth = plate_depth * (0.75 + 0.5 * rnd.x);
		// Écailles de paupière : les mêmes, un peu moins creusées (la peau y est souple).
		vec3 grad = slope * depth * 1.5 * (1.0 - t) / plate_edge * fade;
		grad += (vec3(0.0, 0.0, -1.0) * plate_tilt + (rnd - 0.5) * plate_tilt * 0.9) * fade * 0.7;
		float groove = pow(1.0 - t, 3.0);
		float crease = groove * fade * clamp(plate_depth * 5.0, 0.0, 1.0);
		float micro_tone = 0.0;
		if (micro_fade > 0.0) {
			float mb; vec3 ms; vec3 mt; vec3 mr;
			cells(rest / micro + 19.0, 1.0, mb, ms, mt, mr);
			float m = clamp(mb / 0.3, 0.0, 1.0);
			grad += ms * micro_depth * 2.0 * (1.0 - m) / 0.3 * micro_fade * mix(1.0, 0.4, groove);
			crease += pow(1.0 - m, 3.0) * micro_fade * micro_depth * 1.6;
			micro_tone = (mr.y - 0.5) * micro_fade;
		}
		float pat = coat_here.x + mid.x * 0.10;
		// La joue s'éclaircit vers le bas : la paupière suit la même pente, sinon un disque d'une seule
		// teinte s'y découpe.
		float dor = coat_here.y + dot(rest - rest_place[3].xyz, dorsal_slope) * lid + slow.x * 0.10;
		// Le poil ras de la paupière, vers l'arrière et vers le bas, comme celui de la joue.
		float strands = 0.0;
		if (fur > 0.0) {
			float lock_seen = 1.0 - smoothstep(0.5, 1.0, px / 0.006);
			for (int k = -2; k <= 2 && lock_seen > 0.0; k++) {
				strands += noise_d(rest / 0.0042 + vec3(0.0, -0.33, -0.94) * float(k) * 0.9).x * 0.34 * lock_seen;
			}
		}
		pat += strands * 0.20 * fur;
		float mark = smoothstep(mark_level - mark_soft, mark_level + mark_soft, pat);
		float edge_rim = exp(-pow((pat - mark_level + mark_soft * 1.6) / (mark_soft * 1.8 + 0.03), 2.0));
		float belly = 1.0 - smoothstep(belly_level - belly_soft, belly_level + belly_soft, dor);
		vec3 col = color_base * (1.0 + broad.x * mottle * 1.4 + mid.x * mottle);
		col = mix(col, color_edge, edge_rim * edge_amount * (1.0 - belly));
		col = mix(col, color_mark * (1.0 + slow.x * mottle), mark * mark_amount * (1.0 - belly * 0.75));
		col = mix(col, color_belly * (1.0 + slow.x * mottle * 0.6), belly * mix(1.0, 0.55, mark * mark_amount));
		col *= 1.0 - back_shade * smoothstep(0.48, 0.95, dor + broad.x * 0.10);
		col *= 1.0 + clamp(strands, -0.6, 0.6) * 0.55 * fur;
		col *= 1.0 + (rnd.z - 0.5) * 0.30 * fade + micro_tone * 0.22;
		col = mix(col, col * (0.6 + blood * 1.3), (coat_here.z * coat_here.z * 0.28 + belly * 0.12) * scatter * (1.0 - fur * lid));
		if (face_mask > 0.0 && mouth.z > 0.0) {
			float front = smoothstep(mouth.x - mouth.z * 1.55, mouth.x - mouth.z * 1.15, rest.z + mid.x * mouth.z * 0.35);
			col = mix(col, mask_color * (1.0 + slow.x * 0.35) * (1.0 - groove * 0.35), front * face_mask);
		}
		col = mix(col, color_edge * 1.3, halo);

		// Fermée : deux plis qui suivent la fente, au-dessus et au-dessous.
		vec2 q = lid_plane(p);
		float from_meet = q.y - MEET * arch_at(q.x);
		float within = 1.0 - smoothstep(0.55, 0.95, abs(q.x));
		float fold = (exp(-pow((from_meet - 0.30) * 13.0, 2.0)) + 0.6 * exp(-pow((from_meet - 0.55) * 14.0, 2.0))
				+ 0.7 * exp(-pow((from_meet + 0.24) * 15.0, 2.0))) * within * lid;
		crease = clamp(crease + fold * mix(0.32, 0.20, fur), 0.0, 1.0);
		col = mix(col, col * vec3(0.30), crease * 0.72);
		// Les deux bords de paupière, bombés par le pli, accrochent un peu la lumière.
		float lips = (exp(-pow((from_meet - 0.09) * 20.0, 2.0)) + 0.7 * exp(-pow((from_meet + 0.085) * 22.0, 2.0)))
				* within * lid * (1.0 - fur);
		col = col * (1.0 + 0.16 * lips) + vec3(0.004, 0.003, 0.003) * lips;
		// Liseré au bord quand l'œil est ouvert ; fermé, un pli de la peau, plus fin et plus pâle vers
		// ses deux bouts : un trait noir d'un bord à l'autre fait une vis.
		float edge = 1.0 - smoothstep(0.012, mix(0.05, 0.034, lid), max(d_lid, 0.0));
		edge *= mix(1.0, 0.82 * (1.0 - smoothstep(mix(0.30, 0.12, fur), mix(0.84, 0.74, fur), abs(q.x))), lid);
		float open_ring = (1.0 - smoothstep(0.05, 0.3, d_lid)) * (1.0 - lid);
		// Le bord d'une paupière à poil est nu et sombre.
		col *= 1.0 - mix(0.4, 0.72, fur) * open_ring;
		float wet = smoothstep(-0.02, 0.12, soak - coat_here.y * 0.9) * smoothstep(0.02, 0.12, soak);
		col *= mix(1.0, 0.45, wet);
		ALBEDO = mix(clamp(col, vec3(0.004), vec3(0.9)), mix(vec3(0.008, 0.005, 0.004), col * 0.16, lid), edge);
		// L'épaisseur de la paupière : la pente de sa hauteur, au pixel près, là où le maillage
		// n'a que quelques sommets.
		vec3 hide_normal = relief(VERTEX, normalize(NORMAL), lid_rise(p, d_lid) * eye_radius);
		NORMAL = bump(VERTEX, hide_normal, rest, grad, unit_scale);
		float rough = dry_roughness + micro_tone * 0.10 + slow.x * 0.12 + crease * 0.12;
		// Le bord touche le globe : une muqueuse, mouillée.
		ROUGHNESS = clamp(mix(mix(rough, 0.16, wet), mix(0.34, 0.22, lid), edge), 0.12, 1.0);
		SPECULAR = mix(0.3 * (1.0 - 0.6 * crease), 0.24, edge * (1.0 - lid));
		AO = (1.0 - crease * 0.55) * (1.0 - 0.3 * open_ring);
		AO_LIGHT_AFFECT = 0.45;
		EMISSION = vec3(0.0);
	} else {
		// Réfraction : on enfonce le plan de l'iris derrière la cornée.
		vec3 v = normalize((inverse(VIEW_MATRIX * MODEL_MATRIX) * vec4(VIEW, 0.0)).xyz);
		vec3 r = refract(-v, p, 1.0 / 1.33);
		float depth = max(p.z - 0.62, 0.0);
		vec2 q = p.xy + r.xy / max(-r.z, 0.35) * depth * 0.8;
		if (p.z < 0.62) { q = p.xy; }
		float d = length(q) / iris_size;
		float a = atan(q.y, q.x);
		vec2 ring = vec2(cos(a), sin(a));
		float fibre = noise_d(vec3(ring * 19.0, d * 2.0)).x + 0.7 * noise_d(vec3(ring * 43.0, d * 4.5)).x;
		float speck = noise_d(vec3(q * 9.0, 2.7)).x;
		float grain = noise_d(vec3(q * 23.0, 7.1)).x;
		// La fente ou la barre s'effile aux deux bouts ; un rond reste un rond.
		// La nuit, la pupille s'ouvre : le rond s'élargit, la fente et la barre s'arrondissent.
		vec2 h = mix(pupil, max(pupil, vec2(0.46)), night * 0.9);
		float thin = clamp(1.0 - min(h.x, h.y) / max(h.x, h.y), 0.0, 1.0);
		float long_at = h.y > h.x ? q.y / h.y : q.x / h.x;
		float squeeze = max(1.0 - thin * 0.75 * long_at * long_at, 0.12);
		if (h.y > h.x) { h.x *= squeeze; } else { h.y *= squeeze; }
		float e = length(q / h) * (1.0 + grain * 0.04);
		vec3 col = mix(iris_inner, iris_outer, smoothstep(0.30, 0.95, d + fibre * 0.30));
		col *= max(1.0 + fibre * 1.5, 0.15);
		// Collerette claire, déchiquetée, et taches sombres.
		col = mix(col, iris_inner * 1.35, exp(-pow((d - 0.42 - fibre * 0.12) * 9.0, 2.0)) * 0.7);
		col *= 1.0 - 0.7 * smoothstep(0.16, 0.34, speck) * smoothstep(0.25, 0.5, d);
		col = mix(col, iris_inner * 1.4, exp(-pow((e - 1.2) * 5.0, 2.0)) * 0.45);
		col = min(col, vec3(0.62));
		col = mix(col, min(sclera, vec3(0.05)) * (1.0 + speck), smoothstep(0.93, 1.03, d));
		col *= 1.0 - 0.8 * exp(-pow((d - 0.98) * 8.0, 2.0));
		float hole = smoothstep(0.88, 1.04, e);
		col *= hole;
		// La paupière du haut et ses cils font de l'ombre sur le tiers haut du globe ; celle du bas, un filet.
		float under = smoothstep(-0.30, 0.0, d_lid);
		vec2 slit = lid_plane(p);
		float top = mix(HIGH * (1.0 + gape), MEET, lid) * arch_at(slit.x);
		float brow = smoothstep(-0.36, 0.02, slit.y - top);
		ALBEDO = col * (1.0 - 0.80 * brow) * (1.0 - 0.45 * smoothstep(-0.12, 0.0, d_lid));
		// La larme remonte contre la paupière du bas : un liseré qui accroche le ciel.
		float tear = smoothstep(-0.09, -0.02, d_lid) * smoothstep(0.0, -0.2, slit.y) * (1.0 - lid);
		vec3 rise = mat3(VIEW_MATRIX * MODEL_MATRIX) * mix(vec3(0.0, 1.0, 0.0), vec3(1.0, 0.0, 0.0), lid_side);
		NORMAL = normalize(normalize(NORMAL) + rise / max(length(rise), 1e-6) * 0.5 * tear);
		ROUGHNESS = 0.03;
		// Un miroir plein montrait le ciel entier dans le noir de la pupille : une bille chromée. La tête, l'arcade
		// et les cils en cachent presque tout ; il reste un voile du haut du ciel, rien du sol.
		vec3 seen = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL);
		SPECULAR = mix(0.03, SKY_LEFT, smoothstep(0.10, 0.85, seen.y)) * (1.0 - 0.85 * brow) * (1.0 - 0.5 * tear);
		spark = (1.0 - 0.9 * smoothstep(0.35, 0.85, brow)) * (1.0 - smoothstep(0.0, 0.08, tear));
		SSS_STRENGTH = 0.0;
		// Éclat nocturne : le tapis, au fond de la pupille, ne renvoie que vers la lumière d'où elle
		// vient. Il faut donc viser presque dans l'axe de l'œil : un reste à 20°, rien à 60°.
		vec3 axis = normalize(mat3(VIEW_MATRIX * MODEL_MATRIX) * vec3(0.0, 0.0, 1.0));
		float off = acos(clamp(dot(axis, VIEW), -1.0, 1.0)) / radians(14.0);
		float back = exp(-off * off);
		vec3 tone = shine_tone * mix(vec3(1.0), vec3(0.6, 0.95, 1.5), smoothstep(0.15, 1.2, off));
		// Un dégradé doux, plein au centre de la pupille et éteint avant son bord : aucun grain.
		float away = length(q / h);
		float deep = 1.0 - smoothstep(0.0, 1.15, away);
		deep = 0.25 * (1.0 - smoothstep(0.6, 1.05, away)) + 0.85 * deep * deep;
		EMISSION = tone * deep * back * night * max(shine, 0.3) * 0.75 * (1.0 - under);
		EMISSION += ALBEDO * glow;
	}
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * clamp(dot(NORMAL, LIGHT), 0.0, 1.0) / PI;
	vec3 h = normalize(VIEW + LIGHT);
	float toward = clamp(dot(NORMAL, h), 0.0, 1.0);
	if (shell < 0.5) {
		// Cornée mouillée : un seul point, net, sans halo.
		float glint = smoothstep(0.9975, 0.9988, toward) * 1.3 * spark;
		SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * glint * step(0.0, dot(NORMAL, LIGHT));
	} else {
		SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * pow(toward, mix(90.0, 6.0, ROUGHNESS))
				* mix(0.25, 0.02, smoothstep(0.1, 0.6, ROUGHNESS)) * step(0.0, dot(NORMAL, LIGHT));
	}
}
