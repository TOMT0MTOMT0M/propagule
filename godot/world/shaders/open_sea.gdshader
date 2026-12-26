shader_type spatial;
// La mer du monde ouvert, en simple : une nappe plate, deux houles fines qui défilent, le ciel du
// jeu en reflet et un bord clair là où l'eau est mince. Les motifs divisent 1 536 m : un
// recentrage ne se voit pas. Écrit sa profondeur : sans cela, les passes d'image lisent le fond.
render_mode ambient_light_disabled, cull_disabled, specular_schlick_ggx, depth_draw_always;

#include "res://landscape/shaders/atmosphere.gdshaderinc"
#include "res://landscape/shaders/sky_baked.gdshaderinc"
#ifdef UNDER
#include "res://world/shaders/under_surface.gdshaderinc"
#endif

uniform sampler2D ripples : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 sun_dir = vec3(0.0, 0.2, -1.0); // posé par shore/day_light.gd
uniform float sky_gain = 1.0;

varying vec3 world;
varying flat vec3 sky_above; // le ciel qui éclaire l'eau, le même pour toute la nappe

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	sky_above = sky_light_baked(vec3(0.3, 0.9, 0.3), sun_dir, 6) * sky_gain;
}

void fragment() {
	vec3 sight = normalize(world - CAMERA_POSITION_WORLD);
	float far = length(VERTEX);
	// Mètres d'eau traversés par le regard, puis hauteur d'eau.
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_map, SCREEN_UV).r, 1.0);
	float through = max(length(behind.xyz / behind.w) - far, 0.0);
	float deep = through * max(abs(sight.y), 0.12);
	vec2 small = texture(ripples, world.xz / 6.0 + TIME * vec2(0.031, 0.017)).xy;
	vec2 large = texture(ripples, world.xz / 24.0 - TIME * vec2(0.009, 0.013)).xy;
	vec2 tilt = (small + large - 1.0) * 0.32 / (1.0 + far * 0.012);
	vec3 up = normalize(vec3(tilt.x, 1.0, tilt.y));
#ifdef UNDER
	vec3 out_way;
	float window = under_window(sight, up, out_way);
	NORMAL = -normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
	ALBEDO = vec3(0.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	vec3 lit = under_light(sight, up, out_way, sky_light_baked(out_way, sun_dir, 6) * sky_gain, window, sun_dir);
	vec4 face = under_face(SCREEN_UV, CAMERA_POSITION_WORLD, world, up, lit, window, PROJECTION_MATRIX * VIEW_MATRIX, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	EMISSION = face.rgb;
	ALPHA = face.a;
#else
	float fresnel = 0.02 + 0.98 * pow(1.0 - clamp(-dot(sight, up), 0.0, 1.0), 5.0);
	// Au loin, la houle non résolue incline le miroir : la mer reste plus sombre que l'horizon.
	fresnel *= mix(1.0, 0.62, smoothstep(20.0, 400.0, far));
	vec3 ray = reflect(sight, up);
	ray.y = abs(ray.y);
	vec3 mirror = sky_light_baked(ray, sun_dir, 6) * sky_gain;
	vec3 body = mix(vec3(0.10, 0.19, 0.16), vec3(0.018, 0.055, 0.065), 1.0 - exp(-deep * 0.5));
	NORMAL = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
	ALBEDO = body;
	ROUGHNESS = 0.12;
	SPECULAR = 0.35;
	EMISSION = body * sky_above * 0.8 * (1.0 - fresnel) + mirror * fresnel;
	ALPHA = smoothstep(0.0, 0.05, through) * max(fresnel, 1.0 - 0.75 * exp(-deep * 1.4));
#endif
}
