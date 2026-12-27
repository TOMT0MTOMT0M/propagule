// Ombres des nuages : la lumière du soleil (lui seul) est atténuée là où un nuage passe, dans la fonction
// `light()` de chaque matière. Le ciel et les rebonds restent intacts, comme dehors. Le shader qui inclut
// ce fichier écrit `sun_at` (position monde) dans `fragment()`.
#ifndef LANDSCAPE_CLOUD_LIGHT
#define LANDSCAPE_CLOUD_LIGHT

#include "weather.gdshaderinc"
#include "tone.gdshaderinc"

varying vec3 sun_at;
// `light()` ne voit pas la sortie SPECULAR de la matière : elle passe par ici.
varying float sun_specular;

// Ce que lit chaque feuille du ciel de l'heure (`weather/open_sky.gd`) : gain et part de nuit. (1, 1, 1, 0) partout
// ailleurs que dans le monde ouvert : rien ne change.
global uniform vec4 leaf_sky;
// Éclat des taches de lune sous les arbres, 0 hors des bois et de jour.
global uniform float moon_gaps;
// Part de nuit où les feuilles perdent leur couleur et leur éclat, 0 jusqu'au crépuscule et partout ailleurs.
global uniform float leaf_dull;
// Le toit du gîte (`world/open_den.gd`) : centre x et z, rayon, hauteur du dessus. Rayon nul : aucun.
global uniform vec4 moon_roof;
// Déchirure du bord des taches de lune : 0, un bord rond et lisse.
global uniform float moon_torn;

// La couleur d'une feuille, la nuit : `greyed` de sa teinte en moins (la nuit, l'œil ne voit plus les couleurs), vers un
// gris chaud que l'air bleu rend neutre ; et d'autant plus sombre qu'elle est claire, selon `dimmed`.
vec3 night_limb(vec3 limb, float greyed, float dimmed) {
	float limb_luma = dot(limb, vec3(0.2126, 0.7152, 0.0722));
	vec3 limb_dull = mix(limb, limb_luma * vec3(1.607, 0.884, 0.362), greyed * leaf_dull);
	return limb_dull / (1.0 + dimmed * leaf_dull * max(limb_luma - 0.08, 0.0));
}

// La part du ciel qui traverse un limbe de couleur `limb`. De nuit, l'œil ne voit plus les couleurs et un feuillage
// clair ne ressort plus autant : sans cela, les fougères luisaient sur un sol noir.
vec3 leaf_glow(vec3 limb) {
	float limb_luma = dot(limb, vec3(0.2126, 0.7152, 0.0722));
	return mix(limb, vec3(limb_luma), 0.6 * leaf_sky.a) / (1.0 + 8.4 * leaf_sky.a * limb_luma) * vec3(0.055, 0.070, 0.095) * leaf_sky.rgb;
}

// `tone_noise`, à `gap_cells` cases par mètre, qui revient tous les 1 536 m, le pas de l'origine du monde ouvert : le
// même tirage que l'`open_noise` du sol et des arbres, pour que rochers et gîte portent les mêmes taches qu'eux.
float moon_noise(vec2 gap_at, float gap_cells, float gap_shift) {
	float gap_turn = round(gap_cells * 1536.0);
	vec2 gap_spot = gap_at * (gap_turn / 1536.0) + gap_shift;
	vec2 gap_base = floor(gap_spot);
	vec2 gap_in = gap_spot - gap_base;
	gap_in = gap_in * gap_in * (3.0 - 2.0 * gap_in);
	gap_base -= gap_turn * floor((gap_base + 0.5) / gap_turn);
	vec2 gap_next = gap_base + 1.0;
	gap_next -= gap_turn * step(gap_turn - 0.5, gap_next);
	return mix(mix(tone_hash(gap_base), tone_hash(vec2(gap_next.x, gap_base.y)), gap_in.x),
		mix(tone_hash(vec2(gap_base.x, gap_next.y)), tone_hash(gap_next), gap_in.x), gap_in.y);
}

// Un trou du feuillage au-dessus du point `at` (monde). Les couronnes dessinées sont plus pleines que les vraies :
// leur ombre ne laisse rien passer. Le biais est fixe : les taches ne courent pas au sol quand la lune tourne.
float moon_gap(vec3 at) {
	// Sous le toit du gîte, l'ombre vient des parois, pas des arbres.
	if (at.y < moon_roof.w && distance(at.xz, moon_roof.xy) < moon_roof.z) {
		return 0.0;
	}
	vec2 p = at.xz - vec2(0.60, 0.35) * at.y;
	float gap_sum = moon_noise(p, 1.0 / 2.2, 5.0) * 0.65 + moon_noise(p, 1.0 / 0.9, 17.0) * 0.35;
	// Des feuilles de 26 cm mordent le bord ; ailleurs, ce bruit ne changerait rien, on ne le lit pas. 0,53 et non 0,5 :
	// la part éclairée reste de 12 %.
	if (moon_torn > 0.0 && gap_sum > 0.56 && gap_sum < 0.85) {
		gap_sum += (moon_noise(p, 1.0 / 0.26, 29.0) - 0.53) * moon_torn;
	}
	return smoothstep(0.66, 0.73, gap_sum);
}

// Part gardée d'un éclat de lune rasant, au loin. De près, brins, feuilles et grains se cachent l'un l'autre ; de loin,
// la matière n'est plus qu'un plan lisse et brillait dix à trente fois plus que sa couleur : une rive blanche comme
// neige. `gleam_seen` : l'éclat, pour une lumière de 1 ; `gleam_half` : cosinus entre l'œil et la bissectrice, petit
// quand elle est basse et en face ; `gleam_high` : sinus de sa hauteur ; `gleam_away` : distance de l'œil (m). À 1 de
// jour, au crépuscule, à moins de 25 m, et sous une lune à plus de 40 degrés.
float glint_kept(float gleam_seen, float gleam_half, float gleam_high, float gleam_away) {
	float gleam_over = gleam_seen - 0.02;
	if (leaf_dull <= 0.0 || gleam_over <= 0.0) {
		return 1.0;
	}
	float gleam_part = leaf_dull * smoothstep(25.0, 70.0, gleam_away);
	gleam_part *= (1.0 - smoothstep(0.22, 0.36, gleam_half)) * (1.0 - smoothstep(0.45, 0.65, gleam_high));
	return mix(1.0, (0.02 + gleam_over / (1.0 + gleam_over / 0.03)) / gleam_seen, gleam_part);
}

// Part de soleil qui passe, au point `at`, pour une lumière venant de `toward` (monde).
float cloud_sun(vec3 at, vec3 toward, float time) {
	vec2 p = at.xz - toward.xz / max(toward.y, 0.15) * at.y - wx_wind.xz * time * 2.5;
	float n = tone_noise(p / 30.0) * 0.6 + tone_noise(p / 13.0 + 11.0) * 0.28 + tone_noise(p / 5.0 + 23.0) * 0.12;
	float cast_ = smoothstep(0.50, 0.60, n) * (1.0 - 0.6 * smoothstep(300.0, 1800.0, length(at.xz)));
	// Sous un ciel couvert, il n'y a plus d'ombre portée.
	return 1.0 - 0.72 * cast_ * (1.0 - smoothstep(0.1, 0.8, wx_cloud));
}
#endif
