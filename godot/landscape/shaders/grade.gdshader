shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Dernière passe sur l'image 3D : franges colorées, teinte selon l'heure, bords assombris, grain. Sous l'interface.

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform vec3 shadow_tint = vec3(1.0);
uniform vec3 light_tint = vec3(1.0);
uniform float lift = 0.0;
uniform float richness = 1.0;
uniform float vignette = 0.0;
uniform float grain = 0.0;
uniform float fringe = 0.0;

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
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c *= mix(shadow_tint, light_tint, smoothstep(0.08, 0.7, l));
	// Ne relève que les ombres moyennes : le noir reste noir.
	c += lift * c * (1.0 - l) * (1.0 - l) * (1.0 - l);
	c = max(mix(vec3(dot(c, vec3(0.2126, 0.7152, 0.0722))), c, richness), vec3(0.0));
	vec2 off = (SCREEN_UV - 0.5) * vec2(1.15, 1.0);
	c *= 1.0 - vignette * smoothstep(0.30, 0.78, length(off));
	// Un bruit neuf à chaque image, plus faible dans les clairs.
	vec3 seed = fract(vec3(FRAGCOORD.xy, fract(TIME * 7.13) * 431.0) * vec3(0.1031, 0.1030, 0.0973));
	seed += dot(seed, seed.yxz + 33.33);
	float n = fract((seed.x + seed.y) * seed.z) - 0.5;
	c += n * grain * (1.0 - 0.6 * l);
	COLOR = vec4(c, 1.0);
}
