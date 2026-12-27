// Lecture des paramètres globaux `wx_*` (spec 006) par le paysage. Tous à zéro = temps sec.
#ifndef LANDSCAPE_WEATHER
#define LANDSCAPE_WEATHER

global uniform float wx_wetness;
global uniform float wx_rain;
global uniform float wx_snow;
global uniform float wx_snow_depth;
global uniform float wx_puddle;
global uniform float wx_river;
global uniform float wx_cloud;
global uniform float wx_gust;
global uniform vec3 wx_wind;

float wx_cell(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float wx_grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(wx_cell(i), wx_cell(i + vec2(1.0, 0.0)), f.x), mix(wx_cell(i + vec2(0.0, 1.0)), wx_cell(i + vec2(1.0)), f.x), f.y);
}

// Neige posée sur une surface : `up` est la composante verticale de la normale ; en plaques tant qu'elle est mince.
float snow_cover(vec3 world, float up) {
	if (wx_snow <= 0.001) {
		return 0.0;
	}
	float patchy = wx_grain(world.xz * 0.9) * 0.65 + wx_grain(world.xz * 7.0) * 0.35;
	return smoothstep(0.30, 0.78, up + (patchy - 0.5) * 0.5) * smoothstep(patchy - 0.10, patchy + 0.10, wx_snow * 1.3 - 0.12);
}

const vec3 SNOW_TINT = vec3(0.66, 0.70, 0.78);

vec2 wind_dir() {
	float l = length(wx_wind.xz);
	return l > 0.05 ? wx_wind.xz / l : vec2(0.86, -0.51);
}

float wind_force() {
	return clamp(length(wx_wind) / 3.0, 0.3, 2.6) + wx_gust * 0.8;
}

// Ronds de pluie du monde ouvert, `p` en mètres : 3 à 15 cm de large, un tiers à une demi-seconde, une centaine à la
// fois par mètre carré. Des rides de capillarité, vers 25 cm/s. Rend une pente.
vec2 rain_dimples(vec2 p, float time, float density) {
	const float CELL = 0.085;
	vec2 slope = vec2(0.0);
	vec2 q = p / CELL;
	vec2 cell = floor(q);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = cell + vec2(float(x), float(y));
			float seed = wx_cell(c);
			float phase = time * (1.9 + seed * 1.1) + seed * 9.0;
			float turn = mod(floor(phase), 512.0);
			float drop = wx_cell(c + turn * 1.3);
			if (drop > density) {
				continue;
			}
			vec2 d = q - (c + 0.15 + 0.7 * vec2(wx_cell(c + turn * 1.7), drop / max(density, 0.01)));
			float r = length(d);
			float life = fract(phase);
			float front = r - life * mix(0.25, 0.88, wx_cell(c + turn * 2.3));
			slope += d / max(r, 0.001) * sin(front * 34.0) * smoothstep(0.22, 0.0, abs(front)) * (1.0 - life);
		}
	}
	return slope;
}

// Ronds de pluie sur une nappe : une goutte par case, à un instant propre à la case. Rend une pente.
vec2 rain_rings(vec2 p, float time, float density) {
	vec2 slope = vec2(0.0);
	vec2 q = p * 3.1;
	vec2 cell = floor(q);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = cell + vec2(float(x), float(y));
			float seed = wx_cell(c);
			float phase = time * (1.4 + seed * 0.8) + seed * 9.0;
			float drop = wx_cell(c + floor(phase) * 1.3);
			vec2 d = q - (c + 0.15 + 0.7 * vec2(wx_cell(c + floor(phase) * 1.7), drop));
			float r = length(d);
			float life = fract(phase);
			float front = r - life * (0.5 + 0.8 * seed);
			float ring = sin(front * 30.0) * smoothstep(0.20, 0.0, abs(front)) * (1.0 - life) * (1.0 - life);
			slope += d / max(r, 0.001) * ring * step(drop, density);
		}
	}
	return slope;
}

#endif
