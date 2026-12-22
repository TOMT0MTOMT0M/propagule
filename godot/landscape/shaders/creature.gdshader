shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Doublure de la créature : une peau humide et tachetée sur une simple capsule.

uniform sampler2DArray layers : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray layer_detail : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 p;

void vertex() {
	p = VERTEX;
}

void fragment() {
	vec2 uv = vec2(p.x + p.z * 0.7, p.y + p.z * 0.2) * 1.3;
	float spots = texture(layers, vec3(uv * 0.8, 5.0)).a;
	vec4 fine = texture(layer_detail, vec3(uv * 2.2, 3.0));
	ALBEDO = mix(vec3(0.050, 0.038, 0.028), vec3(0.19, 0.135, 0.085), smoothstep(0.45, 0.75, spots));
	ROUGHNESS = 0.6;
	SPECULAR = 0.3;
	SSS_STRENGTH = 0.15;
	NORMAL = normalize(NORMAL + vec3(fine.xy * 2.0 - 1.0, 0.0) * 0.18);
	RIM = 0.15;
}
