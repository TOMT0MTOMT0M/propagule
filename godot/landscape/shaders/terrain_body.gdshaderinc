// Corps du shader du sol, partagé par `terrain.gdshader` et `terrain_salt.gdshader`. `SALT_CRUST` garde la
// croûte de sel : un `if` ne suffit pas, le bloc coûtait 0,77 ms à un lieu sans sel (mesure du 23/12).

#include "ground.gdshaderinc"
#include "traces.gdshaderinc"
#include "res://snow/snow_field.gdshaderinc"
#include "tiling.gdshaderinc"

uniform sampler2DArray layers : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray layer_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler3D dice : filter_linear, repeat_enable; // 32 cases de tirages (`remains.gd`)
uniform bool rich_ground = false; // « ultra » : plaques et bancs en matière, croûte de sel fouillée jusqu'à 34 m
uniform bool far_ground = false;
uniform float hole_half = 0.0;
uniform float grass_reach = 120.0;
uniform float fine_grain = 0.0; // grains et micro-relief, petites créatures seulement
uniform vec4 walker = vec4(0.0, 0.0, 0.0, 0.17); // position et demi-longueur de la créature
uniform float ring_light = 1.0; // éclat des ronds de pluie : 1 de jour, posé par shore/day_light.gd
uniform float site_ash = 0.0; // part de cendre au sol, de 0 à 1 ; aucun lieu n'en montre encore

uniform bool ground_relief = true; // profil de qualité : faux, sol plat (parallaxe coupée)

uniform vec4 shelter = vec4(0.0); // toit du gîte : centre x, z, rayon, hauteur

varying vec3 world;
// Variation à grande échelle, calculée au sommet (aucun coût par pixel, aucune lecture) :
// x par plaques de 20 m, y sur 200 m.
varying vec2 macro;

#include "cloud_light.gdshaderinc"

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	macro = vec2(tone_noise(world.xz * 0.05 + 71.0), tone_noise(world.xz * 0.0065 + 13.0));
	vec2 uv = map_uv(world.xz);
	world.y = textureLod(map_a, uv, 0.0).x - UV2.x;
	if (far_ground) {
		vec2 inside = vec2(hole_half) - abs(world.xz);
		world.y -= 40.0 * smoothstep(4.0, 24.0, min(inside.x, inside.y));
	}
	// La neige a une épaisseur (snow/) ; près de la créature, la surface fine la porte à sa place.
	world.y += snow_height(world.xz) * (1.0 - snow_patched(world.xz));
	VERTEX.y = world.y;
	vec2 g = textureLod(map_b, uv, 0.0).xy;
	NORMAL = normalize(vec3(-g.x, 1.0, -g.y));
}

// Une matière vue à plat. Près : pavage par hexagones (`hex` à 1). Au loin ou en profil réduit :
// deux prises au hasard à deux échelles (`far_pair`), réparties par `second` et la hauteur.
Skin sample_flat(int layer, vec2 p, vec2 dx, vec2 dy, float second, float hex, float spin) {
	Skin far_skin;
	Skin near_skin;
	if (hex < 1.0) {
		far_skin = far_pair(layers, layer_detail, float(layer), p, dx, dy, spin, second);
		if (hex <= 0.0) {
			return far_skin;
		}
	}
	near_skin = hex_skin(layers, layer_detail, float(layer), p, dx, dy, spin);
	if (hex >= 1.0) {
		return near_skin;
	}
	return skin_mix(far_skin, near_skin, far_skin, vec3(1.0 - hex, hex, 0.0));
}

// Une matière plaquée selon la pente : vue de dessus fondue avec les deux vues de côté, sans
// bascule. `share` : parts du dessus, du côté x et du côté z. `bump` revient en repère du monde.
Skin sample_slope(int layer, float scale, vec3 at, vec3 ax, vec3 ay, vec3 share, float second, float hex, float spin, out vec3 bump) {
	// Une vue absente a un poids nul ; ses valeurs ne doivent pas entrer dans la somme.
	Skin none = Skin(vec3(0.0), 0.0, vec2(0.0), 0.0, 0.0);
	Skin flat_view = none;
	Skin side_x = none;
	Skin side_z = none;
	if (share.x > 0.0) {
		flat_view = sample_flat(layer, at.xz * scale, ax.xz * scale, ay.xz * scale, second, hex, spin);
	}
	if (share.y > 0.0) {
		side_x = sample_flat(layer, at.zy * scale, ax.zy * scale, ay.zy * scale, second, hex, 0.12);
	}
	if (share.z > 0.0) {
		side_z = sample_flat(layer, at.xy * scale, ax.xy * scale, ay.xy * scale, second, hex, 0.12);
	}
	vec3 k = height_mix(vec3(flat_view.h, side_x.h, side_z.h), share) * step(vec3(0.00001), share);
	k /= k.x + k.y + k.z;
	bump = vec3(flat_view.tilt.x, 0.0, flat_view.tilt.y) * k.x
			+ vec3(0.0, side_x.tilt.y, side_x.tilt.x) * k.y
			+ vec3(side_z.tilt.x, side_z.tilt.y, 0.0) * k.z;
	return skin_mix(flat_view, side_x, side_z, k);
}

// Quatre bruits d'un coup, lus dans le volume de tirages : bien moins cher que `tone_noise`.
// L'écart est rétabli : l'interpolation sur trois axes l'aplatit.
vec4 roll(vec3 p) {
	vec3 i = floor(p);
	vec3 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return (textureLod(dice, (i + f + 0.5) / 32.0, 0.0) - 0.5) * 1.16 + 0.5;
}

// En plan : le volume est coupé de biais, pour que la répétition toutes les 32 cases ne se voie pas.
vec4 roll_flat(vec2 p, float shift) {
	return roll(vec3(p, dot(p, vec2(0.137, 0.071)) + shift));
}

// Bruit et hauteur de matière pris dans les mêmes vues que la matière : en plan, ils fileraient
// sur les versants. Une vue absente n'est pas calculée.
float draped_noise(vec3 at, vec3 share, float freq, float shift) {
	float v = share.x > 0.0 ? tone_noise(at.xz * freq + shift) * share.x : 0.0;
	v += share.y > 0.0 ? tone_noise(at.zy * freq + shift) * share.y : 0.0;
	return v + (share.z > 0.0 ? tone_noise(at.xy * freq + shift) * share.z : 0.0);
}

float draped_height(float layer, vec3 at, vec3 share, float freq) {
	float v = share.x > 0.0 ? texture(layers, vec3(at.xz * freq, layer)).a * share.x : 0.0;
	v += share.y > 0.0 ? texture(layers, vec3(at.zy * freq, layer)).a * share.y : 0.0;
	return v + (share.z > 0.0 ? texture(layers, vec3(at.xy * freq, layer)).a * share.z : 0.0);
}

// Profondeur des creux de chaque couche, en mètres : litière, mousse, roche, galets, limon, (5 à 8
// hors du sol), terre craquelée, gravier fin, sable, chaume.
const float RELIEF_DEPTH[13] = float[13](0.032, 0.022, 0.048, 0.048, 0.014, 0.0, 0.0, 0.0, 0.0, 0.026, 0.020, 0.012, 0.007);

// Les cinq rôles du sol : 0 litière, 1 mousse, 2 roche, 3 galets, 4 limon. Le lieu choisit la
// couche des rôles 0 et 4.
int role_layer(int role) {
	return role == 0 ? litter_layer : (role == 4 ? silt_layer : role);
}

float role_scale(int role) {
	return role == 0 ? litter_scale : (role == 4 ? silt_scale : (role == 2 ? 0.33 : 0.62));
}

// Les deux matières qui dominent au point, vues par la projection dominante. Poids et hauteurs se
// départagent comme dans le mélange de la couleur. Rend la profondeur sous la surface (m).
struct Ground {
	int view; // 0 dessus, 1 côté x, 2 côté z
	ivec2 layer;
	vec2 weight;
	vec2 scale;
	vec2 lod;
	Relief first;
	Relief second;
#ifdef OPEN_WORLD
	float soft; // 0 vu de haut, 1 au ras du sol : les flancs s'arrondissent
	float low; // de plus, œil à moins d'un mètre du sol : les matières partagent un seul niveau
#endif
};

vec2 relief_plane(vec3 at, int view) {
	return view == 0 ? at.xz : (view == 1 ? at.zy : at.xy);
}

// Hauteur de la matière (0 à 1) vers part de la profondeur (1 au fond). Vu de haut, une courbe en S fait
// ressortir les pierres ; au ras du sol, elle en faisait des bornes à flancs droits : la pente y est égale.
float relief_fall(Ground g, float h) {
	float cut = 1.0 - smoothstep(0.15, 0.85, h);
#ifdef OPEN_WORLD
	cut = mix(cut, 1.0 - clamp((h - 0.08) / 0.84, 0.0, 1.0), g.soft);
#endif
	return cut;
}

#ifdef OPEN_WORLD
// Au ras du sol, seules les pierres (galets, gravier) gardent toute leur profondeur : lichen, terre, mousse
// et feuilles font un tapis, pas des marches.
float relief_soft(int layer) {
	return RELIEF_DEPTH[layer] * (layer == 3 || layer == 10 ? 1.0 : 0.5);
}
#endif

