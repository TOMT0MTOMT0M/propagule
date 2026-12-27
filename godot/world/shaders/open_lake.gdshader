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

// Eau douce chargée d'humus : le bleu part d'abord, puis le rouge ; elle tire sur le brun-vert.
const vec3 ABSORB = vec3(0.50, 0.38, 0.60);
const vec3 MURK = vec3(0.022, 0.034, 0.024);
// Le sol dessiné reste une prairie sous l'eau : la vase le couvre dès qu'il est profond.
const vec3 SILT = vec3(1.10, 0.98, 0.70);
// Mètres sous un bois au bout desquels il ne reste qu'un tiers du ciel dans le reflet.
const float SHADE_RUN = 8.0;
// Le plus clair qu'un corps paraisse dans l'eau, de jour, contre le ciel du zénith.
const float BELLY = 0.8;

global uniform float wx_fog;
varying vec3 world;
varying flat float sky_time;
// Le ciel au-dessus de l'eau, le même pour toute la nappe.
varying flat vec3 sky_above;
// Pour `light()` : place modulo le pas, variance des pentes, pixel au sol, part de reflet du ciel.
varying vec2 glint_at;
varying float glint_spread;
varying float glint_foot;
varying float sun_specular;

#define TIME sky_time
#include "res://landscape/shaders/night_sky.gdshaderinc"
#undef TIME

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

