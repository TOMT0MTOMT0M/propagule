// Nourriture : petit amas de trois grains verts réfringents, au foyer, cerclé d'un halo.
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

varying vec2 v_at;

void vertex() {
	v_at = VERTEX;
}

void fragment() {
	float aa = length(vec2(length(dFdx(v_at)), length(dFdy(v_at)))) * 0.8;
	vec2 px = dFdx(v_at);
	vec2 py = dFdy(v_at);
	vec2 to_light = normalize(px * -0.72 + py * -0.69);
	float body = 0.0;
	float rim = 0.0;
	float shine = 0.0;
	float closest = 10.0;
	for (int k = 0; k < 3; k++) {
		float a = float(k) * 2.2;
		vec2 at = vec2(cos(a), sin(a)) * 0.34;
		float rad = 0.44 - 0.07 * float(k);
		vec2 q = (v_at - at) / rad;
		float d = length(q);
		float e = aa / rad;
		closest = min(closest, (d - 1.0) * rad);
		body = max(body, 1.0 - smoothstep(1.0 - e, 1.0 + e, d));
		rim = max(rim, exp(-pow((d - 0.90) / (0.13 + e * 0.5), 2.0)));
		shine = max(shine, exp(-dot(q - to_light * 0.38, q - to_light * 0.38) * 7.0));
	}
	float halo = closest > 0.0 ? exp(-closest * 5.0) * 0.22 * (1.0 - smoothstep(0.9, 1.5, length(v_at))) : 0.0;
	vec3 color = mix(vec3(0.38, 0.52, 0.16), vec3(0.10, 0.19, 0.06), rim);
	float a = body * 0.90;
	COLOR = vec4(color * a + vec3(0.95, 0.98, 0.78) * (shine * body * 0.75 + halo), a);
}
