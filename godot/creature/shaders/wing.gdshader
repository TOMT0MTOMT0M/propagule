shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
// Aile en étoffe : les points viennent de la simulation (`veil_cloth.gd`), une surface lisse passe
// par eux, l'étoffe en trop s'y range en plis d'accordéon. Mince, veinée, plus claire à
// contre-jour ; repliée, ses épaisseurs arrêtent le jour.
// UV = (d'un rayon à l'autre, de l'attache au bord libre), UV2 = (largeur du panneau, son rang).

#include "organic.gdshaderinc"

const int ROWS = 10;
const int COLS = 5;
const float PLEATS = 6.0;

uniform sampler2D cloth : filter_nearest, repeat_disable;
uniform int panels = 1;
uniform vec3 origin = vec3(0.0);
uniform float flutter = 0.0;
uniform float wet = 0.0;
uniform vec3 root_color : source_color = vec3(0.10, 0.08, 0.07);
uniform vec3 edge_color : source_color = vec3(0.50, 0.32, 0.25);
uniform vec3 mark_color : source_color = vec3(0.04, 0.03, 0.04);
uniform vec3 blood : source_color = vec3(0.75, 0.22, 0.10);
uniform vec3 glow_color : source_color = vec3(0.2, 0.9, 0.7);
uniform float glow = 0.0; // ocelles du bord libre
uniform float ocelli = 0.0;
global uniform vec3 wx_wind;

varying vec2 at;
varying float folded;
varying float valley;
varying flat float rank;
// Ce que la toile laisse passer du jour.
varying vec3 through;
varying float gloss;
uniform float transmission = 0.62;

vec3 node(int row, int c, int r) {
	return texelFetch(cloth, ivec2(c, row + r), 0).xyz;
}

// Hors du panneau, la surface continue tout droit.
vec3 spot(int row, int c, int r) {
	int cc = clamp(c, 0, COLS - 1), rr = clamp(r, 0, ROWS - 1);
	vec3 p = node(row, cc, rr);
	if (cc != c) p += p - node(row, cc == 0 ? 1 : COLS - 2, rr);
	if (rr != r) p += p - node(row, cc, rr == 0 ? 1 : ROWS - 2);
	return p;
}

void spline(float t, out vec4 w, out vec4 d) {
	float t2 = t * t, t3 = t2 * t;
	w = 0.5 * vec4(-t3 + 2.0 * t2 - t, 3.0 * t3 - 5.0 * t2 + 2.0, -3.0 * t3 + 4.0 * t2 + t, t3 - t2);
	d = 0.5 * vec4(-3.0 * t2 + 4.0 * t - 1.0, 9.0 * t2 - 10.0 * t, -9.0 * t2 + 8.0 * t + 1.0, 3.0 * t2 - 2.0 * t);
}

void vertex() {
	int row = int(UV2.y + 0.5) * ROWS;
	float u = UV.x * float(COLS - 1), v = UV.y * float(ROWS - 1);
	int c = min(int(u), COLS - 2), r = min(int(v), ROWS - 2);
	vec4 wu, du, wv, dv;
	spline(u - float(c), wu, du);
	spline(v - float(r), wv, dv);
	vec3 p = vec3(0.0), pu = vec3(0.0), pv = vec3(0.0);
	for (int j = 0; j < 4; j++) {
		vec3 line = vec3(0.0), slope = vec3(0.0);
		for (int i = 0; i < 4; i++) {
			vec3 q = spot(row, c + i - 1, r + j - 1);
			line += q * wu[i];
			slope += q * du[i];
		}
		p += line * wv[j];
		pu += slope * wv[j];
		pv += line * dv[j];
	}
	pu *= float(COLS - 1);
	pv *= float(ROWS - 1);
	int below = row + panels * ROWS;
	vec4 pleat = mix(texelFetch(cloth, ivec2(0, below + r), 0),
			texelFetch(cloth, ivec2(0, below + r + 1), 0), v - float(r));
	folded = texelFetch(cloth, ivec2(0, row), 0).w;
	// Plis inégaux, à peine décalés d'un panneau à l'autre.
	float phase = UV.x * PLEATS;
	float high = pleat.w * (0.75 + 0.25 * sin(UV2.y * 5.0 + floor(phase) * 2.4));
	float wave = 0.5 - 0.5 * cos(6.2832 * phase);
	p += pleat.xyz * high * wave;
	pu += pleat.xyz * high * 3.14159 * PLEATS * sin(6.2832 * phase);
	valley = (1.0 - wave) * smoothstep(0.002, 0.010, pleat.w);
	// Frémissement fin du bord libre.
	float bow = 4.0 * UV.x * (1.0 - UV.x);
	float shake = (flutter * 4.0 * (1.0 - folded) + length(wx_wind) * 0.0006 * (1.0 - 0.6 * folded)) * bow * UV.y * UV.y;
	float beat = TIME * 31.0 - UV.y * 11.0 + UV2.y * 2.1 + UV.x * 3.0;
	vec3 face = cross(pu, pv);
	face = length(face) > 1e-7 ? normalize(face) : vec3(0.0, 1.0, 0.0);
	p += face * shake * sin(beat);
	pv -= face * shake * 11.0 * cos(beat);
	vec3 n = cross(pu, pv);
	NORMAL = length(n) > 1e-8 ? normalize(n) : face;
	VERTEX = p + origin;
	at = vec2(UV.x * UV2.x, UV.y * 1.6);
	rank = UV2.y;
}