float relief_depth(Ground g, vec3 at) {
	vec2 p = relief_plane(at, g.view);
	float h0 = relief_height(layers, float(g.layer.x), g.first, p * g.scale.x, g.lod.x);
	float d0 = relief_fall(g, h0) * RELIEF_DEPTH[g.layer.x];
	if (g.weight.y <= 0.0) {
#ifdef OPEN_WORLD
		d0 = mix(d0, relief_fall(g, h0) * relief_soft(g.layer.x), g.low);
#endif
		return d0;
	}
	float h1 = relief_height(layers, float(g.layer.y), g.second, p * g.scale.y, g.lod.y);
	float d1 = relief_fall(g, h1) * RELIEF_DEPTH[g.layer.y];
	vec2 v = g.weight * (0.25 + vec2(h0, h1));
	vec2 k = max(v - max(v.x, v.y) + 0.16, vec2(0.0));
	float depth = (d0 * k.x + d1 * k.y) / (k.x + k.y);
#ifdef OPEN_WORLD
	// La matière qui perce n'est pas la moins profonde : une roche plate ne gagne que dans les trous entre
	// les galets, et s'y dessinait à hauteur de leurs sommets, en plateau à pic. Un seul niveau pour les
	// deux, celui qui les départage : égal des deux côtés du bord, il ne saute pas.
	if (g.low > 0.0) {
		float level = dot(v, k) / ((k.x + k.y) * max(g.weight.x, 0.001)) - 0.25;
		float bottom = mix(relief_soft(g.layer.x), relief_soft(g.layer.y),
				0.5 * smoothstep(0.35, 1.0, g.weight.y / max(g.weight.x, 0.001)));
		depth = mix(depth, relief_fall(g, level) * bottom, g.low);
	}
#endif
	return depth;
}

// Teinte et clarté des trois échelles, appliquées au sol proche et lointain ; `rough_shift` à part.
vec3 macro_tint(vec2 m) {
	vec3 hue = mix(vec3(0.93, 0.98, 1.06), vec3(1.09, 1.0, 0.89), smoothstep(0.30, 0.70, m.y));
	return hue * (1.0 + (m.x - 0.5) * 0.36 + (m.y - 0.5) * 0.14);
}

// Bancs d'une autre terre, de quelques mètres à vingt, propres au lieu (`band`) : 0 partout ailleurs.
float bank_at(vec2 m, float fine) {
	return site_band == vec3(1.0) ? 0.0 : smoothstep(0.47, 0.60, m.x * 0.62 + fine * 0.38);
}

float macro_rough(vec2 m) {
	return (m.x - 0.5) * 0.22 + (m.y - 0.5) * 0.14;
}

