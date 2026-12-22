// La coque du Kyste : une paroi épaisse et translucide autour de la cellule. À l'essai, elle
// s'éloigne et devient le bord du bassin. Dehors, l'eau est assourdie.
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform float clock = 0.0;
uniform vec2 middle = vec2(960.0, 500.0);
uniform float radius = 430.0;
uniform float unit = 1.0; // pixels par pixel de 1080p

varying vec2 v_at;

void vertex() {
	v_at = VERTEX;
}

float wave(float a) {
	return sin(a * 3.0 + clock * 0.21) * 2.6 + sin(a * 5.0 - clock * 0.17) * 1.7 + sin(a * 8.0 + 1.0) * 1.2;
}

void fragment() {
	vec2 p = v_at - middle;
	float a = atan(p.y, p.x);
	float d = (length(p) - radius) / unit - wave(a);
	vec2 normal = normalize(p + 0.001);
	float facing = dot(normal, normalize(vec2(-0.72, -0.69)));
	float wall = smoothstep(-1.5, 1.0, d) * (1.0 - smoothstep(20.0, 23.0, d));
	// Trois lames concentriques, comme les couches d'une vraie coque.
	float layers = exp(-pow(d / 2.0, 2.0)) + 0.55 * exp(-pow((d - 9.0) / 1.6, 2.0))
			+ 0.8 * exp(-pow((d - 20.5) / 2.2, 2.0));
	float glint = max(facing, 0.0) * exp(-pow((d - 4.5) / 3.0, 2.0))
			+ max(-facing, 0.0) * exp(-pow((d - 16.0) / 3.5, 2.0));
	float outside = smoothstep(20.0, 60.0, d);
	float shadow = exp(-max(d - 22.0, 0.0) / 34.0) * step(22.0, d) * 0.12;
	float inner = exp(-max(-d, 0.0) / 26.0) * (1.0 - step(0.0, d));
	float dark = clamp(wall * 0.10 + layers * 0.34 + shadow + outside * 0.16, 0.0, 0.9);
	vec3 color = vec3(0.13, 0.17, 0.17) * dark;
	color += vec3(1.0, 0.99, 0.94) * (glint * 0.34 + wall * 0.05 + inner * 0.07);
	COLOR = vec4(color, dark);
}
