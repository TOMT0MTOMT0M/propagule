// Peau, seconde moitié : le contenu de `fragment`, dont l'accolade reste dans le shader mince
// (`tools/film/corps_transparence.gd` y insère sa coupe). Un fichier à part et non un `#ifdef` de
// `skin_body` : Godot 4.8 n'inclut pas deux fois le même fichier, et ne le dit pas.
	vec3 geo_n = normalize(NORMAL);
#ifdef SKIN_BUILD
	float build_edge = 0.0;
	if (build_front < 1.5) {
		float order = baked.y + noise_d(rest / (build_span * 0.11)).x * 0.26 + noise_d(rest / (build_span * 0.04)).x * 0.04;
		if (UV.y < 0.0) {
			order = -UV.y; // rayon d'aile : de la racine vers le bout
		}
		float over = build_front - order;
		if (over < 0.0) {
			discard;
		}
		build_edge = 1.0 - smoothstep(0.0, 0.13, over);
	}
#endif
	float px = max(length(dFdx(rest)), length(dFdy(rest))); // mètres par pixel
	float pattern = baked.x, dorsal = baked.y, thin = baked.z, curve = baked.w;
	vec3 mirrored = vec3(abs(rest.x), rest.yz);
	vec3 grad = vec3(0.0);
	float lost = 0.0; // relief trop fin pour le pixel : il devient de la rugosité
	float crease = 0.0;

	// Domaine légèrement tordu, pour casser toute régularité.
	vec4 slow = noise_d(rest / (plate_size * 9.0));
	vec4 broad = noise_d(rest / (plate_size * 38.0) + 5.7);
	vec4 mid = noise_d(rest / (plate_size * 3.1) + 71.0);

	// 1. Plis.
	if (fold_depth > 0.0) {
		vec3 g;
		float h = fold_field(rest, g);
		float zone = 0.35 + 0.65 * smoothstep(-0.25, 0.3, broad.x) + 0.8 * thin * (1.0 - dorsal);
		grad += g * fold_depth * zone;
		crease += clamp(-h, 0.0, 1.0) * 0.75 * min(zone, 1.0);
	}

	if (knot.w > 0.01 && cuticle <= 0.0 && fur <= 0.0) {
		// Des plis fins en travers du membre, serrés contre l'articulation et rompus par endroits :
		// larges, réguliers et noirs, ils cerclaient la patte d'anneaux.
		vec3 axis = normalize(limb);
		float far = dot(rest - knot.xyz, axis);
		vec4 stray = noise_d(rest / (joint_reach * 0.4));
		float turn = far * 44.0 / (joint_reach * 5.0) * 4.2 + stray.x * 4.0;
		float broken = smoothstep(-0.25, 0.35, noise_d(rest / (joint_reach * 0.22) + 7.3).x);
		float seen = (1.0 - smoothstep(0.1, 0.5, px / (joint_reach * 0.12))) * broken * knot.w;
		grad += axis * cos(turn) * 0.4 * seen;
		crease += pow(0.5 - 0.5 * sin(turn), 4.0) * 0.3 * seen;
	}

	// Où va quoi sur un corps cuirassé : la coque, puis de petites écailles sur la tête, le bas des pattes et la
	// queue. Le reste est nu.
	float tiles = 1.0 - max(cuticle, fur);
	float shield = 0.0;
	float shield_seam = 0.0;
	float shield_tone = 0.0;
	float nude = 0.0; // peau nue d'un tatou : ventre, aines, haut des pattes
	float nude_low = 1.0; // 0 au bord de la coque, 1 sous le ventre
	float nude_groin = 0.0; // aines et aisselles
	float nude_wart = 0.0;
	if (armour > 0) {
		float width = armour == 1 ? dome.w : dome.w * 1.5;
		float ends = smoothstep(hull.x - width, hull.x, rest.z) * (1.0 - smoothstep(hull.y, hull.y + width, rest.z));
		float turn = abs(atan(rest.x, rest.y - hull.z));
		float rim = 1.0 - smoothstep(hull.w - 0.05, hull.w, turn);
		shield = ends * rim * smoothstep(0.35, 0.6, path.z);
		float scaly = smoothstep(naked.x, naked.x + width * 2.0, rest.z) * smoothstep(0.25, 0.45, dorsal);
		scaly = max(scaly, smoothstep(0.5, 0.8, path.w) * smoothstep(naked.y, naked.y * 1.25, path.y));
		float behind = 1.0 - smoothstep(hull.x - width * 2.0, hull.x - width, rest.z);
		tiles = max(scaly, behind) * (1.0 - shield);
		// Sous le pixel, un dessin net scintille en marche : il se fond dans sa valeur moyenne.
		float seen = cell_fade(px, dome.w * 0.5);
		if (shield > 0.0) {
			vec3 here = armour_at(rest, px);
			if (seen > 0.0) {
				float e = max(px, dome.w * 0.03);
				vec3 rise = vec3(armour_at(rest + vec3(e, 0.0, 0.0), px).x, armour_at(rest + vec3(0.0, e, 0.0), px).x,
						armour_at(rest + vec3(0.0, 0.0, e), px).x) - here.x;
				grad += clamp(rise / e, vec3(-1.4), vec3(1.4)) * shield * seen;
			}
			vec2 mean = vec2(here.y, 0.25);
			if (armour == 1) {
				// Les bandes, bien plus larges que les écailles, se lisent plus loin qu'elles : une onde douce.
				float along = (rest.z - bands.x) / (bands.y - bands.x);
				float inside = step(0.0, along) * step(along, 1.0);
				float wave = cos(TAU * along * bands.z) * cell_fade(px, (bands.y - bands.x) / bands.z * 0.4);
				mean = vec2(0.17 + 0.17 * inside * wave, 0.17);
			}
			shield_seam = mix(mean.x, here.y, seen) * shield;
			shield_tone = mix(mean.y, here.z, seen) * shield;
			lost += 0.12 * shield * (1.0 - seen);
		}
		// Le bord de la coque, une ligne nette.
		float lip = smoothstep(hull.w - 0.10, hull.w - 0.04, turn) * rim * ends * smoothstep(0.35, 0.6, path.z);
		shield_seam = max(shield_seam, lip * 0.7 * cell_fade(px, dome.x * 0.06));
		if (naked.z > 0.0 && behind > 0.0) {
			// La queue : des anneaux.
			float f = fract(path.x / naked.z);
			float ring_seen = cell_fade(px, naked.z * 0.12);
			float ring = mix(0.45, smoothstep(0.0, 0.10, f) * (1.0 - f), ring_seen);
			float gap = mix(0.07, 1.0 - smoothstep(0.02, 0.12, f), ring_seen);
			grad += normalize(onward + vec3(1e-6)) * (smoothstep(0.0, 0.05, f) * (1.0 - smoothstep(0.05, 0.14, f)) * 0.7 - 0.12)
					* behind * path.z * ring_seen;
			shield_seam = max(shield_seam, gap * behind * path.z * 0.8);
			shield_tone = max(shield_tone, ring * 0.3 * behind * path.z);
		}
		crease += shield_seam * 0.8;
		if (bare_row > 0.0) {
			nude = (1.0 - max(scaly, behind)) * (1.0 - shield);
		}
		if (nude > 0.0) {
			nude_low = smoothstep(hull.w, hull.w + 0.70, turn);
			nude_groin = 4.0 * path.z * path.w;
			float on_trunk = smoothstep(0.35, 0.75, path.z);
			// Des plis mous en travers du corps, plus serrés aux aines et aux aisselles.
			vec3 stretch = vec3(0.45, 0.45, 1.5) / (bare_row * 3.2);
			vec4 sag = noise_d(rest * stretch + slow.x * 0.6 + 53.0);
			float fold_line = exp(-sag.x * sag.x * 90.0);
			float fold_on = (0.35 + 0.65 * smoothstep(-0.20, 0.25, slow.x) + 0.9 * nude_groin)
					* nude * cell_fade(px, bare_row * 0.6);
			grad += 180.0 * sag.x * fold_line * sag.yzw * stretch * bare_row * 0.08 * fold_on;
			crease += fold_line * 0.26 * fold_on;
			// Un pli court au milieu du ventre, rompu par endroits.
			float aside = rest.x / (bare_row * 0.45);
			float seam_on = gauss(aside) * smoothstep(2.5, 3.0, turn) * on_trunk * smoothstep(-0.20, 0.20, mid.x + slow.x)
					* nude * cell_fade(px, bare_row * 0.5);
			grad.x += 0.53 * aside * seam_on;
			crease += 0.28 * seam_on;
			float wart_on = nude * on_trunk * cell_fade(px, bare_row * 0.24);
			if (wart_on > 0.0) {
				// Le tour du ventre, déroulé depuis son milieu.
				float around = (PI - turn) * sign(rest.x) * dome.x;
				vec2 place = vec2(around, rest.z) / bare_row + vec2(mid.x * 0.15, slow.x * 0.9);
				vec4 told = bare_warts(place, 0.34 + 0.9 * max(broad.x - mid.x * 0.4, 0.0));
				vec3 tour = normalize(vec3(hull.z - rest.y, rest.x, 0.0) + vec3(1e-6));
				grad += (tour * told.x + vec3(0.0, 0.0, told.y)) * wart_on;
				crease += told.w * 0.22 * wart_on;
				nude_wart = told.z * wart_on;
			}
			lost += 0.05 * (nude * on_trunk - wart_on);
		}
	}

	// 2. Plaques ou écailles.
	float border = 1.0; vec3 slope = vec3(0.0); vec3 to = vec3(0.0); vec3 rnd = vec3(0.5);
	// Plus petites sur la tête. Les deux tailles se mêlent par îlots à la nuque : une seule se calcule par pixel.
	float tile = plate_size;
	if (head_plates < 1.0 && nape.y > 0.0) {
		float head = (rest.z - nape.x) / nape.y + 0.10 * slow.x + 0.12 * mid.x;
		tile *= head > 0.0 ? head_plates : 1.0;
	}
	float seen_plates = 1.0 - smoothstep(0.22, 0.6, px / tile);
	float fade = seen_plates * tiles;
	float micro = tile / micro_ratio;
	float micro_fade = (1.0 - smoothstep(0.22, 0.6, px / micro)) * (1.0 - max(cuticle, fur));
	// Sous le pixel, les 27 cases ne se calculent plus : seuls le grain, le masque et l'irisation
	// lisent encore les écailles. Il ne reste d'elles qu'une rugosité moyenne.
	bool masked = face_mask > 0.0 && mouth.z > 0.0
			&& rest.z + mid.x * mouth.z * 0.35 > mouth.x - mouth.z * 1.55;
	if (cuticle < 1.0 && fur < 1.0 && (seen_plates > 0.0 || micro_fade > 0.0 || sheen > 0.0 || masked)) {
		cells((rest + slow.yzw * plate_size * 0.35) / tile, plate_jitter, border, slope, to, rnd);
	}
	float t = clamp(border / plate_edge, 0.0, 1.0);
	float belly_flat = mix(0.55, 1.0, smoothstep(0.2, 0.6, dorsal));
	float depth = plate_depth * belly_flat * (0.75 + 0.5 * rnd.x);
	grad += slope * depth * 2.0 * (1.0 - t) / plate_edge * fade;
	grad += (vec3(0.0, 0.0, -1.0) * plate_tilt + (rnd - 0.5) * plate_tilt * 0.9) * fade * belly_flat;
	float groove = pow(1.0 - t, 3.0);
	crease += groove * fade * clamp(plate_depth * 5.0, 0.0, 1.0);
	lost += depth * (1.0 - fade);

	// 3. Grain fin de l'épiderme.
	float micro_tone = 0.0;
	if (micro_fade > 0.0) {
		float mb; vec3 ms; vec3 mt; vec3 mr;
		cells(rest / micro + 19.0, 1.0, mb, ms, mt, mr);
		float m = clamp(mb / 0.3, 0.0, 1.0);
		grad += ms * micro_depth * 2.0 * (1.0 - m) / 0.3 * micro_fade * mix(1.0, 0.4, groove);
		crease += pow(1.0 - m, 3.0) * micro_fade * micro_depth * 1.6;
		micro_tone = (mr.y - 0.5) * micro_fade;
	}
	lost += micro_depth * (1.0 - micro_fade);

	// 4. Verrues ou tubercules : une cellule sur quelques-unes gonfle, avec un pore au sommet.
	float wart_top = 0.0;
	float wart_fade = cell_fade(px, wart_size);
	if (wart_depth > 0.0 && wart_fade > 0.0) {
		float wb; vec3 ws; vec3 wt; vec3 wr;
		cells(rest / wart_size + 3.0, 0.8, wb, ws, wt, wr);
		float on = step(1.0 - wart_density * smoothstep(0.25, 0.8, dorsal), wr.x);
		float radius = mix(0.25, 0.46, wr.y);
		float q = length(wt) / radius;
		if (q < 1.0 && on > 0.0) {
			float bell = 1.0 - q * q;
			grad += -4.0 * wart_depth * bell * wt / (radius * radius) * wart_fade;
			float pore = smoothstep(0.28, 0.05, q) * step(0.6, wr.z);
			crease += pore * 0.6 * wart_fade;
			wart_top = bell * wart_fade;
		}
	}

	// 4 bis. Poil couché : un bruit étiré dans le sens du poil, par échantillons mis bout à bout. Deux
	// tailles, le poil et la mèche ; chacune s'efface quand elle passe sous le pixel.
	float strands = 0.0;
	vec3 tongue = vec3(0.0); // d'où vient la teinte d'un poil : sa racine, plus ou moins loin derrière
	if (fur > 0.0) {
		vec3 skin_n = normalize(cross(dFdx(rest), dFdy(rest)));
		vec3 comb = onward - skin_n * dot(onward, skin_n);
		comb /= max(length(comb), 1e-3);
		float lock = clamp(path.x * 0.28, 0.0035, 0.014);
		float lock_seen = cell_fade(px, lock * 1.4);
		float hair_seen = cell_fade(px, 0.0045);
		vec3 lean = vec3(0.0);
		if (lock_seen > 0.0) {
			for (int k = -2; k <= 2; k++) {
				vec4 s = noise_d(rest / lock + comb * float(k) * 0.9);
				strands += s.x * 0.34 * lock_seen;
				lean += s.yzw * 0.09 * lock_seen;
			}
		}
		if (hair_seen > 0.0) {
			for (int k = -2; k <= 2; k++) {
				vec4 s = noise_d(rest / 0.0022 + comb * float(k) * 0.9 + 17.0);
				strands += s.x * 0.30 * hair_seen;
				lean += s.yzw * 0.06 * hair_seen;
			}
		}
		// Sur la face, un poil ras : il laisse lire l'arcade, la joue et la mâchoire.
		float face = 0.0;
		if (mouth.z > 0.0) {
			face = sculpted * smoothstep(mouth.x - mouth.z * 4.0, mouth.x - mouth.z * 1.5, rest.z);
		}
		strands *= 1.0 - 0.45 * face;
		tongue = comb * path.x * clamp(strands, -0.6, 0.6) * fur;
		grad += (lean - comb * dot(lean, comb)) * fur * (1.0 - 0.65 * face);
		crease += clamp(-strands, 0.0, 1.0) * 0.45 * fur;
	}

	// 5. Cuticule : arceaux du dos qui se recouvrent vers l'arrière, étuis des pattes, élytres.
	float membrane = 0.0;
	float cuff = 0.0;
	float shaded = 0.0; // bord arrière de la plaque
	float stamp = 0.0; // sa bande ou sa tache
	float scuff = 0.0; // éclat inégal
	float wing = 0.0; // élytres
	if (cuticle > 0.0) {
		vec4 cut = shell[own_bone], reach = span[own_bone];
		bool leg = cut.w == 0.0;
		float s = leg ? path.y : path.x;
		// Là où membre et tronc se partagent la peau, aucune coupure.
		float hold = smoothstep(0.55, 0.85, leg ? path.w : path.z);
		float len = reach.y - reach.x;
		float arcs = max(cut.x, 1.0);
		float pitch = max(abs(len) / arcs, 1e-4);
		float k = clamp(round((s - reach.x) / len * arcs), 0.0, arcs);
		float on = (k < 0.5 ? cut.y : (k > arcs - 0.5 ? cut.z : 1.0)) * hold;
		float ahead = s - mix(reach.x, reach.y, k / arcs);
		float wide = mix(reach.z, reach.w, k / arcs);
		vec3 axis = normalize(onward + vec3(1e-6));
		float d = abs(ahead) / wide;
		if (cut.w < 0.0) {
			// Un arceau monte à peine vers l'arrière, s'arrondit, et couvre le début du suivant.
			float seen = on * cell_fade(px, wide * 0.5);
			float back = -ahead / wide;
			membrane = smoothstep(-0.05, 0.10, back) * (1.0 - smoothstep(0.35, 0.8, back)) * seen;
			cuff = smoothstep(-0.8, -0.55, back) * (1.0 - smoothstep(-0.25, -0.05, back)) * seen;
			float lip = smoothstep(-0.5, 0.0, back) * (1.0 - smoothstep(0.0, 0.3, back));
			float swell = (1.0 - smoothstep(-0.5, 0.0, back)) * (1.0 - smoothstep(0.0, 0.5 * pitch, ahead));
			grad += axis * (1.3 * lip - 0.16 * swell * step(0.0, ahead)) * seen;
			shaded = (1.0 - smoothstep(0.0, 0.5 * pitch, ahead)) * step(0.0, ahead) * on;
		} else {
			// Un étui : il s'arrête, la peau souple et sombre passe en creux.
			float seen = on * cell_fade(px, wide);
			membrane = (1.0 - smoothstep(0.55, 0.85, d)) * seen;
			cuff = smoothstep(0.85, 1.0, d) * (1.0 - smoothstep(1.5, 1.9, d)) * seen;
			grad += axis * sign(ahead) * smoothstep(0.4, 0.7, d) * (1.0 - smoothstep(0.8, 1.1, d)) * 1.1 * seen;
			shaded = 0.6 * (1.0 - smoothstep(0.0, 0.35 * pitch, abs(ahead))) * on;
		}
		// 0 au milieu de la plaque, 1 à ses bords.
		float off = 1.0 - 2.0 * min(abs(ahead) / pitch, 0.5) + mid.x * 0.10;
		// Passé le bout de l'os, on est déjà au bord : la bande ne reprend pas. Une tache, elle, enjambe.
		float past = max(-(s - reach.x) / len, (s - reach.y) / len) * arcs;
		float inner = max(off, smoothstep(0.0, 0.08, past));
		float both = cut.y * cut.z * hold;
		float top = smoothstep(0.45, 0.7, dorsal);
		if (plate_mark == 1 || (leg && plate_mark == 3)) {
			stamp = (1.0 - smoothstep(0.30, 0.55, inner)) * both * (leg ? 0.7 : 1.0);
		} else if (plate_mark > 1 && !leg) {
			float side = plate_mark == 2 ? rest.x : abs(rest.x) - 0.55 * pitch;
			float round_off = length(vec2(off * 0.5, side / pitch)) + mid.x * 0.03;
			stamp = (1.0 - smoothstep(0.17, 0.25, round_off)) * both * top;
		}
		if (rest.z < elytra) {
			// Deux élytres : une suture droite au milieu du dos, du pronotum à la pointe, et des stries.
			float line = joint_reach * 0.045;
			float seam = 1.0 - smoothstep(0.3, 1.0, abs(rest.x) / line);
			seam *= smoothstep(0.4, 0.55, dorsal) * cell_fade(px, line) * smoothstep(0.55, 0.85, path.z);
			membrane = max(membrane, seam * 0.9);
			grad.x += sign(rest.x) * seam * 0.7;
			float stria = joint_reach * 0.30;
			float turn = fract(abs(rest.x) / stria) - 0.5;
			float groove_at = 1.0 - smoothstep(0.0, 0.20, abs(turn));
			groove_at *= smoothstep(0.45, 0.7, dorsal) * cell_fade(px, stria * 0.16) * smoothstep(0.55, 0.85, path.z);
			grad.x += sign(rest.x) * sign(turn) * groove_at * 0.13;
			crease += groove_at * 0.10;
			wing = smoothstep(0.55, 0.85, path.z);
		}
		if (rest.z < folium) {
			// Le dos d'une araignée : une file de losanges flous, inégaux.
			float lobe = 0.5 + 0.5 * cos(TAU * (rest.z / (joint_reach * 1.7) + broad.x * 0.35));
			float half_width = max(joint_reach * (0.26 + 0.60 * lobe + 0.45 * mid.x), 0.02 * joint_reach);
			stamp = (1.0 - smoothstep(0.35, 1.25, abs(rest.x) / half_width)) * smoothstep(0.55, 0.85, dorsal) * 0.8;
		}
		crease += membrane * 0.7;
		if (hatch > 0.0) {
			// Ponctuation : des piqûres éparses. Rayures : de fines lignes de niveau, étirées.
			float pit = joint_reach * 0.10;
			float pit_fade = cell_fade(px, pit * 0.4) * (1.0 - membrane);
			if (pit_fade > 0.0) {
				float pb; vec3 ps; vec3 pt; vec3 pr;
				cells(rest / pit + 7.0, 0.9, pb, ps, pt, pr);
				float q = length(pt) / mix(0.12, 0.24, pr.y);
				if (q < 1.0 && pr.x > 0.35) {
					grad += pt / max(length(pt), 1e-4) * q * (1.0 - q) * 2.6 * hatch * pit_fade;
					crease += (1.0 - q) * 0.16 * hatch * pit_fade;
				}
			}
			vec3 brush = vec3(3.1, 2.3, 0.35) / (joint_reach * 0.5);
			vec4 mark_at = noise_d(rest * brush + slow.x * 0.8);
			float scratch = (1.0 - smoothstep(0.0, 0.035, abs(mark_at.x))) * smoothstep(0.0, 0.3, mid.x + broad.x);
			scratch *= cell_fade(px, joint_reach * 0.02) * hatch;
			grad += mark_at.yzw * sign(mark_at.x) * 0.05 * scratch;
			scuff = scratch * 0.18 + (broad.x * 0.34 + mid.x * 0.26 + smoothstep(0.05, 0.3, slow.x) * 0.16) * hatch;
		}
		if (cuticle_grain > 0.0) {
			float fine = joint_reach * 0.045;
			float grain_fade = cell_fade(px, fine);
			grad += noise_d(rest / fine).yzw * cuticle_grain * (1.0 - membrane) * grain_fade;
			lost += cuticle_grain * 0.3 * (1.0 - grain_fade);
		}
	}

	// Motif : valeur au centre de l'écaille, retrouvée par les dérivées écran.
	vec3 rx = dFdx(rest), ry = dFdy(rest);
	vec2 dp = vec2(dFdx(pattern), dFdy(pattern)), dd = vec2(dFdx(dorsal), dFdy(dorsal));
	float xx = dot(rx, rx), yy = dot(ry, ry), xy = dot(rx, ry);
	vec3 off = to * tile * mosaic * fade + tongue;
	vec2 rhs = vec2(dot(off, rx), dot(off, ry));
	vec2 st = vec2(yy * rhs.x - xy * rhs.y, xx * rhs.y - xy * rhs.x) / max(xx * yy - xy * xy, 1e-20);
	float pat = pattern - clamp(dot(st, dp), -0.35, 0.35) + mid.x * 0.10 + (rnd.y - 0.5) * 0.22 * mosaic * fade;
	float dor = dorsal - clamp(dot(st, dd), -0.2, 0.2) + slow.x * 0.10;
	// Un poil ne se teint pas à la règle : le bord d'une tache suit les mèches, en langues.
	pat += strands * 0.20 * fur;
	dor += strands * 0.07 * fur;

	float mark = smoothstep(mark_level - mark_soft, mark_level + mark_soft, pat);
	float edge_rim = gauss((pat - mark_level + mark_soft * 1.6) / (mark_soft * 1.8 + 0.03));
	float belly = 1.0 - smoothstep(belly_level - belly_soft, belly_level + belly_soft, dor);
	if (bare_row > 0.0) {
		belly *= 1.0 - shield; // la coque garde sa couleur jusqu'à son bord
	}
	vec3 col = color_base * (1.0 + broad.x * mottle * 1.4 + mid.x * mottle);
	col = mix(col, color_edge, edge_rim * edge_amount * (1.0 - belly));
	col = mix(col, color_mark * (1.0 + slow.x * mottle), mark * mark_amount * (1.0 - belly * 0.75));
	col = mix(col, color_belly * (1.0 + slow.x * mottle * 0.6), belly * mix(1.0, 0.55, mark * mark_amount));
	float spot = smoothstep(0.30, 0.42, mid.x) * freckles;
	col = mix(col, color_edge, spot * (0.4 + 0.6 * belly));
	if (flush_zone > 0.0) {
		// Gorge et bande au bas des flancs, au bord bruité ; dos plus dense, bouts sombres.
		float level = dor + broad.x * 0.12 + mid.x * 0.07;
		float flank = gauss((level - belly_level - 0.13) / 0.15) * smoothstep(-0.35, 0.25, broad.x + mid.x);
		// Une patte ou un mât croise la même hauteur que le flanc : la touche vive n'y monte pas.
		flank *= 1.0 - smoothstep(0.2, 0.5, thin);
		float throat = 0.0;
		if (mouth.z > 0.0) {
			throat = smoothstep(mouth.x - mouth.z * 3.2, mouth.x - mouth.z * 1.7, rest.z + mid.x * mouth.z * 0.4)
					* (1.0 - smoothstep(0.32, 0.62, level));
			// Ni sur un mât d'œil, qui monte au-dessus de la gueule.
			throat *= 1.0 - smoothstep(0.35, 0.8, (rest.y - mouth.y) / mouth.z);
		}
		float vivid = clamp(max(flank * 0.25, throat), 0.0, 1.0) * flush_zone;
		col = mix(col, color_flush * (1.0 + slow.x * 0.35), vivid * (1.0 - mark * mark_amount * 0.45));
		float back = smoothstep(0.62, 0.92, level) * flush_zone;
		col *= mix(vec3(1.0), col / max(max(col.r, max(col.g, col.b)), 1e-4) * 0.45 + 0.55, back * 0.6);
		float tips = smoothstep(0.55, 0.9, thin + mid.x * 0.15) * (1.0 - throat) * flush_zone;
		col = mix(col, color_edge, tips * 0.45);
	}
	// La contre-ombre : le dos, face au ciel, est plus sombre.
	col *= 1.0 - back_shade * smoothstep(0.48, 0.95, dor + broad.x * 0.10);
	col *= 1.0 + (rnd.z - 0.5) * 0.30 * fade + micro_tone * 0.22;
	col *= mix(vec3(1.0), vec3(1.10, 1.02, 0.92), wart_top * 0.8);
	col *= 1.0 + clamp(strands, -0.6, 0.6) * 0.55 * fur;

	if (armour > 0) {
		// La coque, un ton plus sombre que la peau nue ; l'écaille usée plus claire, le sillon plus sombre.
		col *= mix(1.0, 0.80, shield);
		col *= 1.0 + shield_tone * 0.30;
		col = mix(col, color_edge, shield_seam * 0.45);
		if (nude > 0.0) {
			// Grisâtre ici, jaunâtre là, plus foncée vers la coque et dans les aines ; la verrue, plus rose.
			vec4 blot = noise_d(rest / (bare_row * 6.5) + 23.0);
			float ashen = smoothstep(0.02, 0.30, blot.x + mid.x * 0.25);
			float sallow = smoothstep(0.02, 0.30, slow.x * 0.3 - blot.x);
			vec3 bare_col = mix(col, dot(col, vec3(0.25, 0.65, 0.10)) * vec3(0.88, 0.84, 0.82), ashen * 0.55);
			bare_col *= mix(vec3(1.0), vec3(1.06, 0.98, 0.74), sallow * 0.7);
			bare_col *= mix(0.56, 1.0, nude_low) * (1.0 - 0.22 * nude_groin);
			bare_col *= mix(vec3(1.0), vec3(1.14, 0.93, 0.84), nude_wart * 0.8);
			col = mix(col, bare_col, nude);
		}
	}
	if (cuticle > 0.0) {
		// Le dos plus sombre que les flancs, le bord arrière plus sombre que le milieu de la plaque.
		col *= mix(1.22, 0.74, smoothstep(0.25, 0.85, dorsal + slow.x * 0.12));
		col = mix(col, color_mark * (1.0 + mid.x * 0.4), stamp * 0.8);
		col *= 1.0 - 0.42 * shaded;
		// Les élytres plus sombres que le pronotum.
		col *= 1.0 - 0.42 * wing;
		col = mix(col, color_cuff, cuff * 0.6);
		col = mix(col, color_edge * 0.45, membrane);
	}

	// Sang sous les tissus fins et les zones claires.
	float flush = (thin * thin * 0.28 + belly * 0.12) * (1.0 - fur); // jamais à travers un poil
	col = mix(col, col * (0.6 + blood * 1.3), flush * scatter);

	if (face_mask > 0.0 && mouth.z > 0.0) {
		float front = smoothstep(mouth.x - mouth.z * 1.55, mouth.x - mouth.z * 1.15, rest.z + mid.x * mouth.z * 0.35);
		col = mix(col, mask_color * (1.0 + slow.x * 0.35) * (1.0 - groove * 0.35), front * face_mask);
	}
	if (innards > 0.0) {
		vec4 gut = noise_d(mirrored / (plate_size * 17.0) + 31.0);
		vec4 gut2 = noise_d(mirrored / (plate_size * 8.0) + 13.0 + gut.x);
		float window = (1.0 - smoothstep(0.45, 0.75, dorsal)) * smoothstep(0.1, 0.5, thin + 0.25);
		float mass = smoothstep(0.02, 0.22, gut.x) * window * innards;
		col = mix(col, vec3(0.10, 0.015, 0.035), mass * 0.8);
		col = mix(col, vec3(0.05, 0.06, 0.12), smoothstep(0.045, 0.0, abs(gut2.x)) * window * innards * 0.75);
	}
	if (scars > 0.0) {
		vec3 q = rest / scar_size;
		vec4 bend = noise_d(q * 0.8 + 19.0);
		vec4 cut = noise_d(q * vec3(3.2, 0.9, 1.1) + bend.x * 1.6 + 7.0);
		float where = smoothstep(0.10, 0.25, noise_d(q * 0.55 + 43.0).x);
		float scar = smoothstep(0.034, 0.008, abs(cut.x)) * where * scars * smoothstep(0.2, 0.4, dorsal);
		col = mix(col, vec3(0.42, 0.29, 0.27) * (1.0 + mid.x * 0.4), scar * 0.8);
		grad += cut.yzw * sign(cut.x) * vec3(3.2, 0.9, 1.1) / scar_size * scar * 0.004;
	}
	float crust = 0.0;
	float spore = 0.0;
	if (lichen > 0.0) {
		vec4 a = noise_d(rest / lichen_size);
		vec4 b = noise_d(rest / (lichen_size * 0.28) + 9.0);
		vec4 c = noise_d(rest / (lichen_size * 0.09) + 3.0);
		float zone = smoothstep(0.52, 0.86, dorsal + a.x * 0.35) * lichen;
		crust = smoothstep(0.02, 0.10, a.x * 0.8 + b.x * 0.5 + zone - 0.72) * step(0.05, zone);
		vec3 growth = mix(lichen_dark, lichen_color, smoothstep(-0.25, 0.3, b.x + c.x * 0.7));
		growth = mix(growth, lichen_color * 1.7, smoothstep(0.22, 0.38, c.x) * 0.6);
		col = mix(col, growth, crust);
		spore = smoothstep(0.30, 0.44, c.x) * crust * lichen_glow;
		grad += (b.yzw / (lichen_size * 0.28) * 0.006 + c.yzw / (lichen_size * 0.09) * 0.003) * lichen_size * crust * 3.0;
	}
	float lamp = 0.0;
	if (glow > 0.0) {
		float band = smoothstep(0.24, 0.36, dorsal) * (1.0 - smoothstep(0.56, 0.72, dorsal));
		float body_only = mouth.z > 0.0 ? 1.0 - smoothstep(mouth.x - mouth.z * 2.0, mouth.x - mouth.z * 1.5, rest.z) : 1.0;
		// Trop loin pour un point par pixel : il reste la lueur moyenne du flanc, sans les points.
		float lamp_fade = cell_fade(px, glow_size);
		float spark = 0.04;
		float pulse = 0.65;
		if (lamp_fade > 0.0) {
			float gb; vec3 gs; vec3 gt; vec3 gr;
			cells(mirrored / glow_size + 27.0, 0.75, gb, gs, gt, gr);
			float dot_size = mix(0.16, 0.34, gr.y);
			float point = (1.0 - smoothstep(dot_size * 0.55, dot_size, length(gt))) * step(0.45, gr.x);
			spark = mix(spark, point, lamp_fade);
			pulse += 0.35 * sin(TIME * 1.3 + rest.z * 5.0 + gr.z * 2.0) * lamp_fade;
		}
		lamp = spark * band * body_only;
		col = mix(col, glow_color * 0.7, lamp);
		lamp *= glow * pulse;
	}

	// Bouche, narines, tour des yeux.
	float shade = 0.0;
	float lip_wet = 0.0;
	float gullet = 0.0; // fond de la gueule ouverte
	if (siphon.w > 0.0) {
		// Fente verticale aux lèvres plissées, cernée de clair : ni narines ni gueule.
		vec3 at = (rest - siphon.xyz) / siphon.w;
		// Seulement le bout : en remontant sur les côtés, le clair ferait un chanfrein.
		float deep = 1.0 - smoothstep(0.45, 0.75, -at.z);
		float tall = at.y / 1.2;
		float spindle = sqrt(max(1.0 - tall * tall, 0.0)) * deep;
		float side = abs(at.x) + 0.04 * sin(at.y * 7.0);
		float wave = at.y * 19.0 + side * 5.0 + sign(at.x) * 1.6;
		float pleat = sin(wave);
		// Deux lèvres claires, côtelées, au bord festonné.
		float wide = (0.47 + 0.11 * pleat) * spindle;
		float inside = step(0.001, spindle);
		float pale = (1.0 - smoothstep(wide - 0.05, wide + 0.04, side)) * inside;
		float rim = (1.0 - smoothstep(0.04, 0.16, abs(side - wide - 0.11))) * smoothstep(0.0, 0.3, spindle);
		col = mix(col, color_edge * 0.3, rim * 0.95);
		// Lèvres sombres, à peine éclaircies : un bout pâle se lisait comme un museau blanc.
		col = mix(col, col * 0.58 * (1.0 + mid.x * 0.25), pale);
		float gape = (0.11 + 0.10 * max(pleat, 0.0)) * spindle;
		float cut = (1.0 - smoothstep(gape, gape + 0.04, side)) * inside;
		float fold = smoothstep(0.25, 0.85, -pleat) * pale;
		shade = max(shade, max(cut, fold * 0.85));
		grad.x += sign(at.x) * (cut - 0.6 * rim) * 1.3;
		grad.y += cos(wave) * pale * 0.9;
		crease *= 1.0 - pale * 0.7;
		lip_wet = max(lip_wet, max(cut, pale * 0.4));
	}
	if (mouth.z > 0.0 && siphon.w <= 0.0) {
		float back = mouth.x - rest.z;
		float run = clamp(back / mouth.z, 0.0, 1.0);
		// Une tête sculptée a sa fente (`slit_height`) : on ne fait que la foncer, sans l'onde qui lui donnait
		// la moue, et rien devant la lèvre, où pend une trompe ou un bec.
		float line = slit_height(back) + mouth.z * (0.06 * sin(run * 4.5) * (1.0 - sculpted) + 0.012 * mid.x);
		float w = mouth.z * 0.022;
		float d = (rest.y - line) / w;
		float open = 1.0 - smoothstep(0.86, 1.0, back / mouth.z);
		open *= mix(1.0, smoothstep(-lip_ahead, 0.15 - lip_ahead, back / mouth.z), sculpted);
		float cut = exp(-d * d) * open;
		grad.y += 2.0 * d * cut * 1.1;
		float lip = gauss((abs(d) - 2.6) * 0.7071) * open;
		grad.y += -sign(d) * (abs(d) - 2.6) * lip * 0.35;
		shade = max(shade, cut * mix(1.0, 0.5, sculpted));
		lip_wet = max(lip_wet, exp(-d * d * 0.12) * open * mix(1.0, 0.4, sculpted * fur));
		// Les lèvres d'une bête à poil sont nues et sombres.
		col = mix(col, vec3(0.030, 0.024, 0.022), exp(-d * d * 0.05) * open * sculpted * fur * 0.7);
		if (jaw.x > 0.0) {
			// L'intérieur, là où la gueule s'ouvre : sombre et humide.
			float gap = (rest.y - line) / (mouth.z * 0.07);
			// La fente peinte se prolonge devant le museau : l'intérieur, non.
			float ahead = smoothstep(-0.3, -0.05, back / mouth.z);
			float inside = exp(-gap * gap) * open * ahead * clamp(jaw.x * 6.0, 0.0, 1.0);
			shade = max(shade, inside);
			lip_wet = max(lip_wet, inside);
			gullet = inside;
		}
	}
	if (muzzle.w > 0.0) {
		// La truffe, nue, sombre, un peu humide.
		float off = length((rest - muzzle.xyz) * vec3(0.75, 1.0, 1.0)) / muzzle.w;
		// Nue au bout, puis le poil ras y revient sans bord.
		float nose = 1.0 - smoothstep(0.35, 1.25, off + mid.x * 0.30);
		col = mix(col, (col * 0.10 + vec3(0.016, 0.012, 0.011)) * (1.0 + mid.x * 0.3), nose);
		lip_wet = max(lip_wet, nose * 0.35);
	}
	if (nostril.w > 0.0) {
		vec3 v = (mirrored - nostril.xyz) / nostril.w * vec3(1.0, 1.35, 0.8);
		float q = length(v);
		vec3 dir = v / max(q, 1e-4) * vec3(sign(rest.x), 1.0, 1.0);
		float pit = 1.0 - smoothstep(0.55, 1.0, q);
		float ring = gauss((q - 1.45) * 2.6);
		grad += dir * (2.2 * pit * q - (q - 1.45) * ring * 1.6);
		shade = max(shade, pit);
		lip_wet = max(lip_wet, ring * 0.6);
	}
	if (orbit_count > 0) {
		// L'œil le plus proche, en rayons de cet œil : chacun a son orbite.
		float q = 1e6;
		vec3 from_eye = vec3(0.0, 1.0, 0.0);
		int own_eye = 0;
		for (int i = 0; i < orbit_count; i++) {
			vec3 d = rest - orbits[i].xyz;
			float at = length(d) / orbits[i].w;
			if (at < q) {
				q = at;
				from_eye = d;
				own_eye = i;
			}
		}
		// Le cerne et son bord mouillé sont ceux d'un œil ouvert : clos, il ne reste que la peau.
		float shut = lid_up[own_eye].w;
		float ring = (1.0 - smoothstep(1.02, 1.22, q)) * (1.0 - shut);
		float halo = 1.0 - smoothstep(1.1, 2.4, q);
		// Rides concentriques autour de l'orbite.
		vec3 dir = normalize(from_eye);
		grad += dir * sin(q * 21.0 + mid.x * 5.0) * 0.30 * halo * smoothstep(1.12, 1.3, q) * (1.0 - shut);
		col = mix(col, color_edge * 1.3, halo * mix(0.30, 0.16, shut));
		// Un cerne, pas un anneau noir : paupière close, on ne doit pas lire un cercle.
		shade = max(shade, ring * mix(0.30, 0.16, fur));
		// Seul le bord même de la paupière est mouillé, et lisse : un vernis sur les écailles faisait du verre brisé.
		lip_wet = max(lip_wet, (1.0 - smoothstep(1.00, 1.08, q)) * (1.0 - shut) * 0.18);
		grad *= 1.0 - 0.75 * ring;
		if (shut > 0.0 && q < 1.5) {
			vec3 up = lid_up[own_eye].xyz;
			float x = dot(dir, cross(up, lid_out[own_eye]));
			float y = dot(dir, up);
			// Les deux bords là où ils en sont ; clos, ils n'en font plus qu'un.
			float above = y - mix(lid_open.y * lid_arch(x), lid_seam(x), shut);
			float under = y - mix(-lid_open.z * lid_arch(x), lid_seam(x), shut);
			float from = above > 0.0 ? above : (under < 0.0 ? under : min(-above, under));
			float front = smoothstep(0.1, 0.4, dot(dir, lid_out[own_eye])) * smoothstep(0.3, 0.8, shut);
			float fine = max(0.05, px / orbits[own_eye].w);
			// La ligne s'affine et s'efface vers ses deux coins ; au-dessus, un seul pli, léger.
			float lash = gauss(from / fine) * (1.0 - smoothstep(0.55, 0.86, abs(x))) * front;
			float fold_at = (from - 0.36) / max(0.06, fine);
			float fold = exp(-fold_at * fold_at) * (1.0 - smoothstep(0.35, 0.80, abs(x))) * front;
			grad += up * (from / fine * lash * 0.9 + fold_at * fold * 0.35);
			shade = max(shade, lash * 0.92);
			crease += fold * 0.35;
		}
	}

