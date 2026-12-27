// Zones sombres (décision 19) : un voile qui éteint la lampe par endroits du monde. Il passe
// sur tout ce qui est dessiné sous lui ; les lueurs du vivant sont ajoutées par-dessus.
// La formule des zones est recopiée dans `cell_dusk.gd` `dark_at`.
shader_type canvas_item;
render_mode unshaded, blend_mul;

uniform vec2 screen = vec2(1920.0, 1080.0);
uniform vec2 camera_um = vec2(0.0);
uniform float um_per_px = 0.1;
uniform float period_um = 700.0;
uniform float floor_dark = 0.0; // obscurité minimale, pour les captures et les réglages
uniform vec2 player_um = vec2(0.0);
uniform float player_radius_um = 8.0;

// La nuit change de teinte d'un endroit à l'autre : bleu nuit, violet, vert profond.
const vec3 NIGHT_BLUE = vec3(0.21, 0.31, 0.46);
const vec3 NIGHT_VIOLET = vec3(0.28, 0.27, 0.45);
const vec3 NIGHT_GREEN = vec3(0.17, 0.35, 0.38);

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

// Zones d'ombre sans période. Seuils réglés pour la même part d'ombre moyenne que les bandes
// d'avant (0,24).
float dusk(vec2 at) {
	vec2 p = at / (period_um * 0.42);
	// Tordu, pour qu'aucune case du bruit ne fasse d'îlot carré.
	p += 0.34 * vec2(sin(p.y * 2.3 + 1.0), sin(p.x * 1.9 + 4.0)) + 0.13 * vec2(sin(p.y * 5.3 + 2.0), sin(p.x * 6.1));
	// Trois grilles tournées différemment : aucun carré du bruit ne se lit dans l'ombre.
	float v = 0.50 * noise(mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p)
			+ 0.32 * noise(mat2(vec2(0.28, 0.96), vec2(-0.96, 0.28)) * p * 1.7 + vec2(19.0, 7.0))
			+ 0.18 * noise(p * 3.9 + vec2(5.0, 43.0));
	return max(smoothstep(0.500, 0.716, v), floor_dark);
}

void fragment() {
	vec2 at = camera_um + (UV - 0.5) * screen * um_per_px;
	float dark = dusk(at);
	// Le joueur reste lisible et garde sa couleur : la lampe porte son corps, et un peu autour.
	vec2 gap = (at - player_um) / (player_radius_um * 2.2);
	float body = 1.0 - smoothstep(1.05, 1.75, distance(at, player_um) / player_radius_um);
	dark *= 1.0 - max(0.92 * body, 0.45 * exp(-dot(gap, gap)));
	float pick = noise(at / 620.0 + vec2(31.0, 57.0));
	vec3 night = mix(NIGHT_VIOLET, NIGHT_BLUE, smoothstep(0.30, 0.46, pick));
	night = mix(night, NIGHT_GREEN, smoothstep(0.56, 0.72, pick));
	// De la matière dans l'ombre : des nappes plus ou moins denses, jamais un aplat d'encre.
	night *= 0.80 + 0.44 * noise(mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * at / vec2(150.0, 85.0) + vec2(3.0, 71.0));
	// Au bord, la lampe se décompose : un liseré coloré au lieu d'un flou gris.
	float rim = 4.0 * dark * (1.0 - dark);
	vec3 fringe = mix(vec3(0.80, 0.86, 1.0), vec3(1.0, 0.82, 0.98), smoothstep(0.40, 0.60, pick));
	COLOR = vec4(mix(vec3(1.0), night, dark) * mix(vec3(1.0), fringe, rim * 0.25), 1.0);
}
