shader_type canvas_item;
// Ce que l'eau fait à un œil nu qui passe la surface. Dessous, la cornée ne fait presque plus le point : flou, puis
// l'œil s'y fait. En sortant, une couche d'eau coule sur la cornée et dévie l'image, la netteté revient, l'iris se
// ferme ; l'eau qui reste au bord, côté cils, sèche la dernière. Aucun motif n'est posé sur l'image : on la lit
// ailleurs, et plus ou moins nette. Seul le bord de l'eau (le ménisque) a sa propre couleur.
// Après la courbe de tons : des couleurs d'écran, pas de lumière. Réglé par `open_dive.gd`, jamais par `TIME` :
// en pause, rien ne coule. Page : `docs/systemes/sous-l-eau.md`.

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

float dice(vec2 at) {
	return fract(sin(dot(at, vec2(127.1, 311.7))) * 43758.5453);
}

// La même formule que `landscape/dive_veil.gd` et que la lentille d'`under_water.gd`.
float glass_wave(float x) {
	return glass.z * (0.5 * sin(5.0 * x + phase) + 0.3 * sin(11.0 * x - 1.7 * phase + 1.3) + 0.2 * sin(19.0 * x + 2.6 * phase + 4.1))
			+ glass.w * sin(3.0 * x + 3.0 * phase);
}

// Mètres au-dessus de l'eau, là où le regard de ce pixel perce la vitre : négatif, il est mouillé.
float dry_height(vec2 uv) {
	vec3 ray = normalize(vec3((uv * 2.0 - 1.0) * vec2(1.0, -1.0) * spread, -1.0));
	return glass.x + glass.y * dot(ray, tilt) - glass_wave(ray.x);
}

// Hasard lisse : ni arête, ni période qu'on reconnaîtrait.
float drift(vec2 at) {
	vec2 cell = floor(at);
	vec2 f = at - cell;
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float low = mix(dice(cell), dice(cell + vec2(1.0, 0.0)), f.x);
	float high = mix(dice(cell + vec2(0.0, 1.0)), dice(cell + vec2(1.0, 1.0)), f.x);
	return mix(low, high, f.y);
}

// Épaisseur relative de la couche d'eau : de larges bosses, étirées vers le bas par l'écoulement.
float film_height(vec2 at) {
	vec2 run = vec2(at.x * 2.6, at.y * 1.2 - film_fall * 1.2) + film_seed;
	run.x += 0.7 * drift(vec2(at.x * 1.5, at.y * 0.8 - film_fall * 0.5) + film_seed + 5.0);
	return 0.72 * drift(run) + 0.28 * drift(run * 2.3 + 17.0);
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

	// 1. L'image plus grosse sous l'eau. Près de la ligne, rien ne bouge en hauteur : on lirait du sec.
	vec2 seen = uv;
	float deep = wet * swell_share;
	vec2 pulled = 0.5 + (uv - 0.5) / MAGNIFIED;
	seen.x = mix(uv.x, pulled.x, deep);
	seen.y = mix(uv.y, pulled.y, deep * smoothstep(0.03, 0.20, -apart));

	// 2. La couche d'eau sur la cornée : sa pente dévie le regard, comme un prisme mince. Plus mince en haut qu'en
	// bas, en racine de la distance au haut : un film qui s'égoutte (Jeffreys, « The draining of a vertical plate »,
	// 1930). Elle s'efface à la ligne, où l'on irait lire du mouillé.
	float clear_air = (1.0 - wet) * smoothstep(0.0, 0.08, apart);
	float rim = smoothstep(0.34, 0.66, length(uv - 0.5));
	float film = clear_air * (film_bend * mix(0.6, 1.0, sqrt(uv.y)) + film_rest * rim);
	if (film > 0.00001) {
		vec2 at = vec2(uv.x * aspect, uv.y);
		float tall = film_height(at);
		vec2 lean = vec2(film_height(at + vec2(0.01, 0.0)) - tall, film_height(at + vec2(0.0, 0.01)) - tall) / 0.01;
		seen -= lean * film * vec2(1.0 / aspect, 1.0);
	}

	// 3. Le flou de l'œil. Jamais plus large que l'écart à la ligne : il mêlerait les deux mondes.
	float wide = mix(haze_dry + film * 0.5, haze_wet, wet);
	wide = min(wide, abs(apart) * 0.8);

	// 4. Le ménisque : l'eau grimpe sur la vitre en un bourrelet qui montre l'image retournée et serrée.
	float thick = 0.016 * (1.0 + 0.30 * sin(uv.x * 7.0 + phase * 0.5) + 0.18 * sin(uv.x * 17.0 - phase * 0.8));
	float band = smoothstep(-1.5 * thick, -0.9 * thick, apart) * (1.0 - smoothstep(0.55 * thick, 0.75 * thick, apart)) * line_share;
	vec2 mirrored = uv - way * apart * 3.4 * vec2(1.0 / aspect, 1.0);
	seen = mix(seen, mirrored, band);

	vec3 color = softly(seen, wide, SCREEN_PIXEL_SIZE);
	// L'iris encore grand ouvert : les clairs débordent, les sombres ne bougent pas.
	color += color * color * glare * clear_air;
	float round_ = clamp((apart + 1.5 * thick) / (2.25 * thick), 0.0, 1.0);
	vec3 bead = mix(color, body_tint, 0.45) * mix(0.70, 0.30, sin(round_ * PI));
	color = mix(color, bead, band);
	// Le filet de lumière, côté ciel, et un plus faible au bas du bourrelet.
	float top = (apart - 0.68 * thick) / (0.16 * thick);
	float low = (apart + 1.15 * thick) / (0.22 * thick);
	color = mix(color, rim_light, line_share * (0.75 * exp(-top * top) + 0.22 * exp(-low * low)));
	COLOR = vec4(max(color, vec3(0.0)), 1.0);
}
