// Fond éclairé : condenseur légèrement décentré, voiles hors foyer qui dérivent.
shader_type canvas_item;
render_mode unshaded;

uniform float clock = 0.0;
uniform vec2 drift = vec2(0.0); // position de la caméra, en hauteurs d'écran
uniform float aspect = 1.7778;
uniform bool current_on = true;
uniform vec2 camera_um = vec2(0.0);
uniform float view_um = 100.0; // hauteur de l'image dans le monde

// Hasard en entiers : exact, donc aucune couture entre deux cases du bruit.
// Hachage : pcg2d de Mark Jarzynski et Marc Olano (MIT, © 2020) : https://github.com/markjarzynski/PCG3D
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

// Les eaux du monde : une phase continue, une eau par unité, cinq eaux en boucle. Une unité
// couvre un demi-millimètre environ : une eau domine l'image, sa voisine s'annonce au bord. Recopiée dans `particles.gdshader`.
float water_phase(vec2 at_um) {
	vec2 p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * at_um / 2400.0;
	return (noise(p) + 0.35 * noise(p * 2.3 + 17.0)) * 5.5;
}

// Lavande bleuté, outremer clair, vert d'eau, rose-mauve, gris perle : même clarté.
const vec3 WATERS[5] = {
	vec3(0.68, 0.70, 0.86), vec3(0.55, 0.70, 0.86), vec3(0.58, 0.77, 0.73),
	vec3(0.75, 0.70, 0.77), vec3(0.78, 0.76, 0.69)
};

vec3 water_tint(float phase) {
	int i = int(floor(phase)) % 5;
	return mix(WATERS[i], WATERS[(i + 1) % 5], smoothstep(0.2, 0.8, fract(phase)));
}

void fragment() {
	vec2 at = (UV - 0.5) * vec2(aspect, 1.0);
	float lamp = exp(-dot(at - vec2(-0.06, -0.06), at - vec2(-0.06, -0.06)) * 1.35);
	// Le fond est un plan lointain : en vue serrée, il montre plus de monde que les cellules,
	// pour qu'une image passe toujours d'une eau à sa voisine.
	float phase = water_phase(camera_um + at * max(view_um, 280.0));
	vec3 color = water_tint(phase) * mix(vec3(0.60, 0.65, 0.70), vec3(1.02), lamp);
	vec2 far = at + drift * 0.10;
	float veil = noise(far * 1.7 + clock * 0.012) * 0.6 + noise(far * 3.9 - clock * 0.017) * 0.4;
	// Nuages de composés : chacun porte la teinte de l'eau voisine.
	vec3 cloud = water_tint(phase + 1.0);
	color *= mix(vec3(1.0), cloud * 1.33, 0.60 * smoothstep(0.42, 0.80, veil));
	color *= 0.91 + 0.17 * veil;
	if (current_on) {
		// Courant : fines nappes étirées dans le sens de l'écoulement, tordues par les voiles.
		vec2 flow = at + drift * 0.22;
		flow += 0.30 * vec2(veil, noise(flow * 1.3 - clock * 0.02));
		vec2 along = vec2(flow.x * 0.89 + flow.y * 0.45, flow.y * 0.89 - flow.x * 0.45);
		float streak = noise(vec2(along.x * 1.1 - clock * 0.06, along.y * 8.0));
		streak += 0.6 * noise(vec2(along.x * 2.3 - clock * 0.09, along.y * 19.0));
		color *= 1.0 + 0.085 * (streak - 0.8);
		color *= mix(vec3(1.0), water_tint(phase + 4.0) * 1.33, 0.22 * smoothstep(0.85, 1.35, streak));
	}
	COLOR = vec4(color, 1.0);
}