void fragment() {
	sun_at = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 uv = map_uv(world.xz);
	vec4 a = texture(map_a, uv);
	vec4 b = texture(map_b, uv);
	vec3 base = normalize(vec3(-b.x, 1.0, -b.y));
	float dist = length(VERTEX);
	float over = a.x - river_level(world.z);
	vec3 color;
	vec3 n = base;
	float rough = 0.95;
	float ao = mix(0.45, 1.0, b.z);
	float tracked = 0.0;
	float seep = 0.0; // eau au fond des empreintes
#ifdef OPEN_WORLD
	float open_mud = 0.0; // vase d'une vasque
	float drowned = 0.0; // fond sous l'eau d'une vasque ou d'un lac
	float unwet = 0.95; // sa rugosité avant d'être mouillé
	float trodden = 0.0; // fond d'une empreinte dans la boue
	float gleam = 0.0; // sa part à l'ombre, qui luit
#endif
	if (far_ground) {
		// Au loin : teintes de couverture, le détail vient des arbres et de la brume.
		float steep = smoothstep(0.55, 1.05, length(b.xy));
		float facing = smoothstep(0.3, 0.7, abs(base.x) / (abs(base.x) + abs(base.z) + 0.0001));
		vec3 share = vec3(1.0 - steep, steep * facing, steep * (1.0 - facing));
		// Bruits et non des hauteurs de matière : lues à 77 et 20 m de côté, elles revenaient en grille.
		float grain = draped_noise(world, share, 0.075, 3.0) * 0.65 + draped_noise(world, share, 0.29, 19.0) * 0.35;
		float fine = draped_noise(world, share, 0.21, 41.0) * 0.6 + draped_noise(world, share, 0.83, 7.0) * 0.4;
		vec3 woods = mix(site_woods_a, site_woods_b, fine);
		// La roche garde ses deux lectures ; un bruit la tord, et son motif ne revient plus au même pas.
		vec2 bent = vec2(tone_noise(world.xz * 0.012), tone_noise(world.zx * 0.012 + 9.0)) * 0.7;
		vec3 stone = mix(texture(layers, vec3(world.xy * vec2(0.02, 0.03) + bent, 2.0)).rgb,
				texture(layers, vec3(world.zy * vec2(0.02, 0.03) + bent.yx, 2.0)).rgb, facing) * site_stone;
		float cliff = smoothstep(0.50, 0.85, length(b.xy) + (grain - 0.5) * 0.5);
		color = mix(mix(meadow_tint(a, b, world.xz), woods, smoothstep(0.35, 0.6, b.w + grain * 0.2)), stone, cliff);
		n = normalize(base + vec3(grain - 0.5, 0.0, fine - 0.5) * 0.35);
		color *= macro_tint(macro) * mix(vec3(1.0), site_band, bank_at(macro, grain));
		rough = clamp(rough + macro_rough(macro), 0.0, 1.0);
	} else {
		vec3 wdx = dFdx(world);
		vec3 wdy = dFdy(world);
		vec2 p = world.xz * 0.62;
		vec2 dx = wdx.xz * 0.62;
		vec2 dy = wdy.xz * 0.62;
		// Zones de teinte et plaques d'échelle : une lecture de la carte cuite (tone_bake.gd), pas six bruits.
		vec4 toned = tone_baked ? textureLod(tone_map, uv, 0.0) : vec4(tone_zones(world.xz), tone_noise(world.xz * 0.19 + 53.0), tone_noise(world.xz * 0.23));
#ifdef OPEN_WORLD
		float open_burnt = toned.b; // plaques roussies, avant que la plage ne les efface de `toned`
#endif
		// Loin : laquelle des deux échelles l'emporte change par plaques de quelques mètres.
		float second = clamp(smoothstep(0.35, 0.65, toned.a) + smoothstep(6.0, 40.0, dist) * 0.4 - 0.2, 0.0, 1.0);
		float hex = hex_tiling ? 1.0 - smoothstep(34.0, 48.0, dist) : 0.0;
#ifdef OPEN_WORLD
		vec2 open_under = open_shade(open_spot);
		float grass = open_meadow(a, b, world.z, open_under);
#else
		float grass = meadow(a, b, world.z);
#endif
		// Pente qui étire : celle de la carte, ou celle du triangle vu quand il est plus raide.
		vec3 face = cross(wdx, wdy);
		vec2 tri_slope = face.xz / max(abs(face.y), length(face) * 0.05);
		vec2 lean = length(tri_slope) - 0.15 > length(b.xy) ? tri_slope : b.xy;
		// Bascule serrée (35° à 44°) : deux vues fondues à parts égales donnent une matière baveuse.
		float steep = smoothstep(0.70, 0.96, max(length(b.xy), length(tri_slope) - 0.15));
		float facing = smoothstep(0.3, 0.7, abs(lean.x) / (abs(lean.x) + abs(lean.y) + 0.0001));
		vec3 share = vec3(1.0 - steep, steep * facing, steep * (1.0 - facing));
		float damp = a.y;
		float w[5];
		w[0] = 0.5; // litière
		w[1] = smoothstep(0.35, 0.75, damp) * smoothstep(0.1, 0.7, over) * (0.4 + b.w) + grass * 0.5; // mousse
		w[2] = a.w * 2.6; // roche
		w[3] = (1.0 - smoothstep(0.35, 1.0, over + (b.w - 0.5) * 1.0)) * smoothstep(0.35, 0.55, b.w + 0.12) * 1.8; // galets
		w[4] = (1.0 - smoothstep(0.1, 0.65, over)) * 1.0; // limon
#ifdef SALT_CRUST
		vec4 salt_mid = vec4(0.5);
		vec4 salt_fine = vec4(0.5);
		if (site_crust > 0.0) {
			salt_mid = roll_flat(world.xz * 1.6, 5.0);
			salt_fine = roll_flat(world.xz * 6.0, 11.0);
			float torn = smoothstep(0.35, 0.65, salt_mid.w * 0.6 + salt_fine.w * 0.4);
			w[1] *= 1.0 - site_crust * mix(1.0, 0.35, torn);
			w[3] *= mix(1.0, torn, site_crust);
		}
#endif
		// Tenue des matières sur la pente (docs/references/science-du-monde.md, 1.1) : le meuble
		// glisse vers 35°, la roche affleure dès 30° et domine ensuite, la mousse tient jusqu'à 50°.
		// La limite ondule : un bruit décale la pente lue de quelques degrés.
		float rise = length(b.xy) + (tone_noise(world.xz * 1.3) - 0.5) * 0.20 + (tone_noise(world.xz * 5.1) - 0.5) * 0.08;
		float crag = smoothstep(0.45, 0.75, rise);
		float loose_hold = 1.0 - crag * smoothstep(-0.05, 0.10, over);
		w[0] *= loose_hold;
		w[3] *= loose_hold;
		w[4] *= loose_hold;
		w[1] *= 1.0 - smoothstep(0.85, 1.25, rise);
		w[2] += crag * 2.2;
		// Les trois échelles déplacent les limites : plaques de terre nue dans la mousse, roche qui
		// affleure. `blot` (taches d'un à deux mètres) sert aussi à la teinte, plus bas.
		float blot = roll(world * 0.85 + 11.0).x * 0.7 + roll(world * 2.7).x * 0.3;
		float scuff = smoothstep(0.54, 0.68, macro.x * 0.55 + blot * 0.45);
		// Sur un banc, la terre fine l'emporte sur les cailloux.
		float bank = bank_at(macro, blot);
		// Chaque matière de plus se lit en entier : en « élevé », seules les teintes varient.
		if (rich_ground) {
			w[1] *= 1.0 - 0.8 * scuff;
			w[0] += 0.3 * scuff;
			w[4] += 1.1 * bank;
			w[0] *= 1.0 - 0.55 * bank;
			w[2] += 0.8 * smoothstep(0.68, 0.80, tone_noise(world.xz * 0.17 + 5.0) * 0.65 + blot * 0.35)
					* smoothstep(0.35, 0.65, macro.x) * smoothstep(0.1, 0.4, over);
		}
#ifdef OPEN_WORLD
		// Les sols du monde ouvert (`world/shaders/open_ground.gdshaderinc`) : poids, couches, teintes.
		vec3 open_rough = open_grain(world.xz);
		vec4 open_soil = open_beach(over, open_coast, open_rough);
		vec2 open_over = open_country(w, grass, open_cloak, open_earth.a, open_under, open_rough);
		open_weights(w, grass, open_soil, open_coast, open_rough);
		float open_wet = open_pool(a.y, open_rough);
		open_drench(w, grass, open_wet);
		damp = open_damp(max(damp, 0.0), over, open_soil, open_coast, open_rough);
		// Le vent et la mer égalisent une plage : ni plaques d'herbe sèche ni taches de terre.
		toned = mix(toned, vec4(0.0, 0.0, 0.5, 0.5), 0.6 * open_soil.x);
		blot = mix(blot, 0.5, 0.7 * open_soil.x);
		ivec3 open_picked = open_layers(open_soil, open_cloak, open_over, world.xz);
#endif
		vec3 color_sum = vec3(0.0);
		vec3 bump_sum = vec3(0.0);
		float rough_sum = 0.0;
		float ao_sum = 0.0;
		float total = 0.0;
		float part[5] = float[5](0.0, 0.0, 0.0, 0.0, 0.0);
		// Mélange par hauteur : les galets percent le limon au lieu de s'y fondre.
		Skin skins[5];
		vec3 bumps[5];
		float top = 0.0;
		// Les matières discrètes se passent des hexagones : moins de lectures.
		float lead = max(max(max(w[0], w[1]), max(w[2], w[3])), w[4]);
		// Relief vrai, de près : on suit le regard sous la surface jusqu'à toucher la matière, et
		// tout ce qui suit est lu à ce point (`at`). La géométrie ne bouge pas.
		vec3 at = world;
		float raised = 0.0; // part de l'effet, 0 à 1
		float sunk_part = 0.0; // profondeur touchée, 0 (crête) à 1 (fond)
		vec3 crest = vec3(0.0); // pente du relief, en plus des normales des matières
		// Où la matière est lue, et l'empreinte du pixel sur elle : au point touché, sauf sur un flanc raide.
		vec3 laid = at;
		vec3 laid_dx = wdx;
		vec3 laid_dy = wdy;
#ifdef OPEN_WORLD
		float folded = 0.0; // flanc raide vu au ras du sol, 0 à 1
#endif
		if (ground_relief && hex_tiling) {
			float size = clamp(walker.w / 0.24, 0.5, 1.4);
			vec3 look = normalize(world - CAMERA_POSITION_WORLD);
			float facing = dot(-look, base);
			raised = smoothstep(15.0 * size, 6.0 * size, dist) * smoothstep(0.02, 0.14, facing);
			if (raised > 0.0) {
				Ground g;
#ifdef OPEN_WORLD
				g.soft = (1.0 - smoothstep(0.35, 0.70, facing));
				g.low = g.soft * (1.0 - smoothstep(0.45, 0.85, facing * dist)); // `facing * dist` : hauteur de l'œil
#endif
				g.view = share.x >= max(share.y, share.z) ? 0 : (share.y >= share.z ? 1 : 2);
				g.layer = ivec2(0, 1);
				for (int i = 1; i < 5; i++) {
					if (w[i] > w[g.layer.x]) {
						g.layer.x = i;
					}
				}
				g.layer.y = g.layer.x == 0 ? 1 : 0;
				for (int i = 0; i < 5; i++) {
					if (i != g.layer.x && w[i] > w[g.layer.y]) {
						g.layer.y = i;
					}
				}
				g.weight = vec2(w[g.layer.x], w[g.layer.y]);
				g.weight.y *= step(0.35 * g.weight.x, g.weight.y);
#ifdef OPEN_WORLD
				// La deuxième matière change le long d'une ligne du sol : juste avant, elle s'efface vers le
				// fond, sinon cette ligne devenait un mur droit.
				if (g.low > 0.0 && g.weight.y > 0.0) {
					float third = 0.0;
					for (int i = 0; i < 5; i++) {
						third = max(third, i == g.layer.x || i == g.layer.y ? 0.0 : w[i]);
					}
					float ahead = smoothstep(0.0, 0.25 * g.weight.x, g.weight.y - third);
					g.weight.y = mix(g.weight.y, mix(0.35 * g.weight.x, g.weight.y, ahead), g.low);
				}
#endif
				vec2 spin = vec2(g.layer.x == 2 ? 0.2 : 1.0, g.layer.y == 2 ? 0.2 : 1.0);
				g.scale = vec2(role_scale(g.layer.x), role_scale(g.layer.y));
				g.layer = ivec2(role_layer(g.layer.x), role_layer(g.layer.y));
				if (g.view != 0) {
					spin = vec2(0.12);
				}
				vec2 p0 = relief_plane(world, g.view);
				g.first = relief_at(p0 * g.scale.x, spin.x);
				if (g.weight.y > 0.0) {
					g.second = relief_at(p0 * g.scale.y, spin.y);
				}
				// Niveau de mip : entre le grand et le petit côté de l'empreinte du pixel.
				float texel = sqrt(length(wdx) * length(wdy)) * float(textureSize(layers, 0).x);
				// Un cran plus flou : des hauteurs trop fines s'étirent en coulures sur les flancs.
				g.lod = max(log2(max(texel * g.scale, vec2(1.0))), vec2(0.0)) + 0.8;
#ifdef OPEN_WORLD
				g.lod += vec2(0.8 * g.low); // les fines rainures des flancs se lisaient en rayures droites
#endif
				float deepest = max(RELIEF_DEPTH[g.layer.x], g.weight.y > 0.0 ? RELIEF_DEPTH[g.layer.y] : 0.0) * raised;
				// En vue rasante, le trajet est borné : sinon la matière glisse.
				float fall = max(facing, 0.22);
				int steps = int(mix(18.0, 9.0, smoothstep(0.2, 0.9, facing)));
				// Pas adaptatif : les hauteurs sont lues à un mip dont le texel vaut `cell` mètres.
				// Chercher plus fin qu'un demi-texel relit la même pente ; le trajet, mesuré dans
				// le plan de la matière, ne demande donc pas plus de pas que de demi-texels.
				float cell = max(texel, 1.0 / max(g.scale.x, g.scale.y)) * 1.7411 / float(textureSize(layers, 0).x);
				float span = deepest / fall * length(relief_plane(look, g.view));
				steps = clamp(int(ceil(span / cell * 2.0)) + 1, 2, steps);
				float stride = deepest / fall / float(steps);
				float t = 0.0;
				float gap = relief_depth(g, world) * raised; // du rayon au sol
				float before_t = 0.0;
				float before_gap = gap;
				for (int i = 1; i <= steps && gap > 0.0; i++) {
					before_t = t;
					before_gap = gap;
					t = stride * float(i);
					gap = relief_depth(g, world + look * t) * raised - t * fall;
				}
				// Recherche fine entre les deux derniers pas (fausse position).
				for (int i = 0; i < 3 && gap < 0.0; i++) {
					float mid = mix(before_t, t, clamp(before_gap / (before_gap - gap), 0.1, 0.9));
					float mid_gap = relief_depth(g, world + look * mid) * raised - mid * fall;
					if (mid_gap > 0.0) {
						before_t = mid;
						before_gap = mid_gap;
					} else {
						t = mid;
						gap = mid_gap;
					}
				}
				float hit = mix(before_t, t, clamp(before_gap / max(before_gap - gap, 1e-5), 0.0, 1.0));
				at = world + look * hit;
				laid = at;
				// Flancs des bosses : deux voisins donnent la pente, le soleil les prend ou non.
				float here = relief_depth(g, at);
				sunk_part = clamp(here / max(RELIEF_DEPTH[g.layer.x], 0.001), 0.0, 1.0);
				vec3 along = normalize(cross(base, vec3(0.0, 0.0, 1.0)));
				vec3 across_ = cross(along, base);
				float nearby = 0.012;
#ifdef OPEN_WORLD
				nearby = mix(nearby, 0.020, g.low);
#endif
				crest = (along * (relief_depth(g, at + along * nearby) - here)
						+ across_ * (relief_depth(g, at + across_ * nearby) - here)) / nearby * raised;
#ifdef OPEN_WORLD
				// La matière est une photo prise de dessus. Le long d'une paroi le point ne bouge presque plus
				// en plan : le même texel coulait du sommet au pied. La lecture remonte donc sur la pierre d'autant
				// que l'on est descendu : la paroi porte la couleur de sa pierre, à la bonne échelle.
				float steepness = length(crest);
				if (g.soft > 0.0 && steepness > 0.01) {
					const float SPAN = 0.022;
					vec3 uphill = -crest / steepness;
					float drop = (here - relief_depth(g, at + uphill * SPAN)) * raised;
					float climb = max(drop - 0.25 * SPAN, 0.0) * g.soft;
					folded = smoothstep(0.0, 0.006, climb);
					laid = at + uphill * climb;
					// Une paroi fait face au regard : le pixel n'y est pas allongé comme sur le sol.
					float pixel = min(length(wdx), length(wdy));
					laid_dx = mix(wdx, along * pixel, folded);
					laid_dy = mix(wdy, across_ * pixel, folded);
				}
#endif
				crest *= min(1.0, 0.7 / (length(crest) + 1e-4));
			}
		}
		// Ordre de lecture : les matières qui dominent d'abord (roche, mousse, galets, limon, litière).
		// Une matière qui, même à sa plus grande hauteur, resterait sous la plus haute déjà lue de
		// plus que la marge du mélange a un poids final nul : elle n'est pas lue du tout. Le résultat
		// est le même au bit près. Exceptions : le limon près de l'eau (sa hauteur règle le film) et
		// le grain fin, qui compare les poids entre eux.
		const int ORDER[5] = int[5](2, 1, 3, 4, 0);
		bool skip_ok = !(fine_grain > 0.0 && dist < 3.0);
		for (int o = 0; o < 5; o++) {
			int i = ORDER[o];
			if (w[i] > 0.02 && skip_ok && w[i] * 1.25 <= top - 0.16 && (i != 4 || over >= 0.16)) {
				w[i] = 0.0;
			}
			if (w[i] > 0.02) {
				float near_hex = hex * smoothstep(0.15, 0.35, w[i] / lead);
				bool stone = i == 2;
				skins[i] = sample_slope(role_layer(i), role_scale(i), laid, laid_dx, laid_dy, share, second, near_hex, stone ? 0.2 : 1.0, bumps[i]);
				if (i == 1) {
					// La mousse calculée a des grains alignés : ils sont à peine adoucis, puis
					// regroupés en touffes inégales, et bossellent moins que la pierre.
					float clump = draped_noise(at, share, 7.0, 0.0) * 0.6 + draped_noise(at, share, 19.0, 5.0) * 0.4;
					skins[i].color = mix(skins[i].color, textureLod(layers, vec3(p, 1.0), 9.0).rgb, 0.2) * (0.55 + 0.9 * clump);
					// Fonds vert-noir relevés par un gris chaud : plus clairs sans être plus verts.
					float lum = dot(skins[i].color, vec3(0.2126, 0.7152, 0.0722));
					skins[i].color += vec3(0.030, 0.025, 0.014) * (1.0 - smoothstep(0.0, 0.10, lum));
					skins[i].ao = mix(skins[i].ao, 1.0, 0.35);
					bumps[i] *= 0.55;
				}
				w[i] *= 0.25 + skins[i].h;
				top = max(top, w[i]);
			}
		}
		// La terre craquelée dessine au loin un filet régulier : elle rejoint sa teinte moyenne.
		if (litter_layer == 9 && dist > 9.0 && w[0] > 0.02) {
			skins[0].color = mix(skins[0].color, textureLod(layers, vec3(p, 9.0), 9.0).rgb, 0.85 * smoothstep(9.0, 30.0, dist));
		}
		skins[0].color *= site_soil * litter_tint;
		// Albédo mesuré (22/12) : la mousse rendait 0,06 de lumière, sans bleu ; une végétation
		// verte en rend 0,10 dans le visible. Éclaircie et un peu désaturée.
		skins[1].color = mix(vec3(dot(skins[1].color, vec3(0.2126, 0.7152, 0.0722))), skins[1].color, 0.82) * 1.45 * site_moss;
		skins[2].color *= site_stone;
		skins[3].color *= mix(site_stone, site_silt, 0.5);
		skins[4].color *= site_silt * silt_tint;
#ifdef OPEN_WORLD
		skins[1].color = open_turf(skins[1].color, grass);
#endif
		for (int i = 0; i < 5; i++) {
			if (w[i] > 0.02) {
#ifdef OPEN_WORLD
				// Une matière absente du mélange n'est pas teintée : ni moyenne lue, ni bruit du lichen.
				if (i != 2) {
					skins[i].color = open_dye(i, skins[i].color, open_soil, open_picked);
				}
#endif
				float k = max(w[i] - top + 0.16, 0.0);
				part[i] = k;
				color_sum += skins[i].color * k;
				bump_sum += bumps[i] * k;
				rough_sum += skins[i].rough * k;
				ao_sum += skins[i].ao * k;
				total += k;
			}
		}
		color = color_sum / total;
		n = normalize(base + bump_sum / total * (1.0 + 0.25 * raised) + crest * 0.6);
		rough = rough_sum / total;
		ao *= ao_sum / total;
		// Creux : les fonds voient moins de ciel et de soleil que les crêtes.
		color *= mix(1.0, mix(1.12, 0.80, sunk_part), raised);
		ao *= mix(1.0, mix(1.0, 0.62, sunk_part), raised);
#ifdef OPEN_WORLD
		// Le pied d'une pierre reste dans l'ombre : la couleur du dessus n'y descend pas entière.
		color *= 1.0 - 0.35 * folded * sunk_part;
#endif
		// Grande variation de teinte, pour casser l'uniformité.
		// Deux bruits de la carte cuite : une texture ici revenait tous les 47 m.
		vec2 zones = toned.rg;
		vec3 shade = (1.03 + (toned.a - 0.5) * 0.34 + (toned.b - 0.5) * 0.28)
				* mix(vec3(0.80, 0.90, 0.92), vec3(1.22, 1.08, 0.90), clamp(0.5 + zones.x + zones.y * 0.8, 0.0, 1.0));
		// Sur la mousse, ces taches d'un à trois mètres semaient des ronds vert clair au même pas :
		// elles n'y restent entières que par grandes plaques.
		float evened = part[1] / total * (1.0 - 0.8 * smoothstep(0.50, 0.70, macro.x));
		color *= mix(shade, min(shade, vec3(0.98)), evened);
		// Taches d'un à deux mètres : herbe sèche, terre sombre, plus ou moins lustrées.
		float dry = smoothstep(0.52, 0.80, blot);
		float dark = smoothstep(0.48, 0.20, blot);
		color *= mix(vec3(1.0), vec3(1.13, 1.02, 0.87), dry) * mix(vec3(1.0), vec3(0.76, 0.79, 0.82), dark);
		color *= macro_tint(macro) * mix(vec3(1.0), site_band, bank);
#ifdef OPEN_WORLD
		// La neige tassée du pays de glace ne prend pas les taches chaudes de la terre.
		color = mix(color, dot(color, vec3(0.2126, 0.7152, 0.0722)) * vec3(0.93, 1.0, 1.07), smoothstep(0.45, 0.65, open_earth.b) * part[4] / total);
#endif
		rough = clamp(rough + 0.08 * dry - 0.14 * dark + macro_rough(macro), 0.0, 1.0);
		// Roche nue des versants : coulures d'eau sombres dans le sens de la chute, patine claire
		// par plaques, mousse dans les creux humides. Bruits seuls, aucune lecture de texture.
		float bare = crag * part[2] / total;
		if (bare > 0.05) {
			// Two fixed fields (fall along z, fall along x), blended as values: blending the
			// coordinates instead drew contour rings wherever the facing turned.
			vec2 sway = vec2(tone_noise(world.xz * 0.37), tone_noise(world.zx * 0.37 + 5.0)) * 1.6;
			vec2 run_z = vec2(world.x + sway.x, world.y);
			vec2 run_x = vec2(world.z + sway.y, world.y);
			float streak = mix(
					tone_noise(run_z * vec2(1.5, 0.26)) * 0.7 + tone_noise(run_z * vec2(4.3, 0.7) + 13.0) * 0.3,
					tone_noise(run_x * vec2(1.5, 0.26)) * 0.7 + tone_noise(run_x * vec2(4.3, 0.7) + 13.0) * 0.3, facing);
			float source = mix(tone_noise(run_z * vec2(0.33, 0.11) + 40.0), tone_noise(run_x * vec2(0.33, 0.11) + 40.0), facing);
			float seep = smoothstep(0.52, 0.70, streak) * smoothstep(0.42, 0.62, source) * bare;
			float patina = smoothstep(0.30, 0.72, tone_noise(world.xz * 0.5 + world.y * 0.4 + 9.0));
			color *= mix(vec3(1.0), mix(vec3(0.94, 0.95, 0.98), vec3(1.34, 1.27, 1.14), patina), bare * (1.0 - seep));
			color *= mix(vec3(1.0), vec3(0.52, 0.55, 0.59), seep);
			rough = clamp(rough - 0.30 * seep, 0.0, 1.0);
			float cup = smoothstep(0.42, 0.16, skins[2].h);
			float damp_patch = smoothstep(0.48, 0.64, draped_noise(at, share, 1.7, 23.0) * 0.6 + draped_noise(at, share, 5.3, 3.0) * 0.4 + seep * 0.25);
			float tuft = cup * damp_patch * bare * (1.0 - smoothstep(0.95, 1.35, rise));
			color = mix(color, vec3(0.085, 0.115, 0.040) * site_moss * (0.7 + 0.6 * tone_noise(at.xz * 23.0)), tuft * 0.85);
			rough = mix(rough, 0.95, tuft * 0.8);
		}
		// Normales de détail : un grain fin, tourné contre la matière, fondu avec la distance.
		if (hex_tiling && dist < 8.0) {
			// Fades out where the projection flips (steep = 0.5): the flip drew a sharp contour line.
			float close = smoothstep(8.0, 2.0, dist) * smoothstep(0.0, 0.14, abs(steep - 0.5));
			// Toujours le limon, jamais la terre craquelée : ses fentes se dessinaient sur les cailloux.
			int grit = part[2] > total * 0.5 ? 2 : (part[3] > total * 0.4 ? 3 : 4);
#ifdef OPEN_WORLD
			grit = grit == 4 ? (part[0] > total * 0.5 && open_picked.x == 12 ? 12 : open_picked.z) : (grit == 3 ? open_picked.y : grit);
#endif
			const mat2 SKEW = mat2(vec2(0.342, 0.940), vec2(-0.940, 0.342));
			float side = step(0.5, steep);
			bool along_x = facing > 0.5;
			vec3 across = along_x ? at.zyx : at;
			vec3 ddx = along_x ? wdx.zyx : wdx;
			vec3 ddy = along_x ? wdy.zyx : wdy;
			vec2 q = SKEW * mix(at.xz, across.xy, side) * 2.7;
			vec2 qx = SKEW * mix(wdx.xz, ddx.xy, side) * 2.7;
			vec2 qy = SKEW * mix(wdy.xz, ddy.xy, side) * 2.7;
			vec4 grain_c = textureGrad(layers, vec3(q, float(grit)), qx, qy);
			vec2 tilt = (textureGrad(layer_detail, vec3(q, float(grit)), qx, qy).xy * 2.0 - 1.0) * SKEW;
			vec3 lift = side < 0.5 ? vec3(tilt.x, 0.0, tilt.y)
					: (along_x ? vec3(0.0, tilt.y, tilt.x) : vec3(tilt.x, tilt.y, 0.0));
			n = normalize(n + lift * 0.7 * close);
			color *= mix(1.0, 0.68 + 0.64 * grain_c.a, close);
		}
		// Au-delà de la portée des brins, le sol prend la teinte moyenne du pré.
		float far_mix = grass * smoothstep(grass_reach * 0.3, grass_reach * 0.95, dist);
#ifdef OPEN_WORLD
		// Entre les brins qui passent sous le pixel, un sol sombre ferait un semis de points.
		far_mix = grass * (0.65 * smoothstep(6.0, 34.0, dist) + 0.35 * smoothstep(grass_reach * 0.3, grass_reach * 0.95, dist));
#endif
		// Nulle de près : la teinte n'est calculée que là où elle entre, avec les zones déjà lues.
		if (far_mix > 0.0) {
			float far_dry = meadow_dry_zoned(a, b, world.xz, zones);
#ifdef OPEN_WORLD
			color = mix(color, meadow_tint_burnt(far_dry, open_burnt) * 0.85, far_mix);
#else
			color = mix(color, (tone_baked ? meadow_tint_burnt(far_dry, toned.b) : meadow_tint_dry(far_dry, world.xz)) * 0.85, far_mix);
#endif
		}
		ao *= mix(1.0, 0.76, grass * (1.0 - smoothstep(10.0, 60.0, dist)));
		// Grain : une troisième échelle, lisible seulement au ras du sol.
		if (fine_grain > 0.0 && dist < 3.0) {
			float close = fine_grain * smoothstep(3.0, 0.6, dist);
			vec2 fine_p = at.xz * 5.3;
			int fine_layer = w[4] > w[0] ? 4 : (w[3] > w[0] ? 3 : 4);
			vec4 fc = texture(layers, vec3(fine_p, float(fine_layer)));
			vec4 fd = texture(layer_detail, vec3(fine_p, float(fine_layer)));
			color *= mix(1.0, 0.55 + 0.9 * fc.a, close);
			n = normalize(n + vec3(fd.x * 2.0 - 1.0, 0.0, fd.y * 2.0 - 1.0) * 0.55 * close);
		}
#ifdef SALT_CRUST
		// Croûte de sel : dalles blanches en polygones sur les terres basses, en relief.
		if (site_crust > 0.0) {
			vec4 salt_wide = roll_flat(world.xz * 0.17, 2.0);
			vec4 salt_zone = roll_flat(world.xz * 0.45, 8.0);
			float low = smoothstep(0.03, 0.12, over) * smoothstep(2.6, 0.9, over + (salt_wide.x - 0.5) * 2.0);
			float cover = salt_zone.x * 0.55 + salt_mid.x * 0.27 + salt_fine.x * 0.18 - length(b.xy) * 0.25;
			float salt = low * smoothstep(0.62 - 0.5 * site_crust, 0.72 - 0.5 * site_crust, cover);
			if (salt > 0.0) {
				// Au loin, fentes et bosses ne feraient qu'un semis et un filet réguliers : rien n'y est calculé.
				float seen = rich_ground ? smoothstep(34.0, 12.0, dist) : smoothstep(15.0, 8.0, dist);
				vec2 slope = vec2(0.0);
				float hump = 0.0;
				float seam = 0.0;
				float crack = 0.0;
				float grain_ = 0.5;
				if (seen > 0.0) {
					vec2 cell = world.xz * 1.9 + salt_mid.yz * 0.7 + salt_zone.yz * 2.6 + (salt_fine.yz - 0.5) * 0.22;
					vec2 base_cell = floor(cell);
					float first = 9.0;
					float second = 9.0;
					vec2 to_first = vec2(0.0);
					vec2 to_second = vec2(0.0);
					for (int y = -1; y <= 1; y++) {
						for (int x = -1; x <= 1; x++) {
							vec2 id = base_cell + vec2(float(x), float(y));
							// « Hash without Sine » de David Hoskins (MIT, © 2014) : https://www.shadertoy.com/view/4djSRW
							vec3 q = fract(vec3(id.xyx) * vec3(0.1031, 0.1030, 0.0973));
							q += dot(q, q.yzx + 33.33);
							vec2 off = cell - id - fract((q.xx + q.yz) * q.zy);
							float d = dot(off, off);
							if (d < first) {
								second = first;
								to_second = to_first;
								first = d;
								to_first = off;
							} else if (d < second) {
								second = d;
								to_second = off;
							}
						}
					}
					float gap_ = sqrt(second) - sqrt(first);
					vec4 salt_patch = roll_flat(world.xz * 0.85, 17.0);
					// Zones lisses de 5 à 10 m, et moins de relief en s'éloignant.
					float calm = max(0.75 * smoothstep(0.42, 0.62, salt_wide.y), smoothstep(9.0, 38.0, dist));
					// Grandes plaques : ici des bourrelets, là une croûte unie ou seulement fendue.
					float ridged = smoothstep(0.42, 0.62, salt_wide.z);
					float width = max(mix(0.07, 0.34, salt_patch.x * salt_patch.w * 1.6), 0.02);
					float lift = ridged * smoothstep(0.25, 0.75, salt_mid.w) * (0.35 + 0.65 * smoothstep(0.25, 0.65, salt_fine.w));
					float t = clamp(1.0 - gap_ / width, 0.0, 1.0);
					seam = t * t * lift * seen;
					// Pente du bourrelet (m par m) : hauteur 4 cm, largeur en unités de cellule (1,9 par mètre).
					vec2 across_seam = normalize(to_second + vec2(1e-5)) - normalize(to_first + vec2(1e-5));
					slope = across_seam * (-0.030 * lift * 2.0 * t / width * 1.9);
					// Bosses de 17 cm, puis de 7 cm de près : différences finies d'un bruit, sur un quart de case.
					float amp = (1.0 - 0.8 * calm) * (0.3 + 1.4 * salt_patch.y);
					vec2 bump_at = world.xz * 6.0;
					slope += vec2(roll_flat(bump_at + vec2(0.25, 0.0), 11.0).w - salt_fine.w,
							roll_flat(bump_at + vec2(0.0, 0.25), 11.0).w - salt_fine.w) * (6.0 / 0.25 * 0.040 * amp);
					hump = (salt_fine.w - 0.5) * 0.8;
					if (dist < 14.0) {
						vec2 small_at = world.xz * 15.0;
						float here = roll_flat(small_at, 23.0).x;
						float close = smoothstep(14.0, 8.0, dist);
						slope += vec2(roll_flat(small_at + vec2(0.25, 0.0), 23.0).x - here,
								roll_flat(small_at + vec2(0.0, 0.25), 23.0).x - here) * (15.0 / 0.25 * 0.006 * amp * close);
						hump += (here - 0.5) * 0.2 * close;
					}
					hump *= (1.0 - 0.85 * calm) * seen;
					if (dist < 9.0) {
						float near_ = smoothstep(9.0, 4.0, dist) * (0.6 - 0.35 * min(calm, 1.0));
						vec2 grain_at = world.xz * 80.0;
						grain_ = roll_flat(grain_at, 29.0).y;
						slope += vec2(roll_flat(grain_at + vec2(0.32, 0.0), 29.0).y - grain_,
								roll_flat(grain_at + vec2(0.0, 0.32), 29.0).y - grain_) * near_;
						grain_ = mix(0.5, grain_, near_);
					}
					// Quelques fentes sombres, là où la croûte n'a pas fait de bourrelet.
					crack = smoothstep(0.070, 0.010, gap_ / (0.25 + 0.95 * salt_mid.x)) * (1.0 - smoothstep(0.0, 0.35, lift))
							* smoothstep(0.46, 0.66, salt_patch.z) * (1.0 - 0.9 * calm) * seen;
					slope *= seen;
				}
				float hollow = clamp(0.5 + hump + seam * 0.6, 0.0, 1.0);
				vec3 white_salt = vec3(0.41, 0.39, 0.355) * mix(0.55, 1.25, hollow) * (0.62 + 0.76 * grain_)
						* mix(vec3(0.84, 0.77, 0.66), vec3(1.0), smoothstep(0.25, 0.65, salt_wide.w));
				// De loin, bosses et grain se moyennent en gris : le sel y reprend sa clarté.
				white_salt *= mix(1.0, 1.35, smoothstep(8.0, 45.0, dist));
				white_salt = mix(white_salt, vec3(0.13, 0.11, 0.085), crack);
				color = mix(color, white_salt, salt);
				slope *= min(1.0, 1.1 / (length(slope) + 1e-4));
				n = normalize(mix(n, base - vec3(slope.x, 0.0, slope.y), salt));
				rough = mix(rough, mix(0.92, 0.70, grain_ * hollow), salt);
				ao = mix(ao, mix(0.35, 1.0, smoothstep(0.1, 0.6, hollow)) * (1.0 - 0.6 * crack), salt);
			}
		}
#endif
		// Bande mouillée : plus sombre et plus lisse.
		// Bande irrégulière de 10 à 40 cm au-dessus de l'eau.
		// Au-dessus de 55 cm la bande vaut toujours zéro : ses deux bruits ne sont pas calculés.
		float wet = 0.0;
		if (over < 0.55) {
			float ragged = tone_noise(world.xz * 1.7) * 0.65 + tone_noise(world.xz * 6.3) * 0.35;
			wet = 1.0 - smoothstep(0.02, 0.10 + 0.45 * ragged, over);
		}
		wet = max(wet, smoothstep(0.75, 1.0, damp) * 0.45);
#ifdef OPEN_WORLD
		wet = max(wet, open_wet);
		color *= open_bed(a.y);
		// Dans le sable, rien ne change ; sous l'eau, la vase rejoint vite le fond.
		open_mud = open_wet * (1.0 - open_cloak.w) * (1.0 - smoothstep(1.0, 1.6, -a.y));
		if (open_mud > 0.0) {
			const float REACH = 0.02;
			float clod = open_clods(world.xz);
			vec2 tilt = vec2(open_clods(world.xz + vec2(REACH, 0.0)), open_clods(world.xz + vec2(0.0, REACH))) - clod;
			color = mix(color, open_mire(color, clod, a.y), 0.9 * open_mud);
			// Les rides du limon ne se prennent pour des vaguelettes que de loin : de près, leur grain reste.
			n = normalize(mix(n, base, mix(0.15, 0.75, smoothstep(2.5, 8.0, dist)) * open_mud)
					- vec3(tilt.x, 0.0, tilt.y) * (0.025 / REACH * open_mud * smoothstep(22.0, 6.0, dist)));
			ao *= mix(1.0, 0.60 + 0.40 * clod, open_mud);
		}
#endif
		float ash = site_ash * smoothstep(1.0, 0.5, length(b.xy)) * smoothstep(0.05, 0.2, over);
		if (ash > 0.0) {
			color = mix(color, vec3(0.034, 0.033, 0.034) * (0.8 + 0.4 * tone_noise(world.xz * 11.0)), ash);
			rough = mix(rough, 1.0, ash);
		}
		// Traces : la même carte pour tous les sols, chaque matière en garde sa part.
		float held = traces_mask(world.xz) * smoothstep(46.0, 36.0, dist);
		if (held > 0.0) {
			vec2 at = world.xz;
			float age = traces_at(at).a;
			float soaked = max(smoothstep(0.42, 0.10, over), wx_wetness);
			float moss = part[1] / total;
			float pebbles = part[3] / total;
			float sand = part[4] * (1.0 - soaked) / total;
			float mud = part[4] * soaked / total;
			vec3 kept = trace_kept(TRACE_SOIL, age) * part[0] / total + trace_kept(TRACE_MOSS, age) * moss
					+ trace_kept(TRACE_STONE, age) * part[2] / total + trace_kept(TRACE_PEBBLE, age) * pebbles
					+ trace_kept(TRACE_SAND, age) * sand + trace_kept(TRACE_MUD, age) * mud;
			kept = mix(kept, trace_kept(TRACE_ASH, age), ash);
			// Les bords s'éboulent : la matière meuble mord sur le trait.
			float loose = 0.0008 + 0.0015 * (sand + ash + pebbles) + 0.012 * (part[0] + part[1] + part[3]) / total;
			at += (vec2(tone_noise(at * 47.0), tone_noise(at * 47.0 + 9.0)) - 0.5) * 2.0 * loose;
			// Le regard descend dans le creux : sa paroi proche cache le fond.
			if (trace_relief && dist < 9.0 && kept.x > 0.02) {
				const float FLOOR = 0.07;
				const int STEPS = 14; // sept laissaient des marches sur les parois larges
				vec3 look = normalize(world - CAMERA_POSITION_WORLD);
				vec2 slide = look.xz / max(-look.y, 0.25) * FLOOR / float(STEPS) * smoothstep(9.0, 6.0, dist);
				float above = traces_at(at).r * kept.x; // du regard au fond
				for (int i = 1; i <= STEPS; i++) {
					float below = traces_at(at + slide).r * kept.x - FLOOR * float(i) / float(STEPS);
					if (below < 0.0) {
						at += slide * above / (above - below + 1e-5);
						break;
					}
					above = below;
					at += slide;
				}
			}
			vec4 mark = traces_at(at);
			float reach = 0.006 + 0.008 * moss + 0.004 * smoothstep(3.0, 9.0, dist);
			vec2 e = vec2(reach, 0.0);
			vec2 east = traces_at(at + e.xy).rg;
			vec2 west = traces_at(at - e.xy).rg;
			vec2 south = traces_at(at + e.yx).rg;
			vec2 north = traces_at(at - e.yx).rg;
			vec2 lift = vec2(-kept.x, kept.y);
			vec2 slope = vec2(dot(east - west, lift), dot(south - north, lift)) / (2.0 * reach) * held;
			slope *= min(1.0, mix(1.4, 0.8, moss) / (length(slope) + 1e-4));
			// Neige tassée : une marque de quelques millimètres est une cuvette claire. Pente, ombre et
			// fond montent avec le creux (ou la lèvre) du lieu, pleins dès 3 cm ; le cerne, dès 4.
			float gentle = 1.0;
			float edged = 1.0;
#ifdef OPEN_WORLD
			float snowy = smoothstep(0.45, 0.60, min(open_earth.r, open_earth.b)) * sand;
			vec2 most = max(max(max(east, west), max(south, north)), mark.rg) * kept.xy * vec2(1.0, 10.0);
			float full = max(most.x, most.y);
			gentle = mix(1.0, sqrt(min(full / 0.03, 1.0)), snowy);
			edged = mix(1.0, pow(min(full / 0.04, 1.0), 2.0), snowy);
			// Sable sec : la lèvre a la teinte du sable, à peine plus claire quand elle est haute. La terre
			// et la vase gardent la leur.
			float dune = (sand - snowy) * mix(open_cloak.w, 1.0 - open_soil.z, open_soil.x) * (1.0 - ash);
			edged -= dune * (1.0 - 0.15 * smoothstep(0.002, 0.008, mark.g * kept.y));
			slope *= gentle;
#endif
			float deep = mark.r * kept.x * held;
			float rim = smoothstep(0.0001, 0.0014, mark.g * kept.y * held) * edged;
			float packed = mark.b * held;
			float sunk = smoothstep(0.0005, 0.007, deep) * gentle;
			tracked = sunk;
			// Fond tassé, plus lisse que le sol autour ; lèvre de matière retournée, plus claire à sec.
			float stone = part[2] / total;
			n = normalize(mix(n, base, packed * (0.7 + 0.2 * mud) * (1.0 - pebbles) * (1.0 - stone)) - vec3(slope.x, 0.0, slope.y));
			// Fond tassé : plus sombre et plus lisse en sol humide, à peine marqué en sol sec ; les
			// mottes du bourrelet et du fond gardent le grain.
			float crumb = tone_noise(world.xz * 85.0);
			// Le fond n'est qu'un peu plus sombre (la cendre, elle, découvre un fond clair) : le creux
			// se lit par son relief, pas par sa teinte. Le bourrelet de matière retournée est clair.
			float shade = mix(1.0, kept.z, packed * gentle * mix(mix(0.22, 0.32, soaked), 1.0, ash));
#ifdef OPEN_WORLD
			// Boue et vase (`MUD` de `soil.gd` ; ni sable, ni neige) : sous le pied la terre se tasse,
			// l'eau y remonte. Le fond est bien plus sombre que la surface et ses mottes sont écrasées
			// (`docs/references/traces-au-sol.md`). Les doigts, profonds, sont déjà dans l'ombre : ils foncent
			// moins, comme un fond sous l'eau, qu'`open_bed` a déjà assombri.
			float loam = part[4] / total * max(soaked, max(open_soil.x, open_wet))
					* (1.0 - mix(open_cloak.w, 1.0 - open_soil.z, open_soil.x))
					* (1.0 - smoothstep(0.45, 0.60, min(open_earth.r, open_earth.b))) * (1.0 - ash);
			trodden = smoothstep(0.10, 0.60, loam) * smoothstep(0.1, 0.6, packed) * sunk;
			if (trodden > 0.0) {
				vec3 plain = mix(open_earth.rgb, vec3(0.098, 0.083, 0.060), open_soil.x);
				float clods = dot(color, vec3(0.2126, 0.7152, 0.0722)) / max(dot(plain, vec3(0.2126, 0.7152, 0.0722)), 0.001);
				gleam = trodden * clamp(clods, 0.4, 1.5);
				color /= mix(1.0, clamp(clods, 0.4, 2.0), 0.7 * trodden * (1.0 - open_mud));
				color *= mix(1.0, mix(0.40, 0.55, max(open_mud, smoothstep(1.0, 1.3, -a.y))), trodden * (1.0 - 0.35 * smoothstep(0.012, 0.048, deep)));
			}
#endif
			color *= shade * (1.0 + mix(0.9, 0.6, soaked) * rim * (0.5 + crumb) * (1.0 - 0.85 * pebbles));
			// Plus le creux est profond, plus il découvre de matière humide.
			color *= 1.0 - 0.28 * smoothstep(0.012, 0.048, deep) * (1.0 - ash);
			// Relief : la paroi tournée vers le soleil s'éclaire, l'autre s'assombrit, et le bord qui
			// domine porte son ombre sur le fond. Sans soleil il reste la pente dans la normale.
			float lit = smoothstep(0.02, 0.2, trace_sun.y) * held;
			float facing = clamp(dot(-slope, trace_sun.xz / max(length(trace_sun.xz), 0.01)), -1.0, 1.0);
			// L'ombre d'une motte tombe à côté d'elle : on regarde aussi un peu vers le soleil.
			float near_heap = traces_at(at + trace_sun.xz * 0.04).g;
			float hidden = sunk + rim + near_heap > 0.0 ? trace_shade(at, kept.xy) * lit * gentle : 0.0;
			color *= (1.0 + 0.26 * facing * lit) * (1.0 - 0.22 * hidden);
			color *= 1.0 - 0.10 * smoothstep(0.3, 1.2, length(slope)) * (1.0 - ash);
#ifdef OPEN_WORLD
			gleam *= max(hidden, max(-facing, 0.0) * lit);
#endif
			rough = mix(rough, 0.55, packed * soaked * (1.0 - ash) * 0.7);
			ao *= (1.0 - 0.10 * sunk) * (1.0 - 0.25 * hidden);
			// Litière, mousse, herbe, galets : ce qui est couché ou retourné sous le pied fonce par
			// endroits, brin à brin et pierre à pierre ; un aplat se lirait comme une gommette posée.
			float bruised = smoothstep(0.1, 0.6, packed) * (1.0 - ash) * mix(0.35, 1.0, smoothstep(0.3, 0.7,
					tone_noise(world.xz * 53.0) * 0.6 + tone_noise(vec2(world.z, -world.x) * 131.0 + 5.0) * 0.4));
			float soft_veg = (part[0] + part[1]) / total * bruised;
			color *= mix(vec3(1.0), vec3(0.62, 0.55, 0.42), soft_veg);
			n = normalize(mix(n, base, soft_veg * 0.3));
			// Galets : on ne creuse pas, on déplace. Les pierres du lit sont enfoncées et retournées, une
			// à une (cellules de 4 cm), leur dessous sombre et humide paraît ; des graviers chassés font
			// un cordon clair autour.
			float bed = pebbles * smoothstep(0.1, 0.6, packed);
			if (pebbles * (packed + rim) > 0.001) {
				vec2 turned = vec2(world.x * 0.8 - world.z * 0.6, world.x * 0.6 + world.z * 0.8);
				float stones = tone_noise(turned * 24.0) * 0.6 + tone_noise(world.xz * 41.0) * 0.4;
				float wetted = bed * mix(0.7, 1.0, smoothstep(0.35, 0.6, stones));
				// Le dessous n'a ni lichen ni poussière : plus sombre, plus brun, à peine luisant.
				color *= mix(vec3(1.0), vec3(0.34, 0.30, 0.26), wetted);
				rough = mix(rough, 0.65, wetted);
				float gravel = pebbles * rim * smoothstep(0.35, 0.6, tone_noise(turned * 90.0));
				color = mix(color, color * 1.7 + 0.05, gravel);
				n = normalize(n - vec3(slope.x, 0.0, slope.y) * pebbles * 0.8);
			}
			// Roche : ni creux ni bourrelet, la matière est abîmée. Le lichen part par plaques
			// irrégulières et laisse la pierre plus claire, le reste est meurtri ; bord rongé, poussière
			// et éclats. Tout part de la couleur en place : aucune teinte posée par-dessus.
			float scarred = part[2] / total * held * exp(-age / 200.0);
			if (scarred > 0.001 && mark.b + mark.g > 0.0) {
				vec2 turned = vec2(world.x * 0.8 - world.z * 0.6, world.x * 0.6 + world.z * 0.8);
				// Deux trames croisées : une seule laisse voir ses cases.
				float fine = tone_noise(turned * 61.0) * 0.5 + tone_noise(world.xz * 143.0) * 0.3
						+ tone_noise(vec2(turned.y, -turned.x) * 233.0 + 3.0) * 0.2;
				float worn = smoothstep(0.25, 0.55, mark.b + (fine - 0.5) * 0.45) * scarred;
				float plate = smoothstep(0.38, 0.60,
						tone_noise(turned * 19.0) * 0.45 + tone_noise(world.xz * 43.0) * 0.3 + fine * 0.25);
				float dust = smoothstep(0.00003, 0.0004, mark.g) * scarred * (1.0 - worn);
				float grey = dot(color, vec3(0.2126, 0.7152, 0.0722));
				// La pierre mise à nu : le lichen sombre et la mousse partent, le contraste tombe.
				vec3 naked = vec3(grey * 0.8 + 0.072) * vec3(1.14, 1.0, 0.8);
				color = mix(color, color * 1.35 + 0.006, worn * 0.6);
				color = mix(color, naked, worn * smoothstep(0.45, 0.75, plate + (fine - 0.5) * 0.6) * 0.85);
				// Grain cassé : piqûres sombres et rares éclats clairs.
				color *= 1.0 - 0.55 * worn * smoothstep(0.38, 0.22, fine);
				color += vec3(0.10, 0.095, 0.08) * worn * smoothstep(0.68, 0.80, fine);
				color = mix(color, color * 1.3 + 0.01, dust * smoothstep(0.4, 0.7, fine));
				rough = mix(rough, 0.95, max(worn, dust));
			}
			// Boue : parois et lèvres luisantes, et l'eau remonte au fond.
			float slick = mud * max(sunk, rim);
			rough = mix(rough, 0.30, slick * 0.8);
			wet = max(wet, slick * 0.25);
			seep = mud * smoothstep(0.035, 0.075, deep) * 0.45 * max(smoothstep(0.30, 0.10, over), wx_puddle);
		}
		// Mouillé : une matière poreuse (limon, litière) fonce bien plus qu'une roche, et sa teinte
		// se sature (Lagarde, surfaces mouillées).
		float porous = (part[0] * 0.9 + part[1] * 0.6 + part[2] * 0.35 + part[3] * 0.4 + part[4]) / total;
		color *= mix(1.0, mix(0.74, 0.40, porous), wet);
		color = max(mix(vec3(dot(color, vec3(0.2126, 0.7152, 0.0722))), color, 1.0 + 0.25 * wet), vec3(0.0));
		// Film d'eau : presque un miroir juste au-dessus de la ligne, puis de moins en moins.
		float film = smoothstep(0.55, 1.0, wet) * smoothstep(0.16, 0.0, over);
#ifdef OPEN_WORLD
		unwet = rough;
		drowned = open_bed_matte * smoothstep(1.02, 1.15, -a.y);
#endif
		rough = mix(rough, mix(0.8, 0.25, smoothstep(-0.02, 0.03, over)), wet * 0.85);
		rough = mix(rough, 0.16, film * (0.35 + 0.65 * smoothstep(0.55, 0.3, skins[4].h)) * step(0.02, w[4]));
#ifdef OPEN_WORLD
		// Trempée mais trouble : le ciel n'y fait qu'un lustre, l'eau seule est un miroir.
		rough = mix(rough, mix(0.52, 0.40, smoothstep(0.5, 1.0, -a.y)), 0.9 * open_mud);
#endif
		n = normalize(mix(n, base, film * 0.35));
	}
	// Pluie : sol assombri et lustré, puis flaques dans les replats bas.
	float rained = wx_wetness;
#ifdef OPEN_WORLD
	// Sous le toit du gîte, le sol reste sec : ni pluie, ni flaque.
	float open_roof = smoothstep(shelter.z - 0.5, shelter.z, distance(world.xz, shelter.xy));
	rained *= open_roof;
#endif
	color *= mix(1.0, 0.60, rained);
	rough = mix(rough, 0.35, rained * 0.65);
	rough = max(rough, 0.45 * rained);
	float splat = 0.0;
	float standing = seep;
	float melted = 0.0; // flaque libre : la vieille neige du lieu y a fondu
#ifdef OPEN_WORLD
	float open_sheet = 0.0; // la même, et la normale de son eau, pour le reflet du ciel
	vec3 open_still = vec3(0.0, 1.0, 0.0);
#endif
	color *= mix(1.0, 0.45, seep);
	rough = mix(rough, 0.06, seep);
	n = normalize(mix(n, vec3(0.0, 1.0, 0.0), seep));
	// Impacts sur le sol mouillé, hors des flaques : petits éclats de ronds, au près seulement.
	// Sous le toit du gîte, aucune goutte ne touche le sol.
	float dry = step(shelter.z, distance(world.xz, shelter.xy));
	if (!far_ground && wx_rain > 0.01 && dist < 14.0) {
#ifdef OPEN_WORLD
		splat = smoothstep(0.4, 1.0, length(rain_dimples(world.xz * 2.1 + 2.0, TIME * 1.3, wx_rain * 0.35))) * smoothstep(7.0, 2.0, dist) * 0.25 * dry;
#else
		splat = smoothstep(0.4, 1.0, length(rain_rings(world.xz * 3.3 + 2.0, TIME * 1.3, wx_rain * 0.7))) * smoothstep(14.0, 4.0, dist) * 0.85 * dry;
#endif
	}
	if (!far_ground && wx_puddle > 0.001 && over > 0.0) {
#ifdef OPEN_WORLD
		vec3 open_water = open_puddle(world.xz, wx_puddle * open_roof, over, tracked);
		float pool = open_water.x;
		// Autour de l'eau, un bord détrempé qui se fond dans le sol.
		color *= mix(1.0, 0.74, open_water.y);
		rough = mix(rough, 0.32, 0.7 * open_water.y);
#else
		float pool = puddle_at(world.xz, b.xy, over, tracked);
#endif
		standing = max(standing, pool);
		melted = smoothstep(0.02, 0.35, pool);
		if (pool > 0.0) {
			vec3 still = vec3(0.0, 1.0, 0.0);
			float still_rough = 0.03;
#ifdef OPEN_WORLD
			if (wx_rain > 0.01) {
				// Au-delà de quelques mètres, les ronds passent sous le pixel : l'eau est dépolie d'autant.
				float open_near = smoothstep(9.0, 3.5, dist);
				still_rough = mix(0.03, mix(0.16, 0.05, open_near), dry);
				if (open_near > 0.0) {
					vec2 ring = (rain_dimples(world.xz, TIME, wx_rain) + rain_dimples(world.xz * 0.8 + 7.3, TIME * 0.9, wx_rain) * 0.8) * open_near * dry;
					still = normalize(vec3(ring.x * 0.85, 1.0, ring.y * 0.85));
					splat = smoothstep(0.35, 1.1, length(ring)) * 0.08 * pool;
				}
			}
#else
			if (wx_rain > 0.01 && dist < 14.0) {
				vec2 ring = rain_rings(world.xz, TIME, wx_rain) * dry;
				still = normalize(vec3(ring.x * 0.55, 1.0, ring.y * 0.55));
				splat = smoothstep(0.15, 0.9, length(ring)) * smoothstep(14.0, 5.0, dist) * pool;
			}
#endif
#ifdef OPEN_WORLD
			// Le fond : la boue trempée, que l'eau trouble couvre peu à peu.
			color = mix(color, mix(color * 0.85, vec3(0.026, 0.020, 0.013), 0.75 * open_water.z), pool);
			open_sheet = pool;
			open_still = still;
#else
			color = mix(color, color * 0.22, pool);
#endif
			rough = mix(rough, still_rough, pool);
			n = normalize(mix(n, still, pool));
			ao = mix(ao, 1.0, pool);
		}
	}
	float white = max(snow_cover(world, base.y), frost_at(world, base.y) * (1.0 - melted)) * smoothstep(0.0, 0.12, over);
	if (white > 0.0) {
		// Le fond des empreintes reste tassé, ombré de bleu.
		vec3 snow = SNOW_TINT * (0.92 + 0.16 * tone_noise(world.xz * 2.3));
		color = mix(color, mix(snow, vec3(0.20, 0.25, 0.36), smoothstep(0.02, 0.4, tracked)), white);
		rough = mix(rough, 0.6, white);
		float drift = tone_noise(world.xz * 2.6) - tone_noise(world.xz * 2.6 + vec2(0.35, 0.0));
		float drift_z = tone_noise(world.xz * 2.6) - tone_noise(world.xz * 2.6 + vec2(0.0, 0.35));
		n = normalize(mix(n, normalize(base + vec3(drift, 0.0, drift_z) * 0.35), white * (1.0 - smoothstep(0.1, 0.5, tracked))));
		ao = mix(ao, mix(0.85, 1.0, b.z), white * (1.0 - tracked * 0.6));
	}
	// Ombre douce du corps, calculée : la créature touche le sol même hors du soleil.
	vec3 away = walker.xyz + vec3(0.0, walker.w * 0.75, 0.0) - world;
	float gap = dot(away, away) / (walker.w * walker.w);
	ao *= 1.0 - 0.62 / (1.0 + gap * gap * 0.55) * step(gap, 30.0);
	ALBEDO = color;
	EMISSION = vec3(0.13, 0.155, 0.18) * splat * ring_light * (1.0 - white);
	ROUGHNESS = rough;
	// Un film mince éteint le reflet ; une flaque, elle, est un vrai plan d'eau.
	SPECULAR = mix(0.35 * (1.0 - 0.65 * rained), 0.6, standing * (1.0 - white));
#ifdef OPEN_WORLD
	// Une flaque renvoie 2 % de ce qui est au-dessus d'elle, comme toute eau : 0,354 ici. En dessous, le moteur plafonne
	// aussi le reflet rasant (50 fois ces 2 %) : à 0,28, il en perdait 37 %, et l'eau avait l'air de goudron.
	SPECULAR = mix(SPECULAR, 0.354, melted * (1.0 - white));
	SPECULAR *= 1.0 - 0.35 * open_mud;
	// Le fond luit, mais ce reflet ne doit pas le blanchir ; l'eau qui y remonte garde le sien.
	SPECULAR *= 1.0 - 0.55 * trodden * (1.0 - standing);
	// À l'ombre du bord, le soleil ne le blanchit plus : la vase mouillée y rend le ciel, un peu plus sur ses
	// grains que dans leurs creux. Sans cela le fond, à contre-jour, était un trou noir.
	gleam *= (1.0 - white) * (1.0 - standing);
	SPECULAR = mix(SPECULAR, 0.5, 0.6 * gleam);
	ROUGHNESS = mix(rough, min(rough, 0.30), 0.6 * gleam);
	// Un sable mouillé luit par le film d'eau qui le couvre ; noyé, il n'a plus de film. Entre l'eau et le quartz il
	// ne reste qu'un huitième du reflet, sur le grain nu : sans cela, chaque ride du fond luisait comme du cuir. Le
	// soleil y descend aussi plus droit, et creuse moins le relief.
	ROUGHNESS = mix(ROUGHNESS, max(unwet, 0.80), drowned);
	SPECULAR = mix(SPECULAR, 0.18, drowned);
	n = normalize(mix(n, base, 0.45 * drowned));
#endif
	sun_specular = SPECULAR;
#ifdef OPEN_WORLD
	// Sous la pluie, son reflet du ciel est calculé ici, et celui du moteur coupé d'autant ; le soleil garde le sien.
	open_sheet *= pool_sky_low.a * (1.0 - white);
	if (open_sheet > 0.0) {
		vec4 mirror = open_mirror(normalize(CAMERA_POSITION_WORLD - world), open_still, open_shade(world.xz));
		EMISSION += mirror.rgb * open_sheet;
		ALBEDO *= 1.0 - mirror.a * open_sheet;
		SPECULAR *= 1.0 - open_sheet;
	}
	sun_specular *= 1.0 - 0.6 * gleam; // le soleil, lui, n'y entre pas
#endif
	AO = ao;
	AO_LIGHT_AFFECT = 0.4;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}

#include "surface_light.gdshaderinc"
