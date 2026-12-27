shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, world_vertex_coords;
// Écorce calculée (textures de `tools/tree_textures.py`), une par essence, avec une seconde écorce
// fondue selon COLOR.g (haut orange du pin, pied noir du bouleau), mousse au pied côté nord, et le
// mouillé, la neige et le givre comme `solid.gdshader`. Le tronc plie comme le feuillage (foliage.gdshader).

#include "res://landscape/shaders/ground.gdshaderinc"
#include "res://landscape/shaders/wind.gdshaderinc"

uniform sampler2DArray bark_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray bark_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float layer_main = 0.0;
uniform float layer_second = 0.0;
uniform float layer_dead = 9.0;
uniform float moss = 0.5;
// Terre et humus au pied : hauteur la plus grande des langues (m) ; 0 : rien.
uniform float soil_reach = 0.25;
// Enfoncement du tronc par unité de pente (m, `open_woods.gd`, `_sink`) ; négatif : sol plat, pied tel quel.
uniform float foot_sink = -1.0;
// Côté amont, hauteur dont le pied peut monter avec la pente (m) : au-delà, la racine entre dans le sol
// au lieu de le suivre. 0 : elle le suit jusqu'au bout.
uniform float foot_dive = 0.0;
// 0 : la terre couvre l'écorce ; 1 : elle ne prend que dans les creux, les écailles en sortent.
uniform float soil_scales = 0.0;
uniform float sway = 0.3;
uniform vec3 tint = vec3(1.0);

varying float above; // hauteur au-dessus du sol (m) ; loin du pied, au-dessus de l'origine
varying vec3 world_n;
varying float seed;
varying flat vec3 foot;

#include "res://landscape/shaders/cloud_light.gdshaderinc"

// Pente du sol, rangée dans la longueur des axes y et z de l'arbre (`open_woods.gd`, `Rooted`).
const float LEAN_CODE = 0.004;

// Couche le pied sur la pente : ce qui touche l'origine du maillage touche le sol, tout autour du tronc.
// L'effet s'éteint en montant, sans jamais replier la peau. Le tronc seul (COLOR.b nul), pas les branches.
void lay_foot(vec3 o, mat4 model, float fine, inout vec3 at, inout vec3 normal, inout vec3 tangent, inout float high) {
	float size = length(model[0].xyz);
	vec2 lean = (vec2(length(model[1].xyz), length(model[2].xyz)) / size - 1.0) / LEAN_CODE;
	float steep = length(lean);
	float sunk = 0.04 + min(steep, 1.2) * foot_sink * size;
	float span = 0.9 + 1.8 * (sunk + steep * 0.9);
	float t = clamp((at.y - o.y) / span, 0.0, 1.0);
	if (t >= 1.0 || fine > 0.1) {
		return;
	}
	// Carrure de l'arbre, appliquée après ce code : même loi que `PLACE` (forest_skins.gd).
	vec2 build = mix(vec2(0.84, 0.86), vec2(1.12, 1.14), fract(vec2(dot(o.xz, vec2(0.755859375, 0.5703125)), dot(o.xz, vec2(0.412109375, 0.857421875)))));
	float keep = 1.0 - t * t * (3.0 - 2.0 * t);
	float rise = dot(lean, at.xz - o.xz) * build.x;
	// Une racine qui monte avec la pente a le dos plat puis tombe à pic : une boule. En amont, la montée
	// s'essouffle ; le sol, lui, continue et recouvre le bout.
	if (foot_dive > 0.0 && rise > 0.0) {
		float slow = foot_dive / (foot_dive + rise);
		high += keep * rise * (slow - 1.0) / build.y;
		rise *= slow;
		lean *= slow * slow;
	}
	float lift = (sunk - 0.02 + rise) / build.y;
	float fade = -6.0 * t * (1.0 - t) / span * lift;
	at.y += keep * lift;
	// Sous la terre, deux fois plus profond : une bosse du sol ne découvre pas le bout de la peau.
	at.y += min(at.y - keep * lift - o.y, 0.0);
	normal = normalize(normal - vec3(lean.x * keep, fade, lean.y * keep) * normal.y / (1.0 + fade));
	tangent = normalize(tangent + vec3(0.0, dot(lean, tangent.xz) * keep, 0.0));
}

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	seed = fract(dot(o.xz, vec2(0.37109375, 0.712890625)));
	above = VERTEX.y - o.y;
	foot = o;
	if (foot_sink >= 0.0) {
		float high = above;
		lay_foot(o, MODEL_MATRIX, COLOR.b, VERTEX, NORMAL, TANGENT, high);
		above = high;
		// L'ombre est portée par le maillage simple (8 côtés) : entre deux anneaux et deux racines il
		// dépasse de quelques centimètres la peau creuse du vrai pied et la noircissait par points.
		// Dans la passe d'ombre seule (projection droite), le bas du tronc rentre d'autant.
		if (PROJECTION_MATRIX[3][3] > 0.5 && COLOR.b < 0.1) {
			VERTEX -= NORMAL * 0.07 * (1.0 - smoothstep(0.6, 1.6, above));
		}
	}
	world_n = NORMAL;
	float h = max(above, 0.0);
	VERTEX.xz += wind_dir() * wind_gust(o.xz, TIME) * h * h * 0.0012 * sway * wind_power * wind_force();
}

