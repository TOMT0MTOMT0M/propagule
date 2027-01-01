shader_type canvas_item;
// Ce que l'eau fait sur la vitre bombée devant l'œil, quand il passe la surface : le ménisque le long de la ligne
// d'eau, l'image plus grosse du côté mouillé, les bulles de l'entrée, le film et les gouttes de la sortie.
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
// Secondes depuis l'entrée, et part des bulles.
uniform float bubble_age = 0.0;
uniform float bubble_share = 0.0;
// Le film : 0, tout l'écran en est couvert ; 1, il a fini de couler. Puis sa part.
uniform float film_run = 0.0;
uniform float film_share = 0.0;
// Secondes depuis la sortie, part des gouttes, et leur tirage.
uniform float drop_age = 0.0;
uniform float drop_share = 0.0;
uniform float drop_seed = 0.0;

const int DROPS = 12;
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

// Une nappe de bulles : rend le décalage de l'image (xy), ce qu'on éclaire (z) et la part couverte (w).
vec4 bubble_layer(vec2 at, float cells, float pace, float salt) {
	vec2 spot = at * cells;
	spot.x += 0.25 * sin(bubble_age * 5.0 + at.y * 6.0 + salt);
	spot.y += bubble_age * pace * cells;
	vec2 cell = floor(spot);
	float drawn = dice(cell + salt);
	vec2 middle = 0.5 + 0.3 * (vec2(dice(cell + salt + 3.1), dice(cell + salt + 7.7)) - 0.5);
	float wide = mix(0.08, 0.30, dice(cell + salt + 11.3));
	vec2 off = (spot - cell - middle) / wide;
	float far = length(off);
	float inside = (1.0 - smoothstep(0.88, 1.0, far)) * step(drawn, 0.55 * bubble_share);
	// Un anneau sombre, un cœur clair, un éclat en haut à gauche.
	float gleam = 0.55 * (1.0 - smoothstep(0.0, 0.35, length(off - vec2(-0.35, -0.45)))) - 0.35 * smoothstep(0.55, 0.95, far);
	return vec4(-off * wide / cells * 1.4, gleam, inside);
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

	// 2. Le film qui coule après la sortie : il couvre le côté sec, et se retire par le haut.
	float gleam = 0.0;
	float frill = 0.030 * sin(uv.x * 9.0 + drop_seed) + 0.018 * sin(uv.x * 23.0 - drop_seed * 2.0) + 0.010 * sin(uv.x * 51.0);
	float brim = film_run * 1.3 - 0.12 + frill * (1.0 + 2.0 * film_run);
	float film = film_share * (1.0 - wet) * smoothstep(0.0, 0.10, uv.y - brim);
	vec2 sheet = vec2(
		sin(uv.x * 31.0 + 2.0 * sin(uv.y * 5.0 - film_run * 9.0)) + 0.6 * sin(uv.x * 67.0 + uv.y * 7.0 - film_run * 14.0),
		sin(uv.y * 13.0 - film_run * 16.0 + 2.0 * sin(uv.x * 11.0))
	);
	seen += sheet * vec2(0.0045, 0.0070) * film;
	gleam += film_share * (1.0 - wet) * 0.16 * (1.0 - smoothstep(0.0, 0.016, abs(uv.y - brim - 0.02)));

	// 3. Les bulles de l'entrée, sous la ligne seulement.
	float shade = 1.0;
	if (bubble_share > 0.001) {
		vec2 at = vec2(uv.x * aspect, uv.y);
		vec4 small = bubble_layer(at, 26.0, 0.55, 1.0);
		vec4 medium = bubble_layer(at, 13.0, 0.80, 17.0);
		vec4 large = bubble_layer(at, 6.0, 1.05, 41.0);
		float below = smoothstep(0.0, 0.02, -apart) * wet;
		vec4 front = mix(mix(small, medium, medium.w), large, large.w);
		float cover = max(small.w, max(medium.w, large.w)) * below * smoothstep(0.0, 0.4, bubble_share);
		seen += front.xy * vec2(1.0 / aspect, 1.0) * cover;
		gleam += front.z * cover * 0.55;
	}

	// 4. Les gouttes, au bord de l'image, jamais au milieu. Chacune montre le monde à l'envers.
	if (drop_share > 0.001) {
		for (int i = 0; i < DROPS; i++) {
			vec2 key = vec2(float(i) * 1.7 + 0.3, drop_seed);
			float turn = (float(i) + dice(key)) / float(DROPS) * TAU;
			vec2 toward = vec2(cos(turn), sin(turn));
			toward /= max(abs(toward.x), abs(toward.y));
			vec2 place = 0.5 + toward * 0.5 * mix(0.80, 0.97, dice(key + 5.0));
			float life = mix(1.3, 2.5, dice(key + 9.0));
			float old = drop_age / life;
			place.y += 0.10 * dice(key + 13.0) * old * old;
			float size = mix(0.010, 0.030, dice(key + 21.0));
			vec2 off = (uv - place) * vec2(aspect, 1.0) / size;
			off.y *= off.y < 0.0 ? 0.72 : 1.0; // plus longue vers le haut : elle coule
			float far = length(off);
			float there = drop_share * (1.0 - smoothstep(0.75, 1.0, old)) * (1.0 - smoothstep(0.82, 1.0, far)) * (1.0 - wet);
			vec2 turned = place - off * size * vec2(1.0 / aspect, 1.0) * 2.6;
			seen = mix(seen, turned, there);
			shade *= 1.0 - 0.45 * there * smoothstep(0.45, 1.0, far);
			gleam += 0.35 * there * (1.0 - smoothstep(0.0, 0.30, length(off - vec2(-0.3, -0.4))));
		}
	}

	// 5. Le ménisque : l'eau grimpe sur la vitre en un bourrelet qui montre l'image retournée et serrée.
	float thick = 0.016 * (1.0 + 0.30 * sin(uv.x * 7.0 + phase * 0.5) + 0.18 * sin(uv.x * 17.0 - phase * 0.8));
	float band = smoothstep(-1.5 * thick, -0.9 * thick, apart) * (1.0 - smoothstep(0.55 * thick, 0.75 * thick, apart)) * line_share;
	vec2 mirrored = uv - way * apart * 3.4 * vec2(1.0 / aspect, 1.0);
	seen = mix(seen, mirrored, band);

	vec3 color = textureLod(screen, clamp(seen, vec2(0.001), vec2(0.999)), 0.0).rgb * shade;
	color += rim_light * gleam;
	float round_ = clamp((apart + 1.5 * thick) / (2.25 * thick), 0.0, 1.0);
	vec3 bead = mix(color, body_tint, 0.45) * mix(0.70, 0.30, sin(round_ * PI));
	color = mix(color, bead, band);
	// Le filet de lumière, côté ciel, et un plus faible au bas du bourrelet.
	float top = (apart - 0.68 * thick) / (0.16 * thick);
	float low = (apart + 1.15 * thick) / (0.22 * thick);
	color = mix(color, rim_light, line_share * (0.75 * exp(-top * top) + 0.22 * exp(-low * low)));
	COLOR = vec4(max(color, vec3(0.0)), 1.0);
}
