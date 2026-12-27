extends RefCounted
## Le nuage du monde ouvert, en GLSL, en deux variantes d'un même texte : elles ne peuvent pas diverger.
## Sans `MOVING`, la voûte fixe du chargement (`landscape/gpu_bake.gd`, `clouds`). Avec, les voûtes en marche
## (`open_clouds_bake.gd`) : le champ tient au monde et se répète avec lui, la voûte garde aussi la distance de ses nuages,
## et un rayon trop long se calcule en plusieurs fois : il s'arrête, se garde, et reprend à l'envoi suivant, aux mêmes nombres.
##
## C'est celui de la rive (`landscape/glsl_clouds.gd`), et quatre retouches (`docs/systemes/nuages.md`) : l'ombre propre n'a
## pas de marches (`shade_at`), `SUNNY` lui rend sa clarté, la base lointaine s'use (`worn`), l'air éteint le liseré (`rim`).

const SOURCE := """
layout(local_size_x = 8, local_size_y = 8) in;
#ifdef MOVING
layout(set = 0, binding = 0, rgba16f) uniform restrict writeonly image2D dome;
layout(set = 0, binding = 1, r16f) uniform restrict writeonly image2D away;
// `place` : l'œil dans le champ (km, de 0 à LOOP). `sun` éclaire, `tone` dit la couleur de sa lumière.
// Un rayon arrêté : deux cases par point (lumière et transmission ; distance, part vue, soleil, repère), lues dans
// l'un des tampons, écrites dans l'autre ; ils changent de rôle à chaque envoi. Repère : -1, fini ; 0, case vide ; au-delà,
// 1 + quatre fois le pas où reprendre + deux drapeaux.
layout(set = 0, binding = 2, std430) restrict readonly buffer Held { vec4 held[]; };
layout(set = 0, binding = 3, std430) restrict buffer Kept { vec4 kept[]; };
// `leg` : RESUMES, le rayon reprend ; ENDS, il va jusqu'au bout.
layout(push_constant, std430) uniform Params { vec3 sun; int res; ivec2 first; vec2 place; vec3 tone; int leg; } p;
#define TONE p.tone
const int RESUMES = 1, ENDS = 2;
const uint RING = 256u; // groupes gardés à la fois : ceux des deux premières parts d'un envoi, au plus
const uint SPEND = 180u; // ce qu'un paquet paie avant de s'arrêter ; le plus lourd en paie environ 500
uint slot; // la case de ce rayon
// Garde un rayon pour la part suivante. La dernière part n'écrit rien : quand un envoi porte plus de RING groupes, sa case
// est aussi celle d'un rayon qui commence. Seul endroit qui écrive `kept`.
void keep(vec4 a, vec4 b) {
	if ((p.leg & ENDS) != 0) return;
	kept[slot] = a; kept[slot + 1u] = b;
}
shared uint passed[2], spent[2];
// La carte mène 32 points ensemble : un lieu du programme (`spot`, croissant) se paie une fois pour tous ceux qui y passent.
void pay(int spot, uint cost) {
	uint pack = gl_LocalInvocationIndex >> 5u;
	if (atomicMax(passed[pack], uint(spot)) < uint(spot)) atomicAdd(spent[pack], cost);
}
bool within(float v, float most) { return v >= 0.0 && v <= most; } // faux si `v` n'est pas un nombre
#else
layout(set = 0, binding = 0, std430) restrict writeonly buffer Dome { uvec2 dome[]; };
layout(push_constant, std430) uniform Params { vec3 sun; int res; int start; int a; int b; int c; } p;
#define TONE p.sun
void pay(int spot, uint cost) {}
#endif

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
#ifdef MOVING
const float LOOP = 64.512; // km, largeur du monde : le champ se répète avec lui, sans couture
const float WHOLE = 4294967295.0;
uvec3 pcg(uvec3 v) { uvec3 s = v * 747796405u + 2891336453u; uvec3 w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u; return (w >> 22u) ^ w; }
// Un nombre entier de cases dans la boucle, au plus près de `f` cases par km.
float cells_of(float f) { return floor(f * LOOP + 0.5); }
// La case, ramenée dans la boucle ; le demi met la division à l'abri de son arrondi.
float looped(float c, float cells) { return c - cells * floor((c + 0.5) / cells); }
// Même tirage que `hash`, case par case ; ce que deux coins partagent n'est tiré qu'une fois.
float ring_side(uint row, uint a, uint b, float f) { return mix(float(pcg(a + row)), float(pcg(b + row)), f); }
float ring_noise(vec3 x, float cells) {
	vec3 i = floor(x), f = x - i; f = f * f * (3.0 - 2.0 * f);
	uint a = uint(looped(i.x, cells)), b = uint(looped(i.x + 1.0, cells)), y = uint(int(i.y));
	uint c = pcg(uint(looped(i.z, cells))), d = pcg(uint(looped(i.z + 1.0, cells)));
	float low = mix(ring_side(pcg(y + c), a, b, f.x), ring_side(pcg(y + d), a, b, f.x), f.z);
	if (f.y == 0.0) return low / WHOLE; // hauteur entière : l'étage du dessus ne pèse rien
	float high = mix(ring_side(pcg(y + 1u + c), a, b, f.x), ring_side(pcg(y + 1u + d), a, b, f.x), f.z);
	return mix(low, high, f.y) / WHOLE;
}
// `spot` en km, `y` déjà en cases ; `f` : cases par km ; `i` : rang de l'octave.
float ring_octave(vec2 spot, float y, float f, int i) {
	float cells = cells_of(f); vec2 x = spot * (cells / LOOP) + 0.37 + 1.71 * float(i);
	return ring_noise(vec3(x.x, y, x.y), cells);
}
float ring_fbm(vec2 spot, float y, float f, int n) {
	float s = 0.0, w = 0.5;
	for (int i = 0; i < n; i++) { s += w * ring_octave(spot, y, f, i); f *= 2.07; y = y * 2.07 + 13.1; w *= 0.5; }
	return s;
}
// Les neuf rangées de cases autour d'un point (hauteur, nord-sud), la sienne d'abord.
const ivec2 ROWS[9] = ivec2[9](ivec2(0, 0), ivec2(-1, 0), ivec2(1, 0), ivec2(0, -1), ivec2(0, 1), ivec2(-1, -1), ivec2(1, -1), ivec2(-1, 1), ivec2(1, 1));
const uvec3 DRAWS = uvec3(0u, 57u, 113u);
// Du point, à `f` du bord de sa case, à la case voisine `o`.
float gap(int o, float f) { return o < 0 ? f : (o > 0 ? 1.0 - f : 0.0); }
float ring_puff(vec3 q, float f, float tall, float shift) {
	float cells = cells_of(f); vec2 xz = q.xz * (cells / LOOP) + shift; vec3 x = vec3(xz.x, q.y * tall + shift, xz.y);
	vec3 i = floor(x), in_cell = x - i; float d = 1.0;
	for (int n = 0; n < 9; n++) {
		ivec2 o = ROWS[n]; float up = gap(o.x, in_cell.y), side = gap(o.y, in_cell.z), off = up * up + side * side;
		if (off >= d) continue; // rien, dans cette rangée, ne peut être plus près
		uvec3 row = pcg(uvec3(uint(int(i.y) + o.x)) + DRAWS + pcg(uvec3(uint(looped(i.z + float(o.y), cells))) + DRAWS));
		for (int k = 0; k < 3; k++) {
			int w = k == 2 ? 1 : -k; float wide = gap(w, in_cell.x);
			if (off + wide * wide >= d) continue;
			vec3 r = vec3(float(w), float(o.x), float(o.y)) - in_cell + vec3(pcg(uvec3(uint(looped(i.x + float(w), cells))) + DRAWS + row)) / WHOLE;
			d = min(d, dot(r, r));
		}
	}
	return 1.0 - sqrt(d);
}
#endif
const float BASE = 1.15, TOP = 3.1;
const int SEEK = 88; // pas de recherche, d'un bout à l'autre de la couche ; moins : des traits horizontaux
const float CUT = 0.045; // dans un nuage, pas le plus long (km) ; plus : le tirage par point se voit en grain
const int CUTS = 5; // morceaux d'un pas, au plus : 16 km / SEEK / CUT. Une part de rayon calcule donc SEEK x CUTS points au plus
const float SUNNY = 1.59; // part du soleil ; rend aux nuages la clarté moyenne d'avant les sondes moyennées
const float NEAR = 0.06; // marge de la recherche : ce que le détail fin peut ajouter à la forme
const float FAINT = 0.05; // ce qui reste à traverser : en deçà, la matière garde l'ombre du point d'avant
#ifdef MOVING
float crowd_noise(vec2 spot) { return ring_fbm(spot + p.place, 3.0, 0.075, 3); }
float cloud_noise(vec2 spot) { return ring_fbm(spot + p.place, 1.0, 0.42, 3); }
float cloud_last(vec2 spot) { return ring_octave(spot + p.place, 105.218933, 3.72534, 3); }
float bulge(vec3 q, float f, float tall, float shift) { q.xz += p.place; return ring_puff(q, f, tall, shift); }
float grain(vec3 q) { return ring_fbm(q.xz + p.place, q.y * 14.0, 14.0, 3); }
#else
float crowd_noise(vec2 spot) { return fbm(vec3(spot * 0.075, 3.0), 3); }
float cloud_noise(vec2 spot) { return fbm(vec3(spot * 0.42 + 9.0, 1.0), 3); }
float cloud_last(vec2 spot) { return noise(vec3((spot * 0.42 + 9.0) * 8.869743 + 96.34919, 105.218933)); }
float bulge(vec3 q, float f, float tall, float shift) { return puff(q * vec3(f, tall, f) + shift); }
float grain(vec3 q) { return fbm(q * 14.0, 3); }
#endif
// L'amas : là où il est fort, les nuages se serrent. Très large, il varie peu d'une sonde à la suivante.
float swell(vec2 spot) { return smoothstep(0.40, 0.62, crowd_noise(spot)) * 0.24; }
// De 0 (ciel) à 1 (plein nuage), vu de dessus. Nul dès que la dernière octave n'y peut plus rien.
float grown(vec2 spot, float crowd) {
	float want = crowd + cloud_noise(spot);
	if (want + 0.0625 <= 0.59) return 0.0;
	return smoothstep(0.56, 0.80, want + 0.0625 * cloud_last(spot));
}
// Kilomètres. Base plate, sommets bourgeonnants, champs de nuages séparés par de grands trous.
// `crowd` : l'amas ici. `extra` gonfle la forme (la recherche, sans détail fin, ne manque pas un bord) ou l'use.
// Dès que la suite ne peut plus rien changer, à plein ou à vide, on s'arrête : le résultat est le même.
float density(vec3 q, float crowd, bool fine, float extra) {
	float t = (q.y - BASE) / (TOP - BASE);
	if (t < 0.0 || t > 1.0) return 0.0;
	float grow = grown(q.xz, crowd);
	float shape = grow - t * 0.95 - 0.02;
	if (shape < -0.30 || grow <= 0.05) return 0.0;
	float body = smoothstep(0.0, 0.05, t) * smoothstep(0.05, 0.13, grow), foot = 0.62 * smoothstep(0.0, 0.12, t);
	float less = fine ? 0.165 : 0.0, more = fine ? 0.135 : 0.0; // ce que le détail fin ôte, ou ajoute, au plus
	shape += extra - 0.52 * foot;
	if (shape + 0.87 * foot + more <= 0.0) return 0.0;
	if (shape - less >= 0.10) return body;
	shape += bulge(q, 1.5, 1.9, 0.0) * 0.60 * foot;
	if (shape + 0.27 * foot + more <= 0.0) return 0.0;
	if (shape - less >= 0.10) return body;
	shape += bulge(q, 3.6, 3.6, 3.0) * 0.27 * foot;
	if (fine && shape + more > 0.0 && shape - less < 0.10) shape -= (0.55 - bulge(q, 8.5, 8.5, 7.0)) * 0.16 + (grain(q) - 0.45) * 0.14;
	return smoothstep(0.0, 0.10, shape) * body;
}
// La forme seule, pour une sonde lointaine : la densité en est la rampe, de 0 à 0,10. Bornée à `wide` de part
// et d'autre du bord. `puffs` : bourgeons calculés, des plus gros aux moins gros ; les autres ont leur moyenne.
float shape_at(vec3 q, float crowd, int puffs, float wide) {
	float t = (q.y - BASE) / (TOP - BASE);
	float grow = grown(q.xz, crowd);
	float foot = 0.62 * smoothstep(0.0, 0.12, t), rim = (grow - 0.05) * 1.25, low = 0.05 - wide, high = 0.05 + wide;
	float one = puffs > 0 ? 0.60 : 0.0, two = puffs > 1 ? 0.27 : 0.0;
	float shape = grow - t * 0.95 - 0.02 + ((0.87 - one - two) * 0.48 - 0.52) * foot;
	if (puffs > 0 && rim > low && shape < high && shape + (one + two) * foot > low) {
		shape += bulge(q, 1.5, 1.9, 0.0) * one * foot;
		if (puffs > 1 && shape < high && shape + two * foot > low) shape += bulge(q, 3.6, 3.6, 3.0) * two * foot;
	}
	return clamp(min(shape, rim), low, high);
}
// Densité moyenne d'une sonde à la suivante, la forme supposée droite entre les deux : le bord du nuage avance sans
// marche, si long que soit le pas. `ramp_sum` : la rampe, additionnée depuis zéro.
float ramp_sum(float shape) { float u = clamp(shape / 0.10, 0.0, 1.0); return 0.10 * u * u * u * (1.0 - 0.5 * u) + max(shape - 0.10, 0.0); }
float between(float a, float b) { return abs(b - a) < 0.001 ? smoothstep(0.0, 0.10, (a + b) * 0.5) : (ramp_sum(b) - ramp_sum(a)) / (b - a); }
// Ce qui sépare un point du soleil : sept sondes, de 70 m à 2,6 km. Les deux premières prennent la densité, détail
// compris ; les autres la moyenne du chemin.
float shade_at(vec3 q, float crowd) {
	const float BEND = 1.0113; // la cinquième sonde (km) : jusqu'à elle, l'amas va droit
	float ahead = swell(q.xz + p.sun.xz * BEND);
	float shade = 0.0, stride = 0.07, gone = 0.0, before = 0.0;
	for (int k = 0; k < 7; k++) {
		gone += stride; vec3 l = q + p.sun * gone;
		float here = k < 4 ? mix(crowd, ahead, gone / BEND) : (k == 4 ? ahead : swell(l.xz));
		if (k < 2) shade += density(l, here, true, 0.0) * stride;
		else {
			float now = shape_at(l, here, clamp(5 - k, 0, 2), 0.8 * max(stride, 0.2));
			shade += (k == 2 ? smoothstep(0.0, 0.10, now) : between(before, now)) * stride;
			before = now;
		}
		stride *= 1.55;
	}
	return shade;
}
float sought(vec3 q) { return density(q, swell(q.xz), false, NEAR); }
vec3 at(vec3 o, vec3 dir, float t) { vec3 w = o + dir * t; return vec3(w.x, length(w) - PLANET, w.z); }
void main() {
#ifdef MOVING
	uint pack = gl_LocalInvocationIndex >> 5u;
	if ((gl_LocalInvocationIndex & 31u) == 0u) { passed[pack] = 0u; spent[pack] = 0u; }
	memoryBarrierShared(); barrier();
	ivec2 c = ivec2(gl_GlobalInvocationID.xy) + p.first;
#else
	ivec2 c = ivec2(gl_GlobalInvocationID.xy) + ivec2(0, p.start);
#endif
	if (c.x >= p.res || c.y >= p.res) return;
	vec2 e = (vec2(c) + 0.5) / float(p.res) * 2.0 - 1.0;
	vec2 s = vec2(e.x + e.y, e.x - e.y) * 0.5;
	vec3 dir = normalize(vec3(s.x, 1.0 - abs(s.x) - abs(s.y), s.y));
	vec3 light = vec3(0.0); float through = 1.0, reach = 0.0, seen = 0.0, sum = 0.0;
	bool inside = false, fresh = true; int from = 0;
#ifdef MOVING
	uint group = uint(c.y >> 3) * uint(p.res >> 3) + uint(c.x >> 3), room = uint(min(held.length(), kept.length()));
	slot = min((group % RING * 64u + gl_LocalInvocationIndex) * 2u, max(room, 2u) - 2u); // jamais hors des tampons
	if ((p.leg & RESUMES) != 0) {
		vec4 a = held[slot], b = held[slot + 1u];
		if (b.w == -1.0) { keep(vec4(0.0), vec4(-1.0)); return; } // déjà fini
		// Une case vide ou folle ne se reprend pas : le rayon repart du début, l'image reste juste.
		if (b.w >= 1.0 && b.w <= float(SEEK * 4) && within(a.r, 65504.0) && within(a.g, 65504.0) && within(a.b, 65504.0) && within(a.a, 1.0) && within(b.x, 64.0) && within(b.y, 1.01) && within(b.z, 65504.0)) {
			light = a.rgb; through = a.a; reach = b.x; seen = b.y; sum = b.z;
			int mark = int(b.w) - 1; from = mark >> 2; fresh = (mark & 1) != 0; inside = (mark & 2) != 0;
		}
	}
	float distant = 1.35 / max(dir.y, 0.065); // sans nuage : là où il en passerait un
#endif
	if (dir.y > 0.065) { // plus bas, `fade` efface tout
		vec3 o = vec3(0.0, PLANET + 0.05, 0.0);
		float t0 = exit_distance(o, dir, PLANET + BASE), t1 = min(exit_distance(o, dir, PLANET + TOP), t0 + 16.0);
		vec3 glow = sun_through(vec3(0.0, PLANET + 2.2, 0.0), TONE) * SUN_POWER;
		vec3 zenith = sky_light(vec3(0.0, 1.0, 0.0), TONE, 10), low = sky_light(normalize(vec3(-TONE.x, 0.12, -TONE.z)), TONE, 10);
		float mu = dot(dir, p.sun); float len = (t1 - t0) / float(SEEK);
		float jitter = hash(ivec3(c, 5));
		int cuts = clamp(int(ceil(len / CUT)), 1, CUTS);
		// Diffusion multiple : quatre octaves, de plus en plus douces ; leur part vers l'œil ne dépend que du rayon.
		vec4 g = 0.72 * vec4(1.0, 0.6, 0.36, 0.216);
		vec4 lobes = vec4(1.0, 0.55, 0.3025, 0.166375) * mix(vec4(0.0796 * (1.0 - 0.09) / pow(1.09 + 0.6 * mu, 1.5)), 0.0796 * (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * mu, vec4(1.5)), 0.65);
		float against = smoothstep(0.2, 0.8, mu); // 1 face au soleil
		for (int i = 0; i < SEEK && through > 0.01; i++) {
			if (i < from) continue; // et non partir de `from` : les 32 points restent au même pas
#ifdef MOVING
			if ((p.leg & ENDS) == 0 && atomicAdd(spent[pack], 0u) >= SPEND) {
				keep(vec4(light, through), vec4(reach, seen, sum, float(1 + i * 4 + (inside ? 2 : 0) + (fresh ? 1 : 0))));
				return;
			}
#endif
			if (cuts > 1 && !inside) {
				pay(i * 32 + 1, 1u);
				if (sought(at(o, dir, t0 + float(i) * len)) <= 0.0 && sought(at(o, dir, t0 + (float(i) + 0.5) * len)) <= 0.0) continue;
			}
			inside = false;
			for (int n = 0; n < cuts && through > 0.01; n++) {
				float t = t0 + (float(i) + (float(n) + jitter) / float(cuts)) * len; vec3 q = at(o, dir, t);
				pay(i * 32 + 2 + n * 2, 1u);
				float crowd = swell(q.xz), h = (q.y - BASE) / (TOP - BASE);
				// Au loin, le bas du nuage s'use et se fond dans l'air (`worn`, part de la couche) : vu par la tranche, son bord
				// plat ferait une ligne.
				float worn = clamp((t - 4.0) * 0.02, 0.0, 0.16);
				float d = density(q, crowd, true, h < worn ? 0.7 * smoothstep(0.0, worn, h) - 0.7 : 0.0);
				if (h < 1.5 * worn) d *= smoothstep(0.0, 1.5 * worn, h);
				if (d < 0.005) { fresh = true; continue; }
				inside = true;
				// Cette brume lointaine compte beaucoup de points presque clairs : un sur deux y cherche son ombre.
				bool asks = t < 8.0 || h >= 2.5 * worn || (i * cuts + n) % 2 == 0;
				if (fresh || (through > FAINT && asks)) {
					pay(i * 32 + 3 + n * 2, 3u);
					sum = dot(lobes, exp(-shade_at(q, crowd) * 16.0 * vec4(1.0, 0.38, 0.1444, 0.054872)));
				}
				fresh = false;
				float up = clamp(h, 0.0, 1.0);
				// L'air entre l'œil et le nuage éteint le liseré à contre-jour : celui de la base d'abord, puis tous.
				float rim = 1.0 - against * max(0.9 * (1.0 - smoothstep(0.03, 0.25, h)) * smoothstep(2.0, 8.0, t), 0.8 * smoothstep(6.0, 12.0, t));
				vec3 lit = glow * sum * (SUNNY * rim) + mix(low * 0.22, zenith * 0.8, up) * (0.45 + 0.4 * up);
				float opaque = 1.0 - exp(-d * 17.0 * len / float(cuts));
				light += through * opaque * lit; reach += through * opaque * t; seen += through * opaque; through *= 1.0 - opaque;
			}
		}
		// Perspective aérienne : les nuages lointains rejoignent la couleur de l'horizon.
		float far = seen > 0.0 ? reach / seen : 0.0; float veil = 1.0 - exp(-far * 0.045);
#ifdef MOVING
		if (seen > 0.0) { light = mix(light, sky_light(dir, TONE, 14) * seen, veil); distant = far; }
#else
		light = mix(light, sky_light(dir, TONE, 14) * seen, veil);
#endif
		float fade = smoothstep(0.065, 0.15, dir.y); light *= fade; through = mix(1.0, through, fade);
	}
#ifdef MOVING
	keep(vec4(0.0), vec4(-1.0));
	imageStore(dome, c, vec4(light, through));
	imageStore(away, c, vec4(distant));
#else
	dome[c.y * p.res + c.x] = uvec2(packHalf2x16(light.rg), packHalf2x16(vec2(light.b, through)));
#endif
}
"""


## Le modèle d'atmosphère est celui du ciel et de l'eau : un seul fichier fait foi.
static func source(moving: bool) -> String:
	var air := FileAccess.get_file_as_string("res://landscape/shaders/atmosphere.gdshaderinc")
	return "#version 450\n" + ("#define MOVING\n" if moving else "") + air + SOURCE
