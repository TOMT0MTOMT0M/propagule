shader_type spatial;
// La mer du monde ouvert, en simple : une nappe plate, deux houles fines qui défilent, le ciel du
// jeu en reflet et un bord clair là où l'eau est mince. Les motifs divisent 1 536 m : un
// recentrage ne se voit pas. Écrit sa profondeur : sans cela, les passes d'image lisent le fond.
render_mode ambient_light_disabled, cull_disabled, specular_schlick_ggx, depth_draw_always;

#include "res://landscape/shaders/atmosphere.gdshaderinc"
#include "res://landscape/shaders/sky_baked.gdshaderinc"
#include "res://world/shaders/glass_line.gdshaderinc"
// `BARE` : aucun fond de mer n'est dessiné, seule la mer lointaine peut se voir. Ni image ni profondeur lues :
// une seule matière qui les lit, même cachée par une colline, les fait copier en entier à chaque image.
#ifdef UNDER
#ifdef BARE
#undef BARE
#endif
#include "res://world/shaders/under_surface.gdshaderinc"
#endif
// Les ondes des corps, bêtes comprises : `open_sea.gd` pose cette variante dès que l'un d'eux est à l'eau.
#ifdef STIR
#include "res://landscape/shaders/water_stir.gdshaderinc"
#endif

uniform sampler2D ripples : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
#ifndef BARE
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
#endif
uniform vec3 sun_dir = vec3(0.0, 0.2, -1.0); // posé par shore/day_light.gd
uniform float sky_gain = 1.0;
#ifndef BARE
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float sea_thin = 1.0; // part du fond qu'on voit : 0, l'eau de `BARE` ; on passe de l'une à l'autre en fondu
#endif
uniform bool sea_absorbs = true; // faux (`--sea-absorb=off`) : le voile gris-vert d'avant
// 1 : la mer reflète le ciel qu'on voit, nuages et nuit compris ; 0 (`--sea-sky=off`) : le seul air du
// soleil, rouge ou noir une fois qu'il est couché.
uniform float sea_sky = 0.0;
// 1 : la mer va jusqu'à l'horizon ; où la carte du monde a de la terre, la nappe est peinte en terre, à plat ; 0
// (`--far-sea=off`, ou carte pas encore prête) : le carré d'avant.
uniform float sea_reach = 0.0;
// `soil_maps.gd`, `coast` : la part de plage et, en alpha, de mer, autour de chaque case de 48 m.
uniform sampler2D sea_map : hint_default_black, filter_linear, repeat_enable;
// Les mêmes cartes que le sol : `earth` (terre nue) et `lawn` (part couverte, taille, sécheresse, bois).
uniform sampler2D land_soil : hint_default_black, filter_linear, repeat_enable;
uniform sampler2D land_grass : hint_default_black, filter_linear, repeat_enable;
// L'air qui éclaire le sol dessiné, pris à l'environnement : couleur d'ambiance, puis part du ciel.
uniform vec4 land_air = vec4(0.0);
uniform vec2 sea_home; // l'origine de Godot dans la carte du monde (m)
uniform vec2 sea_window; // coin du sol dessiné, repère de Godot (m)
// Ses neuf morceaux : 1 là où le vrai sol est posé et descend sous la mer, il dit alors seul où est l'eau. À 0,
// morceau attendu ou pays sec, la carte décide : jamais d'eau à la place d'un pays qui n'est pas encore là.
uniform int sea_floor_at[9];
const vec2 SEA_WORLD = vec2(64512.0, 32256.0);
const float SEA_CHUNK = 768.0; // côté d'un morceau, trois par côté, comme `drawn_corner` des lacs
// Un trait de côte droit passe à 0,5 ; un peu moins, pour que les baies étroites ne se bouchent pas.
const float SEA_SHORE = 0.46;
// D'ici à là (m), mer et terre s'effacent devant le ciel, qui garde sous l'horizon la couleur qu'il y a (`sky_rim`).
const vec2 SEA_FADE = vec2(5000.0, 9000.0);
const float LAND_DULL = 5.0; // ce que la nuit retire aux sols pâles du lointain
const float SEA_NEAR = 1536.0; // demi-côté du carré d'avant (`HALF`)
// Au-delà, un sommet est ramené vers l'œil à cette distance, sans bouger à l'écran : la caméra ne porte qu'à
// 6 000 m. La brume du moteur s'arrête donc là, et la nuit s'y compense.
const float SEA_DRAWN = 5000.0;
// Ce que la brume de distance prend à la mer et non au ciel (1/m, `AIR_DENSITY` du paysage).
const float AIR = 0.00036;
// Ce que l'eau de mer prend à la lumière par mètre : le rouge d'abord. Le corps qui s'enfonce et le sable du
// fond virent au bleu-vert puis s'éteignent, au lieu de pâlir sous un voile.
const vec3 SEA_ABSORB = vec3(0.45, 0.16, 0.13);
// Sa couleur propre, là où l'on ne voit plus le fond.
const vec3 SEA_DEEP = vec3(0.018, 0.055, 0.065);
// La ligne d'eau de la plongée (`open_dive.gd`, `glass_line.gdshaderinc`) : la nappe s'arrête juste dessus. Rayon
// (y) nul hors d'un passage : rien n'est coupé.
uniform vec4 glass_line = vec4(0.0);
uniform float glass_phase = 0.0;

