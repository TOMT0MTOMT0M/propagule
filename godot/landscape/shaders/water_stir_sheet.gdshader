shader_type spatial;
// L'eau qu'un corps soulève en tombant (`water_stir_burst.gd`) : une nappe déchirée, ou le jet qui remonte
// ensuite. Chaque rangée du maillage est partie à son instant et vole librement depuis : le bord le premier, le
// pied le dernier. La nappe s'étire donc, et c'est l'étirement qui la troue.
// De l'eau claire : le film laisse voir derrière lui et ne renvoie que ce que l'angle lui fait renvoyer ; les
// ourlets et les filets sont des cylindres d'eau, brillants ; le blanc ne vient que de l'eau hachée.
// Les longueurs sont en mètres et jamais plus fines qu'un pixel : un filet trop fin s'efface, il ne clignote pas.
render_mode cull_disabled, depth_draw_never, specular_schlick_ggx;

#include "res://landscape/shaders/water_stir_burst.gdshaderinc"

uniform float column = 0.0; // 0 : la nappe ; 1 : le jet
uniform float span = 0.18; // durée du jaillissement (s)
uniform float body = 1.0; // ce qui reste de matière : faible pour une petite entrée
uniform float scale = 1.0; // taille de l'eau, 1 pour un corps de 230 kg
uniform float area = 1.6; // surface (m²) à partir de laquelle la nappe étirée se troue

varying vec2 grain; // la place dans l'eau, qui la suit : tour, puis 0 au bord et 1 au pied
varying vec3 along; // ce que vaut un tour, en mètres (repère de la vue)
varying vec3 down; // du bord au pied, de même
varying float tall; // hauteur sur l'eau (m)
varying float broad; // distance à l'axe de la chute (m)

