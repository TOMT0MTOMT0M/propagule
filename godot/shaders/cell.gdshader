// Une cellule = un seul rectangle. Tout est analytique (distance à la membrane, organites) :
// aucune facette à aucun zoom, et le flou de profondeur se règle par un seul nombre.
//
// L'éclairage imite le contraste interférentiel d'un vrai microscope : on calcule une
// épaisseur optique, et on montre sa différence entre deux points décalés vers la lumière.
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform sampler2D outline_tex : filter_nearest, repeat_disable;
uniform sampler2D organelle_tex : filter_nearest, repeat_disable;
// Une ligne par cellule affichée : 0 à 3 contacts (normale, plan, arrondi), 4 (graine,
// renflement, éclat, blessure), 5 à 7 ingestions (position, rayon, avancement),
// 8 (onde de palier, son origine, angle du coup). Tout en rayons de la cellule.
uniform sampler2D deform_tex : filter_nearest, repeat_disable;
uniform float clock = 0.0;
uniform float gain = 1.0;
// Mode « géants » du fond : l'effort de l'instance devient son opacité.
uniform bool distant = false;
// Interrupteurs de qualité.
uniform bool membrane_on = true;
uniform bool vacuoles_on = true;

const int ANGLES = 256;
const int CONTACTS = 4;
const int MEALS = 3;
const vec3 BACKDROP = vec3(0.65, 0.71, 0.68);
const vec2 LAMP_DIR = vec2(-0.72, -0.69);

varying vec2 p_unit;
varying flat vec4 v_custom; // ligne de recette, effort, phase du battement, flou
varying flat vec4 v_tint; // pigment, rayon en micromètres
varying flat vec4 v_self; // graine, renflement, éclat, blessure
varying flat vec4 v_wave; // onde de palier (0 : aucune), son origine, angle du coup, réserve
// (de -1, affamée, à 1, repue ; 0 pour les autres cellules)
varying flat vec4 v_contact[4];
varying flat vec4 v_meal[3];
// Menace, variété (0 : joueur), rapport de taille au joueur, matière du cytoplasme (0 : joueur).
varying flat vec4 v_rank;

// Hasard en entiers : exact, donc aucune couture entre deux cases du bruit.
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

float corner(vec2 i, vec2 f, vec2 o) {
	return dot(normalize(hash22(i + o) - 0.5), f - o);
}

// Bruit de gradient, autour de 0,5 : pas de motif en carrés sous l'éclairage rasant.
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float low = mix(corner(i, f, vec2(0.0)), corner(i, f, vec2(1.0, 0.0)), u.x);
	float high = mix(corner(i, f, vec2(0.0, 1.0)), corner(i, f, vec2(1.0)), u.x);
	return clamp(0.5 + 0.75 * mix(low, high, u.y), 0.0, 1.0);
}

// Granules ronds, un au plus par case, tirés au sort : épaisseur d'une bille.
float granules(vec2 p, float density, float soft) {
	vec2 i = floor(p);
	vec2 pick = hash22(i + 3.0);
	if (pick.x > density) {
		return 0.0;
	}
	float rad = 0.13 + 0.20 * pick.y * pick.y;
	vec2 at = rad + (1.0 - 2.0 * rad) * hash22(i + 17.0);
	// Agitation brownienne : chaque grain tremble de son côté.
	at += 0.045 * vec2(sin(clock * 7.0 + pick.y * 90.0), cos(clock * 8.3 + pick.x * 70.0));
	float d = length(p - i - at);
	return (1.0 - smoothstep(rad * 0.35, rad + soft, d)) * rad * 3.6;
}

mat2 turn(float a) {
	return mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
}

// D'après Inigo Quilez (MIT, © Inigo Quilez) : https://iquilezles.org/articles/smin/
float smin(float a, float b, float k) {
	float h = max(k - abs(a - b), 0.0) / k;
	return min(a, b) - h * h * k * 0.25;
}

float smax(float a, float b, float k) {
	return -smin(-a, -b, k);
}

float angle_gap(float a, float b) {
	return abs(mod(a - b + PI, TAU) - PI);
}

// Crête lumineuse qui part de l'avant et fait le tour de la membrane des deux côtés.
float crest(float a) {
	if (v_wave.x <= 0.0) {
		return 0.0;
	}
	float d = (angle_gap(a, v_wave.y) - v_wave.x * 3.9 + 0.3) / 0.34;
	return exp(-d * d) * (1.0 - smoothstep(0.7, 1.0, v_wave.x));
}

float wound(float a) {
	float d = angle_gap(a, v_wave.z) / 0.55;
	return v_self.w * exp(-d * d);
}

// Deux ou trois pseudopodes lents, tournés vers le cap (+x). Dessin seulement.
float reach_out(float a, float seed) {
	if (distant) {
		return 1.0;
	}
	float grown = 1.0;
	for (int k = 0; k < 3; k++) {
		float f = float(k);
		float phase = seed * (1.7 + f) + f * 2.1;
		float at = (f - 1.0) * 0.85 + 0.45 * sin(clock * 0.11 + phase);
		float push = smoothstep(-0.3, 0.9, sin(clock * (0.16 + 0.04 * f) + phase * 1.3));
		float d = angle_gap(a, at) / 0.27;
		grown += (0.09 + 0.07 * v_custom.y) * push * exp(-d * d);
	}
	return grown;
}

