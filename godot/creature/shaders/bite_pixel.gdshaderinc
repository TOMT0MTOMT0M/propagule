// La plaie, peinte au pixel par-dessus la peau finie : à inclure à la fin de `fragment`, après `skin_pixel`.
// Couleur et normale partent de `whole`, la peau au repos d'avant les bouchées : les sommets ne portent que la forme.
// Du bord vers le fond : poil collé, derme tranché, liseré de chair, puis deux nappes de muscle ; à l'os, sur le tronc, les
// côtes dans leur membrane. Chair froide : ni jet, ni coulure.
// Les teintes paraissent froides ici : le soleil du jeu et sa courbe d'image tirent le rouge vers l'orange.
	// La peau vide : sèche, ternie, sombre dans les creux.
	float dried = max(smoothstep(0.004, 0.050, lean_here), 0.5 * bite_spent);
	ALBEDO *= mix(vec3(1.0), vec3(0.86, 0.80, 0.73), dried);
	ROUGHNESS = mix(ROUGHNESS, 0.85, dried * 0.5);
	vec2 marks = bite_marks(whole);
	if (marks.x + marks.y > 0.0) {
		ALBEDO = mix(ALBEDO * (1.0 - 0.28 * marks.y), blood_dry * 0.35, marks.x * 0.9);
		ROUGHNESS = mix(ROUGHNESS, 0.45, marks.x);
	}
	float pressed = bite_pressed(whole);
	if (pressed > 0.0) {
		// Le poil mouillé par la gueule : sombre, par mèches.
		pressed *= smoothstep(-0.25, 0.20, noise_d(whole / 0.012 + 51.0).x);
		ALBEDO *= mix(vec3(1.0), vec3(0.50, 0.43, 0.40), pressed);
		ROUGHNESS = mix(ROUGHNESS, 0.50, pressed * 0.7);
	}
	if (tug_at.w > 0.0) {
		// La pente se lit sur la peau, pas d'un pixel à l'autre : de profil, elle se cassait en marches.
		const float STEP = 0.003;
		float high = tug_folds(whole);
		vec3 steep = vec3(tug_folds(whole + vec3(STEP, 0.0, 0.0)), tug_folds(whole + vec3(0.0, STEP, 0.0)), tug_folds(whole + vec3(0.0, 0.0, STEP)));
		steep = (steep - high) / STEP;
		steep *= min(1.0, 0.65 / max(length(steep), 1e-4));
		NORMAL = bump(VERTEX, NORMAL, whole, steep, 1.0);
		ALBEDO *= 1.0 - 0.25 * smoothstep(0.0, 0.012, -high);
	}
	// Les dérivées se lisent avant les branches.
	float bite_px = max(length(dFdx(whole)), length(dFdy(whole))); // mètres par pixel
	vec3 rim_x = dFdx(VERTEX), rim_y = dFdy(VERTEX);
	int bite_held;
	float bite_gone, bite_torn, bite_bed;
	vec2 bite_q;
	bool bite_hung = false;
	float bite_in = bite_edge(whole, normalize(whole_n), bite_held, bite_gone, bite_q, bite_torn, bite_bed);
	if (bite_held >= 0) {
		bite_in = bite_fringe(whole, bite_held, bite_q, bite_in, bite_px, bite_hung);
	}
	vec2 rim_run = clamp(vec2(dFdx(bite_in), dFdy(bite_in)), vec2(-1.5 * bite_px), vec2(1.5 * bite_px));
	if (bite_held >= 0) {
		// La paroi : un triangle que ses sommets ont descendu, avant que le bord peint ne l'atteigne. C'est de la chair
		// tranchée ; laissée en peau étirée, elle fait des éclats noirs.
		bool wall = bite_in <= 0.0 && bite_sunk > 0.006 && !bite_hung;
		float rim_slope = 0.0; // pente de la peau au bord : elle se relève, puis tombe
		// La lèvre : une peau épaisse, vue en tranche, ici et pas là. Partout, elle fait un ourlet.
		float lip_b = smoothstep(0.04, 0.20, noise_d(whole / (min(bite_ahead[bite_held].w, bite_wide[bite_held].x) * 0.85) + 83.0).x);
		mat3 rest_to_view = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX);
		vec3 away = bite_out[bite_held].xyz;
		vec3 up_out = rest_to_view * bite_posed(bite_held, away);
		if (bite_in <= 0.0 && !wall) {
			vec2 taken = vec2(1.0);
			float clump = 0.0;
			if (!bite_hung) {
				// Les mèches : un bruit mis bout à bout dans le sens du poil. Le bord de la tache y avance en pointes.
				const float WICK = 0.0065;
				vec3 comb_b = fur > 0.0 ? onward / max(length(onward), 1e-3) : vec3(0.0);
				for (int k = -2; k <= 2; k++) {
					clump += noise_d(whole / WICK + comb_b * float(k) * 0.9 + 63.0).x;
				}
				clump *= (fur > 0.0 ? 0.55 : 0.25) * (1.0 - smoothstep(0.5, 1.0, bite_px / (WICK * 1.4)));
				taken = bite_soak(whole, normalize(whole_n), bite_held, bite_in, clump);
			}
			// Brun au loin, bordeaux contre la plaie. Remplacer la teinte, pas l'assombrir : une raie claire multipliée
			// redevient du pelage brun, et ne dit rien.
			float lock_b = clamp(1.0 + 0.8 * strands + 0.4 * clump, 0.55, 1.25);
			float hair_b = clamp(0.85 + 0.9 * strands, 0.35, 1.15); // poil à poil, pas en plaques
			vec3 coat_b = mix(ALBEDO, (hair_brown + ALBEDO * 0.35) * lock_b, clamp(taken.y * hair_b * 0.72, 0.0, 1.0));
			coat_b = mix(coat_b, (hair_wet + ALBEDO * 0.04) * lock_b, taken.x * 0.94);
			ALBEDO = clamp(coat_b, vec3(0.003), vec3(0.9));
			ROUGHNESS = mix(ROUGHNESS, 0.50, max(taken.x, taken.y * 0.3) * 0.8);
			rim_slope = 0.45 * lip_b * smoothstep(-0.0060, -0.0010, bite_in);
			if (bite_hung && bite_sunk > 0.0) {
				// Une langue rabattue sur la paroi : sa maille est étirée, sa normale et son ombre sont celles de la chair.
				vec3 n_hung = rest_to_view * bite_posed(bite_held, bite_wall(bite_held, bite_q));
				NORMAL = normalize(mix(NORMAL, normalize(n_hung), smoothstep(0.0, 0.008, bite_sunk)));
				NORMAL = normalize(NORMAL + VIEW * max(0.0, 0.04 - dot(NORMAL, VIEW)));
				LIGHT_VERTEX = VERTEX + up_out * bite_sunk * 0.72;
			}
		} else {
			// Sous le liseré, la maille plonge déjà vers le fond : c'est la tranche du muscle, pas une chair à fleur de peau.
			float sunk_here = wall ? bite_sunk : max(bite_gone, bite_sunk * 0.8);
			vec3 floor_n = wall ? bite_wall(bite_held, bite_q) : bite_floor(bite_held, bite_q);
			// Là où la maille n'a pas suivi le creux, une pente peinte tourne le dos au soleil et fait un trou noir : on l'adoucit.
			float missed = wall ? 0.0 : smoothstep(0.004, 0.022, bite_gone - bite_sunk);
			floor_n = normalize(mix(floor_n, away, 0.55 * missed));
			vec3 p = whole - away * sunk_here;
			float least_b = min(bite_ahead[bite_held].w, bite_wide[bite_held].x);
			vec4 patchy = noise_d(p / 0.045 + 21.0);
			float shreds = noise_d(whole / 0.011 + 31.0).x * (1.0 - smoothstep(0.35, 0.9, bite_px / 0.011));
			// Deux nappes de muscle l'une sur l'autre, chacune en biais de l'os, à son angle. Un seul sens du bord au fond plisse
			// la paroi en rideau ; un sens qui tourne d'un pixel à l'autre enroule les fibres.
			vec3 f = bite_grain[bite_held].xyz;
			f = normalize(f - away * dot(f, away) + bite_ahead[bite_held].xyz * 0.001);
			vec3 f_side = cross(away, f);
			float sheet_at = clamp(bite_at[bite_held].w * 0.42, 0.005, 0.020) * (1.0 + 1.3 * noise_d(p / 0.070 + 57.0).x);
			float past_sheet = sunk_here - sheet_at;
			f = normalize(past_sheet < 0.0 ? f * 0.85 + f_side * 0.53 : f * 0.94 - f_side * 0.34);
			vec3 from = p - bite_at[bite_held].xyz;
			from += noise_d(p / 0.075 + 3.0).yzw * 0.0045 + noise_d(p / 0.019 + 8.0).yzw * 0.0008;
			float t_f = dot(from, f);
			vec3 c = from - f * t_f;
			vec4 belly_of = noise_d(c / 0.030 + f * t_f / 0.20 + 9.0) * (1.0 - smoothstep(0.35, 0.9, bite_px / 0.030)); // un muscle et son voisin
			vec4 bundle = noise_d(c / 0.0060 + f * t_f / 0.050 + 2.0) * (1.0 - smoothstep(0.35, 0.9, bite_px / 0.0060));
			vec4 thread_b = noise_d(c / 0.0020 + f * t_f / 0.022 + 5.0) * (1.0 - smoothstep(0.35, 0.9, bite_px / 0.0020));
			bundle *= mix(0.45, 1.15, smoothstep(-0.20, 0.20, patchy.y * 0.3 + belly_of.x)); // ici des faisceaux nets, là une coupe lisse
			float down_to = wall ? 0.30 : bite_gone / max(bite_at[bite_held].w, 0.001);
			// Sous les dents, le fond est sombre, même dans un creux de trois centimètres : c'est ce qui dit le creux de loin.
			float sink_k = max(smoothstep(0.008, 0.060, sunk_here), 0.85 * smoothstep(0.45, 1.0, down_to) * smoothstep(0.004, 0.018, sunk_here));

			vec3 meat = mix(meat_red, meat_dark, clamp(0.12 + 0.55 * sink_k + belly_of.x * 0.8, 0.0, 1.0));
			meat *= clamp(1.0 + bundle.x * 0.65 + thread_b.x * 0.45, 0.60, 1.22);
			// Entre deux muscles, entre deux nappes, une cloison pâle ; par places, l'aponévrose reste collée, en voile nacré.
			float seam = (1.0 - smoothstep(0.0, 0.040, abs(belly_of.x))) * smoothstep(0.0, 0.3, patchy.x);
			seam = max(seam, (1.0 - smoothstep(0.0003, 0.0014, abs(past_sheet))) * smoothstep(-0.15, 0.15, shreds + patchy.y * 0.2));
			seam *= 1.0 - smoothstep(0.35, 0.9, bite_px / 0.006);
			float shallow = 1.0 - smoothstep(0.003, 0.014, sunk_here);
			float veil = smoothstep(0.17 - 0.05 * shallow, 0.40, patchy.x + 0.22 * bundle.x + 0.15 * shreds);
			veil *= mix(0.14, 0.32, shallow);
			meat = mix(meat, fascia * (1.0 + thread_b.x * 0.5), max(seam * 0.18, veil));
			// La traction : des sillons qui filent vers le mangeur, sous les dents et le long de la lanière ; jamais sur la paroi.
			float pulled = (smoothstep(-0.1, 0.15, bite_torn) * 0.9 + 0.25) * (wall ? 0.0 : 1.0) * smoothstep(0.12, 0.40, bite_in / least_b);
			pulled *= smoothstep(-0.15, 0.20, patchy.z * 0.25) * (1.0 - smoothstep(0.35, 0.9, bite_px / 0.011));
			vec4 drag = noise_d(vec3(bite_q.x / 0.011, bite_q.y / 0.09, 4.0)) * step(0.001, bite_wide[bite_held].z);
			meat *= 1.0 + drag.x * 0.40 * pulled;
			// Le gras est une couche : sous la peau, d'épaisseur inégale ; par plaques, jamais en contour continu.
			float thick_fat = (0.6 + 1.9 * patchy.y + 1.2 * shreds) * min(0.0085, bite_at[bite_held].w * 0.13);
			float fat = (1.0 - smoothstep(thick_fat * 0.6, max(thick_fat, 0.001) + 0.003, sunk_here)) * smoothstep(0.0, 0.006, thick_fat);
			fat *= smoothstep(0.02, 0.24, noise_d(whole / 0.040 + 44.0).x + shreds * 0.30);
			meat = mix(meat, suet * (1.0 + bundle.x * 0.6 + thread_b.x * 0.4), fat * 0.38);
			// Le sang resté dans les creux : plus sombre, plus lisse.
			float pool_b = smoothstep(0.08, 0.34, -belly_of.x * 0.6 - bundle.x * 0.5 + sink_k * 0.10 - patchy.x * 0.3);
			meat = mix(meat, meat * 0.78, pool_b);
			// À l'os : une membrane sèche, du brun dans les creux, l'os par places ; un liseré de viande séchée au bord. Pour
			// le joueur, rouge veut dire qu'il reste à manger.
			float picked = smoothstep(-0.010, 0.030, bite_bed);
			// La viande reste accrochée à la paroi en langues inégales, jamais en liseré.
			float inward = wall ? picked * 0.1 - 0.1 : bite_bed / least_b * 1.3 + 0.05;
			float bare = smoothstep(0.16, 0.38, inward + 0.62 * patchy.x + 0.30 * belly_of.x + 0.14 * bundle.x) * picked;
			// Les côtes : la membrane tendue entre elles est à `web_at` sous la peau. Là où le creux n'y descend pas, la viande
			// reste par-dessus : elles en sortent à demi.
			vec4 cage_b = bite_rib[bite_held];
			vec4 cage_at = bite_rib_at[bite_held];
			float rib_thick = cage_b.w * 0.22; // demi-épaisseur : presque ronde, pour que la lumière tourne dessus
			float web_at = cage_at.y + rib_thick * 0.85;
			float caged = cage_b.w > 0.0 && !wall ? smoothstep(cage_at.y * 0.90, web_at + 0.002, bite_gone) * smoothstep(0.0, 0.010, bite_bed) : 0.0;
			bare = max(bare, caged);
			// Sans fibres : rayée le long de l'os, cette membrane se lisait comme de l'écorce.
			vec4 crust = noise_d(p / 0.021 + 61.0) * (1.0 - smoothstep(0.35, 0.9, bite_px / 0.021));
			float dregs = smoothstep(0.02, 0.34, patchy.y * 0.8 + crust.x * 0.6);
			vec3 dry = mix(dry_film, dry_dark, clamp(0.42 + 0.9 * patchy.x + 0.8 * crust.x, 0.0, 1.0));
			dry = mix(dry, blood_dry * 1.10, dregs * 0.35);
			dry *= 1.0 + 0.22 * shreds;
			// Des fibres restées collées à l'os : rares, en brins, dans le sens du muscle.
			float stuck = smoothstep(0.06, 0.24, bundle.x + 0.45 * thread_b.x + 0.15 * patchy.x);
			dry = mix(dry, mix(blood_dry, meat_dark, 0.5), stuck * 0.6);
			float sinew = smoothstep(0.10, 0.30, 0.3 * patchy.x - bundle.x - 0.35 * thread_b.x);
			dry = mix(dry, fascia * 0.50, sinew * 0.40);
			meat = mix(meat * mix(vec3(1.0), vec3(0.66, 0.66, 0.68), picked), dry, bare);
			pool_b *= 1.0 - bare;
			// Tout ce qui fonce le creux, ensemble et borné : au fond, la matière se lit encore.
			float nook = (1.0 - smoothstep(0.0, least_b * 0.45, bite_in)) * smoothstep(0.010, 0.040, sunk_here); // le pied des parois
			float gloom = 1.0 - 0.20 * nook;
			if (!wall) {
				gloom *= 1.0 - 0.24 * smoothstep(0.45, 1.0, down_to);
				gloom *= 1.0 - 0.10 * missed;
			}
			meat *= max(gloom, 0.64);
			// Jamais plus noir que la viande sombre elle-même : ses faisceaux se lisent jusqu'au fond.
			meat = max(meat, mix(meat_dark, dry_dark, bare) * clamp(0.85 + 0.55 * bundle.x + 0.5 * belly_of.x, 0.55, 1.2));

			vec3 grain_n = bundle.yzw * 0.15 + thread_b.yzw * 0.11;
			grain_n -= f * dot(grain_n, f) * 0.85; // une fibre est lisse dans sa longueur
			vec3 rough_n = grain_n + belly_of.yzw * 0.13;
			rough_n += cross(away, bite_ahead[bite_held].xyz) * drag.y * 0.15 * pulled;
			rough_n = mix(rough_n, crust.yzw * 0.20 + bundle.yzw * 0.10, bare * 0.85);
			rough_n -= floor_n * dot(rough_n, floor_n);
			vec3 n_rest = normalize(floor_n - rough_n);
			float rib_seen = 0.0;
			if (caged > 0.0) {
				// Des lames que le regard rencontre vraiment : à plat sur la peau, `x` d'une côte à l'autre, `y` la profondeur.
				vec3 across_b = cross(away, bite_ahead[bite_held].xyz);
				vec3 fall_by = bite_sag[bite_held].xyz;
				vec2 tip_by = vec2(2.0 * fall_by.x * bite_q.x + fall_by.z * bite_q.y, 2.0 * fall_by.y * bite_q.y + fall_by.z * bite_q.x);
				tip_by = clamp(tip_by, vec2(-1.2), vec2(1.2));
				vec3 skin_up = normalize(away + across_b * tip_by.x + bite_ahead[bite_held].xyz * tip_by.y);
				vec3 rib_up = cross(away, cage_b.xyz);
				rib_up *= rib_up.y < 0.0 ? -1.0 : 1.0;
				vec3 look_b = transpose(mat3(MODEL_MATRIX)) * (mat3(INV_VIEW_MATRIX) * VIEW);
				look_b = -normalize(bite_rested(bite_held, look_b));
				vec3 stand = whole - bite_at[bite_held].xyz;
				float pitch_b = cage_b.w;
				float high_b = dot(stand, rib_up);
				vec2 go_b = vec2(dot(look_b, cage_b.xyz) - RIB_SLANT * dot(look_b, rib_up), max(-dot(look_b, skin_up), 0.22));
				// D'où part le regard : la maille, à la profondeur qu'elle a vraiment.
				vec2 eye_b = vec2(cage_at.x + dot(stand, cage_b.xyz) - RIB_SLANT * high_b, bite_sunk);
				float to_rib = (cage_at.y + rib_thick - eye_b.y) / go_b.y;
				high_b += dot(look_b, rib_up) * to_rib;
				float u_b = eye_b.x + go_b.x * to_rib;
				u_b += pitch_b * 0.16 * sin(high_b / (pitch_b * 4.0)); // elles cintrent ensemble
				eye_b.x = u_b - go_b.x * to_rib;
				// Le bas et le haut des côtes s'enfoncent dans la chair.
				float ending = (1.0 - smoothstep(cage_at.z, cage_at.z + pitch_b * 1.5, high_b)) + smoothstep(cage_at.w - pitch_b * 1.5, cage_at.w, high_b);
				float floor_b = min(web_at, bite_gone);
				float t_rib = (floor_b - eye_b.y) / go_b.y;
				float near_rib = 1.0;
				float rib_rank = 0.0; // celle que le regard touche, ou la plus proche
				bool rib_met = false;
				vec2 rib_out = vec2(0.0, -1.0);
				float rib_toss = 0.5;
				for (int k = -1; k <= 2; k++) {
					int nth = int(floor(u_b / pitch_b)) + k;
					vec3 toss = hash3(ivec3(nth, 7, 3));
					float rank = (float(nth) + 0.24 * (toss.z - 0.5)) * pitch_b;
					if (rank < cage_span.y || rank > cage_span.z) {
						continue;
					}
					// Chacune a sa courbe, sa largeur et sa hauteur, et les garde d'un bout à l'autre : un tirage au pixel la coupe en
					// gouttes.
					float at_u = rank + pitch_b * 0.11 * sin(high_b / (pitch_b * 3.0) + toss.x * 6.2832);
					vec2 size_b = vec2(pitch_b * mix(0.24, 0.33, toss.y), rib_thick);
					float drowned = rib_thick * (0.40 * toss.x + 3.0 * ending);
					float aside_b = abs(u_b - at_u) / pitch_b;
					if (aside_b < near_rib) {
						near_rib = aside_b;
						rib_rank = rib_met ? rib_rank : rank;
					}
					vec2 start_b = (eye_b - vec2(at_u, cage_at.y + rib_thick + drowned)) / size_b;
					vec2 way_b = go_b / size_b;
					float aa = dot(way_b, way_b), bb = dot(start_b, way_b);
					float disc_b = bb * bb - aa * (dot(start_b, start_b) - 1.0);
					if (disc_b <= 0.0) {
						continue;
					}
					float t_hit = (-bb - sqrt(disc_b)) / aa;
					if (t_hit < t_rib) {
						t_rib = t_hit;
						rib_met = true;
						rib_rank = rank;
						rib_out = (start_b + way_b * t_hit) / size_b;
						rib_toss = toss.x;
					}
				}
				// Elle sort de la membrane en fondu, et s'y perd à ses deux bouts.
				rib_seen = rib_met ? smoothstep(0.0, 0.30, (floor_b - eye_b.y - go_b.y * t_rib) / rib_thick) : 0.0;
				float whole_rib = smoothstep(1.5, 2.3, bite_rib_run(bite_held, rib_rank) / pitch_b);
				// Une côte plus mince que trois pixels se fond dans la membrane au lieu de clignoter.
				float told_b = caged * (1.0 - smoothstep(0.10, 0.34, bite_px / pitch_b));
				rib_seen *= told_b * whole_rib;
				// La membrane : rosée au milieu, dans l'ombre des côtes contre elles.
				vec3 web = mix(dry_film, dry_dark, clamp(0.35 + 0.7 * patchy.x + 0.6 * crust.x, 0.0, 1.0)) * (1.0 + 0.5 * shreds);
				web = mix(web, mix(blood_dry, meat_dark, 0.6), 0.45 * dregs);
				web *= mix(1.0, mix(0.48, 1.0, smoothstep(0.25, 0.50, near_rib)), whole_rib);
				// L'os : ivoire rosé, sali partout ; certaines restent presque sous leur film. Le flanc est dans l'ombre du creux.
				vec2 out_b = normalize(rib_out);
				float crest = clamp(-out_b.y, 0.0, 1.0);
				vec3 rib_c = rib_bone * (1.0 + 0.30 * shreds + 0.30 * crust.x);
				float film_b = clamp(0.22 + 0.45 * rib_toss + 0.35 * patchy.y * 0.5 + 0.55 * crust.x + 0.30 * shreds + 0.45 * (1.0 - crest), 0.25, 0.95);
				rib_c = mix(rib_c, mix(dry_film, meat_dark, 0.45) * (1.0 + 0.6 * shreds), film_b);
				rib_c *= mix(0.38, 1.0, crest * crest);
				meat = mix(meat, web, told_b * 0.85);
				meat = mix(meat, rib_c, rib_seen);
				vec3 n_rib = normalize((cage_b.xyz - rib_up * RIB_SLANT) * out_b.x - skin_up * out_b.y + crust.yzw * 0.10);
				n_rest = normalize(mix(n_rest, n_rib, rib_seen));
			}
			// Le bord : par places la peau vue en tranche, d'épaisseur inégale, ou décollée avec une ombre dessous ; ailleurs, rien.
			float skin_cut = 0.0;
			if (!wall) {
				float cut_w = clamp(0.0015 + 0.0050 * lip_b + 0.0050 * shreds, 0.0010, 0.0085) * clamp(least_b / 0.050, 0.5, 1.4);
				skin_cut = 1.0 - smoothstep(cut_w * 0.70, cut_w, bite_in);
				skin_cut *= lip_b * (1.0 - 0.7 * smoothstep(0.7, 2.0, bite_px / cut_w));
				float gap_b = smoothstep(cut_w * 0.90, cut_w * 1.15, bite_in) * (1.0 - smoothstep(cut_w * 1.3, cut_w * 1.3 + 0.0060, bite_in));
				meat *= 1.0 - 0.50 * gap_b * smoothstep(-0.10, 0.25, patchy.w * 0.25 + shreds * 0.3);
				meat = mix(meat, dermis * (0.80 + 0.8 * shreds + 0.3 * thread_b.x), skin_cut * 0.66);
				pool_b *= 1.0 - skin_cut;
				rim_slope = -0.9 * lip_b * (1.0 - smoothstep(cut_w * 0.60, cut_w * 1.2, bite_in));
			}
			vec3 n_wound = normalize(rest_to_view * bite_posed(bite_held, n_rest));
			n_wound = normalize(n_wound + VIEW * max(0.0, 0.04 - dot(n_wound, VIEW)));
			if (open_most > 0.0) {
				// La vieille viande brunit ; la membrane, déjà sèche, garde sa teinte.
				meat *= mix(vec3(1.0), vec3(0.42, 0.66, 0.66), open_most * (1.0 - bare));
			}
			ALBEDO = clamp(meat, vec3(0.003), vec3(0.9));
			NORMAL = n_wound;
			ROUGHNESS = mix(mix(0.70 + 0.12 * patchy.x, 0.52, pool_b) + skin_cut * 0.12, 0.78, bare * (1.0 - 0.4 * rib_seen));
			// À l'ombre, le reflet du ciel bleuit la viande : il baisse au fond, sans s'éteindre, sinon le fond est un trou.
			SPECULAR = 0.25 * (1.0 - 0.60 * sink_k) * (wall ? 0.35 : 1.0);
			CLEARCOAT = 0.04 * pool_b * (1.0 - sink_k);
			CLEARCOAT_ROUGHNESS = 0.36;
			AO = 1.0 - 0.10 * nook;
			AO_LIGHT_AFFECT = 0.0;
			// Diffusée sous la surface, la lumière rend la viande lumineuse et noie les fibres.
			SSS_STRENGTH = 0.06;
			BACKLIGHT = vec3(0.0);
			EMISSION = vec3(0.0);
			// L'ombre se lit plus près de la peau que du fond : les parois éclairées se renvoient le jour. Rien n'est
			// ajouté, donc rien ne luit la nuit.
			LIGHT_VERTEX = VERTEX + up_out * max(bite_sunk, 0.0) * mix(mix(0.78, 0.95, missed), 0.90, bare);
		}
		rim_slope *= 1.0 - smoothstep(0.0008, 0.0030, bite_px);
		if (rim_slope != 0.0 && !bite_hung) {
			// Le même relief que `bump`, sur la distance au bord lue d'un pixel à l'autre.
			vec3 rim_a = cross(rim_y, NORMAL), rim_b = cross(NORMAL, rim_x);
			float rim_det = dot(rim_x, rim_a);
			vec3 rim_n = abs(rim_det) * NORMAL - sign(rim_det) * rim_slope * (rim_run.x * rim_a + rim_run.y * rim_b);
			if (dot(rim_n, rim_n) > 1e-24) {
				NORMAL = normalize(rim_n);
				NORMAL = normalize(NORMAL + VIEW * max(0.0, 0.04 - dot(NORMAL, VIEW)));
			}
		}
	}