void fragment() {
	// La face vue est toujours la bonne : les ailes droite et gauche tournent à l'envers.
	vec3 n = normalize(NORMAL);
	n = dot(n, VIEW) < 0.0 ? -n : n;
	float ray = min(UV.x, 1.0 - UV.x);
	// Veines : elles partent des rayons et se ramifient vers le bord.
	vec4 wide = noise_d(vec3(at.x * 9.0, at.y * 3.0, 1.7));
	vec4 fine = noise_d(vec3(at.x * 26.0, at.y * 11.0, 4.1));
	float vein = smoothstep(0.07, 0.0, abs(wide.x)) * 0.75 + smoothstep(0.09, 0.0, abs(fine.x)) * 0.35;
	float fibre = 0.5 + 0.5 * sin(UV.x * 88.0 + wide.x * 5.0);
	float rib = smoothstep(0.07, 0.0, ray);
	float rim = smoothstep(0.93, 1.0, UV.y);
	vec3 col = mix(root_color, edge_color, smoothstep(0.02, 0.9, UV.y + 0.22 * wide.x));
	float band = smoothstep(0.16, 0.30, noise_d(vec3(at.x * 3.4, at.y * 5.5, 9.0)).x);
	col = mix(col, mark_color, 0.72 * band * smoothstep(0.1, 0.5, UV.y));
	col = mix(col, mark_color, 0.55 * max(rib, rim));
	col *= 1.0 - 0.30 * vein;
	col *= mix(1.0, 0.82 + 0.18 * fibre, 0.7 * (1.0 - folded));
	// Repliée, chaque panneau est un pli : clair sur sa bosse, sombre contre les rayons.
	col *= mix(1.0, 0.36 + 0.62 * sqrt(max(sin(3.14159 * UV.x), 0.0)), folded);
	// Les plis ne se ressemblent pas : un sur deux en retrait, l'épaule plus dense que le bout.
	col *= mix(1.0, (1.0 - 0.22 * mod(rank, 2.0)) * mix(0.68, 1.12, smoothstep(0.1, 0.9, UV.y)), folded);
	// Un ocelle par panneau, près du bord libre.
	float eye = length(vec2((UV.x - 0.5) * 1.0, (UV.y - 0.70) * 1.5));
	float ring = (smoothstep(0.03, 0.0, abs(eye - 0.15)) + smoothstep(0.07, 0.03, eye)) * ocelli * (1.0 - folded);
	col = mix(col, glow_color * 0.5, ring);
	// Fond des plis dans l'ombre, étoffe mouillée plus sombre et luisante.
	float shade = valley * (0.35 + 0.35 * folded);
	col *= (1.0 - 0.6 * shade) * mix(1.0, 0.80, folded);
	// Mouillée : plus sombre et plus saturée ; l'épaule sèche d'abord, le bord en dernier.
	float damp = smoothstep(-0.05, 0.12, wet - (1.0 - UV.y) * 1.0) * smoothstep(0.02, 0.12, wet);
	float grey = dot(col, vec3(0.25, 0.65, 0.10));
	col = mix(col, max(mix(vec3(grey), col, 1.5), vec3(0.0)) * 0.40, damp);
	ALBEDO = col;
	NORMAL = n;
	ROUGHNESS = mix(mix(0.62, 0.85, folded), 0.42, damp);
	SPECULAR = mix(0.20 * (1.0 - 0.7 * folded), 0.06, damp);
	AO = 1.0 - shade;
	AO_LIGHT_AFFECT = 0.5;
	// Le jour passe au travers, sauf dans les nervures et les veines ; pliée, presque plus.
	float clear = (1.0 - 0.85 * rib) * (1.0 - 0.65 * vein) * (1.0 - 0.45 * band);
	// Plus dense le long des rayons et à l'épaule : le jour n'y passe qu'à peine.
	clear *= mix(0.3, 1.0, smoothstep(0.02, 0.24, ray)) * mix(0.3, 1.0, smoothstep(0.05, 0.62, UV.y));
	through = mix(blood, edge_color, 0.1) * clear * mix(1.0, 0.04, folded) * mix(1.0, 0.3, damp);
	gloss = damp;
	EMISSION = glow_color * glow * ring;
}

// La transmission ignore l'ombre portée : sinon la membrane, qui se fait de l'ombre à elle-même,
// reste noire à contre-jour.
void light() {
	float facing = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += clamp((facing + 0.25) / 1.25, 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
	float behind = clamp(-facing, 0.0, 1.0);
	float halo = pow(clamp(dot(-LIGHT, VIEW), 0.0, 1.0), 6.0);
	SPECULAR_LIGHT += through * LIGHT_COLOR / PI * behind * transmission * (0.45 + 1.2 * halo)
			* (LIGHT_IS_DIRECTIONAL ? 1.0 : ATTENUATION);
	vec3 h = normalize(LIGHT + VIEW);
	// Trempée, le reflet se resserre, même repliée : un trait brillant, jamais un voile.
	SPECULAR_LIGHT += pow(max(dot(NORMAL, h), 0.0), mix(24.0, 120.0, gloss))
			* mix(0.06 * (1.0 - folded), 0.012, gloss) * max(facing, 0.0) * ATTENUATION * LIGHT_COLOR;
}
