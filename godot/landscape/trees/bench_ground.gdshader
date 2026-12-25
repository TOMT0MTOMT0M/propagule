shader_type spatial;
// Bench only: a plain forest floor (litter and moss of the landscape), meadow where no canopy.
// `dry`: pale ochre earth, stones, straw and litter of the maquis instead of the green floor.
// Under the wood, beyond the shadow map, the floor is darkened by the canopy map.

#include "res://landscape/shaders/tone.gdshaderinc"

uniform sampler2DArray layers : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D canopy : hint_default_black, filter_linear, repeat_disable;
uniform float span = 2600.0;
uniform vec3 forest_eye = vec3(0.0);
uniform vec2 far_shade = vec2(70.0, 94.0);
uniform float dry : hint_range(0.0, 1.0) = 0.0;
uniform sampler2DArray details : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool mark = false; // flat signal colour: the bench counts the ground pixels left in sight

varying vec3 world;

vec2 turned(vec2 p, float angle) {
	return mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * p;
}

// Broken straw lying every way: thin strokes, each patch of 40 cm with its own direction.
float straw(vec2 p) {
	float strokes = 0.0;
	for (int i = 0; i < 3; i++) {
		vec2 q = turned(p + float(i) * 13.7, float(i) * 1.13 + 2.4 * tone_noise(p * 0.9 + float(i) * 7.0));
		strokes = max(strokes, smoothstep(0.55, 0.80, tone_noise(q * vec2(7.0, 110.0))));
	}
	return strokes;
}

void dry_floor(vec2 p, float cover, float far, out vec3 color, out vec3 bump, out float rough) {
	vec4 earth = texture(layers, vec3(p * 0.37, 4.0));
	vec3 pebbles = texture(layers, vec3(turned(p, 0.7) * 0.62, 3.0)).rgb;
	vec3 slab = texture(layers, vec3(turned(p, 1.9) * 0.21, 2.0)).rgb;
	vec3 litter = texture(layers, vec3(p * 0.45, 0.0)).rgb;
	float wide = tone_noise(p * 0.043 + 11.0);
	float mid = tone_noise(p * 0.31 + 5.0);
	float fine = tone_noise(p * 1.9);
	// Ochre, from pale and washed to red.
	color = earth.rgb * mix(vec3(1.38, 1.24, 1.02), vec3(1.30, 1.00, 0.72), smoothstep(0.3, 0.75, wide * 0.6 + mid * 0.4)) * (0.85 + 0.3 * fine);
	float stony = smoothstep(0.50, 0.68, mid * 0.45 + fine * 0.35 + tone_noise(p * 0.11 + 40.0) * 0.35);
	color = mix(color, pebbles * vec3(1.55, 1.46, 1.28), stony * 0.8);
	float rock = smoothstep(0.66, 0.70, tone_noise(p * 0.17 + 70.0) * 0.72 + fine * 0.2 + 0.08);
	color = mix(color, slab * vec3(1.65, 1.56, 1.45), rock);
	float grassy = smoothstep(0.34, 0.56, tone_noise(p * 0.23 + 23.0) * 0.6 + tone_noise(p * 1.1 + 3.0) * 0.4) * (1.0 - rock);
	float strokes = mix(straw(p), 0.4, far);
	color *= 1.0 - 0.35 * grassy * (1.0 - far);
	color = mix(color, vec3(0.44, 0.33, 0.13) * (0.7 + 0.6 * fine), grassy * mix(0.3, 0.95, strokes));
	float fallen = smoothstep(0.08, 0.55, cover + (fine - 0.5) * 0.25);
	color = mix(color, litter * vec3(1.35, 1.12, 0.85), fallen * 0.85);
	vec4 a = texture(details, vec3(p * 0.37, 4.0));
	vec4 b = texture(details, vec3(turned(p, 0.7) * 0.62, 3.0));
	vec4 c = texture(details, vec3(turned(p, 1.9) * 0.21, 2.0));
	vec2 slope = mix(mix(a.xy, b.xy, stony), c.xy, rock) * 2.0 - 1.0;
	bump = vec3(slope.x, 0.0, slope.y) * 0.8 * (1.0 - far);
	rough = 0.94;
}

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
	if (dry > 0.5) {
		vec3 color;
		vec3 bump;
		float rough;
		dry_floor(p, cover, smoothstep(12.0, 45.0, distance(forest_eye, world)), color, bump, rough);
		ALBEDO = color * mix(1.0, 0.45, cover * shut);
		ROUGHNESS = rough;
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(bump, 0.0)).xyz);
	}
	SPECULAR = 0.15;
	AO = 1.0 - 0.55 * cover;
	AO_LIGHT_AFFECT = 0.25;
	if (mark) {
		ALBEDO = vec3(0.0);
		SPECULAR = 0.0;
		EMISSION = vec3(1.6, 0.0, 1.6);
	}
}
