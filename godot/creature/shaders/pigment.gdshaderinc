// Le pigment de la peau, pour ce qui la porte sans être elle : le duvet et le morceau arraché. Demande `noise_d`
// (`organic.gdshaderinc`) et l'uniforme `mouth`.

// Le pigment de la peau : mêmes noms, mêmes défauts et même calcul que `skin.gdshader`.
group_uniforms pigment;
uniform vec3 color_base : source_color = vec3(0.10, 0.08, 0.06);
uniform vec3 color_mark : source_color = vec3(0.60, 0.42, 0.18);
uniform vec3 color_edge : source_color = vec3(0.03, 0.02, 0.02);
uniform vec3 color_belly : source_color = vec3(0.70, 0.58, 0.48);
uniform vec3 color_flush : source_color = vec3(0.0);
uniform vec3 mask_color : source_color = vec3(0.55, 0.50, 0.42);
uniform float mark_level = 0.5;
uniform float mark_soft = 0.08;
uniform float mark_amount = 1.0;
uniform float edge_amount = 0.6;
uniform float belly_level = 0.32;
uniform float belly_soft = 0.16;
uniform float back_shade = 0.0;
uniform float mottle = 0.35;
uniform float freckles = 0.0;
uniform float flush_zone = 0.0;
uniform float face_mask = 0.0;
uniform float plate_size = 0.01;

// La couleur de la peau en un point du repos, sans écailles, plis ni saleté.
vec3 pigment_at(vec3 rest, float pattern, float dorsal, float thin) {
	vec4 slow = noise_d(rest / (plate_size * 9.0));
	vec4 broad = noise_d(rest / (plate_size * 38.0) + 5.7);
	vec4 mid = noise_d(rest / (plate_size * 3.1) + 71.0);
	float pat = pattern + mid.x * 0.10;
	float dor = dorsal + slow.x * 0.10;
	float mark = smoothstep(mark_level - mark_soft, mark_level + mark_soft, pat);
	float off_edge = (pat - mark_level + mark_soft * 1.6) / (mark_soft * 1.8 + 0.03);
	float edge_rim = exp(-off_edge * off_edge);
	float belly = 1.0 - smoothstep(belly_level - belly_soft, belly_level + belly_soft, dor);
	vec3 col = color_base * (1.0 + broad.x * mottle * 1.4 + mid.x * mottle);
	col = mix(col, color_edge, edge_rim * edge_amount * (1.0 - belly));
	col = mix(col, color_mark * (1.0 + slow.x * mottle), mark * mark_amount * (1.0 - belly * 0.75));
	col = mix(col, color_belly * (1.0 + slow.x * mottle * 0.6), belly * mix(1.0, 0.55, mark * mark_amount));
	col = mix(col, color_edge, smoothstep(0.30, 0.42, mid.x) * freckles * (0.4 + 0.6 * belly));
	if (flush_zone > 0.0) {
		float level = dor + broad.x * 0.12 + mid.x * 0.07;
		float off_flank = (level - belly_level - 0.13) / 0.15;
		float flank = exp(-off_flank * off_flank) * smoothstep(-0.35, 0.25, broad.x + mid.x);
		flank *= 1.0 - smoothstep(0.2, 0.5, thin);
		float throat = 0.0;
		if (mouth.z > 0.0) {
			throat = smoothstep(mouth.x - mouth.z * 3.2, mouth.x - mouth.z * 1.7, rest.z + mid.x * mouth.z * 0.4)
					* (1.0 - smoothstep(0.32, 0.62, level));
			throat *= 1.0 - smoothstep(0.35, 0.8, (rest.y - mouth.y) / mouth.z);
		}
		float vivid = clamp(max(flank * 0.25, throat), 0.0, 1.0) * flush_zone;
		col = mix(col, color_flush * (1.0 + slow.x * 0.35), vivid * (1.0 - mark * mark_amount * 0.45));
		float back = smoothstep(0.62, 0.92, level) * flush_zone;
		col *= mix(vec3(1.0), col / max(max(col.r, max(col.g, col.b)), 1e-4) * 0.45 + 0.55, back * 0.6);
		float tips = smoothstep(0.55, 0.9, thin + mid.x * 0.15) * (1.0 - throat) * flush_zone;
		col = mix(col, color_edge, tips * 0.45);
	}
	// Comme sur la peau, le dos fonce avant le masque : une face nue garde sa couleur.
	col *= 1.0 - back_shade * smoothstep(0.48, 0.95, dor + broad.x * 0.10);
	if (face_mask > 0.0 && mouth.z > 0.0) {
		float front = smoothstep(mouth.x - mouth.z * 1.55, mouth.x - mouth.z * 1.15, rest.z + mid.x * mouth.z * 0.35);
		col = mix(col, mask_color * (1.0 + slow.x * 0.35), front * face_mask);
	}
	return max(col, vec3(0.003));
}