global uniform float wx_cloud;
global uniform float wx_fog;
varying vec3 world;
varying flat vec3 sky_above; // le ciel qui éclaire l'eau, le même pour toute la nappe
varying flat float sky_time;
varying flat float beyond; // 1 : hors du carré d'avant, là où `world` n'est que dans la bonne direction

// La houle fait papilloter les étoiles : la mer a son propre éclat d'étoiles, nul (`open_sea.gd`).
#define star_light sea_star_light
#define TIME sky_time
#include "res://landscape/shaders/night_sky.gdshaderinc"
#undef TIME
#undef star_light

// La terre que l'on ne dessine pas, vue de loin : bois sombres, prés, herbe sèche, sable ou roche.
vec3 land_tint(vec2 at, float beach) {
	vec4 turf = textureLod(land_grass, at, 0.0);
	vec3 blade = mix(vec3(0.075, 0.095, 0.035), vec3(0.235, 0.178, 0.100), smoothstep(0.25, 0.95, turf.z));
	vec3 tint = mix(textureLod(land_soil, at, 0.0).rgb, blade, clamp(turf.x, 0.0, 1.0) * 0.85);
	tint = mix(tint, vec3(0.030, 0.042, 0.022), smoothstep(0.2, 0.9, turf.w) * 0.85);
	return mix(tint, vec3(0.345, 0.298, 0.228), beach);
}

// Ce que renvoie un rayon parti de l'eau. La lune n'y est pas : son éclat vient de la lumière elle-même.
vec3 sea_mirror(vec3 ray) {
	vec3 color = vec3(0.0);
	if (night < 0.999 || sea_sky < 0.5) {
		color = sky_light_baked(ray, sun_dir, 6) * sky_gain;
		if (sea_sky > 0.5) {
			color = sky_cover(ray, color) / max(night_gain, 0.01);
		}
	}
	if (night > 0.0 && sea_sky > 0.5) {
		vec3 dark = night_sky(ray, 0.004, 0.0);
		if (aurora > 0.0) {
			dark += aurora_mirror(ray) * aurora * aurora_veil();
		}
		color = mix(color, dark, night);
	}
	return color;
}

void vertex() {
	// Les sommets du lointain se reconnaissent à leur hauteur (`_wide_sheet`) ; vue d'en dessous, la mer n'en a pas.
	beyond = step(VERTEX.y, -0.5);
	VERTEX.y = 0.0;
#ifdef UNDER
	float reach = 0.0;
#else
	float reach = sea_reach;
#endif
	if (reach < 0.5) {
		VERTEX.xz = clamp(VERTEX.xz, vec2(-SEA_NEAR), vec2(SEA_NEAR));
	}
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (beyond > 0.5 && reach > 0.5) {
		vec3 away = world - CAMERA_POSITION_WORLD;
		float apart = length(away);
		if (apart > SEA_DRAWN) {
			world = CAMERA_POSITION_WORLD + away * (SEA_DRAWN / apart);
			VERTEX = world - MODEL_MATRIX[3].xyz; // la nappe n'est ni tournée ni étirée
		}
	}
	sky_time = TIME;
	vec3 high = normalize(vec3(0.3, 0.9, 0.3));
	sky_above = sky_light_baked(high, sun_dir, 6) * sky_gain;
	if (night > 0.0 && sea_sky > 0.5) {
		sky_above = mix(sky_above / max(night_gain, 0.01), night_sky(high, 0.01, 0.0), night);
	}
}

