// Les bouchées d'une carcasse entamée (spec 054), communes à la peau et au duvet. N'existe que sous `SKIN_BITTEN` :
// la peau d'une bête vivante n'en lit pas une ligne. Tout est au repos, en mètres de créature, sauf `bite_turn`.
// Une bouchée est l'empreinte d'une bouche, puis la lanière arrachée derrière elle, vers le mangeur qui recule.
// La même fonction sert au sommet et au pixel : le bord peint suit le bruit, quelle que soit la finesse du maillage.

const int BITES = 24;

uniform int bite_count = 0;
uniform vec4 bite_hull = vec4(0.0); // boule qui tient toutes les bouchées et leur auréole : au-delà, rien à lire
uniform vec4 bite_at[24]; // centre de l'empreinte sur la peau, creux
uniform vec4 bite_out[24]; // vers le dehors, tirage du bord
uniform vec4 bite_ahead[24]; // où pointe la gueule, à plat sur la peau ; demi-longueur
uniform vec4 bite_wide[24]; // demi-largeur, couche atteinte, lanière au-delà de l'empreinte, forme de la bouche
uniform vec4 bite_turn[24]; // quaternion, du repos à la pose
uniform vec4 bite_grain[24]; // sens des fibres (l'os), arête moyenne du maillage
uniform vec4 bite_sag[24]; // galbe de la peau au repos : chute sous le plan en travers, en long, croisée ; de la peau à l'axe
// Les côtes qu'un creux du tronc découvre, arrivé à l'os (`_lay_ribs` de `wounds.gd`) ; peintes au pixel, sans maillage.
uniform vec4 bite_rib[24]; // sens du tronc à plat sur la peau ; d'une côte à l'autre, 0 : aucune côte ici
uniform vec4 bite_rib_at[24]; // place du centre le long du tronc, pente ôtée ; dessus des côtes ; leur bas, leur haut
const float RIB_SLANT = 0.35; // elles se couchent vers l'arrière en descendant ; le même dans `wounds.gd`
// Le poil collé contre la plaie, et le poil souillé plus loin : la peau et le duvet prennent les mêmes. Sombres : au soleil
// du jeu, un bordeaux de tissu se lit comme de la peinture fraîche.
uniform vec3 hair_wet : source_color = vec3(0.165, 0.066, 0.062);
uniform vec3 hair_brown : source_color = vec3(0.175, 0.125, 0.108);

uniform float bite_stain = 0.0; // jusqu'où le poil est souillé, en mètres, selon la plus grande bouche (`docs/references/carcasse-mangee.md`)
uniform float bite_spent = 0.0; // part de la chair de toute la carcasse qui est partie
// Une prise qui n'a pas encore cédé (règle 19) : la peau monte en cloche vers la gueule.
uniform vec4 tug_at = vec4(0.0); // centre au repos ; rayon de la cloche, 0 : aucune prise
uniform vec3 tug_on = vec3(0.0); // le même, sur le corps posé
uniform vec3 tug_by = vec3(0.0); // où il est tiré, corps posé
// Une gueule pince une ligne, pas un point : sa demi-longueur, au repos et sur le corps posé ; et `tug_by`, au repos.
uniform vec3 tug_line = vec3(0.0);
uniform vec3 tug_line_on = vec3(0.0);
uniform vec3 tug_rest = vec3(0.0);

// La place de `off` le long de la ligne pincée, de -1 à 1.
float tug_share(vec3 off) {
	return clamp(dot(off, tug_line) / max(dot(tug_line, tug_line), 1e-8), -1.0, 1.0);
}

// La maigreur (spec 054, « ce qui part se voit ») : la peau se rabat vers l'os, par os, mêlée par les poids.
uniform vec4 lean_head[80]; // début de l'os au repos ; maigreur, de 0 à 1
uniform vec4 lean_tail[80]; // fin de l'os ; part du rayon qui reste quand toute la chair est partie
uniform vec4 lean_way[80]; // sens de l'os posé ; côtes le long de l'os ; négatif : le tronc, sans côtes ; 0 : ailleurs

// La carcasse vidée (lot F2) : là où la peau est partie d'un seul tenant, `open_pixel.gdshaderinc`. Tout vient de la part
// mangée ; `open_most` nul, rien de tout cela n'existe.
uniform float open_most = 0.0;
uniform vec4 lean_open[80]; // ouverture de l'os, de 0 à 1 ; chemin le long du tronc à son début ; sa longueur ; libre
uniform vec3 cage_span = vec3(0.04, 0.0, 0.0); // d'une côte à l'autre ; début et fin de la cage, le long du tronc

