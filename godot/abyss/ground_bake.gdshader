// Cuit une seule fois le fond : R hauteur, G tapis pourpre, B tapis vert, A film rouge sombre.
// Coûteux exprès : il ne tourne que sur une image. Tout se répète sur GROUND_SPAN.
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "abyss_common.gdshaderinc"

// Distance au bord des plaques minérales et hasard de la plaque.
vec3 plates(vec2 p, float period) {
	vec2 i = floor(p);
	float first = 9.0;
	float second = 9.0;
	float luck = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 cell = i + vec2(float(x), float(y));
			vec2 pick = hash22(mod(cell, period) + 71.0);
			float d = length(cell + 0.1 + 0.8 * pick - p);
			if (d < first) {
				second = first;
				first = d;
				luck = pick.x;
			} else {
				second = min(second, d);
			}
		}
	}
	return vec3(second - first, luck, first);
}

// Filaments : crêtes d'un bruit très étiré. Un cisaillement entier garde la répétition.
float strand(vec2 uv, vec2 period, float shear) {
	vec2 p = vec2(uv.x, uv.y + shear * uv.x) * period;
	vec2 i = floor(p);
	vec2 f = p - i;
	vec2 u = f * f * (3.0 - 2.0 * f);
	float v[4];
	for (int k = 0; k < 4; k++) {
		vec2 o = vec2(float(k & 1), float(k >> 1));
		v[k] = dot(normalize(hash22(mod(i + o, period) + 500.0) - 0.5), f - o);
	}
	float n = mix(mix(v[0], v[1], u.x), mix(v[2], v[3], u.x), u.y);
	return pow(max(1.0 - abs(n) * 5.5, 0.0), 1.5);
}

float cloud(vec2 uv, float period) {
	float sum = 0.0;
	float weight = 0.5;
	for (int k = 0; k < 5; k++) {
		sum += tiled_noise(uv * period + float(k) * 5.3, period) * weight;
		period *= 2.0;
		weight *= 0.5;
	}
	return sum / 0.97;
}

void fragment() {
	vec2 uv = UV;
	vec2 warp = vec2(tiled_noise(uv * 14.0, 14.0), tiled_noise(uv * 14.0 + 7.0, 14.0)) - 0.5;
	vec2 at = uv + warp * 0.035;
	float broad = cloud(uv, 5.0);

	// Minéral : plaques cristallines cassées, poussière, creux.
	vec3 large = plates(at * 22.0, 22.0);
	vec3 small = plates(at * 74.0 + 0.5, 74.0);
	float rock = 0.40 * broad + 0.17 * large.y * smoothstep(0.0, 0.42, large.x);
	rock += 0.10 * small.y * smoothstep(0.0, 0.25, small.x);
	rock += 0.22 * cloud(uv, 48.0);

	float region_a = cloud(uv + 0.31, 4.0) + 0.16 * (cloud(at, 40.0) - 0.5);
	float region_b = cloud(uv + 0.67, 4.0) + 0.16 * (cloud(at + 0.2, 40.0) - 0.5);
	float region_c = cloud(uv + 0.12, 6.0) + 0.20 * (cloud(at + 0.4, 50.0) - 0.5);

	// Pourpre : grains serrés, en coussins.
	float purple = smoothstep(0.52, 0.57, region_a);
	vec3 beads = plates(uv * 190.0, 190.0);
	float cushion = purple * (0.45 + 0.55 * (1.0 - smoothstep(0.15, 0.62, beads.z)) * (0.5 + beads.y)) * (0.25 + 1.5 * cloud(uv, 24.0));

	// Vert : filaments feutrés, dans deux directions.
	float green = smoothstep(0.53, 0.60, region_b) * (1.0 - purple * 0.85);
	vec2 lean = vec2(tiled_noise(uv * 6.0, 6.0), tiled_noise(uv * 6.0 + 3.0, 6.0)) - 0.5;
	vec2 bent = uv + lean * 0.10 + warp * 0.03;
	float threads = 0.0;
	threads = max(threads, strand(bent, vec2(9.0, 74.0), 0.0));
	threads = max(threads, strand(bent + 0.13, vec2(11.0, 62.0), 1.0) * 0.9);
	threads = max(threads, strand(bent.yx + 0.41, vec2(8.0, 66.0), -1.0) * 0.8);
	threads = max(threads, strand(bent.yx + 0.77, vec2(13.0, 88.0), 0.0) * 0.6);
	threads *= 0.35 + 1.1 * tiled_noise(uv * 30.0, 30.0);
	float felt = green * (0.30 + 0.9 * threads);

	// Rouge sombre : film mince qui suit les creux de la roche.
	float red = smoothstep(0.52, 0.60, region_c) * (1.0 - purple) * (1.0 - 0.8 * green);
	red *= 0.45 + 0.75 * (1.0 - smoothstep(0.05, 0.35, large.x)) * cloud(uv, 32.0) * 1.6;

	// Un tapis épais noie les cassures de la roche.
	rock = mix(rock, 0.30 * broad + 0.34 * cloud(uv, 18.0), clamp(purple * 0.85 + green * 0.6, 0.0, 1.0));
	float height = rock + 0.10 * cushion + 0.14 * felt + 0.03 * red;
	COLOR = vec4(height, clamp(cushion, 0.0, 1.0), clamp(felt, 0.0, 1.0), clamp(red, 0.0, 1.0));
}
