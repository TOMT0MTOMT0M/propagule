// Le ciel tel qu'on le voit : la nuit (étoiles, voie lactée, lune, aurore, étoiles filantes) et la
// couverture de nuages du jour. Commun au ciel (sky.gdshader) et aux reflets de l'eau (water.gdshader).
// L'incluant déclare `wx_cloud` et `wx_fog`. Un shader spatial, où les fonctions n'ont pas `TIME`,
// le redéfinit avant l'inclusion.

// Aurore, étoiles filantes et pluie d'étoiles : celles du module météo.
#include "res://weather/shaders/sky_phenomena.gdshaderinc"
// Les nuages : la voûte fixe du chargement, ou deux voûtes en marche.
#include "res://weather/open_clouds.gdshaderinc"

uniform float night = 0.0;
uniform float night_gain = 1.0; // compense l'énergie du fond, baissée la nuit
uniform vec3 moon_dir = vec3(-0.6, 0.5, 0.6);
// Les nuages sont cuits pour un soleil à 14°. Ce qui leur en reste à cette heure : lumière directe, et
// lumière du ciel sur leurs côtés à l'ombre (`weather/open_sky.gd`). À 1, tels qu'ils sont cuits.
uniform vec3 cloud_day = vec3(1.0);
uniform float cloud_shade = 1.0;
// Vers le vrai soleil, à plat. Plus il est long, plus la teinte des nuages vient de lui et non de leur
// cuisson ; nul, ils restent tels que cuits.
uniform vec3 cloud_turn = vec3(0.0);
// Le soir, le côté des nuages à l'ombre, dos au couchant : vers le soleil, à plat ; sa longueur est la part de la teinte
// `DUSK_SHADE`. Nul : la teinte de la cuisson, celle d'un ciel de jour.
uniform vec3 cloud_dusk = vec3(0.0);
const vec3 DUSK_SHADE = vec3(1.376, 0.927, 0.797); // garde la clarté d'un côté à l'ombre
uniform float cloud_hides = 0.0; // à 1, un nuage du jour cache les étoiles et la lune derrière lui
uniform float star_light = 1.0; // éclat des étoiles, 0 tant que le soir est trop clair pour elles
uniform float star_air = 0.0; // à 1, l'air mange les étoiles basses ; 0 sur la rive
// La lune qui bouge et change de phase. Par défaut : celle de la rive, pleine et fixe.
uniform float moon_size = 1.0; // taille du disque, celle de la rive valant 1
uniform vec3 moon_sun = vec3(0.0); // d'où vient le soleil pour la lune ; nul, elle est pleine
uniform vec3 moon_tone = vec3(1.0); // teinte et éclat du disque
uniform float moon_light = 1.0; // ce que la lune éclaire du ciel et des nuages
uniform float milky_light = 1.0; // éclat de la Voie lactée, que la lune efface
// À 1, les nuages de nuit sont opaques et reçoivent la lumière de la lune sur leur bord tourné vers elle ;
// à 0, ils gardent la clarté de leur cuisson.
uniform float cloud_moon = 0.0;
// À 1, un ciel de pluie se ferme pour de bon : une couche basse, presque unie, sans soleil ni cumulus derrière
// (`weather/open_sky.gd`) ; 0 sur la rive.
uniform float rain_lid = 0.0;
const float CLOUD_SHADED = 0.45; // clarté d'un côté à l'ombre, mesurée sur la cuisson

// Moutonnement du ciel couvert. En marche, son propre bruit, que le vent emporte : la voûte, elle, glisse.
float lid_grain(vec3 dir, float up) {
	if (dome_moves < 0.5) {
		return textureLod(dome, dir.xz * 0.45 / (up + 0.35) + 0.5, 0.0).a;
	}
	return 1.0 - smoothstep(0.42, 0.68, fbm(dir.xz / (up + 0.35) * 2.2 - dome_drift * 1.63));
}

