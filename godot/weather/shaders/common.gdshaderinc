// Lecture de la météo : à inclure dans tout matériau qui doit réagir (sol, rochers, feuillage).
global uniform float wx_wetness;
global uniform float wx_rain;
global uniform float wx_snowfall;
global uniform float wx_snow;
global uniform float wx_snow_depth;
global uniform float wx_puddle;
global uniform float wx_ice;
global uniform float wx_cloud;
global uniform float wx_fog;
global uniform float wx_gust;
global uniform float wx_temp;
global uniform float wx_flash;
global uniform float wx_river;
global uniform vec3 wx_wind;
global uniform sampler2D wx_height_map : filter_linear, repeat_disable;
global uniform vec3 wx_frame;
global uniform sampler2D wx_track_map : filter_linear, repeat_disable;

// « Hash without Sine » de David Hoskins (MIT, © 2014) : https://www.shadertoy.com/view/4djSRW
float wx_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float wx_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(wx_hash(i), wx_hash(i + vec2(1.0, 0.0)), f.x), mix(wx_hash(i + vec2(0.0, 1.0)), wx_hash(i + vec2(1.0)), f.x), f.y);
}

float wx_fbm(vec2 p) {
	return 0.55 * wx_noise(p) + 0.3 * wx_noise(p * 2.13 + 7.3) + 0.15 * wx_noise(p * 4.41 + 3.1);
}

vec2 wx_uv(vec2 w) {
	return (w - wx_frame.xy) / wx_frame.z + 0.5;
}

// 1 à découvert, 0 sous un abri.
float wx_open(vec3 world) {
	vec2 h = textureLod(wx_height_map, wx_uv(world.xz), 0.0).rg;
	return 1.0 - smoothstep(0.15, 0.4, h.g - world.y) * step(0.3, h.g - h.r);
}

// Toit du gîte : centre x, z, rayon, hauteur (repère du monde). Rayon nul : aucun.
uniform vec4 shelter = vec4(0.0);

// 0 sous le toit du gîte : rien n'y tombe ; 1 partout ailleurs, au-dessus compris.
float wx_dry(vec3 world) {
	vec2 d = world.xz - shelter.xy;
	return (dot(d, d) < shelter.z * shelter.z && world.y < shelter.w) ? 0.0 : 1.0;
}

// Part de neige d'un point : dessus des surfaces, hors abri, en plaques tant qu'elle est mince.
float wx_snow_mask(vec3 world, vec3 world_normal) {
	if (wx_snow <= 0.001) {
		return 0.0;
	}
	float patchy = wx_fbm(world.xz * 0.9) * 0.7 + wx_noise(world.xz * 7.0) * 0.3;
	float facing = smoothstep(0.35, 0.8, world_normal.y + (patchy - 0.5) * 0.35);
	float cover = smoothstep(patchy - 0.08, patchy + 0.08, wx_snow * 1.25 - 0.12);
	return facing * cover * wx_open(world);
}

// Ronds de pluie : une goutte par case ; 2 à 3 rides fines, de taille et de force tirées au sort,
// éteintes en 0,4 s environ.
vec2 wx_rings(vec2 p, float time, float density) {
	vec2 slope = vec2(0.0);
	for (int layer = 0; layer < 3; layer++) {
		float scale = 3.1 + float(layer) * 1.3;
		vec2 q = p * scale + float(layer) * 17.7;
		vec2 cell = floor(q);
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec2 c = cell + vec2(float(x), float(y));
				float seed = wx_hash(c);
				float phase = time * (0.9 + seed * 0.6) + seed * 9.0;
				float turn = mod(floor(phase), 997.0);
				float life = fract(phase) / (0.55 + 0.25 * seed);
				float drop = wx_hash(c + turn * 0.37);
				if (life >= 1.0 || drop > density) {
					continue;
				}
				vec2 center = c + 0.15 + 0.7 * vec2(wx_hash(c + turn * 1.7), wx_hash(c + turn * 2.9 + 5.0));
				float big = 0.33 + 0.67 * wx_hash(c + turn * 3.1);
				// Distances en mètres.
				vec2 d = (q - center) / scale;
				float r = length(d);
				float behind = 0.11 * big * life - r;
				float wave = sin(behind * 220.0) * smoothstep(0.0, 0.008, behind) * smoothstep(0.075, 0.028, behind);
				slope += (r > 0.001 ? d / r : vec2(0.0)) * wave * (1.0 - life) * (0.33 + 0.67 * big);
			}
		}
	}
	return slope;
}
