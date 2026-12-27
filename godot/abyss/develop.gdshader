// Développement : lumière diffusée dans l'eau, puis réponse d'une caméra très sensible.
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D scene_tex : filter_linear, repeat_disable;
uniform sampler2D near_tex : filter_linear, repeat_disable;
uniform sampler2D wide_tex : filter_linear, repeat_disable;
uniform float clock;
uniform float exposure = 3.2;

// « Hash without Sine » de David Hoskins (MIT, © 2014) : https://www.shadertoy.com/view/4djSRW
vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec2 at = (UV - 0.5) * vec2(px.y / px.x, 1.0);
	float r2 = dot(at, at);
	// Objectif : un peu moins net vers les bords.
	float soft = smoothstep(0.25, 1.0, r2) * 2.4;
	vec3 color = textureLod(scene_tex, UV, 0.0).rgb;
	for (int i = 0; i < 4; i++) {
		float a = float(i) * 1.5708 + 0.6;
		color += textureLod(scene_tex, UV + vec2(cos(a), sin(a)) * soft * px, 0.0).rgb;
	}
	color *= 0.2;
	// Halo : la part que l'eau dévie. L'aire large bleuit, le bleu porte le plus loin.
	color += textureLod(near_tex, UV, 0.0).rgb * 0.16;
	color += textureLod(wide_tex, UV, 0.0).rgb * vec3(0.12, 0.22, 0.30);
	color *= exposure * (1.0 - 0.45 * smoothstep(0.15, 1.1, r2));

	// Bruit de photons (racine du signal) et bruit de lecture, par grains de 1,5 pixel.
	vec3 luck = hash33(vec3(floor(FRAGCOORD.xy / 1.5), floor(clock * 30.0) + 3.0)) - 0.5;
	luck = mix(vec3(luck.g), luck, 0.45);
	color += luck * (0.055 * sqrt(max(color, vec3(0.0))) + 0.0045);
	color = max(color + vec3(0.0022, 0.0034, 0.0050), vec3(0.0));

	// Pellicule douce : les coeurs saturent vers le blanc, comme un capteur qui déborde.
	float peak = max(color.r, max(color.g, color.b));
	color = mix(color, vec3(peak), 0.50 * smoothstep(0.7, 5.0, peak));
	color = 1.0 - exp(-color * 1.15);
	COLOR = vec4(pow(color, vec3(1.0 / 2.2)), 1.0);
}
