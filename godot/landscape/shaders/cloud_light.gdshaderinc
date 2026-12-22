// Ombres des nuages : la lumière du soleil (lui seul) est atténuée là où un nuage passe, dans la fonction
// `light()` de chaque matière. Le ciel et les rebonds restent intacts, comme dehors. Le shader qui inclut
// ce fichier écrit `sun_at` (position monde) dans `fragment()`.
#ifndef LANDSCAPE_CLOUD_LIGHT
#define LANDSCAPE_CLOUD_LIGHT

#include "weather.gdshaderinc"
#include "tone.gdshaderinc"

varying vec3 sun_at;
// `light()` ne voit pas la sortie SPECULAR de la matière : elle passe par ici.
varying float sun_specular;

// Part de soleil qui passe, au point `at`, pour une lumière venant de `toward` (monde).
float cloud_sun(vec3 at, vec3 toward, float time) {
	vec2 p = at.xz - toward.xz / max(toward.y, 0.15) * at.y - wx_wind.xz * time * 2.5;
	float n = tone_noise(p / 30.0) * 0.6 + tone_noise(p / 13.0 + 11.0) * 0.28 + tone_noise(p / 5.0 + 23.0) * 0.12;
	float cast_ = smoothstep(0.50, 0.60, n) * (1.0 - 0.6 * smoothstep(300.0, 1800.0, length(at.xz)));
	// Sous un ciel couvert, il n'y a plus d'ombre portée.
	return 1.0 - 0.72 * cast_ * (1.0 - smoothstep(0.1, 0.8, wx_cloud));
}
#endif
