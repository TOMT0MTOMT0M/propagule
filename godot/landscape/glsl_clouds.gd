extends RefCounted
## Cumulus de fin de journée lancés une fois dans un volume (marche de rayon, ombre propre, diffusion
## multiple approchée), puis lus comme une simple image par le ciel : coût nul en jeu.

const SOURCE := """
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0, std430) restrict writeonly buffer Dome { uvec2 dome[]; };
layout(push_constant, std430) uniform Params { vec3 sun; int res; int start; int a; int b; int c; } p;

uint pcg(uint v) { uint s = v * 747796405u + 2891336453u; uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u; return (w >> 22u) ^ w; }
float hash(ivec3 c) { return float(pcg(uint(c.x) + pcg(uint(c.y) + pcg(uint(c.z))))) / 4294967295.0; }
float noise(vec3 x) {
	ivec3 i = ivec3(floor(x)); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f); float v = 0.0;
	for (int k = 0; k < 8; k++) { ivec3 o = ivec3(k & 1, (k >> 1) & 1, k >> 2); vec3 w = mix(1.0 - f, f, vec3(o)); v += hash(i + o) * w.x * w.y * w.z; }
	return v;
}
float fbm(vec3 x, int n) { float s = 0.0, w = 0.5; for (int i = 0; i < n; i++) { s += w * noise(x); x = x * 2.07 + 13.1; w *= 0.5; } return s; }
float puff(vec3 x) {
	ivec3 i = ivec3(floor(x)); vec3 f = fract(x); float d = 1.0;
	for (int z = -1; z <= 1; z++) for (int y = -1; y <= 1; y++) for (int w = -1; w <= 1; w++) {
		ivec3 o = ivec3(w, y, z), c = i + o; vec3 r = vec3(o) + vec3(hash(c), hash(c + 57), hash(c + 113)) - f; d = min(d, dot(r, r));
	}
	return 1.0 - sqrt(d);
}
const float BASE = 1.15, TOP = 3.1;
const int SEEK = 88; // pas de recherche, d'un bout à l'autre de la couche ; moins : des traits horizontaux
const float CUT = 0.045; // dans un nuage, pas le plus long (km) ; plus : le tirage par point se voit en grain
const float NEAR = 0.06; // marge de la recherche : ce que le détail fin peut ajouter à la forme
// Kilomètres. Base plate, sommets bourgeonnants, champs de nuages séparés par de grands trous.
// `extra` gonfle la forme : la recherche, sans détail fin, ne manque pas un bord.
float density(vec3 q, bool fine, float extra) {
	float t = (q.y - BASE) / (TOP - BASE);
	if (t < 0.0 || t > 1.0) return 0.0;
	float field = fbm(vec3(q.xz * 0.075, 3.0), 3);
	float cell = fbm(vec3(q.xz * 0.42 + 9.0, 1.0), 4);
	float want = smoothstep(0.40, 0.62, field) * 0.24 + cell;
	float grow = smoothstep(0.56, 0.80, want);
	float shape = grow - t * 0.95 - 0.02;
	if (shape < -0.30) return 0.0;
	float bulge = puff(q * vec3(1.5, 1.9, 1.5)) * 0.60 + puff(q * 3.6 + 3.0) * 0.27;
	shape += (bulge - 0.52) * 0.62 * smoothstep(0.0, 0.12, t) + extra;
	if (fine) shape -= (0.55 - puff(q * 8.5 + 7.0)) * 0.16 + (fbm(q * 14.0, 3) - 0.45) * 0.14;
	return smoothstep(0.0, 0.10, shape) * smoothstep(0.0, 0.05, t) * smoothstep(0.05, 0.13, grow);
}
vec3 at(vec3 o, vec3 dir, float t) { vec3 w = o + dir * t; return vec3(w.x, length(w) - PLANET, w.z); }
void main() {
	ivec2 c = ivec2(gl_GlobalInvocationID.xy) + ivec2(0, p.start);
	if (c.x >= p.res || c.y >= p.res) return;
	vec2 e = (vec2(c) + 0.5) / float(p.res) * 2.0 - 1.0;
	vec2 s = vec2(e.x + e.y, e.x - e.y) * 0.5;
	vec3 dir = normalize(vec3(s.x, 1.0 - abs(s.x) - abs(s.y), s.y));
	vec3 light = vec3(0.0); float through = 1.0, reach = 0.0;
	if (dir.y > 0.065) { // plus bas, `fade` efface tout
		vec3 o = vec3(0.0, PLANET + 0.05, 0.0);
		float t0 = exit_distance(o, dir, PLANET + BASE), t1 = min(exit_distance(o, dir, PLANET + TOP), t0 + 16.0);
		vec3 glow = sun_through(vec3(0.0, PLANET + 2.2, 0.0), p.sun) * SUN_POWER;
		vec3 zenith = sky_light(vec3(0.0, 1.0, 0.0), p.sun, 10), low = sky_light(normalize(vec3(-p.sun.x, 0.12, -p.sun.z)), p.sun, 10);
		float mu = dot(dir, p.sun); float len = (t1 - t0) / float(SEEK); float seen = 0.0;
		float jitter = hash(ivec3(c, 5));
		int cuts = max(1, int(ceil(len / CUT))); bool inside = false;
		for (int i = 0; i < SEEK && through > 0.01; i++) {
			if (cuts > 1 && !inside && density(at(o, dir, t0 + float(i) * len), false, NEAR) <= 0.0 && density(at(o, dir, t0 + (float(i) + 0.5) * len), false, NEAR) <= 0.0) continue;
			inside = false;
			for (int n = 0; n < cuts && through > 0.01; n++) {
				float t = t0 + (float(i) + (float(n) + jitter) / float(cuts)) * len; vec3 q = at(o, dir, t);
				float d = density(q, true, 0.0);
				if (d < 0.005) continue;
				inside = true;
				float shade = 0.0, stride = 0.07; vec3 l = q;
				for (int k = 0; k < 7; k++) { l += p.sun * stride; shade += density(l, k < 3, 0.0) * stride; stride *= 1.55; }
				float sum = 0.0, a = 1.0, b = 1.0, g = 0.72;
				for (int k = 0; k < 4; k++) { // diffusion multiple : octaves de plus en plus douces
					float f = 0.0796 * (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * mu, 1.5), h = 0.0796 * (1.0 - 0.09) / pow(1.09 + 0.6 * mu, 1.5);
					sum += a * mix(h, f, 0.65) * exp(-shade * 16.0 * b); a *= 0.55; b *= 0.38; g *= 0.6;
				}
				float up = clamp((q.y - BASE) / (TOP - BASE), 0.0, 1.0);
				vec3 lit = glow * sum * 1.55 + mix(low * 0.22, zenith * 0.8, up) * (0.45 + 0.4 * up);
				float opaque = 1.0 - exp(-d * 17.0 * len / float(cuts));
				light += through * opaque * lit; reach += through * opaque * t; seen += through * opaque; through *= 1.0 - opaque;
			}
		}
		// Perspective aérienne : les nuages lointains rejoignent la couleur de l'horizon.
		float far = seen > 0.0 ? reach / seen : 0.0; float veil = 1.0 - exp(-far * 0.045);
		light = mix(light, sky_light(dir, p.sun, 14) * seen, veil);
		float fade = smoothstep(0.065, 0.15, dir.y); light *= fade; through = mix(1.0, through, fade);
	}
	dome[c.y * p.res + c.x] = uvec2(packHalf2x16(light.rg), packHalf2x16(vec2(light.b, through)));
}
"""


## Le modèle d'atmosphère est celui du ciel et de l'eau : un seul fichier fait foi.
static func source() -> String:
	return "#version 450\n" + FileAccess.get_file_as_string("res://landscape/shaders/atmosphere.gdshaderinc") + SOURCE
