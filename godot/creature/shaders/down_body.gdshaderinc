// Pelage d'une créature qui bouge (semis : `scripts/fur.gd`). Une touffe est un ruban courbe d'une
// trentaine de poils peints ; il arrive sans largeur. NORMAL porte sa direction et TANGENT la normale
// de la peau à sa racine, déjà tournées par les os. UV = (côté, place de la racine au bout).
// UV2 = (tirage, longueur en mètres). CUSTOM0 = (trois os, leurs trois poids, dos-ventre, motif à la
// racine), les deux premiers rangés dans des entiers. CUSTOM1 = (racine au repos, gonflement).
// COLOR = (souffle, finesse, largeur / `WIDEST`, case de l'atlas et roulis).

#include "organic.gdshaderinc"
#ifdef SKIN_BITTEN
#include "bite.gdshaderinc"
#endif

const float WIDEST = 0.08;

uniform sampler2D tufts : filter_linear_mipmap_anisotropic, repeat_disable; // R teinte, G galbe, A poil
uniform vec3 flow = vec3(0.0); // air autour du corps, m/s, monde : vent moins vitesse
uniform float soak = 0.0; // poil mouillé : collé et sombre
uniform float reach = 25.0; // mètres : au-delà, plus de touffes ; elles raccourcissent avant
uniform float tip_gain = 1.03; // clarté du bout, celle de la peau valant 1
uniform float root_gain = 0.93; // clarté du pied, dans l'ombre des autres
uniform float grizzle = 0.0; // part de poils de garde à bout sombre, sur le dos
uniform float brightest = 0.62; // passé cela, le bout n'est plus éclairci : un blanc ne brûle pas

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

// Ce qui déplace la peau déplace le pied du brin : mêmes uniformes que `skin.gdshader`.
group_uniforms life;
uniform float breath = 0.0;
uniform float squash = 0.0;
uniform vec2 jolt = vec2(0.0);
uniform vec4 lag[80];
uniform float tone[80];
uniform vec4 mouth = vec4(0.0); // z du museau, y de la fente, longueur, pente
uniform vec2 jaw = vec2(0.0);
uniform int jaw_bone = -1;
uniform vec3 jaw_hinge = vec3(0.0);
uniform vec3 jaw_axis = vec3(1.0, 0.0, 0.0);

varying float damp_here;
varying float shade;
varying float crisp; // 1 : les poils se voient ; vers 0, la touffe se fond dans la peau
varying float over; // dos-ventre
varying float full; // 1 : touffe entière ; vers 0, le poil ras se fond dans la peau peinte
varying vec2 cell; // place dans l'atlas
varying vec3 dye; // la peau à la racine
varying vec3 strand; // direction du poil, vue
varying vec3 ground; // normale de la peau, vue
varying vec3 across; // largeur du ruban, vue

vec3 turn_about(vec3 v, vec3 axis, float angle) {
	float c = cos(angle);
	return v * c + cross(axis, v) * sin(angle) + axis * dot(axis, v) * (1.0 - c);
}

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