// La distance au bord de la région sans peau, en mètres, positive dedans, sans sa déchirure (`open_rag`). `skyward` : la
// normale posée vers le haut ; contre le sol, la peau reste. `told` : part de la cage, part des lombes, chemin le long du
// tronc, angle au-dessus du flanc (repos). `axis` : sens du tronc, posé. `size` : de la peau à l'axe.
float open_at(vec3 p, float skyward, ivec4 held_by, vec4 pull_by, out vec4 told, out vec3 axis, out float size) {
	told = vec4(0.0);
	axis = vec3(0.0);
	size = 0.0;
	float sum = 0.0, all = 0.0;
	for (int k = 0; k < 4; k++) {
		int b = held_by[k];
		float pull = pull_by[k];
		if (pull <= 0.0) {
			continue;
		}
		float open = lean_open[b].x;
		vec3 to = lean_tail[b].xyz - lean_head[b].xyz;
		vec3 off = p - lean_head[b].xyz;
		float span_sq = max(dot(to, to), 1e-8);
		float t = dot(off, to) / span_sq;
		off -= to * clamp(t, 0.0, 1.0);
		float far = length(off);
		float edge = -0.25;
		if (lean_way[b].w != 0.0) {
			// Le tronc s'ouvre par le ventre et monte vers l'échine, où une bande de peau reste toujours.
			float angle = asin(clamp(off.y / max(far, 1e-4), -1.0, 1.0));
			edge = open > 0.0 ? (mix(-1.75, 1.05, open) - angle) * far - 0.06 * (1.0 - smoothstep(0.0, 0.12, open)) : edge;
			told += pull * vec4(lean_way[b].w > 0.0 ? 1.0 : 0.0, lean_way[b].w < 0.0 ? 1.0 : 0.0, lean_open[b].y + t * lean_open[b].z, angle);
			axis += pull * lean_way[b].xyz;
			size += pull * far;
		} else if (open > 0.0) {
			// Un membre s'ouvre par son milieu : la peau reste en manchons aux articulations.
			edge = (open * 0.60 - abs(t - 0.45)) * sqrt(span_sq);
		}
		sum += pull * edge;
		all += pull;
	}
	float on_trunk = told.x + told.y;
	told.zw /= max(on_trunk, 1e-4);
	size /= max(on_trunk, 1e-4);
	return min(sum / max(all, 1e-4), (skyward + 0.30) * 0.30);
}

// La déchirure de ce bord : de grands pans, puis des lambeaux.
float open_rag(vec3 p) {
	return noise_d(p / 0.110 + 41.0).x * 0.075 + noise_d(p / 0.026 + 47.0).x * 0.022;
}

// De combien la peau descend en `p`. `dip` : la pente entre deux côtes, à ajouter à la normale.
float lean_sink(vec3 p, ivec4 held_by, vec4 pull_by, out vec3 dip) {
	float sink = 0.0;
	dip = vec3(0.0);
	for (int k = 0; k < 4; k++) {
		int b = held_by[k];
		float part = pull_by[k] * lean_head[b].w;
		if (part <= 0.0) {
			continue;
		}
		vec3 to = lean_tail[b].xyz - lean_head[b].xyz;
		vec3 off = p - lean_head[b].xyz;
		float span_sq = max(dot(to, to), 1e-8);
		float t = dot(off, to) / span_sq;
		off -= to * clamp(t, 0.0, 1.0);
		float far = length(off);
		float keep = lean_tail[b].w;
		float ribs = lean_way[b].w;
		if (ribs != 0.0) {
			// Le tronc : la cage tient le flanc, l'échine fait une crête, le creux est à côté d'elle ; le ventre s'effondre.
			float up = off.y / max(far, 1e-4);
			// La peau se pose sur les côtes, jamais dessous : leur place est celle de `bone_view.gd` (`RIB_ROOT`, `RIB_UNDER`).
			float along_rib = clamp((1.32 - asin(clamp(up, -1.0, 1.0))) / 2.22, 0.0, 1.0);
			keep = ribs > 0.0 ? min(mix(0.62, 0.84, sin(along_rib * 2.3562)) + 0.07, keep + 0.05) : keep;
			keep = mix(keep, 0.97, smoothstep(0.86, 0.99, up));
			float open = lean_open[b].x;
			// Ouvert, le ventre est vide dès le bout des côtes, même quand le reste du tronc est à peine entamé.
			float under = smoothstep(mix(0.72, 0.50, smoothstep(0.0, 0.3, open)), mix(0.95, 0.85, smoothstep(0.0, 0.3, open)), -up);
			keep = mix(keep, 0.60 - 0.18 * smoothstep(0.0, 0.3, open), under);
			part = mix(part, pull_by[k], under * smoothstep(0.0, 0.3, open));
			float wave = 6.2832 * t * ribs;
			float step_by = max(sqrt(span_sq) / ribs, 0.0);
			float cage = (1.0 - smoothstep(0.5, 0.8, abs(up))) * part * step_by * (1.0 - open);
			sink += cage * 0.07 * (0.5 + 0.5 * cos(wave));
			dip -= lean_way[b].xyz * (cage * 0.035 * sin(wave) * 6.2832 / max(step_by, 1e-4));
		} else {
			// Aux articulations il n'y a que l'os et la peau : elles ne fondent presque pas.
			keep = mix(keep, max(keep, 0.86 - 0.34 * lean_open[b].x), smoothstep(0.26, 0.46, abs(t - 0.5)));
		}
		sink += part * (1.0 - keep) * far;
	}
	return sink;
}

