shader_type canvas_item;
// Ce que l'eau fait à un œil nu qui passe la surface. Dessous, la cornée ne fait presque plus le point : flou, puis
// l'œil s'y fait. En sortant, une couche d'eau coule sur la cornée et dévie l'image, la netteté revient, l'iris se
// ferme ; l'eau qui reste au bord, côté cils, sèche la dernière. Aucun motif n'est posé sur l'image : on la lit
// ailleurs, et plus ou moins nette. Seul le bord de l'eau (le ménisque) a sa propre couleur.
// Après la courbe de tons : des couleurs d'écran, pas de lumière. Réglé par `open_dive.gd`, jamais par `TIME` :
// en pause, rien ne coule. Page : `docs/systemes/sous-l-eau.md`.

#include "res://world/shaders/glass_line.gdshaderinc"

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
// Le regard de chaque pixel, comme la lentille d'`under_water.gd` : ligne y du repère de l'œil, demi-ouverture.
uniform vec3 tilt = vec3(0.0, 1.0, 0.0);
uniform vec2 spread = vec2(1.0, 0.6);
// Hauteur de l'œil sur l'eau, rayon de la vitre, houle, clapot (m), puis la phase de la houle.
uniform vec4 glass = vec4(0.0, 0.2, 0.0, 0.0);
uniform float phase = 0.0;
// Parts de 0 à 1 : la ligne, puis le grossissement du côté mouillé.
uniform float line_share = 0.0;
uniform float swell_share = 0.0;
// Couleurs d'écran : l'eau dans le ménisque, et le filet de ciel sur son bord.
uniform vec3 body_tint = vec3(0.10, 0.20, 0.18);
uniform vec3 rim_light = vec3(0.85, 0.95, 1.0);
// Rayon du flou, en part de la hauteur d'écran : côté mouillé, côté sec.
uniform float haze_wet = 0.0;
uniform float haze_dry = 0.0;
// La couche d'eau sur la cornée : ce qu'elle dévie sur toute l'image, ce qu'il en reste au bord, le chemin qu'elle
// a coulé (hauteurs d'écran) et son tirage.
uniform float film_bend = 0.0;
uniform float film_rest = 0.0;
uniform float film_fall = 0.0;
uniform float film_seed = 0.0;
// L'éblouissement, le temps que l'iris se ferme.
uniform float glare = 0.0;

const int TAPS = 16;
const float MAGNIFIED = 1.07; // l'eau derrière une vitre plate grossit d'un tiers ; ici, à peine
// Flou de l'image dans le ménisque, en part de la hauteur d'écran, et tant de fois plus long dans le sens de l'eau.
const float EDGE_BLUR = 0.007;
const float EDGE_STRETCH = 4.0;

// Mètres au-dessus de l'eau, là où le regard de ce pixel perce la vitre : négatif, il est mouillé.
float dry_height(vec2 uv) {
	vec3 ray = normalize(vec3((uv * 2.0 - 1.0) * vec2(1.0, -1.0) * spread, -1.0));
	return glass_dry(ray, tilt, glass, phase);
}

// Pente de la couche d'eau, de longueur 1 au plus : quatre ondulations larges, étirées vers le bas, qui descendent
// avec l'écoulement. Des sinus et rien d'autre, donc continue partout. Ne pas y remettre de bruit à cases : deux
// cases voisines n'y trouvaient pas le même tirage à leur coin commun, et l'image se coupait en panneaux.
vec2 film_lean(vec2 at) {
	// Chaque onde est tordue par une plus lente : aucune rangée régulière ne se reconnaît.
	vec2 p = vec2(at.x, at.y - film_fall);
	p.x += 0.05 * sin(4.1 * p.y + 2.3 * at.x + film_seed) + 0.02 * sin(9.7 * p.y - 3.1 * at.x + 2.7 * film_seed);
	vec2 lean = 0.40 * vec2(0.962, 0.273) * cos(dot(p, vec2(10.9, 3.1)) + 1.3 * film_seed);
	lean += 0.28 * vec2(-0.814, 0.581) * cos(dot(p, vec2(-7.3, 5.2)) + 2.1 * film_seed);
	lean += 0.20 * vec2(0.942, -0.337) * cos(dot(p, vec2(17.9, -6.4)) + 0.7 * film_seed);
	lean += 0.12 * vec2(-0.921, -0.389) * cos(dot(p, vec2(-23.2, -9.8)) + 3.7 * film_seed);
	return lean;
}

