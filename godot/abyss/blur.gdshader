// Flou gaussien séparable, une direction par passe, partagé par toute l'image.
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D source_tex : filter_linear, repeat_disable;
uniform vec2 step_uv = vec2(0.004, 0.0);

void fragment() {
	vec3 sum = vec3(0.0);
	float total = 0.0;
	for (int i = -7; i <= 7; i++) {
		float weight = exp(-float(i * i) / 18.0);
		sum += textureLod(source_tex, UV + step_uv * float(i), 0.0).rgb * weight;
		total += weight;
	}
	COLOR = vec4(sum / total, 1.0);
}
