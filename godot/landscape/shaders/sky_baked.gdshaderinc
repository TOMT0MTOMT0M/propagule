// Le ciel physique lu dans les cartes cuites par sky_bake.gd : air (`sky_ray`) et brume
// (`sky_haze`) selon l'angle au soleil (x) et la hauteur du regard (y, serrée vers l'horizon).
// Elles ne dépendent que de la hauteur du soleil et ne sont refaites que quand il bouge. Sans
// elles (`sky_baked` faux), la boucle d'origine. À inclure après atmosphere.gdshaderinc, qui
// reste du GLSL pur : la cuisson des nuages le réutilise tel quel.
uniform bool sky_baked = false;
uniform sampler2D sky_ray : filter_linear, repeat_disable;
uniform sampler2D sky_haze : filter_linear, repeat_disable;

vec3 sky_light_baked(vec3 dir, vec3 sun, int steps) {
	if (!sky_baked) {
		return sky_light(dir, sun, steps);
	}
	dir = normalize(vec3(dir.x, max(dir.y, 0.004), dir.z));
	float mu = dot(dir, sun);
	vec2 size = vec2(textureSize(sky_ray, 0));
	vec2 at = vec2(mu * 0.5 + 0.5, sqrt(clamp((dir.y - 0.004) / 0.996, 0.0, 1.0)));
	at = (at * (size - 1.0) + 0.5) / size;
	return sky_shade(textureLod(sky_ray, at, 0.0).rgb, textureLod(sky_haze, at, 0.0).rgb, mu);
}