// Distance signée approchée à la membrane (négative dedans), interpolation cubique.
float membrane(vec2 p, int row, float seed, out float depth) {
	float a = atan(p.y, p.x);
	float r = max(length(p), 1e-4);
	float x = fract(a / TAU) * float(ANGLES);
	int i = int(floor(x));
	float f = x - float(i);
	float r0 = texelFetch(outline_tex, ivec2((i + 255) & 255, row), 0).r;
	float r1 = texelFetch(outline_tex, ivec2(i & 255, row), 0).r;
	float r2 = texelFetch(outline_tex, ivec2((i + 1) & 255, row), 0).r;
	float r3 = texelFetch(outline_tex, ivec2((i + 2) & 255, row), 0).r;
	float c1 = 0.5 * (r2 - r0);
	float c2 = r0 - 2.5 * r1 + 2.0 * r2 - 0.5 * r3;
	float c3 = 0.5 * (r3 - r0) + 1.5 * (r1 - r2);
	float radius = ((c3 * f + c2) * f + c1) * f + r1;
	float slope = ((3.0 * c3 * f + 2.0 * c2) * f + c1) * float(ANGLES) / TAU;
	// Bosses propres à l'individu (2 % au plus), en tours entiers : aucune couture.
	radius *= 1.0 + v_rank.y * (0.012 * sin(2.0 * a + seed * 9.7) + 0.008 * sin(3.0 * a + seed * 4.3));
	// La membrane ondule lentement, et se plisse par endroits.
	radius *= 1.0 + 0.010 * sin(3.0 * a + clock * 1.1 + seed);
	radius *= 1.0 + 0.055 * crest(a) - 0.13 * wound(a);
	// Front lisse qui pousse, arrière fripé.
	radius *= reach_out(a, seed);
	if (!distant) {
		float back = smoothstep(0.35, 1.0, -cos(a));
		radius *= 1.0 - 0.030 * back * (1.0 - abs(sin(9.0 * a + seed + 2.0 * sin(3.0 * a + clock * 0.2))));
	}
	// Affamée, elle s'affaisse et flotte ; repue, elle se tend.
	float hungry = max(-v_wave.w, 0.0);
	float full = max(v_wave.w, 0.0);
	radius *= 1.0 + 0.035 * full - hungry * (0.07 + 0.050 * sin(3.0 * a + seed + clock * 0.45)
			+ 0.030 * sin(7.0 * a - clock * 0.60));
	if (membrane_on) {
		radius *= 1.0 + (0.020 * sin(2.0 * a + clock * 0.37 + seed * 1.3)
				+ 0.014 * sin(5.0 * a - clock * 0.53 + seed * 2.1)
				+ 0.008 * sin(9.0 * a + clock * 0.81 + seed * 3.7)) * (1.0 + hungry - 0.7 * full);
		if (v_custom.w < 0.04 && abs(r / radius - 1.0) < 0.2) {
			vec2 ring = p / r;
			float where = smoothstep(0.42, 0.68, noise(ring * 2.1 + seed + clock * 0.03));
			float crease = 1.0 - abs(2.0 * noise(ring * 4.2 - seed + clock * 0.05) - 1.0);
			radius *= 1.0 - 0.034 * where * smoothstep(0.35, 1.05, crease)
					+ 0.010 * (noise(ring * 8.0 + seed) - 0.5);
		}
	}
	float sd = (r - radius) / sqrt(1.0 + slope * slope / max(r * r, 0.16));
	// Au centre, tous les rayons se croisent : la profondeur y tend vers une constante.
	depth = mix(0.75, max(-sd, 0.0), smoothstep(0.05, 0.6, r / radius));
	return sd;
}

// Teinte de la matière, ramenée à une force égale pour toutes : les gris prennent sa couleur.
vec3 hue() {
	vec3 t = v_tint.rgb;
	return mix(vec3(1.0), t / max(dot(t, vec3(0.333)), 0.05), 0.75);
}

