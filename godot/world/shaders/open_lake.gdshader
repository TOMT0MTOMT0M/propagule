shader_type spatial;
// Un lac du monde ouvert, d'après la mer (`open_sea.gdshader`) et l'eau de la rive
// (`landscape/shaders/water.gdshader`) : une nappe calme, le fond réfracté et absorbé, le ciel complet
// et les rives en reflet. Tout motif divise 1 536 m, ou se lit modulo ce pas : un recentrage ne se
// voit pas. Écrit sa profondeur : sans cela, les passes d'image lisent le fond.
render_mode ambient_light_disabled, cull_disabled, specular_schlick_ggx, depth_draw_always;

#include "res://landscape/shaders/weather.gdshaderinc"
#include "res://landscape/shaders/tone.gdshaderinc"
#include "res://landscape/shaders/atmosphere.gdshaderinc"
#include "res://landscape/shaders/sky_baked.gdshaderinc"
#include "res://world/shaders/glass_line.gdshaderinc"
#ifdef UNDER
#include "res://world/shaders/under_surface.gdshaderinc"
#endif
// Les ondes des corps, bêtes comprises : `open_lakes.gd` pose cette variante dès que l'un d'eux est à l'eau.
#ifdef STIR
#include "res://landscape/shaders/water_stir.gdshaderinc"
#endif

const float OPEN_STEP = 1536.0;

uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D ripples : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// Ceux de la mer, recopiés par `open_lakes.gd`.
uniform vec3 sun_dir = vec3(0.0, 0.2, -1.0);
uniform float sky_gain = 1.0;
uniform float ring_light = 1.0;
uniform int reflection_steps = 22;
uniform float glint_gain = 0.55; // force du chemin de lune et du scintillement du soleil
uniform float sky_reflection = 1.0; // 0 (profil « bas ») : le seul dégradé d'atmosphère
// Morceaux moyens du sol dessiné : coin de la fenêtre (repère de Godot), et ceux qui sont là.
uniform vec2 drawn_corner;
uniform int drawn_at[9];
// Le corps dans l'eau : place (repère de Godot), vitesse (m/s), et force de son onde, 0 à sec.
uniform vec2 drawn_body;
uniform vec2 drawn_body_speed;
uniform float drawn_body_wave = 0.0;
// Les corps qui se reflètent : combien, milieu et rayon (repère de Godot, m), puis le panneau debout où
// on les lit, passant par ce milieu : sa normale (x, z) et l'épaisseur du corps autour (m).
uniform int drawn_bodies = 0;
uniform vec4 drawn_ball[4];
uniform vec3 drawn_panel[4];
// Faux : le reflet d'avant (`--water-stir=off`), corps étirés et éclats de ciel compris.
uniform bool drawn_whole = true;
// Faux : là où un corps cache la berge, le reflet garde le ciel, comme avant (`--bank-mirror=off`).
uniform bool drawn_bank = true;
// Faux : cette berge commence et finit d'un coup, comme avant (`--bank-fade=off`).
uniform bool drawn_fade = true;
// Part de la lumière que l'eau profonde rend de nuit : 1, ou 0 pour l'eau d'avant, noire de près (`--night-body=off`).
uniform float drawn_night_body = 1.0;
// Où, et de combien : sinus de la plongée du regard où elle commence, où elle est entière, sa force, et la part du
// fond, qui rend ce que l'eau mince ne rend pas. Ici, l'eau d'avant (`--night-water=off`) ; `open_lakes.gd` la règle.
uniform vec4 drawn_night_glow = vec4(0.34, 0.60, 1.0, 0.0);
// Faux : le soleil d'avant sur l'eau, en rubans (`--sun-path=off`).
uniform bool drawn_facets = true;
// Faux : un pas du reflet ne lit qu'un point, et saute une fois sur deux une feuille mince (`--thin-mirror=off`).
uniform bool drawn_thin = true;
// Vasque sur sable pâle, de 0 à 1 : un bord net et un filet de lumière au fond. 0 pour un lac et sur terre sombre.
instance uniform float drawn_pool = 0.0;
// La ligne d'eau de la plongée (`open_dive.gd`, `glass_line.gdshaderinc`) : la nappe s'arrête juste dessus. Rayon
// (y) nul hors d'un passage : rien n'est coupé.
uniform vec4 glass_line = vec4(0.0);
uniform float glass_phase = 0.0;

