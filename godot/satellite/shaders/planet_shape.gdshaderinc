// La planète qui se déroule, et les hauteurs du sol à toutes les échelles.
// Repère : mètres autour du point visé, x est, y haut, z sud ; y = 0 au niveau de la mer.
// `d` : décalage sur la carte (est, sud), en mètres, depuis le point visé.

const vec2 WORLD = vec2(64512.0, 32256.0);
const float FINEST = 0.375; // pas du carré le plus fin (m)
const int TIERS = 6; // 0,375 à 12 m
const float TIER_SIDE = 1280.0; // texels par côté d'un étage, qui boucle
const float TIER_TILE = 256.0;

uniform float curve = 0.0001; // k / rayon : 0, carte plane
uniform float base_lat = 0.0; // latitude visée x k (rad)
uniform vec2 target_at; // point visé sur la carte (m)
uniform float pixel_angle = 0.0008; // angle d'un pixel (rad)

uniform sampler2D map_height : filter_nearest, repeat_enable; // carte à 48 m
uniform sampler2D world_height : filter_linear_mipmap, repeat_enable; // sol vrai à 24 m, monde entier
uniform float world_ready = 0.0;
uniform sampler2DArray tier_height : filter_linear, repeat_enable; // carrés fins
uniform sampler2DArray tier_weight : filter_linear, repeat_enable; // présence, aux coins des carrés
uniform vec2 tier_from[6]; // point visé dans chaque étage (texels, modulo le côté)
uniform vec2 tier_inside[6]; // point visé dans la fenêtre de l'étage (texels depuis son coin)
uniform float height_keep = 1.0; // part des hauteurs gardée à la pose des sommets ; l'ombrage, lui, les lit entières
uniform int tier_first = 6; // étage le plus fin présent
uniform sampler2D map_lake : filter_nearest, repeat_enable;

struct Frame {
	vec3 east;
	vec3 up;
	vec3 north;
	float squeeze; // largeur vraie d'un mètre de carte vers l'est
};

vec2 inside(vec2 d) {
	// Une planète qui se déroule n'a plus fait le tour à l'antipode : la carte se répète, d'est en ouest.
	float widest = curve * WORLD.x > 0.999 * TAU ? 0.5 * WORLD.x : min(PI / max(curve, 1e-9), 2.0 * WORLD.x);
	return vec2(clamp(d.x, -widest, widest), clamp(d.y, -target_at.y, WORLD.y - target_at.y));
}

// Part noyée, 0 à 1, au bout de la carte quand la planète se déroule : la côte y dessinait une ligne droite
// et penchée. En orbite, rien. Un lieu polaire garde son sol : la bande se resserre avec lui.
float drowned(vec2 d) {
	if (curve * WORLD.x > 0.999 * TAU) {
		return 0.0;
	}
	float at_y = target_at.y + d.y;
	float reach = min(0.5 * min(target_at.y, WORLD.y - target_at.y), 3500.0);
	float share = smoothstep(reach, 0.3 * reach, min(at_y, WORLD.y - at_y));
	return share * smoothstep(0.999, 0.6, curve * WORLD.x / TAU);
}

vec2 map_uv(vec2 d) {
	vec2 uv = (target_at + d) / WORLD;
	return vec2(uv.x, clamp(uv.y, 0.0005, 0.9995));
}

Frame frame_at(vec2 d) {
	float a = d.x * curve;
	float f = base_lat - d.y * curve;
	float sa = sin(a);
	float ca = cos(a);
	float sf = sin(f);
	float cf = cos(f);
	float s0 = sin(base_lat);
	float c0 = cos(base_lat);
	Frame o;
	o.east = vec3(ca, -c0 * sa, -s0 * sa);
	o.up = vec3(cf * sa, sf * s0 + cf * c0 * ca, -(sf * c0 - cf * s0 * ca));
	o.north = vec3(-sf * sa, cf * s0 - sf * c0 * ca, -(cf * c0 + sf * s0 * ca));
	o.squeeze = max(cf, 0.02);
	return o;
}

// Place d'un point de la carte à l'altitude `h`. Juste jusqu'à k = 0 en simple précision.
vec3 place_of(vec2 d, float h) {
	float a = d.x * curve;
	float b = -d.y * curve;
	float f = base_lat + b;
	float half_a = sin(0.5 * a);
	float half_b = sin(0.5 * b);
	float bend = 2.0 * half_a * half_a;
	float cf = cos(f);
	vec3 p;
	if (curve > 1e-9) {
		p.x = cf * sin(a) / curve;
		p.z = -(sin(b) + cf * sin(base_lat) * bend) / curve;
		p.y = (-2.0 * half_b * half_b - cf * cos(base_lat) * bend) / curve;
	} else {
		p = vec3(d.x, 0.0, d.y);
	}
	return p + frame_at(d).up * h;
}

// Altitude au-dessus de la mer d'un point quelconque de l'espace.
float altitude_of(vec3 p) {
	float q = 2.0 * p.y + curve * dot(p, p);
	return q / (1.0 + sqrt(max(1.0 + curve * q, 0.0)));
}

