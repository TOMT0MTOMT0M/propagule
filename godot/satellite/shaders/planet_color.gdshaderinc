// La couleur du sol : une seule fonction, du pixel de 50 km au pixel de 20 cm.
// Règle : chaque détail est un écart autour d'une moyenne, et sa moyenne ne dépend pas de l'altitude.
// Les bruits s'éteignent par leurs mips ; rien n'apparaît par un seuil.

uniform sampler2D map_climate : filter_linear, repeat_enable; // température, eau, lumière, biome (brut)
uniform sampler2D map_ground : filter_linear, repeat_enable; // code de l'eau (brut), débit, humidité, dureté
uniform sampler2D map_relief : filter_linear, repeat_enable; // rivière, crête, éboulis, ensoleillement
uniform sampler2D tint_soil : filter_linear, repeat_enable; // sol, glace
uniform sampler2D tint_leaf : filter_linear, repeat_enable; // feuillage, sable
uniform sampler2D tint_growth : filter_linear, repeat_enable; // couvert, arbres, volcan
uniform sampler2D map_stream : filter_nearest, repeat_enable; // tracé de la rivière dans sa case
uniform sampler2D map_width : filter_nearest, repeat_enable; // sa largeur en amont et en aval, son numéro
uniform sampler2DArray layers : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 matter_from[2]; // point visé dans les deux tailles de matière
uniform ivec2 crown_cell; // case de 6 m du point visé
uniform vec2 crown_part;
uniform float crowns : hint_range(0.0, 1.0) = 1.0; // teinte de forêt : houppiers dessinés, pas les arbres du jeu

const float CELL = 48.0;
const float CROWN = 6.0;
const int CROWNS_AROUND = 10752;

struct Land {
	vec3 color;
	float trees;
	float snow;
	float stream; // part de rivière en eau
	float stream_depth;
	float sandy; // part de sable ou de galets au bord de l'eau
};

// B-spline cubique en quatre lectures filtrées : ni losange ni case.
vec4 smooth_read(sampler2D map, vec2 uv) {
	vec2 cells = vec2(textureSize(map, 0));
	vec2 at = uv * cells - 0.5;
	vec2 base = floor(at);
	vec2 t = at - base;
	vec2 u = 1.0 - t;
	vec2 w0 = u * u * u / 6.0;
	vec2 w1 = (3.0 * t * t * t - 6.0 * t * t + 4.0) / 6.0;
	vec2 w3 = t * t * t / 6.0;
	vec2 w2 = 1.0 - w0 - w1 - w3;
	vec2 low = w0 + w1;
	vec2 high = w2 + w3;
	vec2 a = (base - 0.5 + w1 / low) / cells;
	vec2 b = (base + 1.5 + w3 / high) / cells;
	return (textureLod(map, vec2(a.x, a.y), 0.0) * low.x + textureLod(map, vec2(b.x, a.y), 0.0) * high.x) * low.y
			+ (textureLod(map, vec2(a.x, b.y), 0.0) * low.x + textureLod(map, vec2(b.x, b.y), 0.0) * high.x) * high.y;
}

ivec2 wrapped(ivec2 c, ivec2 cells) {
	return ivec2((c.x + cells.x * 4) % cells.x, clamp(c.y, 0, cells.y - 1));
}

struct Stream {
	float gap; // distance à la rive (m), négative dans l'eau
	float wide; // largeur (m), 0 sans rivière
	vec2 side; // du milieu de la rivière vers ici
};