void vertex() {
	float up = UV.y;
	over = CUSTOM0.z;
	shade = UV2.x;
	float len = UV2.y;
	// `SHORTEST` et le double de `SHORT` du semis : rien ne dépasse seul au bord du poil ras.
	full = smoothstep(0.009, 0.036, len);
	float dorsal = CUSTOM0.z;
	vec3 root = CUSTOM1.xyz;
	float swell = CUSTOM1.w;
	float breathes = COLOR.r;
	int names = int(CUSTOM0.x);
	int parts = int(CUSTOM0.y);
	ivec3 held = ivec3(names & 127, (names >> 7) & 127, (names >> 14) & 127);
	vec3 pull = vec3(float(parts & 255), float((parts >> 8) & 255), float((parts >> 16) & 255)) / 255.0;
	vec3 axis = NORMAL;
	vec3 hide = TANGENT;

	// 1. La peau bouge, le pied la suit : les mêmes termes que `vertex` de `skin.gdshader`.
	vec3 loose = lag[held.x].xyz * pull.x + lag[held.y].xyz * pull.y + lag[held.z].xyz * pull.z;
	VERTEX += loose * max(1.0 - smoothstep(0.15, 0.55, dorsal), jolt.y * 0.8);
	VERTEX += hide * (breath * breathes * (1.0 - 0.9 * smoothstep(0.35, 0.75, dorsal)) + tone[held.x] * swell);
	float meat = max(breathes, clamp(swell * 60.0, 0.0, 0.8));
	VERTEX += hide * squash * meat * (1.0 - 0.6 * dorsal);
	float soft = meat * (1.0 - smoothstep(0.45, 0.75, dorsal));
	VERTEX.y += jolt.x * soft;
	VERTEX += hide * max(-jolt.x * 0.55, -jolt.x * 0.2) * soft;
	if (jaw != vec2(0.0) && mouth.z > 0.0) {
		float carried = pull.x * float(held.x == jaw_bone) + pull.y * float(held.y == jaw_bone)
				+ pull.z * float(held.z == jaw_bone);
		float back = mouth.x - root.z;
		float line = mouth.y + mouth.w * back;
		float blur = mouth.z * 0.05;
		float lower = (1.0 - smoothstep(line - blur, line + blur, root.y))
				* smoothstep(line - mouth.z * 0.9, line - mouth.z * 0.45, root.y)
				* (1.0 - smoothstep(mouth.z * 0.6, mouth.z * 1.1, back))
				* smoothstep(0.1, 0.6, carried);
		VERTEX = jaw_hinge + turn_about(VERTEX - jaw_hinge, jaw_axis, jaw.x * lower) + jaw_axis * jaw.y * lower;
		axis = turn_about(axis, jaw_axis, jaw.x * lower);
		hide = turn_about(hide, jaw_axis, jaw.x * lower);
	}

	// 2. Trempées, les touffes raccourcissent, s'affinent et se collent au corps.
	float wet = smoothstep(-0.02, 0.15, soak - dorsal * 0.85) * smoothstep(0.02, 0.12, soak);
	damp_here = wet;
#ifdef SKIN_BITTEN
	// Aucune touffe ne naît dans une plaie ; autour, elles sont collées, plus courtes et sombres.
	int bite_held;
	float bite_gone;
	vec2 bite_q;
	float bite_torn, bite_bed;
	float bite_in = bite_edge(root, hide, bite_held, bite_gone, bite_q, bite_torn, bite_bed);
	float gory = bite_halo(root, hide, bite_held, bite_in);
	// En mèches : chaque touffe est prise ou ne l'est pas.
	gory = gory > 0.0 ? smoothstep(0.30, 0.55, gory + (fract(shade * 613.7) - 0.5) * 0.8) : 0.0;
	gory = max(gory, 0.75 * step(0.25 + 0.5 * fract(shade * 311.3), bite_pressed(root)));
	// Le duvet suit la peau qui maigrit, et se couche dessus.
	vec3 dip;
	float lean_by = lean_sink(root, ivec4(held, held.x), vec4(pull, 0.0), dip);
	// Un peu moins que la peau, dont les facettes coupent court : sinon il s'y enterre et n'en sortent que des grains.
	VERTEX += hide * len * up * 0.24 * smoothstep(0.0, 0.03, lean_by); // le poil d'une bête maigre se hérisse
	VERTEX -= hide * lean_by * 0.92 + axis * 0.25 * len * up * smoothstep(0.0, 0.03, lean_by);
	VERTEX -= (axis * 0.35 + hide * 0.10 * up) * len * up * gory;
	// La touffe monte avec la peau qu'on tire.
	vec3 pull_slope;
	VERTEX += bite_pull(root, VERTEX, hide, pull_slope);
	hide = normalize(hide - pull_slope);
	damp_here = max(damp_here, gory * 0.8);
#endif
	VERTEX -= (axis * 0.15 + hide * 0.03 * up) * len * up * wet;

	// 3. Au loin : moins de touffes, toujours les mêmes, et plus larges d'autant. La part de peau
	// couverte ne change pas, aucune ne passe sous trois pixels, rien ne clignote.
	mat3 turn = mat3(MODEL_MATRIX);
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	axis = normalize(turn * axis);
	hide = normalize(turn * hide);
	vec3 look = CAMERA_POSITION_WORLD - world;
	float away = length(look);
	look /= max(away, 1e-4);
	float pixel = max(abs(away * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y)), 1e-6);
	float wide = COLOR.b * WIDEST;
	float share = clamp(wide / (3.0 * pixel), 0.12, 1.0);
	float draw = fract(shade * 613.7);
	float kept = smoothstep(0.0, 0.12, share * 1.12 - draw);
	wide *= kept / max(share, 0.35) * (1.0 - 0.45 * wet);