// Ajoute un organite : épaisseur optique, pigment absorbé, couverture hors membrane.
void organelle(vec2 p, vec4 place, vec3 info, float soft_unit, float beat, float effort,
		inout float thick, inout vec3 pigment, inout float outside) {
	int shape = int(info.x + 0.5);
	float size = max(place.z, 0.01);
	vec2 q = (p - place.xy) / size;
	float s = clamp(soft_unit / size, 0.01, 0.6);
	float reach = shape == 0 ? 1.5 : 1.12 + s * 1.2;
	if (dot(q, q) > reach * reach) {
		return;
	}
	q = q * turn(place.w);
	if (shape == 0) {
		// Au loin et hors foyer, un poil ne se voit plus.
		if (distant || q.x < -0.22) {
			return;
		}
		if (info.z > 0.5) {
			// Fouet unique : une onde part de la base et s'amplifie vers la pointe.
			float len = 1.22;
			float u = clamp(q.x / len, 0.0, 1.0);
			float sway = mix(0.07, 0.15, effort) * smoothstep(0.0, 0.55, u);
			float wave = 7.6 * q.x - beat + info.y * 6.0;
			float mid = sway * sin(wave) + 0.07 * u * u * sin(clock * 0.7 + info.y * 9.0);
			float slope = sway * 7.6 * cos(wave);
			float d = abs(q.y - mid) / sqrt(1.0 + slope * slope);
			float width = mix(0.024, 0.006, u);
			float line = 1.0 - smoothstep(width - s * 0.6, width + s, d);
			line *= 1.0 - smoothstep(len - 0.10 - s, len, q.x);
			line *= smoothstep(-0.08, 0.0, q.x) * min(1.0, width / s + 0.35);
			thick += line * 0.10;
			pigment += line * vec3(0.34, 0.35, 0.31);
			outside = max(outside, line);
			return;
		}
		// Frange de cils : treize poils fins, chacun en retard sur son voisin. L'aller est
		// raide et rapide, le retour courbé et lent.
		float swing = mix(0.16, 0.42, effort);
		for (int k = 0; k < 13; k++) {
			float lane = (float(k) - 6.0) / 6.0;
			float luck = sin(float(k) * 12.9 + info.y * 41.0);
			float len = 0.80 + 0.13 * luck - 0.16 * lane * lane;
			float x = q.x + 0.10 * lane * lane + 0.03;
			if (x < 0.0 || x > len) {
				continue;
			}
			float u = x / len;
			float phase = beat - lane * 2.1 + info.y * 6.28 + 0.3 * luck;
			float bend = swing * (sin(phase) + 0.30 * sin(2.0 * phase));
			float curl = swing * 0.75 * cos(phase);
			float fan = lane * 0.20 + luck * 0.05;
			float mid = lane * 0.34 + 0.02 * luck + x * (fan + bend * u - curl * u * u);
			float slope = fan + 2.0 * bend * u - 3.0 * curl * u * u;
			float d = abs(q.y - mid) / sqrt(1.0 + slope * slope);
			float width = mix(0.015, 0.004, u);
			float line = 1.0 - smoothstep(width - s * 0.6, width + s, d);
			line *= (1.0 - smoothstep(0.82, 1.0, u)) * min(1.0, width / s + 0.30);
			// Petit grain basal sous la membrane, à la racine de chaque cil.
			float base = 1.0 - smoothstep(0.012, 0.03 + s, length(vec2(x - 0.01, q.y - lane * 0.34)));
			thick += line * 0.055 + base * 0.03;
			pigment += line * vec3(0.21, 0.22, 0.19) + base * vec3(0.20, 0.22, 0.22);
			outside = max(outside, line);
		}
	} else if (shape == 1) {
		// Poche digestive : boudin courbé à paroi épaisse, cloisonné, contenu brun.
		vec2 v = q - vec2(0.0, 0.42);
		float along = clamp(atan(v.x, -v.y), -1.05, 1.05);
		float girth = 0.36 + 0.06 * sin(along * 3.0 + info.y * 7.0);
		float d = length(v - 0.68 * vec2(sin(along), -cos(along))) - girth;
		float body = 1.0 - smoothstep(-s, s, d);
		float wall = 1.0 - smoothstep(0.02, 0.14 + s, abs(d + 0.05));
		float folds = 0.5 + 0.5 * sin(along * 13.0 + 1.3 * sin(length(v) * 9.0 + clock * 0.4 + info.y));
		folds *= (1.0 - smoothstep(-0.20, -0.10, d)) * (1.0 - smoothstep(0.08, 0.3, s));
		thick += body * 0.09 + wall * 0.07 + folds * 0.015;
		// Celle du joueur est rousse ; chez les autres elle prend la couleur de la maison.
		// Rousse chez le joueur, brun-olive chez les autres.
		vec3 gut = v_rank.y < 0.5 ? vec3(0.30, 0.52, 0.55) : vec3(0.34, 0.40, 0.72);
		pigment += body * gut * 0.75 + wall * gut + folds * gut * 0.3;
	} else if (shape == 2) {
		// Réserve : grappe de gouttelettes très réfringentes.
		for (int k = 0; k < 8; k++) {
			vec2 luck = hash22(vec2(float(k) + 0.5, floor(info.y * 50.0)));
			float a = float(k) * 2.4 + info.y * 6.0;
			float far = sqrt(float(k) / 8.0) * (0.72 + 0.16 * luck.x);
			vec2 at = vec2(cos(a), sin(a)) * far;
			float rad = k == 0 ? 0.34 : 0.13 + 0.17 * luck.y;
			float d = length(q - at) / rad;
			float edge = s / rad;
			float ball = sqrt(max(1.0 - d * d, 0.0)) * (1.0 - smoothstep(1.0 - edge, 1.0, d) * 0.5);
			thick += ball * 0.30 * rad * 2.0;
			vec3 oil = v_rank.y < 0.5 ? vec3(-0.02, 0.16, 0.75) : vec3(0.07, 0.08, 0.12);
			pigment += (1.0 - smoothstep(1.0 - edge, 1.0 + edge, d)) * oil;
			pigment -= exp(-d * d * 9.0) * vec3(0.10);
		}
	} else if (shape == 3) {
		// Noyau : disque voilé, chromatine en mottes, nucléole dense.
		float a = atan(q.y, q.x);
		float d = length(q) - 0.94 - 0.03 * sin(3.0 * a + info.y * 5.0);
		float body = 1.0 - smoothstep(-s, s, d);
		float wall = 1.0 - smoothstep(0.02, 0.13 + s, abs(d + 0.03));
		float clumps = noise(q * 4.5 + info.y * 20.0) * (1.0 - smoothstep(0.1, 0.4, s));
		float core = 1.0 - smoothstep(0.24 - s, 0.27 + s, length(q - vec2(0.24, -0.18)));
		thick += body * (0.13 + 0.10 * clumps) + wall * 0.03 + core * 0.11;
		if (v_rank.y < 0.5) {
			// Joueur : noyau violacé, chromatine en mottes franches.
			float knots = smoothstep(0.48, 0.66, clumps) * body;
			thick += knots * 0.05;
			pigment += body * vec3(0.42, 0.72, -0.30) + knots * vec3(0.45, 0.60, 0.12)
					+ wall * vec3(0.30, 0.48, -0.05) + core * vec3(0.40, 0.55, 0.15);
		} else {
			// Gris-violet, chromatine en mottes.
			float knots = smoothstep(0.48, 0.66, clumps) * body;
			thick += knots * 0.04;
			pigment += body * vec3(0.30, 0.40, 0.20) + knots * vec3(0.30, 0.38, 0.22)
					+ wall * vec3(0.22, 0.28, 0.14) + core * vec3(0.30, 0.38, 0.20);
		}
	} else {
		float d = length(q);
		float body = 1.0 - smoothstep(0.9 - s, 0.9 + s, d);
		float wall = 1.0 - smoothstep(0.05, 0.12 + s, abs(d - 0.82));
		thick += wall * 0.12;
		pigment += body * vec3(0.10) + wall * vec3(0.22);
	}
}

// Écrase la membrane contre ses voisines, et l'ouvre puis la referme sur une proie.
void reshape(vec2 p, inout float sd, inout float depth) {
	for (int i = 0; i < CONTACTS; i++) {
		vec4 c = v_contact[i];
		if (c.w <= 0.0) {
			break;
		}
		float wall = dot(p, c.xy) - c.z;
		sd = smax(sd, wall, c.w);
		depth = min(depth, max(-wall, 0.0));
	}
	for (int i = 0; i < MEALS; i++) {
		vec4 m = v_meal[i];
		if (m.z <= 0.0 || m.w > 0.4) {
			continue;
		}
		float start = smoothstep(0.0, 0.05, m.w);
		float open = start * (1.0 - smoothstep(0.08, 0.26, m.w));
		float swell = start * (1.0 - smoothstep(0.24, 0.40, m.w));
		vec2 out_dir = normalize(m.xy + vec2(1e-4));
		// Deux lèvres montent autour de la proie...
		if (swell > 0.01) {
			sd = smin(sd, length(p - m.xy) - m.z * 1.85 * swell, 0.02 + 0.10 * swell);
		}
		// ... et l'ouverture entre elles recule vers l'extérieur en se fermant.
		if (open > 0.01) {
			vec2 mouth = m.xy + out_dir * m.z * 2.2 * (1.0 - open);
			float gap = length(p - mouth) - m.z * 1.30 * open;
			sd = smax(sd, -gap, 0.04);
			depth = min(depth, max(gap, 0.0) + (1.0 - open) * 0.3);
		}
	}
}

// Billes serrées : une par case, ronde et pleine. `x` couverture, `y` bombé, `z` hasard.
vec3 pearls(vec2 p, float density, float small, float big, float soft) {
	vec2 i = floor(p);
	vec2 pick = hash22(i + 5.0);
	if (pick.x > density) {
		return vec3(0.0);
	}
	float rad = mix(small, big, pick.y);
	vec2 at = rad + (1.0 - 2.0 * rad) * hash22(i + 23.0);
	float d = length(p - i - at) / rad;
	float edge = soft / rad;
	float body = 1.0 - smoothstep(1.0 - edge, 1.0 + edge, d);
	return vec3(body, sqrt(max(1.0 - d * d, 0.0)) * body, fract(pick.y * 7.7));
}