// Part du ciel que la couche de pluie ferme : 1 au plein temps de pluie, exactement, pour que rien ne passe.
float rain_shut() {
	return rain_lid * smoothstep(0.0, 0.85, wx_cloud);
}

// La couche de pluie, vue de dessous : du gris moyen à l'horizon à un peu plus clair au zénith, à peine marbrée
// (un dixième), par grandes masses que le vent emporte.
vec3 rain_layer(vec3 dir) {
	float up = max(dir.y, 0.0);
	vec2 at = dir.xz / (up + 0.35);
	float broad = fbm(at * 0.9 - dome_drift * 0.67);
	float fine = fbm(at * 2.6 - dome_drift * 1.92 + broad * 0.8);
	// Vers l'horizon, la marbrure se tasse et s'efface.
	float marble = 1.0 + ((broad - 0.47) * 0.42 + (fine - 0.47) * 0.16) * smoothstep(0.02, 0.35, up);
	return mix(vec3(0.405, 0.427, 0.465), vec3(0.525, 0.552, 0.595), sqrt(up)) * marble;
}

// Nuages et voile du jour posés sur le fond d'atmosphère `base`.
vec3 sky_cover(vec3 dir, vec3 base) {
	float up = max(dir.y, 0.0);
	float shut = rain_shut();
	if (up > 0.0 && shut < 1.0) {
		vec4 cloud = dome_at(dir);
		// Au-delà de cette clarté, c'est du soleil : les deux parts s'ajoutent, le relief ne s'inverse pas.
		float clear = dot(cloud.rgb, vec3(0.2126, 0.7152, 0.0722)) / max(1.0 - cloud.a, 0.001);
		float sunny = max(1.0 - CLOUD_SHADED / max(clear, 0.001), 0.0);
		vec3 shade_tone = vec3(cloud_shade);
		float dusk_part = length(cloud_dusk);
		if (dusk_part > 0.0) {
			float facing_dusk = dot(dir.xz / max(length(dir.xz), 0.001), cloud_dusk.xz / dusk_part);
			shade_tone *= mix(vec3(1.0), DUSK_SHADE, dusk_part * (1.0 - smoothstep(-0.35, 0.35, facing_dusk)));
		}
		vec3 lit = cloud.rgb * (shade_tone + (cloud_day - shade_tone) * sunny);
		// En marche, la cuisson suit déjà le vrai soleil.
		float turned = length(cloud_turn) * (1.0 - dome_moves);
		if (turned > 0.0) {
			// La cuisson garde son relief ; sa part de soleil, du mauvais côté, est adoucie, et sa teinte
			// vient du vrai soleil : chaude vers lui, presque grise à l'opposé, où les dessous restent froids.
			float facing = 0.5 + 0.5 * dot(dir.xz / max(length(dir.xz), 0.001), cloud_turn.xz / turned);
			float warm = facing * facing * facing;
			vec3 tint = mix(vec3(dot(cloud_day, vec3(0.2126, 0.7152, 0.0722))), cloud_day, 0.55 + 0.45 * warm);
			vec3 plain = cloud.rgb * min(CLOUD_SHADED / max(clear, 0.001), 1.0);
			vec3 turning = cloud.rgb * (cloud_shade + (tint - cloud_shade) * sunny * 0.7);
			lit = mix(lit, turning + plain * cloud_day * 1.2 * warm, turned);
		}
		base = base * cloud.a + lit;
	}
	// Ciel couvert : voûte grise, plus claire au zénith, soleil noyé.
	if (shut < 1.0) {
		vec3 lid = mix(vec3(0.42, 0.45, 0.50), vec3(0.62, 0.66, 0.74), up) * (0.85 + 0.3 * lid_grain(dir, up)) * cloud_shade;
		base = mix(base, lid, wx_cloud * 0.95);
	}
	if (shut > 0.0) {
		base = mix(base, rain_layer(dir) * cloud_shade, shut);
	}
	// Sous l'horizon : sol sombre, pour que l'ambiance vienne surtout d'en haut.
	return mix(base, vec3(0.05, 0.05, 0.035), smoothstep(0.0, -0.12, dir.y));
}

