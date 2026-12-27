// Phénomènes du ciel, sans fond de ciel : étoiles, aurore, étoiles filantes, halo, arc-en-ciel, éclair.
// Inclus par le ciel d'essai ; un autre ciel (le paysage) peut les inclure à son tour.
uniform float aurora = 0.0;
uniform float rainbow = 0.0;
uniform float halo = 0.0;
uniform float shower = 0.0;
uniform vec3 radiant = vec3(0.3, 0.7, -0.65);
uniform vec3 star_from = vec3(0.0);
uniform vec3 star_to = vec3(0.0);
uniform float star_age = -1.0;
uniform vec3 flash_dir = vec3(0.0, 0.2, -1.0); // sommet de la décharge

// « Hash without Sine » de David Hoskins (MIT, © 2014) : https://www.shadertoy.com/view/4djSRW
float h21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = p * 2.07 + vec2(11.3, 5.7);
		a *= 0.5;
	}
	return v;
}

// Traînée d'un météore entre deux directions.
float streak(vec3 dir, vec3 from, vec3 to, float age) {
	float head = clamp(age * 1.3, 0.0, 1.0);
	float tail = max(head - 0.45, 0.0);
	vec3 a = normalize(mix(from, to, tail));
	vec3 b = normalize(mix(from, to, head));
	vec3 ab = b - a;
	float t = clamp(dot(dir - a, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
	float d = length(dir - a - ab * t);
	return exp(-d * d / (0.000004 + 0.000009 * t * t)) * t * t * (1.0 - smoothstep(0.7, 1.0, age));
}

vec3 aurora_light(vec3 dir) {
	if (dir.y < 0.03) {
		return vec3(0.0);
	}
	vec3 sum = vec3(0.0);
	// Rideaux verticaux : on traverse des plans d'altitude au-dessus d'une ligne sinueuse.
	for (int i = 0; i < 34; i++) {
		float alt = 1.0 + (float(i) + h21(dir.xz * 913.0) * 0.45) * 0.029;
		vec2 p = dir.xz / (dir.y + 0.06) * alt;
		for (int c = 0; c < 2; c++) {
			float fold = sin(p.x * 0.9 + float(c) * 2.4 + TIME * 0.05) * 0.45 + (noise(vec2(p.x * 1.6 - TIME * 0.07, float(c) * 5.0)) - 0.5) * 1.1;
			float d = abs(p.y - (-2.6 - float(c) * 1.9 + fold));
			float rays = 0.25 + 0.75 * pow(noise(vec2((p.x + fold * 0.6) * 11.0, TIME * 0.35 + float(c) * 9.0)), 2.0);
			float swell = smoothstep(0.25, 0.7, noise(vec2(p.x * 0.45 + TIME * 0.03, float(c) * 3.0)));
			float up = float(i) / 34.0;
			vec3 tint = mix(vec3(0.08, 1.0, 0.45), vec3(0.34, 0.16, 0.62), smoothstep(0.2, 0.85, up));
			float profile = smoothstep(0.0, 0.08, up) * exp(-up * 2.6);
			sum += tint * exp(-d * 9.0) * rays * swell * profile;
		}
	}
	return sum * 0.105 * smoothstep(0.03, 0.2, dir.y);
}

// Étoiles d'un pixel : la plupart faibles, quelques vives (loi de puissance).
vec3 wx_stars(vec3 dir) {
	vec3 p = dir * 330.0;
	vec3 cell = floor(p);
	float r = h21(cell.xy + cell.z * 17.3);
	if (r < 0.984) {
		return vec3(0.0);
	}
	float d = length(fract(p) - 0.5);
	float mag = 0.07 + 2.2 * pow(h21(cell.zy + 4.1), 9.0);
	vec3 tint = mix(vec3(1.0, 0.86, 0.72), vec3(0.76, 0.84, 1.0), h21(cell.xz + 9.0));
	return tint * mag * smoothstep(0.36, 0.0, d);
}

vec3 wx_shower(vec3 dir) {
	vec3 sum = vec3(0.0);
	for (int i = 0; i < 14; i++) {
		float fi = float(i);
		float period = 1.3 + h21(vec2(fi, 1.0)) * 2.4;
		float t = TIME / period + h21(vec2(fi, 2.0));
		float turn = floor(t);
		vec3 off = vec3(h21(vec2(fi, turn)), h21(vec2(turn, fi + 3.0)), h21(vec2(fi + 7.0, turn))) * 2.0 - 1.0;
		vec3 from = normalize(radiant + off * 0.55);
		vec3 to = normalize(from + (from - radiant) * (0.35 + 0.4 * h21(vec2(turn, fi))) + vec3(0.0, -0.08, 0.0));
		sum += vec3(0.75, 0.85, 1.0) * streak(dir, from, to, fract(t) * period / 0.8) * 1.6;
	}
	return sum * shower;
}

// Halo à 22 degrés : intérieur assombri, anneau inégal selon le voile de cirrus, faux soleils, éblouissement.
vec3 wx_halo(vec3 color, vec3 dir, vec3 sun, float day) {
	float ang = degrees(acos(clamp(dot(dir, sun), -1.0, 1.0)));
	float veil = 0.45 + 1.1 * fbm(dir.xz / (abs(dir.y) + 0.35) * vec2(3.0, 9.0));
	float strength = halo * day;
	color *= 1.0 - 0.11 * strength * smoothstep(11.0, 19.0, ang) * smoothstep(21.8, 21.0, ang);
	float ring = smoothstep(21.0, 21.9, ang) * exp(-max(ang - 21.9, 0.0) * 0.75);
	vec3 tint = mix(vec3(0.95, 0.56, 0.38), vec3(0.86, 0.91, 1.0), smoothstep(21.5, 23.0, ang));
	float dogs = exp(-pow(ang - 22.4, 2.0) * 0.8) * exp(-pow((dir.y - sun.y) * 40.0, 2.0));
	float glare = exp(-ang * 0.55) * 0.9 + exp(-ang * 0.13) * 0.16;
	return color + (tint * (ring * 0.24 * veil + dogs * 0.8) + vec3(1.0, 0.93, 0.82) * glare) * strength;
}

vec3 wx_spectrum(float x) {
	return clamp(vec3(1.0 - abs(x - 0.85) * 2.2, 1.0 - abs(x - 0.52) * 2.4, 1.0 - abs(x - 0.18) * 2.4), 0.0, 1.0);
}

// Arc-en-ciel : sur un rideau de pluie sombre, plus clair dedans, bande d'Alexandre entre les deux arcs.
vec3 wx_rainbow_sky(vec3 color, vec3 dir, vec3 sun) {
	float ang = degrees(acos(clamp(-dot(dir, sun), -1.0, 1.0)));
	float where = smoothstep(-0.02, 0.06, dir.y);
	float wall = smoothstep(82.0, 58.0, ang) * (0.8 + 0.4 * fbm(dir.xz / (abs(dir.y) + 0.3) * 2.0));
	color *= 1.0 - 0.3 * rainbow * wall * where;
	color *= 1.0 - 0.1 * rainbow * smoothstep(42.2, 43.5, ang) * smoothstep(51.0, 49.5, ang) * where;
	float x = (ang - 40.3) / 2.2;
	float primary = smoothstep(-0.15, 0.15, x) * smoothstep(1.15, 0.85, x);
	float y = (53.5 - ang) / 3.2;
	vec3 second = wx_spectrum(y) * step(0.0, y) * step(y, 1.0);
	float inside = smoothstep(41.0, 39.5, ang) * exp(-max(40.0 - ang, 0.0) * 0.12);
	return color + (wx_spectrum(x) * primary * 0.3 + second * 0.07 + vec3(0.055) * inside) * rainbow * where;
}

// Éclair : le nuage s'allume autour du sommet de la décharge, sur une vingtaine de degrés.
float wx_flash_glow(vec3 dir) {
	float near = max(dot(dir, flash_dir), 0.0);
	return 0.025 + 1.7 * pow(near, 40.0) + 0.35 * pow(near, 7.0);
}
