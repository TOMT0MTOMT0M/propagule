# 0007 — Herbe du monde ouvert : touffes triées puis cuites par calcul, dessin ordinaire

**Statut :** proposé (26/12/2026). Devient accepté si le lot 0 passe (voir « Révision »). Aucun invariant de `CLAUDE.md` n'est touché. Rien n'a été lancé pour cet ADR.

**[M]** mesuré, **[C]** calculé, **[S]** supposé, **[E]** lu dans Godot `4.8-stable`.

## Contexte

- Toundra, « élevé », 1080p : 34,3 ms de carte, dont **13,9 pour l'herbe**, autant à 50 % qu'à 100 % d'échelle : le prix est aux sommets [M].
- Triangles d'herbe envoyés à la vue : 5,41 M (toundra), 5,45 (prairie), 5,48 (forêt), plus 1,59 à l'ombre ; `vertex()` en efface 78, 46 et 81 % [M]. Deux causes : hors de l'anneau de la famille (36 % partout), au-delà de la couverture (42, 10 et 45 %) [C sur M].
- Chaque sommet relit 22 cartes et 12 bruits qui ne dépendent que de sa touffe, deux fois en passe de mouvement, une fois en prépasse.
- **Envoyer ou calculer ?** Sur la rive, un brin écrasé d'entrée laissait environ 3,6 ms pour 7,4 M de triangles, soit 0,5 ms par million [C, deux passages différents]. À ce prix, la toundra paierait 3,5 ms d'envoi, moins de 1 de pixels, et **9 à 10 ms de calcul au sommet** [S]. Le lot 0 le vérifie.

- **Mesuré depuis (26/12, `dir-technique`, toundra, herbe allégée `394539c`, un passage par variante) [M]** : 32,1 ms par image, dont 10,9 pour la passe de mouvement ; sommets écrasés d'entrée 2,1, écrasés après tout le calcul 10,0. Le calcul au sommet coûte donc **7,2 ms**, l'envoi des sommets peu, les triangles et les pixels presque rien. C'est le plus que le tri et la cuisson puissent rendre, avant leur propre coût. Relevés : [mesures.md](../optimisation/mesures.md).

## Options

| Option | Verdict |
|---|---|
| **A. Calcul sur la carte, résultat dans une texture, dessin ordinaire** | **Retenue** |
| B. Calcul, tampon de MultiMesh écrit sur place, commande indirecte (le plan) | Écartée. Un tampon et une commande par nœud, sans partage : près de 5 000 nœuds, 64 octets par touffe, 80 Mo et plus. Le compteur du moteur ignore l'indirect et `visible_instance_count` réécrit la commande [E]. Aucun exemple d'herbe trouvé en ligne. Seul avantage sur A : le compte n'est pas relu |
| C. Processeur, en Rust, tampon envoyé (comme le tri de la rive) | Écartée. Troisième copie des formules après le shader et `soil.gd` ; les cartes de sol naissent sur la carte graphique et vivent en GDScript ; ne retire aucune lecture du sommet. **Reste le repli** : le tri seul y est faisable |
| D. Cuisson par un rendu dans une texture (SubViewport) | Écartée pour le jeu : sortie en demi-flottants [S], donc 0,5 m de pas à 1 000 m d'altitude, plusieurs rendus par cuisson, pas de tri. **Gardée comme témoin** : elle fait tourner le vrai `vertex()` |
| E. Texture cuite sans tri | Pas une option à part : c'est l'étape 3 d'A |
| F. Listes par couverture la plus haute du quart de tuile | Écartée. Il faut ce maximum, donc un calcul ou un double du bruit ; dans un quart de 8 ou 16 m, une plaque drue suffit à tout renvoyer. Au mieux 0,6 M sur 2,3 [S] |
| G. Listes par portée (préfixe sur `rnd.y`) | **Retenue en premier** : sans calcul graphique ni risque d'image |

Code à emprunter : aucun. GodotGrass (annexe du master prompt) reste une référence technique ; il ne trie pas par calcul.

## Décision

**Trois étapes, chacune utile seule.**

1. **Anneau.** Les listes partagées existent en huit classes de `rnd.y` ; `_trim` donne à chaque quart la plus petite qui suffit au bord extérieur. Le shader garde son test.
2. **Tri.** Un programme de calcul dresse, par quart de tuile, la liste des touffes qui peuvent pousser. Le shader garde son test final et toutes ses formules : **même image par construction, tant que la liste est un majorant**.
3. **Valeurs.** Le même programme écrit ce que `vertex()` relit. À faire si la mesure d'après l'étape 2 le demande ; la prairie, surtout, devrait en avoir besoin.

### Le mécanisme

- **Un seul texte.** Tout ce qui ne dépend que de la touffe devient une fonction d'`open_grass.gdshaderinc`, appelée par `vertex()` et extraite pour le noyau de calcul par `open_shader.gd`, comme `soil_proof.gd` le fait déjà. L'extraction refuse un texte qui contient `TIME`, `wx_`, `focus` ou `open_eye`.
- **Appareil principal**, par `call_on_render_thread`, comme `trail.gd` et `traces.gd` : la cuisson précède le dessin **dans la même image**. Résultat dans une `Texture2DRD`.
- **Places fixes.** Une case d'atlas par quart de tuile, retrouvée par la place du nœud modulo la grille. Pas d'`instance uniform` : chaque instance en réserve 16 entrées, sur 65 536 par défaut, soit 4 096 nœuds au plus [E].
- **Données de base** (place, rotation, taille, tirages, rangs de densité) dans une petite texture par famille.
- **Échelle de MultiMesh partagés**, à transformation neutre, de 16 en 16 touffes. Le brin lit son numéro de touffe par `INSTANCE_ID`. Changer le nombre dessiné, c'est donner au nœud un autre barreau. Aucun tampon par tuile.
- **Le compte** revient par `buffer_get_data_async`, quelques octets par quart, deux images plus tard environ. D'ici là, le barreau plein : les cases vides sont marquées et écrasées. Trop de sommets pendant deux images, jamais un trou.
- **Formats** : `R32F`, `RGBA32F`, `RGBA16F`, admis par `Texture2DRD` ; `R32_UINT` ne l'est pas [E].

