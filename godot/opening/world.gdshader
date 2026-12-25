// Plein écran : la planète de la partie, le banc de brume que l'on traverse, puis le bord de l'eau.
shader_type canvas_item;
render_mode unshaded;

#include "res://opening/world.gdshaderinc"

uniform sampler2D planet_view : filter_linear, repeat_disable;
uniform float crossed = 1.0; // 0 : la planète, 1 : le bord de l'eau ; change au coeur de la brume
uniform float bank_power = 0.0;
uniform float bank_fill = 0.0; // brume égale entre les bancs, le temps d'en sortir : une seule ouverture
uniform vec2 pixel = vec2(0.00052, 0.00093); // inverse de la taille du décor

// Le banc, posé sur la route de l'oeil, et ses voisins : milieu (km), puis demi-largeurs.
const int PUFFS = 6;
const vec3 PUFF[6] = {vec3(-0.27, 0.300, 0.66), vec3(-1.20, 0.255, 1.00), vec3(0.78, 0.320, 0.95), vec3(0.20, 0.235, 1.34), vec3(-0.72, 0.240, 0.60), vec3(-0.21, 0.222, 0.45)};
const vec3 WIDE[6] = {vec3(0.60, 0.150, 0.42), vec3(0.62, 0.080, 0.36), vec3(0.66, 0.095, 0.34), vec3(0.42, 0.055, 0.24), vec3(0.40, 0.085, 0.30), vec3(0.52, 0.100, 0.30)};
const vec3 BANK_LOW = vec3(-2.05, 0.08, 0.02);
const vec3 BANK_HIGH = vec3(1.70, 0.52, 1.75);
const float THICK = 32.0; // extinction au coeur, par kilomètre

// 1 au milieu d'un banc, 0 à son bord, négatif dehors.
float bank_core(vec3 p) {
	float core = -9.0;
	for (int i = 0; i < PUFFS; i++) {
		vec3 q = (p - PUFF[i]) / WIDE[i];
		// Base plate, dessus bombé.
		q.y *= q.y < 0.0 ? 1.25 : 0.95;
		core = max(core, 1.0 - dot(q, q));
	}
	return core;
}

// Le bruit ronge les bords, étire la brume dans le lit du vent et la laisse inégale jusqu'au coeur.
float bank_in(vec3 p, float core) {
	if (core < -1.1) {
		return 0.0;
	}
	vec3 m = p * vec3(0.72, 1.35, 1.0) + vec3(0.010, 0.0, 0.006) * clock;
	m += 0.05 * vec3(noise3(m / 0.21 + 11.0), noise3(m / 0.17 + 5.0), noise3(m / 0.19 + 2.0));
	float f = 0.80 * noise3(m / 0.29) + 0.55 * noise3(m / 0.125 + 3.0) + 0.34 * noise3(m / 0.052 + 7.0);
	f += 0.20 * noise3(m / 0.022) + 0.11 * noise3(m / 0.0095 + 1.0);
	float body = core + f * mix(2.1, 0.9, clamp(core, 0.0, 1.0)) - 0.12;
	return smoothstep(0.0, 0.95, body) * clamp(0.80 + 0.75 * f, 0.30, 1.35);
}

float bank_at(vec3 p) {
	return bank_in(p, bank_core(p));
}

