// Nourriture et petits effets de lumière, un rectangle par élément.
// Quatre nourritures reconnaissables à leur forme autant qu'à leur couleur : goutte d'huile
// dorée, colonie d'algues, diatomée de verre, cristal de sucre. Puis : grain de lumière,
// anneau de prise, matière perdue.
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform float clock = 0.0;

const vec3 BACKDROP = vec3(0.60, 0.65, 0.60);
const vec3 GOLD = vec3(1.0, 0.76, 0.34);

varying vec2 v_at;
varying flat vec4 v_info; // hasard, avancement (digestion ou vie), genre, attrait

float luck(float seed, float k) {
	return fract(sin(k * 12.9898 + seed * 311.7) * 4375.85);
}

float dome(float d) {
	return sqrt(max(1.0 - d * d, 0.0));
}

float gauss(float x) {
	return exp(-x * x);
}

// Goutte : bord ambré sombre, coeur limpide, et la lumière concentrée du côté opposé à la lampe.
void droplet(vec2 q, float seed, float aa, vec2 lamp, inout vec3 absorb, inout vec3 light,
		inout float edge) {
	for (int k = 0; k < 4; k++) {
		float f = float(k);
		float a = seed * 40.0 + f * (0.75 + 0.5 * luck(seed, f + 4.0));
		float rad = k == 0 ? 0.66 : 0.09 + 0.20 * luck(seed, f);
		// Une à trois gouttelettes collées, groupées d'un côté.
		if (k > 1 && luck(seed, f + 9.0) < 0.5) {
			continue;
		}
		vec2 at = k == 0 ? vec2(0.0) : vec2(cos(a), sin(a)) * (0.62 + rad * 0.55);
		vec2 v = (q - at) / rad;
		float d = length(v) * (1.0 + 0.03 * sin(2.0 * atan(v.y, v.x) + clock * 1.3 + f));
		float body = 1.0 - smoothstep(1.0 - aa / rad, 1.0 + aa / rad, d);
		edge = min(edge, (d - 1.0) * rad);
		absorb += body * vec3(0.05, 0.30, 1.10) * (0.35 + 0.65 * dome(d));
		absorb += body * gauss((d - 0.95) / 0.13) * vec3(0.55, 0.85, 1.20);
		light += body * GOLD * 0.75 * exp(-dot(v + lamp * 0.42, v + lamp * 0.42) * 3.2);
		light += body * vec3(1.0, 0.97, 0.88) * exp(-dot(v - lamp * 0.52, v - lamp * 0.52) * 26.0);
	}
}

// Colonie : petites cellules jumelles dans une gelée claire, chacune avec sa tache verte.
void algae(vec2 q, float seed, float aa, vec2 lamp, inout vec3 absorb, inout vec3 light,
		inout float edge) {
	float jelly = length(q) - 0.90 - 0.05 * sin(3.0 * atan(q.y, q.x) + seed * 30.0);
	float gel = 1.0 - smoothstep(-aa, aa, jelly);
	edge = jelly;
	absorb += gel * vec3(0.10, 0.03, 0.08) + gel * gauss((jelly + 0.03) / 0.035) * vec3(0.30, 0.18, 0.24);
	for (int k = 0; k < 7; k++) {
		float f = float(k);
		float a = f * 2.4 + seed * 50.0 + 0.10 * sin(clock * 0.5 + f);
		vec2 at = vec2(cos(a), sin(a)) * sqrt(f / 7.0) * 0.66;
		float rad = 0.20 + 0.05 * luck(seed, f);
		vec2 v = (q - at) / rad;
		float d = length(v);
		float body = 1.0 - smoothstep(1.0 - aa / rad, 1.0 + aa / rad, d);
		// La fente entre les deux moitiés.
		float cleft = gauss(dot(v, vec2(cos(a * 1.7), sin(a * 1.7))) / 0.13);
		float leaf = body * (1.0 - smoothstep(0.62, 0.86, d)) * (1.0 - 0.8 * cleft);
		absorb += leaf * vec3(0.80, 0.30, 0.95) + body * gauss((d - 0.92) / 0.12) * vec3(0.55, 0.34, 0.45);
		light += body * vec3(0.80, 1.0, 0.82) * 0.40 * exp(-dot(v - lamp * 0.45, v - lamp * 0.45) * 9.0);
	}
}