void fragment() {
	vec3 glass_up = vec3(INV_VIEW_MATRIX[0].y, INV_VIEW_MATRIX[1].y, INV_VIEW_MATRIX[2].y);
	if (glass_hides(CAMERA_POSITION_WORLD.y - world.y, normalize(VERTEX), glass_up, glass_line, glass_phase)) {
		discard;
	}
	vec3 sight = normalize(world - CAMERA_POSITION_WORLD);
	float drawn = length(VERTEX);
	// Le point de la mer que l'on regarde et sa distance : au loin, la nappe n'est plus à sa place.
	vec3 spot = world;
	float far = drawn;
	if (beyond > 0.5) {
		far = abs(CAMERA_POSITION_WORLD.y - MODEL_MATRIX[3].y) / max(abs(sight.y), 0.000001);
		spot = CAMERA_POSITION_WORLD + sight * far;
	}
	// Mètres d'eau traversés par le regard, puis hauteur d'eau.
#ifdef BARE
	float through = 10000.0;
#else
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_map, SCREEN_UV).r, 1.0);
	float through = max(length(behind.xyz / behind.w) - drawn, 0.0);
#endif
	float deep = through * max(abs(sight.y), 0.12);
	vec2 small = texture(ripples, spot.xz / 6.0 + TIME * vec2(0.031, 0.017)).xy;
	vec2 large = texture(ripples, spot.xz / 24.0 - TIME * vec2(0.009, 0.013)).xy;
	vec2 tilt = (small + large - 1.0) * 0.32 / (1.0 + far * 0.012);
#ifdef STIR
	float foot = length(fwidth(spot.xz));
	vec4 stirred = water_stirred(spot.xz, foot);
	tilt += stirred.xy;
#endif
	vec3 up = normalize(vec3(tilt.x, 1.0, tilt.y));
