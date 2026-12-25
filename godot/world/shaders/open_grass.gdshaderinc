// L'herbe du monde ouvert : ce que `open_shader.gd` ajoute à `landscape/shaders/grass.gdshader`, après
// les fonctions communes d'`open_ground.gdshaderinc` (`meadow`, la sécheresse, le couvert des arbres).
// Rien ici n'a de place qui dépende de l'origine : une touffe garde son sort à chaque recentrage.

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
	cover *= 1.0 - open_beach(over, shore, open_grain(open_spot)).x;
	return cover * (1.0 - textureLod(trunk_map, open_spot / OPEN_SHADE, 0.0).r);
}