// `wx_stars` élargi à la taille du pixel : `spread` est l'angle qu'il couvre, 0 pour le ciel.
// Un point plus petit qu'un pixel fourmille ; élargi, il garde presque son éclat.
vec3 wide_stars(vec3 dir, float spread) {
	vec3 p = dir * 330.0;
	vec3 cell = floor(p);
	float r = h21(cell.xy + cell.z * 17.3);
	if (r < 0.984) {
		return vec3(0.0);
	}
	float d = length(fract(p) - 0.5);
	float mag = 0.07 + 2.2 * pow(h21(cell.zy + 4.1), 9.0);
	vec3 tint = mix(vec3(1.0, 0.86, 0.72), vec3(0.76, 0.84, 1.0), h21(cell.xz + 9.0));
	float size = clamp(spread * 330.0, 0.36, 0.62);
	return tint * mag * smoothstep(size, 0.0, d) * (0.36 / size);
}

// Un nuage de nuit, sur le fond `behind`. Sa cuisson vaut pour un autre soleil : la voûte est relue de
// proche en proche vers la lune, et ce que la lumière traverse dit l'ombre. Bord clair du côté de la lune,
// cœur sombre ; et plus elle est loin, plus il est noir.
vec3 moonlit_cloud(vec3 dir, vec4 heap, vec2 hung, float mu, float away, vec3 behind) {
	vec3 cloud = behind * 0.42;
	if (moon_light <= 0.0) {
		return cloud;
	}
	vec3 toward = (moon_dir - dir * mu) / sqrt(max(1.0 - mu * mu, 0.000001));
	float depth = (1.0 - heap.a) * 0.35;
	float reach = 0.006;
	for (int i = 0; i < 5; i++) {
		vec3 at = dir + toward * min(reach, away);
		depth += 1.0 - dome_from(normalize(vec3(at.x, max(at.y, 0.0), at.z)), hung).a;
		reach *= 1.9;
	}
	// Près du bord, la lumière traverse ; plus loin, les bourgeons viennent de la cuisson, surtout là où
	// peu de nuage les sépare de la lune : son côté éclairé, lui, est celui d'un autre soleil.
	float clear = dot(heap.rgb, vec3(0.2126, 0.7152, 0.0722)) / max(1.0 - heap.a, 0.001);
	float near = 0.05 + 0.30 * exp(-away * 3.2) + 0.65 * exp(-away * 9.0);
	float lit = near * exp(-depth * 0.6);
	lit += (0.10 + 0.16 * exp(-away * 1.6)) * smoothstep(0.35, 1.9, clear) * exp(-depth * 0.5);
	lit *= 0.55 + 0.45 * smoothstep(0.25, 0.9, clear);
	return cloud + vec3(0.24, 0.285, 0.37) * lit * moon_light;
}

