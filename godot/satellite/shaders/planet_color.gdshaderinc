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
uniform sampler2D map_width : filter_nearest, repeat_enable; // sa largeur (m / 64), 0 sans rivière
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

// Distance au tracé de rivière le plus proche moins sa demi-largeur, et sa largeur. Chaque case porte une courbe
// du milieu de l'amont au milieu de l'aval : elles se suivent sans angle.
vec2 stream_at(vec2 d, float squeeze) {
	ivec2 cells = textureSize(map_width, 0);
	vec2 at = (target_at + d) / CELL;
	ivec2 base = ivec2(floor(at));
	vec2 best = vec2(1e4, 0.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			ivec2 c = base + ivec2(i, j);
			ivec2 w = wrapped(c, cells);
			float wide = texelFetch(map_width, w, 0).r * 64.0;
			if (wide <= 0.0) {
				continue;
			}
			vec4 ends = (texelFetch(map_stream, w, 0) * 255.0 - 127.0) / 84.0;
			vec2 p = at - vec2(c) - 0.5;
			vec2 from = ends.xy;
			for (int k = 1; k <= 4; k++) {
				float s = float(k) / 4.0;
				vec2 to = ends.xy * (1.0 - s) * (1.0 - s) + ends.zw * s * s;
				vec2 along = to - from;
				vec2 off = p - from - along * clamp(dot(p - from, along) / max(dot(along, along), 1e-6), 0.0, 1.0);
				float gap = length(off * vec2(squeeze, 1.0)) * CELL - 0.5 * wide;
				if (gap < best.x) {
					best = vec2(gap, wide);
				}
				from = to;
			}
		}
	}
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

// Houppiers : x part couverte, y relief éclairé (moyenne 1). `lean` : vers le soleil, sur la carte.
vec2 crowns_at(vec2 d, float density, vec3 sun_local, float rough) {
	vec2 at = crown_part + d / CROWN;
	ivec2 base = ivec2(floor(at));
	vec2 p = at - vec2(base);
	float top = 0.0;
	float light = 0.0;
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
			float radius = mix(0.28, 0.74, size * size * 0.6 + size * 0.4) * (0.45 + 0.55 * grown);
			vec2 off = (p - spot) / radius;
			// Contour en lobes, propre à chaque arbre.
			float turn = atan(off.y, off.x) + 6.28 * hash(ivec3(c, 7));
			off *= 1.0 + 0.10 * sin(turn * 3.0) + 0.08 * sin(turn * 5.0 + 9.0 * size) + rough;
			float high = (1.0 - dot(off, off)) * radius * (0.8 + 0.4 * hash(ivec3(c, 4)));
			if (high > top) {
				top = high;
				vec3 n = normalize(vec3(off.x + rough * 0.6, 0.85, off.y - rough * 0.6));
				light = max(dot(n, sun_local), 0.0) * (0.75 + 0.5 * hash(ivec3(c, 6)));
			}
		}
	}
	return vec2(smoothstep(0.0, 0.12, top), light);
}

