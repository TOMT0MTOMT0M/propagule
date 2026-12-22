// Zones sombres (décision 19) : un voile qui éteint la lampe par endroits du monde. Il passe
// sur tout ce qui est dessiné sous lui ; les lueurs du vivant sont ajoutées par-dessus.
// La formule des zones est recopiée dans `cell_proof.gd` `_dusk_at`.
shader_type canvas_item;
render_mode unshaded, blend_mul;

uniform vec2 screen = vec2(1920.0, 1080.0);
uniform vec2 camera_um = vec2(0.0);
uniform float um_per_px = 0.1;
uniform float period_um = 700.0;
uniform float floor_dark = 0.0; // obscurité minimale, pour les captures et les réglages
uniform vec2 player_um = vec2(0.0);
uniform float player_radius_um = 8.0;

const vec3 NIGHT = vec3(0.15, 0.23, 0.34);

float dusk(vec2 at) {
	vec2 p = at * TAU / period_um;
	float a = sin(p.x + 1.3 * sin(p.y * 0.7) + 2.0);
	float b = sin(p.y * 0.83 + 1.7 * sin(p.x * 0.6) + 4.0);
	return max(smoothstep(0.05, 0.75, a * b), floor_dark);
}

void fragment() {
	vec2 at = camera_um + (UV - 0.5) * screen * um_per_px;
	float dark = dusk(at);
	// Le joueur reste lisible et garde sa couleur : la lampe porte son corps, et un peu autour.
	vec2 gap = (at - player_um) / (player_radius_um * 2.2);
	float body = 1.0 - smoothstep(1.05, 1.75, distance(at, player_um) / player_radius_um);
	dark *= 1.0 - max(0.92 * body, 0.45 * exp(-dot(gap, gap)));
	COLOR = vec4(mix(vec3(1.0), NIGHT, dark), 1.0);
}