// La rivière la plus proche. Chaque case porte une courbe du milieu de l'amont au milieu de l'aval : elles se
// suivent sans angle, et la largeur glisse d'une case à l'autre. Deux cours d'eau différents qui se touchent
// se fondent : le confluent est arrondi. `map_width` : largeur en amont, en aval (m / 64), numéro du cours.
Stream stream_at(vec2 d, float squeeze) {
	ivec2 cells = textureSize(map_width, 0);
	vec2 at = (target_at + d) / CELL;
	ivec2 base = ivec2(floor(at));
	Stream best = Stream(1e4, 0.0, vec2(0.0));
	float best_id = -1.0;
	float other_gap = 1e4;
	float other_wide = 0.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			ivec2 c = base + ivec2(i, j);
			ivec2 w = wrapped(c, cells);
			vec4 size = texelFetch(map_width, w, 0);
			if (size.g <= 0.0) {
				continue;
			}
			vec4 ends = (texelFetch(map_stream, w, 0) * 255.0 - 127.0) / 84.0;
			vec2 p = at - vec2(c) - 0.5;
			vec2 from = ends.xy;
			Stream here = Stream(1e4, 0.0, vec2(0.0));
			for (int k = 1; k <= 5; k++) {
				float s = float(k) / 5.0;
				vec2 to = ends.xy * (1.0 - s) * (1.0 - s) + ends.zw * s * s;
				vec2 along = to - from;
				float t = clamp(dot(p - from, along) / max(dot(along, along), 1e-6), 0.0, 1.0);
				vec2 off = (p - from - along * t) * vec2(squeeze, 1.0);
				float wide = mix(size.r, size.g, s - 0.2 + 0.2 * t) * 64.0;
				float far = length(off);
				float gap = far * CELL - 0.5 * wide;
				if (gap < here.gap) {
					here = Stream(gap, wide, off / max(far, 1e-4));
				}
				from = to;
			}
			if (here.gap < best.gap) {
				if (size.b != best_id) {
					other_gap = best.gap;
					other_wide = best.wide;
				}
				best = here;
				best_id = size.b;
			} else if (size.b != best_id && here.gap < other_gap) {
				other_gap = here.gap;
				other_wide = here.wide;
			}
		}
	}
	float round_off = 1.0 + 0.8 * min(best.wide, other_wide);
	float touch = max(round_off - abs(best.gap - other_gap), 0.0) / round_off;
	best.gap -= touch * touch * round_off * 0.25;
	return best;
}

// Motif de 3,3 m, puis de 13,7 m, tournés l'un par rapport à l'autre (`MATTER` dans `planet_data.gd`).
const vec3 MATTER[2] = {vec3(0.878, 0.479, 0.302), vec3(0.324, -0.946, 0.073)};

vec4 matter(int layer, vec2 d, int size) {
	vec3 k = MATTER[size];
	vec2 uv = matter_from[size] + vec2(d.x * k.x - d.y * k.y, d.x * k.y + d.y * k.x) * k.z;
	return texture(layers, vec3(uv, float(layer)));
}

// Le grain d'une matière, de moyenne 1 : deux tailles, de périodes sans rapport.
vec3 grain_of(int layer, vec2 d) {
	vec3 mean = max(textureLod(layers, vec3(0.5, 0.5, float(layer)), 12.0).rgb, vec3(0.01));
	vec3 near = matter(layer, d, 0).rgb / mean;
	vec3 wide = matter(layer, d, 1).rgb / mean;
	return clamp(near * 0.5 + wide * 0.5, 0.25, 2.6);
}

