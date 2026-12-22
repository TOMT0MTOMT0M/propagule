// Tramage temporel et grandes zones de teinte, communs au sol, à l'herbe, aux arbres et aux imposteurs.

// Le motif saute à chaque image, du même pas pour l'arbre et son imposteur : l'upscaling temporel le lisse.
float lod_dither(vec2 pixel, float time, bool shadow_pass) {
	float hop = shadow_pass ? 0.0 : floor(fract(time * 7.31) * 64.0);
	return fract(52.9829189 * fract(dot(pixel + 5.588238 * hop, vec2(0.06711056, 0.00583715))));
}

float tone_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float tone_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(tone_hash(i), tone_hash(i + vec2(1.0, 0.0)), f.x),
		mix(tone_hash(i + vec2(0.0, 1.0)), tone_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// x : plaques de 3 à 7 m ; y : grandes zones de 25 à 60 m. Autour de 0.
vec2 tone_zones(vec2 w) {
	vec2 warp = w + 3.0 * vec2(tone_noise(w * 0.11), tone_noise(w * 0.11 + 31.0));
	float patch_ = tone_noise(warp * 0.31) * 0.65 + tone_noise(warp * 0.83 + 17.0) * 0.35;
	return vec2(patch_ - 0.5, tone_noise(warp * 0.027 + 7.0) - 0.5);
}