#ifdef SKIN_BUILD
	if (build_reveal < 1.0) {
		// Peau encore sans pigment hors des foyers.
		float near = 1e6;
		for (int i = 0; i < 5; i++) {
			near = min(near, distance(rest, build_foci[i]));
		}
		near += (noise_d(rest / (build_span * 0.05) + 3.0).x * 0.09 + mid.x * 0.02) * build_span;
		float spread = smoothstep(-0.03, 0.03, build_reveal * build_span * 0.62 - near);
		vec3 bare = mix(vec3(0.40, 0.20, 0.17), vec3(0.55, 0.36, 0.30), clamp(pattern + slow.x, 0.0, 1.0) * 0.6);
		col = mix(bare, col, spread);
		lamp *= spread;
		spore *= spread;
	}
#endif
	crease = clamp(crease, 0.0, 1.0);
	float hollow = clamp((0.5 - curve) * 1.6, 0.0, 1.0);
	vec3 deep = col * mix(vec3(0.38), blood * 0.55, 0.25 * scatter);
	col = mix(col, deep, crease * 0.66);
	col = mix(col, color_edge * 0.35, shade * 0.92);
	col = mix(col, blood * 0.07, gullet * 0.85);

	// Poussière dans les creux et sur le dos, boue sèche sur les membres.
	float dirt = 0.0;
	if (dust > 0.0) {
		float up = smoothstep(0.55, 0.95, dorsal);
		dirt = dust * clamp(up * (0.45 + broad.x * 1.3) + crease * 0.45 + slow.x * 0.35 + membrane * 1.5, 0.0, 1.0);
		float splash = height + mud_height * (broad.x * 0.8 + slow.x * 0.35);
		float mud = 1.0 - smoothstep(mud_height * 0.62, mud_height, splash);
		dirt = max(dirt, mud * step(0.001, mud_height) * (0.80 + 0.35 * mid.x) * (1.0 - 0.35 * crease));
		dirt = clamp(dirt, 0.0, 0.95) * (1.0 - lip_wet);
		col = mix(col, dust_color * (1.0 + slow.x * 0.5 + micro_tone * 0.3) * (1.0 - crease * 0.35), dirt);
	}

	// Un rayon d'aile est un tube très fin : le motif du corps s'y répéterait en pointillé. Il
	// s'efface sur le premier tiers, puis le rayon reste uni, à peine plus clair vers le bout.
	float plain = ray.x * smoothstep(0.02, 0.33, ray.y / max(ray.x, 1e-3));
	if (plain > 0.0) {
		col = mix(col, color_base * mix(0.62, 0.85, ray.y / max(ray.x, 1e-3)), plain);
		grad *= 1.0 - 0.85 * plain;
		lamp *= 1.0 - plain;
	}

	// Eau : film continu, plus épais dans les creux, et gouttes.
	float film = wetness * smoothstep(-0.45, 0.25, broad.x + hollow * 0.4 + 0.15);
	film = max(film, lip_wet * 0.75);
	float under = smoothstep(-0.02, 0.10, depth_under);
	// Le dos sèche d'abord, par grandes plaques ; le ventre, les plis et les creux en dernier.
	float upward = smoothstep(-0.5, 0.8, (mat3(INV_VIEW_MATRIX) * geo_n).y);
	float dries = mix(dorsal, upward, 0.55) - crease * 0.3 - hollow * 0.15;
	float soaked = smoothstep(-0.02, 0.09, soak - dries * 0.92 + broad.x * 0.10 + slow.x * 0.03)
			* smoothstep(0.02, 0.12, soak) * (1.0 - under);
	// L'eau tient par nappes : lisses là où elle reste, satinées autour.
	float pool = smoothstep(-0.12, 0.16, mid.x + broad.x * 0.6 + hollow * 0.2);
	film = max(film, soaked * (1.0 - dirt * 0.6));
	float bead = 0.0;
	vec3 bead_grad = vec3(0.0);
	// Trempée, toute peau porte des gouttes ; elles restent un peu après le film.
	// Un pelage boit l'eau : ni goutte posée, ni filet, ni vernis, seulement des mèches sombres et collées.
	float damp = smoothstep(0.0, 0.3, soak - dorsal * 0.45) * (1.0 - under) * (1.0 - fur);
	float bead_at = bead_size > 0.0 ? bead_size : plate_size * 0.9;
	float bead_fade = bead_size > 0.0 || damp > 0.0 ? cell_fade(px, bead_at) : 0.0;
	if (bead_size <= 0.0) {
		bead_fade *= damp;
	}
	if (bead_fade > 0.0) {
		float bb; vec3 bs; vec3 bt; vec3 br;
		cells(rest / bead_at + 47.0, 0.9, bb, bs, bt, br);
		float radius = mix(0.12, 0.44, br.y * br.y);
		float q = length(bt) / radius;
		if (q < 1.0 && br.x > 0.45) {
			bead = smoothstep(1.0, 0.85, q) * bead_fade;
			bead_grad = -bt / radius * 1.1 / sqrt(max(1.0 - q * q * 0.75, 0.1));
		}
	}
	// Ruissellement : de fins filets qui descendent les flancs.
	float run = 0.0;
	float run_fade = cell_fade(px, 0.03) * (1.0 - fur);
	if (soaked > 0.01 && run_fade > 0.0) {
		float line = noise_d(vec3(rest.x * 30.0, rest.y * 5.0 + TIME * 0.35, rest.z * 30.0)).x;
		run = smoothstep(0.075, 0.015, abs(line - 0.08)) * soaked * run_fade
				* smoothstep(0.2, 0.45, dorsal) * (1.0 - smoothstep(0.8, 0.98, dorsal));
	}
	// L'eau noie le grain : le reflet s'élargit en plages au lieu de pétiller.
	grad *= 1.0 - max(film * 0.35, soaked * (0.4 + 0.3 * pool)) * (1.0 - fur);
	vec3 n = bump(VERTEX, geo_n, rest, mix(grad, bead_grad, bead), unit_scale);
	// Un pixel ne regarde jamais l'envers de la peau.
	n = normalize(n + VIEW * max(0.0, 0.04 - dot(n, VIEW)));

