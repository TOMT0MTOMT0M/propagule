shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, depth_prepass_alpha;
// Appendice posé sur la peau et pondéré comme elle : frondes, voile, barbillons, branchies.
// VERTEX = point d'ancrage (et largeur), NORMAL = direction de pousse, déjà tournée par les os.
// UV = (travers, long), UV2 = (longueur en mètres, phase). CUSTOM0 = (écart au cœur de la mèche,
// sorte) ; sorte : 0 un ruban, 1 un tube fermé, 2 la peau d'une crête. Tube et peau portent leur
// vraie normale dans TANGENT, que les os tournent aussi.

#include "organic.gdshaderinc"

uniform vec3 root_color : source_color = vec3(0.10, 0.08, 0.05);
uniform vec3 tip_color : source_color = vec3(0.35, 0.30, 0.15);
uniform vec3 glow_color : source_color = vec3(0.2, 0.9, 0.7);
uniform float glow = 0.0; // à l'extrémité
uniform float opacity = 1.0;
uniform float ribs = 0.0; // rayons sombres d'une membrane
uniform float ragged = 0.0; // bord libre entaillé entre les rayons
uniform float moist = 0.0; // chair nue : humide même par temps sec
uniform float sway = 0.10;
uniform float droop = 0.0;
uniform float raise = 1.0; // dressé à 1, couché à 0
uniform vec3 lag = vec3(0.0); // traîne due au mouvement, monde
uniform float give = 1.0; // souplesse : part de cette traîne que le brin suit
uniform float soak = 0.0; // trempé : en mèches, couché, sombre et luisant

varying float along;
varying float across;
varying float phase;
varying float damp_here;
varying float kind;

void vertex() {
	along = UV.y;
	across = UV.x;
	phase = UV2.y;
	// Le dessus sèche d'abord : les appendices suivent avec un peu de retard.
	float wet = smoothstep(0.3, 0.85, soak);
	damp_here = wet;
	float len = UV2.x * mix(1.0, 0.82, wet);
	// CUSTOM0 : écart du crin au cœur de sa mèche, au repos.
	vec3 grown = VERTEX + CUSTOM0.xyz * wet * along + NORMAL * len * along * mix(0.3, 1.0, raise * (1.0 - 0.3 * wet));
	vec3 world = (MODEL_MATRIX * vec4(grown, 1.0)).xyz;
	float soft = along * along * len;
	world += vec3(sin(TIME * 1.7 + phase), 0.3 * sin(TIME * 2.3 + phase), cos(TIME * 1.3 + phase * 1.7))
			* sway * soft;
	world += lag * soft * give;
	world.y -= (droop + (1.0 - raise) * 0.35 + wet * 0.3) * soft;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	kind = CUSTOM0.w;
	if (kind > 0.5) {
		NORMAL = TANGENT;
	}
}

void fragment() {
	// Constante par triangle : le seuil évite l'arrondi de l'interpolation.
	float tube = step(0.5, kind) * step(kind, 1.5);
	// Autour d'un tube, le bruit boucle : aucune couture.
	vec2 turn = vec2(cos(across * TAU), sin(across * TAU)) * 0.6;
	vec4 n = noise_d(tube > 0.5 ? vec3(turn.x + phase, along * 7.0, turn.y) : vec3(across * 3.0 + phase, along * 7.0, phase));
	float sheet = ribs * (1.0 - tube);
	float rib = sheet * smoothstep(0.80, 0.98, abs(cos(across * PI)));
	float vein = sheet * smoothstep(0.06, 0.0, abs(n.x)) * 0.5;
	vec3 col = mix(root_color, tip_color, smoothstep(0.05, 0.95, along)) * (1.0 + n.x * 0.5);
	col *= 1.0 - 0.6 * max(rib, vein);
	float grey = dot(col, vec3(0.25, 0.65, 0.10));
	ALBEDO = mix(col, max(mix(vec3(grey), col, 1.5), vec3(0.0)) * 0.5, damp_here);
	if (kind > 0.5) {
		// Vraie normale, tournée vers l'œil : la face arrière d'une matière à deux côtés est
		// retournée par le moteur, dans un sens qui dépend du triangle.
		NORMAL = dot(NORMAL, VIEW) < 0.0 ? -NORMAL : NORMAL;
	} else if (ribs > 0.0) {
		// Une voile est une feuille : sa vraie face, pas sa direction de pousse, qui la montrait
		// toujours rasante et grise du ciel.
		vec3 face = cross(dFdx(VERTEX), dFdy(VERTEX));
		float size = length(face);
		face = size > 1e-14 ? face / size : VIEW;
		NORMAL = dot(face, VIEW) < 0.0 ? -face : face;
	}
	ROUGHNESS = mix(mix(0.55, 0.28, moist), 0.35 - 0.1 * moist, damp_here);
	SPECULAR = mix(mix(0.3, 0.45, moist), 0.2 + 0.25 * moist, damp_here);
	// Une tige épaisse laisse passer moins de jour qu'une feuille.
	BACKLIGHT = tip_color * 0.7 * (1.0 - 0.75 * damp_here) * (1.0 - 0.6 * tube);
	EMISSION = glow_color * glow * smoothstep(0.72, 1.0, along) * (0.7 + 0.3 * sin(TIME * 2.0 + phase * 3.0));
	float alpha = mix(1.0, mix(opacity, 1.0, max(rib, 1.0 - smoothstep(0.0, 0.3, along))), step(opacity, 0.999));
	if (ragged > 0.0 && tube < 0.5) {
		// Le bord recule entre deux rayons, plus ou moins : une seule hauteur par point du bord,
		// donc des entailles, jamais un trou ni un îlot au milieu de la voile.
		float bite = 0.10 + 0.45 * max(noise_d(vec3(across * 1.7, 4.3, 1.9)).x, 0.0)
				+ 0.10 * noise_d(vec3(across * 9.0, 7.7, 2.3)).x;
		float limit = 1.0 - ragged * max(bite, 0.0) * abs(sin(across * PI));
		float soft = max(fwidth(along - limit), 1e-4);
		alpha *= 1.0 - smoothstep(-soft, soft, along - limit) * step(0.001, 1.0 - limit);
	}
	ALPHA = alpha;
}
