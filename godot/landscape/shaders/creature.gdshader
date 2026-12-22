shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Doublure de la créature : une peau humide et tachetée sur une simple capsule.

uniform sampler2DArray layers : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray layer_detail : filter_linear_mipmap_anisotropic, repeat_enable;

uniform float soaked = 0.0; // hauteur mouillée au-dessus du sol, en mètres

varying vec3 skin_p;
varying float above;

#include "cloud_light.gdshaderinc"

void vertex() {
	skin_p = VERTEX;
	above = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y - MODEL_MATRIX[3].y;
}

void fragment() {
	sun_at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 uv = vec2(skin_p.x + skin_p.z * 0.7, skin_p.y + skin_p.z * 0.2) * 1.3;
	float spots = texture(layers, vec3(uv * 0.8, 5.0)).a;
	vec4 fine = texture(layer_detail, vec3(uv * 2.2, 3.0));
	ALBEDO = mix(vec3(0.050, 0.038, 0.028), vec3(0.19, 0.135, 0.085), smoothstep(0.45, 0.75, spots));
	float wet = smoothstep(0.05, -0.05, above - soaked) * step(0.001, soaked);
	ALBEDO *= 1.0 - 0.45 * wet;
	ROUGHNESS = mix(0.6, 0.18, wet);
	SPECULAR = 0.3;
	sun_specular = SPECULAR;
	SSS_STRENGTH = 0.15;
	NORMAL = normalize(NORMAL + vec3(fine.xy * 2.0 - 1.0, 0.0) * 0.18);
	RIM = 0.15;
}

#include "surface_light.gdshaderinc"
