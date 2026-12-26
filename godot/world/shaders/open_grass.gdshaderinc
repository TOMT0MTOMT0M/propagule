// L'herbe du monde ouvert : ce que `open_shader.gd` ajoute à `landscape/shaders/grass.gdshader`, après
// les fonctions communes d'`open_ground.gdshaderinc` (`meadow`, la sécheresse, le couvert des arbres).
// Rien ici n'a de place qui dépende de l'origine : une touffe garde son sort à chaque recentrage.

// 0 : le brin se voit ; 1 : il passe sous le pixel, ses contrastes s'effacent dans la masse du pré.
varying float open_soft;

// La couverture d'une touffe. `cover` : la part d'herbe du sol (`meadow`) ; `shore` : la côte. Les
// roseaux ne lisent pas le pré : ils suivent le marais, en bouquets serrés.
float open_cover(float cover, vec4 b, float over, vec4 shore, float reed) {
	if (reed > 0.5) {
		float marsh = smoothstep(0.35, 0.85, -open_lawn.w) * smoothstep(0.12, 0.40, over);
		if (marsh <= 0.0) {
			return 0.0;
		}
		float bunch = open_noise(open_spot, vec2(0.11), vec2(67.0), OPEN_STEP) * 0.65
				+ open_noise(open_spot, vec2(0.45), vec2(23.0), OPEN_STEP) * 0.35;
		cover = marsh * smoothstep(0.50, 0.62, bunch) * (1.0 - smoothstep(0.10, 0.28, length(b.xy)));
	}
	if (cover <= 0.0) {
		return 0.0;
	}
	// Le haut du sable, dont le bord ondule comme celui de la plage : des touffes de plus en plus rares.
	// Loin de la mer, `open_beach` rend zéro : ses trois bruits ne sont pas tirés.
	if (shore.w > 0.03) {
		cover *= 1.0 - open_beach(over, shore, open_grain(open_spot)).x;
	}
	return cover * (1.0 - textureLod(trunk_map, open_spot / OPEN_SHADE, 0.0).r);
}

// Le pied d'un brin prend la terre et le chaume de son pays, comme le sol qu'il touche.
vec3 open_foot(vec3 field, vec2 at) {
	vec3 earth = open_wide_read(earth_map, at).rgb;
	float straw = open_wide_read(cloak_map, at).y;
	vec3 dead = mix(vec3(0.120, 0.098, 0.064), vec3(0.235, 0.178, 0.100), smoothstep(0.25, 0.95, open_lawn.z));
	return mix(field * 0.8, mix(earth, dead, 0.7 * straw), 0.6);
}

// Devant l'objectif, l'herbe se courbe au ras du sol au lieu de se tramer : des brins courts, entiers.
// `lens` : début, fin (m), hauteur gardée ; `high` : la hauteur du brin. Rend sa part gardée.
float open_bow(float away, vec3 lens, float high) {
	return lens.y <= 0.0 ? 1.0 : mix(min(1.0, 2.4 * lens.z / max(high, 0.01)), 1.0, smoothstep(lens.x * 0.8, lens.y * 1.1, away));
}

// Un brin garde près de deux pixels à l'écran, même vu par la tranche : plus fin, l'anticrénelage temporel
// n'en garde en mouvement que des points. `side` : du milieu du brin à son bord ; `to_eye` : unitaire.
vec3 open_widen(vec3 local, vec3 side, vec3 to_eye, float pixel) {
	if (dot(side, side) < 1e-10) {
		return vec3(0.0);
	}
	vec3 axis = normalize(vec3(local.x, max(local.y, 0.0) + 0.05, local.z));
	vec3 across = cross(to_eye, axis);
	across /= max(length(across), 1e-3);
	float shown = dot(side, across);
	return across * ((shown < 0.0 ? -1.0 : 1.0) * max(abs(shown), pixel * 0.85) - shown);
}