// Le ciel de nuit, en valeurs finales : fond bleu profond, étoiles, voie lactée, lune, et des
// nuages que la lune éclaire.
vec3 night_sky(vec3 dir, float spread, float moon_gain) {
	float up = max(dir.y, 0.0);
	float mu = dot(dir, moon_dir);
	vec3 color = mix(vec3(0.020, 0.034, 0.070), vec3(0.002, 0.005, 0.018), pow(up, 0.45));
	// Sans lune, le haut du ciel s'assombrit ; l'horizon reste au-dessus du sol, qui ne fait pas plus noir.
	color *= mix(mix(1.0, 0.55, sqrt(up)), 1.0, moon_light);
	color += vec3(0.014, 0.022, 0.040) * pow(max(mu, 0.0), 6.0) * moon_light;
	vec3 behind = color;

	// Nuages : la forme de ceux du jour, et des masses quand le temps se couvre.
	vec2 hung = dome_reach(dir); // leur distance, la même pour les relectures voisines
	vec4 heap = dome_from(dir, hung);
	vec2 p = dir.xz / (up + 0.16);
	float big = fbm(p * 1.1 + vec2(TIME * 0.004, 0.0));
	float fine = fbm(p * 3.6 + big * 1.7);
	float lid = smoothstep(0.55, 1.0, wx_cloud) * smoothstep(0.22, 0.62, big * 0.75 + fine * 0.35 + wx_cloud * 0.16);
	float thick = clamp(max((1.0 - heap.a) * smoothstep(0.05, 0.6, wx_cloud + 0.35), lid), 0.0, 1.0);
	thick = mix(thick, max(1.0 - heap.a, lid), cloud_moon);
	float relief = mix(dot(heap.rgb, vec3(0.3, 0.5, 0.2)) * 0.6, fine, lid);
	// Sous la pluie, une seule couche, presque unie : ni cumulus, ni trou, ni étoile.
	float shut = rain_shut();
	lid = max(lid, shut);
	thick = max(thick, shut);
	relief = mix(relief, 0.46 + 0.10 * (big - 0.47) + 0.06 * (fine - 0.47), shut);
	float open = 1.0 - thick;
	// `thick` ne dit que la clarté du nuage : par temps clair il en laisse passer près de la moitié.
	float bare = min(open, mix(1.0, heap.a, cloud_hides));

	float above = smoothstep(0.0, 0.10, dir.y) * (1.0 - wx_fog * 0.8);
	// L'air mange les étoiles basses : un quart de magnitude par épaisseur d'air, dix épaisseurs à 5 degrés.
	float clear_air = mix(1.0, exp(-0.23 * (1.0 / (up + 0.025) - 1.0)), star_air);
	vec3 axis = normalize(vec3(0.50, 0.42, 0.76));
	float off = dot(dir, axis);
	float band = exp(-off * off * 16.0);
	float dust = fbm(dir.xz / (up + 0.5) * 6.0);
	float lane = smoothstep(0.42, 0.66, fbm(dir.xz / (up + 0.5) * 11.0 + 7.0)) * exp(-off * off * 90.0);
	vec3 milky = mix(vec3(0.016, 0.024, 0.052), vec3(0.052, 0.040, 0.042), dust * band) * band * (0.35 + 1.5 * dust * dust) * (1.0 - 0.7 * lane);
	float wink = 0.85 + 0.15 * sin(TIME * 2.3 + dot(floor(dir * 330.0), vec3(1.7, 3.1, 2.3)));
	vec3 stars = wide_stars(dir, spread) * wink + wide_stars(dir.zxy * 1.63, spread * 1.63) * (0.12 + 0.5 * band);
	color += (stars * 1.1 + milky * milky_light * star_light) * star_light * above * clear_air * bare * bare;

	// La lune, grossie pour qu'on la lise : mers sombres, bord adouci, halo.
	float away = acos(clamp(mu, -1.0, 1.0));
	float disc = smoothstep(0.0215 * moon_size + spread, 0.0200 * moon_size - spread, away);
	if (disc > 0.0) {
		vec3 side = normalize(cross(moon_dir, vec3(0.0, 1.0, 0.0)));
		vec2 face = vec2(dot(dir, side), dot(dir, cross(side, moon_dir))) / (0.021 * moon_size);
		float seas = smoothstep(0.42, 0.72, fbm(face * 2.3 + 4.0));
		float limb = sqrt(max(1.0 - dot(face, face) * 0.75, 0.0));
		vec3 rock = vec3(0.62, 0.66, 0.72) * (1.0 - 0.38 * seas) * (0.5 + 0.5 * limb) * (0.85 + 0.3 * fbm(face * 9.0));
		rock *= moon_tone * moon_gain;
		if (dot(moon_sun, moon_sun) > 0.0) {
			// Une boule éclairée d'un côté ; de l'autre, la lumière cendrée sur le fond du ciel.
			vec3 ball = side * face.x + cross(side, moon_dir) * face.y - moon_dir * sqrt(max(1.0 - dot(face, face), 0.0));
			rock = behind + rock * mix(0.02, 1.0, smoothstep(-0.05, 0.12, dot(ball, moon_sun)));
		}
		color = mix(color, rock, disc * min(1.0 - thick * 0.96, mix(1.0, heap.a, cloud_hides)));
	}
	color += vec3(0.10, 0.13, 0.20) * exp(-away * 22.0) * (1.0 - thick * 0.6) * moon_light;

	if (shower > 0.0) {
		color += wx_shower(dir) * bare * above;
	}
	if (star_age >= 0.0) {
		color += vec3(0.85, 0.92, 1.0) * streak(dir, star_from, star_to, star_age) * 5.0 * bare;
	}

	// Les nuages couvrent le fond : ventres sombres, liserés d'argent du côté de la lune.
	vec3 cloud = mix(vec3(0.001, 0.003, 0.009), vec3(0.024, 0.033, 0.056), clamp(relief * 2.2 - 0.45, 0.0, 1.0));
	float rim = thick * (1.0 - thick) * 4.0;
	cloud += vec3(0.11, 0.14, 0.21) * (rim * pow(max(mu, 0.0), 3.0) + 0.22 * pow(max(mu, 0.0), 14.0) * (1.0 - relief * 0.6));
	cloud += vec3(0.010, 0.014, 0.024) * rim;
	if (cloud_moon > 0.0 && thick > 0.0) {
		vec3 lit = moonlit_cloud(dir, heap, hung, mu, away, behind);
		cloud = mix(cloud, mix(lit, cloud * moon_light + behind * 0.3, lid), cloud_moon);
	}
	color = mix(color, cloud, thick * smoothstep(-0.01, 0.07, dir.y));
	return mix(color, vec3(0.004, 0.007, 0.012), smoothstep(0.0, -0.08, dir.y));
}

