shader_type spatial;
// Les gouttes d'une chute (`water_stir_burst.gd`), une seule passe de petits carrés tournés vers l'œil. Elles sont
// de la même eau que la nappe : même départ, même vol, et chacune ne paraît que quand la nappe se défait.
// `INSTANCE_CUSTOM` et `COLOR` ne portent que des tirages, les mêmes pour toutes les chutes : une chute ne coûte
// rien au processeur. Une goutte est une lentille : le ciel en bas, le sombre en haut, un éclat de soleil.
// Le flou de mouvement (`grade.gdshader`) les étire ensuite comme l'eau derrière elles : une goutte longue, prise en
// travers, y devient un losange rayé. D'où des gouttes courtes, rondes dès qu'elles ralentissent, au bord très doux.
render_mode cull_disabled, depth_draw_never, specular_schlick_ggx, skip_vertex_transform;

#include "res://landscape/shaders/water_stir_burst.gdshaderinc"

// Ce que l'œil garde d'une goutte qui file (s) : l'obturateur du flou de mouvement (`SHUTTER`, `optics.gd`) à 60 images/s.
const float TRAIL = 0.004;
// Le dessin déborde la goutte d'autant : son bord s'efface au lieu de s'arrêter.
const float SOFT = 1.25;
// Contre l'œil, une goutte s'efface : rayon vu, en parts de sa distance (6 à 12 points en 1080p).
const vec2 CLOSE = vec2(0.0060, 0.0120);
// Une grosse goutte (`READ`, dans le script) garde ce rayon vu, un bon point en 1080p, tant qu'il ne la grossit pas
// plus de trois fois ; les autres restent une poussière.
const float LEAST = 0.0012;
// Clarté de l'éclat : c'est lui qui détache la goutte. Sans lui, elle rend le même ciel que l'eau derrière, et s'y perd.
const float SPARK = 0.70;

uniform vec2 jet = vec2(0.0); // vitesse du jet (m/s), 0 sans lui ; son départ (s)
uniform float span = 0.18; // durée du jaillissement (s)
uniform float tempo = 0.2; // temps que met le trou d'eau à se refermer, à un facteur près (s)
uniform float drift = 0.0; // vitesse gardée du corps, vers l'avant (m/s)
uniform float heavy = 1.0; // taille des gouttes
uniform float size = 0.6; // taille du corps (m)
uniform int count = 600;

varying vec2 lens; // place dans la goutte, de -1 à 1 : dans le sens du vol, puis en travers
varying vec2 spot; // la même, dans le sens de l'écran
varying float faint;
varying float bead; // 1 : une goutte que l'on lit ; 0 : la poussière
varying vec2 gleam; // l'éclat : largeur, plus grande sur une petite goutte ; force, tirée une fois par goutte
varying float tail; // 0 : une goutte ronde ; 1 : une tête et une queue

