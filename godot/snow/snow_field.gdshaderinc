// Hauteur du manteau, commune au sol et à la surface de neige. À inclure après
// `landscape/shaders/ground.gdshaderinc` (map_a, map_uv, river_level, wx_snow*).
// `snow_mult` : congères et abris (snow.gd) ; blanc par défaut, soit un manteau égal.
uniform sampler2D snow_mult : hint_default_white, filter_linear, repeat_disable;
uniform vec4 snow_patch = vec4(0.0); // centre, demi-côté, actif : là, la surface fine prend le relais

float snow_height(vec2 w) {
	if (wx_snow_depth <= 0.002) {
		return 0.0;
	}
	vec2 uv = map_uv(w);
	float over = textureLod(map_a, uv, 0.0).x - river_level(w.y);
	return min(wx_snow_depth * textureLod(snow_mult, uv, 0.0).r, 0.5) * smoothstep(0.02, 0.2, over);
}

// 1 sous la surface fine, 0 au-delà.
float snow_patched(vec2 w) {
	vec2 k = abs(w - snow_patch.xy);
	return snow_patch.w * smoothstep(snow_patch.z - 1.0, snow_patch.z - 2.0, max(k.x, k.y));
}