// Ce que l'aurore ajoute au ciel de nuit, par temps plus ou moins couvert.
float aurora_veil() {
	return 4.0 * (1.0 - 0.85 * smoothstep(0.5, 1.0, wx_cloud));
}

// L'aurore pour un reflet : les mêmes rideaux, dix coupes au lieu de trente-quatre, un peu élargis.
vec3 aurora_mirror(vec3 dir) {
	if (dir.y < 0.03) {
		return vec3(0.0);
	}
	vec3 sum = vec3(0.0);
	for (int i = 0; i < 10; i++) {
		float up = (float(i) + 0.5) / 10.0;
		vec2 p = dir.xz / (dir.y + 0.06) * (1.0 + up * 0.986);
		for (int c = 0; c < 2; c++) {
			float fold = sin(p.x * 0.9 + float(c) * 2.4 + TIME * 0.05) * 0.45 + (noise(vec2(p.x * 1.6 - TIME * 0.07, float(c) * 5.0)) - 0.5) * 1.1;
			float d = abs(p.y - (-2.6 - float(c) * 1.9 + fold));
			float rays = 0.25 + 0.75 * pow(noise(vec2((p.x + fold * 0.6) * 11.0, TIME * 0.35 + float(c) * 9.0)), 2.0);
			float swell = smoothstep(0.25, 0.7, noise(vec2(p.x * 0.45 + TIME * 0.03, float(c) * 3.0)));
			vec3 tint = mix(vec3(0.08, 1.0, 0.45), vec3(0.34, 0.16, 0.62), smoothstep(0.2, 0.85, up));
			sum += tint * exp(-d * 6.0) * rays * swell * smoothstep(0.0, 0.08, up) * exp(-up * 2.6);
		}
	}
	return sum * 0.12 * smoothstep(0.03, 0.2, dir.y);
}