vec4 catmull(float t) {
	float t2 = t * t;
	float t3 = t2 * t;
	return 0.5 * vec4(-t3 + 2.0 * t2 - t, 3.0 * t3 - 5.0 * t2 + 2.0, -3.0 * t3 + 4.0 * t2 + t, t3 - t2);
}

// La même surface que `WorldMap::altitude_mm`.
float map_bicubic(vec2 d) {
	ivec2 cells = textureSize(map_height, 0);
	vec2 at = (target_at + d) / WORLD * vec2(cells) - 0.5;
	ivec2 base = ivec2(floor(at));
	vec2 t = at - vec2(base);
	vec4 wx = catmull(t.x);
	vec4 wy = catmull(t.y);
	float sum = 0.0;
	for (int j = 0; j < 4; j++) {
		float row = 0.0;
		for (int i = 0; i < 4; i++) {
			ivec2 c = base + ivec2(i - 1, j - 1);
			c.x = (c.x + cells.x * 2) % cells.x;
			c.y = clamp(c.y, 0, cells.y - 1);
			row += wx[i] * texelFetch(map_height, c, 0).r;
		}
		sum += wy[j] * row;
	}
	return sum;
}

float tier_share(vec2 d, int tier, float pitch) {
	vec2 at = (tier_from[tier] + d / pitch) / TIER_TILE + 0.5;
	// Hors de la fenêtre, l'étage boucle : il n'a rien à dire. La fenêtre est calée sur ses carrés, pas
	// sur le point visé : la juger à la distance montrait, d'un côté, les hauteurs du bord opposé.
	vec2 spot = tier_inside[tier] + d / pitch;
	float held = step(max(abs(spot.x / TIER_SIDE - 0.5), abs(spot.y / TIER_SIDE - 0.5)), 0.5);
	float w = textureLod(tier_weight, vec3(at / (TIER_SIDE / TIER_TILE), float(tier)), 0.0).r;
	return held * smoothstep(0.02, 0.40, w);
}

// Hauteur du sol pour un détail de `size` mètres. Du plus fin utile au plus grossier : un étage absent
// laisse sa part au suivant. `grain` : pas des hauteurs réellement lues.
float ground_height(vec2 d, float size, out float grain) {
	float lod = log2(max(size, FINEST) / FINEST);
	float left = 1.0;
	float h = 0.0;
	grain = 0.0;
	for (int tier = tier_first; tier < TIERS; tier++) {
		float share = clamp(float(tier) + 1.0 - lod, 0.0, 1.0);
		if (share > 0.0 && left > 0.003) {
			float pitch = FINEST * float(1 << tier);
			share *= left * tier_share(d, tier, pitch);
			if (share > 0.0) {
				vec2 uv = (tier_from[tier] + d / pitch + 0.5) / TIER_SIDE;
				h += share * textureLod(tier_height, vec3(uv, float(tier)), 0.0).r;
				grain += share * pitch;
				left -= share;
			}
		}
	}
	if (left > 0.0) {
		float wide = 0.0;
		if (world_ready > 0.0) {
			vec2 uv = ((target_at + d) / 24.0 + 0.5) / (WORLD / 24.0);
			uv.y = clamp(uv.y, 0.0004, 0.9996);
			wide = textureLod(world_height, uv, max(lod - float(TIERS), 0.0)).r * world_ready;
		}
		if (world_ready < 1.0) {
			wide += map_bicubic(d) * (1.0 - world_ready);
		}
		h += left * wide;
		grain += left * max(24.0, size);
	}
	return h - 900.0 * drowned(d);
}

// Niveau de l'eau d'un lac autour de `d`, très bas s'il n'y en a pas. À l'écart des cases du lac, le niveau
// plonge en douceur : un creux voisin plus bas que le lac ne s'emplit pas jusqu'au bord droit d'une case.
float lake_level(vec2 d) {
	ivec2 cells = textureSize(map_lake, 0);
	vec2 at = (target_at + d) / WORLD * vec2(cells);
	ivec2 base = ivec2(floor(at));
	vec2 t = at - vec2(base) - 0.5;
	vec3 wx = vec3(0.5 * (0.5 - t.x) * (0.5 - t.x), 0.75 - t.x * t.x, 0.5 * (0.5 + t.x) * (0.5 + t.x));
	vec3 wy = vec3(0.5 * (0.5 - t.y) * (0.5 - t.y), 0.75 - t.y * t.y, 0.5 * (0.5 + t.y) * (0.5 + t.y));
	float level = -10000.0;
	float held = 0.0;
	for (int j = 0; j < 3; j++) {
		for (int i = 0; i < 3; i++) {
			ivec2 c = base + ivec2(i - 1, j - 1);
			c.x = (c.x + cells.x * 2) % cells.x;
			c.y = clamp(c.y, 0, cells.y - 1);
			float one = texelFetch(map_lake, c, 0).r;
			if (one > -9000.0) {
				level = max(level, one);
				held += wx[i] * wy[j];
			}
		}
	}
	level -= 900.0 * drowned(d);
	return held > 0.0 ? level - 40.0 * pow(1.0 - smoothstep(0.0, 0.30, held), 3.0) : -10000.0;
}
