// Comment chaque matière lit la carte des traces (traces.gd). La carte dit ce que les corps ont fait ;
// ici, ce que la matière en garde.
#include "trail.gdshaderinc"

uniform sampler2D traces : filter_linear, repeat_enable; // creux (m), bourrelet (m), tassement, usure (s)
uniform vec3 trace_sun = vec3(0.0, -1.0, 0.0); // vers le soleil (trail.gd)
uniform bool trace_relief = true; // profil de qualité : faux, pas de parallaxe dans les empreintes

// Part du creux gardée, part du bourrelet, durée (s d'usure), teinte du fond tassé.
const vec4 TRACE_SOIL = vec4(0.90, 0.80, 260.0, 0.52); // litière et terre : tassée, mate
const vec4 TRACE_MOSS = vec4(0.60, 0.00, 110.0, 0.66); // mousse : écrasée, sombre, se relève
const vec4 TRACE_STONE = vec4(0.0, 0.0, 1.0, 1.0); // roche : rien
const vec4 TRACE_PEBBLE = vec4(0.35, 0.50, 300.0, 0.52); // galets : enfoncés de travers, dessous humide
const vec4 TRACE_SAND = vec4(1.10, 1.20, 150.0, 0.60); // sable : net, bourrelet clair, vite effacé
const vec4 TRACE_MUD = vec4(1.35, 0.70, 600.0, 0.50); // boue : profonde, luisante, lente à se refermer
const vec4 TRACE_ASH = vec4(0.90, 0.70, 220.0, 3.2); // cendre : creux clair sur fond sombre

// 1 dans la fenêtre, 0 dehors et quand la carte dort.
float traces_mask(vec2 w) {
	vec2 k = abs(w - trail_frame.xy) / (trail_frame.z * 0.5);
	return smoothstep(0.96, 0.86, max(k.x, k.y)) * trail_frame.w;
}

vec4 traces_at(vec2 w) {
	return textureLod(traces, w / trail_frame.z, 0.0);
}

// Ombre portée dans le creux : on marche vers le soleil dans la carte, et le bord qui dépasse le
// rayon cache la lumière. La carte d'ombres du moteur ne voit pas ces creux. 0 au soleil, 1 à l'ombre.
float trace_shade(vec2 at, vec2 kept) {
	float flat_sun = length(trace_sun.xz);
	if (trace_sun.y < 0.03 || flat_sun < 0.01) {
		return 0.0;
	}
	vec2 way = trace_sun.xz / flat_sun * 0.012;
	float rise = 0.012 * trace_sun.y / flat_sun;
	vec2 here = traces_at(at).rg;
	float from = here.g * kept.y - here.r * kept.x;
	float hidden = 0.0;
	for (int i = 1; i <= 10; i++) {
		vec2 there = traces_at(at + way * float(i)).rg;
		float over = there.g * kept.y - there.r * kept.x - from - rise * float(i);
		hidden = max(hidden, smoothstep(0.0, 0.004, over));
	}
	return hidden;
}

// Ce qu'une matière garde après `age` secondes d'usure : x creux, y bourrelet, z teinte.
vec3 trace_kept(vec4 matter, float age) {
	float left = exp(-age / matter.z);
	return vec3(matter.x * left, matter.y * left, mix(1.0, matter.w, left));
}