// Un plaste : petit ovale d'orientation libre, un au plus par case. `x` couverture, `y` bombé,
// `z` hasard.
vec3 plastid(vec2 p, float soft) {
	vec2 i = floor(p);
	vec2 pick = hash22(i + 61.0);
	vec2 v = turn(pick.y * PI) * (p - i - 0.5 - 0.10 * (hash22(i + 71.0) - 0.5));
	float rad = 0.38 + 0.11 * pick.x;
	float d = length(v * vec2(1.0, 1.35)) / rad;
	float edge = 0.10 + soft / rad;
	float body = 1.0 - smoothstep(1.0 - edge, 1.0 + edge, d);
	return vec3(body, sqrt(max(1.0 - d * d, 0.0)), fract(pick.x * 9.7));
}

// Ce que la cellule contient, et qui lui donne sa couleur. Une matière par espèce.
void matter(int kind, vec2 p, float a, float depth, float seed, float aa, float room, float rim,
		inout float thick, inout vec3 pigment) {
	// Un quart de saturation en moins : de la matière vivante, pas un autocollant.
	vec3 dye = mix(v_tint.rgb, vec3(dot(v_tint.rgb, vec3(0.333))), 0.24) * 0.92;
	// Le bord est toujours clair : rien ne touche la paroi.
	float held = room;
	float skin = smoothstep(0.025, 0.065, depth) * rim;
	if (kind == 0) {
		// Joueur : réserve de gouttelettes dorées, plus nombreuses quand il est repu.
		vec3 oil = pearls(turn(0.5) * p * 6.5 + 11.0, 0.13 + 0.16 * max(v_wave.w, 0.0), 0.16, 0.34, aa * 6.5);
		float ring = 1.0 - smoothstep(0.0, 0.5, aa * 6.5);
		thick += held * ring * oil.y * 0.20;
		pigment += held * ring * (oil.x * vec3(-0.05, 0.22, 1.0) - pow(oil.y, 6.0) * vec3(0.15, 0.22, 0.35)
				+ oil.x * (1.0 - oil.y) * vec3(0.35, 0.50, 0.55));
	} else if (kind == 1) {
		// Billes vertes serrées contre la paroi ; le cytoplasme reste incolore entre elles.
		float zone = skin * (1.0 - 0.90 * smoothstep(0.22, 0.42, depth + 0.16 * (noise(p * 3.0 + seed) - 0.5)));
		if (held > 0.01) {
			float grid = 7.6 + 1.2 * sin(seed * 2.9);
			// Ondulation lente : le semis se tord sans étirer les billes.
			vec2 g = p * grid + 0.8 * vec2(noise(p * 1.7 + seed), noise(p * 1.7 - seed));
			vec3 one = pearls(turn(0.4 + seed) * g, 0.80, 0.20, 0.50, aa * grid);
			vec3 two = pearls(turn(1.9 + seed) * g * 1.37 + 37.0, 0.70, 0.18, 0.46, aa * grid * 1.37);
			vec3 ball = one.x > two.x ? one : two;
			// Trop petites à l'écran, elles se fondent en leur moyenne au lieu de scintiller.
			float near = 1.0 - smoothstep(0.40, 0.90, aa * grid);
			float cover = mix(0.38, ball.x, near);
			// Quelques-unes se sont détachées vers le centre.
			float stray = held * (1.0 - zone) * step(0.84, one.z) * one.x * near;
			thick += (zone * near * ball.y + stray * one.y) * 0.12;
			pigment += (zone * cover + stray) * dye * (0.80 + 0.50 * ball.z * near)
					+ zone * near * ball.x * (1.0 - ball.y) * vec3(0.30, 0.14, 0.30);
		}
	} else if (kind == 2) {
		// Bandes fines de granules, inégales, qui se rejoignent aux deux pôles.
		float waist = sqrt(max(1.0 - p.x * p.x * 0.83, 0.06));
		float lane = p.y / waist * (8.0 + 0.8 * sin(seed * 2.1)) + 0.9 * (noise(p * 2.1 + seed) - 0.5)
				+ 0.35 * (noise(p * 6.0 - seed) - 0.5) + fract(seed * 0.73);
		float row = floor(lane + 0.5);
		float side = (lane - row) * 2.0;
		vec2 luck = hash22(vec2(row + 40.0, floor(seed)));
		float wide = mix(0.28, 0.85, luck.y);
		float along = p.x * 17.0 + 1.5 * noise(p * 5.0 + row) + luck.x * 9.0;
		float d = length(vec2((fract(along) - 0.5) * 1.6, side / wide));
		float near = 1.0 - smoothstep(0.35, 0.8, aa * 17.0);
		float grain = 1.0 - smoothstep(0.55, 0.90 + aa * 20.0, d);
		float band = 1.0 - smoothstep(wide * 0.55, wide + aa * 9.0, abs(side));
		// Trop serrées à l'écran ou aux pôles : un voile, jamais de moiré.
		float far = 1.0 - smoothstep(0.35, 0.9, aa * 9.0 / waist);
		// Interrompues par endroits.
		float broken = smoothstep(0.30, 0.50, noise(vec2(p.x * 3.2 + row * 7.0, row * 3.1 + seed)));
		float where = held * skin;
		thick += where * grain * near * broken * far * 0.075;
		pigment += where * dye * broken * mix(0.24, band * 0.35 + grain * near * 0.75, far);
	} else if (kind == 3) {
		// Granules rose-violet rangés sous la membrane, coeur clair.
		float zone = skin * (1.0 - smoothstep(0.14, 0.32, depth + 0.12 * (noise(p * 3.5 - seed) - 0.5)));
		vec2 g = p * 11.0 + 0.5 * vec2(noise(p * 4.0 + seed), noise(p * 4.0 - seed));
		vec3 one = pearls(turn(0.7 + seed) * g, 0.82, 0.20, 0.46, aa * 11.0);
		vec3 two = pearls(turn(2.3 + seed) * g * 1.3 + 19.0, 0.60, 0.18, 0.40, aa * 14.3);
		vec3 ball = one.x > two.x ? one : two;
		float near = 1.0 - smoothstep(0.40, 0.90, aa * 11.0);
		thick += zone * near * ball.y * 0.11;
		pigment += zone * dye * (mix(0.34, ball.x, near) * (0.85 + 0.7 * ball.z * near));
		// Quelques-uns égarés dans le coeur.
		float heart = smoothstep(0.18, 0.40, depth);
		pigment += held * heart * dye * one.x * step(0.84, one.z) * near * 0.6;
	} else if (kind == 4) {
		// Petits plastes brun olive, serrés en couronne, en files lâches vers un coeur clair,
		// sous une coque de verre striée et percée.
		vec2 g = p + 0.035 * vec2(noise(p * 4.0 + seed), noise(p * 4.0 - seed));
		vec3 one = plastid(turn(seed * 2.3) * g * 12.0, aa * 12.0);
		vec3 two = plastid(turn(seed * 2.3 + 1.0) * g * 13.7 + 17.0, aa * 13.7);
		vec3 leaf = one.x > two.x ? one : two;
		float near = 1.0 - smoothstep(0.40, 0.90, aa * 12.0);
		float cover = mix(0.55, leaf.x, near);
		float crown = smoothstep(0.065, 0.095, depth) * (1.0 - smoothstep(0.20, 0.34, depth));
		// Les files : un nombre entier par tour, effacées bien avant le centre.
		float strand = smoothstep(-0.1, 0.6, cos(a * 15.0 + 3.0 * noise(p * 3.0 + seed)));
		float files = strand * smoothstep(0.26, 0.44, length(p)) * smoothstep(0.20, 0.34, depth) * 0.85;
		// Une ceinture claire en travers.
		float across = p.x - 0.18 * sin(seed * 4.1);
		float girdle = exp(-pow(across / 0.055, 2.0));
		float zone = (crown + files) * (1.0 - 0.75 * girdle);
		float plate = zone * cover;
		thick += held * zone * near * leaf.x * leaf.y * 0.09;
		pigment += held * plate * dye * (0.95 + 0.55 * leaf.z * near + 0.25 * (1.0 - leaf.y) * near);
		pigment += held * dye * 0.10 * exp(-pow((abs(across) - 0.075) / 0.014, 2.0))
				* smoothstep(0.07, 0.10, depth);
		// Liseré de verre : stries et pores, en tours entiers, donc aucune couture.
		float fine = 1.0 - smoothstep(0.012, 0.035, aa);
		float line = smoothstep(0.1, 0.9, 0.5 + 0.5 * cos(a * 72.0));
		float glass = rim * smoothstep(0.010, 0.022, depth) * (1.0 - smoothstep(0.055, 0.075, depth));
		float pore = line * exp(-pow((depth - 0.045) / 0.012, 2.0));
		thick += glass * fine * (line * 0.06 + pore * 0.05);
		pigment += glass * fine * (line * vec3(0.10, 0.09, 0.08) + pore * vec3(0.20, 0.18, 0.14));
	} else {
		// Presque incolore : cristaux anguleux, vacuoles rondes à bord brillant.
		vec2 g = turn(seed * 1.7) * p * 6.0 + 3.0;
		vec2 i = floor(g);
		vec2 luck = hash22(i + 41.0);
		vec2 v = turn(luck.y * TAU) * (g - i - 0.5);
		float d = abs(v.x) * (1.4 + 2.0 * fract(luck.y * 5.3)) + abs(v.y) - (0.14 + 0.62 * fract(luck.x * 7.9));
		float soft = aa * 9.0;
		float on = step(luck.x, 0.42) * held * skin * (1.0 - smoothstep(0.3, 0.8, soft));
		float body = on * (1.0 - smoothstep(-soft, soft, d));
		float edge = on * (1.0 - smoothstep(0.02, 0.07 + soft, abs(d)));
		thick += body * (0.17 + 0.10 * sign(v.x));
		pigment += edge * vec3(0.55, 0.34, 0.20) + body * vec3(0.04, 0.0, -0.03);
		vec3 sac = pearls(turn(1.1 - seed) * p * 3.3 + 13.0, 0.55, 0.20, 0.44, aa * 3.3);
		float wall = sac.x * (1.0 - smoothstep(0.25, 0.65, sac.y));
		thick -= held * skin * sac.y * 0.14;
		pigment += held * skin * (wall * vec3(0.30, 0.18, 0.12) - (sac.x - wall) * dye * 0.3);
	}
}

