shader_type sky;
// Lumière d'ambiance et reflets : une grande boîte à lumière au-dessus, une bande latérale.
uniform vec3 tint : source_color = vec3(1.0, 0.97, 0.93);
uniform float level = 1.0;

float box(vec3 d, vec3 c, vec3 u, vec3 v, vec2 half_size, float soft) {
	float f = dot(d, c);
	if (f <= 0.0) { return 0.0; }
	vec2 q = abs(vec2(dot(d, u), dot(d, v)) / f) - half_size;
	return (1.0 - smoothstep(-soft, soft, q.x)) * (1.0 - smoothstep(-soft, soft, q.y));
}

void sky() {
	float h = EYEDIR.y;
	vec3 c = mix(vec3(0.030, 0.027, 0.024), vec3(0.10, 0.105, 0.115), smoothstep(-0.2, 0.9, h));
	vec3 key = normalize(vec3(0.25, 0.75, 0.85));
	vec3 u = normalize(cross(vec3(0.0, 1.0, 0.0), key));
	c += tint * 4.5 * box(EYEDIR, key, u, cross(key, u), vec2(0.42, 0.34), 0.04);
	vec3 strip = normalize(vec3(-0.9, 0.5, -0.6));
	vec3 s = normalize(cross(vec3(0.0, 1.0, 0.0), strip));
	c += vec3(0.75, 0.86, 1.0) * 3.0 * box(EYEDIR, strip, s, cross(strip, s), vec2(0.12, 0.6), 0.04);
	COLOR = c * level;
}
