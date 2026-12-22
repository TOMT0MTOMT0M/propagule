shader_type spatial;
render_mode diffuse_burley;
// Sol de preuve : terre sèche et mousse rase, sans texture.

uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 world;
varying vec3 up;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	up = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec2 p = world.xz;
	float a = texture(grain, p * 0.035).r;
	float b = texture(grain, p * 0.21 + 0.3).r;
	float c = texture(grain, p * 1.3 + 0.7).r;
	float moss = smoothstep(0.42, 0.62, a * 0.7 + b * 0.35) * smoothstep(0.86, 0.96, up.y);
	vec3 earth = mix(vec3(0.16, 0.115, 0.075), vec3(0.33, 0.25, 0.17), b * 0.6 + c * 0.4);
	vec3 green = mix(vec3(0.075, 0.095, 0.035), vec3(0.19, 0.20, 0.085), c);
	ALBEDO = mix(earth, green, moss * 0.85) * (0.6 + 0.65 * c);
	float e = 0.006;
	float cx = texture(grain, (p + vec2(e, 0.0)) * 1.3 + 0.7).r - c;
	float cz = texture(grain, (p + vec2(0.0, e)) * 1.3 + 0.7).r - c;
	vec3 n = normalize(normalize(up) - vec3(cx, 0.0, cz) * 3.0 * smoothstep(22.0, 6.0, length(VERTEX)));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