vec2 swell(vec2 p) {
	return texture(ripples, p).xy * 2.0 - 1.0;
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
	vec2 r = swell(world.xz / 3.0 + TIME * vec2(0.021, 0.013)) * 0.6 + swell(world.xz / 12.0 - TIME * vec2(0.006, 0.009)) * 0.4;
	float path = distance(view_at(SCREEN_UV, INV_PROJECTION_MATRIX), VERTEX);
	vec2 lean = r * mix(0.025, 0.075, gust) / (1.0 + dist * 0.01);
#ifdef STIR
	lean += water_stir(world.xz, glint_foot);
#else
	lean += body_wave(world.xz);
#endif
	// Contre le corps, l'eau remonte : un liseré qui prend la lumière d'ailleurs.
	vec2 off = world.xz - drawn_body;
	float brim = drawn_body_wave * smoothstep(0.09, 0.02, path) * smoothstep(2.5, 1.5, length(off));
	lean += off / max(length(off), 1e-3) * brim * 0.45;
	vec3 up = normalize(vec3(lean.x, 1.0, lean.y));
	float splat = 0.0;
	if (wx_rain > 0.01 && dist < 30.0) {
		vec2 spot = mod(world.xz, OPEN_STEP);
		vec2 ring = rain_rings(spot, TIME, wx_rain) + rain_rings(spot * 1.9 + 7.3, TIME * 1.15, wx_rain) * 0.7;
		float near_ = smoothstep(30.0, 10.0, dist);
		up = normalize(up + vec3(ring.x, 0.0, ring.y) * 0.45 * near_);
		splat = smoothstep(0.15, 0.9, length(ring)) * near_;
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
	float sunk = max(world.y - (INV_VIEW_MATRIX * vec4(bed, 1.0)).y, 0.0);
	vec3 kept = exp(-(min(distance(bed, VERTEX), 60.0) + sunk) * ABSORB);
	vec3 above = sky_above;
	vec3 floor_ = textureLod(screen, bent, 0.0).rgb;
	floor_ = mix(floor_, dot(floor_, vec3(0.30, 0.59, 0.11)) * SILT, 0.88 * smoothstep(0.2, 1.3, sunk));
	vec3 below = floor_ * kept + MURK * above * (1.0 - kept);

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
	int steps = reflection_steps > 0 ? clamp(int(length(way.xy * 0.5 * VIEWPORT_SIZE) / (2.0 * stride)) + 1, 12, 260) : 0;
	// La profondeur brute est une droite en 1/w, que le rayon porte déjà : le test d'un pas se fait sans
	// matrice. Plus près de l'œil, elle est plus grande.
	vec2 lens = vec2(-PROJECTION_MATRIX[2][2], PROJECTION_MATRIX[3][2]);
	float before = 0.0;
	float open_ = 1.0; // ce que le rayon n'a pas encore rencontré
	vec3 met = vec3(0.0);
	bool behind = false;
	bool mirrored = drawn_whole && drawn_bodies > 0 && reflection_steps > 0;
	// Mètres faits derrière le décor, sous la hauteur d'un bois (12 à 28 m au-dessus de l'eau).
	float buried = 0.0;
	float gone = 0.0;
	vec3 entry = vec3(0.0); // l'image là où le rayon est passé derrière
	for (int i = 0; i < steps; i++) {
		float at = (float(i) + 1.0) / float(steps);
		vec3 spot = start + way * at;
		vec2 suv = framed(spot.xy);
		float raw = textureLod(depth_map, suv, 0.0).r;
		float was = gone;
		gone = reach * at * kept_way / (to.w * spot.z);
		if (raw > lens.x + lens.y * spot.z) {
			float seen = lens.y / (raw - lens.x);
			// Un corps se lit sur son panneau, plus bas : ici, le rayon passe derrière comme s'il n'y était pas.
			if (mirrored && on_any_body(placed(suv, raw, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX))) {
				before = at;
				behind = false;
				continue;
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
					if (textureLod(depth_map, framed(c.xy), 0.0).r > lens.x + lens.y * c.z) {
						long_ = mid;
					} else {
						short_ = mid;
					}
				}
				spot = start + way * long_;
				suv = framed(spot.xy);
				raw = textureLod(depth_map, suv, 0.0).r;
				if (mirrored && on_any_body(placed(suv, raw, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX))) {
					before = at;
					continue;
				}
				seen = lens.y / (raw - lens.x);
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
		}
		before = at;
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
	// Au bord, l'eau n'a plus d'épaisseur : l'image du fond, telle quelle.
	float edge = smoothstep(0.0, 0.06, path);
	NORMAL = vn;
	ALBEDO = vec3(0.0);
	ROUGHNESS = 0.09;
	glint_spread = 0.0010 + 0.0008 * min(length(wx_wind.xz), 12.0) + 0.0015 * gust + 0.012 * wx_rain + 0.004 * smoothstep(8.0, 90.0, dist);
	sun_specular = edge * sky_part;
	SPECULAR = 0.5 * edge;
	EMISSION = mix(textureLod(screen, SCREEN_UV, 0.0).rgb, mix(below, mirror, fresnel) + vec3(0.10, 0.12, 0.14) * splat * ring_light + above * 0.22 * brim, edge);
#endif
}

// Le reflet direct du soleil ou de la lune, comme sur la rive (`water.gdshader`) : la distribution des
// pentes de l'eau l'étire en chemin, et un clapot fin le rompt en éclats.
void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float veil = LIGHT_IS_DIRECTIONAL ? (1.0 - smoothstep(0.2, 0.8, wx_cloud)) * (1.0 - 0.95 * smoothstep(0.0, 0.35, wx_rain)) : 1.0;
	if (nl > 0.0 && sun_specular > 0.0 && veil > 0.0) {
		mat3 to_world = mat3(INV_VIEW_MATRIX);
		vec3 h = normalize(VIEW + LIGHT);
		vec3 hw = to_world * h;
		vec3 nw = to_world * NORMAL;
		float hy = max(hw.y, 0.05);
		vec2 ahead = normalize((to_world * LIGHT).xz + vec2(1e-4, 0.0));
		vec2 warp = vec2(tone_noise(glint_at * 1.3 + TIME * 0.11), tone_noise(glint_at * 1.7 + 19.0 - TIME * 0.09));
		vec2 q = vec2(dot(glint_at, vec2(-ahead.y, ahead.x)) * 3.1, dot(glint_at, ahead) * 8.0) + warp * vec2(2.5, 4.5);
		// Trop petit pour le pixel, le clapot revient dans la largeur de la distribution.
		float seen = smoothstep(0.07, 0.015, glint_foot);
		vec2 chop = vec2(tone_noise(q + TIME * vec2(0.5, 0.9)) - tone_noise(q * 1.9 - TIME * vec2(0.7, 0.6) + 31.0),
				tone_noise(q * 0.8 - TIME * vec2(0.3, 0.8) + 7.0) - tone_noise(q * 2.3 + TIME * vec2(0.6, 0.4) + 53.0));
		vec2 slope = nw.xz / max(nw.y, 0.2) - hw.xz / hy + chop * sqrt(glint_spread) * 2.6 * seen;
		float gap = dot(slope, slope);
		float spread = glint_spread * mix(1.0, 0.16, seen);
		float facets = exp(-gap / spread) / spread + 0.07 * exp(-gap / (glint_spread * 3.0)) / glint_spread;
		float fresnel = 0.02 + 0.98 * pow(1.0 - clamp(dot(LIGHT, h), 0.0, 1.0), 5.0);
		float shine = fresnel * facets / (4.0 * PI * hy * hy * hy * hy * max(dot(NORMAL, VIEW), 0.1));
		// Plafond doux : un bord franc se lirait comme un défaut.
		SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * (0.5 * shine / (0.5 + shine)) * glint_gain * veil * sun_specular * SPECULAR_AMOUNT;
	}
}