### Synchronisation

| Cas | Règle |
|---|---|
| Tuile neuve | posée et cuite dans la même image ; la file `_queue` de T3 rythme les nœuds, pas le calcul |
| Recentrage | rien à recuire ; seul le décalage des cases change, dans `_on_moved` |
| Sol fin en retard | recuire les quarts d'un morceau quand **la table donnée au shader** (`open_fine_at`) change, pas sur `laid`, émis une image plus tôt |
| Arbres en retard | recuire les quarts touchés quand un carré change dans `open_shade._held` |
| Ceinture de 66 à 86 m | étape 2 : majorant pris sur tout le poids possible (0 à 1), la liste ne dépend plus de l'œil. Étape 3 : recuire ces quarts tous les 25 cm de marche, là où le pays est boisé |
| Pieds d'arbres au-delà de 96 m | la carte s'y répète et montre d'autres troncs. Étape 2 : le majorant les ignore. Étape 3 : ne plus les lire au-delà de 86 m ; **petit écart d'image voulu**, dans un commit à part |
| Qualité, taille du joueur | atlas refait et tout recuit dans l'image du changement : environ 1 ms de carte [S] |
| Neige, givre, vent, traces, flaques | restent au sommet. **Rien de ce qui lit `wx_*` n'est cuit** |
| Eau | un niveau fixe entre dans la fonction de la touffe ; un niveau qui bouge reste au sommet, et la liste prend le majorant sur sa plage |

## Gains attendus

Triangles envoyés à la vue, en millions [C sur les comptes] ; temps de carte de l'herbe, en ms, avec le modèle du contexte [S, à 30 % près au mieux].

| | Aujourd'hui | 1. Anneau | 2. Tri | 3. Valeurs |
|---|---|---|---|---|
| Toundra | 5,41 ; 13,9 ms [M] | 4,3 ; 11 | 1,5 ; 5 | 1,5 ; 2 à 3 |
| Prairie | 5,45 ; 15 | 4,3 ; 12 à 13 | 3,7 ; 11 | 3,7 ; 4 |
| Forêt | 5,48 ; 14 | 4,3 ; 11 | 1,3 ; 4 | 1,3 ; 2 |

L'étape 1 et la moitié `lean` de `1-lectures.patch` récupèrent en partie la même chose : leurs gains ne s'additionnent pas.

**Mémoire vidéo** [C] : 2,3 M de cases au corps de référence, « élevé ». Tri : 9 Mo, plus 5 pour les barreaux. Valeurs, 24 octets par touffe : environ 55 Mo. Plus gros corps : 12 et 75 Mo ; en « ultra », 22 et 135 Mo.

## Conséquences

- `open_cover.gd` pose des nœuds et ne choisit plus de liste par rang. Il garde `_span`, `_beyond`, la file et la boîte.
- Le rang de couverture choisi par tuile décide aussi de la densité (`picks`, `base` dans `cover.gd`) : le noyau doit le recevoir, sinon ce ne sont plus les mêmes touffes.
- La rive ne change pas : tout est sous `OPEN_WORLD`.
- La variante sans cuisson reste compilable : témoin des preuves, et repli si le noyau ne compile pas (erreur au journal).
- `open_tri_count.gd` doit lire l'atlas pour `--tufts` ; ses comptes de triangles restent justes, le dessin n'étant pas indirect.
- Un barreau changé fait passer le nœud pour déplacé pendant deux images : à étaler, jamais toute une famille à la fois.
- **Montée de version** : fonctions publiques seulement. À revérifier : `INSTANCE_ID`, `Texture2DRD`, l'ordre calcul puis dessin.

## Non vérifié

- Que le noyau et `vertex()` donnent les mêmes bruits. `soil_proof.gd` admet 1 % de points au-delà de 0,02, entre calcul et processeur ; entre calcul et sommet, rien n'a été comparé.
- Le partage entre envoi et calcul au sommet dans le monde ouvert.
- Le coût d'un changement de `node.multimesh` pour des centaines de nœuds, et de `buffer_get_data_async` en course.
- L'ordre des `_process` : le sol doit être suivi avant l'herbe. C'est le cas à la lecture (`open_world` est le parent), pas essayé.

## Révision

- **Lot 0 en échec** (plus de 0,1 % des touffes au sort différent, et `precise` n'y change rien) : tri seul, en Rust, avec marge (option C).
- Sommet écrasé d'entrée qui coûte encore plus de 8 ms en toundra : l'étape 3 ne rapporte presque rien, ne pas la faire.
- Une image longue de plus en course à cause des barreaux ou de la relecture, après cinq essais : commande indirecte (option B).
- Godot qui permet à plusieurs MultiMesh de partager un tampon, ou de dessiner depuis une adresse de tampon.
- Mémoire vidéo : si l'étape 3 dépasse 100 Mo dans un réglage, n'allouer que les cases du disque visible.
