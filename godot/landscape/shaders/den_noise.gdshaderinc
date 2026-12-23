// Bruits calculés en volume pour les parois des gîtes : lus à la position du monde, ils ne
// s'étirent sur aucune face, ne se raccordent nulle part et ne se répètent pas à moins de 32 cases.

uvec3 den_mix(uvec3 v) {
	v = v * 1664525u + 1013904223u;
	v.x += v.y * v.z;
	v.y += v.z * v.x;
	v.z += v.x * v.y;
	v ^= v >> 16u;
	v.x += v.y * v.z;
	v.y += v.z * v.x;
	v.z += v.x * v.y;
	return v;
}

vec3 den_hash(ivec3 cell) {
	return vec3(den_mix(uvec3(cell)) >> 8u) / 16777216.0;
}

// Volume de tirages au hasard, 32 cases de côté (`remains.gd`, `dice`).
uniform sampler3D dice : filter_linear, repeat_enable;

// Bruit de valeurs, 0 à 1 : une lecture du volume au lieu de huit tirages.
float den_noise(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = p - cell;
	f = f * f * (3.0 - 2.0 * f);
	return textureLod(dice, (cell + f + 0.5) / 32.0, 0.0).x;
}

struct Cell {
	float near; // distance au germe le plus proche
	float next; // au second
	vec3 away; // du germe au point
	vec3 id; // trois tirages propres à la cellule
};

// Cellules en volume. Huit germes suffisent quand ils restent près du centre de leur case.
Cell den_cell(vec3 p) {
	ivec3 base = ivec3(floor(p - 0.5));
	Cell c = Cell(8.0, 8.0, vec3(0.0), vec3(0.0));
	for (int k = 0; k < 8; k++) {
		ivec3 at = base + ivec3(k & 1, (k >> 1) & 1, k >> 2);
		vec3 h = den_hash(at);
		vec3 d = p - (vec3(at) + 0.2 + 0.6 * h);
		float far = dot(d, d);
		if (far < c.near) {
			c.next = c.near;
			c.near = far;
			c.away = d;
			c.id = fract(h.yzx * 17.13 + h.zxy * 5.71);
		} else {
			c.next = min(c.next, far);
		}
	}
	c.near = sqrt(c.near);
	c.next = sqrt(c.next);
	return c;
}

// Relief d'une hauteur en mètres, par les dérivées à l'écran (M. Mikkelsen, « Surface
// Gradient »). `at` et `normal` en repère de vue.
vec3 den_bump(vec3 at, vec3 normal, float height) {
	vec3 sx = dFdx(at);
	vec3 sy = dFdy(at);
	vec3 r1 = cross(sy, normal);
	vec3 r2 = cross(normal, sx);
	float det = dot(sx, r1);
	vec3 grad = sign(det) * (dFdx(height) * r1 + dFdy(height) * r2);
	return normalize(abs(det) * normal - grad);
}
