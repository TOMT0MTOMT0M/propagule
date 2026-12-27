shader_type spatial;
render_mode cull_disabled;
// La peau des petites bêtes : humide, mouchetée, une teinte par individu ; la même animation
// qu'avant (ondulation UV.x, battement UV.y), plus le souffle et les pattes.
// UV2.x : matière (0 peau, 1 œil, 2 crête, 3 patte) ; UV2.y : course d'une patte (0 à l'attache).
// INSTANCE_CUSTOM : allure, graine, hauteur du bond (m).
// Hachage et bruit adaptés d'Inigo Quilez (MIT, © 2017) : https://www.shadertoy.com/view/XsXfRH

varying vec3 rest;
varying float seed;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.71, 0.113, 0.419));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	float moving = INSTANCE_CUSTOM.x;
	float t = TIME * (2.5 + 17.0 * moving) + INSTANCE_CUSTOM.y;
	rest = VERTEX;
	seed = INSTANCE_CUSTOM.y;
	if (UV2.x < 0.5) {
		VERTEX += NORMAL * 0.007 * sin(TIME * 3.2 + INSTANCE_CUSTOM.y) * (1.0 - moving);
	}
	VERTEX.x += sin(t - VERTEX.z * 7.0) * UV.x * (0.03 + 0.14 * moving);
	VERTEX.y += abs(sin(t * 0.7)) * UV.y * (0.03 + 0.22 * moving);
	if (UV2.x > 2.5) {
		// En l'air, les pattes arrière se détendent ; à terre, elles trottent en alternance.
		float air = clamp(INSTANCE_CUSTOM.z / max(length(MODEL_MATRIX[1].xyz), 0.001), 0.0, 1.0);
		float behind = 1.0 - step(0.12, rest.z) * step(0.001, air);
		VERTEX.z -= air * behind * UV2.y * 0.3;
		VERTEX.y -= air * behind * UV2.y * 0.06;
		float step_ = t * 1.3 + rest.z * 17.0 + step(0.0, rest.x) * 3.14159;
		float run = moving * (1.0 - step(0.001, air));
		VERTEX.z += sin(step_) * UV2.y * 0.07 * run;
		VERTEX.y += max(cos(step_), 0.0) * UV2.y * 0.05 * run;
	}
}

void fragment() {
	int part = int(UV2.x + 0.5);
	vec3 tone = pow(COLOR.rgb, vec3(2.2));
	float kin = fract(seed * 0.618034);
	tone *= mix(vec3(1.18, 0.96, 0.8), vec3(0.82, 1.05, 0.9), kin) * (0.8 + 0.4 * fract(seed * 0.41421));
	ROUGHNESS = 0.42;
	SPECULAR = 0.4;
	if (part == 1) {
		tone = vec3(0.006, 0.004, 0.003);
		ROUGHNESS = 0.04;
		SPECULAR = 0.6;
		// Le reflet humide : peint, pour qu'il reste à l'ombre.
		EMISSION = vec3(0.55) * smoothstep(0.94, 0.975, dot(NORMAL, normalize(vec3(-0.35, 0.65, 0.68))));
	} else if (part == 2) {
		if (hash(vec3(floor(FRAGCOORD.xy), 3.0)) > 0.62) {
			discard;
		}
		BACKLIGHT = tone * 1.4;
		ROUGHNESS = 0.3;
	} else {
		vec3 p = rest + vec3(seed * 3.1);
		float spots = smoothstep(0.55, 0.68, noise(p * 13.0));
		float grain = noise(p * 55.0);
		// Le ventre clair reste presque uni.
		float back = 1.0 - smoothstep(0.12, 0.35, dot(tone, vec3(0.3, 0.6, 0.1)));
		tone *= 1.0 - 0.6 * spots * back;
		tone *= 0.78 + 0.45 * grain;
		tone += vec3(0.09, 0.07, 0.03) * smoothstep(0.78, 0.9, noise(p * 34.0)) * back;
		ROUGHNESS = 0.3 + 0.25 * grain;
	}
	ALBEDO = tone;
}
