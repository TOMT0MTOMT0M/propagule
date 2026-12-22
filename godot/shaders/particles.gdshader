// Particules en suspension, entièrement sur la carte graphique : position, dérive, profondeur.
// Chacune vit dans une « octave » d'échelle : quand la vue recule, elle rapetisse puis s'efface
// pendant qu'une plus grande apparaît. Le champ reste donc plein à tous les paliers.
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform float clock = 0.0;
uniform vec2 screen = vec2(1920.0, 1080.0);
uniform vec2 camera_um = vec2(0.0);
uniform float um_per_px = 0.1;
uniform float octaves = 1.6;

varying flat vec3 v_look; // flou 0..1, opacité, teinte
varying vec2 v_at;
varying flat float v_px;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM; // hasard x, y, octave ; profondeur -1 (loin) à 1 (devant)
	float view_um = um_per_px * screen.y;
	float level = seed.z - log2(view_um / 100.0) / octaves;
	float turn = floor(level);
	float s = level - turn;
	float zoom = exp2(s * octaves);
	float depth = seed.w;
	float parallax = depth < 0.0 ? 1.0 + depth * 0.65 : 1.0 + depth * 0.8;
	vec2 cell_um = screen * 1.15 * um_per_px / zoom;
	vec2 wander = vec2(sin(clock * 0.21 + seed.x * 40.0), cos(clock * 0.17 + seed.y * 40.0)) * 1.6;
	vec2 lattice = fract(seed.xy + turn * vec2(0.37, 0.71)
			+ (wander + vec2(0.7, 0.35) * clock - camera_um * parallax) / cell_um) - 0.5;
	vec2 center = screen * 0.5 + lattice * screen * 1.15 * zoom;
	float blur = abs(depth);
	float grain = 0.6 + 1.1 * fract(seed.x * 57.0 + seed.y * 31.0);
	float size = (1.5 * grain * zoom + 30.0 * blur * blur * (0.4 + 0.5 * zoom)) * screen.y / 1080.0;
	v_px = size;
	v_at = VERTEX * 1.3;
	VERTEX = center + VERTEX * 1.3 * size;
	float fade = smoothstep(0.0, 0.2, s) * (1.0 - smoothstep(0.8, 1.0, s));
	v_look = vec3(blur, fade / (1.0 + 11.0 * blur), fract(seed.x * 91.0));
}

void fragment() {
	float d = length(v_at);
	float edge = max(1.4 / v_px, 0.10 + 0.25 * v_look.x);
	float disc = 1.0 - smoothstep(1.0 - edge, 1.0 + edge * 0.4, d);
	// Hors foyer, un grain devient un disque pâle cerclé ; au foyer, un point sombre à coeur clair.
	float ring = exp(-pow((d - 0.80) / 0.16, 2.0));
	float dark = disc * mix(0.75, 0.42, v_look.x) + ring * 0.25;
	float bright = disc * mix(exp(-d * d * 7.0) * 0.8, 0.30, smoothstep(0.0, 0.5, v_look.x));
	vec3 warm = mix(vec3(0.10, 0.17, 0.17), vec3(0.24, 0.19, 0.10), v_look.z);
	float a = clamp(dark, 0.0, 1.0);
	COLOR = vec4(warm * a + vec3(0.95, 0.97, 0.86) * bright, a) * v_look.y;
}
