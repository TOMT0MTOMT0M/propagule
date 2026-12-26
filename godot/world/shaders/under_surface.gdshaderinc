// L'envers d'une nappe d'eau, œil dessous (spec 032, B6) : variante `UNDER` de `open_lake.gdshader` et
// `open_sea.gdshader`, fabriquée et posée par `landscape/under_water.gd`. Au-dessus de l'œil, tout le ciel
// tient dans un cône de 97° ; autour, l'eau se renvoie à elle-même, plus sombre vers le bas.
// La couleur de l'eau devant l'œil, lumière comprise : la même que la brume, où tout finit par se fondre.
uniform vec3 under_veil = vec3(0.02, 0.05, 0.03);
uniform float under_sun = 0.0; // part du soleil qui perce, de 0 (nuit, couvert) à 1
// Clarté que le ciel de la fenêtre ne dépasse pas : de nuit, l'anneau et la lune y feraient des trous blancs.
uniform float under_ceiling = 100.0;

const float WATER_INDEX = 1.333;

// Du regard dans l'eau à celui qui en sort ; rend la part de lumière qui passe, 0 hors du cône.
// Près du bord, elle tombe toute seule (Fresnel) : pas de cercle net à dessiner.
float under_window(vec3 sight, vec3 up, out vec3 ray) {
	float facing = dot(sight, up);
	float leaving = 1.0 - WATER_INDEX * WATER_INDEX * (1.0 - facing * facing);
	float bent = sqrt(max(leaving, 0.0));
	ray = WATER_INDEX * sight + (bent - WATER_INDEX * facing) * up;
	ray.y = max(ray.y, 0.02);
	ray = normalize(ray);
	return facing > 0.0 ? 1.0 - (0.02 + 0.98 * pow(1.0 - bent, 5.0)) : 0.0;
}

vec3 under_light(vec3 sight, vec3 up, vec3 ray, vec3 sky, float window, vec3 toward) {
	vec3 back = reflect(sight, up);
	vec3 mirror = under_veil * mix(1.05, 0.38, smoothstep(0.0, 0.8, -back.y));
	float near_sun = max(dot(ray, toward), 0.0);
	sky += (pow(near_sun, 24.0) * 0.6 + pow(near_sun, 300.0) * 7.0) * under_sun * vec3(1.0, 0.93, 0.78);
	sky /= 1.0 + dot(sky, vec3(0.2126, 0.7152, 0.0722)) / under_ceiling;
	// L'eau traversée ajoute sa clarté : de nuit, la fenêtre reste ce qu'il y a de plus clair.
	return mix(mirror, sky * vec3(0.82, 0.97, 0.94) + under_veil * 1.4, window);
}

// --- Le corps à la surface ---
// Vu d'en dessous, ce qui dépasse de l'eau disparaît et ce qui trempe se double dans le miroir, tête en
// bas (réflexion totale). Sans ce double, le corps paraît scié sur une ligne droite.
uniform sampler2D under_screen : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D under_depth : hint_depth_texture, filter_nearest, repeat_disable;
// Milieu et rayon du corps suivi (repère de Godot, m ; rayon nul : aucun), puis le panneau debout où on le
// lit : sa normale (x, z) et l'épaisseur du corps autour (`open_lakes.gd`, `_stand_panel`).
uniform vec4 under_ball = vec4(0.0);
uniform vec3 under_panel = vec3(0.0);
uniform float under_thick = 0.0; // part de la vue perdue par mètre, celle de la brume

const float UNDER_LIP = 0.065; // m : le plus haut que l'eau remonte sur le corps

// Ce que montre une place de l'image (repère de Godot).
vec3 under_seen(vec2 uv, mat4 inv_proj, mat4 inv_view) {
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, textureLod(under_depth, uv, 0.0).r, 1.0);
	return (inv_view * vec4(v.xyz / v.w, 1.0)).xyz;
}

bool under_on_body(vec3 seen) {
	vec3 off = seen - under_ball.xyz;
	return dot(off, off) < under_ball.w * under_ball.w && abs(dot(off.xz, under_panel.xy)) < under_panel.z;
}

