# 0007 — Herbe du monde ouvert : touffes triées puis cuites par calcul, dessin ordinaire

**Statut :** proposé (26/12/2026), révisé le même jour après la mesure de la plaine. Le tri devient accepté quand la carte a confirmé le majorant (voir « Le majorant ») ; les valeurs cuites restent proposées jusqu'à la mesure du lot 4. Aucun invariant de `CLAUDE.md` n'est touché. L'architecte n'a rien lancé pour cet ADR.

**Correction de lieu (31/12/2026)** : le point `24,23784`, appelé « toundra » jusqu'ici, est de la prairie à hautes herbes ; il s'appelle désormais « plaine » (nom de `perf-open.sh` et `vue-monde.sh`), et les chiffres restent bons. La vraie toundra est à la naissance de la graine 1, `48408,27096` ; elle n'a pas encore été mesurée.

**[M]** mesuré, **[C]** calculé, **[S]** supposé, **[E]** lu dans Godot `4.8-stable`.

## Contexte

- Plaine, « élevé », 1080p : 34,3 ms de carte, dont **13,9 pour l'herbe**, autant à 50 % qu'à 100 % d'échelle : le prix est aux sommets [M].
- Triangles d'herbe envoyés à la vue : 5,41 M (plaine), 5,45 (prairie), 5,48 (forêt), plus 1,59 à l'ombre ; `vertex()` en efface 78, 46 et 81 % [M]. Deux causes : hors de l'anneau de la famille (36 % partout), au-delà de la couverture (42, 10 et 45 %) [C sur M].
- Chaque sommet relit 22 cartes et 12 bruits qui ne dépendent que de sa touffe, deux fois en passe de mouvement, une fois en prépasse.
- **Envoyer ou calculer ?** (26/12, `dir-technique`, plaine, herbe allégée `394539c`, un passage par variante) [M] : 32,1 ms par image, dont 10,9 pour la passe de mouvement ; sommets écrasés d'entrée 2,1, écrasés après tout le calcul 10,0. Le calcul au sommet coûte donc **7,2 ms**, l'envoi des sommets peu, les triangles et les pixels presque rien. C'est le plus que le tri et la cuisson puissent rendre, avant leur propre coût. Relevés : [mesures.md](../optimisation/mesures.md).

## Options

| Option | Verdict |
|---|---|
| **A. Calcul sur la carte, résultat dans une texture, dessin ordinaire** | **Retenue** |
| B. Calcul, tampon de MultiMesh écrit sur place, commande indirecte (le plan) | Écartée. Un tampon et une commande par nœud, sans partage : près de 5 000 nœuds, 64 octets par touffe, 80 Mo et plus. Le compteur du moteur ignore l'indirect et `visible_instance_count` réécrit la commande [E]. Aucun exemple d'herbe trouvé en ligne. Seul avantage sur A : le compte n'est pas relu |
| C. Processeur, en Rust, tampon envoyé (comme le tri de la rive) | Écartée. Troisième copie des formules après le shader et `soil.gd` ; les cartes de sol naissent sur la carte graphique et vivent en GDScript ; ne retire aucune lecture du sommet. **Reste le repli** : le tri seul y est faisable |
| D. Cuisson par un rendu dans une texture (SubViewport) | Écartée pour le jeu : sortie en demi-flottants [S], donc 0,5 m de pas à 1 000 m d'altitude, plusieurs rendus par cuisson, pas de tri. **Gardée comme témoin** : elle fait tourner le vrai `vertex()` |
| E. Texture cuite sans tri | Pas une option à part : c'est l'étape 3 d'A, et elle paierait encore l'envoi des touffes effacées |
| F. Listes par couverture la plus haute du quart de tuile | Écartée. Il faut ce maximum, donc un calcul ou un double du bruit ; dans un quart de 8 ou 16 m, une plaque drue suffit à tout renvoyer. Au mieux 0,6 M sur 2,3 [S] |
| G. Listes par portée (préfixe sur `rnd.y`) | Écrite, **mise en réserve**. Depuis `394539c`, une touffe hors de l'anneau ne lit plus aucune carte : il ne reste à gagner que son envoi, 0,8 ms au plus en passe de mouvement [C]. Le tri rend la même chose par ses comptes par portée |
| H. Hachage du bruit refait en entiers, le même partout au bit près | Pas maintenant. Il supprimerait toute instabilité, mais déplacerait une fois toutes les plaques du pré et du sol : une image changée, donc un accord du producteur et une paire à montrer |