void fragment() {
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	sun_at = world;
	vec2 uv = UV + vec2(seed, seed * 3.0);
	bool dead = COLOR.a > 0.5;
	float main_ = dead ? layer_dead : layer_main;
	vec4 c = texture(bark_color, vec3(uv, main_));
	vec4 n = texture(bark_normal, vec3(uv, main_));
	if (!dead && layer_second != layer_main && COLOR.g > 0.001) {
		vec4 c2 = texture(bark_color, vec3(uv, layer_second));
		// La limite suit les plaques : les plus hautes tiennent le plus longtemps.
		float ragged = tone_noise(vec2(UV.x * 9.0, UV.y * 3.0) + seed * 17.0);
		float k = smoothstep(0.42, 0.58, COLOR.g + (ragged - 0.5) * 0.7 * (1.0 - abs(COLOR.g * 2.0 - 1.0)) + (c2.a - c.a) * 0.15);
		c = mix(c, c2, k);
		n = mix(n, texture(bark_normal, vec3(uv, layer_second)), k);
	}
	// Grandes différences de teinte, d'un arbre à l'autre et le long du tronc.
	vec3 color = c.rgb * tint * mix(0.82, 1.18, seed) * mix(0.8, 1.2, tone_noise(vec2(above * 0.7, UV.x * 4.0 + seed * 9.0)));
	float rough = n.b;
	float fine = COLOR.b;
	vec3 wn = normalize(world_n);
	// Mousse : au pied, côté ombre (nord), dans les creux d'abord.
	float grow = 0.0;
	// Counted from the foot: the pattern stays on the trunk when the origin of the world moves.
	vec3 spot = world - foot + seed * 37.0;
	if (moss > 0.0) {
		float shaded = smoothstep(-0.5, 0.9, -wn.z + 0.3 * wn.x);
		float climb = smoothstep(2.6, 0.0, above) + 0.25 * smoothstep(0.35, 0.0, above);
		float patch_ = tone_noise(spot.xz * 6.0 + spot.y * 4.0) * 0.6 + tone_noise(spot.xy * 17.0 + spot.z * 11.0) * 0.4;
		grow = smoothstep(0.75, 1.0, moss * (climb * (0.35 + 0.65 * shaded)) + (patch_ - 0.5) * 1.1 + (0.5 - c.a) * 0.35 + 0.2);
		grow *= smoothstep(0.0, 0.3, climb);
		vec3 green = mix(vec3(0.028, 0.045, 0.008), vec3(0.11, 0.15, 0.022), tone_noise(spot.xz * 41.0 + spot.y * 37.0)) * site_moss;
		color = mix(color, night_limb(green, 0.8, 6.0), grow); // la nuit, elle perd son vert comme les feuilles
		rough = mix(rough, 0.95, grow);
	}
	// Pied sali : terre sombre, en dégradé, sans tache ni feuille peinte. Le bord monte et descend autour
	// du tronc : ces bruits ne lisent que le plan (xz), y mêler la hauteur les étire en biais.
	float soil = 0.0;
	float contact = 0.0;
	float reach = soil_reach * clamp(1.0 - fine * 1.6, 0.0, 1.0);
	if (reach > 0.01 && above < reach * 2.2) {
		float tongue = tone_noise(spot.xz * 5.0 + 3.1) * 0.65 + tone_noise(spot.xz * 13.0 + 7.7) * 0.35;
		float line = reach * mix(mix(0.4, 0.15, soil_scales), 1.0, smoothstep(0.2, 0.8, tongue));
		// Franche au ras du sol, puis en dégradé ; un peu plus haut dans les creux de l'écorce.
		soil = 1.0 - smoothstep(line * 0.35, line, above + (c.a - 0.5) * mix(0.04, 0.16, soil_scales));
		soil *= mix(mix(0.95, 0.8, smoothstep(0.35, 0.8, c.a)), mix(0.85, 0.25, smoothstep(0.3, 0.6, c.a)), soil_scales);
		// Au-dessus, l'écorce reste un peu assombrie par l'humidité.
		color *= mix(vec3(1.0), vec3(0.74, 0.70, 0.65), 1.0 - smoothstep(0.0, line * 2.2, above));
		// Les tout derniers centimètres sont noircis comme le creux entre deux feuilles, sur une hauteur
		// inégale : l'arête du tronc ne se lit plus. Le sol est à 2 cm au-dessus de l'origine.
		float fringe = tone_noise(spot.xz * 22.0 + 1.7);
		contact = 1.0 - smoothstep(0.02, mix(0.04, 0.085, fringe), above);
		// `site_soil` corrige la photographie de la litière, il n'est pas une couleur de terre : on en
		// garde la clarté et un peu de la teinte. En entier, il poussait ce brun à l'orange vif.
		float bright = dot(site_soil, vec3(0.2126, 0.7152, 0.0722));
		// La terre ne prend pas l'ombre peinte du pied (`COLOR.r`) : avec le contact et l'occlusion, il ne
		// restait que 1 % de lumière.
		vec3 earth = vec3(0.050, 0.038, 0.028) / max(COLOR.r, 0.5) * min(mix(vec3(bright), site_soil, 0.25), vec3(1.6)) * mix(0.75, 1.15, c.a);
		color = mix(color, earth, soil) * mix(1.0, 0.5, contact);
		rough = mix(rough, 0.95, soil);
	}
	color *= COLOR.r;
	color *= mix(1.0, 0.5, wx_wetness);
	rough = mix(rough, 0.42, wx_wetness * 0.7);
	float white = max(snow_cover(world, wn.y), frost_at(world, wn.y - 0.05));
	color = mix(color, SNOW_TINT, white);
	rough = mix(rough, 0.7, white);
	ALBEDO = color;
	ROUGHNESS = rough;
	SPECULAR = 0.3 * (1.0 - 0.5 * wx_wetness);
	sun_specular = SPECULAR;
	// Entre deux racines, la lumière vient surtout d'en haut : la normale s'y penche. Sans cela, lumière
	// rebondie et occlusion s'additionnaient en un trou noir à l'ombre.
	if (foot_sink >= 0.0 && fine < 0.1) {
		vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
		NORMAL = normalize(NORMAL + up * 0.8 * (1.0 - smoothstep(0.05, 0.55, above)));
	}
	NORMAL_MAP = vec3(mix(n.rg, vec2(0.5), max(fine * 0.6, max(grow * 0.5, soil * 0.25 * (1.0 - soil_scales)))), 1.0);
	NORMAL_MAP_DEPTH = 1.3;
	AO = mix(0.45, 1.0, smoothstep(0.0, 0.55, c.a)) * mix(1.0, 0.5, contact);
	AO_LIGHT_AFFECT = 0.45;
}

#include "res://landscape/shaders/surface_light.gdshaderinc"
