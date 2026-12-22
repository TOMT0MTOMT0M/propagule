shader_type sky;
render_mode use_half_res_pass;
// Ciel : jour et nuit et nuages ; les phénomènes sont dans sky_phenomena.gdshaderinc.
global uniform float wx_cloud;
global uniform float wx_fog;
global uniform float wx_rain;
global uniform float wx_snowfall;
global uniform float wx_flash;
global uniform vec3 wx_wind;

uniform vec3 sun_dir = vec3(0.0, 0.4, -1.0);
uniform float darkness = 0.0; // orage

#include "sky_phenomena.gdshaderinc"

void sky() {
	vec3 dir = EYEDIR;
	float up = max(dir.y, 0.0);
	float sun_up = sun_dir.y;
	float day = smoothstep(-0.14, 0.22, sun_up);
	float low = smoothstep(0.35, 0.0, abs(sun_up));
	float mu = dot(dir, sun_dir);
	float storm = darkness;

	vec3 zenith = mix(vec3(0.0022, 0.0035, 0.0085), vec3(0.11, 0.25, 0.56), day);
	vec3 horizon = mix(vec3(0.006, 0.009, 0.017), vec3(0.50, 0.62, 0.76), day);
	vec3 base = mix(horizon, zenith, pow(up, 0.45));
	// Lueur chaude du couchant, sobre : pêche et rose plutôt que jaune vif.
	base += vec3(0.75, 0.30, 0.13) * low * pow(max(mu, 0.0), 3.0) * exp(-up * 6.0) * (1.0 - storm);
	base += vec3(0.9, 0.75, 0.6) * pow(max(mu, 0.0), 40.0) * 0.25 * day;

	vec4 layer = vec4(0.0); // couleur et opacité des nuages
	if (dir.y > -0.02) {
		vec2 p = dir.xz / (up + 0.11);
		vec2 drift = wx_wind.xz * TIME * 0.0028;
		float big = fbm(p * 0.85 - drift);
		float detail = fbm(p * 3.1 - drift * 2.2 + big);
		float d = big * 0.78 + detail * 0.32;
		float cover = wx_cloud;
		float threshold = mix(0.86, 0.18, cover);
		float alpha = smoothstep(threshold - 0.06, threshold + 0.22, d);
		alpha = max(alpha, smoothstep(0.75, 1.0, cover) * 0.93);
		float thick = smoothstep(threshold, threshold + 0.45, d);
		float toward = fbm((p + sun_dir.xz * 0.12) * 0.85 - drift) * 0.78 + detail * 0.32;
		float lit = clamp(0.55 + (d - toward) * 5.0, 0.0, 1.0);
		vec3 top = mix(vec3(0.010, 0.013, 0.022), vec3(0.92, 0.91, 0.90), day);
		vec3 belly = mix(vec3(0.004, 0.006, 0.012), vec3(0.30, 0.34, 0.41), day);
		top = mix(top, top * vec3(1.0, 0.62, 0.48), low * (1.0 - smoothstep(0.6, 0.95, cover)));
		vec3 col = mix(belly, top, lit * (1.0 - thick * 0.6));
		col += top * pow(max(mu, 0.0), 8.0) * (1.0 - thick) * 0.7;
		// Couvert : le ciel s'uniformise, avec des masses plus sombres.
		vec3 grey = mix(vec3(0.006, 0.008, 0.012), vec3(0.36, 0.39, 0.44), day) * (0.55 + 0.9 * big) * (1.0 - 0.35 * detail);
		// Sous la neige, de larges masses plus claires et plus sombres, et un jour diffus du côté du soleil.
		grey *= mix(1.0, (0.55 + 0.9 * smoothstep(0.3, 0.7, big)) * (1.0 + 0.45 * pow(max(mu, 0.0), 4.0)), min(wx_snowfall * 2.0, 1.0));
		col = mix(col, grey, smoothstep(0.6, 1.0, cover));
		col *= mix(1.0, 0.16 + 0.35 * smoothstep(0.35, 0.7, detail), storm);
		// Tempête : masses lourdes et lambeaux qui filent sous elles, liseré clair à l'horizon.
		float rags = smoothstep(0.48, 0.75, fbm(p * vec2(1.6, 2.4) - drift * 4.0 + big * 2.0));
		col *= mix(1.0, (0.5 + 0.85 * smoothstep(0.35, 0.65, big)) * (1.0 - 0.45 * rags), storm);
		col += mix(vec3(0.004), vec3(0.16, 0.18, 0.2), day) * storm * smoothstep(0.2, 0.03, up) * smoothstep(0.25, 0.7, detail);
		layer = vec4(col, alpha * smoothstep(-0.02, 0.09, dir.y));
	}

	vec3 color = base * mix(1.0, 0.35, storm);
	float clear_sky = 1.0 - layer.a;

	if (sun_up < 0.05 && dir.y > 0.0 && !AT_CUBEMAP_PASS) {
		float night = smoothstep(0.02, -0.16, sun_up);
		float band = exp(-pow(dot(dir, normalize(vec3(0.55, 0.35, 0.76))), 2.0) * 22.0);
		float dust = fbm(dir.xz / (up + 0.4) * 5.0);
		color += (wx_stars(dir) + vec3(0.022, 0.024, 0.036) * band * (0.4 + dust * 1.4)) * night * smoothstep(0.0, 0.12, dir.y) * (1.0 - wx_fog);
	}
	// Disque solaire (ou lune à l'opposé, faute d'éphéméride).
	color += vec3(1.0, 0.85, 0.65) * smoothstep(0.99995, 0.99998, mu) * 18.0 * day;

	color = color * (1.0 - layer.a) + layer.rgb * layer.a;
	if (halo > 0.0) {
		color = wx_halo(color, dir, sun_dir, day);
	}
	if (shower > 0.0) {
		color += wx_shower(dir) * clear_sky;
	}
	if (star_age >= 0.0) {
		color += vec3(0.85, 0.92, 1.0) * streak(dir, star_from, star_to, star_age) * 3.0 * clear_sky;
	}
	if (rainbow > 0.0) {
		color = wx_rainbow_sky(color, dir, sun_dir);
	}

	color += vec3(0.55, 0.62, 0.85) * wx_flash * wx_flash_glow(dir) * (0.3 + 2.0 * layer.a * dot(layer.rgb, vec3(0.6)) + layer.a * 0.25);

	float haze = clamp(wx_fog * 0.95 + max(wx_rain, wx_snowfall) * (0.5 + 0.02 * length(wx_wind)), 0.0, 1.0) * exp(-up * mix(10.0, 2.5, wx_fog));
	color = mix(color, mix(vec3(0.008, 0.011, 0.018), vec3(0.45, 0.49, 0.55), day) * mix(1.0, 0.4, storm), haze);

	if (AT_HALF_RES_PASS) {
		COLOR = aurora > 0.0 ? aurora_light(dir) * aurora : vec3(0.0);
	} else {
		if (aurora > 0.0) {
			color += (AT_CUBEMAP_PASS ? vec3(0.008, 0.03, 0.018) * aurora * up : HALF_RES_COLOR.rgb) * clear_sky;
		}
		COLOR = mix(color, horizon * mix(0.25, 0.1, storm), smoothstep(0.0, -0.1, dir.y));
	}
}
