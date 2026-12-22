shader_type canvas_item;
render_mode unshaded, blend_disabled;
// Dernière passe sur l'image 3D : teinte selon l'heure, bords assombris, grain. Sous l'interface.

uniform sampler2D screen : hint_screen_texture, filter_nearest;
uniform vec3 shadow_tint = vec3(1.0);
uniform vec3 light_tint = vec3(1.0);
uniform float lift = 0.0;
uniform float richness = 1.0;
uniform float vignette = 0.0;
uniform float grain = 0.0;

void fragment() {
	vec3 c = texture(screen, SCREEN_UV).rgb;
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
