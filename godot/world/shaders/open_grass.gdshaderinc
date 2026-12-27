// L'herbe du monde ouvert : ce que `open_shader.gd` ajoute à `landscape/shaders/grass.gdshader`, après
// les fonctions communes d'`open_ground.gdshaderinc` (`meadow`, la sécheresse, le couvert des arbres).
// Rien ici n'a de place qui dépende de l'origine : une touffe garde son sort à chaque recentrage.

// 0 : le brin se voit ; 1 : il passe sous le pixel, ses contrastes s'effacent dans la masse du pré.
varying float open_soft;

// L'herbe proche (`open_cover.gd`, `ROUND`) : début et fin (m) du passage du brin arrondi au brin ordinaire.
// Zéro (`--near-grass=off`) : l'herbe d'avant, ni courbe ni éclaircie.
uniform vec2 near_grass = vec2(0.0);
// Le corps du joueur, le même que pour les fougères (open_understory.gd) : croupe et rayon, tête et force.
global uniform vec4 clear_rump;
global uniform vec4 clear_head;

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

// Part gardée d'un brin haut de `high` sous un plafond `most` : entière bien en dessous, sans cassure.
float open_cap(float high, float most) {
	float over = high / most;
	over *= over;
	return inversesqrt(sqrt(1.0 + over * over));
}

// Part gardée de la hauteur d'un brin, pour que l'herbe ne barre pas la vue. Deux plafonds, sans trame ni saut :
// 1. un œil bas : aucun brin ne monte raide au-dessus de lui ; à quelques mètres, ou d'un œil haut, plus rien ;
// 2. entre l'œil et le corps du joueur : le brin s'arrête sous la ligne qui va de l'œil au bas du tronc. La place
//    éclaircie a la largeur du corps à l'écran (comme `clear_keep` des fougères) : elle s'amincit vers l'œil.
// `foot` : le pied, sur le sol ; `pick` : tirage du brin, pour que rien n'ait l'air tondu.
float open_spare(vec3 foot, vec3 eye, float away, float high, float pick) {
	float kept = open_cap(high, max(eye.y - foot.y, 0.15) + 0.10 + away * mix(0.35, 0.65, pick));
	vec2 way = 0.5 * (clear_rump.xz + clear_head.xz) - eye.xz;
	if (clear_head.w <= 0.0 || dot(way, way) < 1e-3) {
		return kept;
	}
	way = normalize(way);
	vec2 aside = vec2(-way.y, way.x);
	float girth = clear_rump.w;
	// Vu de dessus : profondeur, puis écart à l'axe du regard, ramené à un mètre de l'œil.
	float deep = dot(foot.xz - eye.xz, way);
	vec2 body = vec2(dot(clear_rump.xz - eye.xz, way), dot(clear_head.xz - eye.xz, way));
	float room = smoothstep(0.0, girth, min(body.x, body.y)) * smoothstep(0.05, 0.30, deep);
	if (room <= 0.0) {
		return kept;
	}
	body = max(body, vec2(1e-2));
	vec2 span = vec2(dot(clear_rump.xz - eye.xz, aside), dot(clear_head.xz - eye.xz, aside)) / body;
	float spot = dot(foot.xz - eye.xz, aside) / deep;
	// Vu de dos, croupe et tête se confondent : `blur` garde alors le milieu du corps au lieu de sauter d'un bout à l'autre.
	float blur = 0.6 * girth / (body.x + body.y);
	float along = span.y - span.x;
	float part = clamp(0.5 + (spot - 0.5 * (span.x + span.y)) * along / (along * along + blur * blur), 0.0, 1.0);
	float behind = 1.0 / mix(1.0 / body.x, 1.0 / body.y, part);
	float wide = girth / behind;
	float share = room * (1.0 - smoothstep(wide * 0.6, wide * 1.5, abs(spot - mix(span.x, span.y, part))));
	// Contre le corps, l'herbe reste : il est dedans, pas posé devant.
	share *= smoothstep(girth * 0.5, girth * 1.5, behind - deep) * min(1.0, clear_head.w * mix(1.18, 0.90, pick));
	float low = mix(clear_rump.y, clear_head.y, part) - 0.5 * girth;
	float line = max(mix(eye.y, low, clamp(deep / behind, 0.0, 1.0)) - foot.y, 0.6 * girth);
	return min(kept, mix(1.0, open_cap(high, line), share));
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