// Eau douce chargée d'humus : le bleu part d'abord, puis le rouge ; elle tire sur le brun-vert.
const vec3 ABSORB = vec3(0.50, 0.38, 0.60);
const vec3 MURK = vec3(0.022, 0.034, 0.024);
// Le fond tire vers la vase dès qu'il est profond : reste d'avant la marque des lacs (`pools::flood`).
const vec3 SILT = vec3(1.10, 0.98, 0.70);
// Mètres sous un bois au bout desquels il ne reste qu'un tiers du ciel dans le reflet.
const float SHADE_RUN = 8.0;
// Ce que l'eau profonde rend de nuit, sous la lune : `MURK` ne lit que le zénith, le plus noir du ciel, et l'écran met
// à zéro le plus sombre (sous 0,005 de bleu). Choisi pour l'œil, au-dessus de la mesure. Seul, il ne fait que 0, 2 et 8
// sur 255 à l'écran : il faut `drawn_night_glow` pour qu'un nuage noir s'y reflète sans trou (`docs/systemes/sol-du-monde.md`).
const vec3 NIGHT_BODY = vec3(0.0018, 0.0036, 0.0064);
// Le plus clair qu'un corps paraisse dans l'eau, de jour, contre le ciel du zénith.
const float BELLY = 0.8;
// Les vaguelettes qui rompent le soleil : 24 ondes de 1,1 m à 5 cm. x, y : tours en 1 536 m, entiers, donc aucun
// raccord ; z : tours par seconde (pesanteur et tension de l'eau), entiers sur l'heure où `TIME` revient à 0 ;
// w : part de la variance des pentes. Table tirée une fois par un calcul, à ne pas retoucher à la main.
const int WAVES = 24;
const vec4 WAVE[24] = {
	vec4(1241.0, 641.0, 1.19166667, 0.0191), vec4(-1541.0, 416.0, 1.27388889, 0.0218),
	vec4(782.0, -1648.0, 1.36194444, 0.0249), vec4(802.0, 1924.0, 1.45611111, 0.0285),
	vec4(-2248.0, -788.0, 1.55666667, 0.0326), vec4(2626.0, -717.0, 1.66416667, 0.0372),
	vec4(-1688.0, 2614.0, 1.77944444, 0.0425), vec4(-1120.0, -3375.0, 1.90277778, 0.0467),
	vec4(3546.0, 1985.0, 2.03444444, 0.0467), vec4(-4580.0, -771.0, 2.17583333, 0.0467),
	vec4(3990.0, -3501.0, 2.32694444, 0.0467), vec4(400.0, 6053.0, 2.48888889, 0.0467),
	vec4(-4591.0, -5195.0, 2.66277778, 0.0467), vec4(7492.0, 2577.0, 2.84916667, 0.0467),
	vec4(-8183.0, 3876.0, 3.04944444, 0.0467), vec4(3689.0, -9669.0, 3.26527778, 0.0467),
	vec4(6347.0, 9980.0, 3.49777778, 0.0467), vec4(-12893.0, -4057.0, 3.74916667, 0.0467),
	vec4(14458.0, -5439.0, 4.02166667, 0.0467), vec4(-3704.0, 17261.0, 4.31861111, 0.0467),
	vec4(-6404.0, -19133.0, 4.64361111, 0.0467), vec4(21352.0, 8706.0, 5.00111111, 0.0467),
	vec4(-26222.0, 2623.0, 5.39777778, 0.0467), vec4(11392.0, -27880.0, 5.84111111, 0.0467)
};
// Pentes de ces ondes, en variance de l'eau (`glint_spread`), et ce qui reste trop fin pour elles.
const float CHOP = 2.0;
const float FINEST = 0.06;

global uniform float wx_fog;
varying vec3 world;
varying flat float sky_time;
// Le ciel au-dessus de l'eau, le même pour toute la nappe.
varying flat vec3 sky_above;
// Pour `light()` : place modulo le pas, variance des pentes, pixel au sol, part de reflet du ciel.
varying vec2 glint_at;
varying float glint_spread;
varying float glint_foot;
// Le même point, poussé de quelques centimètres par les rides : les ondes ne s'alignent plus. Un demi-pixel de
// côté et de haut sur l'eau (m), et la variance des pentes que les rides ont dans ce pixel (xx, yy, xy).
varying vec2 glint_sway;
varying vec2 glint_side;
varying vec2 glint_tall;
varying vec3 glint_bent;
varying float sun_specular;

#ifdef UNDER
#define TIME sky_time
#include "res://landscape/shaders/night_sky.gdshaderinc"
#undef TIME
#else
// Une étoile est un point : la moindre ride la casse en deux ou trois miettes blanches, comme des débris sur
// l'eau noire. Le reflet a donc son propre éclat d'étoiles, nul (`open_lakes.gd`), comme la mer.
// La lune aussi : `light()` en trace le chemin, et son disque s'y dessinait en plus (`open_lakes.gd` l'ôte).
#define star_light drawn_star_light
#define moon_size drawn_moon_size
#define TIME sky_time
#include "res://landscape/shaders/night_sky.gdshaderinc"
#undef TIME
#undef star_light
#undef moon_size
// Celui du ciel, recopié par `open_lakes.gd` : la nappe vue d'en dessous, même matière, le lit.
uniform float star_light = 1.0;
uniform float moon_size = 1.0;
#endif

// Ce que renvoie un rayon qui ne touche rien.
vec3 sky_seen(vec3 ray, float spread) {
	float energy = 1.0 / max(night_gain, 0.01);
	vec3 color = vec3(0.0);
	if (night < 0.999 || sky_reflection < 0.5) {
		color = sky_light_baked(ray, sun_dir, 6) * sky_gain;
		if (sky_reflection > 0.5) {
			color = sky_cover(ray, color);
		}
		color *= energy;
	}
	if (night > 0.0 && sky_reflection > 0.5) {
		vec3 dark = night_sky(ray, spread, 7.0);
		if (aurora > 0.0) {
			dark += aurora_mirror(ray) * aurora * aurora_veil();
		}
		color = mix(color, dark, night);
	}
	return color;
}

// Une valeur constante se calcule ici et non à chaque pixel. Hors du sol dessiné et derrière l'œil, un
// triangle (6 m) ne montre rien : son sommet n'a pas de ciel à lire.
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	sky_time = TIME;
	vec2 inside = world.xz - drawn_corner;
	bool shown = all(greaterThan(inside, vec2(-10.0))) && all(lessThan(inside, vec2(2314.0)));
	sky_above = vec3(0.0);
	if (shown && (VIEW_MATRIX * vec4(world, 1.0)).z < 10.0) {
		sky_above = sky_seen(vec3(0.0, 1.0, 0.0), 0.01);
	}
}

vec3 view_at(vec2 uv, mat4 inv_proj) {
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, textureLod(depth_map, uv, 0.0).r, 1.0);
	return v.xyz / v.w;
}

// Place lue dans l'image, tenue dans le cadre.
vec2 framed(vec2 clip) {
	return clamp(clip * 0.5 + 0.5, vec2(0.001), vec2(0.999));
}

