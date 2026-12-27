// Fonctions partagées des shaders du milieu sans soleil.
// Repère commun : positions monde en micromètres, axe Y vers le bas.

// Champ d'agitation : tore ancré au monde (il se répète), pas à l'écran.
const vec2 FIELD_SPAN = vec2(240.0, 135.0);
const float AGITATION_TAU = 1.1; // secondes ; même valeur que AGITATION_TAU dans abyss_proof.gd
const float GROUND_SPAN = 200.0;

// Émissions, en lumière linéaire : bactéries vers 490 nm, éclairs de flagellés vers 475 nm.
const vec3 LIGHT_BACTERIA = vec3(0.035, 0.62, 0.80);
const vec3 LIGHT_FLASH = vec3(0.045, 0.36, 1.00);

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

float lattice_dot(vec2 i, vec2 f, vec2 o, float period) {
	return dot(normalize(hash22(mod(i + o, period)) - 0.5), f - o);
}

// Bruit de gradient autour de 0,5, qui se répète tous les `period` carreaux.
float tiled_noise(vec2 p, float period) {
	vec2 i = floor(p);
	vec2 f = p - i;
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float low = mix(lattice_dot(i, f, vec2(0.0), period), lattice_dot(i, f, vec2(1.0, 0.0), period), u.x);
	float high = mix(lattice_dot(i, f, vec2(0.0, 1.0), period), lattice_dot(i, f, vec2(1.0), period), u.x);
	return clamp(0.5 + 0.75 * mix(low, high, u.y), 0.0, 1.0);
}

float noise(vec2 p) {
	return tiled_noise(p, 4096.0);
}

// L'eau remuée se défait en volutes à mesure qu'elle vieillit.
vec2 fray(vec2 world, float clock) {
	return vec2(
		noise(world * 0.13 + vec2(0.0, clock * 0.12)) - 0.5,
		noise(world * 0.13 + vec2(37.0, -clock * 0.10)) - 0.5
	);
}

float agitation_at(sampler2D field, vec2 world, float clock) {
	float fresh = textureLod(field, world / FIELD_SPAN, 0.0).r;
	vec2 curl = fray(world, clock) * 9.0 * (1.0 - fresh);
	return textureLod(field, (world + curl) / FIELD_SPAN, 0.0).r;
}

// Colonies lumineuses du fond : lueur continue, seulement là où elles sont assez nombreuses.
float colony(vec2 world) {
	float period = 10.0;
	float where = tiled_noise(world / GROUND_SPAN * period + 3.7, period);
	float torn = tiled_noise(world / GROUND_SPAN * 40.0, 40.0);
	return smoothstep(0.62, 0.95, where + 0.34 * (torn - 0.5));
}