// L'image molle : un disque de lectures, chacune prise assez floue pour qu'on ne les compte pas.
// `wide` : rayon, en part de la hauteur d'écran ; `grid` : côtés d'un pixel.
vec3 softly(vec2 at, float wide, vec2 grid) {
	float pixels = wide / max(grid.y, 1e-6);
	if (pixels < 0.5) {
		return textureLod(screen, clamp(at, vec2(0.001), vec2(0.999)), 0.0).rgb;
	}
	float level = max(log2(pixels * 0.5), 0.0);
	vec3 total = vec3(0.0);
	for (int i = 0; i < TAPS; i++) {
		float turn = float(i) * 2.39996;
		vec2 off = vec2(cos(turn), sin(turn)) * sqrt((float(i) + 0.5) / float(TAPS)) * pixels * grid;
		total += textureLod(screen, clamp(at + off, vec2(0.001), vec2(0.999)), level).rgb;
	}
	return total / float(TAPS);
}

// L'image vue dans le ménisque, toujours molle : serrée plus de deux fois, une seule lecture nette en saute des
// lignes, et la cime des arbres devant le ciel s'y hachait en blocs. Un disque de lectures étiré le long de l'eau :
// une tache sombre ou claire s'y fond dans ses voisines. `way` : vers le côté sec, en pixels.
vec3 in_edge(vec2 at, vec2 way, vec2 grid) {
	float pixels = max(EDGE_BLUR / max(grid.y, 1e-6), 2.0);
	float level = log2(pixels * 0.5);
	vec2 along = vec2(-way.y, way.x) * EDGE_STRETCH;
	vec3 total = vec3(0.0);
	for (int i = 0; i < TAPS; i++) {
		float turn = float(i) * 2.39996;
		vec2 off = (way * cos(turn) + along * sin(turn)) * sqrt((float(i) + 0.5) / float(TAPS)) * pixels * grid;
		total += textureLod(screen, clamp(at + off, vec2(0.001), vec2(0.999)), level).rgb;
	}
	return total / float(TAPS);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float aspect = SCREEN_PIXEL_SIZE.y / max(SCREEN_PIXEL_SIZE.x, 1e-6);
	float here = dry_height(uv);
	// Écart à la ligne, en part de la hauteur d'écran ; `way` monte vers le côté sec.
	vec2 slope = vec2(
		dry_height(uv + vec2(SCREEN_PIXEL_SIZE.x, 0.0)) - here, dry_height(uv + vec2(0.0, SCREEN_PIXEL_SIZE.y)) - here
	);
	float steep = max(length(slope), 1e-7);
	vec2 way = slope / steep;
	float apart = clamp(here / steep * SCREEN_PIXEL_SIZE.y, -4.0, 4.0);
	float wet = step(here, 0.0);

	// 1. L'image plus grosse sous l'eau. Près de la ligne, rien ne bouge : on lirait du sec, même de côté, là où la
	// ligne penche.
	vec2 seen = uv;
	float deep = wet * swell_share;
	vec2 pulled = 0.5 + (uv - 0.5) / MAGNIFIED;
	seen.x = mix(uv.x, pulled.x, deep * smoothstep(0.0, 0.06, -apart));
	seen.y = mix(uv.y, pulled.y, deep * smoothstep(0.03, 0.20, -apart));

	// 2. La couche d'eau sur la cornée : sa pente dévie le regard, comme un prisme mince. Plus mince en haut qu'en
	// bas, en racine de la distance au haut : un film qui s'égoutte (Jeffreys, « The draining of a vertical plate »,
	// 1930). Elle s'efface à la ligne et au bord de l'écran ; `film` est le plus grand écart de lecture (part de la
	// hauteur d'écran), et reste sous le tiers de la distance à la ligne : on ne lit jamais du mouillé.
	vec2 inner = min(uv, 1.0 - uv) * vec2(aspect, 1.0);
	float held = smoothstep(0.0, 0.08, apart) * smoothstep(0.0, 0.06, inner.x) * smoothstep(0.0, 0.06, inner.y);
	float rim = smoothstep(0.34, 0.66, length(uv - 0.5));
	float film = (1.0 - wet) * held * (film_bend * mix(0.6, 1.0, sqrt(uv.y)) + film_rest * rim);
	film = min(film, abs(apart) * 0.3);
	seen -= film_lean(vec2(uv.x * aspect, uv.y)) * film * vec2(1.0 / aspect, 1.0);

	// 3. Le flou de l'œil. Jamais plus large que ce qui reste jusqu'à la ligne, une fois la lecture déviée et le grain
	// de l'image réduite compté : il mêlerait les deux mondes.
	float wide = mix(haze_dry, haze_wet, wet);
	wide = min(wide, (abs(apart) - film) * 0.6);

	// 4. Le ménisque : le bord de l'eau grimpe un peu, et montre l'image retournée et serrée. Trois millimètres
	// en moyenne, soit dix-sept pixels en 1080p ; il s'amincit de moitié par endroits.
	float thick = 0.0070 * (1.0 + 0.36 * sin(uv.x * 7.0 + phase * 0.5) + 0.22 * sin(uv.x * 17.0 - phase * 0.8));
	// Ses deux bords fondent sur un pixel et demi au moins, même là où il est mince.
	float under_soft = max(0.6 * thick, 2.0 * SCREEN_PIXEL_SIZE.y);
	float over_soft = max(0.2 * thick, 1.5 * SCREEN_PIXEL_SIZE.y);
	float band = smoothstep(-1.5 * thick, -1.5 * thick + under_soft, apart) * (1.0 - smoothstep(0.75 * thick - over_soft, 0.75 * thick, apart)) * line_share;

	vec3 color = softly(seen, wide, SCREEN_PIXEL_SIZE);
	// On mêle deux couleurs, jamais deux places de lecture : entre les deux, on balaierait l'image en trois pixels.
	if (band > 0.0) {
		vec2 mirrored = uv - way * apart * 3.4 * vec2(1.0 / aspect, 1.0);
		color = mix(color, in_edge(mirrored, way, SCREEN_PIXEL_SIZE), band);
	}
	// L'iris encore grand ouvert : les clairs débordent, les sombres ne bougent pas. Jusqu'au bord de l'eau, sinon une
	// bande sombre la suit.
	color += color * color * glare * (1.0 - wet) * smoothstep(0.0, 0.012, apart);
	float round_ = clamp((apart + 1.5 * thick) / (2.25 * thick), 0.0, 1.0);
	vec3 bead = mix(color, body_tint, 0.25) * mix(0.95, 0.66, sin(round_ * PI));
	color = mix(color, bead, band);
	// Le filet de lumière, côté ciel, et un plus faible au bas du bourrelet.
	float top = (apart - 0.62 * thick) / max(0.22 * thick, SCREEN_PIXEL_SIZE.y);
	float low = (apart + 1.15 * thick) / max(0.28 * thick, SCREEN_PIXEL_SIZE.y);
	color = mix(color, rim_light, line_share * (0.60 * exp(-top * top) + 0.14 * exp(-low * low)));
	COLOR = vec4(max(color, vec3(0.0)), 1.0);
}