// Un pas du reflet : la profondeur brute (x) et l'endroit où elle est lue (yz). Sur les deux pixels d'un pas, une
// feuille haute d'un pixel n'était touchée qu'une fois sur deux, selon la ligne d'eau : un peigne. Une même lecture
// rend quatre points voisins ; si le plus proche du rayon ne le cache pas, un autre, plus en avant, le peut.
// `slack` : ce que la nappe gagne sur une ligne et demie, sans quoi le fond d'à côté passerait pour un objet.
vec3 probe(vec2 clip, float limit, float slack, vec2 grid) {
	vec2 suv = framed(clip);
	if (!drawn_thin) {
		return vec3(textureLod(depth_map, suv, 0.0).r, suv);
	}
	vec2 spot = suv * grid - 0.5;
	vec2 cell = floor(spot);
	// Dans l'ordre : bas gauche, bas droite, haut droite, haut gauche ; lus au coin commun des quatre.
	vec4 four = textureGather(depth_map, (cell + 1.0) / grid);
	vec2 odd = step(vec2(0.5), spot - cell);
	float own = mix(mix(four.w, four.z, odd.x), mix(four.x, four.y, odd.x), odd.y);
	float most = max(max(four.x, four.y), max(four.z, four.w));
	if (own > limit || most <= limit + slack) {
		return vec3(own, suv);
	}
	vec2 at = vec2(0.0);
	if (most == four.z) {
		at = vec2(1.0, 0.0);
	} else if (most == four.x) {
		at = vec2(0.0, 1.0);
	} else if (most == four.y) {
		at = vec2(1.0);
	}
	return vec3(most, (cell + at + 0.5) / grid);
}

float border_fade(vec2 uv) {
	vec2 k = smoothstep(vec2(0.0), vec2(0.10), uv) * smoothstep(vec2(1.0), vec2(0.90), uv);
	return k.x * k.y;
}

// Ce que montre une place de l'image, d'après sa profondeur brute (repère de Godot).
vec3 placed(vec2 uv, float raw, mat4 inv_proj, mat4 inv_view) {
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, raw, 1.0);
	return (inv_view * vec4(v.xyz / v.w, 1.0)).xyz;
}

// Cette place du monde est-elle dans ce corps ?
bool on_body(vec3 seen, int i) {
	vec3 off = seen - drawn_ball[i].xyz;
	return dot(off, off) < drawn_ball[i].w * drawn_ball[i].w && abs(dot(off.xz, drawn_panel[i].xy)) < drawn_panel[i].z;
}

bool on_any_body(vec3 seen) {
	for (int i = 0; i < drawn_bodies; i++) {
		if (on_body(seen, i)) {
			return true;
		}
	}
	return false;
}

// Le corps que croise un rayon parti de l'eau, lu dans l'image comme sur un panneau debout, et la part
// qu'il couvre. Le pas à pas l'étirerait en colonnes : l'œil voit le dos, le reflet montre le ventre, et
// ce qui manque prendrait la couleur du bord. Une lecture de profondeur et une de couleur par panneau croisé.
vec4 body_mirror(vec3 from, vec3 ray, mat4 to_clip, mat4 inv_proj, mat4 inv_view) {
	vec4 found = vec4(0.0);
	float nearest = 1e6;
	for (int i = 0; i < drawn_bodies; i++) {
		vec2 face = drawn_panel[i].xy;
		float lead = dot(drawn_ball[i].xz - from.xz, face);
		float pace = dot(ray.xz, face);
		float gone = abs(pace) > 1e-4 ? lead / pace : -1.0;
		vec3 at = from + ray * gone;
		if (gone <= 0.0 || gone > nearest || distance(at, drawn_ball[i].xyz) > drawn_ball[i].w) {
			continue;
		}
		vec4 clip = to_clip * vec4(at, 1.0);
		vec2 suv = clip.xy / clip.w * 0.5 + 0.5;
		if (clip.w <= 0.0 || any(lessThan(suv, vec2(0.001))) || any(greaterThan(suv, vec2(0.999)))) {
			continue;
		}
		vec3 seen = placed(suv, textureLod(depth_map, suv, 0.0).r, inv_proj, inv_view);
		if (seen.y > from.y && on_body(seen, i)) {
			nearest = gone;
			found = vec4(textureLod(screen, suv, 0.0).rgb, border_fade(suv));
		}
	}
	return found;
}

// Épaisseur (m) du fondu entre la berge et le ciel, derrière un corps à `hidden` m de l'œil.
float bank_soft(float hidden) {
	return 0.30 + 0.05 * hidden;
}