// Houppiers : x part couverte, y relief éclairé (moyenne 1), z teinte propre à l'arbre. `lean` : vers le soleil, sur la carte.
vec3 crowns_at(vec2 d, float density, vec3 sun_local, float rough) {
	vec2 at = crown_part + d / CROWN;
	ivec2 base = ivec2(floor(at));
	vec2 p = at - vec2(base);
	float top = 0.0;
	float light = 0.0;
	float hue = 0.5;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			ivec2 c = crown_cell + base + ivec2(i, j);
			c.x = ((c.x % CROWNS_AROUND) + CROWNS_AROUND) % CROWNS_AROUND;
			float grown = clamp((density - hash(ivec3(c, 5))) * 5.0, 0.0, 1.0);
			if (grown <= 0.0) {
				continue;
			}
			vec2 spot = vec2(float(i), float(j)) + vec2(hash(ivec3(c, 1)), hash(ivec3(c, 2)));
			float size = hash(ivec3(c, 3));
			float radius = mix(0.18, 0.80, pow(size, 1.5)) * (0.45 + 0.55 * grown);
			vec2 off = (p - spot) / radius;
			// Contour en lobes, propre à chaque arbre.
			float turn = atan(off.y, off.x) + 6.28 * hash(ivec3(c, 7));
			off *= 1.0 + 0.10 * sin(turn * 3.0) + 0.08 * sin(turn * 5.0 + 9.0 * size) + rough;
			float high = (1.0 - dot(off, off)) * radius * (0.8 + 0.4 * hash(ivec3(c, 4)));
			if (high > top) {
				top = high;
				vec3 n = normalize(vec3(off.x + rough * 0.6, 0.85, off.y - rough * 0.6));
				light = max(dot(n, sun_local), 0.0) * (0.75 + 0.5 * hash(ivec3(c, 6)));
				hue = hash(ivec3(c, 8));
			}
		}
	}
	return vec3(smoothstep(0.0, 0.12, top), light, hue);
}

