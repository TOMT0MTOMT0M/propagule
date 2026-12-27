// Le ciel physique lu dans les cartes cuites par sky_bake.gd : air (`sky_ray`) et brume
// (`sky_haze`) selon l'angle au soleil (x) et la hauteur du regard (y, serrée vers l'horizon).
// Elles ne dépendent que de la hauteur du soleil et ne sont refaites que quand il bouge. Sans
// elles (`sky_baked` faux), la boucle d'origine. À inclure après atmosphere.gdshaderinc, qui
// reste du GLSL pur : la cuisson des nuages le réutilise tel quel.
uniform bool sky_baked = false;
uniform sampler2D sky_ray : filter_linear, repeat_disable;
uniform sampler2D sky_haze : filter_linear, repeat_disable;
// Ce que l'air du pays porte de poussière et d'humidité (`world/open_air.gd`) ; 1 partout ailleurs.
uniform vec3 site_dust = vec3(1.0);
// Et ce qu'il fait à son bleu : rien à l'horizon, tout à 14 degrés de haut.
uniform vec3 site_ray = vec3(1.0);
// Soleil près de l'horizon : ce que le bas du ciel, loin de lui, prend au ciel plus haut (`weather/open_sky.gd`).
// À 0, partout ailleurs que dans le monde ouvert, rien ne change.
uniform float low_sky = 0.0;
const float LOW_TOP = 0.12; // sinus de la hauteur où cela finit, 7 degrés
const float LOW_FROM = 0.13; // et de celle où le ciel est pris
// La ceinture de Vénus, dos au soleil bas : part, sinus du haut de l'ombre de la Terre, force de l'ombre, force du
// rose (`weather/open_sky.gd`). Nul partout ailleurs que dans le monde ouvert.
uniform vec4 dusk_belt = vec4(0.0);
// Teintes de clarté 1 : elles changent la couleur, jamais la clarté.
const vec3 BELT_ROSE = vec3(1.444, 0.878, 0.898);
const vec3 BELT_PALE = vec3(1.146, 0.958, 0.988); // quand le soleil monte
const vec3 BELT_SHADE = vec3(0.890, 1.011, 1.213);
const vec3 BELT_BLUE = vec3(0.891, 1.002, 1.296);

vec3 sky_air(vec3 dir, vec3 sun, int steps) {
	if (!sky_baked) {
		return sky_light(dir, sun, steps);
	}
	dir = normalize(vec3(dir.x, max(dir.y, 0.004), dir.z));
	float mu = dot(dir, sun);
	vec2 size = vec2(textureSize(sky_ray, 0));
	vec2 at = vec2(mu * 0.5 + 0.5, sqrt(clamp((dir.y - 0.004) / 0.996, 0.0, 1.0)));
	at = (at * (size - 1.0) + 0.5) / size;
	vec3 blue = mix(vec3(1.0), site_ray, clamp(dir.y * 4.0, 0.0, 1.0));
	return sky_shade(textureLod(sky_ray, at, 0.0).rgb * blue, textureLod(sky_haze, at, 0.0).rgb * site_dust, mu);
}

// Le calcul ne suit qu'un rebond : loin du soleil, l'ombre de la Terre y tombe de moitié en trois degrés. En
// vrai, l'air éclairé au-dessus d'elle la remplit presque : une bande terne, à peine plus sombre.
vec3 sky_low(vec3 dir, vec3 sun, int steps) {
	vec3 air = sky_air(dir, sun, steps);
	if (low_sky > 0.0 && dir.y < LOW_TOP) {
		float part = low_sky * (1.0 - smoothstep(0.0, LOW_TOP, dir.y)) * (1.0 - smoothstep(0.55, 0.95, dot(dir, sun)));
		if (part > 0.0) {
			vec2 way = dir.xz / max(length(dir.xz), 0.001) * sqrt(1.0 - LOW_FROM * LOW_FROM);
			air = mix(air, sky_air(vec3(way.x, LOW_FROM, way.y), sun, steps), part * 0.8);
		}
	}
	return air;
}

// Avec un seul rebond, le ciel opposé au soleil bas est aussi orange que le couchant. En vrai, l'air éclairé au-dessus
// de l'ombre de la Terre renvoie un rose pâle mêlé de bleu, et l'ombre, au ras de l'horizon, est gris-bleu.
vec3 belt_air(vec3 air, vec3 dir, vec3 sun) {
	float belt_up = max(dir.y, 0.0);
	float facing_sun = dot(dir.xz, sun.xz) / max(length(dir.xz) * length(sun.xz), 0.0001);
	float belt_part = dusk_belt.x * (1.0 - smoothstep(-0.35, 0.35, facing_sun)) * (1.0 - smoothstep(0.40, 0.80, belt_up));
	if (belt_part <= 0.0) {
		return air;
	}
	float shaded = dusk_belt.z * (1.0 - smoothstep(dusk_belt.y * 0.4, dusk_belt.y * 1.6 + 0.02, belt_up));
	vec3 hue = mix(mix(BELT_PALE, BELT_ROSE, dusk_belt.w), BELT_SHADE, shaded);
	hue = mix(hue, BELT_BLUE, smoothstep(0.12, 0.40, belt_up));
	return mix(air, dot(air, vec3(0.2126, 0.7152, 0.0722)) * hue, belt_part);
}

vec3 sky_light_baked(vec3 dir, vec3 sun, int steps) {
	vec3 air = sky_low(dir, sun, steps);
	return dusk_belt.x > 0.0 ? belt_air(air, dir, sun) : air;
}
