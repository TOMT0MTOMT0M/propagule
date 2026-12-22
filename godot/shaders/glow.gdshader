// Lumière du vivant dans les zones sombres : un halo doux et quelques points qui émettent.
// Ni rouge-orangé ni jaune : ces couleurs ont un sens.
shader_type canvas_item;
render_mode unshaded, blend_add;

uniform float clock = 0.0;

varying vec2 v_at;
varying flat vec4 v_info; // hasard, force, cellule (1) ou nourriture (0)
varying flat vec3 v_tone;

void vertex() {
	v_at = VERTEX;
	v_info = INSTANCE_CUSTOM;
	v_tone = COLOR.rgb;
}

void fragment() {
	float seed = v_info.x;
	float r = length(v_at);
	float edge = 1.0 - smoothstep(1.3, 1.7, r);
	float beat = 0.82 + 0.18 * sin(clock * (0.7 + seed) + seed * 40.0);
	float light;
	if (v_info.z > 0.5) {
		// Corps à peine éclairé de l'intérieur, liseré diffus, et des photophores.
		light = 0.11 * exp(-r * r * 1.6) + 0.10 * exp(-pow((r - 0.92) / 0.16, 2.0));
		for (int k = 0; k < 9; k++) {
			float f = float(k);
			float a = f * 2.4 + seed * 30.0 + 0.12 * sin(clock * 0.3 + f);
			float far = 0.22 + 0.55 * fract(seed * 7.0 + f * 0.37);
			vec2 v = v_at - vec2(cos(a), sin(a)) * far;
			float blink = 0.6 + 0.4 * sin(clock * (1.1 + 0.13 * f) + f * 2.0 + seed * 20.0);
			light += blink * (0.55 * exp(-dot(v, v) * 700.0) + 0.09 * exp(-dot(v, v) * 60.0));
		}
	} else {
		light = 0.70 * exp(-r * r * 4.0) + 0.16 * exp(-r * r * 0.9);
	}
	COLOR = vec4(v_tone * light * beat * edge * v_info.y, 1.0);
}
