// Les nuages, tels que le ciel et l'eau les lisent (spec 036). Une voûte fixe, celle du chargement, ou deux
// voûtes en marche que pose `weather/open_clouds.gd` : chacune glisse selon la distance de ses nuages, et
// l'image passe de la première à la seconde. `dome_moves` nul : la voûte fixe, lue comme avant.
#ifndef OPEN_CLOUDS
#define OPEN_CLOUDS

uniform sampler2D dome : filter_linear, repeat_disable; // lumière et transmission ; en marche, la première voûte
uniform sampler2D dome_reach_map : filter_linear, repeat_disable; // distance de ses nuages (km)
uniform sampler2D dome_next : filter_linear, repeat_disable;
uniform sampler2D dome_next_reach_map : filter_linear, repeat_disable;
// De l'œil du calcul à celui d'ici, dérive déduite (km, est et sud) : première voûte, puis seconde.
uniform vec4 dome_slide = vec4(0.0);
uniform float dome_mix = 0.0; // part de la seconde
uniform float dome_moves = 0.0;
uniform vec2 dome_drift = vec2(0.0); // ce que le vent a emporté depuis le premier matin (km), replié

vec2 dome_spot(vec3 dir) {
	vec3 o = dir / (abs(dir.x) + max(dir.y, 0.0) + abs(dir.z));
	return vec2(o.x + o.z, o.x - o.z) * 0.5 + 0.5;
}

// Où la voûte a vu ce que l'on voit dans la direction `dir`, à `reach` km.
vec2 dome_slid(vec3 dir, float reach, vec2 slide) {
	return dome_spot(normalize(dir * reach + vec3(slide.x, 0.0, slide.y)));
}

// Distance des nuages dans cette direction, une par voûte. Lue d'abord droit devant, puis là où ils étaient.
vec2 dome_reach(vec3 dir) {
	if (dome_moves < 0.5) {
		return vec2(1.0);
	}
	vec2 spot = dome_spot(dir);
	float first = textureLod(dome_reach_map, spot, 0.0).r;
	float second = textureLod(dome_next_reach_map, spot, 0.0).r;
	first = textureLod(dome_reach_map, dome_slid(dir, first, dome_slide.xy), 0.0).r;
	second = textureLod(dome_next_reach_map, dome_slid(dir, second, dome_slide.zw), 0.0).r;
	return vec2(first, second);
}

// La voûte, la distance étant connue : deux lectures. Pour plusieurs directions voisines, la relire
// chaque fois ne sert à rien.
vec4 dome_from(vec3 dir, vec2 reach) {
	if (dome_moves < 0.5) {
		return textureLod(dome, dome_spot(dir), 0.0);
	}
	vec4 first = textureLod(dome, dome_slid(dir, reach.x, dome_slide.xy), 0.0);
	vec4 second = textureLod(dome_next, dome_slid(dir, reach.y, dome_slide.zw), 0.0);
	return mix(first, second, dome_mix);
}

// Lumière des nuages (rgb) et ce qu'ils laissent passer (a).
vec4 dome_at(vec3 dir) {
	return dome_from(dir, dome_reach(dir));
}
#endif
