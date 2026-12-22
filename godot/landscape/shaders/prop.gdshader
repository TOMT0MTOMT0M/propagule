shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
// Petites choses du sol, colorées par sommet : plantes comestibles, champignons, cassures de bois,
// feuilles mortes, brindilles, cailloux, laisses de crue, insectes. COLOR.a = brillance.
// `niche` < 0 : objet placé par la scène ; sinon tuile qui suit la caméra, posée sur le terrain ici.

#include "ground.gdshaderinc"
#include "wind.gdshaderinc"

uniform int niche = -1; // 0 litière, 1 brindilles, 2 cailloux, 3 laisses, 4 insectes
uniform vec2 reach = vec2(1e5, 2e5);
uniform vec3 focus = vec3(0.0);
uniform float clear = 0.0;
uniform float sway = 0.0;
uniform float variation = 0.3;
uniform float bloom = 0.0; // pruine des baies
uniform bool wood_grain = false; // cassures : UV = (rayon relatif, tour)

varying vec3 world;
varying float shade;

#include "cloud_light.gdshaderinc"

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float seed = fract(dot(o.xz, vec2(0.371, 0.713)));
	shade = 1.0;
	if (niche >= 0) {
		vec4 rnd = INSTANCE_CUSTOM;
		vec3 local = VERTEX - o;
		vec2 home = o.xz;
		float turn = 0.0;
		if (niche == 4) {
			// L'insecte trotte en rond, par à-coups.
			float t = TIME * (0.25 + 0.5 * rnd.z) + rnd.y * 20.0;
			t += 0.35 * sin(t * 3.0);
			home += vec2(cos(t), sin(t)) * (0.10 + 0.30 * rnd.w);
			turn = -t;
			local.xz = mat2(vec2(cos(turn), -sin(turn)), vec2(sin(turn), cos(turn))) * local.xz;
		}
		vec2 uv = map_uv(home);
		vec4 a = textureLod(map_a, uv, 0.0);
		vec4 b = textureLod(map_b, uv, 0.0);
		float over = a.x - river_level(home.y);
		float cover;
		if (niche == 0) {
			cover = smoothstep(0.36, 0.62, b.w + a.y * 0.3) * smoothstep(0.15, 0.5, over) * (1.0 - a.w) + 0.08;
		} else if (niche == 1) {
			cover = (0.15 + 0.85 * smoothstep(0.45, 0.68, b.w)) * smoothstep(0.1, 0.4, over);
		} else if (niche == 2) {
			cover = max(smoothstep(0.55, 0.12, over) * smoothstep(-0.35, -0.05, over), a.w) + 0.10;
		} else if (niche == 3) {
			cover = smoothstep(-0.01, 0.03, over) * smoothstep(0.24, 0.08, over) * smoothstep(0.35, 0.55, tone_noise(home * 0.9));
		} else {
			cover = smoothstep(0.2, 0.5, over) * (1.0 - a.w);
		}
		float d = distance(focus.xz, o.xz) * (0.88 + 0.24 * rnd.y);
		float size = 1.0 - smoothstep(reach.x, reach.y, d);
		if (rnd.x > cover || size < 0.02) {
			VERTEX = o - vec3(0.0, 500.0, 0.0);
		} else {
			local *= size;
			VERTEX = vec3(home.x + local.x, a.x + local.y + dot(b.xy, local.xz), home.y + local.z);
			NORMAL = normalize(mix(NORMAL, vec3(-b.x, 1.0, -b.y), 0.25));
		}
		seed = rnd.w;
	} else if (sway > 0.0) {
		float h = max(VERTEX.y - o.y, 0.0);
		VERTEX.xz += wind_at(o.xz, seed, TIME) * h * h * sway;
	}
	shade = 1.0 + variation * (fract(seed * 7.31) - 0.5) * 2.0;
	world = VERTEX;
}

void fragment() {
	sun_at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = FRONT_FACING ? NORMAL : -NORMAL;
	float gloss = COLOR.a;
	// Grain : un aplat se lit tout de suite comme du plastique.
	float grain = tone_noise(world.xz * 90.0 + world.y * 70.0);
	vec3 color = COLOR.rgb * shade * (0.82 + 0.36 * grain);
	float rough = mix(0.85, 0.22, gloss);
	// Pruine : voile cireux bleuté, mat, en plaques ; seulement sur ce qui est bleu (les baies).
	if (bloom > 0.0 && COLOR.b > COLOR.g * 1.05) {
		float veil = smoothstep(0.35, 0.75, tone_noise(world.xz * 160.0 + world.y * 130.0) * 0.7 + tone_noise(world.xz * 420.0 - world.y * 300.0) * 0.3) * bloom;
		color = mix(color, vec3(0.20, 0.23, 0.36), veil * 0.65);
		color *= 0.75 + 0.5 * tone_noise(world.xz * 37.0 + world.y * 53.0);
		rough = mix(rough, 0.9, veil);
		gloss *= 1.0 - veil;
	}
	if (wood_grain) {
		float wobble = tone_noise(vec2(UV.y * 17.0, UV.x * 3.0)) + tone_noise(vec2(UV.y * 6.0, UV.x * 8.0) + 9.0);
		float ring = 0.5 + 0.5 * sin(UV.x * 46.0 + wobble * 5.0);
		float fibre = tone_noise(vec2(UV.y * 110.0, UV.x * 5.0));
		color *= (1.0 + 1.0 * ring) * (0.55 + 0.9 * fibre);
		color *= 1.0 - 0.7 * smoothstep(0.55, 0.85, tone_noise(vec2(UV.y * 31.0, UV.x * 1.5) + 4.0)) * smoothstep(0.1, 0.6, UV.x);
		rough = 0.9;
	}
	color *= 1.0 - 0.35 * wx_wetness;
	float white = snow_cover(world, (INV_VIEW_MATRIX * vec4(n, 0.0)).y);
	ALBEDO = mix(color, SNOW_TINT, white);
	ROUGHNESS = mix(rough, 0.2, wx_wetness * 0.7);
	ROUGHNESS = mix(ROUGHNESS, 0.7, white);
	SPECULAR = 0.25 + 0.35 * gloss;
	sun_specular = SPECULAR;
	BACKLIGHT = color * 0.5 * (1.0 - white);
	NORMAL = n;
}

#include "surface_light.gdshaderinc"
