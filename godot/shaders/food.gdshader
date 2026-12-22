// Nourriture et petits effets de lumière, un rectangle par élément.
// Quatre nourritures reconnaissables à leur forme autant qu'à leur matière : miette mate,
// fibre translucide, goutte d'huile, perle irisée. Ni jaune ni orangé : ces couleurs ont un sens.
// Puis : grain de lumière, anneau de prise, matière perdue, lambeau et nuage d'une cellule morte,
// trouble laissé par une cellule qui force.
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform float clock = 0.0;

const vec3 BACKDROP = vec3(0.65, 0.71, 0.68);
const vec3 GOLD = vec3(1.0, 0.76, 0.34);

varying vec2 v_at;
varying flat vec4 v_info; // hasard, avancement (digestion ou vie), genre, attrait
varying flat vec3 v_tone; // teinte d'une dépouille

float luck(float seed, float k) {
	return fract(sin(k * 12.9898 + seed * 311.7) * 4375.85);
}

float dome(float d) {
	return sqrt(max(1.0 - d * d, 0.0));
}

float gauss(float x) {
	return exp(-x * x);
}

// Bruit de valeur : une matière sans trame.
float clot(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, p - i);
	float a = fract(sin(dot(i, vec2(12.99, 78.23))) * 4375.85);
	float b = fract(sin(dot(i + vec2(1.0, 0.0), vec2(12.99, 78.23))) * 4375.85);
	float c = fract(sin(dot(i + vec2(0.0, 1.0), vec2(12.99, 78.23))) * 4375.85);
	float d = fract(sin(dot(i + vec2(1.0), vec2(12.99, 78.23))) * 4375.85);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Goutte d'huile nacrée : sphère réfringente qui tremblote, bord sombre, point focal vif.
void droplet(vec2 q, float seed, float aa, vec2 lamp, inout vec3 absorb, inout vec3 light,
		inout float edge) {
	// Tension de surface : elle s'allonge et se reprend.
	float wob = 0.07 * sin(clock * 3.1 + seed * 80.0);
	q *= vec2(1.0 + wob, 1.0 - wob);
	for (int k = 0; k < 2; k++) {
		float rad = k == 0 ? 0.82 : 0.27;
		float a = seed * 40.0 + 0.25 * sin(clock * 0.8 + seed * 9.0);
		vec2 v = (q - (k == 0 ? vec2(0.0) : vec2(cos(a), sin(a)) * 0.98)) / rad;
		float d = length(v);
		float body = 1.0 - smoothstep(1.0 - aa / rad, 1.0 + aa / rad, d);
		edge = min(edge, (d - 1.0) * rad);
		absorb += body * vec3(0.05, 0.07, 0.24) * dome(d);
		absorb += body * gauss((d - 0.90) / 0.14) * vec3(0.85, 0.72, 0.70);
		vec3 oil = vec3(0.86, 0.88, 0.70) + 0.12 * cos(vec3(0.0, 2.1, 4.2) + d * 5.0 + seed * 20.0);
		light += body * oil * 0.62 * exp(-dot(v + lamp * 0.40, v + lamp * 0.40) * 3.6);
		light += body * vec3(1.0, 0.99, 0.94) * exp(-dot(v - lamp * 0.50, v - lamp * 0.50) * 30.0);
	}
}

// Miette : amas mat et anguleux de matière organique, brun-olive, grenu.
void crumb(vec2 q, float seed, float aa, vec2 lamp, inout vec3 absorb, inout vec3 light,
		inout float edge) {
	for (int k = 0; k < 5; k++) {
		float f = float(k);
		float a = f * 2.4 + seed * 50.0;
		float rad = k == 0 ? 0.56 : 0.22 + 0.20 * luck(seed, f);
		vec2 at = vec2(cos(a), sin(a)) * (k == 0 ? 0.0 : 0.46 + 0.16 * luck(seed, f + 3.0));
		vec2 v = q - at;
		float ang = atan(v.y, v.x);
		float d = length(v) - rad * (1.0 + 0.17 * sin(3.0 * ang + f * 4.0 + seed * 90.0)
				+ 0.10 * sin(7.0 * ang - seed * 40.0));
		float body = 1.0 - smoothstep(-aa, aa, d);
		edge = min(edge, d);
		float speck = smoothstep(0.2, 0.8, clot(v * 7.0 + seed * 40.0 + f * 5.0));
		float lit = dot(v / rad, lamp);
		vec3 matter = mix(vec3(0.50, 0.74, 1.10), vec3(0.72, 0.56, 1.00), luck(seed, f + 6.0));
		// Chaque morceau recouvre le précédent : pas de somme qui vire au noir.
		absorb = mix(absorb, matter * (0.55 + 0.55 * speck - 0.25 * lit), body * 0.9);
		absorb += body * gauss((d + 0.04) / 0.05) * vec3(0.45);
		light = mix(light, vec3(0.62, 0.68, 0.50) * max(lit, 0.0) * 0.30 * speck, body);
	}
}