// Ce que la prise soulève en `p` ; `posed` : sa place posée, `n` sa normale ; `slope` : à retirer de la normale.
vec3 bite_pull(vec3 p, vec3 posed, vec3 n, out vec3 slope) {
	slope = vec3(0.0);
	vec3 off = p - tug_at.xyz;
	float share = tug_share(off);
	off -= tug_line * share;
	vec3 off_on = posed - tug_on - tug_line_on * share;
	float r_sq = tug_at.w * tug_at.w;
	float x = dot(off, off);
	if (x >= r_sq) {
		return vec3(0.0);
	}
	float k = 1.0 - x / r_sq;
	// Une tente : une pointe sous les dents, un large pied. Une cloche seule est une bosse que rien ne dit tirée.
	float k_sq = k * k;
	float k_six = k_sq * k_sq * k_sq;
	slope = off_on * (-2.0 / r_sq) * (0.56 * k + 8.64 * k_six * k_sq * k_sq * k) * dot(tug_by, n);
	slope *= min(1.0, 1.1 / max(length(slope), 1e-4)); // plus raide que la maille ne le montre, elle noircit
	// La peau vient vers la gueule de tous les côtés : les rayures se resserrent.
	float drawn = min(length(tug_by) * 2.2 / tug_at.w, 1.0);
	return tug_by * (0.28 * k_sq + 0.72 * k_six * k_six) - off_on * 0.30 * drawn * k_sq * k;
}

// Les plis que la traction fait autour de la gueule : hauteur en mètres. Un bruit lu dans la seule direction, et le long
// de la ligne pincée, est constant le long de chaque pli ; plus serré du côté où l'on tire, inégal partout.
float tug_folds(vec3 p) {
	vec3 off = p - tug_at.xyz;
	float share = tug_share(off);
	off -= tug_line * share;
	float far = length(off);
	if (far >= tug_at.w) {
		return 0.0;
	}
	vec3 dir = off / max(far, 1e-4);
	float most = tug_at.w / 2.2; // BELL de wounds.gd
	float toward = dot(dir, tug_rest) / max(length(tug_rest), 1e-4);
	vec3 q = dir * (2.3 + 1.3 * toward) + normalize(tug_line + vec3(1e-6)) * share * 1.5;
	float fold = noise_d(q + 11.0).x + 0.40 * noise_d(q * 2.4 + 29.0).x;
	float uneven = mix(0.25, 1.25, smoothstep(-0.20, 0.25, noise_d(q * 0.8 + 53.0).x));
	float band = smoothstep(0.15 * most, 0.75 * most, far) * (1.0 - smoothstep(0.8 * most, tug_at.w, far));
	return (fold - 0.5 * abs(fold)) * band * uneven * 0.36 * length(tug_by);
}

vec3 bite_posed(int i, vec3 v) {
	vec4 q = bite_turn[i];
	return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v);
}

// Le chemin inverse : de la pose au repos.
vec3 bite_rested(int i, vec3 v) {
	vec4 q = bite_turn[i];
	return v - 2.0 * cross(q.xyz, q.w * v - cross(q.xyz, v));
}

// De combien la peau saine tombe sous le plan de la bouchée, en `q` (en travers, vers l'avant de la gueule).
float bite_fall(int i, vec2 q) {
	return dot(bite_sag[i].xyz, vec3(q.x * q.x, q.y * q.y, q.x * q.y));
}