// Gouttes claires du cytoplasme ; la première se remplit puis se vide d'un coup.
void vacuoles(vec2 p, float seed, float soft, float room, inout float thick, inout vec3 pigment) {
	for (int k = 0; k < 6; k++) {
		vec2 luck = hash22(vec2(float(k) + 0.5, floor(seed * 13.0) + 0.5));
		float a = luck.x * TAU;
		vec2 at = vec2(cos(a), sin(a)) * (0.30 + 0.38 * luck.y);
		at += 0.015 * vec2(sin(clock * 0.31 + a * 5.0), cos(clock * 0.27 + a * 3.0));
		float rad = 0.030 + 0.050 * fract(luck.x * 7.3);
		if (k == 0) {
			float cycle = fract(clock / 8.0 + luck.y);
			rad = 0.115 * smoothstep(0.0, 0.8, cycle) * (1.0 - smoothstep(0.92, 0.98, cycle));
		}
		float d = length(p - at) - rad;
		if (d > 0.05 + soft || rad < 0.01) {
			continue;
		}
		float body = room * (1.0 - smoothstep(-soft, soft, d));
		float wall = room * (1.0 - smoothstep(0.004, 0.012 + soft, abs(d)));
		thick -= body * 0.09 * sqrt(clamp(-d / rad, 0.0, 1.0));
		pigment *= 1.0 - 0.75 * body;
		pigment += wall * mix(vec3(1.0), hue(), 0.3) * 0.20
				- body * v_tint.rgb * (v_rank.y < 0.5 ? 0.22 : 0.04);
	}
}

