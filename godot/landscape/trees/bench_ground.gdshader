shader_type spatial;
// Bench only: a plain forest floor (litter and moss of the landscape), meadow where no canopy.
// Under the wood, beyond the shadow map, the floor is darkened by the canopy map.

#include "res://landscape/shaders/tone.gdshaderinc"

uniform sampler2DArray layers : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D canopy : hint_default_black, filter_linear, repeat_disable;
uniform float span = 2600.0;
uniform vec3 forest_eye = vec3(0.0);
uniform vec2 far_shade = vec2(70.0, 94.0);

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz;
	vec3 litter = texture(layers, vec3(p * 0.45, 0.0)).rgb * (0.75 + 0.5 * tone_noise(p * 0.21));
	vec3 moss = texture(layers, vec3(p * 0.55 + 0.3, 1.0)).rgb;
	float mossy = smoothstep(0.45, 0.65, tone_noise(p * 0.3) * 0.7 + tone_noise(p * 1.3) * 0.3);
	vec3 under = mix(litter, moss, mossy * 0.8);
	vec3 wide = mix(texture(layers, vec3(p * 0.071, 1.0)).rgb, moss, 0.4);
	vec3 meadow = mix(wide * vec3(1.15, 1.25, 0.75), litter * vec3(1.25, 1.2, 0.8), smoothstep(0.3, 0.75, tone_noise(p * 0.09) * 0.6 + tone_noise(p * 0.47) * 0.4)) * (0.75 + 0.5 * tone_noise(p * 1.7));
	float cover = texture(canopy, p / span + 0.5).r;
	float shut = smoothstep(far_shade.x, far_shade.y, distance(forest_eye.xz, p));
	ALBEDO = mix(meadow, under, smoothstep(0.05, 0.4, cover)) * mix(1.0, 0.35, cover * shut);
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
	AO = 1.0 - 0.55 * cover;
	AO_LIGHT_AFFECT = 0.25;
}
