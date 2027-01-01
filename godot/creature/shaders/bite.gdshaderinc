// Les bouchées d'une carcasse entamée (spec 054), communes à la peau et au duvet. N'existe que sous `SKIN_BITTEN` :
// la peau d'une bête vivante n'en lit pas une ligne. Tout est au repos, en mètres de créature, sauf `bite_turn`.
// Une bouchée enlève la matière au-dessus d'un bol : un sommet descend au fond du bol, jamais plus bas que lui.
// La même fonction sert au sommet et au pixel : le bord peint suit le bruit, quelle que soit la finesse du maillage.

const int BITES = 24;

uniform int bite_count = 0;
uniform vec4 bite_hull = vec4(0.0); // boule qui tient toutes les bouchées et leur auréole : au-delà, rien à lire
uniform vec4 bite_at[24]; // centre sur la peau, creux
uniform vec4 bite_out[24]; // vers le dehors, tirage du bord
uniform vec4 bite_ahead[24]; // où pointe la gueule, à plat sur la peau ; demi-longueur
uniform vec4 bite_wide[24]; // demi-largeur, couche atteinte
uniform vec4 bite_turn[24]; // quaternion, du repos à la pose

vec3 bite_posed(int i, vec3 v) {
	vec4 q = bite_turn[i];
	return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v);
}

// La place de `p` par rapport à la plaie, en mètres : positive dedans, négative dehors. `gone` : la matière partie
// au-dessus de ce point de la peau ; `lean` : la pente du bol, dans le plan de la peau.
float bite_edge(vec3 p, out int which, out float gone, out vec3 lean) {
	float best = -1.0;
	which = -1;
	gone = 0.0;
	lean = vec3(0.0);
	if (bite_count == 0 || distance(p, bite_hull.xyz) > bite_hull.w) {
		return best;
	}
	for (int i = 0; i < bite_count; i++) {
		vec3 off = p - bite_at[i].xyz;
		float half_long = bite_ahead[i].w, half_wide = bite_wide[i].x;
		float most = max(half_long, half_wide), least = min(half_long, half_wide);
		if (dot(off, off) > most * most * 3.2) {
			continue;
		}
		vec3 away = bite_out[i].xyz, ahead = bite_ahead[i].xyz, across = cross(away, ahead);
		float high = dot(off, away);
		// Une autre partie du corps, au-dessus de la bouchée au repos : l'autre cuisse, le coude.
		if (high > least * 0.6) {
			continue;
		}
		float seed = bite_out[i].w;
		vec4 broad = noise_d(p / (most * 0.60) + seed);
		vec4 mid = noise_d(p / (most * 0.21) + seed * 1.7);
		float fine = noise_d(p / (most * 0.07) + seed * 2.3).x;
		// Le bord : trois tailles de déchirure.
		float torn = max(1.0 + 0.34 * broad.x + 0.20 * mid.x + 0.09 * fine, 0.5);
		vec2 flat_at = vec2(dot(off, across) / half_wide, dot(off, ahead) / half_long);
		float q = length(flat_at) / torn;
		float arc = sqrt(max(1.0 - q * q, 0.0));
		float deep = bite_at[i].w * (0.94 + 0.22 * mid.x);
		float cut = high + deep * arc;
		float edge = min(least * (1.0 - q), cut);
		if (edge > best) {
			best = edge;
			which = i;
			gone = cut;
			lean = deep / max(arc, 0.3) / (torn * torn)
					* (across * flat_at.x / half_wide + ahead * flat_at.y / half_long);
		}
	}
	return best;
}

// Le poil mouillé et sombre autour de la plaie, de 0 à 1.
float bite_halo(vec3 p, int which, float edge) {
	if (which < 0) {
		return 0.0;
	}
	float least = min(bite_ahead[which].w, bite_wide[which].x);
	float ragged = noise_d(p / (least * 0.28) + 17.0).x + 0.5 * noise_d(p / (least * 0.10) + 5.0).x;
	return smoothstep(-least * 0.42, -least * 0.03, edge + ragged * least * 0.28);
}
