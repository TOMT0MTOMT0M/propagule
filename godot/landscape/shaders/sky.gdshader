shader_type sky;
render_mode use_half_res_pass;

#include "atmosphere.gdshaderinc"

uniform vec3 sun_dir = vec3(0.0, 0.2, -1.0);
uniform float cloud_cover = 0.5;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

float fbm(vec2 p, int n) {
	float s = 0.0;
	float w = 0.5;
	for (int i = 0; i < n; i++) {
		s += w * noise(p);
		p = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6)) * p + 5.1;
		w *= 0.5;
	}
	return s;
}

float cloud(vec2 p, int n) {
	float shape = fbm(p + 0.5 * vec2(fbm(p * 0.7, 3), fbm(p * 0.7 + 9.0, 3)), n);
	return smoothstep(1.0 - cloud_cover, 1.18 - cloud_cover * 0.75, shape);
}

void sky() {
	if (AT_HALF_RES_PASS) {
		COLOR = sky_light(EYEDIR, sun_dir, 20);
	} else {
		vec3 base = AT_CUBEMAP_PASS ? sky_light(EYEDIR, sun_dir, 12) : HALF_RES_COLOR.rgb;
		float up = max(EYEDIR.y, 0.0);
		vec3 glow = sun_through(vec3(0.0, PLANET + 3.0, 0.0), sun_dir) * SUN_POWER;
		if (up > 0.01) {
			float mu = max(dot(EYEDIR, sun_dir), 0.0);
			// Bancs de cumulus étirés, éclairés par la tranche tournée vers le soleil.
			vec2 p = EYEDIR.xz / (up + 0.09) * 1.15 + vec2(3.7, 1.2);
			vec2 toward = normalize(sun_dir.xz + 1e-4);
			float d = cloud(p, 7);
			float shade = 0.0;
			for (int i = 1; i <= 4; i++) {
				shade += cloud(p + toward * 0.07 * float(i), 5);
			}
			float lit = exp(-shade * 0.85);
			float silver = pow(mu, 8.0) * 1.4 + 0.22;
			vec3 body = glow * lit * silver * (1.0 - 0.55 * d) * 0.16 + base * 0.55 + vec3(0.035, 0.04, 0.05);
			float fade = smoothstep(0.015, 0.16, up);
			base = mix(base, body, d * fade * 0.92);
			// Cirrus hauts, très étirés.
			vec2 q = EYEDIR.xz / (up + 0.22) * vec2(0.7, 2.6) + 8.0;
			float wisp = smoothstep(0.48, 0.95, fbm(q + fbm(q * 0.5, 3), 6));
			base += glow * wisp * (1.0 - d) * fade * (0.012 + 0.05 * pow(mu, 6.0));
		}
		if (!AT_CUBEMAP_PASS) {
			float disc = smoothstep(0.99996, 0.99999, dot(EYEDIR, sun_dir));
			base += glow * disc * 14.0;
		}
		// Sous l'horizon : sol sombre, pour que l'ambiance vienne surtout d'en haut.
		COLOR = mix(base, vec3(0.05, 0.05, 0.035), smoothstep(0.0, -0.12, EYEDIR.y));
	}
}
