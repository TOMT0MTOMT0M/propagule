// La plaie, peinte au pixel par-dessus la peau finie : à inclure à la fin de `fragment`, après `skin_pixel`.
// Couleur et normale partent de `whole`, la peau au repos d'avant les bouchées : les sommets ne portent que la forme.
// Du bord vers le fond : derme pâle, gras et aponévrose, puis muscle en faisceaux. Chair froide : ni jet, ni coulure.
	int bite_held;
	float bite_gone;
	vec3 bite_lean;
	float bite_in = bite_edge(whole, bite_held, bite_gone, bite_lean);
	if (bite_held >= 0) {
		if (bite_in <= 0.0) {
			float wet = bite_halo(whole, bite_held, bite_in);
			ALBEDO = mix(ALBEDO, ALBEDO * vec3(0.40, 0.27, 0.24) + blood_dry * 0.10, wet * 0.85);
			ROUGHNESS = mix(ROUGHNESS, 0.50, wet * 0.7);
		} else {
			float bite_px = max(length(dFdx(whole)), length(dFdy(whole)));
			vec3 away = bite_out[bite_held].xyz;
			vec3 floor_n = normalize(away - bite_lean);
			vec3 p = whole - away * bite_gone;
			// Les faisceaux suivent l'os, avec de lentes ondes.
			vec3 bend = noise_d(p / 0.11 + 3.0).yzw;
			vec3 f = normalize(normalize(limb + vec3(0.0, 0.0, 1e-4)) + bend * 0.22);
			f = normalize(f - floor_n * dot(f, floor_n) * 0.8);
			float t_f = dot(p, f);
			vec3 c = p - f * t_f;
			vec4 belly_of = noise_d(c / 0.034 + f * t_f / 0.30 + 9.0); // un muscle et son voisin
			vec4 bundle = noise_d(c / 0.0075 + f * t_f / 0.075 + 2.0) * (1.0 - smoothstep(0.35, 0.9, bite_px / 0.0075));
			vec4 strand = noise_d(c / 0.0022 + f * t_f / 0.030 + 5.0) * (1.0 - smoothstep(0.35, 0.9, bite_px / 0.0022));
			vec4 patchy = noise_d(p / 0.045 + 21.0);
			float shreds = noise_d(whole / 0.011 + 31.0).x;
			float ground = clamp(bite_gone / max(bite_at[bite_held].w, 1e-3), 0.0, 1.0);

			vec3 meat = mix(meat_red, meat_dark, clamp(0.25 + 0.45 * ground + belly_of.x * 0.9, 0.0, 1.0));
			meat *= 1.0 + bundle.x * 0.75 + strand.x * 0.55;
			// Entre deux muscles, une cloison pâle ; par places, l'aponévrose reste collée, en voile.
			float seam = (1.0 - smoothstep(0.0, 0.055, abs(belly_of.x))) * smoothstep(-0.25, 0.2, patchy.x);
			float veil = smoothstep(0.10, 0.36, patchy.x + 0.25 * bundle.x) * 0.45;
			meat = mix(meat, fascia * (1.0 + strand.x * 0.5), max(seam * 0.60, veil));
			// Le bord : le derme tranché, puis un liseré de gras, tous deux irréguliers.
			float skin_cut = 1.0 - smoothstep(0.0025, 0.0045, bite_in + shreds * 0.004);
			float fat = (1.0 - smoothstep(0.006, 0.015, bite_in + shreds * 0.014)) * smoothstep(-0.30, 0.10, patchy.y * 0.3 + shreds);
			meat = mix(meat, suet * (1.0 + bundle.x * 0.4), fat * 0.75);
			meat = mix(meat, dermis, skin_cut * 0.8);
			// Le sang resté dans les creux : plus sombre, plus lisse.
			float pool_b = smoothstep(0.05, 0.30, -belly_of.x * 0.6 - bundle.x * 0.5 + ground * 0.18 - patchy.x * 0.3) * (1.0 - skin_cut);
			meat = mix(meat, meat * 0.42, pool_b);
			// Sous la lèvre de peau, l'ombre ; au fond du bol, moins de ciel.
			float lip_b = smoothstep(0.003, 0.007, bite_in) * (1.0 - smoothstep(0.007, 0.028, bite_in));
			meat *= 1.0 - 0.40 * lip_b;

			vec3 rough_n = bundle.yzw * 0.17 + strand.yzw * 0.13 + belly_of.yzw * 0.16;
			rough_n -= floor_n * dot(rough_n, floor_n);
			vec3 n_wound = bite_posed(bite_held, normalize(floor_n - rough_n));
			n_wound = normalize(mat3(VIEW_MATRIX) * mat3(MODEL_MATRIX) * n_wound);
			n_wound = normalize(n_wound + VIEW * max(0.0, 0.04 - dot(n_wound, VIEW)));
			ALBEDO = clamp(meat, vec3(0.003), vec3(0.9));
			NORMAL = n_wound;
			ROUGHNESS = mix(0.46 + 0.10 * patchy.x, 0.24, pool_b) + skin_cut * 0.15;
			SPECULAR = 0.45;
			CLEARCOAT = 0.25 + 0.35 * pool_b;
			CLEARCOAT_ROUGHNESS = 0.28;
			AO = (1.0 - 0.45 * lip_b) * (1.0 - 0.38 * ground);
			AO_LIGHT_AFFECT = 0.35;
			SSS_STRENGTH = 0.18;
			BACKLIGHT = vec3(0.0);
			EMISSION = vec3(0.0);
		}
	}
