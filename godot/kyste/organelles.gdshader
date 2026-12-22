// Organites que `cell.gdshader` ne dessine pas encore : Goûteur, Frange, Nasse.
// Même principe que lui : épaisseur optique, relief par différence vers la lampe, pigment.
// Repère d'un organite : +X vers l'extérieur, longueur 1 = sa taille.
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform float clock = 0.0;

const vec3 BACKDROP = vec3(0.60, 0.65, 0.60);
const vec2 LAMP_DIR = vec2(-0.72, -0.69);

varying vec2 v_at;
varying flat vec4 v_info; // genre, phase, effort, courbure de la membrane
varying flat float v_slope; // pente de la membrane

float line_at(float d, float width, float s) {
	return 1.0 - smoothstep(width - s * 0.5, width + s, abs(d));
}

// Deux bulles sensibles au bout de pédoncules, hérissées de poils courts.
void taster(vec2 q, float s, inout float thick, inout vec3 pigment) {
	float side = q.y < 0.0 ? -1.0 : 1.0;
	float sway = 0.05 * sin(clock * 1.3 + v_info.y + side);
	vec2 bulb = vec2(0.86, side * 0.42 + sway);
	float t = clamp(q.x / bulb.x, 0.0, 1.0);
	float stalk = line_at(q.y - bulb.y * t * t, mix(0.13, 0.07, t), s);
	stalk *= smoothstep(-0.25, -0.05, q.x) * (1.0 - step(bulb.x, q.x));
	vec2 v = q - bulb;
	float d = length(v);
	float ball = sqrt(max(1.0 - d * d / 0.09, 0.0));
	float core = 1.0 - smoothstep(0.08 - s, 0.12 + s, d);
	float a = atan(v.y, v.x);
	float hair = line_at(fract(a * 14.0 / TAU + 0.5) - 0.5, 0.10, s * 2.0);
	hair *= smoothstep(0.26, 0.30, d) * (1.0 - smoothstep(0.38, 0.54, d));
	thick += stalk * 0.10 + ball * 0.22 + core * 0.10 + hair * 0.05;
	pigment += stalk * vec3(0.24, 0.28, 0.22) + smoothstep(0.0, 0.3, ball) * vec3(0.10, 0.34, 0.30)
			+ core * vec3(0.10, 0.45, 0.42) + hair * vec3(0.20, 0.24, 0.20);
}

// Rangée de cils pris dans une même vague, sur des grains d'ancrage.
void fringe(vec2 q, float s, inout float thick, inout vec3 pigment) {
	q.x -= (v_slope + v_info.w * q.y) * q.y;
	float pitch = 0.17;
	for (int k = -1; k <= 1; k++) {
		float lane = clamp(floor(q.y / pitch + 0.5) + float(k), -5.0, 5.0);
		float beat = clock * mix(5.0, 11.0, v_info.z) - lane * 0.75 + v_info.y;
		float x = clamp(q.x / 0.62, 0.0, 1.0);
		float bend = (0.16 * sin(beat) + 0.10 * sin(beat - 2.2 * x)) * x;
		float hair = line_at(q.y - lane * pitch - bend, mix(0.034, 0.012, x), s);
		hair *= smoothstep(-0.03, 0.02, q.x) * (1.0 - smoothstep(0.54, 0.62, q.x));
		float foot = 1.0 - smoothstep(0.045 - s, 0.055 + s, length(q - vec2(-0.05, lane * pitch)));
		thick += hair * 0.07 + foot * 0.07;
		pigment += hair * vec3(0.30, 0.31, 0.27) + foot * vec3(0.34, 0.38, 0.34);
	}
}

// Entonnoir ouvert dans la membrane : lèvres épaisses, gorge claire qui se resserre.
void creel(vec2 q, float s, inout float thick, inout vec3 pigment, inout float open) {
	q.x -= (v_slope + v_info.w * q.y) * q.y;
	float gape = 0.50 + 0.04 * sin(clock * 0.9 + v_info.y);
	float t = clamp((q.x + 0.95) / 1.05, 0.0, 1.0);
	float half_width = mix(0.10, gape, t * t * (3.0 - 2.0 * t));
	float inside = 1.0 - smoothstep(-s, s, abs(q.y) - half_width);
	float along = smoothstep(-0.98, -0.85, q.x) * (1.0 - smoothstep(0.08, 0.16, q.x));
	open = max(open, inside * along * smoothstep(-0.95, -0.2, q.x));
	float wall = line_at(abs(q.y) - half_width, 0.05, s) * along;
	float lip = 1.0 - smoothstep(0.10 - s, 0.12 + s, length(vec2(q.x - 0.08, abs(q.y) - gape - 0.03)));
	float ribs = line_at(fract(q.x * 7.0 + 0.4 * abs(q.y)) - 0.5, 0.12, s * 7.0) * inside * along;
	float sac = 1.0 - smoothstep(0.20 - s, 0.24 + s, length(q + vec2(1.05, 0.0)));
	thick += wall * 0.13 + lip * 0.20 + ribs * 0.05 + sac * 0.10;
	pigment += wall * vec3(0.30, 0.36, 0.34) + lip * vec3(0.26, 0.32, 0.36)
			+ ribs * vec3(0.12, 0.14, 0.12) + sac * vec3(0.20, 0.30, 0.34);
}

void field(vec2 q, float s, out float thick, out vec3 pigment, out float open) {
	thick = 0.0;
	pigment = vec3(0.0);
	open = 0.0;
	if (v_info.x < 0.5) {
		taster(q, s, thick, pigment);
	} else if (v_info.x < 1.5) {
		fringe(q, s, thick, pigment);
	} else {
		creel(q, s, thick, pigment, open);
	}
}

void vertex() {
	v_at = VERTEX;
	v_info = INSTANCE_CUSTOM;
	v_slope = COLOR.r;
}

void fragment() {
	vec2 px = dFdx(v_at);
	vec2 py = dFdy(v_at);
	float s = clamp(max(length(px), length(py)), 0.004, 0.4);
	vec2 to_light = normalize(px * LAMP_DIR.x + py * LAMP_DIR.y);
	float shift = max(s * 0.9, 0.03);
	float thick;
	float open;
	float ignored_open;
	vec3 pigment;
	vec3 ignored;
	field(v_at, s, thick, pigment, open);
	float toward;
	float away;
	field(v_at + to_light * shift, s, toward, ignored, ignored_open);
	field(v_at - to_light * shift, s, away, ignored, ignored_open);
	float relief = (away - toward) * 1.9;
	relief = relief / (1.0 + abs(relief) * 0.9);
	vec3 through = exp(-pigment) * (1.0 + min(relief, 0.0));
	float least = min(through.r, min(through.g, through.b));
	vec3 color = BACKDROP * (through - least) + vec3(1.0, 0.985, 0.94) * max(relief, 0.0) * 0.72;
	float alpha = 1.0 - least;
	// La gorge laisse voir l'eau claire.
	float water = open * 0.62;
	color += BACKDROP * 1.12 * water * (1.0 - alpha);
	alpha += water * (1.0 - alpha);
	COLOR = vec4(color, alpha);
}