// Fibre : long fil pâle et translucide qui ondule, cloisonné.
void fibre(vec2 q, float seed, float aa, vec2 lamp, inout vec3 absorb, inout vec3 light,
		inout float edge) {
	float p = seed * 30.0 + clock * 1.4;
	float x = q.x;
	float mid = 0.23 * sin(2.4 * x + p) + 0.07 * sin(5.0 * x - p * 0.6);
	float slope = 0.55 * cos(2.4 * x + p) + 0.35 * cos(5.0 * x - p * 0.6);
	float away = (q.y - mid) / sqrt(1.0 + slope * slope);
	float width = 0.25 * (1.0 - 0.45 * pow(min(abs(x) / 1.5, 1.0), 2.0));
	float d = max(abs(away) - width, abs(x) - 1.45);
	float body = 1.0 - smoothstep(-aa, aa, d);
	float wall = body * gauss((d + 0.04) / 0.045);
	float rung = gauss((fract(x * 2.6 + seed * 9.0) - 0.5) / 0.09) * body;
	edge = d;
	absorb += body * vec3(0.16, 0.05, 0.14) + wall * vec3(0.95, 0.62, 0.78) + rung * vec3(0.42, 0.24, 0.34);
	light += body * vec3(0.80, 0.94, 0.86) * 0.36 * gauss((away + 0.05 * sign(lamp.y)) / 0.07);
}

// Perle : la rare. Nacre irisée en couches, bord sombre, point focal.
void pearl(vec2 q, float seed, float aa, vec2 lamp, out vec4 made) {
	float r = length(q);
	float d = r - 0.80;
	float body = 1.0 - smoothstep(-aa, aa, d);
	float z = dome(min(r / 0.80, 1.0));
	vec3 iris = 0.5 + 0.5 * cos(vec3(0.0, 2.1, 4.2) + z * 5.5 + q.x * 2.4 - q.y * 1.7 + clock * 0.9 + seed * 20.0);
	// Aucune teinte chaude franche : l'irisation reste entre le bleu-vert et le mauve.
	vec3 nacre = mix(vec3(0.74, 0.86, 0.88), vec3(0.62, 0.92, 0.90), iris.g);
	nacre = mix(nacre, vec3(0.90, 0.76, 0.96), iris.b * 0.65);
	float lit = clamp(dot(q / 0.80, lamp) * 0.5 + 0.5, 0.0, 1.0);
	vec3 ball = nacre * (0.55 + 0.45 * lit) * (0.72 + 0.28 * z);
	ball += vec3(0.20, 0.26, 0.34) * gauss((r - 0.70) / 0.07) * (1.0 - lit);
	vec2 hot = q - lamp * 0.34;
	ball += vec3(1.0) * exp(-dot(hot, hot) * 45.0);
	ball *= 1.0 - 0.68 * smoothstep(0.58, 0.80, r);
	float beat = 0.5 + 0.5 * sin(clock * 2.4 + seed * 60.0);
	float halo = exp(-max(d, 0.0) * (4.6 - 1.6 * beat)) * (1.0 - body) * (1.0 - smoothstep(1.15, 1.65, r));
	vec3 glow = vec3(0.74, 0.94, 1.0) * halo * (0.17 + 0.10 * beat);
	made = vec4(ball * body + glow, body);
}