// `shore` : hauteur au-dessus de l'eau voisine ; `hollow` : creux sous les alentours à 48 m (m).
Land land_at(vec2 d, float h, float shore, bool lake, float pix, float broad_slope, float slope, float hollow,
		vec3 sun_local, float squeeze) {
	vec4 n0 = noise_at(d, 0);
	vec4 n1 = noise_at(d, 1);
	vec4 n2 = noise_at(d, 2);
	vec4 n3 = noise_at(d, 3);
	vec4 n4 = noise_at(d, 4);
	vec4 n5 = noise_at(d, 5);
	vec4 n6 = noise_at(d, 6);

	// Biomes : teintes déjà fondues entre cases (`tints.gd`), lues un peu à côté.
	vec2 warp = (n1.rg - 0.5) * 300.0 + (n2.rg - 0.5) * 120.0 + (n3.rg - 0.5) * 40.0 + (n4.ba - 0.5) * 10.0;
	vec2 tinted = map_uv(d + warp);
	vec4 soil_ice = smooth_read(tint_soil, tinted);
	vec4 leaf_sand = smooth_read(tint_leaf, tinted);
	vec4 growing = smooth_read(tint_growth, tinted);
	vec3 soil = soil_ice.rgb;
	vec3 leaf = leaf_sand.rgb;
	vec3 growth = vec3(growing.xy, leaf_sand.a);
	float ice = soil_ice.a;

	vec2 uv = map_uv(d + warp * 0.4);
	vec4 climate = texture(map_climate, uv);
	vec4 ground = texture(map_ground, uv);
	vec4 relief = texture(map_relief, uv);
	float celsius = climate.r * 80.0 - 20.0;
	float steep = mix(broad_slope, slope, 0.5);
	float to_river = relief.r * 8.0;
	float ridge = exp(-relief.g * 8.0 * 0.9);

	// Rivière. Les méandres s'ouvrent en plaine et se serrent en montagne, où la vallée la tient ; ils
	// restent dans la case. Bruits lissés : plus fins que la rivière, ils feraient des grumeaux sur ses rives.
	float loose = 1.0 - smoothstep(0.05, 0.28, broad_slope);
	// Amplitude tenue sous la moitié de la longueur d'onde : au-delà, le tracé se replie et sème des flaques.
	vec2 meander = (noise_lod(d, 2, 60.0).rb - 0.5) * 56.0 * loose
			+ (noise_lod(d, 3, 18.0).rb - 0.5) * mix(10.0, 13.0, loose);
	Stream stream = stream_at(d + meander, squeeze);
	float wide = max(stream.wide, 0.01);
	float gap = stream.gap - 0.5 * wide * (0.62 * (noise_lod(d, 3, 18.0).g - 0.5)) - (n5.r - 0.5) * min(wide * 0.12, 0.8);
	// Intérieur d'un méandre : le banc de galets y avance, l'eau s'en écarte.
	float bend = stream.wide > 0.0 ? smoothstep(0.10, 0.85, dot(stream.side, meander) / (5.0 + wide * 0.7)) : 0.0;
	bend *= clamp(0.60 + (n3.b - 0.5) * 1.8, 0.0, 1.0) * smoothstep(5.0, 16.0, wide); // un ruisseau n'a pas de banc
	gap += 0.26 * wide * bend;
	float arid = smoothstep(0.26, 0.13, climate.g);
	float beside = stream.wide > 0.0 ? exp(-max(gap, 0.0) / (5.0 + wide * 0.7)) * min(1.0, (wide * 2.0 + 10.0) / pix) : 0.0;
	beside *= (1.0 - arid) * smoothstep(-6.0, 1.0, celsius);

	// Végétation : par plaques autour du couvert moyen, plus dense près de l'eau, plus rare en crête.
	float patchy = (n1.b - 0.5) * 0.30 + (n2.b - 0.5) * 0.55 + (n3.b - 0.5) * 0.60 + (n4.r - 0.5) * 0.45
			+ (n5.b - 0.5) * 0.30;
	float bank = exp(-to_river * to_river * 0.7) * (1.0 - growth.z * 0.6);
	// Là où deux biomes se touchent, l'humidité et le relief décident : la forêt descend les vallées, le
	// désert et la lave tiennent les hauteurs.
	float passing = 1.0 - abs(2.0 * clamp(max(growth.z, growing.z), 0.0, 1.0) - 1.0);
	float valley = (ground.b - 0.45) * 0.45 + bank * 0.22 - ridge * 0.16 + (climate.g - 0.35) * 0.35;
	float cover = growth.x + valley * (1.0 + 1.6 * passing) + passing * (n2.a - 0.5) * 0.5
			- 0.25 * smoothstep(0.5, 1.1, broad_slope) + beside * 0.50;
	float veg = clamp(cover + patchy, 0.0, 1.0);
	// Les arbres suivent les grandes plaques seulement : un houppier n'est jamais coupé en deux.
	float grove = clamp(cover + (n1.b - 0.5) * 0.30 + (n2.b - 0.5) * 0.55 + (noise_lod(d, 3, 6.0).b - 0.5) * 0.60, 0.0, 1.0);
	float tone = 1.0 + 0.22 * (n0.a - 0.5) + 0.30 * (n1.a - 0.5) + 0.30 * (n2.a - 0.5) + 0.30 * (n3.a - 0.5)
			+ 0.30 * (n4.g - 0.5) + 0.30 * (n5.r - 0.5) + 0.25 * (n6.r - 0.5);
	soil *= mix(vec3(1.10, 0.98, 0.86), vec3(0.90, 1.02, 1.10), n1.g * 0.5 + n2.g * 0.5);
	leaf = mix(leaf, leaf * vec3(0.72, 0.90, 0.78), max(bank, beside));
	leaf *= mix(vec3(1.18, 1.0, 0.85), vec3(0.82, 1.0, 1.12), n1.r * 0.5 + n3.r * 0.5);
	vec3 col = mix(soil, leaf, veg);

	// Roche nue : le seuil monte avec le couvert, une forêt tient sur un versant qu'une steppe perd.
	float hard = ground.a;
	float bare = smoothstep(0.38 + 0.34 * growth.x, 0.95 + 0.34 * growth.x,
			steep + (n3.g - 0.5) * 0.30 + (n4.b - 0.5) * 0.20 + (hard - 0.5) * 0.30 + ridge * 0.10);
	vec3 rock = mix(vec3(0.165, 0.140, 0.112), vec3(0.225, 0.212, 0.195), n1.b);
	rock = mix(rock, soil * 0.85, 0.45 * (1.0 - ice));
	float beds = texture(noise_map, vec2(h / 74.0 + n3.r * 0.08, 0.37)).g - 0.5;
	// Paroi : bancs clairs et sombres bien lisibles, roche fraîche plus claire que celle des versants.
	float cliff = smoothstep(0.90, 1.70, slope);
	rock *= 1.0 + 0.15 * cliff;
	rock *= 1.0 + (0.32 + 0.45 * cliff) * beds + 0.35 * (n4.a - 0.5) + 0.35 * (n5.g - 0.5);
	float scree = clamp(relief.b * 1.4, 0.0, 1.0) * smoothstep(0.18, 0.5, broad_slope);
	// Au pied d'une paroi, dans une gorge : le talus de blocs tombés.
	scree = max(scree, 0.8 * smoothstep(5.0, 13.0, hollow) * (1.0 - smoothstep(0.55, 0.95, slope))) * (1.0 - bare);
	scree *= clamp(0.55 + (n3.a - 0.5) * 1.3 + (n4.r - 0.5) * 0.8, 0.0, 1.0);
	col = mix(col, rock * 1.12, scree * 0.75 * (1.0 - ice));
	col = mix(col, rock, bare);

	// Sous un kilomètre, le grain des matières du jeu : chacune divisée par sa moyenne.
	float close = smoothstep(1.8, 0.35, pix);
	vec3 fine = vec3(1.0);
	if (close > 0.0) {
		vec3 earth = mix(grain_of(3, d), grain_of(4, d), growth.z);
		vec3 herb = mix(grain_of(1, d), grain_of(0, d), clamp(growth.y * 1.4, 0.0, 1.0));
		fine = mix(earth, herb, veg * (1.0 - growth.z));
		fine = mix(fine, grain_of(2, d), max(bare, scree * 0.6));
		fine = mix(vec3(1.0), fine, close * 0.85);
	}
	col *= tone * fine;

	// Bord de l'eau : sable au chaud, galets au froid, sable noir près d'un volcan. Une côte sur deux environ
	// n'en a pas : versant raide, roche dure ou forêt descendent alors jusqu'à l'eau.
	Land o;
	o.sandy = smoothstep(0.49, 0.78, 0.5 + (n1.b - 0.5) * 0.85 + (n2.b - 0.5) * 0.70 + (n3.r - 0.5) * 0.25
			- 0.14 * growth.y - 0.25 * (hard - 0.5) + 0.12 * growth.z);
	o.sandy *= (1.0 - ice) * (1.0 - smoothstep(0.10, 0.32, broad_slope)) * (lake ? 0.45 : 1.0);
	float top = mix(0.25, 2.3, o.sandy);
	float sand = smoothstep(top, top * 0.25, shore + ((n3.r - 0.5) * 1.3 + (n4.g - 0.5) * 0.7) * o.sandy)
			* smoothstep(0.02, 0.35, o.sandy);
	vec3 beach = mix(vec3(0.170, 0.163, 0.148), vec3(0.400, 0.330, 0.225), smoothstep(6.0, 20.0, celsius));
	beach = mix(mix(beach, soil * 1.3, 0.35), vec3(0.070, 0.064, 0.060), clamp(growing.z * 1.6, 0.0, 1.0));
	o.color = mix(col, beach * (1.0 + 0.25 * (n4.g - 0.5) + 0.2 * (n5.r - 0.5)) * mix(vec3(1.0), fine, 0.6), sand * 0.85);

	// Neige : par le froid, qui compte déjà l'altitude ; elle ne tient pas sur les parois.
	float cold = celsius + (n1.a - 0.5) * 3.0 + (n2.r - 0.5) * 4.0 + (n3.g - 0.5) * 3.0 + (n4.r - 0.5) * 1.5;
	o.snow = max(smoothstep(-5.0, -10.5, cold), ice) * (1.0 - 0.80 * smoothstep(0.65, 1.15, steep + (n4.b - 0.5) * 0.3));
	// De près, une plaque de neige a un bord franc et découpé, plus de fondu.
	float torn = o.snow + (n4.g - 0.5) * 0.45 + (n5.a - 0.5) * 0.55 + (n6.b - 0.5) * 0.45;
	o.snow = mix(o.snow, smoothstep(0.42, 0.58, torn) * smoothstep(0.0, 0.12, o.snow), smoothstep(2.4, 0.6, pix));
	// Une rivière gèle d'un bloc, par le froid seul : la neige ne la coupe pas en morceaux.
	float part = clamp(0.5 - gap / max(pix, 0.3), 0.0, 1.0) * min(1.0, wide / pix);
	float frozen = max(smoothstep(-7.5, -10.0, celsius), ice);
	o.snow *= 1.0 - part * (1.0 - frozen);
	vec3 white = mix(vec3(0.70, 0.76, 0.83), vec3(0.82, 0.84, 0.86), n2.a * 0.6 + n3.a * 0.4);
	o.color = mix(o.color, white * mix(vec3(1.0), fine, 0.12), o.snow);
	o.trees = max(growth.y * grove, beside * 0.75 * veg) * (1.0 - bare) * (1.0 - sand) * (1.0 - o.snow);

	// Lit et bancs, puis l'eau. Plus fine qu'un pixel, la rivière compte pour sa part.
	float bar = smoothstep(0.62 * wide * bend + 0.6, 0.12 * wide * bend, gap) * bend * min(1.0, 0.8 * wide / pix);
	float wash = arid * clamp(0.5 - (gap - wide * 0.5) / max(pix, 1.0 + wide * 0.15), 0.0, 1.0) * min(1.0, wide * 2.0 / pix);
	vec3 gravel = mix(vec3(0.180, 0.166, 0.138), soil * 1.1, 0.40) * tone * fine;
	o.color = mix(o.color, gravel, max(bar * 0.9, wash * 0.65) * (1.0 - o.snow));
	o.stream = stream.wide > 0.0 ? part * (1.0 - 0.9 * frozen) * (1.0 - 0.80 * arid) : 0.0;
	// Le lit se creuse vers le milieu, et du côté extérieur des courbes.
	float middle = mix(smoothstep(0.0, 0.42, -gap / wide), 0.62, smoothstep(0.15, 0.6, pix / wide));
	o.stream_depth = 0.12 + (1.3 + wide * 0.15) * middle * (1.0 - 0.5 * bend);
	o.trees *= 1.0 - max(max(bar, wash), part);

	// Arbres vus d'en haut. La couleur moyenne ne bouge pas : ce que prend le houppier est rendu au sol.
	// De tout près, une tache peinte n'est plus un arbre : elle rend la teinte moyenne.
	float leafy = smoothstep(2.4, 0.9, pix) * smoothstep(0.015, 0.055, pix) * crowns;
	if (leafy > 0.0 && o.trees > 0.01) {
		float density = clamp(o.trees, 0.0, 1.0);
		vec3 leafage = mix(vec3(1.0), grain_of(1, d) * (1.0 + 0.9 * (n6.b - 0.5) + 0.6 * (n5.a - 0.5)), close);
		float ragged = (n5.g - 0.5) * 0.55 + (n6.g - 0.5) * 0.35;
		vec3 crown = crowns_at(d, density, sun_local, ragged);
		vec2 lean = sun_local.xz / max(sun_local.y, 0.25) * 2.6;
		float dark = crowns_at(d + lean, density, sun_local, ragged).x;
		float held = 1.0 - exp(-density * 0.95);
		vec3 tree = mix(vec3(0.030, 0.046, 0.017), o.color, 0.55 * density);
		vec3 own = mix(vec3(1.28, 1.11, 0.80), vec3(0.66, 0.88, 1.06), crown.z);
		vec3 below = max((o.color - held * tree) / (1.0 - held * 0.75), o.color * 0.30);
		float lit = crown.y / max(sun_local.y * 0.80, 0.15);
		vec3 seen = mix(below * mix(1.12, 0.42, dark), tree * own * clamp(lit * 1.15, 0.25, 2.2) * leafage, crown.x);
		o.color = mix(o.color, seen, leafy);
	}
	return o;
}
