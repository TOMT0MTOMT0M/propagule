// La carcasse vidée, peinte par-dessus la plaie (spec 054, lot F2) : là où la peau est partie d'un seul tenant, la cage,
// le creux du ventre et ce qui sèche sur les pattes. Un bas-relief : on ne voit ni l'intérieur ni le jour au travers.
// Les côtes sont des cylindres que le regard rencontre vraiment (à la place d'un maillage, qui perçait ou flottait) :
// comptées d'un bout à l'autre du tronc, couchées vers l'arrière, leur bout enfoncé.
	if (open_most > 0.0) {
		float open_in = open_edge + open_rag(whole);
		vec3 up_from = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * whole_n);
		vec4 patch_o = noise_d(whole / 0.060 + 71.0);
		vec4 crumb = noise_d(whole / 0.014 + 83.0);
		vec4 speck_o = noise_d(whole / 0.0042 + 97.0);
		if (open_in <= 0.0) {
			// Le poil d'alentour : collé contre le bord, sali plus loin.
			float grime = smoothstep(-0.13, 0.0, open_in + 0.05 * patch_o.x + 0.02 * crumb.x);
			ALBEDO *= mix(vec3(1.0), vec3(0.42, 0.30, 0.26), grime * 0.85);
			// Le bord : un cuir qui sèche et se retrousse.
			float lip = smoothstep(-0.010, -0.002, open_in);
			ALBEDO = mix(ALBEDO, dermis * vec3(0.52, 0.47, 0.42) * (1.0 + 0.7 * crumb.x), lip * 0.8);
		} else {
			float cage = smoothstep(0.50, 0.72, open_told.x + 0.10 * patch_o.x);
			float loin = smoothstep(0.38, 0.62, open_told.y + 0.10 * patch_o.x);
			float angle = open_told.w;
			// La maille garde le creux du ventre ; sa facette se fond dans la normale de la peau.
			vec3 facet = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
			facet *= dot(facet, VIEW) < 0.0 ? -1.0 : 1.0;
			vec3 base_n = normalize(mix(up_from, facet, mix(0.60, 0.15, cage)));
			// Ventre : membranes sèches, plissées dans le sens du corps, de plus en plus sombres vers le fond.
			vec4 pleat = noise_d(vec3(open_told.z / 0.11, angle * open_size / 0.016, 3.0));
			vec3 col = mix(dry_film, dry_dark, clamp(0.50 + 0.9 * patch_o.x + 0.5 * pleat.x, 0.0, 1.0));
			col = mix(col, fascia * 0.55, 0.45 * smoothstep(0.12, 0.34, pleat.x + 0.4 * patch_o.y));
			col *= mix(0.38, 1.0, smoothstep(-1.2, 0.5, angle));
			// Pattes et hanche : viande sèche, brune, des tendons pâles.
			// En faisceaux le long de l'os : sans eux, des plaques de couleur font un camouflage. La chair reste aux attaches,
			// contre la peau ; au milieu de l'os, il n'y a plus qu'une pellicule sèche.
			vec3 f = normalize(open_grain + vec3(1e-5));
			vec3 from_o = whole + patch_o.yzw * 0.004;
			float t_f = dot(from_o, f);
			vec3 c_o = from_o - f * t_f;
			vec4 cord = noise_d(c_o / 0.013 + f * t_f / 0.16 + 7.0);
			vec4 strand_o = noise_d(c_o / 0.0045 + f * t_f / 0.07 + 13.0);
			float clean = smoothstep(0.03, 0.14, open_edge + 0.04 * cord.x);
			vec3 jerky = mix(meat_dark * vec3(0.66, 0.95, 0.95), dry_dark, clamp(0.40 + 1.1 * cord.x, 0.0, 1.0));
			jerky = mix(jerky, mix(dry_film, dry_dark, clamp(0.45 + cord.x, 0.0, 1.0)) * 0.85, clean * 0.75);
			jerky *= 1.0 + 0.55 * strand_o.x;
			jerky = mix(jerky, fascia * 0.48, 0.45 * smoothstep(0.10, 0.34, cord.y * 0.8 + 0.4 * strand_o.x));
			col = mix(jerky, col, max(loin, cage));
			float rough = 0.80;
			vec3 n_open = base_n;
			vec3 shake = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * (crumb.yzw * 0.16 + speck_o.yzw * 0.08 + patch_o.yzw * 0.12);
			shake = mix(shake + mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * (cord.yzw * 0.30 + strand_o.yzw * 0.16), shake, max(loin, cage));
			if (cage > 0.0) {
				vec3 run_way = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * open_axis);
				run_way = normalize(run_way - up_from * dot(run_way, up_from));
				float gap = cage_span.x;
				float u_at = open_told.z + (1.2 - angle) * open_size * 0.38;
				vec2 go = normalize(vec2(-dot(VIEW, run_way), max(dot(VIEW, up_from), 0.22)));
				float scrap = smoothstep(0.02, 0.30, patch_o.x + 0.25 * crumb.x);
				// Le fond : une membrane sombre, et par places la viande séchée entre deux côtes.
				float t_best = gap * mix(1.35, 0.42, scrap) / go.y;
				float hit = 0.0, near_rib = 1.0;
				vec2 out_by = vec2(0.0, -1.0);
				float deep_by = gap;
				for (int k = -1; k <= 2; k++) {
					int nth = int(floor(u_at / gap)) + k;
					float at_u = float(nth) * gap;
					if (at_u < cage_span.y + gap || at_u > cage_span.z) {
						continue;
					}
					vec3 own_h = hash3(ivec3(nth, 7, 3));
					float along_cage = (at_u - cage_span.y) / max(cage_span.z - cage_span.y, 1e-3);
					// Les dernières côtes sont plus courtes ; aucune ne finit à la même hauteur.
					float ends = mix(-1.05, -0.60, own_h.x) + 0.55 * smoothstep(0.35, 0.0, along_cage);
					float r = gap * mix(0.21, 0.28, own_h.y);
					float sunk_r = r * (1.0 + 4.0 * smoothstep(ends + 0.30, ends, angle));
					vec2 from = vec2(u_at - at_u - gap * (0.22 * (own_h.z - 0.5) + 0.07 * sin(angle * 3.0 + own_h.x * 6.0)), -sunk_r);
					near_rib = min(near_rib, abs(from.x) / gap);
					float b = dot(from, go);
					float disc = b * b - dot(from, from) + r * r;
					if (disc <= 0.0) {
						continue;
					}
					float t = -b - sqrt(disc);
					if (t < t_best) {
						t_best = t;
						hit = 1.0;
						out_by = (from + go * t) / r;
						deep_by = (from.y + go.y * t) + sunk_r;
					}
				}
				vec3 wall_c;
				vec3 wall_n;
				if (hit > 0.5) {
					float side_on = clamp(1.0 + out_by.y, 0.0, 1.0); // 0 sur le dessus, 1 sur le flanc
					wall_c = vec3(0.285, 0.172, 0.118) * (1.0 + 0.45 * crumb.x + 0.35 * speck_o.x + 0.15 * patch_o.z);
					float film = smoothstep(-0.05, 0.40, patch_o.y + 0.5 * crumb.x + (side_on - 0.45) * 0.7);
					wall_c = mix(wall_c, mix(blood_dry, dry_dark, 0.45) * (1.0 + 0.5 * crumb.x), film * 0.80);
					wall_c *= mix(1.0, 0.40, smoothstep(0.1 * gap, 0.75 * gap, deep_by));
					wall_n = normalize(run_way * out_by.x - up_from * out_by.y + shake * 0.6);
					rough = 0.62;
				} else {
					wall_c = mix(dry_dark * 0.42, mix(dry_film, meat_dark, 0.55) * 0.85, scrap) * (1.0 + 0.6 * crumb.x);
					// Contre une côte, le fond voit moins de ciel.
					wall_c *= mix(0.45, 1.0, smoothstep(0.24, 0.50, near_rib));
					wall_n = normalize(up_from + shake * 1.4);
				}
				col = mix(col, wall_c, cage);
				n_open = normalize(mix(base_n + shake, wall_n, cage));
			} else {
				n_open = normalize(base_n + shake);
			}
			// Sous le bord du cuir : du sang séché, et l'ombre de la peau.
			col *= mix(1.0, 0.45, 1.0 - smoothstep(0.0, 0.022, open_in));
			col = mix(col, dermis * vec3(0.60, 0.52, 0.46), (1.0 - smoothstep(0.0010, 0.0035, open_in)) * 0.7);
			n_open = normalize(n_open + VIEW * max(0.0, 0.04 - dot(n_open, VIEW)));
			ALBEDO = clamp(col, vec3(0.003), vec3(0.9));
			NORMAL = n_open;
			ROUGHNESS = rough;
			SPECULAR = 0.16;
			CLEARCOAT = 0.0;
			AO = 1.0;
			AO_LIGHT_AFFECT = 0.0;
			SSS_STRENGTH = 0.05;
			BACKLIGHT = vec3(0.0);
			EMISSION = vec3(0.0);
			LIGHT_VERTEX = VERTEX;
		}
	}
