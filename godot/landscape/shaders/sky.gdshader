shader_type sky;
render_mode use_half_res_pass, use_quarter_res_pass;

#include "atmosphere.gdshaderinc"
#include "sky_baked.gdshaderinc"

uniform vec3 sun_dir = vec3(0.0, 0.2, -1.0);
global uniform float wx_cloud;
global uniform float wx_fog;
uniform vec3 site_sky = vec3(1.0); // teinte de l'air du lieu
// Air du crépuscule, pour la seule lumière d'ambiance (`weather/open_sky.gd`) ; on ne le voit pas dans le ciel.
uniform vec3 dusk_air = vec3(0.0);

// À 1, le ciel qu'on voit garde sous l'horizon la couleur qu'il a juste au-dessus : la mer et les terres
// lointaines s'y effacent (`world/open_sea.gd`). La lumière d'ambiance ne change pas. À 0, le bas sombre d'avant.
uniform float sky_rim = 0.0;

// Ciel de nuit et couverture de nuages, communs avec les reflets de l'eau.
#include "night_sky.gdshaderinc"

void sky() {
	if (AT_HALF_RES_PASS) {
		COLOR = sky_light_baked(EYEDIR, sun_dir, 20);
	} else if (AT_QUARTER_RES_PASS) {
		COLOR = aurora > 0.0 ? aurora_light(EYEDIR) * aurora : vec3(0.0);
	} else {
		// La lumière du sol garde le ciel d'avant la ceinture de Vénus (`dusk_belt`).
		vec3 base = AT_CUBEMAP_PASS ? sky_low(EYEDIR, sun_dir, 12) : HALF_RES_COLOR.rgb;
		vec3 seen = EYEDIR;
		if (!AT_CUBEMAP_PASS && sky_rim > 0.5 && EYEDIR.y < 0.002) {
			seen = normalize(vec3(EYEDIR.x, 0.002, EYEDIR.z));
		}
		float up = max(seen.y, 0.0);
		if (!AT_CUBEMAP_PASS) {
			// Le disque ne couvre que quelques pixels : sa lumière n'est calculée que là.
			float disc = smoothstep(0.99996, 0.99999, dot(EYEDIR, sun_dir));
			disc *= mix(1.0, smoothstep(-0.0012, 0.0, EYEDIR.y), sky_rim); // l'horizon le coupe
			if (disc > 0.0) {
				base += sun_through(vec3(0.0, PLANET + 3.0, 0.0), sun_dir) * SUN_POWER * disc * 14.0;
			}
		}
		COLOR = sky_cover(seen, base);

		COLOR *= site_sky;
		if (AT_CUBEMAP_PASS) {
			// Pas vers l'horizon : la brume y prend sa couleur, et les collines luiraient.
			COLOR += dusk_air * smoothstep(0.2, 0.55, EYEDIR.y);
		}

		// La cuvette de reflets garde le ciel physique : la lumière ne change pas.
		if (night > 0.0 && !AT_CUBEMAP_PASS) {
			// Sous l'horizon, la nuit s'éteint : d'une hauteur, cela faisait une bande sombre au ras de la mer.
			vec3 dark = night_sky(vec3(seen.x, mix(seen.y, up, low_sky), seen.z), 0.0, 1.0);
			if (aurora > 0.0) {
				dark += QUARTER_RES_COLOR.rgb * aurora_veil();
			}
			COLOR = mix(COLOR, dark * night_gain, night);
		}
	}
}
