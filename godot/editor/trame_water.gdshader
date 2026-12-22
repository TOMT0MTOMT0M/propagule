// Fond de l'Étiage : vase mouillée, lumière qui ondule à travers une eau basse.
shader_type spatial;
render_mode cull_back;

uniform vec3 silt : source_color = vec3(0.16, 0.20, 0.17);
uniform vec3 wet : source_color = vec3(0.05, 0.10, 0.11);
uniform vec3 light_tint : source_color = vec3(0.55, 0.80, 0.70);
uniform float ripple = 1.0; // 0 : animations réduites
uniform float scale = 1.0;

varying vec3 world;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz / scale;
	float grain = noise(p * 11.0) * 0.35 + noise(p * 33.0) * 0.2 + noise(p * 2.6) * 0.7;
	float patch_ = smoothstep(0.35, 0.75, noise(p * 1.1 + 7.0));
	float t = TIME * 0.25 * ripple;
	vec2 q = p * 2.4 + vec2(noise(p * 1.7 + t), noise(p * 1.7 - t)) * 1.6;
	float web = 1.0 - abs(noise(q + t) * 2.0 - 1.0);
	float caustic = pow(web, 8.0) * (0.3 + 0.7 * noise(p * 0.8 - t));
	ALBEDO = mix(wet, silt, patch_) * (0.6 + 0.55 * grain);
	ROUGHNESS = mix(0.62, 0.85, patch_);
	SPECULAR = 0.25;
	EMISSION = light_tint * caustic * 0.07;
}