void field(vec2 p, int row, float aa, out float thick, out vec3 pigment, out float outside,
		out float sd) {
	float blur = v_custom.w;
	float soft = max(aa, blur);
	float seed = v_self.x;
	thick = 0.0;
	pigment = vec3(0.0);
	outside = 0.0;
	float depth;
	vec2 raw = p;
	p *= 1.0 - v_self.y;
	// Aucun individu n'a tout à fait la même allure : 6 % au plus, les contacts lisent l'atlas.
	float stretch = 1.0 + 0.04 * v_rank.y * sin(seed * 5.3);
	p *= vec2(1.0 / stretch, stretch);
	sd = membrane(p, row, seed, depth);
	if (!distant) {
		reshape(raw, sd, depth);
	}
	float inside = 1.0 - smoothstep(-soft, soft, sd);
	if (inside > 0.0) {
		// Corps bombé, puis cytoplasme : grain fin, grains épars, lente circulation.
		thick += inside * 0.36 * (1.0 - exp(-depth * 6.0 / (1.0 + blur * 9.0)));
		float fine = exp(-blur * 26.0);
		if (fine > 0.02) {
			float grain = clamp(v_tint.w / 12.0, 0.55, 2.4) * (1.0 + 0.14 * v_rank.y * sin(seed * 8.9));
			vec2 stream = 0.05 * vec2(sin(p.y * 3.0 + clock * 0.23), cos(p.x * 3.0 - clock * 0.19));
			vec2 g = (p + stream) * grain;
			// Les cases des grains se tordent : aucun grillage, même de très près.
			g += 0.022 * vec2(noise(p * 9.0 + seed), noise(p * 9.0 - seed)) - 0.011;
			g = turn(seed) * g;
			int kind = int(v_rank.w + 0.5);
			// Cytoplasme clair quand la couleur est ailleurs.
			// Chez les autres, le grain se voit au relief et reste sans couleur.
			float grainy = kind == 0 ? 1.0 : 0.22;
			vec3 grain_tone = kind == 0 ? hue() : mix(vec3(1.0), hue(), 0.25);
			grainy *= 1.0 + 0.3 * v_rank.y * sin(seed * 3.7);
			float mottled = noise(g * 5.0 + seed) * 0.65 + noise(g * 13.0 - seed) * 0.35;
			// Bord clair, coeur chargé : la limite entre les deux est irrégulière.
			float lobe = noise(p * 2.2 + seed * 1.7) - 0.5;
			float room = smoothstep(0.08, 0.20, depth + 0.10 * (mottled - 0.5) + 0.26 * lobe) * fine;
			float rods = granules(vec2(g.x + g.y * 0.6, (g.y - g.x * 0.6) * 2.6) * 6.0 + seed, 0.5, aa * grain * 14.0);
			float dust = granules(g * 19.0 + seed, 0.75, aa * grain * 26.0 + 0.06);
			// Cyclose : le courant monte dans l'axe et redescend le long des bords. Deux phases
			// fondues l'une dans l'autre, pour couler sans jamais s'étirer.
			vec2 flow = vec2(1.0 - p.x * p.x - 3.0 * p.y * p.y, 2.0 * p.x * p.y) * grain * 0.55;
			float phase = fract(clock * 0.22);
			float other = fract(phase + 0.5);
			float beads = granules((g - flow * (phase - 0.5)) * 9.0 - seed, 0.45, aa * grain * 9.0)
					* (1.0 - abs(2.0 * phase - 1.0));
			beads += granules((g - flow * (other - 0.5)) * 9.0 + seed + 31.0, 0.45, aa * grain * 9.0)
					* (1.0 - abs(2.0 * other - 1.0));
			float full = max(v_wave.w, 0.0);
			if (full > 0.02) {
				// Repue : des poches de nourriture encombrent le cytoplasme.
				float stock = granules((g - flow * 0.06 * sin(clock * 0.5)) * 4.2 + seed * 3.0, 0.75 * full, aa * grain * 4.2);
				thick += room * stock * 0.16;
				pigment += room * stock * vec3(0.20, 0.24, 0.20);
			}
			// Grains nets de un à trois pixels, les uns denses, les autres réfringents.
			float sharp = 1.0 - smoothstep(0.35, 0.8, aa * grain * 19.0);
			if (sharp * room > 0.01) {
				float heap = room * sharp * smoothstep(0.34, 0.66, noise(g * 3.2 - seed * 2.0));
				float dark = granules(g * 18.0 + seed * 3.0, 0.8, aa * grain * 14.0 + 0.10);
				float pale = granules(g * 14.0 - seed * 5.0 + 7.0, 0.55, aa * grain * 11.0 + 0.10);
				thick += heap * (0.055 * dark + 0.065 * pale);
				pigment += heap * (dark * vec3(0.21, 0.21, 0.23) - pale * vec3(0.13))
						* (kind == 0 ? 1.0 : 0.45);
			}
			thick += room * (0.13 * mottled + 0.04 * dust + 0.085 * beads + 0.035 * rods);
			pigment += room * grainy * grain_tone * (0.55 * (mottled - 0.36) + dust * 0.17 + rods * 0.10
					+ beads * 0.30) * (1.0 + 0.5 * v_wave.w);
			if (!distant) {
				matter(kind, p, atan(p.y, p.x), depth, seed, aa, inside * fine,
						inside * smoothstep(0.0, 0.02, depth), thick, pigment);
			}
			// Proies en cours de digestion : de zéro à quatre, selon l'individu.
			for (int k = 0; k < int(v_rank.y * fract(seed * 0.618) * 4.99) && !distant; k++) {
				vec2 luck = hash22(vec2(float(k) + 31.5, floor(seed * 11.0) + 0.5));
				vec2 at = vec2(cos(luck.x * TAU), sin(luck.x * TAU)) * (0.25 + 0.40 * luck.y);
				float rad = 0.055 + 0.045 * fract(luck.y * 9.7);
				float d = length(p - at);
				float halo_in = inside * (1.0 - smoothstep(rad - soft, rad + soft, d));
				float prey = inside * (1.0 - smoothstep(rad * 0.45, rad * 0.62 + soft, d));
				pigment = pigment * (1.0 - 0.8 * halo_in) + prey * mix(vec3(0.45, 0.22, 0.60), vec3(0.50, 0.42, 0.62), luck.y);
				thick += prey * 0.12 - (halo_in - prey) * 0.07;
			}
			if (vacuoles_on && !distant) {
				vacuoles(p, seed, soft, inside * fine * smoothstep(0.0, 0.05, depth), thick, pigment);
			}
		}
	}
	// Vacuole digestive : elle se scelle autour de la proie, puis rétrécit.
	for (int i = 0; i < MEALS && !distant; i++) {
		vec4 m = v_meal[i];
		float sealed = smoothstep(0.14, 0.26, m.w) * (1.0 - smoothstep(0.86, 1.0, m.w));
		float rad = m.z * mix(1.55, 0.80, smoothstep(0.35, 1.0, m.w));
		float d = length(raw - m.xy) - rad;
		if (m.z <= 0.0 || sealed <= 0.0 || d > 0.08 + soft) {
			continue;
		}
		float body = sealed * (1.0 - smoothstep(-soft, soft, d));
		float wall = sealed * (1.0 - smoothstep(0.006, 0.018 + soft, abs(d)));
		thick += wall * 0.07 - body * 0.07;
		pigment = pigment * (1.0 - 0.85 * body) + wall * vec3(0.26, 0.28, 0.24);
	}
	vec3 whole = texelFetch(organelle_tex, ivec2(0, row), 0).rgb;
	int count = int(whole.r + 0.5);
	// Tournés dans un corps étroit, les organites en sortiraient.
	float loose = smoothstep(0.45, 0.90, whole.b);
	for (int i = 0; i < count; i++) {
		vec4 place = texelFetch(organelle_tex, ivec2(1 + i * 2, row), 0);
		vec3 info = texelFetch(organelle_tex, ivec2(2 + i * 2, row), 0).xyz;
		// Les cils suivent le contour tel qu'il est dessiné, pseudopodes compris.
		if (info.x < 0.5) {
			place.xy *= reach_out(atan(place.y, place.x), seed) * 0.97;
		} else {
			float swirl = loose * v_rank.y * 0.7 * sin(seed * 3.1);
			place.xy = turn(swirl) * place.xy * (1.0 - 0.08 * v_rank.y);
			place.w += swirl + v_rank.y * 1.4 * sin(seed + info.y * 7.0);
			place.z *= 1.0 + v_rank.y * mix(0.10, 0.22, loose) * sin(seed * 2.3 + info.y * 11.0);
			if (info.x > 2.5 && info.x < 3.5) {
				place.xy += loose * v_rank.y * 0.22 * fract(seed * 0.37) * vec2(cos(seed * 4.7), sin(seed * 4.7));
			}
		}
		// Les organites internes flottent un peu, chacun à son rythme.
		if (info.x > 0.5) {
			place.xy += 0.012 * vec2(sin(clock * 0.6 + info.y * 9.0), cos(clock * 0.5 + info.y * 7.0));
		}
		// Ce qui serait coupé par un contact est repoussé vers l'intérieur.
		float body = info.x > 0.5 ? place.z * 0.95 + 0.03 : 0.0;
		for (int k = 0; k < CONTACTS && !distant; k++) {
			vec4 c = v_contact[k];
			if (c.w <= 0.0) {
				break;
			}
			place.xy -= c.xy * max(dot(place.xy, c.xy) + body - c.z, 0.0);
		}
		float effort = distant ? 0.3 : v_custom.y;
		// Dans l'épaisseur de la cellule, tous les organites ne sont pas au foyer.
		float off_focus = info.x > 0.5 && info.x < 3.5 ? 0.004 + 0.040 * pow(fract(info.y * 3.7), 2.0) : 0.0;
		organelle(p, place, info, soft + off_focus, v_custom.z, effort, thick, pigment, outside);
	}
}

