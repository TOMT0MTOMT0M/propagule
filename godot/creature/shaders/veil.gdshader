shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
// Voile tendue entre des os : mince, veinée, plus claire à contre-jour.
// UV = (d'un rayon à l'autre, de l'attache au bord libre), UV2 = (largeur du panneau en mètres,
// 0 voile de vol, 1 nageoire ou palmure).

#include "organic.gdshaderinc"

uniform vec3 root_color : source_color = vec3(0.10, 0.08, 0.07);
uniform vec3 edge_color : source_color = vec3(0.50, 0.32, 0.25);
uniform vec3 mark_color : source_color = vec3(0.04, 0.03, 0.04);
uniform vec3 blood : source_color = vec3(0.75, 0.22, 0.10);
uniform vec3 glow_color : source_color = vec3(0.2, 0.9, 0.7);
uniform float glow = 0.0; // ocelles du bord libre
uniform float ocelli = 0.0;

varying vec2 at;
varying flat float fin;

void vertex() {
	at = vec2(UV.x * UV2.x, UV.y * 1.6);
	fin = UV2.y;
}

void fragment() {
	float ray = min(UV.x, 1.0 - UV.x);
	// Veines : elles partent des rayons et se ramifient vers le bord.
	vec4 wide = noise_d(vec3(at.x * 9.0, at.y * 3.0, 1.7));
	vec4 fine = noise_d(vec3(at.x * 26.0, at.y * 11.0, 4.1));
	float vein = smoothstep(0.07, 0.0, abs(wide.x)) * 0.75 + smoothstep(0.09, 0.0, abs(fine.x)) * 0.35;
	vein *= mix(1.0, 0.4, fin);
	float fibre = 0.5 + 0.5 * sin(UV.x * 88.0 + wide.x * 5.0);
	float rib = smoothstep(0.07, 0.0, ray);
	float rim = smoothstep(0.93, 1.0, UV.y);
	vec3 col = mix(root_color, edge_color, smoothstep(0.02, 0.9, UV.y + 0.22 * wide.x));
	float band = smoothstep(0.16, 0.30, noise_d(vec3(at.x * 3.4, at.y * 5.5, 9.0)).x);
	col = mix(col, mark_color, 0.72 * band * smoothstep(0.1, 0.5, UV.y));
	col = mix(col, mark_color, 0.55 * max(rib, rim));
	col *= 1.0 - 0.30 * vein;
	col *= mix(1.0, 0.82 + 0.18 * fibre, 0.7);
	// Un ocelle par panneau, près du bord libre.
	float eye = length(vec2((UV.x - 0.5) * 1.0, (UV.y - 0.70) * 1.5));
	float ring = smoothstep(0.03, 0.0, abs(eye - 0.15)) + smoothstep(0.07, 0.03, eye);
	ring *= ocelli * (1.0 - fin);
	col = mix(col, glow_color * 0.5, ring);
	ALBEDO = col;
	ROUGHNESS = 0.48;
	SPECULAR = 0.35;
	// Le jour passe au travers, sauf dans les nervures et les veines.
	BACKLIGHT = mix(blood, edge_color, 0.45) * (1.0 - 0.8 * rib) * (1.0 - 0.55 * vein) * 0.9;
	EMISSION = glow_color * glow * ring;
}
