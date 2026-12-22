// Fond éclairé : condenseur légèrement décentré, voiles hors foyer qui dérivent.
shader_type canvas_item;
render_mode unshaded;

uniform float clock = 0.0;
uniform vec2 drift = vec2(0.0); // position de la caméra, en hauteurs d'écran
uniform float aspect = 1.7778;
uniform bool current_on = true;

// Hasard en entiers : exact, donc aucune couture entre deux cases du bruit.
vec2 hash22(vec2 p) {
	uvec2 v = uvec2(ivec2(floor(p)));
	v = v * 1664525u + 1013904223u;
	v.x += v.y * 1664525u;
	v.y += v.x * 1664525u;
	v ^= v >> 16u;
	v.x += v.y * 1664525u;
	v.y += v.x * 1664525u;
	v ^= v >> 16u;
	return vec2(v) / 4294967295.0;
}

float hash21(vec2 p) {
	return hash22(p).x;
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 at = (UV - 0.5) * vec2(aspect, 1.0);
	float lamp = exp(-dot(at - vec2(-0.06, -0.06), at - vec2(-0.06, -0.06)) * 1.35);
	vec3 color = mix(vec3(0.19, 0.30, 0.35), vec3(0.74, 0.79, 0.74), lamp);
	vec2 far = at + drift * 0.10;
	float veil = noise(far * 1.7 + clock * 0.012) * 0.6 + noise(far * 3.9 - clock * 0.017) * 0.4;
	color *= 0.86 + 0.26 * veil;
	if (current_on) {
		// Courant : fines nappes étirées dans le sens de l'écoulement, tordues par les voiles.
		vec2 flow = at + drift * 0.22;
		flow += 0.30 * vec2(veil, noise(flow * 1.3 - clock * 0.02));
		vec2 along = vec2(flow.x * 0.89 + flow.y * 0.45, flow.y * 0.89 - flow.x * 0.45);
		float streak = noise(vec2(along.x * 1.1 - clock * 0.06, along.y * 8.0));
		streak += 0.6 * noise(vec2(along.x * 2.3 - clock * 0.09, along.y * 19.0));
		color *= 1.0 + 0.085 * (streak - 0.8);
	}
	color = mix(color, color * vec3(1.04, 1.0, 0.92), noise(far * 1.1 + 9.0));
	COLOR = vec4(color, 1.0);
}