#ifdef SKIN_BITTEN
	wide *= bite_in > 0.0 ? 0.0 : 1.0 - 0.3 * gory;
#endif
	crisp = smoothstep(0.2, 1.0, share) * mix(0.35, 1.0, full);
	// Avant de disparaître, le pelage rentre dans la peau.
	float ending = smoothstep(reach * 0.75, reach * 0.98, away);
	world -= hide * len * 0.45 * up * ending;

	// 4. Couché par la vitesse, alourdi par l'eau ; une touffe courte moins qu'une longue. Elle tourne
	// sans s'allonger, et ne rentre pas dans la peau.
	vec3 push = flow * 0.05 * smoothstep(0.004, 0.06, len);
	push *= min(1.0, 0.7 / max(length(push), 0.001));
	// Sous le ventre, le poil court et sec ne pend pas : il se lirait en touffes noires sous le contour.
	push.y -= (0.10 + 0.30 * wet) * (1.0 - smoothstep(0.1, 0.6, -hide.y) * (1.0 - wet));
	push -= hide * min(dot(push, hide), 0.0) * 0.85;
	vec3 aside = push - axis * dot(push, axis);
	float lean = length(aside);
	aside /= max(lean, 1e-4);
	float angle = min(lean, 0.9) * up;
	world += (aside * sin(angle) - axis * (1.0 - cos(angle))) * len * up;
	vec3 bent = normalize(axis * cos(angle) + aside * sin(angle));

	// 5. Le ruban : à plat sur la peau avec son roulis propre ; sur le contour, il se tourne vers la
	// caméra, sinon on le verrait par la tranche. Au dos du corps, il n'est pas dessiné.
	int packed = int(COLOR.a * 255.0 + 0.5);
	float roll = (float(packed & 63) / 63.0 - 0.5) * 1.3;
	vec3 flat_side = normalize(cross(bent, hide) + vec3(1e-5));
	vec3 side = turn_about(flat_side, bent, roll);
	vec3 faced = normalize(cross(bent, look) + vec3(1e-5));
	faced *= dot(faced, side) < 0.0 ? -1.0 : 1.0;
	float facing = dot(hide, look);
	side = normalize(mix(side, faced, 1.0 - smoothstep(0.15, 0.65, abs(facing))));
	wide *= smoothstep(-0.35, -0.1, facing);
	// À peine effilée : c'est l'image qui défait le bout, une bande étroite finirait en triangle.
	wide *= mix(1.05, 0.85, up * up);
	world += side * (UV.x - 0.5) * wide;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	cell = vec2((float(packed >> 6) + UV.x) * 0.25, 1.0 - up);

	mat3 seen = mat3(VIEW_MATRIX);
	ground = seen * hide;
	strand = seen * bent;
	across = seen * side;
	// Chaque touffe hésite un peu au bord d'une tache : il se défait en langues.
	dye = kept > 0.0 ? pigment_at(root, CUSTOM0.w + (draw - 0.5) * 0.08, dorsal + (draw - 0.5) * 0.04, COLOR.g) : vec3(0.0);
#ifdef SKIN_BITTEN
	dye *= mix(vec3(1.0), vec3(0.40, 0.25, 0.22), gory);
#endif
}