// La gueule et sa lanière, sans bruit. Rend la distance au bord, positive dedans ; `deep` : le creux en ce point ;
// `torn` : 0 dans l'empreinte, jusqu'à 1 au bout de la lanière.
float bite_shape(int i, vec2 q, out float deep, out float torn) {
	float w = bite_wide[i].x, l = bite_ahead[i].w, tear = bite_wide[i].z;
	int jaw_kind = int(bite_wide[i].w + 0.5);
	float u = clamp(q.y / l, -1.0, 1.0);
	float back = -l - q.y; // passé la commissure : la lanière
	torn = tear > 0.0 ? clamp(back / tear, 0.0, 1.0) : 0.0;
	// La lanière s'ajoute à l'empreinte, sans jamais en remonter le fond : le volume croît avec elle, par degrés.
	float pulled = clamp(tear / (0.5 * l), 0.0, 1.0);
	float half_w = w, fall = 1.0;
	float tip = l - q.y;
	if (jaw_kind == 0) { // croissant : arcade large et ronde, les bords s'écartent
		float t = (u + 1.0) * 0.5;
		half_w = w * sqrt(max(1.0 - pow(t, 2.4), 0.0));
	} else if (jaw_kind == 1) { // sillon : bords presque parallèles, bout court et droit
		half_w = w * (1.0 - 0.14 * (u + 1.0)) * sqrt(max(1.0 - pow(max(u, 0.0), 6.0), 0.0));
	} else if (jaw_kind == 2) { // coupe d'incisives : bout droit et net
		half_w = w * (1.0 - 0.06 * (u + 1.0));
		fall = 0.62; // elles pincent, elles ne creusent pas
	} else if (jaw_kind == 3) { // entaille de bec : triangle court, pointe profonde
		half_w = w * (1.0 - u) * 0.5;
		fall = 0.55 + 0.45 * smoothstep(-1.0, 0.5, u);
	} else { // trou : rond, sans dents
		half_w = w * sqrt(max(1.0 - (u > 0.0 || tear <= 0.0 ? u * u : 0.0), 0.0));
	}
	// La lanière s'effile et remonte : la chair cède de moins en moins profond.
	half_w *= mix(1.0, 0.42, torn * sqrt(torn)) * sqrt(max(1.0 - pow(torn, 7.0), 0.0));
	if (pulled < 1.0 && jaw_kind > 0 && jaw_kind < 4) {
		// Sans lanière, la chair a cédé d'elle-même derrière la gueule : un bout rond, jamais une coupe droite.
		float heel = clamp((-u - 0.25) / 0.75, 0.0, 1.0);
		half_w *= mix(sqrt(max(1.0 - heel * heel * heel, 0.0)), 1.0, pulled);
	}
	float side = half_w - abs(q.x);
	float rear = tear - back;
	if (jaw_kind == 0) {
		rear -= (1.0 - pulled) * 0.45 * l * max(1.0 - q.x * q.x / (w * w), 0.0); // le dos creusé du croissant
	}
	float edge = min(side, min(tip, rear));
	float flatten = bite_wide[i].y > 1.5 ? 0.42 : 0.55; // arrêté par l'os, le fond est plus plat
	float x = clamp(abs(q.x) / max(half_w, 1e-4), 0.0, 1.0);
	deep = bite_at[i].w * fall * pow(max(1.0 - x * x, 0.0), flatten);
	// Le plus profond est sous les dents, à l'avant ; de là, le fond remonte jusqu'au bout de la lanière.
	deep *= sqrt(clamp(tip / (0.38 * l), 0.0, 1.0));
	float floor_k = sqrt(clamp((l + q.y) / (0.75 * l), 0.0, 1.0));
	if (tear > 0.0) {
		float run = clamp((0.10 * l - q.y) / (1.10 * l + tear), 0.0, 1.0);
		floor_k = max(floor_k, mix(1.0, 0.10, pow(run, 0.80)) * sqrt(clamp(rear / (0.15 * tear), 0.0, 1.0)));
	}
	deep *= floor_k;
	return edge;
}

