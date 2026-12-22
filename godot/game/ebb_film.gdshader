shader_type canvas_item;
// Le film d'eau qui enveloppe la cellule : il se tend quand elle gonfle, puis se rompt à la
// première inspiration (un trou s'ouvre côté berge et le bourrelet file à l'opposé).

uniform float swell = 0.0;  // 0 au repos, 1 tendu à rompre
uniform float torn = 0.0;   // 0 entier, 1 disparu
uniform float clock = 0.0;
uniform float wet = 1.0;    // 0 tant qu'elle est en pleine eau : le film ne se voit pas

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.99, 78.23))) * 43758.5453);
}

void fragment() {
	vec2 q = (UV - 0.5) * 2.0;
	float r = length(q);
	float a = atan(q.y, q.x);
	float tremble = (0.006 + 0.022 * swell) * sin(a * 7.0 + clock * (6.0 + 22.0 * swell))
			+ 0.012 * sin(a * 3.0 - clock * 2.3);
	float edge = 0.74 + tremble;
	float d = r - edge;
	// Partie restante : l'ouverture grandit depuis l'angle 0.
	float open = torn * 3.35;
	float kept = smoothstep(open - 0.04, open + 0.04, abs(a));
	if (torn <= 0.0) {
		kept = 1.0;
	}
	float body = (1.0 - smoothstep(-0.02, 0.01, d)) * kept;
	float rim = exp(-d * d * (1800.0 - 900.0 * swell)) * kept;
	float fresnel = smoothstep(0.45, 1.0, r / edge) * body;
	// Irisation d'un film mince, plus vive quand il s'amincit.
	vec3 iris = 0.5 + 0.5 * cos(6.2831 * (vec3(0.0, 0.33, 0.67) + r * 3.0 + a * 0.35 + clock * 0.13));
	vec3 col = mix(vec3(0.78, 0.92, 0.88), iris, 0.20 + 0.45 * swell);
	float alpha = fresnel * fresnel * 0.34 + rim * 0.75;
	vec2 spot = q - vec2(0.36, -0.34);
	float glint = exp(-dot(spot, spot) * 70.0) * body;
	col += vec3(1.0, 0.96, 0.85) * glint * 2.0;
	alpha += glint * 0.8;
	// Bourrelet au bord de la déchirure.
	if (torn > 0.0) {
		float bead = exp(-pow((abs(a) - open) * 9.0, 2.0)) * exp(-d * d * 500.0);
		alpha += bead;
		col = mix(col, vec3(1.0, 0.98, 0.90), bead);
	}
	COLOR = vec4(col, clamp(alpha, 0.0, 1.0) * wet * (1.0 - smoothstep(0.8, 1.0, torn)));
}
