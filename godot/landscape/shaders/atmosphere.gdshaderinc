// Ciel physique : diffusion simple de Rayleigh et de Mie, absorption par l'ozone.
// Longueurs en kilomètres. Partagé par le ciel et par les reflets de l'eau.
const float PLANET = 6371.0;
const float AIR_TOP = 6451.0;
const vec3 RAYLEIGH = vec3(5.8e-3, 13.5e-3, 33.1e-3);
const vec3 OZONE = vec3(0.65e-3, 1.88e-3, 0.085e-3);
const float MIE = 3.2e-3;
const float SUN_POWER = 20.0;

float exit_distance(vec3 o, vec3 d, float radius) {
	float b = dot(o, d);
	return -b + sqrt(max(b * b - dot(o, o) + radius * radius, 0.0));
}

vec3 air_density(vec3 o) {
	float h = max(length(o) - PLANET, 0.0);
	return vec3(exp(-h / 8.0), exp(-h / 1.1), max(0.0, 1.0 - abs(h - 25.0) / 15.0));
}

vec3 extinction(vec3 depth) {
	return exp(-(RAYLEIGH * depth.x + vec3(MIE * 1.1) * depth.y + OZONE * depth.z));
}

vec3 sun_through(vec3 o, vec3 sun) {
	float len = exit_distance(o, sun, AIR_TOP);
	vec3 depth = vec3(0.0);
	for (int i = 0; i < 6; i++) {
		float t0 = float(i) / 6.0;
		float t1 = float(i + 1) / 6.0;
		float a = t0 * t0 * len;
		float b = t1 * t1 * len;
		depth += air_density(o + sun * (a + b) * 0.5) * (b - a);
	}
	return extinction(depth);
}

// La couleur du ciel à partir de ses deux intégrales (air, brume) et de l'angle au soleil.
vec3 sky_shade(vec3 ray, vec3 haze, float mu) {
	float g = 0.78;
	float phase_r = 0.0597 * (1.0 + mu * mu);
	float phase_m = 0.1194 * (1.0 - g * g) * (1.0 + mu * mu) / ((2.0 + g * g) * pow(1.0 + g * g - 2.0 * g * mu, 1.5));
	// Le terme constant remplace grossièrement les diffusions multiples.
	return SUN_POWER * (ray * RAYLEIGH * (phase_r + 0.035) + haze * MIE * (phase_m + 0.03));
}

vec3 sky_light(vec3 dir, vec3 sun, int steps) {
	dir = normalize(vec3(dir.x, max(dir.y, 0.004), dir.z));
	vec3 o = vec3(0.0, PLANET + 0.25, 0.0);
	float len = exit_distance(o, dir, AIR_TOP);
	vec3 depth = vec3(0.0);
	vec3 ray = vec3(0.0);
	vec3 haze = vec3(0.0);
	for (int i = 0; i < steps; i++) {
		float t0 = float(i) / float(steps);
		float t1 = float(i + 1) / float(steps);
		float a = t0 * t0 * len;
		float b = t1 * t1 * len;
		vec3 pos = o + dir * (a + b) * 0.5;
		vec3 dens = air_density(pos) * (b - a);
		depth += dens * 0.5;
		vec3 light = extinction(depth) * sun_through(pos, sun);
		ray += light * dens.x;
		haze += light * dens.y;
		depth += dens * 0.5;
	}
	return sky_shade(ray, haze, dot(dir, sun));
}
