shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// Les gouttes du monde ouvert (`weather/open_rain.gd`) : un nombre fixe de quads repliés dans une boîte qui
// suit la caméra. Leur chute et le vent arrivent en distances déjà parcourues, jamais en vitesse × TIME : une
// vitesse qui change déplacerait alors d'un coup tout le chemin fait depuis le lancement.
//
// Une goutte est une lentille à grand angle : elle rend la lumière moyenne de ce qui l'entoure, donc claire
// devant un sous-bois et un peu plus sombre que lui devant un ciel gris (Garg et Nayar, « Photometric Model of a
// Rain Drop »).
#include "common.gdshaderinc"

uniform vec3 box = vec3(14.0, 10.0, 14.0);
// Temps de chute, replié sur `LAP` secondes ; chemin du vent, replié sur la boîte (m).
uniform float fallen = 0.0;
uniform vec2 blown = vec2(0.0);
// Vitesse du vent sur les gouttes, et celle de l'œil : on voit la goutte filer par rapport à lui (m/s).
uniform vec2 breeze = vec2(0.0);
uniform vec3 eye_speed = vec3(0.0);
// Lumière que rend une goutte, puis ce qu'elle renvoie du soleil quand on regarde vers lui.
uniform vec3 drop_light = vec3(0.0);
uniform vec3 glare = vec3(0.0);
uniform vec3 toward_sun = vec3(0.0, 1.0, 0.0);
// Couvert des arbres (`world/open_shade.gd`), qui se répète tous les 256 m ; il vaut sous `crown` (hauteur).
uniform sampler2D canopy_map : hint_default_black, filter_linear, repeat_enable;
uniform float crown = -10000.0;

// Les vitesses sont des multiples de `box.y / LAP` : le repli du temps ne déplace aucune goutte.
const float LAP = 180.0;
// Pose de l'œil (s) : le trait est le chemin fait pendant ce temps, de 15 à 30 cm.
const float STARE = 0.033;

varying float fade;
varying float toward;

void vertex() {
	float id = float(INSTANCE_ID);
	vec3 seed = vec3(wx_hash(vec2(id, 1.0)), wx_hash(vec2(id, 2.0)), wx_hash(vec2(id, 3.0)));
	// Du grain fin à la grosse goutte (mm) ; les grosses sont rares, et tombent plus vite (Atlas, 1973).
	float big = wx_hash(vec2(id, 4.0));
	float wide = mix(1.2, 4.0, big * big);
	float speed = 9.65 - 10.3 * exp(-0.6 * wide);
	speed = round(speed * LAP / box.y) * box.y / LAP;
	vec3 vel = vec3(breeze.x, -speed, breeze.y);
	vec3 p = seed * box + vec3(blown.x, -speed * fallen, blown.y);
	vec3 center = CAMERA_POSITION_WORLD - INV_VIEW_MATRIX[2].xyz * box.x * 0.4;
	p = mod(p - center + box * 0.5, box) + center - box * 0.5;
	vec3 seen = vel - eye_speed;
	vec3 along = seen / max(length(seen), 0.01);
	vec3 to_eye = CAMERA_POSITION_WORLD - p;
	float d = max(length(to_eye), 0.01);
	vec3 side = cross(along, to_eye);
	side /= max(length(side), 0.001);
	// Plus fine qu'un pixel, elle en garde un et quart, et pâlit, mais deux fois moins vite que sa largeur : un trait
	// dessiné en vaut plusieurs, il y a dans l'air dix à cent fois plus de gouttes que de quads.
	float pixel = d * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float width = max(wide * 0.001, pixel * 1.25);
	vec3 at = p + side * VERTEX.x * width + along * VERTEX.y * length(seen) * STARE;
	fade = sqrt(wide * 0.001 / width) * smoothstep(1.0, 3.0, d) * smoothstep(box.x * 0.75, box.x * 0.35, d);
	// Vue en courant, la goutte file : son trait s'allonge et pâlit d'autant.
	fade *= min(9.0 / max(length(seen), 0.01), 1.0);
	// Sous les arbres il en passe une sur cinq ; ce sont les mêmes d'une image à l'autre.
	float leaves = textureLod(canopy_map, p.xz / 256.0, 0.0).r * (1.0 - smoothstep(crown, crown + 6.0, p.y));
	fade *= smoothstep(-0.05, 0.05, wx_hash(vec2(id, 6.0)) - 0.8 * leaves) * wx_dry(p);
	toward = pow(max(dot(-to_eye / d, toward_sun), 0.0), 8.0);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
}

void fragment() {
	float edge = 1.0 - abs(UV.x * 2.0 - 1.0);
	ALBEDO = drop_light + glare * toward;
	ALPHA = edge * sin(UV.y * PI) * fade * 0.62;
}
