shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, depth_prepass_alpha;
// Appendice posé sur la peau et pondéré comme elle : frondes, voile, barbillons, branchies.
// VERTEX = point d'ancrage (et largeur), NORMAL = direction de pousse, déjà tournée par les os.
// UV = (travers, long), UV2 = (longueur en mètres, phase).

#include "organic.gdshaderinc"

uniform vec3 root_color : source_color = vec3(0.10, 0.08, 0.05);
uniform vec3 tip_color : source_color = vec3(0.35, 0.30, 0.15);
uniform vec3 glow_color : source_color = vec3(0.2, 0.9, 0.7);
uniform float glow = 0.0; // à l'extrémité
uniform float opacity = 1.0;
uniform float ribs = 0.0; // rayons sombres d'une membrane
uniform float ragged = 0.0; // bord déchiré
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
}

void fragment() {
	vec4 n = noise_d(vec3(across * 3.0 + phase, along * 7.0, phase));
	float rib = ribs * smoothstep(0.80, 0.98, abs(cos(across * 3.14159)));
	float vein = ribs * smoothstep(0.06, 0.0, abs(n.x)) * 0.5;
	vec3 col = mix(root_color, tip_color, smoothstep(0.05, 0.95, along)) * (1.0 + n.x * 0.5);
	col *= 1.0 - 0.6 * max(rib, vein);
	float grey = dot(col, vec3(0.25, 0.65, 0.10));
	ALBEDO = mix(col, max(mix(vec3(grey), col, 1.5), vec3(0.0)) * 0.3, damp_here);
	if (ribs > 0.0) {
		// Une voile est une feuille : sa vraie face, pas sa direction de pousse, qui la montrait
		// toujours rasante et grise du ciel.
		vec3 face = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
		NORMAL = dot(face, VIEW) < 0.0 ? -face : face;
	}
	ROUGHNESS = mix(0.55, 0.35, damp_here);
	SPECULAR = mix(0.3, 0.2, damp_here);
	BACKLIGHT = tip_color * 0.7 * (1.0 - 0.75 * damp_here);
	EMISSION = glow_color * glow * smoothstep(0.72, 1.0, along) * (0.7 + 0.3 * sin(TIME * 2.0 + phase * 3.0));
	float alpha = mix(1.0, mix(opacity, 1.0, max(rib, 1.0 - smoothstep(0.0, 0.3, along))), step(opacity, 0.999));
	alpha *= 1.0 - ragged * step(0.78 - 0.3 * abs(n.x), along) * step(0.12, n.x);
	ALPHA = alpha;
}
