// Le verre « Membrane » : une colonie de vésicules épaisses, posée sur le monde.
//
// Une seule copie de l'écran par CanvasLayer (hint_screen_texture), avec sa chaîne de
// mipmaps : le flou est une lecture dans un niveau réduit, lissée en quatre prises.
// Aucun élément ne calcule son propre flou ; un rectangle par groupe de vésicules voisines
// (`glass_body.gd`), et l'écran n'est lu que sous le verre.
//
// GLASS_LEVEL est remplacé par `membrane.gd` pour compiler les trois niveaux de qualité :
// 2 complet, 1 allégé (ni dispersion ni éclat), 0 minimal (voile uni, aucune copie d'écran).
shader_type canvas_item;
render_mode unshaded;

#define GLASS_LEVEL 2

const int MAX_SHAPES = 16;

#if GLASS_LEVEL > 0
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
#endif

// Vésicules, en pixels de l'interface : centre et demi-taille ;
// puis rayon des coins, focus (0 à 1), liquide (0 à 1, négatif : aucun), renflement.
uniform int shape_count = 0;
uniform vec4 shapes[MAX_SHAPES];
uniform vec4 traits[MAX_SHAPES];

uniform float merge = 20.0; // portée de la fusion entre voisines
uniform float bevel = 26.0; // largeur du bord qui fait lentille
uniform float bend = 58.0; // déviation au bord extrême
uniform float blur = 1.3; // niveau de mipmap au centre : presque limpide
uniform float milk = 0.05; // voile blanc de base
uniform float shade = 0.11; // ombre portée, large et à peine visible
uniform vec3 liquid : source_color = vec3(1.0, 0.72, 0.30);

// Communs à toute l'interface.
uniform float clock = 0.0;
uniform float life = 1.0; // ondulation du contour ; 0 si les animations sont réduites
uniform float light_angle = -2.2; // d'où vient la lumière, en radians
uniform float solidity : hint_range(0.0, 1.0) = 0.0; // option « réduire la transparence »
uniform float reading_luma = 0.61; // clarté minimale derrière une encre sombre
uniform float night_luma = 0.28; // clarté maximale derrière une encre claire
uniform vec2 probe = vec2(0.5); // centre de la colonie, en coordonnées d'écran
uniform float dispersion = 0.05;
// Verre sombre : forcé (1), ou de lui-même quand il n'y a presque rien à réfracter.
uniform float dark : hint_range(0.0, 1.0) = 0.0;
// Le même que dans `ink.gdshader` : 1 encre claire, 0 encre sombre, -1 le shader choisit.
uniform float held = -1.0;

const vec3 WHITE = vec3(1.0, 0.994, 0.975);
const vec3 INK = vec3(0.10, 0.12, 0.11);
const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);
// Clarté du fond où l'encre bascule, et sous laquelle il n'y a plus rien à réfracter (ink.gdshader).
const float TURN = 0.50;
const float HOLLOW = 0.06;
// Part du détail du fond (trou de ciel, brin d'herbe) dans le voile qui protège le texte.
const float DETAIL = 0.75;

varying vec2 local;

void vertex() {
	local = VERTEX;
}

// Galet : rectangle très arrondi dont les côtés sont eux-mêmes légèrement bombés.
float pebble(vec2 p, vec2 size, vec4 trait, out vec2 normal) {
	vec2 u = clamp(p / size, -1.0, 1.0);
	// Un grand panneau se bombe à peine : sinon ses bords paraissent pincés.
	float swollen = trait.w * (1.0 - 0.75 * smoothstep(140.0, 230.0, size.x));
	vec2 q = abs(p) - size - swollen * (1.0 - u.yx * u.yx) + trait.x;
	vec2 side = vec2(p.x < 0.0 ? -1.0 : 1.0, p.y < 0.0 ? -1.0 : 1.0);
	if (q.x > 0.0 && q.y > 0.0) {
		float reach = length(q);
		normal = q / reach * side;
		return reach - trait.x;
	}
	normal = q.x > q.y ? vec2(side.x, 0.0) : vec2(0.0, side.y);
	return max(q.x, q.y) - trait.x;
}

#if GLASS_LEVEL > 0
// B-spline cubique en quatre lectures bilinéaires : aucun carré visible dans le flou.
vec3 soft_read(vec2 uv, float lod, vec2 px) {
	vec2 texel = px * exp2(lod);
	vec2 at = uv / texel - 0.5;
	vec2 f = fract(at);
	at -= f;
	vec2 f2 = f * f;
	vec2 f3 = f2 * f;
	vec2 g = 1.0 - f;
	vec2 w0 = g * g * g / 6.0;
	vec2 w1 = (4.0 - 6.0 * f2 + 3.0 * f3) / 6.0;
	vec2 w3 = f3 / 6.0;
	vec2 low = w0 + w1;
	vec2 high = 1.0 - low;
	vec2 a = (at - 0.5 + w1 / low) * texel;
	vec2 b = (at + 1.5 + w3 / high) * texel;
	vec3 top = textureLod(screen, a, lod).rgb * low.x
			+ textureLod(screen, vec2(b.x, a.y), lod).rgb * high.x;
	vec3 bottom = textureLod(screen, vec2(a.x, b.y), lod).rgb * low.x
			+ textureLod(screen, b, lod).rgb * high.x;
	return top * low.y + bottom * high.y;
}
#endif

