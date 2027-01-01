shader_type spatial;
render_mode cull_back;
// La peau du corps rendue « écorchée ». Les fibres suivent, dans le plan de la peau, les os que la peau recouvre : un os
// en travers (ceinture d'épaule, de bassin) n'y compte presque pas, ses voisins le remplacent. Autour de chaque
// segment, dix ventres au plus, larges comme lui, séparés par des sillons ; tendons nacrés aux bouts des os des
// membres. La chair avance le long du squelette (UV.y = place dans la pousse).

#include "res://creature/shaders/organic.gdshaderinc"

uniform float muscle_front = 2.0;
uniform float size = 1.0; // longueur du corps, mètres
uniform vec3 deep_color : source_color = vec3(0.19, 0.045, 0.045);
uniform vec3 red_color : source_color = vec3(0.405, 0.145, 0.130);
uniform vec3 rose_color : source_color = vec3(0.53, 0.29, 0.25);
uniform vec3 tendon_color : source_color = vec3(0.74, 0.67, 0.58);
uniform vec3 bone_head[80];
uniform vec3 bone_tail[80];
uniform float bone_ray[80]; // 1 : rayon de voile, gaine pâle et non muscle
uniform float breath = 0.0;
uniform float tone[80];
uniform vec4 mouth = vec4(0.0);
uniform float mouth_open = 0.0;
uniform vec4 orbits[8];
uniform int orbit_count = 0;

// Ventres musculaires autour d'un segment, dos compris.
const float BELLIES = 10.0;

varying vec3 rest;
varying vec3 skin_n;
varying vec3 out_from; // de l'axe du segment à la peau
varying vec3 pull_a; // directions des os voisins, en tenseur : un os n'a pas de sens, juste une direction
varying vec3 pull_b;
varying float sinew; // 0 au milieu du segment, 1 à l'articulation
varying float ray;

// Ce que l'os `i` apporte à ce point de la peau, avec le poids `w`.
void feel(int i, float w, vec3 n, inout float total, inout vec3 off, inout vec3 ta, inout vec3 tb, inout float ends) {
	vec3 a = bone_head[i];
	vec3 d = bone_tail[i] - a;
	float len = max(length(d), 0.001);
	d /= len;
	float facing = dot(n, d);
	float lying = 1.0 - facing * facing;
	w *= lying * lying;
	vec3 q = rest - a;
	float t = dot(q, d) / len;
	total += w;
	off += w * (q - d * clamp(t, 0.0, 1.0) * len);
	ta += w * d * d;
	tb += w * d.yzx * d.zxy;
	// Un tendon : aux deux bouts d'un os long et mince, hors du plan médian (échine, cou, queue).
	float lean = len / max(length(q - d * t * len), 0.0001);
	float limb = smoothstep(1.1, 2.6, lean) * smoothstep(0.05, 0.09, len / size);
	limb *= smoothstep(0.004, 0.012, max(abs(a.x), abs(bone_tail[i].x)) / size);
	float end = min(abs(t) / 0.8, abs(1.0 - t));
	ends += w * limb * (1.0 - end / mix(0.30, 0.65, smoothstep(4.0, 9.0, lean)));
}

void vertex() {
	rest = CUSTOM0.xyz;
	ivec4 held = ivec4(CUSTOM2 + 0.5);
	skin_n = NORMAL;
	ray = 0.0;
	float total = 0.0, ends = 0.0;
	vec3 off = vec3(0.0), ta = vec3(0.0), tb = vec3(0.0);
	float held_all = max(dot(CUSTOM3, vec4(1.0)), 0.001);
	for (int k = 0; k < 4; k++) {
		float w = CUSTOM3[k] / held_all;
		ray += w * bone_ray[held[k]];
		feel(held[k], w, NORMAL, total, off, ta, tb, ends);
	}
	// Les voisins, pour un peu : ils ne pèsent que là où les os porteurs sont en travers de la peau.
	float near_all = 0.0, near = 0.0, near_ends = 0.0;
	vec3 near_off = vec3(0.0), near_a = vec3(0.0), near_b = vec3(0.0);
	for (int i = 0; i < 80; i++) {
		vec3 d = bone_tail[i] - bone_head[i];
		float len2 = dot(d, d);
		if (len2 < 0.000001 || bone_ray[i] > 0.5) {
			continue;
		}
		vec3 q = rest - bone_head[i];
		float far = length(q - d * clamp(dot(q, d) / len2, 0.0, 1.0)) / size + 0.004;
		float facing = dot(NORMAL, d);
		float lying = 1.0 - facing * facing / len2;
		float w = 0.000000001 / pow(far, 5.0);
		near_all += w * (lying * lying + 0.0001);
		feel(i, w, NORMAL, near, near_off, near_a, near_b, near_ends);
	}
	float part = 0.12 / max(near_all, 1e-12);
	total = max(total + near * part, 1e-6);
	out_from = (off + near_off * part) / total;
	pull_a = (ta + near_a * part) / total;
	pull_b = (tb + near_b * part) / total;
	sinew = (ends + near_ends * part) / total;
	VERTEX += NORMAL * (breath * UV.x + tone[int(UV2.x + 0.5)] * UV2.y - 0.0045 * size);
	if (mouth.z > 0.0) {
		float back = mouth.x - rest.z;
		float line = mouth.y + mouth.w * back;
		float near = (1.0 - smoothstep(0.35, 1.0, back / mouth.z)) * smoothstep(-mouth.z * 0.9, 0.0, -back + mouth.z * 0.9);
		float below = 1.0 - smoothstep(-mouth.z * 0.07, mouth.z * 0.03, rest.y - line);
		float deep = smoothstep(-mouth.z * 0.9, -mouth.z * 0.3, rest.y - line);
		VERTEX.y -= mouth_open * below * near * deep * mouth.z * 0.30;
	}
}