// La place de `p` par rapport à la plaie, en mètres : positive dedans, négative dehors. `gone` : la matière partie
// au-dessus de ce point de la peau ; `flat_q` : sa place à plat ; `torn` : voir `bite_shape`. `n` : la normale de la
// peau saine, corps posé. Une peau qui regarde ailleurs que la bouchée, passé l'échine, n'y prend pas part.
// Les creux voisins n'en font qu'un : le bord est celui de leur réunion adoucie, le fond est le plus profond d'entre eux.
// `which` : celui dont le fond affleure ici, ou le plus proche ; `bed` : la même distance au bord, pour la réunion des
// seuls creux arrivés à l'os. Négative, il reste de la viande.
float bite_edge(vec3 p, vec3 n, out int which, out float gone, out vec2 flat_q, out float torn, out float bed) {
	float best = -1.0; // le bord de la réunion
	float alone = -1.0; // le meilleur bord d'un creux seul
	bed = -1.0;
	which = -1;
	gone = 0.0;
	flat_q = vec2(0.0);
	torn = 0.0;
	if (bite_count == 0 || distance(p, bite_hull.xyz) > bite_hull.w) {
		return best;
	}
	for (int i = 0; i < bite_count; i++) {
		if (bite_at[i].w <= 0.0) {
			continue; // une marque de dents n'ouvre rien : voir `bite_marks`
		}
		float l = bite_ahead[i].w, w = bite_wide[i].x, tear = bite_wide[i].z;
		vec3 away = bite_out[i].xyz, ahead = bite_ahead[i].xyz;
		vec3 off = p - bite_at[i].xyz;
		// La boule de l'empreinte et de sa lanière.
		vec3 mid_off = off + ahead * tear * 0.5;
		float ball = l + tear * 0.5 + w * 1.6 + bite_stain * 2.2;
		if (dot(mid_off, mid_off) > ball * ball) {
			continue;
		}
		vec2 q = vec2(dot(off, cross(away, ahead)), dot(off, ahead));
		float least = min(l, w);
		// L'écart à la peau de la bouchée : une autre partie du corps, l'autre cuisse, l'autre face d'une patte.
		float rise = dot(off, away) + bite_fall(i, q);
		// Loin sur la lanière, le galbe réel s'écarte de la courbe : on le suit d'autant plus large.
		float slack = least * 0.35 + 0.30 * max(-l - q.y, 0.0);
		if (rise > least * 0.6 + 0.02 + slack) {
			continue;
		}
		float face = dot(bite_posed(i, away), n);
		if (face < -0.45) {
			continue;
		}
		float seed = bite_out[i].w;
		vec4 broad = noise_d(p / (least * 1.30) + seed);
		vec4 mid = noise_d(p / (least * 0.42) + seed * 1.7);
		float back_off = noise_d(p / (least * 0.75) + seed * 0.9 + 23.0).x;
		// La lanière ne file pas droit.
		q.x += broad.z * least * 0.10 * smoothstep(0.0, 1.5 * l, -l - q.y);
		float deep, far;
		float edge = bite_shape(i, q, deep, far);
		// Ni plus étroit ni plus creux en moyenne : par pans, la paroi s'évase ou tombe droit. Régulière, elle fait une
		// coquille de noix.
		deep *= 1.0 + clamp(broad.y * 0.9, -0.62, 0.62) * (1.0 - smoothstep(0.05, 0.60, edge / least));
		// Le bord : de longs pans nets, et par places de grandes échancrures. Ce que la maille peut suivre, rien de plus : un
		// sommet sur deux pris dans un lambeau plisse la paroi en rideau. Franges et langues sont au pixel (`bite_fringe`).
		float tatter = mix(0.35, 1.0, smoothstep(-0.06, 0.18, broad.x));
		// À la prise, les dents tranchent : la forme de la bouche y reste nette. Elle se déchire en filant derrière.
		float loose = mix(0.25, 1.0, smoothstep(0.3 * l, -0.9 * l, q.y));
		// Le bout de la lanière cède en lambeaux.
		loose += 1.1 * smoothstep(0.55, 0.95, far);
		// Loin du bord, rien : ni îlot de chair sur la peau, ni îlot de peau dans la plaie.
		float close_to = 1.0 - smoothstep(0.08, 0.28, abs(edge) / least);
		// Un bec tranche net.
		float kind = bite_wide[i].w;
		loose *= close_to * (kind > 2.5 && kind < 3.5 ? 0.35 : kind > 1.5 && kind < 2.5 ? 1.5 : 1.0);
		float ragged = (0.18 * broad.w + 0.36 * mid.x * tatter) * loose;
		// Au bout, la déchirure ne dépend que de la place en travers : des langues. Un bruit libre y détache des îlots et y
		// perce des trous.
		float tongue = noise_d(vec3(q.x / (least * 0.34), q.y / (least * 4.0), seed)).x + 0.2 * noise_d(vec3(q.x / (least * 0.12), q.y / (least * 2.0), seed + 5.0)).x;
		ragged = mix(ragged, 0.45 * tongue * min(loose, 1.6), smoothstep(0.30, 0.55, far));
		edge += least * (ragged > 0.0 ? ragged * 0.90 : ragged);
		// Les dents, le long de l'arcade : rondes et écartées, serrées et droites pour des incisives, aucune pour un trou.
		float walk = kind < 0.5 ? atan(q.x / w, max(q.y / l + 1.0, 0.0) * 0.5) * 5.5 : q.x / w * (kind < 1.5 ? 4.0 : 9.4);
		// Par places et de pas inégal : d'un bout à l'autre, elles font des ciseaux à cranter.
		float teeth = kind > 2.5 ? 0.0 : abs(cos(walk + broad.y * 1.6)) - 0.6;
		edge += least * 0.045 * teeth * close_to * smoothstep(-0.2, 0.4, q.y / l) * smoothstep(-0.10, 0.25, mid.x);
		// La peau tranchée se retire : elle découvre un liseré de chair, large ici, presque nul là.
		float bared = clamp(least * (0.17 + 0.34 * back_off), 0.0015, 0.022) * (kind > 2.5 && kind < 3.5 ? 0.5 : 1.0);
		edge += bared;
		// Là, et où la déchirure dépasse la gueule, la peau seule est partie. Le fond ne se bosselle que loin de la paroi.
		deep = max(deep * (0.95 + 0.30 * mid.x * smoothstep(0.15, 0.60, edge / least)), 0.0) + 0.0035 * smoothstep(0.0, 0.004, edge);
		float cut = deep + min(rise + slack, 0.0) * 0.6;
		// Près de l'échine ou du ventre, la chair est mince sous la gueule : le fond ne ressort jamais de l'autre côté.
		cut = min(cut, 0.95 * bite_sag[i].w * face);
		// Mince, le liseré reste large : quatre fois son creux.
		edge = min(min(edge, cut > 0.0 ? cut * 4.0 : cut), least * 1.1 * (face - 0.08));
		// Loin dehors, l'éloignement d'un fuseau : celui de la bouche saute au bout de la lanière, et la souillure du poil
		// y ferait un carré.
		if (edge < 0.0) {
			float spine_y = clamp(q.y, -l - tear + w * 0.4, max(l - w, -l));
			float taper = w * mix(1.0, 0.45, clamp((-l - q.y) / max(tear, 0.001), 0.0, 1.0));
			float round_off = min(taper - distance(q, vec2(0.0, spine_y)), -0.0005);
			edge = mix(edge, round_off, smoothstep(0.0, least * 0.12, -edge));
			// Ni l'autre patte, ni l'autre flanc : la souillure s'éteint loin sous la peau de la bouchée, ou au-dessus.
			edge -= 2.0 * max(-rise - 0.7 * bite_sag[i].w, 0.0) + max(rise - least * 0.2, 0.0);
			// Passé l'échine, elle s'éteint avant que la bouchée ne compte plus.
			edge -= bite_stain * 2.2 * (1.0 - smoothstep(-0.45, -0.15, face));
		}
		// Ouvert, le plus profond l'emporte ; dehors, le plus proche.
		float own = edge > 0.0 ? max(cut, 0.0) : 0.0;
		if (which < 0 || (own > 0.0 ? own > gone : gone <= 0.0 && edge > alone)) {
			which = i;
			gone = own;
			flat_q = q;
			torn = far;
		}
		alone = max(alone, edge);
		// Deux plaies que sépare moins d'une demi-gueule se rejoignent : il n'y reste pas d'îlot de peau.
		float blend = least * 1.1;
		float close_by = max(blend - abs(best - edge), 0.0) / blend;
		best = max(best, edge) + close_by * close_by * blend * 0.25;
		if (bite_wide[i].y > 1.5) {
			float core = edge - bared; // sous le liseré, il reste de la viande
			close_by = max(blend - abs(bed - core), 0.0) / blend;
			bed = max(bed, core) + close_by * close_by * blend * 0.25;
		}
	}
	// La crête entre deux creux s'abat : ce que la réunion a gagné sur chacun.
	if (which >= 0 && best > 0.0) {
		gone = max(gone, 0.0035 * smoothstep(0.0, 0.004, best)) + min((best - alone) * 0.8, 0.35 * bite_at[which].w);
	}
#ifdef BITE_DOWN
	// Le duvet n'a pas de racine au ras de la plaie : le poil collé, peint sur la peau, s'y lit.
	best += clamp(bite_stain * 0.20, 0.002, 0.014) * clamp(0.7 + 1.8 * noise_d(p / 0.016 + 37.0).x, 0.1, 1.5);
#endif
	return best;
}

