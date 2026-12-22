shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled, shadows_disabled;
// Neige projetée : bouffées de poudre (custom.r = 0) et mottes (custom.r = 1).
// Contours ronds et bosselés, anticrénelés : aucun seuil sur un bruit en grille.

varying float chunk;
varying float alpha;
varying float seed;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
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
	// Chaque éclat est tourné à sa façon : les motifs ne s'alignent jamais sur l'écran.
	float t = seed * 41.0;
	vec2 p = mat2(vec2(cos(t), sin(t)), vec2(-sin(t), cos(t))) * (UV * 2.0 - 1.0);
	float r = length(p);
	float a;
	if (chunk > 0.5) {
		// Motte : un rond à trois ou quatre bosses, un peu allongé.
		vec2 q = p * vec2(1.0, 1.0 + 0.45 * fract(seed * 7.0));
		float rim = 0.50 + 0.34 * grain(q / max(length(q), 0.001) * 1.9 + t);
		float soft = max(fwidth(r), 0.12);
		a = smoothstep(rim + soft, rim - soft, length(q));
		// Volume : le dessus prend le jour, le dessous reste bleuté.
		float lit = clamp((UV.y - 0.5) * -1.6 + 0.55, 0.0, 1.0);
		ALBEDO = mix(vec3(0.56, 0.63, 0.77), vec3(0.93, 0.95, 0.98), lit);
		a *= 0.92;
	} else {
		// Poudre : un voile irrégulier et quelques grains ronds.
		float n = grain(p * 2.3 + t) * 0.65 + grain(p * 5.1 + t * 2.0) * 0.35;
		float veil = smoothstep(1.0, 0.1, r + (n - 0.5) * 0.9) * (0.35 + 0.9 * n);
		vec2 cell = p * 6.0;
		vec2 id = floor(cell) + floor(t);
		float fleck = smoothstep(0.32, 0.12, length(fract(cell) - 0.3 - 0.4 * vec2(hash(id), hash(id + 7.0))));
		fleck *= step(0.62, hash(id + 3.0)) * smoothstep(1.0, 0.45, r);
		a = clamp(veil * 0.85 + fleck * 0.9, 0.0, 1.0);
		ALBEDO = vec3(0.92, 0.94, 0.98);
	}
	ALPHA = a * alpha;
	BACKLIGHT = vec3(0.35, 0.40, 0.50);
	ROUGHNESS = 1.0;
}
