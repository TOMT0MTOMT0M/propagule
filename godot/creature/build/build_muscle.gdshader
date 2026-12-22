shader_type spatial;
render_mode cull_back;
// La peau du corps rendue « écorchée » : faisceaux de fibres le long de l'os porteur, ventres
// musculaires séparés par des sillons, tendons nacrés près des articulations. La chair avance le
// long du squelette (UV.y = place dans la pousse).

#include "res://creature/shaders/organic.gdshaderinc"

uniform float muscle_front = 2.0;
uniform float size = 1.0; // longueur du corps, mètres
uniform vec3 deep_color : source_color = vec3(0.23, 0.035, 0.040);
uniform vec3 red_color : source_color = vec3(0.50, 0.12, 0.10);
uniform vec3 rose_color : source_color = vec3(0.66, 0.27, 0.22);
uniform vec3 tendon_color : source_color = vec3(0.80, 0.70, 0.58);
uniform vec3 bone_head[80];
uniform vec3 bone_tail[80];
uniform float bone_ray[80]; // 1 : rayon de voile, gaine pâle et non muscle
uniform float breath = 0.0;
uniform float tone[80];
uniform vec4 mouth = vec4(0.0);
uniform float mouth_open = 0.0;
uniform vec4 orbits[8];
uniform int orbit_count = 0;

varying vec3 rest;
varying vec3 rel;
varying vec3 axis;
varying float along_bone; // 0 à la tête de l'os, 1 au bout
varying float ray;
varying float bone_length;

void vertex() {
	rest = CUSTOM0.xyz;
	ivec4 held = ivec4(CUSTOM2 + 0.5);
	rel = vec3(0.0);
	axis = vec3(0.0);
	along_bone = 0.0;
	ray = 0.0;
	bone_length = 0.0;
	float total = max(dot(CUSTOM3, vec4(1.0)), 0.001);
	for (int k = 0; k < 4; k++) {
		float w = CUSTOM3[k] / total;
		vec3 a = bone_head[held[k]], b = bone_tail[held[k]];
		vec3 d = b - a;
		float len = max(length(d), 0.001);
		ray += w * bone_ray[held[k]];
		bone_length += w * len;
		rel += w * (rest - a);
		axis += w * d / len;
		along_bone += w * clamp(dot(rest - a, d) / (len * len), -1.0, 2.0);
	}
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

void fragment() {
	vec3 geo_n = normalize(NORMAL);
	vec3 dir = normalize(axis + vec3(0.0, 0.0, 0.0001));
	float along = dot(rel, dir);
	vec3 across = rel - dir * along;
	float px = max(length(dFdx(rest)), length(dFdy(rest)));

	// Les fibres : un bruit étiré le long de l'os.
	float fine = size * 0.0062;
	vec3 fp = (across + dir * along * 0.07) / fine;
	vec4 f1 = noise_d(fp);
	vec4 f2 = noise_d(fp * 2.3 + 11.0);
	float fade = 1.0 - smoothstep(0.25, 0.7, px / (fine * 0.45));
	float fibre = (f1.x + f2.x * 0.55) * fade;

	// Les ventres : des cellules très allongées, séparées par des sillons de fascia.
	float belly = size * 0.060;
	vec4 warp = noise_d(rest / (belly * 1.6) + 5.0);
	vec3 bp = (across + dir * along * 0.11) / belly + warp.yzw * 0.22;
	float border; vec3 slope; vec3 to; vec3 rnd;
	cells(bp, 0.95, border, slope, to, rnd);
	float groove = 1.0 - smoothstep(0.0, 0.13, border);
	float dome = 1.0 - clamp(border / 0.34, 0.0, 1.0);

	// Tendons et aponévroses aux bouts des os.
	// Au-delà du bout (museau, doigts), ce n'est plus une articulation.
	float ends = min(abs(along_bone), abs(1.0 - along_bone));
	float streak = noise_d(across / (fine * 2.6) + 29.0).x;
	float tendon = 1.0 - smoothstep(0.045, 0.19, ends + streak * 0.11 + (rnd.x - 0.5) * 0.08);
	// Jamais de grande calotte pâle : un tendon reste court, même sur un os trapu.
	tendon *= 1.0 - smoothstep(size * 0.015, size * 0.05, ends * bone_length);
	float sheet = smoothstep(0.20, 0.42, noise_d((across * 0.7 + dir * along * 0.4) / (belly * 1.3) + 41.0).x);
	tendon = clamp(max(tendon, sheet * 0.28), 0.0, 1.0);

	vec3 col = mix(deep_color, red_color, smoothstep(-0.45, 0.15, fibre + (rnd.y - 0.5) * 0.5));
	col = mix(col, rose_color, smoothstep(0.12, 0.55, fibre + (rnd.z - 0.5) * 0.35));
	col = mix(col, tendon_color * (0.82 + fibre * 0.35), tendon * 0.92);
	col = mix(col, deep_color * 0.45, groove * (1.0 - tendon * 0.6) * 0.55);
	col = mix(col, tendon_color * 0.8, ray);
	// Les fines membranes blanchâtres qui gainent les ventres.
	col = mix(col, tendon_color * 0.8, smoothstep(0.30, 0.55, f2.x * fade) * 0.22 * dome);

	vec3 grad = (f1.yzw * 0.13 + f2.yzw * 0.09) * fade;
	grad += slope * dome * 0.35;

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
	float rough = 0.46 + f2.x * 0.12 - tendon * 0.08 - wet * 0.2 - rim * 0.2;
	ROUGHNESS = clamp(rough, 0.22, 0.9);
	SPECULAR = 0.38 * (1.0 - groove * 0.7);
	AO = 1.0 - groove * 0.5;
	AO_LIGHT_AFFECT = 0.4;
	RIM = 0.18;
	RIM_TINT = 0.6;
	BACKLIGHT = vec3(0.18, 0.03, 0.02);
	EMISSION = vec3(0.5, 0.14, 0.09) * rim * rim * 0.35;
}
