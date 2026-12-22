shader_type sky;
render_mode use_half_res_pass, use_quarter_res_pass;

#include "atmosphere.gdshaderinc"
// Aurore, étoiles filantes et pluie d'étoiles : celles du module météo.
#include "res://weather/shaders/sky_phenomena.gdshaderinc"

uniform vec3 sun_dir = vec3(0.0, 0.2, -1.0);
global uniform float wx_cloud;
uniform sampler2D dome : filter_linear, repeat_disable; // nuages calculés au chargement (glsl_clouds.gd)
global uniform float wx_fog;
uniform float night = 0.0;
uniform vec3 site_sky = vec3(1.0); // teinte de l'air du lieu
uniform float night_gain = 1.0; // compense l'énergie du fond, baissée la nuit
uniform vec3 moon_dir = vec3(-0.6, 0.5, 0.6);

// Le ciel de nuit, en valeurs finales : fond bleu profond, étoiles, voie lactée, lune, et des
// nuages que la lune éclaire.
vec3 night_sky(vec3 dir) {
	float up = max(dir.y, 0.0);
	float mu = dot(dir, moon_dir);
	vec3 color = mix(vec3(0.020, 0.034, 0.070), vec3(0.002, 0.005, 0.018), pow(up, 0.45));
	color += vec3(0.014, 0.022, 0.040) * pow(max(mu, 0.0), 6.0);

	// Nuages : la forme de ceux du jour, et des masses quand le temps se couvre.
	vec3 o = dir / (abs(dir.x) + up + abs(dir.z));
	vec4 heap = textureLod(dome, vec2(o.x + o.z, o.x - o.z) * 0.5 + 0.5, 0.0);
	vec2 p = dir.xz / (up + 0.16);
	float big = fbm(p * 1.1 + vec2(TIME * 0.004, 0.0));
	float fine = fbm(p * 3.6 + big * 1.7);
	float lid = smoothstep(0.55, 1.0, wx_cloud) * smoothstep(0.22, 0.62, big * 0.75 + fine * 0.35 + wx_cloud * 0.16);
	float thick = clamp(max((1.0 - heap.a) * smoothstep(0.05, 0.6, wx_cloud + 0.35), lid), 0.0, 1.0);
	float relief = mix(dot(heap.rgb, vec3(0.3, 0.5, 0.2)) * 0.6, fine, lid);
	float open = 1.0 - thick;

	float above = smoothstep(0.0, 0.10, dir.y) * (1.0 - wx_fog * 0.8);
	vec3 axis = normalize(vec3(0.50, 0.42, 0.76));
	float off = dot(dir, axis);
	float band = exp(-off * off * 16.0);
	float dust = fbm(dir.xz / (up + 0.5) * 6.0);
	float lane = smoothstep(0.42, 0.66, fbm(dir.xz / (up + 0.5) * 11.0 + 7.0)) * exp(-off * off * 90.0);
	vec3 milky = mix(vec3(0.016, 0.024, 0.052), vec3(0.052, 0.040, 0.042), dust * band) * band * (0.35 + 1.5 * dust * dust) * (1.0 - 0.7 * lane);
	float wink = 0.85 + 0.15 * sin(TIME * 2.3 + dot(floor(dir * 330.0), vec3(1.7, 3.1, 2.3)));
	vec3 stars = wx_stars(dir) * wink + wx_stars(dir.zxy * 1.63) * (0.12 + 0.5 * band);
	color += (stars * 1.1 + milky) * above * open * open;

	// La lune, grossie pour qu'on la lise : mers sombres, bord adouci, halo.
	float away = acos(clamp(mu, -1.0, 1.0));
	float disc = smoothstep(0.0215, 0.0200, away);
	if (disc > 0.0) {
		vec3 side = normalize(cross(moon_dir, vec3(0.0, 1.0, 0.0)));
		vec2 face = vec2(dot(dir, side), dot(dir, cross(side, moon_dir))) / 0.021;
		float seas = smoothstep(0.42, 0.72, fbm(face * 2.3 + 4.0));
		float limb = sqrt(max(1.0 - dot(face, face) * 0.75, 0.0));
		vec3 rock = vec3(0.62, 0.66, 0.72) * (1.0 - 0.38 * seas) * (0.5 + 0.5 * limb) * (0.85 + 0.3 * fbm(face * 9.0));
		color = mix(color, rock, disc * (1.0 - thick * 0.96));
	}
	color += vec3(0.10, 0.13, 0.20) * exp(-away * 22.0) * (1.0 - thick * 0.6);

	if (shower > 0.0) {
		color += wx_shower(dir) * open * above;
	}
	if (star_age >= 0.0) {
		color += vec3(0.85, 0.92, 1.0) * streak(dir, star_from, star_to, star_age) * 5.0 * open;
	}

	// Les nuages couvrent le fond : ventres sombres, liserés d'argent du côté de la lune.
	vec3 cloud = mix(vec3(0.001, 0.003, 0.009), vec3(0.024, 0.033, 0.056), clamp(relief * 2.2 - 0.45, 0.0, 1.0));
	float rim = thick * (1.0 - thick) * 4.0;
	cloud += vec3(0.11, 0.14, 0.21) * (rim * pow(max(mu, 0.0), 3.0) + 0.22 * pow(max(mu, 0.0), 14.0) * (1.0 - relief * 0.6));
	cloud += vec3(0.010, 0.014, 0.024) * rim;
	color = mix(color, cloud, thick * smoothstep(-0.01, 0.07, dir.y));
	return mix(color, vec3(0.004, 0.007, 0.012), smoothstep(0.0, -0.08, dir.y));
}

void sky() {
	if (AT_HALF_RES_PASS) {
		COLOR = sky_light(EYEDIR, sun_dir, 20);
	} else if (AT_QUARTER_RES_PASS) {
		COLOR = aurora > 0.0 ? aurora_light(EYEDIR) * aurora : vec3(0.0);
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
	
		COLOR *= site_sky;

		// La cuvette de reflets garde le ciel physique : la lumière ne change pas.
		if (night > 0.0 && !AT_CUBEMAP_PASS) {
			vec3 dark = night_sky(EYEDIR);
			if (aurora > 0.0) {
				dark += QUARTER_RES_COLOR.rgb * 4.0 * (1.0 - 0.85 * smoothstep(0.5, 1.0, wx_cloud));
			}
			COLOR = mix(COLOR, dark * night_gain, night);
		}
	}
}