// Diatomée : coque de verre ciselée, en navette ou en disque selon le tirage.
void diatom(vec2 q, float seed, float aa, vec2 lamp, inout vec3 absorb, inout vec3 light,
		inout float edge) {
	float sd;
	float ribs;
	float spine;
	float fine = 1.0 - smoothstep(0.03, 0.09, aa);
	if (fract(seed * 7.0) < 0.6) {
		float half_width = 0.36 * (1.0 - pow(abs(q.x) / 1.12, 2.4));
		sd = max((abs(q.y) - half_width) * 0.86, abs(q.x) - 1.10);
		ribs = 0.5 + 0.5 * cos(q.x * 46.0 + abs(q.y) * 5.0);
		ribs *= smoothstep(0.05, 0.10, abs(q.y));
		spine = gauss(q.y / 0.030) * smoothstep(0.07, 0.13, abs(q.x));
	} else {
		float r = length(q);
		float a = atan(q.y, q.x);
		sd = r - 0.80;
		ribs = (0.5 + 0.5 * cos(a * 30.0)) * smoothstep(0.30, 0.42, r);
		spine = gauss((r - 0.30) / 0.035) + gauss(r / 0.09);
	}
	edge = sd;
	float body = 1.0 - smoothstep(-aa, aa, sd);
	float wall = body * gauss((sd + 0.05) / 0.045);
	absorb += body * vec3(0.14, 0.26, 0.52) + body * ribs * fine * vec3(0.30, 0.34, 0.36);
	absorb += (wall * 0.75 + body * spine * 0.45) * vec3(0.75, 0.80, 0.85);
	// Reflets de verre : la teinte glisse le long de la coque.
	vec3 gleam = vec3(0.80, 0.70, 0.52) + 0.16 * cos(vec3(0.0, 1.6, 3.4) + q.x * 3.0 + clock * 0.5 + seed * 20.0);
	light += body * gleam * 0.24 * (1.0 - 0.6 * ribs * fine);
	light += wall * vec3(1.0, 0.97, 0.90) * max(dot(normalize(q + 1e-3), lamp), 0.0) * 0.55;
}

// Cristal : prisme à facettes, teintes pastel de la lumière polarisée.
void crystal(vec2 q, float seed, float aa, vec2 lamp, inout vec3 absorb, inout vec3 light,
		inout float edge) {
	float d = -10.0;
	float inner = -10.0;
	vec2 facing = vec2(0.0);
	for (int k = 0; k < 6; k++) {
		float a = (float(k) + 0.5 + 0.18 * sin(seed * 60.0 + float(k) * 2.0)) * TAU / 6.0;
		vec2 n = vec2(cos(a), sin(a));
		float side = dot(q * vec2(0.80, 1.30), n) - 0.66;
		inner = max(inner, side + 0.26);
		if (side > d) {
			d = side;
			facing = n;
		}
	}
	edge = d;
	float body = 1.0 - smoothstep(-aa, aa, d);
	float bevel = body * smoothstep(-aa, aa, inner);
	float lit = dot(facing, lamp);
	vec3 polar = vec3(0.62, 0.70, 0.78) + 0.24 * cos(vec3(0.0, 2.1, 4.2) + seed * 30.0 + q.x * 2.2 - q.y * 1.4 + facing.x);
	absorb += body * (vec3(0.34) - 0.26 * polar) + bevel * max(-lit, 0.0) * vec3(0.55, 0.50, 0.42);
	absorb += body * gauss((d + 0.03) / 0.035) * vec3(0.55, 0.52, 0.48);
	light += body * polar * 0.16 + bevel * max(lit, 0.0) * vec3(0.95, 0.97, 1.0) * 0.60;
	light += body * gauss(inner / 0.03) * vec3(0.30);
}

