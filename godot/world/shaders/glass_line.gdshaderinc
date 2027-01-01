// La ligne d'eau sur la vitre bombée autour de l'œil (`world/open_dive.gd`), pour tout ce qui se coupe dessus : les
// nappes, la lentille et le ménisque. `landscape/dive_veil.gd` la recopie, un calcul ne peut pas inclure ce
// fichier : changer les deux ensemble.
// `glass` : hauteur de l'œil sur l'eau, rayon de la vitre, houle, clapot (m). `ray` : regard du pixel, repère de
// l'œil ; `up` : la hauteur du monde dans ce repère.

float glass_wave(float x, vec4 glass, float phase) {
	return glass.z * (0.5 * sin(5.0 * x + phase) + 0.3 * sin(11.0 * x - 1.7 * phase + 1.3) + 0.2 * sin(19.0 * x + 2.6 * phase + 4.1))
			+ glass.w * sin(3.0 * x + 3.0 * phase);
}

// Mètres au-dessus de l'eau, là où le regard perce la vitre : négatif, le pixel est mouillé.
float glass_dry(vec3 ray, vec3 up, vec4 glass, float phase) {
	float wave = glass_wave(ray.x, glass, phase);
	// L'œil sous l'eau : aucun creux ne descend sous l'horizon, on y verrait à sec le fond du lac.
	if (glass.x < 0.0) {
		wave = max(wave, glass.x);
	}
	return glass.x + glass.y * dot(ray, up) - wave;
}

// La nappe manque-t-elle à ce pixel ? L'œil dessus, elle ne se voit que du côté sec ; dessous, que du côté mouillé.
// `over` : hauteur de l'œil sur cette nappe-là ; une autre eau, plus haute ou plus basse, n'est pas coupée.
bool glass_hides(float over, vec3 ray, vec3 up, vec4 glass, float phase) {
	if (glass.y <= 0.0 || abs(over - glass.x) > 0.1) {
		return false;
	}
	float dry = glass_dry(ray, up, glass, phase);
	return glass.x >= 0.0 ? dry < 0.0 : dry > 0.0;
}
