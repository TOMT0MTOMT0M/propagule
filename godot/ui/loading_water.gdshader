// Le fond du rideau de chargement : une eau sombre et calme, deux nappes de lumière lentes et
// des grains en suspension. Il passe derrière le verre, qui le réfracte.
shader_type canvas_item;
render_mode unshaded;

uniform float clock = 0.0;
uniform vec2 room = vec2(1920.0, 1080.0);
// Centre de la goutte, en unités du même repère que `room`.
uniform vec2 heart = vec2(960.0, 430.0);

const vec3 DEEP = vec3(0.008, 0.026, 0.034);
const vec3 SHALLOW = vec3(0.030, 0.092, 0.104);
const vec3 GLOW = vec3(0.17, 0.50, 0.46);
const vec3 MOTE = vec3(0.62, 0.90, 0.85);

// « Hash without Sine » de David Hoskins (MIT, © 2014) : https://www.shadertoy.com/view/4djSRW
float hash(vec2 p) {
	// Sans sinus : aucune cassure sur les grandes coordonnées.
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), f.x),
			mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0, 1.0)), f.x), f.y);
}

// Grains flous : une case sur trois en porte un, qui monte et dérive doucement.
float motes(vec2 p, float cell, float radius, float rise, float seed) {
	p.y += clock * rise;
	p.x += 14.0 * sin(clock * 0.17 + p.y / cell + seed);
	vec2 id = floor(p / cell);
	float keep = step(0.66, hash(id + seed));
	vec2 at = (id + 0.2 + 0.6 * vec2(hash(id + seed + 3.1), hash(id + seed + 7.7))) * cell;
	float size = radius * (0.5 + hash(id + seed + 1.3));
	float twinkle = 0.65 + 0.35 * sin(clock * 0.8 + 6.28 * hash(id + seed + 5.0));
	return keep * twinkle * (1.0 - smoothstep(size * 0.35, size, length(p - at)));
}

void fragment() {
	vec2 p = UV * room;
	float high = 1.0 - smoothstep(-0.1, 1.05, UV.y);
	vec3 color = mix(DEEP, SHALLOW, high * high);

	vec2 slow = p / 420.0;
	float drift = noise(slow + vec2(clock * 0.045, -clock * 0.03));
	drift = noise(slow * 1.7 + drift * 1.6 + vec2(-clock * 0.035, clock * 0.02));
	color += GLOW * 0.10 * smoothstep(0.35, 0.95, drift) * (0.35 + high);

	float far = length(p - heart);
	color += GLOW * 0.30 * exp(-far * far / (190.0 * 190.0));
	color += GLOW * 0.07 * exp(-far * far / (520.0 * 520.0));

	color += MOTE * 0.10 * motes(p, 190.0, 13.0, 7.0, 1.0);
	color += MOTE * 0.20 * motes(p, 108.0, 4.2, 11.0, 17.0);
	color += MOTE * 0.24 * motes(p, 61.0, 2.0, 16.0, 41.0);

	vec2 v = UV - 0.5;
	color *= 1.0 - 0.55 * dot(v, v);
	// Un grain fin efface les paliers du dégradé sombre.
	color += (hash(FRAGCOORD.xy + fract(clock)) - 0.5) / 255.0;
	COLOR = vec4(color, 1.0);
}