void vertex() {
	v_at = VERTEX;
	v_info = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 q = v_at;
	vec2 px = dFdx(q);
	vec2 py = dFdy(q);
	float aa = max(length(px), length(py));
	vec2 lamp = normalize(px * -0.72 + py * -0.69);
	float seed = v_info.x;
	float t = v_info.y;
	int kind = int(v_info.z + 0.5);
	float r = length(q);
	float frame = 1.0 - smoothstep(1.2, 1.65, r);

	if (kind == 4) {
		// Grain de lumière : point chaud, halo doux, vacille en s'éteignant.
		float life = smoothstep(0.0, 0.12, t) * (1.0 - t) * (0.8 + 0.2 * sin(clock * 23.0 + seed * 90.0));
		vec3 glow = GOLD * exp(-r * r * 3.0) * 0.55 + vec3(1.0, 0.95, 0.80) * exp(-r * r * 22.0) * 1.1;
		COLOR = vec4(glow * life * frame, 0.0);
	} else if (kind == 5) {
		// Anneau de prise : il s'ouvre vite et s'amincit.
		float grown = 1.0 - pow(1.0 - t, 3.0);
		float line = gauss((r - 1.25 * grown) / mix(0.20, 0.05, grown));
		float heart = exp(-r * r * 16.0) * (1.0 - smoothstep(0.0, 0.30, t));
		COLOR = vec4((GOLD * line * 0.50 + vec3(1.0, 0.92, 0.72) * heart * 0.6) * (1.0 - t) * frame, 0.0);
	} else if (kind == 6) {
		// Matière perdue : gouttelette de cytoplasme, bord sombre.
		float d = r / 0.8;
		float body = (1.0 - smoothstep(1.0 - aa * 1.3, 1.0 + aa * 1.3, d)) * (1.0 - smoothstep(0.5, 1.0, t));
		float a = body * (0.45 + 0.45 * gauss((d - 0.85) / 0.22));
		COLOR = vec4(vec3(0.50, 0.25, 0.10) * a + vec3(1.0, 0.85, 0.6) * body
				* exp(-dot(q - lamp * 0.3, q - lamp * 0.3) * 14.0) * 0.6, a);
	} else {
		vec3 absorb = vec3(0.0);
		vec3 light = vec3(0.0);
		float edge = 10.0;
		vec3 aura = GOLD;
		if (kind == 0) {
			droplet(q, seed, aa, lamp, absorb, light, edge);
		} else if (kind == 1) {
			algae(q, seed, aa, lamp, absorb, light, edge);
			aura = vec3(0.72, 1.0, 0.70);
		} else if (kind == 2) {
			diatom(q, seed, aa, lamp, absorb, light, edge);
			aura = vec3(1.0, 0.90, 0.66);
		} else {
			crystal(q, seed, aa, lamp, absorb, light, edge);
			aura = vec3(0.82, 0.92, 1.0);
		}
		// Un éclat bref passe de temps en temps, chacun à son heure.
		float wink = pow(0.5 + 0.5 * sin(clock * 1.5 + seed * 70.0), 24.0);
		vec2 g = q - lamp * 0.34;
		float star = exp(-dot(g, g) * 60.0) + 0.5 * exp(-abs(g.x) * 30.0 - abs(g.y) * 5.0)
				+ 0.5 * exp(-abs(g.y) * 30.0 - abs(g.x) * 5.0);
		light += vec3(1.0, 0.97, 0.86) * star * wink * (0.7 + 0.5 * v_info.w);
		float halo = exp(-max(edge, 0.0) * 4.2) * frame * (0.10 + 0.20 * v_info.w);
		light += aura * halo * (edge > 0.0 ? 1.0 : 0.35);
		// Digérée, elle pâlit et se défait en lumière.
		float melt = smoothstep(0.35, 0.92, t);
		absorb *= 1.0 - melt;
		light = light * (1.0 - 0.6 * melt) + GOLD * melt * 0.45 * exp(-r * r * 2.6);
		vec3 through = exp(-absorb);
		float least = min(through.r, min(through.g, through.b));
		float gone = 1.0 - smoothstep(0.86, 1.0, t);
		COLOR = vec4(BACKDROP * (through - least) + light, 1.0 - least) * gone;
	}
}