// Le bord tel qu'on le voit : celui de `bite_edge`, effrangé plus fin que la maille. Trois tailles sans rapport simple, par
// pans, puis des langues de peau, longues ou courtes, effilées. `hung` : ce point est sous une langue, rabattue sur la chair.
// `px` : mètres par pixel ; ce qui passe dessous s'éteint.
float bite_fringe(vec3 p, int i, vec2 q, float edge, float px, out bool hung) {
	hung = false;
	float least = min(bite_ahead[i].w, bite_wide[i].x);
	float off_by = abs(edge) / least;
	if (off_by > 0.60) {
		return edge;
	}
	float seed = bite_out[i].w;
	float kind = bite_wide[i].w;
	float wild = smoothstep(-0.02, 0.30, noise_d(p / (least * 0.90) + seed + 19.0).x);
	wild *= kind > 2.5 && kind < 3.5 ? 0.35 : 1.0; // un bec tranche net
	float wave = noise_d(p / (least * 0.23) + seed * 3.1).x * (1.0 - smoothstep(0.3, 0.9, px / (least * 0.23)));
	float fray = noise_d(p / (least * 0.085) + seed * 2.3).x * (1.0 - smoothstep(0.3, 0.9, px / (least * 0.085)));
	float nick = noise_d(p / 0.0021 + 15.0).x * (1.0 - smoothstep(0.3, 0.9, px / 0.0021));
	// Calme presque partout, déchiré par places : partout la même frange, le bord fronce comme une pâte.
	edge += least * (0.12 * wave * mix(0.12, 1.2, wild) + 0.040 * fray * mix(0.15, 1.3, wild)) * (1.0 - smoothstep(0.15, 0.45, off_by));
	edge += 0.0008 * nick * mix(0.4, 1.0, wild) * (1.0 - smoothstep(0.02, 0.10, off_by));
	// Une langue suit la ligne où un bruit s'annule : elle part du bord, et s'effile en entrant dans la plaie.
	float vein = abs(noise_d(p / (least * 0.62) + seed * 1.3 + 7.0).x);
	float twig = abs(noise_d(p / (least * 0.27) + seed * 1.9 + 71.0).x);
	vec4 pick = noise_d(p / (least * 0.85) + seed * 0.7 + 37.0);
	float tongue = 0.44 * max(1.0 - vein * 7.0, 0.0) * smoothstep(0.02, 0.24, pick.x);
	tongue = max(tongue, 0.17 * max(1.0 - twig * 4.5, 0.0) * smoothstep(-0.10, 0.20, 0.25 * pick.y - 0.5 * pick.x));
	tongue *= least * mix(0.45, 1.0, wild) * (1.0 - smoothstep(0.24, 0.50, off_by));
	hung = edge > 0.0 && edge < tongue;
	return edge - tongue;
}

