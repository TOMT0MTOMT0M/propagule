shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Peau de preuve : motif en pose de repos (CUSTOM0), donc collé au corps qui bouge.

uniform vec3 back : source_color = vec3(0.24, 0.2, 0.15);
uniform vec3 belly : source_color = vec3(0.58, 0.5, 0.38);
uniform vec3 mark : source_color = vec3(0.1, 0.07, 0.05);
uniform float height = 1.4;
instance uniform float breath = 0.0;
// Tonus de chaque os (joint_drive.gd) : le muscle gonfle quand il travaille.
uniform float tone[64];

varying vec3 rest;
varying float dorsal;
varying vec4 coat;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	rest = CUSTOM0.xyz;
	coat = COLOR;
	dorsal = UV.y;
	VERTEX += NORMAL * (breath * COLOR.r + tone[int(UV2.x + 0.5)] * UV2.y);
}

void fragment() {
	float broad = noise(rest * vec3(3.0, 3.0, 5.0)) * 0.6 + noise(rest * 11.0) * 0.4;
	float grain = noise(rest * 70.0) * 0.6 + noise(rest * 150.0) * 0.4;
	float up = smoothstep(-0.75, 0.55, dorsal + (broad - 0.5) * 0.8);
	vec3 skin = mix(belly, back, mix(up, 1.0, coat.b * 0.8));
	float bands = sin(rest.z * 19.0 + (noise(rest * 5.0) - 0.5) * 7.0);
	float spots = smoothstep(0.1, 0.75, bands * 0.5 + broad * 0.6) * smoothstep(-0.1, 0.8, dorsal);
	skin = mix(skin, mark, spots * 0.65 * (1.0 - coat.b));
	skin = mix(skin, mark, smoothstep(0.55, 1.0, coat.b) * 0.7);
	skin *= 0.72 + 0.5 * grain;
	// Relief fin tiré du même grain, par dérivées écran.
	float bump = (grain * 0.0016 + broad * 0.003);
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	vec3 slope = sign(det) * (dFdx(bump) * r1 + dFdy(bump) * r2);
	NORMAL = normalize(abs(det) * NORMAL - slope * smoothstep(14.0, 4.0, length(VERTEX)));
	ALBEDO = skin;
	ROUGHNESS = mix(0.62, 0.82, grain);
	SPECULAR = 0.35;
	SSS_STRENGTH = 0.0;
}