void vertex() {
	v_at = VERTEX;
	v_info = INSTANCE_CUSTOM;
	v_tone = COLOR.rgb;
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
		COLOR = vec4(glow * life * frame * 0.55, 0.0);
	} else if (kind == 5) {
		// Anneau de prise : il s'ouvre vite et s'amincit.
		float grown = 1.0 - pow(1.0 - t, 3.0);
		float line = gauss((r - 1.25 * grown) / mix(0.20, 0.05, grown));
		float heart = exp(-r * r * 16.0) * (1.0 - smoothstep(0.0, 0.30, t));
		COLOR = vec4((GOLD * line * 0.50 + vec3(1.0, 0.92, 0.72) * heart * 0.6) * (1.0 - t) * frame, 0.0);
	} else if (kind == 6) {
		// Matière perdue : gouttelette de cytoplasme, nacre grise à bord sombre.
		// Ni deux gouttes de la même taille, ni tout à fait rondes.
		float pull = 0.7 * (fract(seed * 13.7) - 0.5);
		float d = length(q * vec2(1.0 + pull, 1.0 - pull)) / (0.30 + 0.65 * fract(seed * 7.3));
		float body = (1.0 - smoothstep(1.0 - aa * 1.3, 1.0 + aa * 1.3, d)) * (1.0 - smoothstep(0.5, 1.0, t));
		float a = body * (0.16 + 0.34 * gauss((d - 0.85) / 0.22));
		COLOR = vec4(vec3(0.40, 0.50, 0.48) * a + vec3(0.92, 0.96, 0.90) * body
				* exp(-dot(q - lamp * 0.3, q - lamp * 0.3) * 14.0) * 0.5, a);
	} else if (kind == 7 && seed > 0.78) {
		// Bout de membrane arraché : un arc sombre doublé d'un liseré clair, qui ondule.
		float bend = 0.7 + 0.9 * fract(seed * 17.0);
		float mid = bend * q.x * q.x * 0.5 - 0.18 * bend + 0.05 * sin(q.x * 4.0 + clock * 1.3 + seed * 50.0);
		float d = (q.y - mid) / sqrt(1.0 + bend * bend * q.x * q.x);
		float ends = 1.0 - smoothstep(0.55, 1.05, abs(q.x));
		float dark = gauss(d / (0.07 + aa)) * ends;
		float pale = gauss((d - 0.14) / 0.07) * ends;
		float cover = min(dark * 0.95, 1.0) * t;
		COLOR = vec4(v_tone * 0.75 * cover + vec3(0.92, 0.95, 0.88) * pale * t * 0.25, cover);
	} else if (kind == 7) {
		// Lambeau d'une cellule morte : flocon mou, étiré, piqué de granules, teinté par elle.
		float a = atan(q.y, q.x);
		vec2 v = q * vec2(1.0, 1.0 + 0.9 * seed);
		float d = length(v) - 0.72 - 0.14 * sin(2.0 * a + seed * 60.0 + clock * 0.7)
				- 0.09 * sin(5.0 * a - seed * 30.0);
		float body = 1.0 - smoothstep(-0.40 - aa, 0.22 + aa, d);
		float speck = smoothstep(0.55, 0.95, sin(v.x * 9.0 + seed * 40.0) * sin(v.y * 11.0 - seed * 70.0));
		// Bord plus dense : le flocon se détache du fond.
		float skin = gauss((d + 0.06) / 0.12);
		float cover = min(body * (0.66 + 0.34 * speck) + skin * 0.25, 1.0) * t;
		COLOR = vec4(v_tone * cover, cover);
	} else if (kind == 8) {
		// Nuage : le cytoplasme répandu trouble l'eau, puis se dilue.
		vec2 drift = q * 2.6 + seed * 20.0 + vec2(clock * 0.15, -clock * 0.11);
		float lumps = 0.25 + 0.9 * clot(drift) + 0.5 * (clot(drift * 2.7) - 0.5);
		float cover = exp(-r * r * 2.4) * (1.0 - smoothstep(1.1, 1.65, r)) * lumps * t * 0.92;
		COLOR = vec4(v_tone * cover, cover);
	} else if (kind == 9) {
		// Sillage : l'eau froissée, un pli clair et un pli sombre étirés, puis une micro-bulle.
		vec2 v = q * vec2(0.55, 1.6);
		float blot = exp(-dot(v, v) * 2.0);
		float fold = v.y * 2.2 * blot;
		float fade = smoothstep(0.0, 0.15, t) * (1.0 - t) * frame * 0.6;
		float ring = gauss((length(q - vec2(0.35, 0.1)) - 0.20) / 0.06);
		float cover = (max(fold, 0.0) * 0.32 + ring * 0.45) * fade;
		vec3 light = vec3(0.95, 0.98, 0.92) * (max(-fold, 0.0) * 0.30
				+ exp(-dot(q - vec2(0.32, 0.06), q - vec2(0.32, 0.06)) * 60.0) * 0.5) * fade;
		COLOR = vec4(vec3(0.12, 0.22, 0.24) * cover + light, cover);
	} else {
		vec3 absorb = vec3(0.0);
		vec3 light = vec3(0.0);
		float edge = 10.0;
		float gone = 1.0 - smoothstep(0.86, 1.0, t);
		float melt = smoothstep(0.35, 0.92, t);
		if (kind == 3) {
			vec4 made;
			pearl(q, seed, aa, lamp, made);
			COLOR = made * (1.0 - melt * 0.8) * gone;
		} else {
			vec3 aura = vec3(0.90, 0.95, 0.76);
			if (kind == 0) {
				droplet(q, seed, aa, lamp, absorb, light, edge);
			} else if (kind == 1) {
				crumb(q, seed, aa, lamp, absorb, light, edge);
				aura = vec3(0.66, 0.90, 0.64);
			} else {
				fibre(q, seed, aa, lamp, absorb, light, edge);
				aura = vec3(0.74, 0.94, 0.96);
			}
			float halo = exp(-max(edge, 0.0) * 4.2) * frame * (0.04 + 0.11 * v_info.w);
			// Bord sombre : la nourriture se détache du fond clair sans briller.
			absorb += vec3(0.55, 0.45, 0.50) * gauss((edge + 0.02) / 0.09);
			light += aura * halo * (edge > 0.0 ? 1.0 : 0.3);
			// Digérée, elle pâlit et se défait en lumière.
			absorb *= 1.0 - melt;
			light = light * (1.0 - 0.6 * melt) + aura * melt * 0.45 * exp(-r * r * 2.6);
			vec3 through = exp(-absorb);
			float least = min(through.r, min(through.g, through.b));
			COLOR = vec4(BACKDROP * (through - least) + light, 1.0 - least) * gone;
		}
	}
}