// Ce que touche un rayon pendant qu'un corps le cache. On le suit à côté : mêmes hauteurs à l'écran, même distance,
// mais lu juste à gauche et juste à droite du corps, en passant de l'une à l'autre. Rend la couleur du décor, et sa
// part (0 : rien, donc du ciel ou de l'eau). `start`, `way` : le rayon à l'écran, caché de `lost` à `free` ;
// `cover` : le point du corps qui le cache, à `hidden` m de l'œil ; `focal` : foyer à plat.
vec4 beside_body(vec3 start, vec3 way, float lost, float free, vec3 cover, float hidden, mat4 to_clip, float focal, vec2 lens, mat4 inv_proj, mat4 inv_view, float level) {
	vec4 found = vec4(0.0);
	for (int i = 0; i < drawn_bodies; i++) {
		if (!on_body(cover, i)) {
			continue;
		}
		vec4 ball = to_clip * vec4(drawn_ball[i].xyz, 1.0);
		if (ball.w <= 0.0) {
			break;
		}
		float middle = ball.x / ball.w;
		float reach = max(drawn_ball[i].w * focal / ball.w, 1e-3);
		float right = clamp(((start + way * free).x - middle) / reach * 0.5 + 0.5, 0.0, 1.0);
		// Un rayon qui passe juste devant la berge la montre encore un peu : sans ce fondu, la berge s'arrêtait net
		// contre le ciel. Ce qui sortirait du cadre rend le ciel.
		float soft = drawn_fade ? bank_soft(hidden) : 1e-4;
		for (int j = 0; j < 2; j++) {
			float x = middle + (j == 0 ? -reach : reach);
			float before = lost;
			float nearest = -1e6; // le plus loin derrière la berge que le rayon soit allé (m) ; négatif : devant
			float close = lost;
			vec2 shore = vec2(0.0); // où ce décor est lu, pour savoir s'il sort de l'eau
			float shore_raw = 0.0;
			for (int k = 1; k <= 8; k++) {
				float at = mix(lost, free, float(k) / 8.0);
				vec3 spot = start + way * at;
				float raw = textureLod(depth_map, framed(vec2(x, spot.y)), 0.0).r;
				// Derrière le décor, et ce décor est plus loin que le corps.
				float seen = lens.y / max(raw - lens.x, 1e-7);
				if (raw <= lens.x + lens.y * spot.z || seen < hidden) {
					if (seen >= hidden && 1.0 / spot.z - seen > nearest) {
						nearest = 1.0 / spot.z - seen;
						close = at;
						shore = framed(vec2(x, spot.y));
						shore_raw = raw;
					}
					before = at;
					continue;
				}
				for (int l = 0; l < 4; l++) {
					float mid = (before + at) * 0.5;
					vec3 c = start + way * mid;
					if (textureLod(depth_map, framed(vec2(x, c.y)), 0.0).r > lens.x + lens.y * c.z) {
						at = mid;
					} else {
						before = mid;
					}
				}
				nearest = 0.0;
				close = at;
				break;
			}
			float share = (j == 0 ? 1.0 - right : right) * smoothstep(-soft, 0.0, nearest);
			if (drawn_fade) {
				share *= smoothstep(1.1, 1.0, abs(x));
			}
			// Sous un doigt d'eau, le fond passe aussi tout près du rayon : ce n'est pas une berge.
			if (share > 0.0 && nearest < 0.0) {
				share *= smoothstep(0.0, 0.03, placed(shore, shore_raw, inv_proj, inv_view).y - level);
			}
			if (share > 0.0) {
				// Une seule colonne pour toute la largeur du corps : lue floue, sinon son grain file en traînées.
				found += vec4(textureLod(screen, framed(vec2(x, (start + way * close).y)), drawn_fade ? 3.0 : 1.0).rgb * share, share);
			}
		}
		found.rgb /= max(found.a, 1e-4);
		break;
	}
	return found;
}

vec2 swell(vec2 p) {
	return texture(ripples, p).xy * 2.0 - 1.0;
}

// Les ondes de `WAVE` en une place, filtrées à la taille du pixel (`side`, `tall`) : ce que le pixel moyenne
// quitte la pente et revient en variance (`wide` : xx, yy, xy). L'éclat s'élargit au lieu de pétiller.
void ride_waves(vec2 at, vec2 side, vec2 tall, float power, float time, inout vec2 slope, inout vec3 wide) {
	for (int i = 0; i < WAVES; i++) {
		vec4 wave = WAVE[i];
		vec2 turn = wave.xy * (TAU / OPEN_STEP);
		vec2 way = normalize(turn);
		vec2 run = vec2(dot(turn, side), dot(turn, tall));
		float kept = exp(-dot(run, run)); // le carré de ce que le pixel laisse à l'onde
		float swing = cos(TAU * fract(dot(wave.xy, at / OPEN_STEP) - wave.z * time));
		float share = power * wave.w;
		slope += way * swing * sqrt(2.0 * share * kept);
		float lost = share * (1.0 - kept) * (1.0 - kept * (2.0 * swing * swing - 1.0));
		wide += lost * vec3(way * way, way.x * way.y);
	}
}

// Bosse de la surface (1/m) sous les mêmes ondes, sans les plus fines : elle serre la lumière sur le fond.
float wave_bump(vec2 at, vec2 side, vec2 tall, float power, float time) {
	float bump = 0.0;
	for (int i = 0; i < WAVES; i++) {
		vec4 wave = WAVE[i];
		vec2 turn = wave.xy * (TAU / OPEN_STEP);
		vec2 run = vec2(dot(turn, side), dot(turn, tall));
		float steep = dot(turn, turn);
		float blur = exp(-0.5 * dot(run, run) - 0.0006 * steep);
		bump += sqrt(2.0 * power * wave.w * steep) * blur * sin(TAU * fract(dot(wave.xy, at / OPEN_STEP) - wave.z * time));
	}
	return bump;
}

#ifndef STIR
// Pente de l'onde que laisse le corps : des ronds émis en chemin, chacun autour de la place où il
// était alors. À 2,4 m/s ils se resserrent d'eux-mêmes en sillage. `back` : l'âge du rond qui passe ici.
vec2 body_wave(vec2 at) {
	const float PACE = 0.8;
	vec2 off = at - drawn_body;
	float far = dot(off, off);
	if (drawn_body_wave <= 0.0 || far > 100.0) {
		return vec2(0.0);
	}
	float along = dot(off, drawn_body_speed);
	float inside = along * along - (dot(drawn_body_speed, drawn_body_speed) - PACE * PACE) * far;
	float under = -along + sqrt(max(inside, 0.0));
	if (inside <= 0.0 || under <= 1e-4) {
		return vec2(0.0);
	}
	float back = far / under;
	vec2 way = off + drawn_body_speed * back;
	float ridge = smoothstep(0.0, 0.25, inside / max(along * along, 1e-4));
	float tall = 0.24 * drawn_body_wave * ridge * exp(-back * 0.7) * smoothstep(0.05, 0.3, back);
	return way / max(length(way), 1e-3) * tall * sin(TAU * 3.0 * (back - mod(TIME, 5.0)));
}
#endif

