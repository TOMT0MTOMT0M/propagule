shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
// Voile tendue entre des os : mince, veinée, plus claire à contre-jour.
// UV = (d'un rayon à l'autre, de l'attache au bord libre), UV2 = (largeur du panneau en mètres,
// 0 voile de vol, 1 nageoire ou palmure).

#include "organic.gdshaderinc"
#include "wing_coat.gdshaderinc"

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
	float margin = coat_margin(UV.y, wide.x, fine.x);
	vec3 col = mix(root_color, edge_color, smoothstep(0.02, 0.9, UV.y + 0.22 * wide.x));
	col = coat_ground(col, UV.y, wide.x, fine.x);
	float mark = 0.0;
	vec3 coat = vec3(0.0);
	if (motif == 0) {
		float band = smoothstep(0.16, 0.30, noise_d(vec3(at.x * 3.4, at.y * 5.5, 9.0)).x);
		col = mix(col, mark_color, 0.72 * band * smoothstep(0.1, 0.5, UV.y));
	} else {
		coat = coat_mark(at, UV.y, wide.x, fine.x, 0.0);
		coat *= mix(0.25, 1.0, smoothstep(0.015, 0.11, ray)) * (1.0 - 0.5 * min(vein, 1.0));
		mark = max(coat.y, 0.5 * coat.x);
	}
	col = coat_paint(col, mark_color, coat);
	col = mix(col, mark_color, max(0.45 * rib, 0.75 * margin * (1.0 - fin)));
	col *= 1.0 - 0.42 * vein;
	col *= mix(1.0, 0.82 + 0.18 * fibre, 0.7);
	// À l'attache, la peau voisine, qui passe à la voile par une lisière irrégulière.
	float web = smoothstep(0.04, 0.42, UV.y + 0.30 * wide.x + 0.16 * fine.x);
	col = mix(mix(hide_color * mix(1.0, 0.8, hide_pull), mark_color, 0.9 * mark), col, web);
	// Un ocelle par panneau, près du bord libre.
	float eye = length(vec2((UV.x - 0.5) * 1.0, (UV.y - 0.70) * 1.5) + vec2(fine.x, wide.x) * 0.03);
	float ring = coat_eye(col, eye / 0.65, ocelli * (1.0 - fin), mark_color, glow_color);
	ALBEDO = col;
	ROUGHNESS = 0.48;
	SPECULAR = 0.35;
	// Le jour passe au travers, sauf dans les nervures et les veines.
	BACKLIGHT = vivid(mix(blood, mix(edge_color, hide_color, 0.5 * hide_pull), 0.75), 1.3) * (1.0 - 0.8 * rib) * (1.0 - 0.55 * vein)
			* (1.0 - 0.75 * mark) * web * 0.9;
	EMISSION = glow_color * glow * ring * 0.3;
}
