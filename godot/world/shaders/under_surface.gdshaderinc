// L'envers d'une nappe d'eau, œil dessous (spec 032, B6) : variante `UNDER` de `open_lake.gdshader` et
// `open_sea.gdshader`, fabriquée et posée par `landscape/under_water.gd`. Au-dessus de l'œil, tout le ciel
// tient dans un cône de 97° ; autour, l'eau se renvoie à elle-même, plus sombre vers le bas.
// La couleur de l'eau devant l'œil, lumière comprise : la même que la brume, où tout finit par se fondre.
uniform vec3 under_veil = vec3(0.02, 0.05, 0.03);
uniform float under_sun = 0.0; // part du soleil qui perce, de 0 (nuit, couvert) à 1
// Clarté que le ciel de la fenêtre ne dépasse pas : de nuit, l'anneau et la lune y feraient des trous blancs.
uniform float under_ceiling = 100.0;

const float WATER_INDEX = 1.333;

// Du regard dans l'eau à celui qui en sort ; rend la part de lumière qui passe, 0 hors du cône.
// Près du bord, elle tombe toute seule (Fresnel) : pas de cercle net à dessiner.
float under_window(vec3 sight, vec3 up, out vec3 ray) {
	float facing = dot(sight, up);
	float leaving = 1.0 - WATER_INDEX * WATER_INDEX * (1.0 - facing * facing);
	float bent = sqrt(max(leaving, 0.0));
	ray = WATER_INDEX * sight + (bent - WATER_INDEX * facing) * up;
	ray.y = max(ray.y, 0.02);
	ray = normalize(ray);
	return facing > 0.0 ? 1.0 - (0.02 + 0.98 * pow(1.0 - bent, 5.0)) : 0.0;
}

vec3 under_light(vec3 sight, vec3 up, vec3 ray, vec3 sky, float window, vec3 toward) {
	vec3 back = reflect(sight, up);
	vec3 mirror = under_veil * mix(1.05, 0.38, smoothstep(0.0, 0.8, -back.y));
	float near_sun = max(dot(ray, toward), 0.0);
	sky += (pow(near_sun, 24.0) * 0.6 + pow(near_sun, 300.0) * 7.0) * under_sun * vec3(1.0, 0.93, 0.78);
	sky /= 1.0 + dot(sky, vec3(0.2126, 0.7152, 0.0722)) / under_ceiling;
	// L'eau traversée ajoute sa clarté : de nuit, la fenêtre reste ce qu'il y a de plus clair.
	return mix(mirror, sky * vec3(0.82, 0.97, 0.94) + under_veil * 1.4, window);
}