Code à emprunter : aucun. GodotGrass (annexe du master prompt) reste une référence technique ; il ne trie pas par calcul.

## Décision

**Deux étapes : le tri d'abord, le sommet recalcule ; les valeurs ensuite, si la mesure le demande.** (L'étape 1, l'anneau, est en réserve : option G.)

2. **Tri.** Un programme de calcul dresse, par quart de tuile, la liste des touffes qui peuvent pousser. Le shader garde son test final et toutes ses formules : **aucune touffe perdue tant que la liste est un majorant**.
3. **Valeurs sans bruit.** Le même programme écrit ce que `vertex()` tire des cartes. **Aucune valeur issue d'un bruit n'est cuite** : le sommet continue de les calculer. Attendue nécessaire en prairie, sans doute pas ailleurs (voir « Gains attendus »).

### Le majorant

Il remplace la marge fixe de 0,02.

- **Le problème.** `open_hash` finit par un `fract` d'un nombre qui monte à 20 000 : selon que le compilateur fusionne ou non une multiplication et une addition, un coin du bruit proche de 0 passe à presque 1, ou l'inverse. Aucune marge sur la couverture ne rattrape un tel saut. Tirage de l'agent M7, sur processeur, 2 millions de touffes : avec 0,02 de marge, 0,02 % des touffes poussées manquent ; avec le majorant, aucune [provisoire, pas confirmé sur la carte].
- **La règle**, dans le noyau du tri seulement : un coin à moins de `e` de 0 ou de 1 compte pour 1, tout autre coin prend `e` de plus, sans dépasser 1. Reste 0,001 de marge sur la couverture pour les autres arrondis. Départ : `e` = 0,02.
- **Pourquoi il tient.** La couverture ne fait que croître avec les deux bruits du pré et les deux des roseaux. La plage va en sens inverse, avec des signes mêlés : le noyau **ignore son facteur**, qui vaut au plus 1, comme il ignore les pieds d'arbres. Quelques touffes en trop sur le sable, jamais une de moins.
- **Un cas absent du tirage** : si le pilote fusionne `p * 0,1031` avec le `fract` qui le suit, l'écart ordinaire peut monter à 0,17 sur le bruit fin [C, à la main, pire cas]. Un `e` de 0,02 ne le couvrirait pas. Si ce cas existe, ne pas élargir `e` : calculer chaque coin de toutes les façons, sous `precise` et `fma()`, et garder la plus haute.
- **La preuve**, en trois temps. (1) Hors ligne, **tous les coins**, pas un tirage : les quatre bruits n'en ont que 1,46 million. (2) Sur la carte, les mêmes coins sortis du vrai `vertex()` et comparés au noyau : aucun au-dessus de son majorant, écart ordinaire au plus à la moitié de `e` ; puis les 100 000 touffes des cinq lieux, **zéro oubliée**. (3) En jeu, `--grass-cook=check` compare la liste au témoin, pour les autres cartes et les autres pilotes.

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
| Ceinture de 66 à 86 m | étape 2 : majorant pris sur tout le poids possible (0 à 1), la liste ne dépend plus de l'œil. Étape 3 : le couvert des arbres se lit encore au sommet (une carte), rien à recuire en marchant |
| Pieds d'arbres au-delà de 96 m | la carte s'y répète et montre d'autres troncs. Étape 2 : le majorant les ignore. Étape 3 : lus encore au sommet, comme aujourd'hui (une carte). Corriger cette répétition changerait l'image : autre lot |
| Qualité, taille du joueur | atlas refait et tout recuit dans l'image du changement : environ 1 ms de carte [S] |
| Neige, givre, vent, traces, flaques | restent au sommet. **Rien de ce qui lit `wx_*` n'est cuit** |
| Eau | un niveau fixe entre dans la fonction de la touffe ; un niveau qui bouge reste au sommet, et la liste prend le majorant sur sa plage |

## Gains attendus

Calcul au sommet de l'herbe, en ms de carte, avant le coût du tri lui-même. Seul le 7,2 de la plaine est mesuré ; le reste en est déduit.

| | Triangles gardés / effacés par la couverture (M) [C sur M] | Calcul aujourd'hui | Rendu par le tri [S] | Reste [S] |
|---|---|---|---|---|
| Plaine | 1,19 / 2,27 | **7,2 [M]** | 3,5 à 4,7 | 2,5 à 3,7 |
| Forêt | 1,04 / 2,51 | environ 7,3 [S] | 3,9 à 5,2 | 2,2 à 3,2 |
| Prairie | 2,94 / 0,57 | 7,3 à 10 [S] | **0,9 à 1,2** | **6,1 à 9,1** |