// Le corps que croise un rayon renvoyé vers le fond, et la part qu'il couvre : cinq lectures, de plus en
// plus écartées loin de la ligne d'eau, pour un reflet flou.
vec4 under_twin(vec3 eye, vec3 from, vec3 back, mat4 to_clip, mat4 inv_proj, mat4 inv_view) {
	float pace = dot(back.xz, under_panel.xy);
	float gone = abs(pace) > 1e-3 ? dot(under_ball.xz - from.xz, under_panel.xy) / pace : -1.0;
	vec3 at = from + back * gone;
	if (gone <= 0.0 || distance(at, under_ball.xyz) > under_ball.w) {
		return vec4(0.0);
	}
	float soft = 0.004 + 0.05 * clamp(from.y - at.y, 0.0, 0.8);
	vec3 side = vec3(-under_panel.y, 0.0, under_panel.x);
	vec2 taps[5] = vec2[](vec2(0.0), vec2(0.9, 0.5), vec2(-0.5, 0.9), vec2(-0.9, -0.5), vec2(0.5, -0.9));
	vec4 found = vec4(0.0);
	for (int i = 0; i < 5; i++) {
		vec3 spot = at + (side * taps[i].x + vec3(0.0, taps[i].y, 0.0)) * soft;
		vec4 clip = to_clip * vec4(spot, 1.0);
		vec2 uv = clip.xy / max(clip.w, 1e-3) * 0.5 + 0.5;
		if (clip.w <= 0.0 || any(lessThan(uv, vec2(0.001))) || any(greaterThan(uv, vec2(0.999)))) {
			continue;
		}
		vec3 seen = under_seen(uv, inv_proj, inv_view);
		if (seen.y < from.y && under_on_body(seen)) {
			found += vec4(textureLod(under_screen, uv, 0.0).rgb, 1.0);
		}
	}
	found.rgb /= max(found.a, 1.0);
	found.a *= 0.2;
	// L'image porte déjà la brume jusqu'au corps, et la nappe recevra la sienne : on ôte la première.
	float kept = max(exp(-distance(eye, at) * under_thick), 0.2);
	found.rgb = max(found.rgb - under_veil * (1.0 - kept), vec3(0.0)) / kept;
	return found;
}

// Couleur de la nappe et sa part (0 : on voit au travers), corps compris. `light` : la nappe sans lui.
vec4 under_face(vec2 uv, vec3 eye, vec3 from, vec3 up, vec3 light, float window, mat4 to_clip, mat4 inv_proj, mat4 inv_view) {
	vec3 off = from - under_ball.xyz;
	// Le reflet et la ligne d'eau tombent près du corps : ailleurs, rien à lire.
	if (under_ball.w <= 0.0 || dot(off.xz, off.xz) > 9.0 * under_ball.w * under_ball.w) {
		return vec4(light, 1.0);
	}
	vec3 sight = normalize(from - eye);
	// Au ras de l'eau, une ride enverrait le rayon au ciel : le miroir du corps est plus calme.
	vec3 back = reflect(sight, normalize(mix(vec3(0.0, 1.0, 0.0), up, 0.3)));
	back.y = -max(abs(back.y), 0.004);
	vec4 twin = under_twin(eye, from, normalize(back), to_clip, inv_proj, inv_view);
	light = mix(light, twin.rgb * 0.8 + under_veil * 0.12, twin.a * 0.75 * (1.0 - window));
	// La ligne d'eau : elle monte et descend le long du corps, et sa lèvre prend la lumière.
	vec3 seen = under_seen(uv, inv_proj, inv_view);
	float above = seen.y - from.y;
	if (above > UNDER_LIP * 2.0 || !under_on_body(seen)) {
		return vec4(light, 1.0);
	}
	float swell_ = 0.6 * sin(dot(seen.xz, vec2(9.0, 5.0)) + TIME * 2.1) + 0.4 * sin(dot(seen.xz, vec2(-7.0, 15.0)) - TIME * 1.7);
	float lip = UNDER_LIP * (0.55 + 0.45 * swell_);
	float bare = smoothstep(lip, lip - 0.008, above);
	float shine = smoothstep(lip + 0.022, lip + 0.004, above) * (1.0 - bare);
	return vec4(light + under_veil * 0.9 * shine, 1.0 - bare);
}
