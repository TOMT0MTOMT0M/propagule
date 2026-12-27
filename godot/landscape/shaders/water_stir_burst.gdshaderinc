// L'eau d'une chute, commune à la nappe et aux gouttes : d'où elle part, à quelle vitesse, et ce que cette eau
// renvoie. `water_stir_burst.gd` refait `reach`, `rise_at` et `lean_at` pour savoir où retombent les grosses
// gouttes : changer l'un, c'est changer l'autre.
const float G = 9.81;

uniform float clock = 0.15; // s depuis le départ de cette eau
uniform vec2 ring = vec2(0.35, 0.55); // demi-axes au départ (m), en travers et en long du corps
uniform float speed = 4.0; // vitesse du plus haut doigt vers le haut (m/s)
uniform float sides = 0.0; // 1 : un corps lancé à plat, qui ouvre l'eau à droite et à gauche
uniform float front = 0.0; // 1 : un corps qui avance, qui en pousse plus devant lui
uniform float draw = 0.0; // tirage : deux chutes ne se ressemblent pas
uniform float clear = 1.0; // clarté du ciel

// Part de `speed` que l'eau du bord reçoit à l'angle `a` : des pans larges, quelques doigts, des pointes.
float reach(float a) {
	float wide = 0.5 + 0.30 * sin(a * 2.0 + draw) + 0.20 * sin(a * 3.0 + draw * 1.7);
	float tip = pow(0.5 + 0.5 * sin(a * 7.0 + draw * 2.7 + 1.4 * sin(a * 2.0 + draw * 0.6)), 3.0);
	float fine = pow(0.5 + 0.5 * sin(a * 17.0 + draw * 4.1 + 1.9 * sin(a * 5.0 + draw)), 2.0);
	float x = cos(a);
	return (0.50 + 0.20 * wide + 0.20 * tip + 0.10 * fine) * mix(1.0, 0.45 + 0.55 * x * x, sides) * mix(1.0, 0.86 + 0.14 * sin(a), front);
}

// Vitesse vers le haut (m/s) ; `part` : 0 pour l'eau partie la première, 1 pour la dernière, lente et plus égale.
float rise_at(float a, float part) {
	return speed * mix(reach(a), 0.64, 0.75 * part) * (1.0 - 0.62 * part);
}

// Vitesse vers le dehors, en parts de celle vers le haut.
float lean_at(float a, float part) {
	return mix(0.42, 0.14, part) * (1.0 + 0.30 * sin(a * 3.0 + draw * 1.3));
}

vec2 outward(vec2 way) {
	return normalize(way * ring.yx);
}

// Un miroir d'eau qui regarderait vers le bas verrait le lac, que le moteur ne sait pas donner : on tourne la face
// vers le ciel qui s'y reflète, et `dim` dit de combien l'assombrir. `eye` : vers l'œil, repère de la vue.
vec3 to_sky(vec3 face, vec3 eye, vec3 up, out float dim) {
	vec3 ray = reflect(-eye, face);
	float low = dot(ray, up);
	dim = low < 0.0 ? 0.5 : 1.0;
	return low < 0.0 ? normalize(ray - 2.0 * low * up + eye * 1.001) : face;
}