void vertex() {
	float a = fract(INSTANCE_CUSTOM.x + draw * 0.618) * TAU;
	// Quatre gouttes sur cinq vont au plus haut de deux angles : elles partent surtout des doigts.
	float other = fract(COLOR.y + draw * 0.382) * TAU;
	bool spout = jet.x > 0.0 && INSTANCE_ID % 10 < 3;
	a = !spout && COLOR.z < 0.8 && reach(other) > reach(a) ? other : a;
	vec2 way = vec2(cos(a), sin(a));
	vec3 from;
	vec3 go;
	float start;
	float born;
	if (spout) {
		start = jet.y + 0.9 * tempo * pow(INSTANCE_CUSTOM.y, 1.5);
		go.y = jet.x * mix(1.02, 0.45, pow(INSTANCE_CUSTOM.z, 0.7));
		go.xz = way * go.y * 0.20 * pow(COLOR.w, 1.5);
		from = vec3(way.x * 0.08 * size, 0.0, way.y * 0.08 * size);
		born = start + 0.25 * go.y / G * INSTANCE_CUSTOM.w;
	} else {
		float late = INSTANCE_CUSTOM.y * INSTANCE_CUSTOM.y;
		start = late * span;
		go.y = rise_at(a, late) * mix(0.85, 1.10, INSTANCE_CUSTOM.z);
		go.xz = outward(way) * go.y * lean_at(a, late) * mix(0.7, 1.5, COLOR.w) + vec2(0.0, drift);
		vec2 spread = way * ring * (1.0 + 0.35 * late);
		from = vec3(spread.x, 0.0, spread.y + drift * start);
		born = start + go.y / G * mix(0.1, 1.1, INSTANCE_CUSTOM.w);
	}
	float age = clock - start;
	float wide = COLOR.x * heavy;
	vec3 path = from + go * age - vec3(0.0, 0.5 * G * age * age, 0.0);
	vec3 at = (MODELVIEW_MATRIX * vec4(path, 1.0)).xyz;
	if (INSTANCE_ID >= count || clock < born || path.y < -wide || at.z > -0.3) {
		// Hors du champ : rien à dessiner.
		VERTEX = vec3(0.0, 0.0, 10.0);
		NORMAL = vec3(0.0, 0.0, 1.0);
		lens = vec2(2.0);
		spot = vec2(0.0);
		faint = 0.0;
		tail = 0.0;
		bead = 0.0;
		gleam = vec2(0.1, 0.0);
	} else {
		float pixel = -at.z * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
		bead = smoothstep(0.0030, 0.0034, COLOR.x);
		float drawn = max(max(wide, LEAST * bead * -at.z) * SOFT, 1.1 * pixel);
		vec3 pace = mat3(MODELVIEW_MATRIX) * (go - vec3(0.0, G * age, 0.0));
		vec2 streak = (pace.xy - at.xy * pace.z / at.z) * TRAIL * 0.5;
		float run = length(streak);
		vec2 dir = run > 1e-5 ? streak / run : vec2(0.0, 1.0);
		float half_long = run + drawn;
		tail = smoothstep(0.3, 1.5, run / drawn);
		lens = VERTEX.xy;
		spot = dir * lens.x + vec2(-dir.y, dir.x) * lens.y;
		gleam = vec2(mix(0.34, 0.10, smoothstep(0.0031, 0.0094, drawn / -at.z)), bead * mix(0.2, 1.0, fract(COLOR.y * 17.3)));
		// Plus fine qu'un pixel, elle pâlit ; contre l'œil, elle s'efface au lieu de faire une tache sur l'image.
		float thin = wide * SOFT * mix(1.0, 3.0, bead) / drawn;
		faint = min(thin * thin, 1.0) * pow(drawn / half_long, 0.3) * smoothstep(0.6, 1.5, -at.z);
		faint *= 1.0 - smoothstep(CLOSE.x, CLOSE.y, wide / -at.z);
		VERTEX = at + vec3(dir * lens.x * half_long + vec2(-dir.y, dir.x) * lens.y * drawn, 0.0);
		NORMAL = vec3(0.0, 0.0, 1.0);
	}
}

void fragment() {
	// La tête devant, dans le sens du vol ; derrière, elle s'amincit et pâlit.
	float slim = 1.0 - 0.55 * tail * (1.0 - smoothstep(-1.0, 0.5, lens.x));
	float edge = 1.0 - lens.x * lens.x - lens.y * lens.y / (slim * slim);
	if (edge <= 0.0) {
		discard;
	}
	float bulge = sqrt(edge);
	vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	float dim;
	NORMAL = to_sky(normalize(vec3(spot.x, abs(spot.y) + 0.15, bulge + 0.05)), VIEW, up, dim);
	vec2 off = spot - vec2(-0.35, 0.40);
	float glint = gleam.y * (1.0 - smoothstep(0.5 * gleam.x, gleam.x, 0.6 * dot(off, off)));
	// L'éclat est mat, comme le blanc de la nappe : il prend le soleil d'où qu'il vienne, et s'éteint la nuit.
	NORMAL = normalize(mix(NORMAL, up * 0.75 + VIEW * 0.6, 0.7 * glint));
	ALBEDO = mix(vec3(mix(0.10, 0.95, smoothstep(-0.1, 0.5, -spot.y))) * dim, vec3(SPARK), glint);
	BACKLIGHT = vec3(0.35 * glint);
	METALLIC = 1.0 - glint;
	ROUGHNESS = mix(0.18, 0.8, glint);
	SPECULAR = 0.5 * (1.0 - glint);
	ALPHA = faint * smoothstep(0.0, 0.85, edge) * (1.0 - 0.55 * tail * (1.0 - smoothstep(-1.0, 0.6, lens.x))) * max(mix(0.95, mix(0.40, 0.75, bead), bulge), glint) * mix(0.5, 1.0, clear);
}
