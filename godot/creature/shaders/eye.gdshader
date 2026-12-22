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

// Demi-largeur et demi-hauteurs de la fente des paupières, en rayons.
const float WIDE = 0.86;
const float HIGH = 0.50;
const float LOW = 0.46;

varying vec3 local;

// Distance (rayons) hors de l'amande ouverte ; négative dedans.
float outside(vec3 p) {
	vec2 q = mix(p.xy, vec2(p.y, p.x), lid_side);
	float u = clamp(q.x / WIDE, -1.0, 1.0);
	float arch = sqrt(max(1.0 - u * u, 0.0));
	float top = mix(HIGH, -LOW, lid) * arch;
	float low = -LOW * arch;
	float d = max(q.y - top, low - q.y);
	return max(d, abs(q.x) - WIDE);
}

void vertex() {
	local = VERTEX;
	if (shell > 0.5) {
		vec3 p = normalize(VERTEX);
		float d = outside(p);
		float rim = exp(-pow((d - 0.07) * 8.0, 2.0));
		// Arcade : un bourrelet au-dessus, qui avance et fait de l'ombre.
		float brow = exp(-pow((p.y - 0.62) * 3.6, 2.0)) * smoothstep(-0.1, 0.5, p.z);
		float r = 1.035 + 0.06 * rim + mix(0.15, 0.05, lid) * brow;
		// L'arrière rentre dans la tête.
		r = mix(0.9, r, smoothstep(-0.25, 0.2, p.z));
		float wrinkle = noise_d(p * 7.0).x * 0.04 * smoothstep(0.1, 0.4, d);
		VERTEX = p * (r + wrinkle);
		NORMAL = normalize(p + vec3(0.0, (p.y - 0.62) * brow * 1.1, 0.0));
	}
	// Les paupières closes s'aplatissent sur l'orbite (le globe avec elles) : pas de bille.
	float flat_to = 1.0 - 0.52 * lid * step(0.0, VERTEX.z);
	VERTEX.z *= flat_to;
	NORMAL = normalize(vec3(NORMAL.xy, NORMAL.z / flat_to));
}

void fragment() {
	vec3 p = normalize(local);
	float d_lid = outside(p);
	if (shell > 0.5) {
		if (d_lid < 0.0 && p.z > 0.0) {
			discard;
		}
		vec4 n = noise_d(p * 11.0);
		vec4 fine = noise_d(p * 29.0 + 3.0);
		// Plis concentriques autour de la fente, liseré sombre au bord.
		float fold = pow(0.5 + 0.5 * sin(d_lid * 34.0 + n.x * 4.0), 4.0) * smoothstep(0.08, 0.2, d_lid);
		vec3 skin = lid_color * max(0.75 + 0.5 * n.x + 0.3 * fine.x, 0.35) * (1.0 - 0.45 * fold);
		// Les mêmes petites écailles que sur la tête.
		float border; vec3 slope; vec3 to; vec3 rnd;
		cells(p * 7.0, 0.9, border, slope, to, rnd);
		skin *= mix(0.45, 1.0, smoothstep(0.0, 0.16, border)) * (0.8 + 0.4 * rnd.x);
		// Plus sombre autour de la fente, comme tout tour d'œil.
		skin *= mix(0.45, 1.0, smoothstep(0.05, 0.4, d_lid));
		float edge = 1.0 - smoothstep(0.015, 0.08, d_lid);
		ALBEDO = mix(skin, vec3(0.012, 0.008, 0.007), edge);
		ROUGHNESS = mix(0.68 + fine.x * 0.2, 0.3, edge);
		SPECULAR = 0.08;
		AO = 1.0 - 0.4 * fold;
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
		// La nuit, la pupille s'ouvre : la fente devient une amande large.
		vec2 h = mix(pupil, max(pupil, vec2(max(pupil.x, pupil.y) * 0.7)), night * 0.6);
		float thin = clamp(1.0 - min(h.x, h.y) / max(h.x, h.y), 0.0, 1.0);
		float long_at = h.y > h.x ? q.y / h.y : q.x / h.x;
		float squeeze = max(1.0 - thin * 0.75 * long_at * long_at, 0.12);
		if (h.y > h.x) { h.x *= squeeze; } else { h.y *= squeeze; }
		float e = length(q / h) * (1.0 + grain * 0.10);
		vec3 col = mix(iris_inner, iris_outer, smoothstep(0.30, 0.95, d + fibre * 0.30));
		col *= max(1.0 + fibre * 1.5, 0.15);
		// Collerette claire, déchiquetée, et taches sombres.
		col = mix(col, iris_inner * 1.35, exp(-pow((d - 0.42 - fibre * 0.12) * 9.0, 2.0)) * 0.7);
		col *= 1.0 - 0.7 * smoothstep(0.16, 0.34, speck) * smoothstep(0.25, 0.5, d);
		col = mix(col, iris_inner * 1.4, exp(-pow((e - 1.2) * 5.0, 2.0)) * 0.45);
		col = min(col, vec3(0.45));
		col = mix(col, min(sclera, vec3(0.05)) * (1.0 + speck), smoothstep(0.93, 1.03, d));
		col *= 1.0 - 0.8 * exp(-pow((d - 0.98) * 8.0, 2.0));
		float hole = smoothstep(0.88, 1.04, e);
		col *= hole;
		// Ombre de la paupière du haut sur le globe.
		float under = smoothstep(-0.30, 0.0, d_lid);
		ALBEDO = col * (1.0 - 0.75 * under);
		ROUGHNESS = 0.03;
		SPECULAR = 0.5;
		SSS_STRENGTH = 0.0;
		// Éclat nocturne : le tapis, au fond de la pupille, ne renvoie que vers la lumière d'où elle
		// vient. Il faut donc viser presque dans l'axe de l'œil : un reste à 20°, rien à 60°.
		vec3 axis = normalize(mat3(VIEW_MATRIX * MODEL_MATRIX) * vec3(0.0, 0.0, 1.0));
		float off = acos(clamp(dot(axis, VIEW), -1.0, 1.0)) / radians(14.0);
		float back = exp(-off * off);
		vec3 tone = shine_tone * mix(vec3(1.0), vec3(0.6, 0.95, 1.5), smoothstep(0.15, 1.2, off));
		// Un croissant du côté opposé au reflet, grenu : jamais un disque plein.
		float side = 0.35 + 0.65 * smoothstep(0.55, -0.55, (q.x * -0.5 + q.y * 0.85) / max(h.x, h.y));
		float deep = (1.0 - smoothstep(0.35, 1.05, e)) * side * clamp(0.8 + 2.0 * grain, 0.2, 1.6);
		EMISSION = tone * deep * back * night * max(shine, 0.3) * 0.7 * (1.0 - under);
	}
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * clamp(dot(NORMAL, LIGHT), 0.0, 1.0) / PI;
	vec3 h = normalize(VIEW + LIGHT);
	float toward = clamp(dot(NORMAL, h), 0.0, 1.0);
	if (ROUGHNESS < 0.1) {
		// Cornée mouillée : un point net, et un second, faible, plus large.
		float glint = smoothstep(0.9955, 0.9982, toward) * 1.6 + pow(toward, 200.0) * 0.06;
		SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * glint * step(0.0, dot(NORMAL, LIGHT));
	} else {
		SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * pow(toward, mix(80.0, 8.0, ROUGHNESS)) * 0.04
				* step(0.0, dot(NORMAL, LIGHT));
	}
}