Land land_at(vec2 d, float h, float pix, float broad_slope, float slope, vec3 sun_local, float squeeze) {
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

	// Végétation : par plaques autour du couvert moyen, plus dense près de l'eau, plus rare en crête.
	float patchy = (n1.b - 0.5) * 0.30 + (n2.b - 0.5) * 0.55 + (n3.b - 0.5) * 0.60 + (n4.r - 0.5) * 0.45
			+ (n5.b - 0.5) * 0.30;
	float bank = exp(-to_river * to_river * 0.7) * (1.0 - growth.z * 0.6);
	// Là où deux biomes se touchent, l'humidité et le relief décident : la forêt descend les vallées, le
	// désert et la lave tiennent les hauteurs.
	float passing = 1.0 - abs(2.0 * clamp(max(growth.z, growing.z), 0.0, 1.0) - 1.0);
	float valley = (ground.b - 0.45) * 0.45 + bank * 0.22 - ridge * 0.16 + (climate.g - 0.35) * 0.35;
	float cover = growth.x + valley * (1.0 + 1.6 * passing) + passing * (n2.a - 0.5) * 0.5
			- 0.25 * smoothstep(0.5, 1.1, broad_slope);
	float veg = clamp(cover + patchy, 0.0, 1.0);
	// Les arbres suivent les grandes plaques seulement : un houppier n'est jamais coupé en deux.
	float grove = clamp(cover + (n1.b - 0.5) * 0.30 + (n2.b - 0.5) * 0.55 + (noise_lod(d, 3, 6.0).b - 0.5) * 0.60, 0.0, 1.0);
	float tone = 1.0 + 0.22 * (n0.a - 0.5) + 0.30 * (n1.a - 0.5) + 0.30 * (n2.a - 0.5) + 0.30 * (n3.a - 0.5)
			+ 0.30 * (n4.g - 0.5) + 0.30 * (n5.r - 0.5) + 0.25 * (n6.r - 0.5);
	soil *= mix(vec3(1.10, 0.98, 0.86), vec3(0.90, 1.02, 1.10), n1.g * 0.5 + n2.g * 0.5);
	leaf = mix(leaf, leaf * vec3(0.72, 0.90, 0.78), bank);
	leaf *= mix(vec3(1.18, 1.0, 0.85), vec3(0.82, 1.0, 1.12), n1.r * 0.5 + n3.r * 0.5);
	vec3 col = mix(soil, leaf, veg);

	// Roche nue : le seuil monte avec le couvert, une forêt tient sur un versant qu'une steppe perd.
	float hard = ground.a;
	float bare = smoothstep(0.38 + 0.34 * growth.x, 0.95 + 0.34 * growth.x,
			steep + (n3.g - 0.5) * 0.30 + (n4.b - 0.5) * 0.20 + (hard - 0.5) * 0.30 + ridge * 0.10);
	vec3 rock = mix(vec3(0.165, 0.140, 0.112), vec3(0.225, 0.212, 0.195), n1.b);
	rock = mix(rock, soil * 0.85, 0.45 * (1.0 - ice));
	float beds = texture(noise_map, vec2(h / 74.0 + n3.r * 0.08, 0.37)).g - 0.5;
	rock *= 1.0 + 0.32 * beds + 0.35 * (n4.a - 0.5) + 0.35 * (n5.g - 0.5);
	float scree = clamp(relief.b * 1.4, 0.0, 1.0) * smoothstep(0.18, 0.5, broad_slope) * (1.0 - bare);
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

	// Plage : sable pâle au chaud, galets gris au froid.
	float sand = smoothstep(1.7, 0.4, h + (n3.r - 0.5) * 1.6 + (n4.g - 0.5) * 0.8) * (1.0 - smoothstep(0.12, 0.40, broad_slope));
	// Toutes les côtes n'ont pas de plage.
	sand *= (1.0 - ice) * clamp(0.62 + (n1.b - 0.5) * 0.9 + (n2.b - 0.5) * 0.7, 0.05, 1.0);
	vec3 beach = mix(vec3(0.200, 0.190, 0.170), vec3(0.440, 0.365, 0.250), smoothstep(4.0, 18.0, celsius));
	Land o;
	o.color = mix(col, beach * (1.0 + 0.25 * (n4.g - 0.5) + 0.2 * (n5.r - 0.5)) * mix(vec3(1.0), fine, 0.6), sand * 0.85);

	// Neige : par le froid, qui compte déjà l'altitude ; elle ne tient pas sur les parois.
	float cold = celsius + (n1.a - 0.5) * 3.0 + (n2.r - 0.5) * 4.0 + (n3.g - 0.5) * 3.0 + (n4.r - 0.5) * 1.5;
	o.snow = max(smoothstep(-5.0, -10.5, cold), ice) * (1.0 - 0.80 * smoothstep(0.65, 1.15, steep + (n4.b - 0.5) * 0.3));
	vec3 white = mix(vec3(0.70, 0.76, 0.83), vec3(0.82, 0.84, 0.86), n2.a * 0.6 + n3.a * 0.4);
	o.color = mix(o.color, white * mix(vec3(1.0), fine, 0.12), o.snow);
	o.trees = growth.y * grove * (1.0 - bare) * (1.0 - sand) * (1.0 - o.snow);

	// Rivières : tracées à leur largeur vraie ; plus fines qu'un pixel, elles comptent pour leur part.
	// Méandres larges seulement : un bruit plus fin que la rivière ferait des grumeaux sur ses rives.
	vec2 meander = (noise_lod(d, 3, 14.0).rb - 0.5) * 26.0 + (n4.rb - 0.5) * 0.8;
	vec2 stream = stream_at(d + meander, squeeze);
	float wide = max(stream.y, 0.01);
	float part = clamp(0.5 - stream.x / max(pix, 0.3), 0.0, 1.0) * min(1.0, wide / pix);
	float flood = clamp(0.5 - (stream.x - wide * 0.55 - 2.0) / max(pix, 1.0 + wide * 0.15), 0.0, 1.0)
			* min(1.0, (wide * 2.1 + 4.0) / pix);
	float arid = smoothstep(0.26, 0.13, climate.g);
	vec3 bar = mix(soil, vec3(0.21, 0.185, 0.14), 0.5) * tone * fine;
	o.color = mix(o.color, bar, flood * (1.0 - o.snow) * mix(0.14, 0.65, arid));
	o.stream = part * (1.0 - 0.9 * o.snow) * (1.0 - 0.80 * arid);
	o.stream_depth = 0.5 + wide * 0.07;
	o.trees *= 1.0 - max(flood, part);

	// Arbres vus d'en haut. La couleur moyenne ne bouge pas : ce que prend le houppier est rendu au sol.
	// De tout près, une tache peinte n'est plus un arbre : elle rend la teinte moyenne.
	float leafy = smoothstep(2.4, 0.9, pix) * smoothstep(0.015, 0.055, pix) * crowns;
	if (leafy > 0.0 && o.trees > 0.01) {
		float density = clamp(o.trees, 0.0, 1.0);
		vec3 leafage = mix(vec3(1.0), grain_of(1, d) * (1.0 + 0.9 * (n6.b - 0.5) + 0.6 * (n5.a - 0.5)), close);
		float ragged = (n5.g - 0.5) * 0.55 + (n6.g - 0.5) * 0.35;
		vec2 crown = crowns_at(d, density, sun_local, ragged);
		vec2 lean = sun_local.xz / max(sun_local.y, 0.25) * 2.6;
		float dark = crowns_at(d + lean, density, sun_local, ragged).x;
		float held = 1.0 - exp(-density * 1.02);
		vec3 tree = mix(vec3(0.030, 0.046, 0.017), o.color, 0.55 * density);
		vec3 below = max((o.color - held * tree) / (1.0 - held * 0.75), o.color * 0.30);
		float lit = crown.y / max(sun_local.y * 0.80, 0.15);
		vec3 seen = mix(below * mix(1.12, 0.42, dark), tree * clamp(lit * 1.15, 0.25, 2.2) * leafage, crown.x);
		o.color = mix(o.color, seen, leafy);
	}
	return o;
}
