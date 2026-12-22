shader_type sky;
render_mode use_half_res_pass;
// Ciel : jour et nuit, nuages, éclairs, étoiles, aurore, étoiles filantes, arc-en-ciel, halo.
global uniform float wx_cloud;
global uniform float wx_fog;
global uniform float wx_rain;
global uniform float wx_snowfall;
global uniform float wx_flash;
global uniform vec3 wx_wind;

uniform vec3 sun_dir = vec3(0.0, 0.4, -1.0);
uniform float darkness = 0.0; // orage
uniform vec3 flash_dir = vec3(0.0, 0.2, -1.0);
uniform float aurora = 0.0;
uniform float rainbow = 0.0;
uniform float halo = 0.0;
uniform float shower = 0.0;
uniform vec3 radiant = vec3(0.3, 0.7, -0.65);
uniform vec3 star_from = vec3(0.0);
uniform vec3 star_to = vec3(0.0);
uniform float star_age = -1.0;

float h21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = p * 2.07 + vec2(11.3, 5.7);
		a *= 0.5;
	}
	return v;
}

// Traînée d'un météore entre deux directions.
float streak(vec3 dir, vec3 from, vec3 to, float age) {
	float head = clamp(age * 1.3, 0.0, 1.0);
	float tail = max(head - 0.45, 0.0);
	vec3 a = normalize(mix(from, to, tail));
	vec3 b = normalize(mix(from, to, head));
	vec3 ab = b - a;
	float t = clamp(dot(dir - a, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
	float d = length(dir - a - ab * t);
	return exp(-d * d / (0.0000012 + 0.000003 * t * t)) * t * t * (1.0 - smoothstep(0.7, 1.0, age));
}

vec3 aurora_light(vec3 dir) {
	if (dir.y < 0.03) {
		return vec3(0.0);
	}
	vec3 sum = vec3(0.0);
	// Rideaux verticaux : on traverse des plans d'altitude au-dessus d'une ligne sinueuse.
	for (int i = 0; i < 22; i++) {
		float alt = 1.0 + (float(i) + h21(dir.xz * 913.0)) * 0.045;
		vec2 p = dir.xz / (dir.y + 0.06) * alt;
		for (int c = 0; c < 2; c++) {
			float fold = sin(p.x * 0.9 + float(c) * 2.4 + TIME * 0.05) * 0.45 + (noise(vec2(p.x * 1.6 - TIME * 0.07, float(c) * 5.0)) - 0.5) * 1.1;
			float d = abs(p.y - (-2.6 - float(c) * 1.9 + fold));
			float rays = 0.25 + 0.75 * pow(noise(vec2((p.x + fold * 0.6) * 11.0, TIME * 0.35 + float(c) * 9.0)), 2.0);
			float swell = smoothstep(0.25, 0.7, noise(vec2(p.x * 0.45 + TIME * 0.03, float(c) * 3.0)));
			float up = float(i) / 22.0;
			vec3 tint = mix(vec3(0.08, 1.0, 0.45), vec3(0.34, 0.16, 0.62), smoothstep(0.2, 0.85, up));
			float profile = smoothstep(0.0, 0.08, up) * exp(-up * 2.6);
			sum += tint * exp(-d * 9.0) * rays * swell * profile;
		}
	}
	return sum * 0.16 * smoothstep(0.03, 0.2, dir.y);
}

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
		col = mix(col, grey, smoothstep(0.6, 1.0, cover));
		col *= mix(1.0, 0.16 + 0.35 * smoothstep(0.35, 0.7, detail), storm);
		layer = vec4(col, alpha * smoothstep(-0.02, 0.09, dir.y));
	}

	vec3 color = base * mix(1.0, 0.35, storm);
	float clear_sky = 1.0 - layer.a;

	if (sun_up < 0.05 && dir.y > 0.0 && !AT_CUBEMAP_PASS) {
		float night = smoothstep(0.02, -0.16, sun_up);
		vec3 cell = floor(dir * 280.0);
		float r = h21(cell.xy + cell.z * 17.3);
		vec3 offset = fract(dir * 280.0) - 0.5;
		float star = step(0.9925, r) * smoothstep(0.45, 0.0, length(offset));
		float band = exp(-pow(dot(dir, normalize(vec3(0.55, 0.35, 0.76))), 2.0) * 22.0);
		float dust = fbm(dir.xz / (up + 0.4) * 5.0);
		color += (vec3(0.8, 0.86, 1.0) * star * (0.25 + 2.2 * pow(h21(cell.zy), 6.0)) + vec3(0.022, 0.024, 0.036) * band * (0.4 + dust * 1.4)) * night * smoothstep(0.0, 0.12, dir.y) * (1.0 - wx_fog);
	}
	// Disque solaire (ou lune à l'opposé, faute d'éphéméride).
	color += vec3(1.0, 0.85, 0.65) * smoothstep(0.99995, 0.99998, mu) * 18.0 * day;

	if (halo > 0.0) {
		float ang = degrees(acos(clamp(mu, -1.0, 1.0)));
		float ring = smoothstep(21.0, 22.0, ang) * exp(-max(ang - 22.0, 0.0) * 0.8);
		vec3 tint = mix(vec3(0.9, 0.55, 0.4), vec3(0.85, 0.9, 1.0), smoothstep(21.6, 23.0, ang));
		// Faux soleils à 22 degrés, à la hauteur du soleil.
		float dogs = exp(-pow((ang - 22.3) * 1.0, 2.0)) * exp(-pow((dir.y - sun_up) * 40.0, 2.0));
		color += tint * (ring * 0.22 + dogs * 0.8) * halo * day;
	}

	color = color * (1.0 - layer.a) + layer.rgb * layer.a;
	// Halo : les cristaux sont sous les nuages fins.
	color += vec3(0.9, 0.93, 1.0) * halo * 0.05 * exp(-pow(degrees(acos(clamp(mu, -1.0, 1.0))) - 22.4, 2.0)) * day;

	for (int i = 0; i < 14; i++) {
		if (shower <= 0.0) {
			break;
		}
		float fi = float(i);
		float period = 1.3 + h21(vec2(fi, 1.0)) * 2.4;
		float t = TIME / period + h21(vec2(fi, 2.0));
		float turn = floor(t);
		vec3 off = vec3(h21(vec2(fi, turn)), h21(vec2(turn, fi + 3.0)), h21(vec2(fi + 7.0, turn))) * 2.0 - 1.0;
		vec3 from = normalize(radiant + off * 0.55);
		vec3 to = normalize(from + (from - radiant) * (0.35 + 0.4 * h21(vec2(turn, fi))) + vec3(0.0, -0.08, 0.0));
		color += vec3(0.75, 0.85, 1.0) * streak(dir, from, to, fract(t) * period / 0.8) * 1.6 * shower * clear_sky;
	}
	if (star_age >= 0.0) {
		color += vec3(0.85, 0.92, 1.0) * streak(dir, star_from, star_to, star_age) * 3.0 * clear_sky;
	}

	if (rainbow > 0.0) {
		float ang = degrees(acos(clamp(-mu, -1.0, 1.0)));
		float x = (ang - 40.3) / 2.2;
		vec3 spectrum = clamp(vec3(1.0 - abs(x - 0.85) * 2.2, 1.0 - abs(x - 0.52) * 2.4, 1.0 - abs(x - 0.18) * 2.4), 0.0, 1.0);
		float primary = smoothstep(-0.15, 0.15, x) * smoothstep(1.15, 0.85, x);
		float y = (53.5 - ang) / 3.2;
		vec3 second = clamp(vec3(1.0 - abs(y - 0.85) * 2.2, 1.0 - abs(y - 0.52) * 2.4, 1.0 - abs(y - 0.18) * 2.4), 0.0, 1.0);
		float where = smoothstep(-0.02, 0.06, dir.y);
		color += (spectrum * primary * 0.26 + second * step(0.0, y) * step(y, 1.0) * 0.05 + vec3(0.03) * smoothstep(40.5, 36.0, ang)) * rainbow * where;
	}

	// Éclair : les nuages s'allument surtout du côté de la décharge.
	float glow = wx_flash * (0.12 + 1.3 * pow(max(dot(dir, flash_dir), 0.0), 6.0));
	color += vec3(0.55, 0.62, 0.85) * glow * (0.3 + 2.0 * layer.a * dot(layer.rgb, vec3(0.6)) + layer.a * 0.25);

	float haze = clamp(wx_fog * 0.95 + max(wx_rain, wx_snowfall) * 0.5, 0.0, 1.0) * exp(-up * mix(10.0, 2.5, wx_fog));
	color = mix(color, mix(vec3(0.008, 0.011, 0.018), vec3(0.45, 0.49, 0.55), day) * mix(1.0, 0.4, storm), haze);

	if (AT_HALF_RES_PASS) {
		COLOR = aurora > 0.0 ? aurora_light(dir) * aurora : vec3(0.0);
	} else {
		if (aurora > 0.0) {
			color += (AT_CUBEMAP_PASS ? vec3(0.02, 0.14, 0.07) * aurora * up : HALF_RES_COLOR.rgb) * clear_sky;
		}
		COLOR = mix(color, horizon * mix(0.25, 0.1, storm), smoothstep(0.0, -0.1, dir.y));
	}
}
