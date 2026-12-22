shader_type spatial;
render_mode diffuse_lambert_wrap, depth_prepass_alpha;
// Poche molle : sac vocal, bulbe dorsal. Peau fine, veines, cœur lumineux.

#include "organic.gdshaderinc"

uniform vec3 skin_color : source_color = vec3(0.45, 0.18, 0.14);
uniform vec3 vein_color : source_color = vec3(0.18, 0.03, 0.05);
uniform vec3 glow_color : source_color = vec3(0.6, 0.9, 0.3);
uniform float glow = 0.0;
uniform float opacity = 0.92;
uniform float phase = 0.0;

varying vec3 local;

void vertex() {
	local = VERTEX;
	VERTEX += NORMAL * noise_d(VERTEX * 3.0 + phase).x * 0.10;
}

void fragment() {
	vec4 a = noise_d(local * 2.6 + phase);
	vec4 b = noise_d(local * 6.0 + a.x * 2.0);
	float vein = max(smoothstep(0.07, 0.0, abs(a.x)), smoothstep(0.05, 0.0, abs(b.x)) * 0.6);
	float face = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	ALBEDO = mix(skin_color * (1.0 + a.x * 0.6), vein_color, vein * 0.8);
	ROUGHNESS = 0.48;
	SPECULAR = 0.3;
	BACKLIGHT = skin_color;
	SSS_STRENGTH = 0.6;
	EMISSION = glow_color * glow * pow(face, 3.0) * (0.65 + 0.35 * sin(TIME * 1.4 + phase * 2.0)) * (1.0 - vein);
	ALPHA = mix(1.0, opacity, face);
}