- **Les 78, 46 et 81 % d'effacés ne sont pas le gain** : 36 points viennent de l'anneau, que `394539c` ne fait presque plus payer. Seules comptent les touffes effacées par la couverture.
- Fourchette : une touffe effacée par la couverture coûte de la moitié à la totalité d'une touffe gardée [S], et ce prix est supposé le même partout.
- **Le tri vaut donc pour la plaine et la forêt, presque rien pour la prairie.** L'étape 3 n'est pas obligatoire pour garder le tri ; elle l'est, très probablement, pour alléger la prairie. Le lot 4 tranche.
- **Gain de l'étape 3 : inconnu.** Elle retire les lectures de cartes et laisse les bruits. Leur part dans les 7,2 ms n'a pas été mesurée : c'est l'autre question du lot 4.

### « L'image ne change pas »

- **Le tri la tient** : le sommet tranche encore, avec ses propres bruits.
- **Tout lire dans l'atlas ne la tient pas** : 0,9 % des touffes changeraient de teinte et 0,06 % de sort [provisoire, M7]. Ces écarts seraient fixes, sans scintillement, et sans doute invisibles ; mais ce n'est plus la même image, et le seuil de teinte du lot 0 (1/255) n'est pas tenu. D'où l'étape 3 sans bruit cuit.
- Si l'étape 3 ne suffit pas en prairie, il reste à cuire aussi les bruits, ou l'option H. Les deux changent l'image une fois : **décision du producteur sur une paire d'images**, jamais d'un agent.

**Mémoire vidéo** [C] : 2,3 M de cases au corps de référence, « élevé ». Tri : 9 Mo, plus 5 pour les barreaux. Valeurs sans bruit, 32 octets par touffe : environ 74 Mo. Plus gros corps : 12 et 100 Mo ; en « ultra », 22 et 180 Mo, donc trop (voir « Révision »).

## Conséquences

- `open_cover.gd` pose des nœuds et ne choisit plus de liste par rang. Il garde `_span`, `_beyond`, la file et la boîte.
- Le rang de couverture choisi par tuile décide aussi de la densité (`picks`, `base` dans `cover.gd`) : le noyau doit le recevoir, sinon ce ne sont plus les mêmes touffes.
- La rive ne change pas : tout est sous `OPEN_WORLD`.
- La variante sans cuisson reste compilable : témoin des preuves, et repli si le noyau ne compile pas (erreur au journal).
- `open_tri_count.gd` doit lire l'atlas pour `--tufts` ; ses comptes de triangles restent justes, le dessin n'étant pas indirect.
- Un barreau changé fait passer le nœud pour déplacé pendant deux images : à étaler, jamais toute une famille à la fois.
- **Montée de version** : fonctions publiques seulement. À revérifier : `INSTANCE_ID`, `Texture2DRD`, l'ordre calcul puis dessin.

## Non vérifié

- Le majorant sur la carte. Les chiffres de l'agent M7 viennent d'un tirage sur processeur.
- Que le `vertex()` du tri, compilé à part, donne les mêmes bruits que celui d'aujourd'hui : un texte différent peut être fusionné autrement. S'il diffère, quelques touffes changent malgré le tri. À comparer coin par coin au lot 3.
- Le calcul au sommet en prairie et en forêt ; la part des cartes et celle des bruits.
- Le coût d'un changement de `node.multimesh` pour des centaines de nœuds, et de `buffer_get_data_async` en course.
- L'ordre des `_process` : le sol doit être suivi avant l'herbe. C'est le cas à la lecture (`open_world` est le parent), pas essayé.

## Révision

- **Une seule touffe oubliée sur la carte** alors que chaque coin est pris au plus haut de ses variantes : le majorant est faux, retour à l'architecte avant tout branchement.
- **Touffes en trop au-delà de 15 % des gardées** (hors ceinture, plage et pieds d'arbres) : le majorant est trop large, l'option H redevient la plus simple.
- Le tri rend moins de 2 ms en plaine, son coût déduit : le retirer, il n'aide nulle part.
- **Un gel de plus que le témoin** (seuils dans la spec 029, « Le coût de la pose »), après cinq essais : retirer le lot, puis étudier la commande indirecte (option B).
- Godot qui permet à plusieurs MultiMesh de partager un tampon, ou de dessiner depuis une adresse de tampon.
- Mémoire vidéo : si l'étape 3 dépasse 100 Mo dans un réglage, n'allouer que les cases du disque visible.