void fragment() {
	vec3 glass_up = vec3(INV_VIEW_MATRIX[0].y, INV_VIEW_MATRIX[1].y, INV_VIEW_MATRIX[2].y);
	if (glass_hides(CAMERA_POSITION_WORLD.y - world.y, normalize(VERTEX), glass_up, glass_line, glass_phase)) {
		discard;
	}
	ivec2 part = ivec2(floor((world.xz - drawn_corner) / 768.0));
	if (any(lessThan(part, ivec2(0))) || any(greaterThan(part, ivec2(2))) || drawn_at[part.y * 3 + part.x] == 0) {
		discard;
	}
	glint_at = mod(world.xz, OPEN_STEP);
	glint_foot = length(fwidth(world.xz));
	float dist = length(VERTEX);
	// Des risées passent sur une eau presque lisse : elles rident des plages entières.
	float gust = textureLod(ripples, world.xz / 384.0 + TIME * vec2(0.0021, 0.0013), 2.0).x;
	gust = smoothstep(0.46, 0.60, gust);
	vec2 fine = swell(world.xz / 3.0 + TIME * vec2(0.021, 0.013));
	vec2 broad = swell(world.xz / 12.0 - TIME * vec2(0.006, 0.009));
	vec2 r = fine * 0.6 + broad * 0.4;
	glint_sway = fine * 0.07 + broad * mix(0.45, 0.9, smoothstep(4.0, 14.0, dist));
	glint_side = dFdx(world.xz + glint_sway) * 0.5;
	glint_tall = dFdy(world.xz + glint_sway) * 0.5;
	float path = distance(view_at(SCREEN_UV, INV_PROJECTION_MATRIX), VERTEX);
	vec2 lean = r * mix(0.025, 0.075, gust) / (1.0 + dist * 0.01);
#ifdef STIR
	vec4 stirred = water_stirred(world.xz, glint_foot);
	lean += stirred.xy;
#else
	lean += body_wave(world.xz);
#endif
	// Contre le corps, l'eau remonte : un liseré qui prend la lumière d'ailleurs.
	vec2 off = world.xz - drawn_body;
	float brim = drawn_body_wave * smoothstep(0.09, 0.02, path) * smoothstep(2.5, 1.5, length(off));
	lean += off / max(length(off), 1e-3) * brim * 0.45;
	vec2 lean_side = dFdx(lean) * 0.5;
	vec2 lean_tall = dFdy(lean) * 0.5;
	glint_bent = vec3(lean_side * lean_side + lean_tall * lean_tall, lean_side.x * lean_side.y + lean_tall.x * lean_tall.y);
	vec3 up = normalize(vec3(lean.x, 1.0, lean.y));
	float splat = 0.0;
	if (wx_rain > 0.01 && dist < 12.0) {
		vec2 spot = mod(world.xz, OPEN_STEP);
		vec2 ring = rain_dimples(spot, TIME, wx_rain);
		float near_ = smoothstep(12.0, 4.0, dist);
		up = normalize(up + vec3(ring.x, 0.0, ring.y) * 0.30 * near_);
		splat = smoothstep(0.35, 1.1, length(ring)) * 0.35 * near_;
	}
	vec3 vn = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);

