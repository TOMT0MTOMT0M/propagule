shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Dernière passe sur l'image 3D : flou de mouvement, franges colorées, reflets du soleil, teinte selon l'heure, bords assombris, grain. Sous l'interface.

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform vec3 shadow_tint = vec3(1.0);
uniform vec3 light_tint = vec3(1.0);
uniform float lift = 0.0;
uniform float richness = 1.0;
uniform float vignette = 0.0;
uniform float punch = 1.0;
uniform float grain = 0.0;
uniform float fringe = 0.0;
// Chemin de chaque pixel pendant l'ouverture (xy) et part du sujet, qui reste net (z) : optics.gd.
uniform sampler2D path : hint_default_black, filter_linear, repeat_disable;
uniform int taps = 0;
uniform sampler2D sun_seen : hint_default_black, filter_nearest;
uniform vec2 sun_at = vec2(-1.0);
uniform float flare = 0.0;

// Un reflet fantôme : tache très pâle, sans bord. Un disque net se lit comme un collage.
vec3 ghost(vec2 p, vec2 sun, float along, float size, vec3 tone) {
	float d = length(p - sun * along) / size;
	return tone * 0.22 * (1.0 - smoothstep(0.35, 1.0, d));
}

// La file de reflets sur la droite soleil - centre, et le voile autour du soleil.
vec3 flares(vec2 p, vec2 sun) {
	vec3 sum = ghost(p, sun, 0.55, 0.030, vec3(0.30, 0.95, 0.90));
	sum += ghost(p, sun, 0.32, 0.062, vec3(0.20, 0.65, 0.55));
	sum += ghost(p, sun, -0.18, 0.024, vec3(0.95, 0.75, 0.35));
	sum += ghost(p, sun, -0.42, 0.095, vec3(0.16, 0.45, 0.50));
	sum += ghost(p, sun, -0.78, 0.045, vec3(0.45, 0.80, 0.40));
	sum += ghost(p, sun, -1.05, 0.150, vec3(0.20, 0.22, 0.38));
	float near_ = length(p - sun);
	return sum + vec3(1.0, 0.82, 0.60) * 0.8 * exp(-near_ * 9.0);
}

// Le rouge et le bleu ne se forment pas tout à fait à la même taille : l'écart croît comme le
// cube de la distance au centre, il est nul sur le sujet.
vec2 split(vec2 uv, vec2 ratio) {
	vec2 off = (uv - 0.5) * ratio;
	float corner = dot(ratio, ratio) * 0.25;
	return off * dot(off, off) / (corner * sqrt(corner)) * fringe / ratio;
}

// L'occlusion ambiante du moteur noircit la dernière colonne de l'image : on n'y lit rien.
const float RIM = 2.5;

void fragment() {
	vec2 ratio = vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	vec2 low = SCREEN_PIXEL_SIZE * RIM;
	vec2 here = clamp(SCREEN_UV, low, 1.0 - low);
	vec3 c = texture(screen, here).rgb;
	vec2 apart = split(SCREEN_UV, ratio);
	if (length(apart / SCREEN_PIXEL_SIZE) > 0.1) {
		c.r = texture(screen, here - apart).r;
		c.b = texture(screen, clamp(here + apart, low, 1.0 - low)).b;
	}
	if (taps > 0) {
		vec2 way = texture(path, SCREEN_UV).xy;
		if (length(way / SCREEN_PIXEL_SIZE) > 1.0) {
			float start = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
			vec4 sum = vec4(c, 1.0) * 0.5;
			for (int i = 0; i < taps; i++) {
				vec2 uv = clamp(SCREEN_UV + way * ((float(i) + start) / float(taps) - 0.5), low, 1.0 - low);
				// Le sujet ne déteint pas sur le fond qui file derrière lui.
				float w = 1.0 - texture(path, uv).z;
				sum += vec4(texture(screen, uv - apart).r, texture(screen, uv).g, texture(screen, uv + apart).b, 1.0) * w;
			}
			c = sum.rgb / sum.a;
		}
	}
	if (flare > 0.0) {
		// Le soleil doit être dans le champ : tout s'éteint avant le bord.
		vec2 rim = min(sun_at, 1.0 - sun_at);
		float seen = texelFetch(sun_seen, ivec2(0), 0).r * flare * smoothstep(0.0, 0.06, min(rim.x, rim.y));
		if (seen > 0.002) {
			vec3 add = flares((SCREEN_UV - 0.5) * ratio, (sun_at - 0.5) * ratio) * seen;
			c += add * (1.0 - min(c, vec3(1.0)));
		}
	}
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c *= mix(shadow_tint, light_tint, smoothstep(0.08, 0.7, l));
	// Ne relève que les ombres moyennes : le noir reste noir.
	c += lift * c * (1.0 - l) * (1.0 - l) * (1.0 - l);
	c = max(mix(vec3(dot(c, vec3(0.2126, 0.7152, 0.0722))), c, richness), vec3(0.0));
	// Chute continue du centre au coin, sans anneau.
	vec2 off = (SCREEN_UV - 0.5) * vec2(1.15, 1.0);
	float edge = dot(off, off) / 0.5806;
	c = max((c - 0.38) * punch + 0.38, vec3(0.0));
	c *= 1.0 - vignette * edge * (0.35 + 0.65 * edge);
	// Un bruit neuf à chaque image, surtout dans les tons moyens.
	uvec3 seed = uvec3(uvec2(FRAGCOORD.xy), uint(fract(TIME * 0.0713) * 100000.0));
	seed = seed * 1664525u + 1013904223u;
	seed.x += seed.y * seed.z;
	seed.y += seed.z * seed.x;
	seed.z += seed.x * seed.y;
	seed ^= seed >> 16u;
	seed.x += seed.y * seed.z;
	float n = float(seed.x >> 8u) / 16777216.0 - 0.5;
	c += n * grain * (0.25 + 3.0 * l * (1.0 - l)) * (1.0 - 0.3 * l);
	COLOR = vec4(c, 1.0);
}
