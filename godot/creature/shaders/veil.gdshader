shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
// Voile tendue entre des os : mince, veinée, plus claire à contre-jour.
// UV = (d'un rayon à l'autre, de l'attache au bord libre), UV2 = (largeur du panneau en mètres,
// 0 voile de vol, 1 palmure, 2 nageoire à rayons). Une nageoire tourne ses UV d'un quart : x va du
// pied au bord libre, y d'un rayon au suivant.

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
varying flat float rayed;

void vertex() {
	fin = min(UV2.y, 1.0);
	rayed = step(1.5, UV2.y);
	at = rayed > 0.5 ? vec2(UV.y * UV2.x * 2.0, UV.x * 1.6) : vec2(UV.x * UV2.x, UV.y * 1.6);
	// Le bord libre d'une nageoire est souple. La phase suit la place, pas le panneau : deux
	// panneaux voisins restent joints.
	VERTEX += NORMAL * rayed * UV.x * UV.x * 0.008 * sin(TIME * 2.1 + (VERTEX.y - VERTEX.z) * 5.0);
}

void fragment() {
	// Du pied (0) au bord libre (1).
	float v = rayed > 0.5 ? UV.x : UV.y;
	float ray = min(UV.x, 1.0 - UV.x);
	// Neuf intervalles par panneau : un rayon entier tombe sur chaque joint, et au milieu de la
	// queue. Chaque rayon se dédouble vers le bord.
	float order = UV.y * 9.0;
	float gap = abs(sin(order * PI));
	float rays = max(smoothstep(0.80, 0.97, abs(cos(order * PI))),
			0.7 * smoothstep(0.85, 0.98, gap) * smoothstep(0.45, 0.75, v));
	if (rayed > 0.5) {
		// Le bord recule entre deux rayons, plus ou moins.
		float dent = 0.05 + 0.30 * max(noise_d(vec3(order * 0.8, 2.7, 6.1)).x, 0.0);
		if (v > 1.0 - dent * gap) {
			discard;
		}
	}
	// Veines : elles partent des rayons et se ramifient vers le bord.
	vec4 wide = noise_d(vec3(at.x * 9.0, at.y * 3.0, 1.7));
	vec4 fine = noise_d(vec3(at.x * 26.0, at.y * 11.0, 4.1));
	float vein = smoothstep(0.07, 0.0, abs(wide.x)) * 0.75 + smoothstep(0.09, 0.0, abs(fine.x)) * 0.35;
	vein *= mix(1.0, 0.4, fin);
	float fibre = 0.5 + 0.5 * sin((rayed > 0.5 ? UV.y : UV.x) * 88.0 + wide.x * 5.0);
	float rib = rayed > 0.5 ? rays : smoothstep(0.07, 0.0, ray);
	float margin = coat_margin(v, wide.x, fine.x);
	vec3 col = mix(root_color, edge_color, smoothstep(0.02, 0.9, v + 0.22 * wide.x));
	col = coat_ground(col, v, wide.x, fine.x);
	float mark = 0.0;
	vec3 coat = vec3(0.0);
	if (motif == 0) {
		float band = smoothstep(0.16, 0.30, noise_d(vec3(at.x * 3.4, at.y * 5.5, 9.0)).x);
		col = mix(col, mark_color, 0.72 * band * smoothstep(0.1, 0.5, v));
	} else {
		coat = coat_mark(at, v, wide.x, fine.x, 0.0);
		coat *= mix(0.25, 1.0, rayed > 0.5 ? 1.0 - rays : smoothstep(0.015, 0.11, ray)) * (1.0 - 0.5 * min(vein, 1.0));
		mark = max(coat.y, 0.5 * coat.x);
	}
	col = coat_paint(col, mark_color, coat);
	col = mix(col, mark_color, max(0.45 * rib, 0.75 * margin * (1.0 - fin)));
	col *= 1.0 - 0.42 * vein;
	col *= mix(1.0, 0.82 + 0.18 * fibre, 0.7);
	// À l'attache, la peau voisine, qui passe à la voile par une lisière irrégulière.
	float web = smoothstep(0.04, 0.42, v + 0.30 * wide.x + 0.16 * fine.x);
	col = mix(mix(hide_color * mix(1.0, 0.8, hide_pull), mark_color, 0.9 * mark), col, web);
	// Un ocelle par panneau, près du bord libre.
	float eye = length(vec2((UV.x - 0.5) * 1.0, (UV.y - 0.70) * 1.5) + vec2(fine.x, wide.x) * 0.03);
	float ring = coat_eye(col, eye / 0.65, ocelli * (1.0 - fin), mark_color, glow_color);
	ALBEDO = col;
	// Une nappe sans épaisseur se voit de ses deux faces. Le moteur retourne la normale de la face
	// arrière ; les moitiés haute et basse d'une nageoire, en miroir, tournent leurs triangles en sens
	// contraires : l'une était éclairée, l'autre grise. La normale regarde toujours l'œil.
	NORMAL = dot(NORMAL, VIEW) < 0.0 ? -NORMAL : NORMAL;
	ROUGHNESS = 0.48;
	SPECULAR = 0.35;
	// Le jour passe au travers, sauf dans les nervures et les veines.
	BACKLIGHT = vivid(mix(blood, mix(edge_color, hide_color, 0.5 * hide_pull), 0.75), 1.3) * (1.0 - 0.8 * rib) * (1.0 - 0.55 * vein)
			* (1.0 - 0.75 * mark) * web * 0.9;
	EMISSION = glow_color * glow * ring * 0.3;
}
