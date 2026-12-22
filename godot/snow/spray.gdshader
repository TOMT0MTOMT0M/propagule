shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled, shadows_disabled;
// Neige projetée : bouffées de poudre (custom.r = 0) et mottes (custom.r = 1).

varying float chunk;
varying float alpha;
varying float seed;

float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = fract(sin(vec4(dot(i, vec2(127.1, 311.7)), dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7)), dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7)), dot(i + 1.0, vec2(127.1, 311.7)))) * 43758.5453);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}

void vertex() {
	chunk = INSTANCE_CUSTOM.r;
	alpha = INSTANCE_CUSTOM.g;
	seed = INSTANCE_CUSTOM.b;
	float size = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	VERTEX *= size;
	// Éclairée comme le manteau : normale vers le haut, pas vers l'œil.
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float n = grain(p * 3.0 + seed * 37.0) * 0.6 + grain(p * 8.0 + seed * 91.0) * 0.4;
	float a;
	if (chunk > 0.5) {
		a = step(r + (n - 0.5) * 0.9, 0.62);
	} else {
		// Un nuage de grains, troué : pas une boule de coton.
		a = smoothstep(1.0, 0.15, r) * smoothstep(0.38, 0.74, n + (1.0 - r) * 0.22);
		a *= 0.55 + 0.9 * step(0.52, grain(p * 17.0 + seed * 13.0));
	}
	ALBEDO = mix(vec3(0.92, 0.94, 0.98), vec3(0.60, 0.67, 0.80), chunk * step(0.5, seed));
	ALPHA = a * alpha;
	BACKLIGHT = vec3(0.35, 0.40, 0.50);
	ROUGHNESS = 1.0;
}
