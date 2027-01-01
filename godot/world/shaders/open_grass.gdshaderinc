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

#ifdef GRASS_COOKED
// Les touffes qui peuvent pousser, dressées par `grass_cook.gd` : une case par quart de tuile, des numéros de touffe
// à la suite, -1 au-delà. Puis ce que chaque numéro vaut : place dans la tuile, cosinus et sinus de son tour (fois sa
// taille), et ses quatre tirages ; une ligne par quart.
uniform sampler2D cook_atlas : filter_nearest, repeat_disable;
uniform sampler2D cook_tufts : filter_nearest, repeat_disable;
// Places d'une case, cases par ligne d'atlas, tuiles par côté de grille.
uniform ivec3 cook_grid;
// Première tuile du repère de Godot dans la grille du monde (`open_cover.gd`), plus assez de tours de grille pour que
// la somme ne soit jamais négative : le reste d'un nombre négatif n'est pas défini sur la carte. Tout ce qui range une
// tuile se compte donc après cette somme, sans signe (preuve : `grass_sort_check.gd::address`).
uniform ivec2 cook_shift;
uniform float cook_part;

// La touffe `n` du quart dont `o` est le coin. Faux si la liste est finie.
bool cook_tuft(int n, inout vec3 o, out mat3 turn, out vec4 rnd) {
	uvec2 part = uvec2(ivec2(round(o.xz / cook_part)) + cook_shift * 2);
	uvec2 tile = part >> 1u;
	ivec2 slot = ivec2(tile % uint(cook_grid.z));
	int quarter = int((part.y & 1u) * 2u + (part.x & 1u));
	int cell = (slot.y * cook_grid.z + slot.x) * 4 + quarter;
	int rank = int(texelFetch(cook_atlas, ivec2((cell % cook_grid.y) * cook_grid.x + n, cell / cook_grid.y), 0).r);
	turn = mat3(1.0);
	rnd = vec4(2.0);
	if (rank < 0) {
		return false;
	}
	vec4 told = texelFetch(cook_tufts, ivec2(rank * 2, quarter), 0);
	rnd = texelFetch(cook_tufts, ivec2(rank * 2 + 1, quarter), 0);
	turn = mat3(vec3(told.z, 0.0, -told.w), vec3(0.0, length(told.zw), 0.0), vec3(told.w, 0.0, told.z));
	o.xz = vec2((ivec2(tile) - cook_shift) * 2) * cook_part + told.xy;
	return true;
}
#endif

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

//# vertex
// Tout ce qui, dans une touffe, ne tient ni à l'œil, ni à l'heure, ni au temps qu'il fait. `vertex()` l'appelle ;
// `open_shader.gd` (`build_cook`) en tire le même texte pour un noyau de calcul, et refuse ce qui n'y a pas de sens :
// l'heure, la météo, la place de l'œil. Une règle de pousse ou de teinte qui vaut pour toute une touffe s'écrit ici.
struct OpenTuft {
	float cover; // part du sol que l'herbe couvre ici ; la touffe pousse si son premier tirage ne la dépasse pas
	float high; // hauteur du sol
	vec2 slope;
	float vigor;
	float tall; // taille de l'herbe du pays
	float dry; // 0 : pré gras, 1 : paille
	float clump; // teinte propre à la touffe
	float burnt; // plaques roussies
	vec3 foot; // la terre et le chaume au pied des brins
};

// Le pied d'un brin prend la terre et le chaume de son pays, comme le sol qu'il touche.
vec3 open_foot(vec2 at) {
	vec3 earth = open_wide_read(earth_map, at).rgb;
	float straw = open_wide_read(cloak_map, at).y;
	vec3 thatch = mix(vec3(0.120, 0.098, 0.064), vec3(0.235, 0.178, 0.100), smoothstep(0.25, 0.95, open_lawn.z));
	return mix(earth, thatch, 0.7 * straw);
}

// Les cartes au pied d'une touffe. Rend l'herbe du pays : à écrire dans `open_lawn`, et la place dans `open_spot`,
// avant d'appeler `open_tuft` (seul `vertex()` peut écrire ces deux-là).
vec4 open_tuft_maps(vec2 at, out vec4 a, out vec4 b, out vec4 shore) {
	vec2 uv = map_uv(at);
	a = open_lod_a(uv, 0.0);
	b = open_lod_b(uv, 0.0);
	shore = open_wide_read(coast_map, at);
	return open_parched(open_wide_read(lawn_map, at), shore, a.x - river_level(at.y));
}

// `rnd` : les quatre tirages de la touffe. `shade` : le couvert des arbres et le poids de cette lecture, qui
// dépend de l'œil et vient donc de l'appelant. La teinte d'une touffe qui ne pousse pas reste à zéro.
OpenTuft open_tuft(vec2 at, vec4 rnd, vec4 a, vec4 b, vec4 shore, vec2 shade) {
	OpenTuft tuft = OpenTuft(0.0, a.x, b.xy, 0.0, open_lawn.y, 0.0, 0.0, 0.0, vec3(0.0));
	tuft.vigor = 0.42 + 0.75 * max(a.y, 0.0) + 0.9 * (b.w - 0.4) + 0.35 * rnd.z;
	tuft.cover = open_cover(reed > 0.5 ? 0.0 : open_meadow(a, b, at.y, shade), b, a.x - river_level(at.y), shore, reed);
	if (rnd.x > tuft.cover) {
		return tuft;
	}
	tuft.dry = meadow_dry(a, b, at);
	tuft.clump = open_noise(at, vec2(1.9), vec2(11.0), OPEN_STEP);
	tuft.burnt = open_noise(at, vec2(0.19), vec2(53.0), OPEN_STEP);
	tuft.foot = open_foot(at);
	return tuft;
}