// La longueur, en mètres, qu'un creux découvre de la côte de rang `at_u` : la même pour tous ses pixels, si bien qu'une côte
// se montre entière ou pas du tout.
float bite_rib_run(int i, float at_u) {
	vec3 away = bite_out[i].xyz, ahead = bite_ahead[i].xyz, along = bite_rib[i].xyz;
	vec3 upward = cross(away, along);
	upward *= upward.y < 0.0 ? -1.0 : 1.0;
	float gap = (max(bite_ahead[i].w, bite_wide[i].x) + bite_wide[i].z) / 6.0;
	float found = 0.0;
	for (int k = -6; k <= 6; k++) {
		float high = float(k) * gap;
		if (high < bite_rib_at[i].z || high > bite_rib_at[i].w) {
			continue;
		}
		vec3 spot = along * (at_u - bite_rib_at[i].x + RIB_SLANT * high) + upward * high;
		float deep, torn;
		bite_shape(i, vec2(dot(spot, cross(away, ahead)), dot(spot, ahead)), deep, torn);
		found += gap * smoothstep(0.85, 1.15, deep / max(bite_rib_at[i].y, 1e-4));
	}
	return found;
}

// La normale de la paroi, au repos : elle regarde le milieu de la plaie et le dehors.
vec3 bite_wall(int i, vec2 q) {
	float deep, torn;
	const float STEP = 0.006;
	float here = bite_shape(i, q, deep, torn);
	vec2 rise = vec2(bite_shape(i, q + vec2(STEP, 0.0), deep, torn), bite_shape(i, q + vec2(0.0, STEP), deep, torn)) - here;
	rise /= max(length(rise), 1e-5);
	vec3 away = bite_out[i].xyz, ahead = bite_ahead[i].xyz;
	return normalize(away * 0.80 + cross(away, ahead) * rise.x + ahead * rise.y);
}

// Le chemin à plat jusqu'au bord, pour un sommet tout proche de lui.
vec3 bite_slide(int i, vec2 q, float edge) {
	float deep, torn;
	const float STEP = 0.004;
	float here = bite_shape(i, q, deep, torn);
	vec2 rise = vec2(bite_shape(i, q + vec2(STEP, 0.0), deep, torn), bite_shape(i, q + vec2(0.0, STEP), deep, torn)) - here;
	float steep = length(rise) / STEP;
	if (steep < 0.2) {
		return vec3(1.0);
	}
	// Au bout d'une gueule, la largeur tombe à pic : sans borne, un sommet en pleine plaie s'y croirait au bord et ne
	// descendrait pas.
	rise = -rise / (length(rise) * min(steep, 1.5)) * edge;
	// Il suit le galbe : à plat, il sortirait du corps dès que la peau tourne.
	float drop = bite_fall(i, q + rise) - bite_fall(i, q);
	return cross(bite_out[i].xyz, bite_ahead[i].xyz) * rise.x + bite_ahead[i].xyz * rise.y - bite_out[i].xyz * drop;
}

// La normale du fond, au repos. Creusée pour l'œil : sur un flanc rond, trois centimètres de creux sous une large gueule
// laissent un fond bombé, qui se lit comme une tranche posée sur la peau.
vec3 bite_floor(int i, vec2 q) {
	float left, right, rear, front, torn;
	// Lue de loin en loin : là où la lanière prend le relais de l'empreinte, le fond casse, et la pente lue de près y
	// dessinait une bande sombre à bords droits.
	float apart = clamp(min(bite_ahead[i].w, bite_wide[i].x) * 0.22, 0.002, 0.020);
	vec2 dx = vec2(apart, 0.0), dy = vec2(0.0, apart);
	bite_shape(i, q - dx, left, torn);
	bite_shape(i, q + dx, right, torn);
	bite_shape(i, q - dy, rear, torn);
	bite_shape(i, q + dy, front, torn);
	const float ROUND = 0.35;
	const float DISH = 1.6;
	vec2 lean = vec2(right - left, front - rear) * DISH;
	lean += vec2(bite_fall(i, q + dx) - bite_fall(i, q - dx), bite_fall(i, q + dy) - bite_fall(i, q - dy)) * ROUND;
	lean = clamp(lean / (2.0 * apart), vec2(-2.5), vec2(2.5));
	vec3 away = bite_out[i].xyz, ahead = bite_ahead[i].xyz;
	return normalize(away + cross(away, ahead) * lean.x + ahead * lean.y);
}

