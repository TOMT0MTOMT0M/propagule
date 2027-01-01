// La plaie, peinte au pixel par-dessus la peau finie : à inclure à la fin de `fragment`, après `skin_pixel`.
// Couleur et normale partent de `whole`, la peau au repos d'avant les bouchées : les sommets ne portent que la forme.
// Du bord vers le fond : derme, gras et aponévrose, puis muscle en faisceaux. Chair froide : ni jet, ni coulure.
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
	int bite_held;
	float bite_gone, bite_torn, bite_bed;
	vec2 bite_q;
	float bite_in = bite_edge(whole, normalize(whole_n), bite_held, bite_gone, bite_q, bite_torn, bite_bed);
	if (bite_held >= 0) {
		// La paroi : un triangle que ses sommets ont descendu, avant que le bord peint ne l'atteigne. C'est de la chair
		// tranchée ; laissée en peau étirée, elle fait des éclats noirs.
		bool wall = bite_in <= 0.0 && bite_sunk > 0.006;
		if (bite_in <= 0.0 && !wall) {
			float wet = bite_halo(whole, normalize(whole_n), bite_held, bite_in);
			ALBEDO = mix(ALBEDO, ALBEDO * vec3(0.30, 0.17, 0.15) + blood_dry * 0.10, wet * 0.9);
			ROUGHNESS = mix(ROUGHNESS, 0.55, wet * 0.6);
		} else {
			float bite_px = max(length(dFdx(whole)), length(dFdy(whole)));
			vec3 away = bite_out[bite_held].xyz;
			float sunk_here = wall ? bite_sunk : bite_gone;
			vec3 floor_n = wall ? normalize(away + bite_ahead[bite_held].xyz * 0.01) : bite_floor(bite_held, bite_q);
			vec3 p = whole - away * sunk_here;
			// Les faisceaux suivent l'os. Un seul sens par bouchée : un sens qui tourne d'un pixel à l'autre les enroule.
			vec3 f = bite_grain[bite_held].xyz;
			vec3 from = p - bite_at[bite_held].xyz;
			from += noise_d(p / 0.075 + 3.0).yzw * 0.0030 + noise_d(p / 0.019 + 8.0).yzw * 0.0005;
			float t_f = dot(from, f);
			vec3 c = from - f * t_f;
			vec4 belly_of = noise_d(c / 0.030 + f * t_f / 0.30 + 9.0); // un muscle et son voisin
			vec4 bundle = noise_d(c / 0.0060 + f * t_f / 0.075 + 2.0) * (1.0 - smoothstep(0.35, 0.9, bite_px / 0.0060));
			vec4 thread_b = noise_d(c / 0.0020 + f * t_f / 0.030 + 5.0) * (1.0 - smoothstep(0.35, 0.9, bite_px / 0.0020));
			vec4 patchy = noise_d(p / 0.045 + 21.0);
			float shreds = noise_d(whole / 0.011 + 31.0).x;
			float down_to = wall ? 0.30 : bite_gone / max(bite_at[bite_held].w, 0.001);
			// Sous les dents, le fond est sombre, même dans un creux de trois centimètres : c'est ce qui dit le creux de loin.
			float sink_k = max(smoothstep(0.008, 0.060, sunk_here), 0.85 * smoothstep(0.45, 1.0, down_to) * smoothstep(0.004, 0.018, sunk_here));

			vec3 meat = mix(meat_red, meat_dark, clamp(0.15 + 0.50 * sink_k + belly_of.x * 0.9, 0.0, 1.0));
			meat *= 1.0 - 0.38 * smoothstep(0.45, 1.0, down_to) * (wall ? 0.0 : 1.0);
			meat *= max(1.0 + bundle.x * 0.70 + thread_b.x * 0.50, 0.62);
			// Entre deux muscles, une cloison pâle ; par places, l'aponévrose reste collée, en voile. Là où la lanière n'a
			// pris que la peau, elle couvre presque tout.
			float seam = (1.0 - smoothstep(0.0, 0.050, abs(belly_of.x))) * smoothstep(-0.25, 0.2, patchy.x);
			float shallow = 1.0 - smoothstep(0.003, 0.014, sunk_here);
			float veil = smoothstep(0.16 - 0.30 * shallow, 0.44 - 0.16 * shallow, patchy.x + 0.25 * bundle.x);
			veil *= mix(0.16, 0.50, shallow);
			meat = mix(meat, fascia * (1.0 + thread_b.x * 0.5), max(seam * 0.30, veil));
			// La traction : des sillons qui filent vers le mangeur, sous les dents et tout le long de la lanière.
			float pulled = smoothstep(-0.1, 0.15, bite_torn) * 0.9 + 0.25;
			vec4 drag = noise_d(vec3(bite_q.x / 0.011, bite_q.y / 0.16, 4.0)) * step(0.001, bite_wide[bite_held].z);
			meat *= 1.0 + drag.x * 0.55 * pulled;
			// Le bord : le derme tranché, mince, puis un peu de gras ; tous deux par places seulement.
			float some = smoothstep(-0.05, 0.22, patchy.y * 0.22 + shreds * 0.3);
			float skin_cut = (1.0 - smoothstep(0.0010, 0.0026, bite_in + shreds * 0.003)) * some;
			// Le gras est une couche : sous la peau, sur un centimètre, d'épaisseur inégale ; le muscle est dessous.
			float thick_fat = (0.9 + 1.9 * patchy.y + 1.2 * shreds) * min(0.0085, bite_at[bite_held].w * 0.13);
			float fat = (1.0 - smoothstep(thick_fat * 0.6, max(thick_fat, 0.001) + 0.003, sunk_here)) * smoothstep(0.0, 0.006, thick_fat);
			// Par plaques, jamais en contour continu.
			fat *= smoothstep(-0.10, 0.16, noise_d(whole / 0.055 + 44.0).x + shreds * 0.25);
			if (wall) {
				skin_cut = 0.0;
			}
			meat = mix(meat, suet * (1.0 + bundle.x * 0.6 + thread_b.x * 0.4), fat * 0.55);
			meat = mix(meat, dermis * (0.75 + 0.6 * shreds), skin_cut * 0.65);
			// Le sang resté dans les creux : plus sombre, plus lisse.
			float pool_b = smoothstep(0.08, 0.34, -belly_of.x * 0.6 - bundle.x * 0.5 + sink_k * 0.14 - patchy.x * 0.3) * (1.0 - skin_cut);
			meat = mix(meat, meat * 0.72, pool_b);
			// À l'os : une membrane sèche, du brun dans les creux, l'os par places ; un liseré de viande séchée au bord. Pour
			// le joueur, rouge veut dire qu'il reste à manger.
			float picked = smoothstep(-0.010, 0.030, bite_bed);
			float least_b = min(bite_ahead[bite_held].w, bite_wide[bite_held].x);
			// La viande reste accrochée à la paroi en langues inégales, jamais en liseré.
			float inward = wall ? picked * 0.1 - 0.1 : bite_bed / least_b * 1.3 + 0.05;
			float bare = smoothstep(0.16, 0.38, inward + 0.62 * patchy.x + 0.30 * belly_of.x + 0.14 * bundle.x) * picked;
			// Sans fibres : rayée le long de l'os, cette membrane se lisait comme de l'écorce.
			vec4 crust = noise_d(p / 0.021 + 61.0);
			float dregs = smoothstep(0.02, 0.34, patchy.y * 0.8 + crust.x * 0.6);
			vec3 dry = mix(dry_film, dry_dark, clamp(0.42 + 0.9 * patchy.x + 0.8 * crust.x, 0.0, 1.0));
			dry = mix(dry, blood_dry * 0.75, dregs * 0.35);
			dry *= 1.0 + 0.22 * shreds;
			// Des fibres restées collées à l'os : rares, en brins, dans le sens du muscle.
			float stuck = smoothstep(0.06, 0.24, bundle.x + 0.45 * thread_b.x + 0.15 * patchy.x);
			dry = mix(dry, mix(blood_dry, meat_dark, 0.5) * 0.9, stuck * 0.6);
			float sinew = smoothstep(0.10, 0.30, 0.3 * patchy.x - bundle.x - 0.35 * thread_b.x);
			dry = mix(dry, fascia * 0.62, sinew * 0.45);
			meat = mix(meat * mix(vec3(1.0), vec3(0.62, 0.66, 0.68), picked), dry, bare);
			pool_b *= 1.0 - bare;
			// Le pied des parois voit peu de ciel.
			float nook = (1.0 - smoothstep(0.0, least_b * 0.45, bite_in)) * smoothstep(0.010, 0.040, sunk_here);
			meat *= 1.0 - 0.25 * nook;
			// Le creux que la maille n'a pas pu suivre se lit en sombre.
			if (!wall) {
				meat *= 1.0 - 0.45 * smoothstep(0.004, 0.030, bite_gone - bite_sunk);
			}

			vec3 rough_n = bundle.yzw * 0.17 + thread_b.yzw * 0.13 + belly_of.yzw * 0.14;
			rough_n += cross(away, bite_ahead[bite_held].xyz) * drag.y * 0.22 * pulled;
			rough_n = mix(rough_n, crust.yzw * 0.20 + bundle.yzw * 0.10, bare * 0.85);
			rough_n -= floor_n * dot(rough_n, floor_n);
			vec3 n_wound = bite_posed(bite_held, normalize(floor_n - rough_n));
			n_wound = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * n_wound);
			n_wound = normalize(n_wound + VIEW * max(0.0, 0.04 - dot(n_wound, VIEW)));
			if (open_most > 0.0) {
				// La vieille viande brunit ; la membrane, déjà sèche, garde sa teinte.
				meat *= mix(vec3(1.0), vec3(0.42, 0.66, 0.66), open_most * (1.0 - bare));
			}
			ALBEDO = clamp(meat, vec3(0.003), vec3(0.9));
			NORMAL = n_wound;
			ROUGHNESS = mix(mix(0.60 + 0.12 * patchy.x, 0.40, pool_b) + skin_cut * 0.15, 0.78, bare);
			// À l'ombre, le reflet du ciel bleuit la viande : il s'éteint au fond.
			SPECULAR = 0.32 * (1.0 - 0.75 * sink_k);
			CLEARCOAT = (0.02 + 0.12 * pool_b) * (1.0 - sink_k);
			CLEARCOAT_ROUGHNESS = 0.32;
			AO = 1.0 - 0.10 * nook;
			AO_LIGHT_AFFECT = 0.0;
			SSS_STRENGTH = 0.20;
			BACKLIGHT = vec3(0.0);
			EMISSION = vec3(0.0);
			// L'ombre se lit plus près de la peau que du fond : les parois éclairées se renvoient le jour. Rien n'est
			// ajouté, donc rien ne luit la nuit.
			vec3 up_out = mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * bite_posed(bite_held, away);
			LIGHT_VERTEX = VERTEX + up_out * max(bite_sunk, 0.0) * mix(0.62, 0.90, bare);
		}
	}
