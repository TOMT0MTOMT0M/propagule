// Éclairage ordinaire du moteur (diffus de Burley, spéculaire GGX), réécrit pour y placer les ombres de nuages.
#include "cloud_light.gdshaderinc"

void light() {
	float let_in = ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL && moon_gaps > 0.0) {
		let_in = max(let_in, moon_gaps * moon_gap(sun_at));
	}
	vec3 sun = LIGHT_COLOR * let_in;
	if (LIGHT_IS_DIRECTIONAL
#ifdef OPEN_WORLD
			&& let_in > 0.0 // à l'ombre le produit est nul : les trois bruits du nuage ne servent à rien
#endif
	) {
		sun *= cloud_sun(sun_at, mat3(INV_VIEW_MATRIX) * LIGHT, TIME);
	}
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float nv = max(dot(NORMAL, VIEW), 1e-4);
	vec3 h = normalize(VIEW + LIGHT);
	float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
	float lh = clamp(dot(LIGHT, h), 0.0, 1.0);
	float fd90 = 2.0 * lh * lh * ROUGHNESS - 0.5;
	float burley = (1.0 + fd90 * pow(1.0 - nv, 5.0)) * (1.0 + fd90 * pow(1.0 - nl, 5.0)) * nl / PI;
	DIFFUSE_LIGHT += sun * (burley + (vec3(1.0 / PI) - vec3(burley)) * BACKLIGHT);
	if (nl > 0.0) {
		float alpha = max(ROUGHNESS * ROUGHNESS, 0.002);
		float a = nh * alpha;
		float k = alpha / (1.0 - nh * nh + a * a);
		float d = k * k / PI;
		float v = 0.5 / mix(2.0 * nl * nv, nl + nv, alpha);
		vec3 f0 = mix(vec3(0.16 * sun_specular * sun_specular), ALBEDO, METALLIC);
		float f = pow(1.0 - lh, 5.0);
		vec3 fresnel = f0 + (clamp(dot(f0, vec3(16.5)), 0.0, 1.0) - f0) * f;
#ifdef OPEN_WORLD
		if (LIGHT_IS_DIRECTIONAL) {
			fresnel *= glint_kept(nl * d * v * fresnel.g, lh, (mat3(INV_VIEW_MATRIX) * LIGHT).y, distance(sun_at, INV_VIEW_MATRIX[3].xyz));
		}
#endif
		SPECULAR_LIGHT += sun * nl * d * v * fresnel * SPECULAR_AMOUNT;
	}
}
