shader_type spatial;
// Paroi de terre sous une souche : horizons bruns, cailloux pris, humidité, et un peu
// de mousse seulement où le jour entre (docs/references/sol-de-pres.md).

#include "den_noise.gdshaderinc"

uniform vec3 den_at; // centre du gîte, au niveau du plancher
uniform vec3 den_mouth; // vers l'entrée

varying vec3 world_at;
varying vec3 world_normal;

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 p = world_at - den_at;
	float blur = length(fwidth(world_at));
	float fine_seen = clamp(1.0 - blur / 0.02, 0.0, 1.0);
	// Trois échelles : la motte, la poignée, le grain.
	float big = den_noise(p * 1.3);
	float mid = den_noise(p * 5.0 + 11.0);
	float fine = den_noise(p * 24.0 + 23.0);
	float crumb = den_noise(p * 71.0 + 5.0);
	float h = p.y + (big - 0.5) * 0.55 + (mid - 0.5) * 0.14;

	// Albédos linéaires, du bas vers le haut : gravier argileux, brun rouge, brun, humus noir.
	vec3 color = mix(vec3(0.150, 0.118, 0.078), vec3(0.128, 0.076, 0.042), smoothstep(0.24, 0.40, h));
	color = mix(color, vec3(0.088, 0.052, 0.029), smoothstep(0.66, 0.86, h));
	color = mix(color, vec3(0.036, 0.023, 0.014), smoothstep(1.14, 1.34, h));
	color *= mix(0.62, 1.35, mid) * mix(1.0, mix(0.65, 1.4, fine), fine_seen) * mix(1.0, mix(0.75, 1.25, crumb), fine_seen);
	float height = (mid - 0.5) * 0.05 + (fine - 0.5) * 0.016 * fine_seen + (crumb - 0.5) * 0.004 * fine_seen;
	float rough = 0.92;

	// Cailloux : gros et rares en bas, petits partout, à demi pris dans la terre.
	vec3 warp = vec3(fine, mid, crumb) - 0.5;
	for (int k = 0; k < 2; k++) {
		float size = k == 0 ? 0.17 : 0.055;
		Cell c = den_cell(p * vec3(1.0, 1.35, 1.0) / size + warp * 0.22 + float(k) * 7.7);
		float held = (k == 0 ? 0.24 : 0.26) * (1.0 - smoothstep(0.4, 1.2, h) * 0.7);
		float radius = 0.20 + 0.28 * c.id.y;
		float stone = step(c.id.x, held) * (1.0 - smoothstep(radius - 0.05, radius, c.near));
		float seen = clamp(1.0 - blur / (size * 0.5), 0.0, 1.0);
		stone *= seen;
		float round_ = sqrt(max(1.0 - c.near * c.near / (radius * radius), 0.0));
		vec3 tone = mix(vec3(0.17, 0.14, 0.10), vec3(0.34, 0.26, 0.16), c.id.z);
		tone = mix(tone, vec3(0.21, 0.095, 0.045), step(0.78, c.id.y));
		tone = mix(tone, vec3(0.075, 0.068, 0.060), step(c.id.z, 0.18));
		// La terre reste dans les creux de la pierre et la cerne d'ombre.
		color *= 1.0 - 0.22 * step(c.id.x, held) * seen * smoothstep(radius + 0.10, radius, c.near) * (1.0 - stone);
		color = mix(color, tone * mix(0.7, 1.25, fine) * mix(0.55, 1.0, round_), stone * mix(0.95, 0.55, smoothstep(0.45, 0.75, mid)));
		height = mix(height, round_ * size * 0.35 + (fine - 0.5) * 0.006, stone);
		rough = mix(rough, 0.62, stone);
	}

	// Suintements : terre sombre et luisante, en plaques.
	float wet = smoothstep(0.56, 0.72, den_noise(p * vec3(2.2, 1.1, 2.2) + 71.0) + (mid - 0.5) * 0.25);
	color *= mix(vec3(1.0), vec3(0.50, 0.46, 0.44), wet);
	rough = mix(rough, 0.28, wet);

	// Mousse : coussins près de l'entrée, là où le jour touche.
	float day = dot(p, den_mouth) + (big - 0.5) * 1.2 + (mid - 0.5) * 0.7;
	float moss = smoothstep(1.05, 1.55, day) * smoothstep(0.40, 0.56, den_noise(p * 7.0 + 90.0) * 0.6 + mid * 0.4);
	color = mix(color, mix(vec3(0.035, 0.085, 0.012), vec3(0.17, 0.25, 0.035), fine * crumb * 1.6), moss);
	height += moss * (0.025 * mid + 0.012 * crumb * fine_seen);
	rough = mix(rough, 0.95, moss);

	// Creux ombrés : le relief des mottes se lit même sans lumière rasante.
	float ao = clamp(0.55 + mid * 0.6 + (fine - 0.5) * 0.4, 0.0, 1.0);
	ALBEDO = color * mix(0.75, 1.0, ao);
	ROUGHNESS = rough;
	SPECULAR = 0.3;
	AO = ao;
	AO_LIGHT_AFFECT = 0.35;
	NORMAL = den_bump(VERTEX, NORMAL, height);
}