#ifdef UNDER
	vec3 out_way;
	float window = under_window(sight, up, out_way);
	NORMAL = -normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
	ALBEDO = vec3(0.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	vec3 lit = under_light(sight, up, out_way, sea_mirror(out_way), window, sun_dir);
	vec4 face = under_face(SCREEN_UV, CAMERA_POSITION_WORLD, world, up, lit, window, PROJECTION_MATRIX * VIEW_MATRIX, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	EMISSION = face.rgb;
	ALPHA = face.a;
#else
	// Hors du sol dessiné, rien ne dit plus où est la terre : la carte du monde, si. `open` : part de mer.
	float open = 1.0;
	float beach = 0.0;
	float shown = 1.0;
	vec2 at = (spot.xz + sea_home) / SEA_WORLD;
	at.y = clamp(at.y, 0.001, 0.999);
	if (sea_reach > 0.5) {
		shown = 1.0 - smoothstep(SEA_FADE.x, SEA_FADE.y, far);
		if (shown < 0.004) {
			discard;
		}
		vec4 coast = textureLod(sea_map, at, 0.0);
		float share = coast.a;
		// Le trait de côte, large d'un pixel au moins : fin, il papilloterait au loin.
		float blur = clamp(fwidth(share), 0.02, 0.45);
		ivec2 part = ivec2(floor((spot.xz - sea_window) / SEA_CHUNK));
		bool told = false;
		if (min(part.x, part.y) >= 0 && max(part.x, part.y) <= 2) {
			told = sea_floor_at[part.y * 3 + part.x] != 0;
		}
		if (!told) {
			open = smoothstep(SEA_SHORE - blur, SEA_SHORE + blur, share);
			beach = clamp(coast.r, 0.0, 1.0) * smoothstep(0.30, 0.42, share);
		}
	}
	// Pas d'ondes sur la terre.
	tilt *= open;
	up = normalize(vec3(tilt.x, 1.0, tilt.y));
	float fresnel = 0.02 + 0.98 * pow(1.0 - clamp(-dot(sight, up), 0.0, 1.0), 5.0);
	// Au loin, la houle non résolue incline le miroir : la mer reste plus sombre que l'horizon.
	// De nuit, elle rejoint le ciel juste au-dessus d'elle : plus sombre, elle y ferait une ligne noire.
	float dark = night * sea_sky;
	fresnel *= mix(1.0, mix(0.62, 1.0, dark), smoothstep(20.0, 400.0, far));
	vec3 ray = reflect(sight, up);
	ray.y = abs(ray.y);
	if (open < 0.01) {
		ray = normalize(vec3(sight.x, 0.004, sight.z)); // la terre ne reflète rien : c'est l'air qui la voile
	}
	vec3 above = sea_mirror(ray);
	float clear = exp(min(drawn, 1600.0) * AIR);
	if (sea_reach > 0.5) {
		// Au loin, la brume de nuit ajoute sa propre clarté, un cinquième de celle du ciel à l'horizon.
		clear += (exp(min(drawn, SEA_DRAWN) * AIR) - clear) * 0.8;
	}
	vec3 mirror = above * mix(1.0, clear, dark);
	vec3 body = mix(vec3(0.10, 0.19, 0.16), SEA_DEEP, 1.0 - exp(-deep * 0.5));
	NORMAL = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
	ALBEDO = body;
	ROUGHNESS = 0.12;
	SPECULAR = 0.35;
	EMISSION = body * sky_above * 0.8 * (1.0 - fresnel) + mirror * fresnel;
	ALPHA = smoothstep(0.0, 0.05, through);
	if (sea_absorbs) {
		// La lumière descend d'en haut puis remonte vers l'œil : absorbée sur les deux trajets, comme dans les
		// lacs. L'eau ajoute sa couleur à mesure ; très profonde, il ne reste qu'elle, comme avant. Le bord
		// garde son fondu par `ALPHA` : pas de brume comptée deux fois au rivage.
#ifdef BARE
		float haze = 1.0;
		vec3 below = SEA_DEEP * sky_above * 0.8;
#else
		vec3 left = exp(-(through + deep) * SEA_ABSORB) * sea_thin;
		float haze = 1.0 - left.g;
		vec3 below = textureLod(screen, SCREEN_UV, 0.0).rgb * left + SEA_DEEP * sky_above * 0.8 * haze;
#endif
		ALBEDO = SEA_DEEP * haze;
		EMISSION = below * (1.0 - fresnel) + mirror * fresnel;
	} else {
		ALPHA *= max(fresnel, 1.0 - 0.75 * exp(-deep * 1.4));
	}
	// L'eau rend sa couleur vers l'œil à travers sa surface : ce que le miroir prend, elle ne le rend pas.
	// Sans cela, la lune éclairait la mer rasante comme un sol bleu. `dark` : le jour ne change pas.
	ALBEDO *= 1.0 - fresnel * dark;
	if (open < 0.99) {
		// Éclairée comme le sol dessiné : le soleil ou la lune par le moteur, l'air par ce que l'environnement en dit.
		vec3 tint = land_tint(at, beach);
		// Soleil bas ou couché, matin et soir (dès 2 degrés), un sol pâle et sans relief brillerait plus que le vrai,
		// creusé d'ombres : du sable à 0,3 est ramené à 0,12, un bois ne perd qu'un sixième. Plus haut, rien ne change.
		float low = smoothstep(0.12, 0.32, night);
		tint /= 1.0 + low * LAND_DULL * dot(tint, vec3(0.2126, 0.7152, 0.0722));
		vec3 lit = tint * (land_air.rgb + sky_above * 1.4 * land_air.a);
		// La nuit, la brume du moteur est cinq fois plus sombre que le ciel à l'horizon
		// (`weather/open_sky.gd`, `HAZE`) : une terre lointaine y ferait une tache noire. Rien au pied du sol dessiné.
		// Ni à l'aube ni au coucher : la brume y est encore claire, et ce voile rose rendait la terre plus claire que la mer.
		float veil = (exp(min(drawn, SEA_DRAWN) * AIR) - 1.0) * 0.8 * smoothstep(500.0, 1800.0, drawn);
		float thick = smoothstep(0.35, 0.65, night) * (0.5 + 0.5 * smoothstep(1500.0, 3500.0, drawn));
		lit += above * veil * thick * sea_sky;
		ALBEDO = mix(tint, ALBEDO, open);
		EMISSION = mix(lit, EMISSION, open);
		ROUGHNESS = mix(1.0, ROUGHNESS, open);
		SPECULAR *= open;
		ALPHA = mix(1.0, ALPHA, open);
	}
	ALPHA *= shown;
#ifdef STIR
	float froth = stir_froth(spot.xz, stirred.z, foot) * smoothstep(0.0, 0.05, through) * open * shown;
	EMISSION = mix(EMISSION, sky_above * 1.4, froth);
	ALPHA = max(ALPHA, froth);
	ROUGHNESS = mix(ROUGHNESS, 0.8, froth);
#endif
#endif
}