// Un bruit étiré le long de `dir` : moyenne pondérée de pas plus courts que ses grains.
vec4 combed(vec3 p, vec3 dir, int reach, float gap) {
	vec4 sum = vec4(0.0);
	for (int k = -reach; k <= reach; k++) {
		float s = float(k) / float(reach + 1);
		sum += noise_d(p + dir * float(k) * gap) * (1.0 - s * s);
	}
	sum /= sqrt(float(2 * reach + 1) * gap * 0.6);
	sum.yzw -= dir * dot(sum.yzw, dir);
	return sum;
}

void fragment() {
	vec3 geo_n = normalize(NORMAL);
	float px = max(length(dFdx(rest)), length(dFdy(rest)));

	// La direction des fibres : la plus forte du tenseur, dans le plan de la peau.
	vec3 n = normalize(skin_n);
	vec3 e1 = normalize(cross(n, abs(n.y) > 0.8 ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0)));
	vec3 e2 = cross(n, e1);
	vec3 m1 = pull_a * e1 + pull_b.zxy * e1.yzx + pull_b.yzx * e1.zxy;
	vec3 m2 = pull_a * e2 + pull_b.zxy * e2.yzx + pull_b.yzx * e2.zxy;
	float turn = 0.5 * atan(2.0 * dot(e2, m1), dot(e1, m1) - dot(e2, m2) + 1e-7);
	vec3 dir = e1 * cos(turn) + e2 * sin(turn);

	// Des faisceaux assez larges pour se lire de loin ; chaque octave s'efface quand elle passe sous le pixel.
	float fine = size * 0.0085;
	vec4 f1 = combed(rest / fine, dir, 8, 0.55) * (1.0 - smoothstep(0.35, 0.8, px / fine));
	vec4 f2 = combed(rest / fine * 2.3 + 11.0, dir, 4, 0.55) * (1.0 - smoothstep(0.35, 0.8, px * 2.3 / fine));
	float fibre = f1.x + f2.x * 0.5;

	// Les ventres : des quartiers autour du segment, à sa mesure, comptés depuis le flanc et pareils des deux côtés.
	vec4 warp = combed(rest / (size * 0.13) + 5.0, dir, 3, 0.6);
	vec3 from = abs(dir.x) < 0.8 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
	vec3 u = normalize(from - dir * dot(from, dir));
	vec3 spoke = out_from - dir * dot(out_from, dir);
	float angle = atan(dot(spoke, cross(dir, u)), dot(spoke, u));
	float place = abs(angle) * BELLIES / TAU + warp.x * 0.4;
	float belly = floor(place + 0.5);
	float across = place - belly; // -0,5 à 0,5
	float wide = max(length(spoke), size * 0.02) * TAU / BELLIES;
	vec3 rnd = hash3(ivec3(int(belly), 7, 3));

	// Un bord de ventre ne vaut que là où il file avec les fibres ; en travers, il se fond.
	vec3 side = cross(n, dir);
	vec3 rx = dFdx(rest), ry = dFdy(rest);
	vec2 dp = vec2(dFdx(place), dFdy(place));
	float down = dp.x * dot(ry, side) - dp.y * dot(rx, side);
	float over_edge = dp.y * dot(rx, dir) - dp.x * dot(ry, dir);
	float along = smoothstep(0.35, 0.75, over_edge * over_edge / (over_edge * over_edge + down * down + 1e-14));

	// Tendons aux bouts des os des membres, chaque ventre à sa hauteur ; fascia clair effiloché sur l'échine.
	float tendon = smoothstep(0.25, 0.75, sinew * 1.15 + fibre * 0.16 + (rnd.x - 0.5) * 0.45);
	float back_up = smoothstep(0.62, 0.93, spoke.y / max(length(spoke), 0.0001));
	back_up *= 1.0 - smoothstep(0.35, 0.7, abs(dir.y));
	tendon = max(tendon, back_up * smoothstep(-0.35, 0.45, fibre + (rnd.x - 0.5) * 0.3) * 0.62);

	// Un sillon fin, plein au milieu du muscle, effacé à ses bouts et là où il serait plus fin que le pixel.
	float groove = max(min(size * 0.0040, wide * 0.15), px * 1.3);
	groove = 1.0 - smoothstep(0.0, groove, (0.5 - abs(across)) * wide);
	groove *= along * (1.0 - smoothstep(0.10, 0.30, px / wide)) * (1.0 - tendon * 0.75);
	groove *= clamp(0.75 + fibre * 0.35, 0.0, 1.0);

	vec3 col = mix(deep_color, red_color, smoothstep(-0.55, 0.35, fibre));
	col = mix(col, rose_color, smoothstep(0.15, 0.95, fibre) * 0.7);
	col *= 0.72 + 0.72 * rnd.y;
	col = mix(col, tendon_color * (0.82 + fibre * 0.2), tendon * 0.88);
	col = mix(col, deep_color * 0.6, groove * 0.9);
	col = mix(col, tendon_color * 0.8, ray);

	vec3 grad = f1.yzw * 0.13 + f2.yzw * 0.07;
	grad += side * sign(across) * sign(angle) * smoothstep(0.15, 0.5, abs(across)) * along * 0.5;

	float wet = 0.0;
	if (orbit_count > 0) {
		float q = 1e6;
		for (int i = 0; i < orbit_count; i++) {
			q = min(q, length(rest - orbits[i].xyz) / orbits[i].w);
		}
		float ring = 1.0 - smoothstep(1.0, 1.7, q);
		col = mix(col, deep_color * 0.3, ring);
	}
	if (mouth.z > 0.0) {
		float back = mouth.x - rest.z;
		float line = mouth.y + mouth.w * back;
		float half_gap = mouth.z * (0.012 + 0.085 * mouth_open) * (1.0 - smoothstep(0.55, 1.0, back / mouth.z));
		float d = abs(rest.y - line + mouth.z * 0.035 * mouth_open);
		float cavity = (1.0 - smoothstep(half_gap * 0.7, half_gap, d)) * step(0.001, half_gap);
		float gum = smoothstep(half_gap * 1.7, half_gap, d) * (1.0 - cavity) * step(0.001, half_gap) * step(-0.1, back);
		col = mix(col, rose_color * 1.25, gum * 0.8);
		col = mix(col, vec3(0.035, 0.004, 0.006), cavity);
		wet = cavity + gum;
	}

	// Le front de la chair : des langues le long des fibres, bord frais et translucide.
	float creep = UV.y + f1.x * 0.028 + warp.x * 0.05 + (rnd.x - 0.5) * 0.02;
	float over = muscle_front - creep;
	// Un rayon de voile reste un os nu : il n'a pas de chair à porter.
	if (over < 0.0 || ray > 0.5) {
		discard;
	}
	float rim = 1.0 - smoothstep(0.0, 0.075, over);
	col = mix(col, vec3(0.78, 0.42, 0.34), rim * rim * 0.85);

	NORMAL = bump(VERTEX, geo_n, rest, grad * mix(1.0, 0.4, tendon), 1.0);
	ALBEDO = col;
	float rough = 0.56 + f2.x * 0.10 - tendon * 0.08 - wet * 0.2 - rim * 0.2;
	ROUGHNESS = clamp(rough, 0.22, 0.9);
	SPECULAR = 0.26 * (1.0 - groove * 0.7);
	AO = 1.0 - groove * 0.5;
	AO_LIGHT_AFFECT = 0.4;
	RIM = 0.06;
	RIM_TINT = 0.6;
	BACKLIGHT = vec3(0.07, 0.012, 0.010);
	EMISSION = vec3(0.5, 0.14, 0.09) * rim * rim * 0.35;
}