void vertex() {
	p_unit = VERTEX;
	v_custom = INSTANCE_CUSTOM;
	v_tint = COLOR;
	v_self = vec4(INSTANCE_CUSTOM.x * 1.7, 0.0, 0.0, 0.0);
	v_wave = vec4(0.0);
	v_rank = vec4(0.0);
	for (int i = 0; i < CONTACTS; i++) {
		v_contact[i] = vec4(0.0);
	}
	for (int i = 0; i < MEALS; i++) {
		v_meal[i] = vec4(0.0);
	}
	if (!distant && INSTANCE_ID < textureSize(deform_tex, 0).y) {
		for (int i = 0; i < CONTACTS; i++) {
			v_contact[i] = texelFetch(deform_tex, ivec2(i, INSTANCE_ID), 0);
		}
		v_self = texelFetch(deform_tex, ivec2(CONTACTS, INSTANCE_ID), 0);
		for (int i = 0; i < MEALS; i++) {
			v_meal[i] = texelFetch(deform_tex, ivec2(CONTACTS + 1 + i, INSTANCE_ID), 0);
		}
		v_wave = texelFetch(deform_tex, ivec2(CONTACTS + 1 + MEALS, INSTANCE_ID), 0);
		v_rank = texelFetch(deform_tex, ivec2(CONTACTS + 2 + MEALS, INSTANCE_ID), 0);
	}
}

