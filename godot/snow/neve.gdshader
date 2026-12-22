shader_type spatial;
render_mode cull_disabled;
// Un névé : vieille neige en grains, amincie et grise au bord, ourlée de terre mouillée.
// Sommets : r neige, g humidité de l'ourlet, b épaisseur restante (neves.gd).

#include "res://landscape/shaders/ground.gdshaderinc"
#include "res://landscape/shaders/cloud_light.gdshaderinc"
#include "res://landscape/shaders/traces.gdshaderinc"

varying vec3 world;
varying vec3 slope;
varying float soil;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	slope = NORMAL;
}

void fragment() {
	sun_at = world;
	float speck = tone_hash(floor(world.xz * 240.0));
	// Le bord de la neige est rongé en petites courbes, jamais en scie.
	float snow = step(0.5, COLOR.r + (tone_noise(world.xz * 11.0) - 0.5) * 0.7);
	// Le bord aminci se défait en grains et en trous : la terre et les brins y reparaissent.
	float body = COLOR.b + (tone_noise(world.xz * 17.0) - 0.5) * 0.45 + (tone_noise(world.xz * 5.0 + 7.0) - 0.5) * 0.3;
	float left = smoothstep(0.08, 0.36, body);
	snow *= step(speck * 0.9 + 0.05, left);
	soil = 1.0 - snow;
	float damp = max(COLOR.g, step(0.01, COLOR.r));
	if (snow < 0.5 && damp * (0.6 + 0.8 * tone_noise(world.xz * 7.0)) < speck) {
		discard;
	}
	float near = smoothstep(8.0, 1.0, length(VERTEX));
	vec2 q = world.xz * 55.0;
	vec2 grain = vec2(tone_noise(q) - tone_noise(q + vec2(0.7, 0.0)), tone_noise(q) - tone_noise(q + vec2(0.0, 0.7)));
	vec2 q2 = world.xz * 14.0;
	vec2 cups = vec2(tone_noise(q2) - tone_noise(q2 + vec2(0.6, 0.0)), tone_noise(q2) - tone_noise(q2 + vec2(0.0, 0.6)));
	vec3 n = normalize(normalize(slope) + vec3(grain.x, 0.0, grain.y) * 0.3 * near + vec3(cups.x, 0.0, cups.y) * 0.22);
	if (snow > 0.5) {
		// Les empreintes laissées ailleurs marquent aussi la vieille neige.
		vec3 mark = traces_at(world.xz).rgb * traces_mask(world.xz);
		float thin = 1.0 - smoothstep(0.15, 0.8, body);
		float old = tone_noise(world.xz * 1.3 + 3.0) * 0.65 + tone_noise(world.xz * 4.5) * 0.35;
		vec3 color = mix(vec3(0.47, 0.50, 0.53), vec3(0.64, 0.68, 0.75), smoothstep(0.25, 0.7, old));
		color = mix(color, vec3(0.25, 0.25, 0.23), thin * 0.75);
		color = mix(color, vec3(0.42, 0.50, 0.66), clamp(mark.b + mark.r / 0.06, 0.0, 1.0) * 0.8);
		// Aiguilles et poussières prises dans la vieille neige.
		color = mix(color, vec3(0.12, 0.10, 0.07), step(0.992 - thin * 0.07, speck) * near);
		ALBEDO = color;
		ROUGHNESS = mix(0.68, 0.35, thin);
		BACKLIGHT = vec3(0.10, 0.15, 0.24);
	} else {
		ALBEDO = vec3(0.036, 0.031, 0.020) * (0.7 + 0.6 * tone_noise(world.xz * 14.0));
		ROUGHNESS = 0.3;
	}
	SPECULAR = 0.25;
	sun_specular = 0.25;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}

void light() {
	vec3 sun = LIGHT_COLOR * ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		sun *= cloud_sun(sun_at, mat3(INV_VIEW_MATRIX) * LIGHT, TIME);
	}
	float raw = dot(NORMAL, LIGHT);
	float wrap = clamp((raw + 0.18) / 1.18, 0.0, 1.0);
	vec3 bleed = mix(vec3(0.55, 0.72, 1.0), vec3(1.0), smoothstep(0.0, 0.5, raw));
	DIFFUSE_LIGHT += soil > 0.5 ? sun * clamp(raw, 0.0, 1.0) / PI : sun * wrap * bleed / PI;
	SPECULAR_LIGHT += sun * clamp(raw, 0.0, 1.0) * pow(clamp(dot(NORMAL, normalize(VIEW + LIGHT)), 0.0, 1.0), 24.0) * 0.05;
}