// Le poil le long des dents d'une prise qui n'a rien ouvert : mouillé, collé, à peine sali. 0 à 1.
float bite_pressed(vec3 p) {
	float found = 0.0;
	if (bite_count == 0 || distance(p, bite_hull.xyz) > bite_hull.w) {
		return found;
	}
	for (int i = 0; i < bite_count; i++) {
		float l = bite_ahead[i].w, w = bite_wide[i].x;
		vec3 away = bite_out[i].xyz, ahead = bite_ahead[i].xyz;
		vec3 off = p - bite_at[i].xyz;
		float ball = (l + w) * 1.2;
		if (bite_at[i].w > 0.0 || dot(off, off) > ball * ball) {
			continue;
		}
		vec2 q = vec2(dot(off, cross(away, ahead)), dot(off, ahead));
		if (abs(dot(off, away) + bite_fall(i, q)) > min(l, w) * 0.6 + 0.02) {
			continue;
		}
		float deep, far;
		float edge = bite_shape(i, q, deep, far);
		float band = 1.0 - smoothstep(0.06, 0.26, abs(edge / min(l, w) - 0.10));
		found = max(found, band * smoothstep(-0.7 * l, 0.1 * l, q.y));
	}
	return found;
}

// Les marques de dents (creux nul) : deux rangées de points le long de l'arcade, et la peau froissée entre elles.
// `x` : le trou d'une dent, `y` : la peau meurtrie ; de 0 à 1. Au pixel seulement.
vec2 bite_marks(vec3 p) {
	vec2 found = vec2(0.0);
	if (bite_count == 0 || distance(p, bite_hull.xyz) > bite_hull.w) {
		return found;
	}
	for (int i = 0; i < bite_count; i++) {
		float l = bite_ahead[i].w, w = bite_wide[i].x;
		vec3 away = bite_out[i].xyz, ahead = bite_ahead[i].xyz;
		vec3 off = p - bite_at[i].xyz;
		float ball = (l + w) * 1.2;
		if (bite_at[i].w > 0.0 || dot(off, off) > ball * ball) {
			continue;
		}
		vec2 q = vec2(dot(off, cross(away, ahead)), dot(off, ahead));
		if (abs(dot(off, away) + bite_fall(i, q)) > min(l, w) * 0.6 + 0.02) {
			continue;
		}
		float deep, far;
		float edge = bite_shape(i, q, deep, far);
		// Une dent tous les quarts de la demi-largeur ; un bec n'en a pas, il pince.
		float gap = w * 0.27;
		float size = clamp(w * 0.070, 0.0014, 0.0065);
		// Le long de l'arcade, vu du fond de la gueule : compté en travers ou en long, les trous d'un côté font un trait.
		float span_by = (2.7 * l + 2.0 * w) / 1.74;
		float walk = atan(q.x / w, max(q.y / l + 1.2, 0.05)) * span_by / gap;
		float each = hash3(ivec3(int(floor(walk)), i, int(bite_out[i].w * 7.0))).x;
		vec2 tooth = vec2((fract(walk) - 0.5) * gap, edge - size * (2.0 + 2.5 * each));
		tooth.y *= 0.6;
		float hole = (1.0 - smoothstep(size * 0.55, size * 1.1, length(tooth))) * step(0.12, each) * step(-0.35 * l, q.y);
		float bruise = smoothstep(-size * 3.0, size * 2.0, edge) * (0.55 + 0.9 * noise_d(p / (size * 6.0) + 13.0).x);
		found = max(found, vec2(hole, clamp(bruise, 0.0, 1.0)));
	}
	return found;
}

// Le poil autour de la plaie. `x` : trempé, collé contre elle ; `y` : souillé, plus loin ; de 0 à 1. `wick` : le tirage de
// la mèche, autour de 0, qui avance ou recule le bord de l'un et de l'autre. Jamais au-delà de 2,2 fois `bite_stain`.
vec2 bite_soak(vec3 p, vec3 n, int which, float edge, float wick) {
	if (which < 0) {
		return vec2(0.0);
	}
	// Plus loin vers le sol : sous la plaie, et là où la peau regarde en bas.
	float low = -bite_posed(which, p - bite_at[which].xyz).y;
	float under_it = clamp(0.5 * smoothstep(-0.3, 0.5, -n.y) + 0.8 * smoothstep(0.0, bite_stain * 1.3, low), 0.0, 1.0);
	float soak_w = clamp(bite_stain * 0.36, 0.006, 0.045) * mix(0.85, 1.35, under_it);
	float stain_w = bite_stain * mix(0.8, 1.5, under_it);
	float broad = noise_d(p / (soak_w * 1.4) + 17.0).x;
	float wet = smoothstep(-1.45, -0.35, edge / soak_w + broad * 0.6 + wick * 0.8);
	// La mèche en change la portée, sans la pousser hors de la boule : elle finit en fondu.
	float reach_by = clamp(1.0 - 0.9 * noise_d(p / (stain_w * 0.9) + 29.0).x - 0.4 * broad - 0.5 * wick, 0.68, 2.2);
	float stain = smoothstep(-1.0, -0.10, edge * reach_by / max(stain_w, 0.001));
	// La mèche la module, sans la trancher : des écailles brunes à bord net font un camouflage.
	stain *= clamp(0.72 + 0.9 * wick, 0.20, 1.25);
	return vec2(wet, clamp(stain, 0.0, 1.0));
}
