// Éclairage des feuilles : bord doux, lumière qui traverse le limbe, éclat cireux.
// BACKLIGHT porte la teinte transmise (le limbe filtre le bleu), ROUGHNESS règle l'éclat.
void light() {
	float facing = dot(NORMAL, LIGHT);
	float front = clamp((facing + 0.30) / 1.30, 0.0, 1.0);
	float behind = clamp(0.45 - facing * 0.55, 0.0, 1.0);
	float forward = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 5.0);
	float let_in = ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL && moon_gaps > 0.0) {
		// Moins qu'au sol et sur les troncs : une fronde claire y luirait.
		let_in = max(let_in, moon_gaps * 0.44 * moon_gap(sun_at));
	}
	vec3 power = LIGHT_COLOR * let_in / PI;
	if (LIGHT_IS_DIRECTIONAL
#ifdef OPEN_WORLD
			&& let_in > 0.0 // voir surface_light.gdshaderinc
#endif
	) {
		power *= cloud_sun(sun_at, mat3(INV_VIEW_MATRIX) * LIGHT, TIME);
	}
	DIFFUSE_LIGHT += power * (front * 0.88 + BACKLIGHT * (behind * 0.55 + forward * 1.5));
	vec3 h = normalize(LIGHT + VIEW);
	float shine = exp2(9.0 - ROUGHNESS * 8.0);
	float rim = 0.04 + 0.96 * pow(1.0 - clamp(dot(VIEW, h), 0.0, 1.0), 5.0);
#ifdef OPEN_WORLD
	if (LIGHT_IS_DIRECTIONAL) {
		float gleam_raw = pow(clamp(dot(NORMAL, h), 0.0, 1.0), shine) * (shine + 2.0) * 0.125 * rim / PI;
		rim *= glint_kept(gleam_raw, clamp(dot(VIEW, h), 0.0, 1.0), (mat3(INV_VIEW_MATRIX) * LIGHT).y, distance(sun_at, INV_VIEW_MATRIX[3].xyz));
	}
#endif
	SPECULAR_LIGHT += power * pow(clamp(dot(NORMAL, h), 0.0, 1.0), shine) * (shine + 2.0) * 0.125 * rim * SPECULAR_AMOUNT * smoothstep(-0.1, 0.3, facing);
}
