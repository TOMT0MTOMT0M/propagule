shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
// Photographie des arbres pour les imposteurs : couleur, ou normale dans le repère de la prise de vue.

uniform sampler2DArray plants : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray plant_detail : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float layer = 1.0;
uniform bool wood = false;
uniform bool as_normal = false;

varying vec3 tone;
varying float inner;

void vertex() {
	tone = mix(vec3(1.0), mix(vec3(0.70, 0.88, 0.82), vec3(1.42, 1.14, 0.66), COLOR.b), 0.35);
	inner = COLOR.r;
}

void fragment() {
	vec3 n = FRONT_FACING ? NORMAL : -NORMAL;
	vec3 color = vec3(0.085, 0.072, 0.058);
	if (!wood) {
		vec4 c = texture(plants, vec3(UV, layer));
		vec2 px = max(fwidth(UV) * 1024.0, vec2(1.0));
		ALPHA = clamp(c.a * (1.0 + 0.16 * log2(max(px.x, px.y))), 0.0, 1.0);
		ALPHA_SCISSOR_THRESHOLD = 0.4;
		n = normalize(n + vec3(texture(plant_detail, vec3(UV, layer)).xy * 2.0 - 1.0, 0.0) * 0.3);
		float open = mix(0.34, 1.0, smoothstep(0.05, 0.85, inner));
		color = c.rgb * tone * open;
	}
	// 0,4 d'échelle : garde de la précision dans les verts sombres sur 8 bits.
	ALBEDO = as_normal ? n * 0.5 + 0.5 : color / 0.4;
}
