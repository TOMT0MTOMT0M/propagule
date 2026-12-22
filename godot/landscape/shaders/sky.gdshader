shader_type sky;
render_mode use_half_res_pass;

#include "atmosphere.gdshaderinc"

uniform vec3 sun_dir = vec3(0.0, 0.2, -1.0);
global uniform float wx_cloud;
uniform sampler2D dome : filter_linear, repeat_disable; // nuages calculés au chargement (glsl_clouds.gd)

void sky() {
	if (AT_HALF_RES_PASS) {
		COLOR = sky_light(EYEDIR, sun_dir, 20);
	} else {
		vec3 base = AT_CUBEMAP_PASS ? sky_light(EYEDIR, sun_dir, 12) : HALF_RES_COLOR.rgb;
		float up = max(EYEDIR.y, 0.0);
		vec3 glow = sun_through(vec3(0.0, PLANET + 3.0, 0.0), sun_dir) * SUN_POWER;
		if (!AT_CUBEMAP_PASS) {
			float disc = smoothstep(0.99996, 0.99999, dot(EYEDIR, sun_dir));
			base += glow * disc * 14.0;
		}
		if (up > 0.0) {
			vec3 o = EYEDIR / (abs(EYEDIR.x) + EYEDIR.y + abs(EYEDIR.z));
			vec4 cloud = textureLod(dome, vec2(o.x + o.z, o.x - o.z) * 0.5 + 0.5, 0.0);
			base = base * cloud.a + cloud.rgb;
		}
		// Ciel couvert : voûte grise, plus claire au zénith, soleil noyé.
		vec3 lid = mix(vec3(0.42, 0.45, 0.50), vec3(0.62, 0.66, 0.74), up) * (0.85 + 0.3 * textureLod(dome, EYEDIR.xz * 0.45 / (up + 0.35) + 0.5, 0.0).a);
		base = mix(base, lid, wx_cloud * 0.95);
		// Sous l'horizon : sol sombre, pour que l'ambiance vienne surtout d'en haut.
		COLOR = mix(base, vec3(0.05, 0.05, 0.035), smoothstep(0.0, -0.12, EYEDIR.y));
	}
}
