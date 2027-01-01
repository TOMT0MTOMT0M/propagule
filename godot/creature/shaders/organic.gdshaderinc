// Bruits en position de repos, avec leur gradient. Aucune texture, aucune UV.
// Hachage : pcg3d de Mark Jarzynski et Marc Olano (MIT, © 2020) : https://github.com/markjarzynski/PCG3D
// Bruit à dérivées adapté d'Inigo Quilez (MIT, © 2017) : https://www.shadertoy.com/view/4dffRH

vec3 hash3(ivec3 c) {
	uvec3 v = uvec3(c + ivec3(32768)) * 1664525u + 1013904223u;
	v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
	v ^= v >> 16u;
	v.x += v.y * v.z; v.y += v.z * v.x; v.z += v.x * v.y;
	return vec3(v >> 8u) / 16777215.0;
}

// Cloche centrée en 0. `pow(x, 2.0)` n'est pas défini pour un `x` négatif : on multiplie.
float gauss(float x) {
	return exp(-x * x);
}

// Bruit de gradient : x = valeur (environ -0,7 à 0,7), yzw = dérivées.
vec4 noise_d(vec3 p) {
	ivec3 i = ivec3(floor(p));
	vec3 f = fract(p);
	vec3 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	vec3 du = 30.0 * f * f * (f * (f - 2.0) + 1.0);
	vec3 ga = hash3(i) * 2.0 - 1.0;
	vec3 gb = hash3(i + ivec3(1, 0, 0)) * 2.0 - 1.0;
	vec3 gc = hash3(i + ivec3(0, 1, 0)) * 2.0 - 1.0;
	vec3 gd = hash3(i + ivec3(1, 1, 0)) * 2.0 - 1.0;
	vec3 ge = hash3(i + ivec3(0, 0, 1)) * 2.0 - 1.0;
	vec3 gf = hash3(i + ivec3(1, 0, 1)) * 2.0 - 1.0;
	vec3 gg = hash3(i + ivec3(0, 1, 1)) * 2.0 - 1.0;
	vec3 gh = hash3(i + ivec3(1, 1, 1)) * 2.0 - 1.0;
	float va = dot(ga, f);
	float vb = dot(gb, f - vec3(1, 0, 0));
	float vc = dot(gc, f - vec3(0, 1, 0));
	float vd = dot(gd, f - vec3(1, 1, 0));
	float ve = dot(ge, f - vec3(0, 0, 1));
	float vf = dot(gf, f - vec3(1, 0, 1));
	float vg = dot(gg, f - vec3(0, 1, 1));
	float vh = dot(gh, f - vec3(1, 1, 1));
	float k0 = va, k1 = vb - va, k2 = vc - va, k3 = ve - va;
	float k4 = va - vb - vc + vd, k5 = va - vc - ve + vg, k6 = va - vb - ve + vf;
	float k7 = -va + vb + vc - vd + ve - vf - vg + vh;
	float value = k0 + u.x * k1 + u.y * k2 + u.z * k3 + u.x * u.y * k4 + u.y * u.z * k5
			+ u.z * u.x * k6 + u.x * u.y * u.z * k7;
	vec3 grad = ga + u.x * (gb - ga) + u.y * (gc - ga) + u.z * (ge - ga)
			+ u.x * u.y * (ga - gb - gc + gd) + u.y * u.z * (ga - gc - ge + gg)
			+ u.z * u.x * (ga - gb - ge + gf)
			+ u.x * u.y * u.z * (-ga + gb + gc - gd + ge - gf - gg + gh)
			+ du * vec3(k1 + u.y * k4 + u.z * k6 + u.y * u.z * k7,
					k2 + u.z * k5 + u.x * k4 + u.z * u.x * k7,
					k3 + u.x * k6 + u.y * k5 + u.x * u.y * k7);
	return vec4(value, grad);
}

// Cellules de Voronoï 3D coupées par la surface : écailles, plaques, pores.
// `border` : distance au bord, `slope` : son gradient, `to` : du centre vers p, `rnd` : tirage.
void cells(vec3 p, float jitter, out float border, out vec3 slope, out vec3 to, out vec3 rnd) {
	ivec3 base = ivec3(floor(p));
	vec3 f = fract(p);
	float d1 = 9.0, d2 = 9.0;
	vec3 a = vec3(0.0), b = vec3(0.0);
	rnd = vec3(0.0);
	for (int z = -1; z <= 1; z++)
	for (int y = -1; y <= 1; y++)
	for (int x = -1; x <= 1; x++) {
		ivec3 o = ivec3(x, y, z);
		vec3 h = hash3(base + o);
		vec3 r = vec3(o) + 0.5 + (h - 0.5) * jitter - f;
		float d = dot(r, r);
		if (d < d1) { d2 = d1; b = a; d1 = d; a = r; rnd = h; }
		else if (d < d2) { d2 = d; b = r; }
	}
	vec3 n = normalize(b - a + 1e-5);
	border = dot(0.5 * (a + b), n);
	slope = -n;
	to = -a;
}

// Relief de Mikkelsen : le gradient est exprimé au repos, la normale dans la pose courante.
// C'est ce qui empêche la peau de glisser quand le corps bougera.
vec3 bump(vec3 view_pos, vec3 n, vec3 rest, vec3 grad, float unit_scale) {
	vec3 sx = dFdx(view_pos), sy = dFdy(view_pos);
	vec3 r1 = cross(sy, n), r2 = cross(n, sx);
	float det = dot(sx, r1);
	float hx = dot(grad, dFdx(rest)) * unit_scale;
	float hy = dot(grad, dFdy(rest)) * unit_scale;
	return normalize(abs(det) * n - sign(det) * (hx * r1 + hy * r2));
}
