shader_type spatial;
// La terre des mottes : grumeaux, craquelures sèches et bord qui se fond dans le sol.
// COLOR : teinte (sRGB) ; UV.x : 0 au cœur, 1 au bord.

varying vec3 spot;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// Distance au joint entre deux plaques de terre.
float crack(vec2 p) {
	vec2 i = floor(p);
	float first = 8.0;
	float second = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = i + vec2(float(x), float(y));
			float d = distance(p, c + vec2(hash(vec3(c, 1.0)), hash(vec3(c, 2.0))));
			if (d < first) {
				second = first;
				first = d;
			} else {
				second = min(second, d);
			}
		}
	}
	return second - first;
}

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float coarse = noise(spot * 17.0);
	float fine = noise(spot * 55.0);
	float crumb = noise(spot * 36.0 + vec3(11.0));
	// Craquelures fines, seulement par plaques sèches.
	float dry = smoothstep(0.45, 0.7, noise(spot * 6.0 + vec3(5.0)));
	float split = (1.0 - smoothstep(0.0, 0.07, crack(spot.xz * 14.0 + vec2(coarse, fine) * 0.9))) * dry;
	if (UV.x > 0.62 && smoothstep(0.62, 1.0, UV.x) > noise(spot * 26.0) * 0.8 + fine * 0.2) {
		discard;
	}
	// Terre humide : plus sombre et moins orangée que la teinte des sommets.
	vec3 raw = pow(COLOR.rgb, vec3(2.2));
	raw = mix(raw, vec3(dot(raw, vec3(0.3, 0.6, 0.1))), 0.35) * 0.62;
	vec3 tone = raw * (0.35 + 0.6 * coarse + 0.45 * fine + 0.35 * smoothstep(0.55, 0.8, crumb));
	ALBEDO = tone * (1.0 - 0.35 * split);
	ROUGHNESS = 0.96;
	SPECULAR = 0.15;
	// Relief tiré de la même hauteur, par les dérivées écran.
	float height = (coarse * 0.02 + crumb * 0.014 + fine * 0.007 - split * 0.004);
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	vec3 grad = sign(det) * (dFdx(height) * r1 + dFdy(height) * r2);
	NORMAL = normalize(abs(det) * NORMAL - grad);
}
