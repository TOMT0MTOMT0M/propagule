shader_type canvas_item;
// L'Étiage vu de dessus : la flaque qui se retire vers la berge, la vase qui craque, la berge
// et l'air au-delà. Tout est en pixels d'un cadre de 1920 x 1080.

uniform float edge_x = -80.0;   // bord gauche de l'eau : il avance vers la berge
uniform float squeeze = 0.0;    // 0 flaque large, 1 flaque étranglée
uniform float bank_x = 1560.0;
uniform float clock = 0.0;
uniform float dawn = 0.0;       // 0 sous l'eau, 1 l'air s'est ouvert
uniform float goal = 1.0;       // lueur de l'objectif
uniform vec3 rocks[3];          // centre et rayon

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float a = 0.5, s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * noise(p);
		p = p * 2.03 + 17.0;
		a *= 0.5;
	}
	return s;
}

// Distance au bord de la plaque de vase la plus proche : les craquelures.
float cracks(vec2 p) {
	vec2 i = floor(p);
	float first = 9.0, second = 9.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = i + vec2(float(x), float(y));
			float d = length(c + vec2(hash(c), hash(c + 5.2)) - p);
			if (d < first) {
				second = first;
				first = d;
			} else if (d < second) {
				second = d;
			}
		}
	}
	return second - first;
}

float caustic(vec2 p) {
	float a = noise(p + vec2(clock * 0.31, clock * 0.17));
	float b = noise(p * 1.37 - vec2(clock * 0.23, clock * 0.29));
	return pow(1.0 - abs(a - b), 9.0);
}