void fragment() {
	float up = 1.0 - cell.y;
	vec4 hair = texture(tufts, cell);
	// Réduite, l'image perd ses poils fins : on rend au masque la part que la moyenne lui prend.
	float level = max(textureQueryLod(tufts, cell).x, 0.0);
	float mask = clamp(hair.a * (1.0 + level * 0.28), 0.0, 1.0);
	// Sombre au pied, où les poils se font de l'ombre, clair au bout. De loin, la teinte de la peau.
	float along = smoothstep(0.05, 0.9, up);
	vec3 col = dye * mix(1.0, mix(root_gain, tip_gain, along), crisp);
	col *= 1.0 + (hair.r - 0.5) * 0.6 * crisp;
	col *= 1.0 + 0.10 * (shade - 0.5) * crisp;
	// Poils de garde à bout sombre : le gris moucheté du loup.
	float dark = smoothstep(0.55, 0.8, hair.r) * smoothstep(0.55, 0.9, up) * smoothstep(0.4, 0.8, over);
	col = mix(col, color_edge, dark * grizzle);
	// Même assombrissement que la peau trempée d'un corps à poil.
	float grey = dot(col, vec3(0.25, 0.65, 0.10));
	col = mix(col, max(mix(vec3(grey), col, 1.12), vec3(0.0)) * 0.5, damp_here);
	float most = max(brightest, max(dye.r, max(dye.g, dye.b)));
	col *= min(1.0, most / max(max(col.r, max(col.g, col.b)), 1e-4));
	ALBEDO = col;
	// Éclairée comme la peau qui la porte ; chaque mèche de la touffe est arrondie.
	// De loin, le contour ne garde pas de grain noir : la touffe s'y tourne un peu vers la caméra.
	vec3 n = ground + across * (hair.g - 0.5) * 0.45 * crisp + strand * 0.15 + VIEW * 0.25 * (1.0 - crisp);
	n = normalize(n);
	NORMAL = normalize(n + VIEW * max(0.0, 0.05 - dot(n, VIEW)));
	ROUGHNESS = mix(0.85, 0.62, damp_here);
	SPECULAR = 0.15 + 0.1 * damp_here;
	AO = mix(mix(1.0, 0.85, crisp), 1.0, along);
	AO_LIGHT_AFFECT = 0.25;
	// Le bout se défait en tramé : FSR 2 le fond avec le poil d'à côté, au lieu d'un bord de tuile.
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy + 5.588238 * floor(mod(TIME * 60.0, 64.0)), vec2(0.06711056, 0.00583715))));
	mask *= 1.0 - smoothstep(0.4, 1.0, up) * grain;
	mask *= mix(0.5, 1.0, full);
	ALPHA = clamp(mask + (grain - 0.5) * 0.6, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = cell * vec2(512.0, 256.0);
}

void light() {
	vec3 power = LIGHT_COLOR * ATTENUATION / PI;
	vec3 along = normalize(strand);
	float facing = dot(NORMAL, LIGHT);
	// La lumière passe un peu le bord de l'ombre. De face, la touffe rend autant que la peau : plus sombre
	// qu'elle, elle s'y découperait en feuille.
	float lit = clamp((facing + 0.25) / 1.32, 0.0, 1.0);
	float on = dot(along, LIGHT);
	lit *= mix(1.0, sqrt(max(1.0 - on * on, 0.0)), 0.18 * crisp);
	// Contre-jour : le bout des poils du contour s'allume, de leur propre teinte.
	float behind = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 4.0);
	float edge = 1.0 - abs(dot(normalize(ground), VIEW));
	float halo = behind * edge * edge * (1.0 - cell.y) * 0.7 * (1.0 - 0.75 * damp_here);
	DIFFUSE_LIGHT += power * (lit + halo);
	// Un poil est un cylindre : son reflet court en travers du pelage, en large nappe douce.
	vec3 h = normalize(LIGHT + VIEW + vec3(1e-5));
	float second = dot(normalize(along + NORMAL * 0.14), h);
	float tinted = pow(max(1.0 - second * second, 0.0), mix(10.0, 24.0, damp_here));
	SPECULAR_LIGHT += power * (ALBEDO * 0.22 + vec3(0.003)) * tinted
			* smoothstep(-0.1, 0.35, facing);
}