#ifdef UNDER
	// Vue d'en dessous : le ciel seul, ni pas à pas ni image. Des rides plus creusées, qui déchirent le bord.
	vec2 rough = swell(world.xz / 1.5 + TIME * vec2(-0.05, 0.04)) * 0.25 + r;
	vec3 under_up = normalize(vec3(rough.x, 0.0, rough.y) * mix(0.16, 0.34, gust) + up);
	vec3 sight = normalize(world - CAMERA_POSITION_WORLD);
	vec3 out_way;
	float window = under_window(sight, under_up, out_way);
	NORMAL = -vn;
	ALBEDO = vec3(0.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	sun_specular = 0.0;
	vec3 lit = under_light(sight, under_up, out_way, sky_seen(out_way, 0.004), window, sun_dir) + under_veil * splat;
	vec4 face = under_face(SCREEN_UV, CAMERA_POSITION_WORLD, world, under_up, lit, window, PROJECTION_MATRIX * VIEW_MATRIX, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
	EMISSION = face.rgb;
	ALPHA = face.a;
#else
	// Le fond, réfracté ; on refuse les points situés devant la surface.
	vec2 tilt = vn.xy - (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xy;
	vec2 bent = SCREEN_UV + tilt * vec2(0.9, -0.9) * clamp(path, 0.0, 1.0) * 0.25 / max(dist * 0.25, 1.0) * border_fade(SCREEN_UV);
	vec3 bed = view_at(bent, INV_PROJECTION_MATRIX);
	if (bed.z > VERTEX.z) {
		bent = SCREEN_UV;
		bed = view_at(bent, INV_PROJECTION_MATRIX);
	}
	// La lumière descend aussi : on l'absorbe à l'aller, d'en haut, et au retour, vers l'œil.
	vec3 bottom = (INV_VIEW_MATRIX * vec4(bed, 1.0)).xyz;
	float sunk = max(world.y - bottom.y, 0.0);
	vec3 kept = exp(-(min(distance(bed, VERTEX), 60.0) + sunk) * ABSORB);
	vec3 above = sky_above;
	vec3 floor_ = textureLod(screen, bent, 0.0).rgb;
	floor_ = mix(floor_, dot(floor_, vec3(0.30, 0.59, 0.11)) * SILT, 0.88 * smoothstep(0.2, 1.3, sunk));
#ifdef STIR
	// Vu d'en haut, le reflet ne montre presque rien d'une onde ; c'est la lumière au fond qui la dessine.
	floor_ *= stir_light(stirred.w * (1.0 - 0.7 * wx_cloud), sunk);
#endif
	if (drawn_pool > 0.0) {
		// Sur un sable pâle, l'eau mince ne se voyait pas : le sable noyé est plus sombre que le sable humide
		// d'à côté, et les vaguelettes y tracent un filet de lumière, lu là où le soleil est entré dans l'eau.
		floor_ *= mix(1.0, mix(0.66, 1.0, smoothstep(0.0, 0.22, sunk)), drawn_pool);
		float beam = drawn_pool * smoothstep(0.02, 0.20, sun_dir.y) * (1.0 - night) * (1.0 - 0.8 * wx_cloud) * smoothstep(60.0, 30.0, dist);
		if (beam > 0.0) {
			vec2 bend = sun_dir.xz / 1.33;
			bend /= sqrt(max(1.0 - dot(bend, bend), 0.1));
			float power = CHOP * (0.0010 + 0.0008 * min(length(wx_wind.xz), 6.0));
			float bump = wave_bump(bottom.xz + bend * sunk + glint_sway, glint_side, glint_tall, power, TIME);
			floor_ *= mix(1.0, clamp(1.0 / max(1.0 - 0.7 * min(sunk, 0.6) * bump, 0.3), 0.6, 2.2), beam);
		}
	}
	vec3 below = floor_ * kept + MURK * above * (1.0 - kept);
	// La lune éclaire aussi l'eau elle-même ; une ride tournée vers elle en prend un peu plus. Seulement sous un regard
	// plongeant (de 10 à 27 degrés) : plus loin l'eau rend déjà le ciel, et ce terme y mettrait un voile gris. Le réglage
	// neuf vient dès que le soleil est à 1 degré sous l'horizon : au lever et au coucher, rien ne change.
	float plunge = abs(CAMERA_POSITION_WORLD.y - world.y) / max(dist, 1e-3);
	vec4 night_glow = mix(vec4(0.34, 0.60, 1.0, 0.0), drawn_night_glow, smoothstep(0.5, 0.85, night));
	float moonlit = night * drawn_night_body * mix(0.6, 1.0, moon_light * (1.0 - 0.6 * wx_cloud)) * night_glow.z * smoothstep(night_glow.x, night_glow.y, plunge);
	below += NIGHT_BODY * moonlit * (1.0 - kept * mix(vec3(1.0), kept, night_glow.w)) * clamp(1.0 + 8.0 * dot(lean, moon_dir.xz), 0.7, 1.3);

	// Les rives dans l'eau : lancer de rayon dans l'image, sinon le ciel.
	vec3 ray = reflect(normalize(VERTEX), vn);
	vec3 out_ray = (INV_VIEW_MATRIX * vec4(ray, 0.0)).xyz;
	out_ray.y = abs(out_ray.y);
	vec3 mirror = sky_seen(normalize(out_ray), 0.004);
	float sky_part = 1.0; // ce qui, du reflet, vient du ciel et non de l'image
	// Des pas égaux à l'écran, jusqu'au bout du sol dessiné : au ras de l'eau, la rive d'en face est à
	// quelques pixels, mais à des centaines de mètres.
	float reach = ray.z > 0.0 ? min(1400.0, -VERTEX.z * 0.95 / ray.z) : 1400.0;
	vec4 from = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
	vec4 to = PROJECTION_MATRIX * vec4(VERTEX + ray * reach, 1.0);
	vec3 start = vec3(from.xy, 1.0) / from.w;
	vec3 way = vec3(to.xy, 1.0) / to.w - start;
	// Rien au-delà du cadre ; sur les côtés, une ride en sort à peine et la lecture s'arrête au bord.
	// Jamais 0, au contraire de `sign` : au milieu de l'image, le rayon s'arrêterait sur place.
	vec2 side = mix(vec2(-1.0), vec2(1.0), greaterThanEqual(way.xy, vec2(0.0)));
	vec2 room = (side * vec2(1.1, 1.0) - start.xy) / (side * max(abs(way.xy), vec2(1e-6)));
	float kept_way = clamp(min(room.x, room.y), 0.0, 1.0);
	way *= kept_way;
	// Assez serrés pour ne pas sauter une cime, donc sans tirage : un tirage laisse une trame que
	// l'accumulation de FSR 2 ne fond pas, l'eau bouge trop.
	float stride = 66.0 / float(max(reflection_steps * 3, 1));
	// Quatre points couvrent deux lignes : deux pixels par pas suffisent, mais jusqu'au bout. À 260 pas, un rayon
	// de plus de 520 pixels, au bas de l'image, en sautait encore.
	float pace = drawn_thin ? max(2.0 * stride, 2.0) : 2.0 * stride;
	int steps = reflection_steps > 0 ? clamp(int(length(way.xy * 0.5 * VIEWPORT_SIZE) / pace) + 1, 12, drawn_thin ? 540 : 260) : 0;
	// La profondeur brute est une droite en 1/w, que le rayon porte déjà : le test d'un pas se fait sans
	// matrice. Plus près de l'œil, elle est plus grande.
	vec2 lens = vec2(-PROJECTION_MATRIX[2][2], PROJECTION_MATRIX[3][2]);
	vec2 grid = vec2(textureSize(depth_map, 0));
	float slack = 1.5 * lens.y / (max(abs(CAMERA_POSITION_WORLD.y - world.y), 0.2) * abs(PROJECTION_MATRIX[1][1]) * 0.5 * grid.y);
	float before = 0.0;
	float open_ = 1.0; // ce que le rayon n'a pas encore rencontré
	vec3 met = vec3(0.0);
	bool behind = false;
	bool mirrored = drawn_whole && drawn_bodies > 0 && reflection_steps > 0;
	// Mètres faits derrière le décor, sous la hauteur d'un bois (12 à 28 m au-dessus de l'eau).
	float buried = 0.0;
	float gone = 0.0;
	vec3 entry = vec3(0.0); // l'image là où le rayon est passé derrière
	// Le corps qui cache le rayon en ce moment : sa distance à l'œil (0 : aucun), le point lu, et le pas où il
	// a commencé.
	float hidden = 0.0;
	vec3 cover = vec3(0.0);
	float veiled = 0.0;
	for (int i = 0; i < steps; i++) {
		float at = (float(i) + 1.0) / float(steps);
		vec3 spot = start + way * at;
		float limit = lens.x + lens.y * spot.z;
		vec3 got = probe(spot.xy, limit, slack, grid);
		vec2 suv = got.yz;
		float raw = got.x;
		float was = gone;
		gone = reach * at * kept_way / (to.w * spot.z);
		if (raw > limit) {
			float seen = lens.y / (raw - lens.x);
			// Un corps se lit sur son panneau, plus bas : ici, le rayon passe derrière comme s'il n'y était pas.
			vec3 there = mirrored ? placed(suv, raw, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX) : vec3(0.0);
			if (mirrored && on_any_body(there)) {
				veiled = hidden > 0.0 ? veiled : at;
				hidden = seen;
				cover = there;
				before = at;
				behind = false;
				continue;
			}
			// Il sort de derrière le corps et se trouve déjà derrière la berge : il l'a touchée pendant qu'on ne le
			// voyait pas. On la lit à côté du corps, sinon là où elle reparaît.
			if (drawn_bank && hidden > 0.0 && seen > hidden) {
				vec4 bank = beside_body(start, way, veiled, at, cover, hidden, PROJECTION_MATRIX * VIEW_MATRIX, PROJECTION_MATRIX[0][0], lens, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX, world.y);
				vec3 reborn = textureLod(screen, suv, 2.0).rgb;
				float frame = smoothstep(0.0, 0.06, suv.y) * smoothstep(1.0, 0.94, suv.y) * smoothstep(1.1, 1.0, abs(spot.x));
				// À peine derrière la berge, il a pu passer devant : la part grandit avec l'écart.
				frame *= drawn_fade ? max(bank.a, smoothstep(0.0, bank_soft(hidden), 1.0 / spot.z - seen)) : 1.0;
				met += open_ * mix(mirror, mix(reborn, bank.rgb, bank.a), frame);
				sky_part -= open_ * frame;
				open_ = 0.0;
				hidden = 0.0;
				break;
			}
			// Venu de devant, on resserre le point touché par moitiés. Déjà derrière, il n'y a rien à
			// resserrer : seul un feuillage tout contre le rayon compte, sinon il s'étire en traînée.
			float thick = 0.12 + seen * 0.012;
			if (!behind) {
				float short_ = before;
				float long_ = at;
				for (int j = 0; j < 10; j++) {
					float mid = (short_ + long_) * 0.5;
					vec3 c = start + way * mid;
					limit = lens.x + lens.y * c.z;
					if (probe(c.xy, limit, slack, grid).x > limit) {
						long_ = mid;
					} else {
						short_ = mid;
					}
				}
				spot = start + way * long_;
				got = probe(spot.xy, lens.x + lens.y * spot.z, slack, grid);
				suv = got.yz;
				raw = got.x;
				seen = lens.y / (raw - lens.x);
				there = mirrored ? placed(suv, raw, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX) : there;
				if (mirrored && on_any_body(there)) {
					veiled = hidden > 0.0 ? veiled : at;
					hidden = seen;
					cover = there;
					before = at;
					continue;
				}
				thick = 0.4 + seen * 0.06;
			}
			float rim = smoothstep(0.0, 0.06, suv.y) * smoothstep(1.0, 0.94, suv.y) * smoothstep(1.1, 1.0, abs(spot.x));
			float hit = open_ * smoothstep(thick, thick * 0.5, 1.0 / spot.z - seen);
			vec3 shown = textureLod(screen, suv, 0.0).rgb;
			met += hit * mix(mirror, shown, rim);
			entry = behind ? entry : shown;
			// Loin derrière une feuille proche, on ne sait rien : seul compte ce qui est à la portée du même bois.
			float gap = (1.0 / spot.z - seen) / seen;
			buried += (gone - was) * smoothstep(0.6, 0.3, gap) * smoothstep(28.0, 12.0, out_ray.y * gone) * rim;
			sky_part -= hit * rim;
			open_ -= hit;
			if (open_ < 0.04) {
				break;
			}
			behind = true;
		} else {
			behind = false;
			if (drawn_bank && hidden > 0.0) {
				// Il ressort devant le ciel ou l'eau : il a pu passer par-dessus une berge basse, ou la toucher.
				vec4 bank = beside_body(start, way, veiled, at, cover, hidden, PROJECTION_MATRIX * VIEW_MATRIX, PROJECTION_MATRIX[0][0], lens, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX, world.y);
				met += open_ * bank.a * bank.rgb;
				sky_part -= open_ * bank.a;
				open_ *= 1.0 - bank.a;
				hidden = 0.0;
				if (open_ < 0.04) {
					break;
				}
			}
		}
		before = at;
	}
	// Caché jusqu'au bout : la berge, s'il y en a une à côté du corps ; sinon c'est bien du ciel.
	if (drawn_bank && hidden > 0.0) {
		vec4 bank = beside_body(start, way, veiled, 1.0, cover, hidden, PROJECTION_MATRIX * VIEW_MATRIX, PROJECTION_MATRIX[0][0], lens, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX, world.y);
		met += open_ * bank.a * bank.rgb;
		sky_part -= open_ * bank.a;
		open_ *= 1.0 - bank.a;
	}
	// Un rayon qui a longtemps couru sous un bois en voit l'ombre, pas le ciel : ces trous faisaient des
	// éclats blancs au pied des rives. Derrière une feuille proche, il garde le ciel : lui donner la teinte
	// des feuilles étalait un voile vert sur l'eau.
	float shade = drawn_whole ? 1.0 - exp(-buried / SHADE_RUN) : 0.0;
	mirror = met + mix(mirror, entry * 0.55, shade) * open_;
	sky_part -= open_ * shade;
	if (mirrored) {
		vec4 body = body_mirror(world, normalize(out_ray), PROJECTION_MATRIX * VIEW_MATRIX, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
		// Le ventre ne voit pas le soleil : l'éclat pris sur le dos ne passe pas la clarté du ciel. De nuit,
		// un corps qui luit garde sa lumière.
		vec3 grey = vec3(0.30, 0.59, 0.11);
		float glare = dot(body.rgb, grey) / max(dot(sky_above, grey) * BELLY, 1e-4);
		body.rgb /= mix(max(glare, 1.0), 1.0, night);
		mirror = mix(mirror, body.rgb, body.a);
		sky_part *= 1.0 - body.a;
	}
	float fresnel = 0.02 + 0.98 * pow(1.0 - max(dot(vn, VIEW), 0.0), 5.0);
	fresnel = mix(fresnel, 0.10 + 0.9 * fresnel, night * sky_reflection);
	// Vue d'en haut, l'eau ne rend que 2 à 3 % du ciel, perdus sur un sable en plein soleil. Sur sable pâle, un peu
	// plus que la loi de Fresnel, comme de nuit : on doit reconnaître l'eau.
	fresnel = mix(fresnel, 0.05 + 0.95 * fresnel, drawn_pool);
	// Au bord, l'eau n'a plus d'épaisseur : l'image du fond, telle quelle. Sur une pente douce, 6 cm d'eau font un
	// demi-mètre de fondu : la vasque du désert commence presque d'un coup, et son bord ondule d'un centimètre.
	float lap = drawn_pool * 0.01 * clamp(0.5 + fine.x * 1.5, 0.0, 1.0);
	float edge = smoothstep(0.0, mix(0.06, 0.015, drawn_pool), path - lap);
	NORMAL = vn;
	ALBEDO = vec3(0.0);
	ROUGHNESS = 0.09;
	glint_spread = 0.0010 + 0.0008 * min(length(wx_wind.xz), 12.0) + 0.0015 * gust + 0.012 * wx_rain + 0.004 * smoothstep(8.0, 90.0, dist);
	sun_specular = edge * sky_part;
	SPECULAR = 0.5 * edge;
	EMISSION = mix(textureLod(screen, SCREEN_UV, 0.0).rgb, mix(below, mirror, fresnel) + vec3(0.10, 0.12, 0.14) * splat * ring_light + above * 0.22 * brim, edge);
#ifdef STIR
	float froth = stir_froth(world.xz, stirred.z, glint_foot) * edge;
	EMISSION = mix(EMISSION, sky_above * 1.4, froth);
	sun_specular *= 1.0 - froth;
#endif
#endif
}

// Le soleil d'avant, un clapot tiré au sort et tordu : rubans et coutures. Gardé pour comparer.
float ribbons(vec2 at, float foot, float spread_all, vec3 nw, vec3 hw, float hy, vec3 light_way, float time) {
	vec2 ahead = normalize(light_way.xz + vec2(1e-4, 0.0));
	vec2 warp = vec2(tone_noise(at * 1.3 + time * 0.11), tone_noise(at * 1.7 + 19.0 - time * 0.09));
	vec2 q = vec2(dot(at, vec2(-ahead.y, ahead.x)) * 3.1, dot(at, ahead) * 8.0) + warp * vec2(2.5, 4.5);
	// Trop petit pour le pixel, le clapot revient dans la largeur de la distribution.
	float seen = smoothstep(0.07, 0.015, foot);
	vec2 chop = vec2(tone_noise(q + time * vec2(0.5, 0.9)) - tone_noise(q * 1.9 - time * vec2(0.7, 0.6) + 31.0),
			tone_noise(q * 0.8 - time * vec2(0.3, 0.8) + 7.0) - tone_noise(q * 2.3 + time * vec2(0.6, 0.4) + 53.0));
	vec2 slope = nw.xz / max(nw.y, 0.2) - hw.xz / hy + chop * sqrt(spread_all) * 2.6 * seen;
	float gap = dot(slope, slope);
	float spread = spread_all * mix(1.0, 0.16, seen);
	return exp(-gap / spread) / spread + 0.07 * exp(-gap / (spread_all * 3.0)) / spread_all;
}

// Le reflet direct du soleil ou de la lune. Chaque facette de l'eau à la bonne pente renvoie le soleil : on
// compte, dans le pixel, la part des pentes qui le font. Les ondes assez grandes pour le pixel y dessinent des
// éclats ; les autres élargissent la distribution, plus longue dans le sens où le pixel s'étire.
void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float veil = LIGHT_IS_DIRECTIONAL ? (1.0 - smoothstep(0.2, 0.8, wx_cloud)) * (1.0 - 0.95 * smoothstep(0.0, 0.35, wx_rain)) : 1.0;
	if (nl > 0.0 && sun_specular > 0.0 && veil > 0.0) {
		mat3 to_world = mat3(INV_VIEW_MATRIX);
		vec3 h = normalize(VIEW + LIGHT);
		vec3 hw = to_world * h;
		vec3 nw = to_world * NORMAL;
		float hy = max(hw.y, 0.05);
		float facets = 0.0;
		float knee = 0.5;
		if (drawn_facets) {
			// Plafond doux plus haut de jour : entre deux éclats, l'eau reste sombre. De nuit, celui d'avant.
			knee = mix(2.0, 0.5, night);
			float power = glint_spread * CHOP;
			vec2 slope = nw.xz / max(nw.y, 0.2) - hw.xz / hy;
			// Loin du chemin, aucune onde ne renvoie le soleil : rien à calculer.
			if (dot(slope, slope) < 16.0 * (power + glint_bent.x + glint_bent.y)) {
				vec3 wide = vec3(vec2(0.5 * FINEST * power), 0.0) + glint_bent;
				ride_waves(glint_at + glint_sway, glint_side, glint_tall, power * (1.0 - FINEST), TIME, slope, wide);
				float area = max(wide.x * wide.y - wide.z * wide.z, 1e-12);
				float gap = (wide.y * slope.x * slope.x - 2.0 * wide.z * slope.x * slope.y + wide.x * slope.y * slope.y) / area;
				facets = 0.5 * exp(-0.5 * gap) / sqrt(area) + 0.07 * exp(-dot(slope, slope) / (power * 2.0)) / power;
			}
		} else {
			facets = ribbons(glint_at, glint_foot, glint_spread, nw, hw, hy, to_world * LIGHT, TIME);
		}
		float fresnel = 0.02 + 0.98 * pow(1.0 - clamp(dot(LIGHT, h), 0.0, 1.0), 5.0);
		float shine = fresnel * facets / (4.0 * PI * hy * hy * hy * hy * max(dot(NORMAL, VIEW), 0.1));
		// Plafond doux : un bord franc se lirait comme un défaut.
		SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * (0.5 * shine / (knee + shine)) * glint_gain * veil * sun_specular * SPECULAR_AMOUNT;
	}
}