void fragment() {
	vec2 p = p_unit;
	vec2 px = dFdx(p);
	vec2 py = dFdy(p);
	float aa = max(length(px), length(py));
	vec2 to_light = normalize(px * LAMP_DIR.x + py * LAMP_DIR.y);
	int row = int(v_custom.x + 0.5);
	float blur = v_custom.w;
	// Loin du corps et de tout battant, il n'y a rien à dessiner : on évite trois évaluations.
	vec2 head = texelFetch(organelle_tex, ivec2(0, row), 0).xy;
	if (length(p) > head.y * 1.25 + 0.36 + blur * 5.0) {
		bool empty = true;
		for (int i = 0; i < int(head.x + 0.5) && empty; i++) {
			vec4 place = texelFetch(organelle_tex, ivec2(1 + i * 2, row), 0);
			float shape = texelFetch(organelle_tex, ivec2(2 + i * 2, row), 0).x;
			empty = shape > 0.5 || length(p - place.xy) > place.z * 1.5 + 0.1;
		}
		if (empty) {
			discard;
		}
	}
	float shift = max(max(aa * 0.9, 0.011), blur * 0.7);

	float thick;
	float ignored_out;
	float ignored_sd;
	float outside;
	float sd;
	vec3 pigment;
	vec3 ignored_pigment;
	field(p, row, aa, thick, pigment, outside, sd);
	float toward;
	float away;
	field(p + to_light * shift, row, aa, toward, ignored_pigment, ignored_out, ignored_sd);
	field(p - to_light * shift, row, aa, away, ignored_pigment, ignored_out, ignored_sd);
	// Face à la lumière, l'épaisseur monte en s'éloignant d'elle.
	float relief = (away - toward) * 1.9 * gain / (1.0 + blur * 3.0);
	relief = relief / (1.0 + abs(relief) * 0.9);

	float soft = max(aa, blur);
	float inside = 1.0 - smoothstep(-soft, soft, sd);
	// Membrane : une épaisseur (feuillet sombre), un liseré clair dedans, un halo dehors.
	float w = max(0.016 * pow(12.0 / v_tint.w, 0.6), aa * 1.1) + blur * 0.6;
	// Plus large que toi : paroi épaisse, halo dur, liseré rougeâtre. Bien plus petite : pâle.
	float menace = v_rank.x;
	float small = v_rank.y * (1.0 - menace) * (1.0 - smoothstep(0.65, 0.95, v_rank.z));
	w *= 1.0 + 0.55 * menace - 0.25 * small;
	vec2 ring = normalize(p + 1e-4);
	float uneven = 1.0;
	float pleat = 0.0;
	if (membrane_on) {
		// Paroi tantôt fine, tantôt épaisse, doublée d'un repli interne par endroits.
		uneven = 0.45 + 1.25 * noise(ring * 2.6 + v_self.x + clock * 0.02);
		w = max(w * mix(0.6, 1.5, uneven - 0.45), aa * 1.1);
		float where = smoothstep(0.50, 0.66, noise(ring * 1.9 - v_self.x));
		float inward = w * 2.4 + 0.075 * noise(ring * 4.5 + v_self.x * 2.0 + clock * 0.03);
		pleat = where * exp(-pow((sd + inward) / (w * 0.7), 2.0)) / (1.0 + blur * 12.0);
	}
	float leaflet = uneven * exp(-pow((sd + w) / w, 2.0)) / (1.0 + blur * 12.0);
	float inner_rim = exp(-pow((sd + w * 3.4) / (w * 1.5), 2.0)) / (1.0 + blur * 12.0);
	// Halo de contraste de phase : un anneau vif contre la paroi, puis une longue traîne.
	float beyond = max(sd, 0.0);
	float halo = (0.68 * exp(-beyond / (0.030 + blur)) + 0.32 * exp(-beyond / (0.12 + blur))) * (1.0 - inside);
	halo *= 1.0 + 0.12 * menace - 0.35 * small;
	if (distant) {
		// Loin sous le plan : une masse marbrée, jamais un anneau.
		leaflet *= 0.2;
		inner_rim *= 0.2;
		pleat = 0.0;
		halo *= 0.15;
	}

	float hungry = max(-v_wave.w, 0.0);
	float full = max(v_wave.w, 0.0);
	// Affamée, elle pâlit sans perdre sa couleur.
	vec3 tint = mix(v_tint.rgb, vec3(dot(v_tint.rgb, vec3(0.33))), 0.18 * hungry) * (1.0 + 0.25 * full);
	vec3 absorb = pigment * (distant ? 0.5 : 1.0);
	absorb *= 1.0 - 0.45 * hungry;
	// La teinte à plat ne reste forte que chez le joueur : ailleurs la couleur est dans le contenu.
	int kind = int(v_rank.w + 0.5);
	float wash = kind == 0 ? 1.0 : (kind == 5 ? 0.35 : 0.07);
	absorb += inside * tint * (0.17 + 0.32 * thick) * wash * (1.0 - 0.5 * hungry + 0.35 * full);
	// Corps bombé : une ombre neutre suit l'épaisseur.
	if (kind > 0) {
		absorb += inside * max(thick - 0.12, 0.0) * vec3(0.20, 0.17, 0.17);
	}
	// Une poche claire peut effacer la teinte du corps, jamais plus.
	absorb = max(absorb, vec3(0.0));
	absorb += (leaflet + pleat * 0.42) * (tint * 0.40 + vec3(0.34)) * (1.0 - 0.4 * small);
	absorb += leaflet * menace * vec3(0.0, 0.55, 0.75);
	if (distant) {
		absorb += inside * vec3(0.55, 0.45, 0.40) * smoothstep(0.35, 0.75, noise(p * 2.6 + v_custom.x * 9.0));
	}
	vec3 through = exp(-absorb * gain);
	float bright = v_rank.w > 4.5 ? 0.20 : 0.0;
	float light = relief + inner_rim * (0.10 + 0.22 * full + bright) + halo * 0.34 / (1.0 + blur * 6.0);
	// Franges : côté sombre bleuté, côté clair ambré.
	through *= max(1.0 + min(light, 0.0) * vec3(1.14, 1.0, 0.84), vec3(0.0));
	float least = min(through.r, min(through.g, through.b));
	vec3 color = BACKDROP * (through - least);
	color += vec3(1.0, 0.955, 0.83) * max(light, 0.0) * 0.72;
	// Léger voile laiteux : le cytoplasme diffuse la lumière.
	float alpha = 1.0 - least;
	// Liseré rougeâtre d'une menace : de la lumière retirée autour, pas une lueur ajoutée.
	float warn = menace * 0.88 * exp(-pow((sd - 0.026) / 0.028, 2.0));
	color = color * (1.0 - warn) + vec3(0.84, 0.21, 0.05) * warn;
	alpha += warn * (1.0 - alpha);
	// Bord clair et fin contre la paroi, avec un reflet d'interférence : vert d'eau et mauve.
	float glint = distant ? 0.0 : exp(-pow((sd + w * 0.15) / (w * 0.55), 2.0)) / (1.0 + blur * 30.0);
	vec3 film = mix(vec3(0.55, 1.0, 0.95), vec3(0.85, 0.70, 1.0),
			0.5 + 0.5 * sin(2.0 * atan(p.y, p.x) + v_self.x * 2.0 + sd * 40.0));
	color += film * glint * 0.16 * (1.0 - 0.6 * menace);
	float veil = inside * (0.02 + 0.14 * hungry);
	color = color * (1.0 - veil) + BACKDROP * vec3(1.18, 1.14, 1.04) * veil;
	alpha = alpha + veil * (1.0 - alpha);
	// Récompense et danger, en lumière ajoutée : éclat doré du repas, crête du palier, coup.
	if (v_self.z + v_self.w + v_wave.x > 0.004) {
		float a = atan(p.y, p.x);
		float rim_in = inside * exp(sd / 0.16);
		float rim_out = (1.0 - inside) * exp(-max(sd, 0.0) / 0.10);
		// Le repas dore la cellule sans jamais la brûler en blanc.
		float room_left = max(0.82 - max(color.r, color.g), 0.0);
		color += vec3(1.0, 0.74, 0.30) * min(v_self.z * (0.11 * rim_in + 0.025 * inside + 0.06 * rim_out), room_left);
		color += vec3(1.0, 0.88, 0.62) * crest(a) * (0.55 * rim_in + 0.35 * rim_out);
		float hit = v_self.w * 0.30 + wound(a);
		color += vec3(1.0, 0.26, 0.12) * hit * (0.60 * rim_in + 0.40 * rim_out);
	}
	float fade = distant ? v_custom.y : 1.0;
	COLOR = vec4(color, alpha) * fade;
}