void fragment() {
	float scale = 1.0 / max(length(vec2(dFdx(local.x), dFdy(local.x))), 1e-4);

	// Union douce des vésicules : distance, pente et focus se mélangent dans les cols.
	float d = 1e5;
	vec2 n = vec2(0.0, 1.0);
	float glow = 0.0;
	float closest = 1e5;
	int owner = 0;
	for (int i = 0; i < shape_count; i++) {
		vec2 normal;
		float next = pebble(local - shapes[i].xy, shapes[i].zw, traits[i], normal);
		if (next < closest) {
			closest = next;
			owner = i;
		}
		float h = max(merge - abs(d - next), 0.0) / merge;
		float share = next < d ? 1.0 - 0.5 * h : 0.5 * h;
		d = min(d, next) - h * h * merge * 0.25;
		n = mix(n, normal, share);
		glow = mix(glow, traits[i].y, share);
	}
	// `n` n'est pas normalisée : elle s'annule au milieu d'un col, où le verre est plat.
	// Ondulation lente, d'un pixel environ, presque nulle sur les grands panneaux.
	float wide = shape_count > 0 ? smoothstep(140.0, 230.0, shapes[owner].z) : 0.0;
	d += life * 1.1 * (1.0 - 0.85 * wide) * sin(local.x * 0.021 + clock * 0.55) * sin(local.y * 0.027 - clock * 0.41);

	float depth = -d;
	float cover = clamp(0.5 - d * scale, 0.0, 1.0);
	float below = max(d - 8.0 * n.y, 0.0);
	float shadow = shade * exp(-below / 18.0) * (1.0 - smoothstep(30.0, 54.0, d));
	float total = shadow;
	vec3 mixed = INK * 0.5 * shadow;

	// Hors des vésicules il ne reste que l'ombre : aucune lecture de l'écran.
	if (cover > 0.0) {
		float rim = 1.0 - clamp(depth / mix(bevel, max(bevel, 34.0), wide), 0.0, 1.0);
		float slope = 1.0 - sqrt(max(1.0 - rim * rim, 0.0)); // pente d'un bord en quart de rond
		float facing = dot(n, vec2(cos(light_angle), sin(light_angle)));
		vec2 spot = local - shapes[owner].xy;
		float across = clamp(spot.y / shapes[owner].w, -1.0, 1.0);
		float alpha = 1.0;
		float night = 0.0;
		float empty = dark;

#if GLASS_LEVEL > 0
		vec2 px = SCREEN_PIXEL_SIZE;
		// Le bord ramène l'image du dedans, le dos bombé grossit un peu.
		// Sur un grand panneau, seuls les 26 px du bord plient l'image.
		float lip = 1.0 - clamp(depth / 26.0, 0.0, 1.0);
		vec2 shift = -n * bend * mix(slope, 0.6 * (1.0 - sqrt(max(1.0 - lip * lip, 0.0))), wide);
		float lod = mix(blur, min(blur, 0.3), smoothstep(0.0, 0.5, rim));
		lod = max(lod + log2(scale), 0.0);
		vec2 step_uv = shift * scale * px;
		vec3 color = soft_read(SCREEN_UV + step_uv, lod, px);
#if GLASS_LEVEL > 1
		if (rim > 0.02) {
			color.r = soft_read(SCREEN_UV + step_uv * (1.0 - dispersion), lod, px).r;
			color.b = soft_read(SCREEN_UV + step_uv * (1.0 + dispersion), lod, px).b;
		}
#endif
		vec3 ambient = soft_read(SCREEN_UV, 4.5, px);
		float luma = dot(ambient, LUMA);
		// Fond sombre : la colonie entière passe en verre nu et encre claire (voir ink.gdshader).
		float around = dot(textureLod(screen, probe, 7.0).rgb, LUMA);
		night = (held < 0.0 ? step(around, TURN) : held) * step(solidity, 0.5);
		// Lu plus près que `around` : une planète voisine ne doit pas compter comme fond.
		float under = dot(textureLod(screen, probe, 5.0).rgb, LUMA);
		// Déjà à l'encre claire, le verre s'assombrit en douceur ; sinon il bascule avec l'encre.
		float hollow = mix(step(under, HOLLOW), 1.0 - smoothstep(0.03, 0.09, under), night);
		empty = max(empty, hollow * step(solidity, 0.9));
		night = max(night, empty);
		vec3 behind = color;
		// Voile adaptatif : mince quand l'encre se lit déjà, plus épais là où elle se perdrait.
		float own = dot(color, LUMA);
		float darkest = mix(luma, min(luma, own), DETAIL);
		float clearest = mix(luma, max(luma, own), DETAIL);
		float lift = clamp((reading_luma - darkest) / max(1.0 - darkest, 0.05), 0.0, 0.9);
		float drop = clamp((clearest - night_luma) / max(clearest, 0.05), 0.0, 0.9);
		float clear_rim = 1.0 - 0.6 * smoothstep(0.35, 1.0, rim) * (1.0 - solidity);
		vec3 day_color = mix(color, WHITE, max(max(milk, lift), solidity) * clear_rim);
		vec3 night_color = mix(color, INK, drop * clear_rim) + 0.02 * WHITE;
		color = mix(day_color, night_color, night);
		// Le verre prend un peu la couleur de ce qui est derrière.
		color *= mix(vec3(1.0), ambient / max(luma, 0.08), 0.16);
		// L'épaisseur se lit par la lumière que le bord détourne : à peine moins ici, un peu plus là.
		color *= 1.0 - 0.10 * slope;
		float spread = (depth - bevel * 0.36) / (bevel * 0.30);
		float caustic = exp(-spread * spread) * smoothstep(0.55, 1.0, -facing);
		color += ambient * caustic * 0.20;
#else
		vec3 color = WHITE;
		alpha = max(max(0.76, solidity), glow * 0.96);
		vec3 behind = vec3(0.0);
		night = empty;
#endif

		// Verre sombre : sa propre teinte froide, et un volume qui se voit sans rien derrière.
		if (empty > 0.0) {
			float up = 0.5 - 0.5 * across;
			float lit = max(facing, 0.0);
			float back = max(-facing, 0.0);
			vec3 deep = mix(vec3(0.050, 0.078, 0.112), vec3(0.125, 0.172, 0.232), up * up);
			// La paroi : un bord qui s'éclaire, sa face intérieure, la lumière ressortie en bas.
			float wall = exp(-pow((depth - bevel) / 5.0, 2.0));
			float pooled = exp(-pow((depth - bevel * 0.45) / (bevel * 0.28), 2.0));
			float edge_light = slope * (0.20 + 0.36 * lit * lit + 0.22 * back * back);
			deep += vec3(0.52, 0.70, 0.92) * (edge_light + wall * 0.06 * back * back);
			deep += vec3(0.40, 0.62, 0.90) * pooled * smoothstep(0.2, 1.0, back) * 0.24;
			// Le dos bombé prend le jour : une lueur large, haute, sans arête.
			float crown = exp(-pow((across + 0.66) / 0.30, 2.0)) * smoothstep(bevel * 0.35, bevel, depth);
			deep += vec3(0.55, 0.72, 0.95) * crown * 0.11;
			color = mix(color, mix(deep, behind, 0.14), empty);
			alpha = max(alpha, 0.95 * empty);
		}

		float level = traits[owner].z;
		if (level >= 0.0) {
			// Une vésicule ronde se remplit par le bas, un capillaire de gauche à droite.
			vec2 half_size = shapes[owner].zw;
			if (half_size.x < half_size.y * 1.1) {
				spot = vec2(-spot.y, spot.x);
				across = clamp(spot.y / half_size.x, -1.0, 1.0);
			}
			float wall = min(half_size.y * 0.22, 6.0);
			float inside = smoothstep(wall - 0.8, wall + 0.8, -closest);
			float reach = half_size.x - wall;
			float edge = mix(-reach, reach, level) + 5.0 * across * across - 2.5 - spot.x;
			float filled = inside * smoothstep(-0.8, 0.8, edge) * step(0.001, level);
			vec3 deep = liquid * mix(1.0, 0.50, night);
			color = mix(color, mix(color * liquid, deep, 0.42), filled);
			color += inside * 0.16 * exp(-edge * edge * 0.6) * step(0.001, level);
			alpha = max(alpha, filled);
		}

		float bright = glow * mix(0.46, 0.12, night) * (1.0 - 0.7 * rim) * step(level, 0.0);
		color = mix(color, WHITE, bright);

		// Liseré : un pixel et quelque, dont l'éclat dépend de l'angle avec la source.
		float line = 1.0 - smoothstep(0.35, 1.25, abs(depth - 0.8));
		line *= (0.16 + 0.74 * facing * facing) * smoothstep(0.1, 0.8, length(n));
		color = mix(color, vec3(1.0), line);
		alpha = max(alpha, line);
#if GLASS_LEVEL > 1
		// Reflet : un trait net et court, juste sous le liseré, qui glisse avec la source.
		float glint = smoothstep(0.975, 1.0, facing) * (1.0 - smoothstep(0.4, 1.1, abs(depth - 4.0)));
		color += glint * 0.24;
#endif

		// Focus : la paroi se double, d'un trait d'encre lisible sur toute teinte de verre.
		float wall_line = glow * (1.0 - smoothstep(0.45, 1.25, abs(depth - 5.5)));
		color = mix(color, mix(INK, WHITE, night), wall_line * 0.85);

		color = clamp(color, 0.0, 1.0);
		total = alpha * cover + shadow * (1.0 - cover);
		mixed = color * alpha * cover + INK * 0.5 * shadow * (1.0 - cover);
	}
	COLOR = vec4(mixed / max(total, 1e-4), total);
}