// Brume entre l'oeil et `t_end` : couleur prémultipliée, opacité.
vec4 bank(vec3 ro, vec3 rd, float t_end, float dither) {
	vec3 inv = 1.0 / (rd + vec3(1e-6));
	vec3 a = (BANK_LOW - ro) * inv;
	vec3 b = (BANK_HIGH - ro) * inv;
	vec3 near = min(a, b);
	vec3 far = max(a, b);
	float t0 = max(max(near.x, max(near.y, near.z)), 0.0);
	float t1 = min(min(far.x, min(far.y, far.z)), t_end);
	if (t1 <= t0) {
		return vec4(0.0);
	}
	float mu = dot(rd, sun_dir);
	float phase = 0.35 + 0.55 * pow(max(mu, 0.0), 6.0) + 0.35 * pow(max(mu, 0.0), 40.0);
	vec3 light = sun_through_air(vec3(0.0, 0.3, 0.0)) * 5.0 * phase;
	vec4 sum = vec4(0.0);
	float t = t0 + dither * (0.0055 + 0.0018 * t0);
	for (int i = 0; i < 240 && t < t1; i++) {
		vec3 p = ro + rd * t;
		float core = bank_core(p);
		// Dehors, à grands pas ; dedans, au plus un pas pour dix mètres et quelques pixels.
		float dt = core < -1.1 ? 0.022 : 0.0055 + 0.0018 * t;
		t += dt;
		float rho = max(bank_in(p, core) * bank_power, bank_fill);
		if (rho < 0.004) {
			continue;
		}
		float shade = max(bank_at(p + sun_dir * 0.03), bank_fill) * 0.7;
		shade += max(bank_at(p + sun_dir * 0.11), bank_fill) * 1.7;
		float level = clamp((p.y - 0.15) / 0.30, 0.0, 1.0);
		vec3 lit = light * (0.85 * exp(-shade * 1.3) + 0.28 * exp(-shade * 0.24));
		lit += mix(vec3(0.20, 0.24, 0.31), vec3(0.42, 0.52, 0.70), level) * 0.75;
		float alpha = (1.0 - exp(-rho * THICK * dt)) * (1.0 - sum.a);
		sum += vec4(lit * alpha, alpha);
		if (sum.a > 0.995) {
			break;
		}
	}
	return sum;
}

void fragment() {
	float grain = (hash_px(FRAGCOORD.xy + 17.0) - 0.5) / 255.0;
	if (crossed <= 0.0 && bank_power <= 0.0 && cloud_volume <= 0.0) {
		COLOR = vec4(textureLod(planet_view, UV, 0.0).rgb, 1.0);
	} else {
		float aspect = pixel.y / pixel.x;
		vec2 at = (UV - 0.5) * vec2(2.0 * aspect, -2.0) * tan_half;
		vec3 rd = normalize(view_basis * vec3(at, -1.0));
		float px = 2.0 * tan_half * pixel.y;
		float dither = 0.15 + 0.7 * fract(hash_px(FRAGCOORD.xy) + clock * 37.08);
		// Sous deux kilomètres, la planète est déroulée : son sol est un plan, à la hauteur de l'eau.
		float ground = rd.y < 0.0 ? cam.y / -rd.y : 1e6;
		vec3 color = vec3(0.0);
		if (crossed < 1.0) {
			color = undevelop(textureLod(planet_view, UV, 0.0).rgb);
			if (cloud_volume > 0.0 && rd.y > 0.012) {
				// Le même ciel des deux côtés de la brume.
				vec3 through;
				vec3 veil = air(cam, rd, 1e6, 8, through);
				float mean_t;
				vec4 cloud = cloud_layer(cam, rd, 1e6, dither, 36, mean_t);
				float haze = exp(-mean_t * 0.018);
				vec3 above = color * (1.0 - cloud.a) + cloud.rgb * haze + veil * cloud.a * (1.0 - haze);
				// Au ras de l'horizon, la couche se voit par la tranche : elle n'y laissait qu'une trame.
				color = mix(color, above, cloud_volume * smoothstep(0.012, 0.065, rd.y));
			}
		}
		if (crossed > 0.0) {
			color = mix(color, world(cam, rd, px, dither, true), crossed);
		}
		if (bank_power > 0.0) {
			vec4 mist = bank(cam, rd, ground, dither);
			color = color * (1.0 - mist.a) + mist.rgb;
		}
		COLOR = vec4(develop(color) + grain, 1.0);
	}
}