void fragment() {
	vec2 p = UV * vec2(1920.0, 1080.0);
	float warp = (fbm(p / 190.0) - 0.5) * 150.0 + (noise(p / 37.0) - 0.5) * 18.0;
	float wave = sin(p.y / 71.0 + clock * 2.1) * 6.0;
	float half_high = mix(640.0, 300.0, squeeze);
	// Positif dans l'eau.
	float water = min(p.x - (edge_x + warp + wave), bank_x + warp * 0.35 - p.x);
	// Une flaque, pas un bassin : ses rives s'arrondissent vers le large et festonnent.
	float along = clamp((p.x - edge_x) / max(bank_x - edge_x, 1.0), 0.0, 1.0);
	float round_end = sqrt(clamp(along * 2.4, 0.0, 1.0));
	float festoon = (fbm(vec2(p.x / 260.0, step(540.0, p.y) * 7.0)) - 0.5) * 220.0;
	water = min(water, half_high * (0.45 + 0.55 * round_end) + festoon + warp - abs(p.y - 540.0));

	// Vase : sombre et luisante près de l'eau, pâle et craquelée plus loin.
	float out_far = clamp(-water / 340.0, 0.0, 1.0);
	float grain = fbm(p / 24.0);
	vec3 mud = mix(vec3(0.12, 0.095, 0.070), vec3(0.42, 0.34, 0.24), out_far) * (0.75 + 0.55 * grain);
	vec2 at = p / 92.0 + vec2(fbm(p / 60.0), fbm(p / 60.0 + 9.0)) * 0.8;
	float gap = cracks(at);
	mud *= 1.0 - 0.62 * (1.0 - smoothstep(0.015, 0.10, gap)) * smoothstep(0.15, 0.6, out_far);
	mud += vec3(0.10, 0.11, 0.10) * pow(noise(p / 9.0), 8.0) * (1.0 - out_far);

	// Eau : fond vu au travers, plus trouble et sombre au large, réseaux de lumière au bord.
	float deep = clamp(water / 280.0, 0.0, 1.0);
	vec3 bed = vec3(0.20, 0.22, 0.15) * (0.7 + 0.6 * fbm(p / 46.0));
	vec3 col_w = mix(bed, vec3(0.020, 0.105, 0.115), 0.30 + 0.62 * deep);
	col_w += vec3(0.45, 0.68, 0.50) * caustic((p + vec2(fbm(p / 80.0), fbm(p / 80.0 + 4.0)) * 60.0) / 46.0) * (0.22 - 0.16 * deep);
	float motes = step(0.985, noise(p / 4.5 + vec2(clock * 0.6, 0.0)));
	col_w += vec3(0.35, 0.45, 0.35) * motes * 0.35;

	float wet = smoothstep(-3.0, 9.0, water);
	vec3 col = mix(mud, col_w, wet);
	// Liseré d'écume, là où l'eau se retire.
	col += vec3(0.75, 0.82, 0.72) * exp(-abs(water) / 7.0) * (0.22 + 0.25 * noise(p / 13.0 - clock));

	// La berge : galets, mousse, puis l'air et sa lumière.
	float bank = p.x - (bank_x + warp * 0.35);
	if (bank > 0.0) {
		float stones = cracks(p / 46.0);
		vec3 rock = vec3(0.24, 0.22, 0.18) * (0.55 + 0.9 * fbm(p / 17.0));
		rock *= 0.55 + 0.45 * smoothstep(0.02, 0.28, stones);
		vec3 moss = vec3(0.10, 0.19, 0.06) * (0.6 + 1.0 * fbm(p / 8.0));
		rock = mix(rock, moss, smoothstep(0.48, 0.66, fbm(p / 130.0 + 3.0)));
		col = mix(col, rock, smoothstep(0.0, 26.0, bank));
		float air = smoothstep(60.0, 420.0, bank);
		col = mix(col, vec3(1.05, 0.90, 0.66), air * (0.60 + 0.25 * fbm(p / 210.0 - clock * 0.05)));
	}
	// Cailloux : ombre portée, grain, lumière venue de la berge, mousse au pied.
	for (int i = 0; i < 3; i++) {
		vec2 from = p - rocks[i].xy;
		float lumpy = rocks[i].z * (1.0 + 0.44 * (fbm(from / 45.0 + float(i) * 11.0) - 0.5));
		float shade = length(from - vec2(-18.0, 22.0)) - lumpy * 1.08;
		col *= 1.0 - 0.45 * (1.0 - smoothstep(-24.0, 26.0, shade));
		float d = length(from) - lumpy;
		if (d < 2.0) {
			vec2 n = from / lumpy;
			float dome = sqrt(max(1.0 - dot(n, n), 0.0));
			vec2 bumps = (vec2(fbm(p / 21.0), fbm(p / 21.0 + 7.0)) - 0.5) * 1.3;
			vec3 normal = normalize(vec3(n + bumps, dome + 0.15));
			float lit = max(dot(normal, normalize(vec3(0.7, -0.5, 0.55))), 0.0);
			vec3 stone = vec3(0.23, 0.21, 0.18) * (0.55 + 0.85 * fbm(p / 11.0));
			stone += vec3(0.08) * step(0.78, noise(p / 3.5));
			float mossy = smoothstep(0.52, 0.68, fbm(p / 34.0 + 2.0)) * (1.0 - dome * 0.7);
			stone = mix(stone, vec3(0.09, 0.16, 0.06), mossy);
			stone *= 0.35 + 1.25 * lit;
			col = mix(col, stone, 1.0 - smoothstep(-2.0, 2.0, d));
		}
		col += vec3(0.6, 0.72, 0.6) * exp(-abs(d - 6.0) / 5.0) * wet * 0.28;
	}
	// L'objectif luit en jaune au ras de la berge.
	float lip = exp(-abs(bank + 4.0) / 36.0);
	col += vec3(1.0, 0.80, 0.28) * lip * goal * (0.30 + 0.12 * sin(clock * 3.2 + p.y / 120.0));
	// Rais de soleil qui tombent de la berge.
	float slant = (p.y + p.x * 0.42) / 150.0;
	float ray = noise(vec2(slant, clock * 0.11)) * noise(vec2(slant * 2.3, 4.0 - clock * 0.07));
	col += vec3(0.95, 0.78, 0.45) * ray * 0.34 * smoothstep(700.0, 1900.0, p.x);

	// Vignette ; l'aube de la première inspiration la chasse.
	float far = length((UV - 0.5) * vec2(1.35, 1.0));
	col *= 1.0 - 0.55 * smoothstep(0.35, 0.95, far) * (1.0 - dawn);
	col = mix(col, col * vec3(1.18, 1.06, 0.88) + vec3(0.16, 0.13, 0.08), dawn);
	COLOR = vec4(col, 1.0);
}
