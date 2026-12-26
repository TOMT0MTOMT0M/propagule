// Éclairage des feuilles : bord doux, lumière qui traverse le limbe, éclat cireux.
// BACKLIGHT porte la teinte transmise (le limbe filtre le bleu), ROUGHNESS règle l'éclat.
void light() {
	float facing = dot(NORMAL, LIGHT);
	float front = clamp((facing + 0.30) / 1.30, 0.0, 1.0);
	float behind = clamp(0.45 - facing * 0.55, 0.0, 1.0);
	float forward = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 5.0);
	vec3 power = LIGHT_COLOR * ATTENUATION / PI;
	if (LIGHT_IS_DIRECTIONAL
#ifdef OPEN_WORLD
			&& ATTENUATION > 0.0 // voir surface_light.gdshaderinc
#endif
	) {
		power *= cloud_sun(sun_at, mat3(INV_VIEW_MATRIX) * LIGHT, TIME);
	}
	DIFFUSE_LIGHT += power * (front * 0.88 + BACKLIGHT * (behind * 0.55 + forward * 1.5));
	vec3 h = normalize(LIGHT + VIEW);
	float shine = exp2(9.0 - ROUGHNESS * 8.0);
	float rim = 0.04 + 0.96 * pow(1.0 - clamp(dot(VIEW, h), 0.0, 1.0), 5.0);
	SPECULAR_LIGHT += power * pow(clamp(dot(NORMAL, h), 0.0, 1.0), shine) * (shine + 2.0) * 0.125 * rim * SPECULAR_AMOUNT * smoothstep(-0.1, 0.3, facing);
}
