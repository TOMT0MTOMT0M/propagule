shader_type canvas_item;
// La sortie de l'eau, vue d'en dessous : le fond sombre, la lumière qui tombe de la surface,
// la surface qui approche, puis l'air qui s'ouvre en rond sur la rive.

uniform float rise = 0.0; // 0 au fond, 1 juste sous la surface
uniform float opening = 0.0; // 0 fermé, 1 la rive est découverte
uniform float clock = 0.0;

// « Hash without Sine » de David Hoskins (MIT, © 2014) : https://www.shadertoy.com/view/4djSRW
float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

float ripple(vec2 p) {
	float a = noise(p + vec2(clock * 0.21, clock * 0.13));
	float b = noise(p * 1.9 - vec2(clock * 0.17, -clock * 0.23));
	return 1.0 - abs(a - b) * 2.0;
}

void fragment() {
	vec2 uv = UV;
	float wide = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float ease = smoothstep(0.0, 1.0, rise);
	// La surface est au-dessus : son bord descend dans l'image à mesure qu'on monte.
	float line = mix(-0.12, 0.46, ease);
	float depth = clamp(uv.y - line, 0.0, 1.0);
	vec3 deep = vec3(0.008, 0.045, 0.055);
	vec3 shallow = vec3(0.07, 0.30, 0.30);
	vec3 col = mix(deep, shallow, exp(-depth * mix(5.0, 2.6, ease)) * mix(0.35, 1.0, ease));
	// Rais de lumière qui tombent de biais.
	float slant = (uv.x - 0.5) * wide / (depth + 0.45);
	float ray = noise(vec2(slant * 5.0 + clock * 0.16, clock * 0.07)) * noise(vec2(slant * 11.0 - clock * 0.11, 3.0));
	col += vec3(0.30, 0.55, 0.45) * ray * exp(-depth * 2.6) * (0.25 + 0.75 * ease);
	// Matière en suspension, qui file vers le bas quand on monte.
	for (int i = 0; i < 3; i++) {
		float scale = 14.0 + float(i) * 11.0;
		vec2 q = vec2(uv.x * wide, uv.y - ease * (0.5 + 0.3 * float(i)) - clock * 0.012) * scale;
		vec2 cell = floor(q);
		vec2 at = vec2(hash(cell + 1.3), hash(cell + 7.1)) * 0.7 + 0.15;
		float mote = smoothstep(0.07, 0.0, length(fract(q) - at)) * step(0.72, hash(cell));
		col += vec3(0.45, 0.70, 0.62) * mote * 0.28;
	}
	// Le dessous de la surface : une nappe brillante et mouvante.
	float above = line - uv.y;
	float wave = (noise(vec2(uv.x * 7.0 + clock * 0.4, clock * 0.25)) - 0.5) * 0.045;
	float skin = smoothstep(-0.02, 0.025, above + wave);
	float near = 1.0 / (max(above + wave, 0.0) + 0.16);
	vec2 flat_at = vec2((uv.x - 0.5) * wide * near, near);
	float glint = pow(clamp(ripple(flat_at * 2.6), 0.0, 1.0), 5.0);
	vec3 top = mix(vec3(0.16, 0.45, 0.43), vec3(0.62, 0.84, 0.76), clamp((above + wave) * 2.2, 0.0, 1.0) * ease);
	top += vec3(0.95, 1.0, 0.90) * glint * (0.25 + 0.55 * ease);
	col = mix(col, top, skin);
	col += vec3(0.55, 0.75, 0.62) * exp(-abs(above + wave) * 38.0) * 0.55;
	// L'air s'ouvre depuis la surface, avec un bord clair.
	float alpha = 1.0;
	if (opening > 0.0) {
		float far = length(vec2((uv.x - 0.5) * wide, uv.y - line));
		float edge = opening * opening * 2.4 + (ripple(uv * vec2(wide, 1.0) * 6.0) - 0.5) * 0.12 * opening;
		alpha = smoothstep(edge - 0.16, edge, far);
		col += vec3(0.8, 0.95, 0.85) * exp(-abs(far - edge) * 14.0) * 0.6;
		alpha *= 1.0 - smoothstep(0.75, 1.0, opening);
	}
	COLOR = vec4(col, alpha * COLOR.a);
}
