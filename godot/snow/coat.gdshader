shader_type spatial;
render_mode blend_mix, depth_draw_never, specular_schlick_ggx;
// La neige qui se dépose sur le dos d'un corps immobile : un voile sur ce qui regarde le ciel.

uniform float amount = 0.0;
varying vec3 rest;
varying float up;

float grain(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float out_ = 0.0;
	for (int k = 0; k < 8; k++) {
		vec3 o = vec3(float(k & 1), float((k >> 1) & 1), float((k >> 2) & 1));
		vec3 w = mix(1.0 - f, f, o);
		out_ += fract(sin(dot(i + o, vec3(127.1, 311.7, 74.7))) * 43758.5453) * w.x * w.y * w.z;
	}
	return out_;
}

void vertex() {
	rest = VERTEX;
	VERTEX += NORMAL * (0.004 + 0.010 * amount);
}

void fragment() {
	up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	vec3 at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float n = grain(at * 28.0) * 0.6 + grain(at * 90.0) * 0.4;
	float cover = smoothstep(0.95, 1.20, up + (n - 0.5) * 0.9 + amount * 0.55);
	ALBEDO = vec3(0.70, 0.735, 0.80) * (0.85 + 0.3 * n);
	ALPHA = cover * min(amount * 3.0, 0.95);
	ROUGHNESS = 0.7;
}
