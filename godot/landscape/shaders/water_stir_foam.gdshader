shader_type spatial;
// L'écume qui reste sur l'eau après une chute (`water_stir_burst.gd`) : deux couches. La dentelle du choc
// s'écarte et se troue. Puis le trou d'eau se referme, et les bulles qui remontent font une tache blanche qui
// s'étale, se troue et s'efface. Pas d'anneau : le bord avance plus ou moins loin selon le côté, et il en manque.
// Posée sur la surface, elle sert à la mer comme aux lacs.
render_mode cull_disabled, depth_draw_never, specular_schlick_ggx;

uniform float clock = 0.6; // s depuis l'entrée
uniform float life = 5.0;
uniform float shut = 0.35; // quand le trou d'eau s'est refermé (s)
uniform float size = 1.0; // rayon du trou d'eau (m)
uniform float reach = 3.0; // demi-côté du plan (m)
uniform float scale = 1.0; // grain de la dentelle : au-dessus de 1 pour un petit corps
uniform float draw = 0.0;
uniform float body = 1.0;
uniform float clear = 1.0;

varying vec2 spot; // place depuis le centre (m)

// « Hash without Sine » de David Hoskins (MIT, © 2014) : https://www.shadertoy.com/view/4djSRW
float hash(vec2 p) {
	vec3 q = fract(p.xyx * 0.1031 + draw * 0.071);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = p - cell;
	f = f * f * (3.0 - 2.0 * f);
	float low = mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x);
	float high = mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x);
	return mix(low, high, f.y);
}

void vertex() {
	spot = VERTEX.xz * reach;
	VERTEX = vec3(spot.x, 0.0, spot.y);
}

void fragment() {
	float foot = length(fwidth(spot));
	float off = length(spot * vec2(1.25, 0.85));
	float old = sqrt(clamp(clock / life, 0.0, 1.0));
	// Le bord file, puis s'arrête.
	float clump = noise(spot * 3.1 * scale + 40.0);
	float edge = size * (0.75 + 1.1 * (1.0 - exp(-clock * 1.6))) * (0.62 + 0.76 * clump);
	float where = (1.0 - smoothstep(0.72 * edge, 1.05 * edge, off)) * mix(0.35, 1.0, smoothstep(0.2 * edge, 0.75 * edge, off));
	// La dentelle : pleine sur les crêtes du bruit, trouée dans ses creux.
	vec2 bent = spot + 0.05 * vec2(noise(spot * 9.0 * scale + 3.0), noise(spot * 9.0 * scale + 71.0));
	float web = 1.0 - abs(noise(bent * 8.0 * scale) * 2.0 - 1.0);
	float lace = 1.0 - abs(noise(bent * 19.0 * scale + 17.0) * 2.0 - 1.0);
	float fine = mix(noise(spot * 61.0 + 5.0), 0.5, smoothstep(0.4, 1.2, foot * 61.0));
	float water = web * 0.42 + lace * 0.36 + fine * 0.22;
	float torn = mix(0.40, 0.93, old) + 0.15 * (1.0 - body);
	float cover = smoothstep(torn - 0.05, torn + 0.20, water * mix(0.6, 1.05, where) + 0.10 * (clump - 0.5)) * where;
	// La tache : pleine d'abord au milieu, son bord est celui de la dentelle.
	float since = max(clock - shut, 0.0);
	float gone = clamp(since / (life - shut), 0.0, 1.0);
	float rim = size * (0.35 + 1.55 * (1.0 - exp(-since * 1.5))) * (0.60 + 0.80 * clump);
	float hole = mix(0.22, 1.02, gone);
	float boil = water * 0.75 + 0.25 * clump - 1.1 * smoothstep(0.50 * rim, 1.15 * rim, length(spot * vec2(1.1, 0.92)));
	boil = smoothstep(hole - 0.10, hole + 0.22, boil) * body * smoothstep(0.0, 0.25, since);
	cover = max(cover * mix(0.80, 0.50, old), boil * mix(0.88, 0.45, gone));
	// Des bulles : claires et pleines sur les crêtes, sombres et percées dans les creux.
	float crest = smoothstep(0.42, 0.74, 0.55 * water + 0.45 * fine);
	cover *= mix(0.28, 0.88, crest);
	ALPHA = cover * mix(0.5, 1.0, clear) * smoothstep(0.0, 0.12, clock) * (1.0 - smoothstep(0.75 * life, life, clock));
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ALBEDO = vec3(0.50, 0.53, 0.54) * mix(0.55, 1.0, crest);
	ROUGHNESS = 0.75;
	SPECULAR = 0.25;
}