#ifdef SKIN_BUILD
	col = mix(col, vec3(0.78, 0.50, 0.42), build_edge * build_edge * 0.9);
	film = max(film, build_edge);
	lost *= 1.0 - build_edge;
#endif
	float rough = dry_roughness + micro_tone * 0.10 + slow.x * 0.12 + crease * 0.12 - wart_top * 0.05;
	rough = mix(max(rough + scuff, min(rough, 0.17)), 0.75, membrane);
	rough = mix(rough, 0.95, dirt);
	film *= 1.0 - crust;
	rough = mix(rough, 0.92, crust);
	rough = mix(rough, 0.20 + 0.10 * abs(slow.x), film);
	rough = mix(rough, 0.05, bead);
	rough = sqrt(rough * rough + lost * lost * 0.35 * (1.0 - film * 0.5));

	col *= mix(1.0, 0.72, film * (1.0 - soaked)); // une surface mouillée est plus sombre
	col *= mix(1.0, 0.8, bead);
	// Trempée, la peau perd la moitié de sa clarté et sa couleur se sature.
	float grey = dot(col, vec3(0.25, 0.65, 0.10));
	col = mix(col, max(mix(vec3(grey), col, mix(1.35, 1.12, fur)), vec3(0.0)) * 0.5, soaked);
	rough = mix(rough, mix(0.30, 0.15, pool) + 0.04 * abs(mid.x), soaked * (1.0 - crust));
	rough = mix(rough, 0.08, run);
	rough = mix(rough, max(rough, 0.48), fur);
	// Sous l'eau, l'absorption écrase tout : on relève la peau sans la faire luire.
	col = mix(col, col * 1.35 + vec3(0.003, 0.006, 0.006), under);
	if (sheen > 0.0) {
		float facing = clamp(dot(n, VIEW), 0.0, 1.0);
		vec3 film_tint = 0.5 + 0.5 * cos(6.2832 * (facing * 0.9 + rnd.x * 0.18 + vec3(0.62, 0.36, 0.10)));
		col = mix(col, col * (0.55 + film_tint * 1.1), sheen * t * (1.0 - belly * 0.6));
	}

	ALBEDO = clamp(col, vec3(0.003), vec3(0.9));
	// Le ciel dans l'eau : une large plage claire sur le contour du dessus, éteinte la nuit.
	float water_on = max(max(soaked * (0.45 + 0.55 * pool), bead), run) * (1.0 - crust) * (1.0 - 0.75 * fur);
	vec3 mirror = vec3(0.0);
	if (water_on > 0.0) {
		// Normale presque lisse : à 6 m le reflet doit tenir en une plage, pas en grains.
		vec3 wn = normalize(mat3(INV_VIEW_MATRIX) * normalize(mix(geo_n, n, 0.35)));
		vec3 wv = normalize(mat3(INV_VIEW_MATRIX) * VIEW);
		float sky = smoothstep(-0.05, 0.75, reflect(-wv, wn).y);
		float fresnel = 0.03 + pow(1.0 - clamp(dot(wn, wv), 0.0, 1.0), 3.0) * 0.9;
		float crown = pow(clamp(wn.y, 0.0, 1.0), 6.0) * pool * soaked * 0.025;
		mirror = vec3(0.50, 0.60, 0.74) * (sky * fresnel * 0.55 + crown) * water_on * (1.0 - 0.95 * night);
	}
	if (water_on > 0.0) {
		// Le mouillé brille : une lueur douce là où l'eau renvoie le haut du ciel, jamais une plaque.
		vec3 gn = normalize(mat3(INV_VIEW_MATRIX) * n);
		float up = reflect(-normalize(mat3(INV_VIEW_MATRIX) * VIEW), gn).y;
		mirror += vec3(0.80, 0.88, 1.0) * smoothstep(0.62, 1.0, up) * mix(0.55, 1.0, pool)
				* water_on * 0.09 * (1.0 - 0.95 * night);
	}
	float rim = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
	EMISSION = glow_color * lamp + vec3(0.55, 0.85, 0.30) * spore + mirror
			+ (col * 0.22 + vec3(0.025, 0.085, 0.085) * rim) * under * (1.0 - 0.85 * night);
	NORMAL = n;
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	SPECULAR = mix(0.42, 0.55 - 0.15 * soaked + 0.2 * soaked * pool, film) * (1.0 - crease * 0.6) * (1.0 - shade * 0.7)
			* (1.0 - 0.6 * fur); // un poil est mat
	// Le vernis suit la forme lisse du corps : trempé, il donne le grand reflet du soleil.
	CLEARCOAT = film * mix(0.7, 0.15 + 0.55 * pool, soaked) * (1.0 - fur);
	CLEARCOAT_ROUGHNESS = mix(0.12, 0.18, soaked);
	AO = (1.0 - crease * 0.45) * (1.0 - hollow * 0.35) * (1.0 - shade * 0.7);
	AO_LIGHT_AFFECT = 0.45;
	SSS_STRENGTH = scatter * (0.45 + 0.55 * thin) * (1.0 - dirt) * (1.0 - fur);
	BACKLIGHT = blood * (col + 0.06) * translucency * thin * thin * (1.0 - dirt) * 0.7;