// « Hash without Sine » de David Hoskins (MIT, © 2014) : https://www.shadertoy.com/view/4djSRW
float hash(vec2 p) {
	vec3 q = fract(p.xyx * 0.1031 + draw * 0.071);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Bruit lisse, refermé après `loops` cases dans le tour. Rend sa valeur, puis sa pente par case.
vec3 noise(vec2 p, float loops) {
	vec2 cell = floor(p);
	vec2 f = p - cell;
	vec2 u = f * f * (3.0 - 2.0 * f);
	vec2 slope = 6.0 * f * (1.0 - f);
	float left = mod(cell.x, loops);
	float right = mod(cell.x + 1.0, loops);
	float a = hash(vec2(left, cell.y));
	float b = hash(vec2(right, cell.y));
	float c = hash(vec2(left, cell.y + 1.0));
	float d = hash(vec2(right, cell.y + 1.0));
	float k = a - b - c + d;
	return vec3(a + (b - a) * u.x + (c - a) * u.y + k * u.x * u.y, slope * vec2(b - a + k * u.y, c - a + k * u.x));
}

// Un filet rond de demi-largeur `wide` (m) vu à la distance signée `off` de son axe : ce qu'il couvre, et où l'on
// est en travers de lui, de -1 à 1. Sous le pixel, il garde un pixel, pâlit d'autant et perd son modelé.
vec2 tube(float off, float wide, float pixel) {
	float drawn = max(wide, 0.75 * pixel);
	float cover = (1.0 - smoothstep(drawn - 0.6 * pixel, drawn + 0.6 * pixel, abs(off))) * min(wide / drawn, 1.0);
	return vec2(cover, clamp(off / drawn, -0.92, 0.92) * smoothstep(0.8, 3.5, wide / pixel));
}

vec3 place(float turn, float foot) {
	float part = foot * min(clock, span) / span;
	float age = max(clock - part * span, 0.0);
	float a = turn * TAU;
	vec2 way = vec2(cos(a), sin(a));
	float up;
	vec2 at;
	if (column > 0.5) {
		// Le jet : plus lent d'un côté que de l'autre, son haut n'est donc pas une pointe.
		up = speed * (1.0 - part);
		up *= 1.0 - 0.22 * (1.0 - foot) * (0.5 + 0.3 * sin(2.0 * a + draw) + 0.2 * sin(5.0 * a + draw * 1.9));
		float old = clock * G / (2.0 * speed);
		float rise = max(up * age - 0.5 * G * age * age, -0.12 * scale);
		// Noueux ; il se pince en vieillissant, d'abord en haut.
		float wide = mix(0.26, 0.46, pow(part, 0.8)) * smoothstep(0.0, 0.04, foot);
		wide *= 1.0 - 0.9 * smoothstep(0.3, 0.8, old) * (1.0 - smoothstep(0.1, 0.6, foot)) * (0.5 + 0.5 * sin(foot * 31.0 + draw * 3.1));
		wide *= 1.0 + 0.30 * sin(foot * 19.0 + draw + a) + 0.22 * sin(foot * 37.0 + draw * 2.3 - 2.0 * a);
		wide *= 1.0 + 0.28 * sin(2.0 * a + foot * 7.0 + draw) + 0.16 * sin(3.0 * a - foot * 11.0 + draw * 1.3);
		// Son pied s'évase et se soude à l'eau.
		float flare = exp(-max(rise, 0.0) / (0.10 * speed * speed / (2.0 * G))) * (1.0 - 0.6 * smoothstep(0.7, 1.0, old));
		flare *= 1.0 + 0.20 * sin(5.0 * a + draw) + 0.12 * sin(9.0 * a + draw * 2.0);
		vec2 bow = vec2(sin(foot * 5.0 + draw), cos(foot * 4.0 + draw * 1.7));
		at = (way * (wide + 0.72 * flare) + bow * (1.0 - foot) * min(age * 1.6, 1.0) * 0.45) * ring.x;
		return vec3(at.x, rise, at.y);
	} else {
		up = rise_at(a, part);
		float loose = 1.0 + 0.10 * sin(a * 4.0 + draw) + 0.07 * sin(a * 9.0 + draw * 2.0);
		at = way * ring * loose * (1.0 + 0.35 * part) + outward(way) * up * lean_at(a, part) * age;
	}
	return vec3(at.x, up * age - 0.5 * G * age * age, at.y);
}

void vertex() {
	float aside = UV.y > 0.5 ? -0.002 : 0.002;
	vec3 at = place(UV.x, UV.y);
	along = mat3(MODELVIEW_MATRIX) * (place(UV.x + 0.002, UV.y) - at) / 0.002;
	down = mat3(MODELVIEW_MATRIX) * (place(UV.x, UV.y + aside) - at) / aside;
	VERTEX = at;
	grain = UV;
	tall = at.y;
	broad = length(at.xz);
}

void fragment() {
	float old = clamp(clock * G / (2.0 * speed), 0.0, 1.0); // le vol du bord, d'un bout à l'autre
	vec2 size = max(vec2(length(along), length(down)), vec2(1e-3));
	vec3 side = along / size.x;
	vec3 fall = down / size.y;
	vec3 face = normalize(cross(fall, side) + VIEW * 1e-4);
	face *= dot(face, VIEW) < 0.0 ? -1.0 : 1.0;
	float pixel = -VERTEX.z * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);

	// Quatre bruits, du pan à la goutte ; leurs pentes en 1/m, pour mesurer des distances.
	bool jet = column > 0.5;
	// Passé le quart de son vol, la nappe se défait : trous plus petits, plis éteints, brins dans le sens du vol.
	float late = jet ? 0.0 : smoothstep(0.24, 0.42, old);
	// Le grain du jet monte avec l'eau, et reste aussi fin sur son pied évasé qu'en haut.
	float high = speed * speed / (2.0 * G);
	vec2 mark = jet ? vec2(grain.x, 3.0 + 1.2 * ((tall - broad) / high - old)) : grain;
	size.y = jet ? high / 1.2 : size.y;
	vec2 k1 = jet ? vec2(7.0, 6.0) : vec2(13.0, 2.6);
	vec2 k2 = jet ? vec2(12.0, 14.0) : vec2(37.0, 6.0);
	vec2 k3 = jet ? vec2(24.0, 34.0) : vec2(83.0, 17.0);
	vec2 k4 = jet ? vec2(53.0, 71.0) : vec2(211.0, 41.0);
	vec3 n1 = noise(mark * k1 + vec2(0.0, 3.0), k1.x);
	vec3 n2 = noise(mark * k2 + vec2(1.7 * n1.x, 11.0), k2.x);
	vec3 n3 = noise(mark * k3 + vec2(2.0 * n2.x, 29.0), k3.x);
	vec3 n4 = noise(mark * k4 + vec2(n3.x, 43.0), k4.x);
	n1.yz *= k1 / size;
	n2.yz *= k2 / size;
	n3.yz *= k3 / size;
	n4.yz *= k4 / size;
	float blur = smoothstep(0.5, 1.3, pixel * max(k4.x / size.x, k4.y / size.y));
	n4 = mix(n4, vec3(0.5, 0.0, 0.0), blur);

	// Le film : plein au pied, troué au bord, de plus en plus avec l'âge et là où l'eau s'étire.
	float torn;
	if (jet) {
		torn = mix(0.86, -0.10, smoothstep(0.0, 0.50, grain.y)) + 0.60 * smoothstep(0.40, 0.95, old) * (1.0 - 0.6 * grain.y);
	} else {
		torn = mix(0.46, 0.10, smoothstep(0.0, 0.5, grain.y)) + pow(old, 1.6) + 0.2 * (1.0 - body) + 0.16 * log2(max(size.x * size.y / area, 1.0)) + 0.62 * late;
	}
	vec3 part = mix(vec3(0.62, 0.38, 0.0), vec3(0.25, 0.40, 0.35), late);
	float field = part.x * n1.x + part.y * n2.x + part.z * n3.x - torn;
	vec2 slope = part.x * n1.yz + part.y * n2.yz + part.z * n3.yz;
	float off = field / max(length(slope), 0.7);
	float film = smoothstep(-0.5 * pixel, 0.5 * pixel + 0.002, off);

	// L'ourlet des trous, puis deux tailles de filets, qui tiennent un peu plus longtemps que le film.
	float hem = 0.010 * scale * mix(1.0, 0.6, old) * (0.25 + 1.3 * n3.x);
	float cord = 0.0075 * scale * mix(1.1, 0.6, old) * min(0.1 + 3.4 * n1.x * n3.x, 1.6);
	vec2 rim = tube(off - hem, hem, pixel);
	vec2 thick = tube((n2.x - 0.5) / max(length(n2.yz), 0.7), cord, pixel);
	vec2 thin = tube((n3.x - 0.5) / max(length(n3.yz), 1.5), 0.55 * cord, pixel);
	float hold = smoothstep(-0.50, -0.15, field + 0.35 * (n3.x - 0.5));
	thick.x *= hold * smoothstep(0.30, 0.55, n3.x + 0.35 - 0.75 * old + 0.5 * film);
	thin.x *= hold * (0.35 + 0.65 * (1.0 - film)) * smoothstep(0.35, 0.60, n1.x + 0.2);
	float bead = smoothstep(0.70, 0.86, n4.x) * smoothstep(-0.75, -0.30, field) * (1.0 - 0.8 * film);
	vec3 n5 = vec3(0.5, 0.0, 0.0);
	vec2 strand = vec2(0.0);
	if (late > 0.0) {
		n5 = noise(vec2(grain.x * 97.0 + 0.9 * n2.x, grain.y * 2.3 + 57.0), 97.0);
		n5.yz *= vec2(97.0, 2.3) / size;
		strand = tube((n5.x - 0.5) / max(length(n5.yz), 1.0), 0.0070 * scale * (0.4 + 1.2 * n1.x), pixel);
		// Le brin se coupe en tronçons de plus en plus courts.
		float cut = mix(-0.2, 0.62, smoothstep(0.25, 0.75, old));
		strand.x *= smoothstep(cut - 0.12, cut + 0.12, 0.6 * n4.x + 0.4 * n3.x) * smoothstep(-0.75, -0.35, field) * late;
		thick.x *= 1.0 - 0.7 * late;
		thin.x *= 1.0 - 0.7 * late;
		rim.x *= 1.0 - 0.35 * late;
	}
	float solid = 1.0 - (1.0 - rim.x) * (1.0 - thick.x) * (1.0 - thin.x) * (1.0 - strand.x) * (1.0 - 0.8 * bead);
	solid = jet ? max(solid, 0.15 * film) : solid;
	// Le bord, vu de biais : c'est là que l'eau claire blanchit et brille ; de face, on voit à travers.
	float limb = pow(1.0 - clamp(abs(dot(face, VIEW)), 0.0, 1.0), 2.0);

	// Ondulée sur le film, ronde sur les filets.
	vec2 tilt = -(0.018 * (1.0 - 0.8 * late) * n1.yz + 0.010 * n2.yz + 0.0045 * n3.yz + 0.0012 * n4.yz) * scale * (jet ? 1.4 : 1.0);
	tilt = mix(tilt, slope / max(length(slope), 1e-3) * rim.y / sqrt(1.0 - rim.y * rim.y), rim.x);
	tilt = mix(tilt, n2.yz / max(length(n2.yz), 1e-3) * thick.y / sqrt(1.0 - thick.y * thick.y), thick.x);
	tilt = mix(tilt, n3.yz / max(length(n3.yz), 1e-3) * thin.y / sqrt(1.0 - thin.y * thin.y), thin.x);
	tilt = mix(tilt, n5.yz / max(length(n5.yz), 1e-3) * strand.y / sqrt(1.0 - strand.y * strand.y), strand.x);
	face = normalize(face + side * tilt.x + fall * tilt.y);
	// Un pli trop raide ne tourne pas le dos à l'œil.
	face = normalize(face + VIEW * max(0.08 - dot(face, VIEW), 0.0) * (jet ? 1.0 : late));
	float skim = 0.04 + 0.96 * pow(1.0 - clamp(abs(dot(face, VIEW)), 0.0, 1.0), 5.0);

	// Ce que la face renvoie du ciel, ce qui est haché donc blanc, ce que l'épaisseur assombrit.
	float mirror = clamp(film * (0.04 + 1.7 * skim) * (1.0 - 0.8 * late) + solid * (0.42 + 0.5 * skim), 0.0, 1.0);
	mirror *= mix(jet ? 0.28 : 0.55, 1.0, limb);
	// Le blanc est peu opaque : en plein soleil, une surface pleine monterait à 240 sur 255 et cacherait son relief.
	float spray = smoothstep(0.36, 0.66, n4.x * 0.55 + n3.x * 0.45) * smoothstep(-0.60, -0.05, field);
	spray *= (0.25 + 0.12 * smoothstep(0.05, 0.35, old)) * (1.0 - 0.7 * film) * (1.0 + 0.35 * late);
	spray = max(spray, 0.29 * film * smoothstep(0.40, 1.0, grain.y) * smoothstep(0.40, 0.64, n4.x * 0.45 + n2.x * 0.55));
	float pearl = 1.0;
	if (jet) {
		// L'eau du jet revient d'un trou plein d'air : des paquets de bulles dans une eau claire, plus au pied.
		float air = mix(0.45, 1.0, exp(-max(tall, 0.0) / (0.12 * high)));
		float bubble = smoothstep(0.54, 0.72, 0.25 * n2.x + 0.40 * n3.x + 0.35 * n4.x);
		spray = film * min(0.02 + 0.40 * limb + 0.58 * air * bubble, 1.0);
		mirror *= 1.0 - 0.25 * air;
		// Le haut se défait en perles.
		pearl = mix(smoothstep(0.50, 0.60, 0.6 * n3.x + 0.4 * n4.x), 1.0, smoothstep(0.10, 0.45, grain.y + 0.25 * (n2.x - 0.5)));
	}
	float tint = 0.05 * film + 0.16 * solid;
	vec3 share = vec3(mirror, (1.0 - mirror) * spray, (1.0 - mirror) * (1.0 - spray) * tint);
	float cover = share.x + share.y + share.z;
	share /= max(cover, 1e-4);

	// Le pied se perd dans l'eau ou dans l'écume, sans contour ; la fin est faite de gouttes.
	if (jet) {
		cover *= smoothstep(-0.02 * scale, 0.10 * scale, tall - 0.24 * scale * n2.x * n3.x) * smoothstep(0.03, 0.12, grain.y);
		cover *= (1.0 - smoothstep(0.90, 1.0, old)) * pearl;
	} else {
		cover *= smoothstep(0.0, 0.12 * scale, tall - 0.20 * scale * n1.x * n2.x);
		cover *= 1.0 - smoothstep(0.66, 0.86, old);
	}
	ALPHA = cover * mix(0.5, 1.0, clear);

	vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	float dim;
	face = to_sky(face, VIEW, up, dim);
	// Un nuage de gouttes rend la lumière de partout : ni face ni dos.
	NORMAL = normalize(mix(face, up * 0.75 + VIEW * 0.6, 0.7 * share.y));
	ALBEDO = (vec3(0.95) * dim * share.x + vec3(0.44, 0.475, 0.49) * share.y + vec3(0.05, 0.09, 0.10) * share.z);
	METALLIC = share.x;
	BACKLIGHT = vec3(0.12 * share.y);
	// Dès qu'il y a du blanc, plus de miroir : l'éclat du soleil s'étalerait sur toute la surface.
	ROUGHNESS = mix(0.22, 0.85, smoothstep(0.0, 0.25, share.y));
	SPECULAR = 0.5 * (1.0 - share.y);
}
