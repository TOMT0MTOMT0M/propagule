# Nuages

État au 27/12/2026. Direction : `dir-monde`. Spec : [036](../specs/036-nuages-qui-avancent.md). Étape 1 (le grain) vue en jeu. Étape 2 (ils avancent) : prouvée sur la carte par un essai de deux minutes sans monde ; **éteinte par défaut**, le temps d'un essai à 30 images par seconde et d'une image en jeu.

Le monde ouvert a deux façons de montrer le même nuage. La rive n'en a qu'une, à elle : la voûte fixe d'origine.

| Option | Ce qu'on voit |
|---|---|
| aucune, ou `--clouds=still` | la **voûte fixe adoucie**, cuite au chargement ; rien de plus n'est créé ni envoyé sur la carte |
| `--clouds=move` | les **voûtes en marche** |

**Pour basculer** : une seule constante, `MOVES` dans `godot/weather/open_clouds.gd`. Vraie, les nuages avancent sans option et `--clouds=still` les fige.

# La voûte fixe

## Ce que ça fait

Les cumulus sont calculés une fois, en volume, puis rangés dans une image : la voûte. Le ciel et les reflets de l'eau lisent cette image. En jeu, ils ne coûtent qu'une lecture de texture.

- **Où** : `godot/landscape/glsl_clouds.gd` (le calcul de la rive), `godot/weather/open_clouds_glsl.gd` (celui du monde ouvert), `gpu_bake.gd::clouds` (le lancement et la garde sur disque), `landscape_proof.gd::_stage_clouds` (l'étape du chargement, commune à la rive et au monde ouvert), `shaders/night_sky.gdshaderinc::dome_at` (la lecture).
- **L'image** : 1536 × 1536, en demi-octaèdre (tout le ciel au-dessus de l'horizon), lumière et transmission en demi-flottants, 19 Mo.
- **Le nuage** : une couche de 1,15 à 3,1 km ; base plate, sommets bourgeonnants, tirés de bruits calculés. Chaque point est éclairé par sept sondes vers le soleil et une diffusion multiple approchée.

**Deux voûtes fixes, deux cuissons.** `_soft_clouds()` choisit : faux dans `landscape_proof.gd` (la rive), vrai dans `open_land.gd`.

| | La rive | Le monde ouvert |
|---|---|---|
| Texte | `glsl_clouds.gd`, à la lettre celui de l'étape 1 | `open_clouds_glsl.gd`, sans `MOVING` : **le même texte que les voûtes en marche**, sur le champ de la rive |
| Fichier (`user://landscape_<empreinte>…`) | `_clouds.bin` | `_clouds_open.bin` |
| Image | des aplats découpés dans les gros cumulus, une ligne claire sous la base lointaine | quatre retouches : ombre moyennée (`shade_at`), `SUNNY` à 1,59, base usée (`worn`), liseré éteint au loin (`rim`) |
| Cuisson, sur la carte (27/12) | 652 à 663 ms, envoi le plus long 6,5 à 6,6 ms (six lancements) | 508 à 522 ms, envoi le plus long 4,2 à 4,4 ms (trois lancements) |

Chacune a sa clé et n'efface que ses propres vieux fichiers : passer de la rive au monde ouvert ne recalcule rien et ne mélange rien. Le pourquoi des retouches est plus bas, avec les voûtes en marche (« L'ombre propre, sans marches », « Pas de ligne sous la base lointaine »). Sans elles, le 27/12, l'aube et le soir du monde ouvert reculaient nettement : les aplats et la ligne se voyaient tout de suite.

## Le pas du calcul

Un rayon traverse la couche en deux temps.

1. **Chercher** : 88 pas (`SEEK`) d'un bout à l'autre. Chaque pas est sondé en deux points, sans détail fin, avec une marge (`NEAR`) : le détail peut ajouter un peu de matière au bord.
2. **Découper** : dès que la sonde touche, le pas est coupé en morceaux de 45 m au plus (`CUT`). C'est là que la lumière est calculée.

Avant le 26/12, le pas de recherche servait aussi à la lumière. Il fait 122 m à 10° de hauteur, et un seul suffit à rendre le nuage opaque : le tirage au hasard par point, qui cache les marches, laissait un grain. Le tirage est gardé, il ne porte plus que sur un pas court.

Au-dessus de 30° de hauteur environ, le pas de recherche fait déjà moins de 45 m : le calcul est celui d'avant. Sous 3,7°, le fondu de l'horizon efface tout : rien n'est calculé.

## Les réglages

| Constante | Valeur | Si on y touche |
|---|---|---|
| `SEEK` | 88 | à 44, des traits horizontaux : la recherche manque des bords |
| `CUT` | 0,045 km | plus long, le grain revient ; plus court, presque aucun gain |
| `NEAR` | 0,06 | à 0, le grain remonte un peu (0,031 contre 0,027 sur processeur), pour 2 % de calcul en moins |
| `rows` (`gpu_bake.gd`) | 8 lignes | la longueur d'un envoi à la carte graphique : **ne pas l'allonger**, un envoi trop long fait redémarrer le pilote |

## Le calcul et la garde

- **Par bandes** : 192 envois de 8 lignes, chacun attendu avant le suivant (avant le 26/12 : 96 de 16 lignes).
- **Durée** : 454 et 511 ms avant ce changement, le plus long envoi à 7,5 et 18,8 ms (deux lancements, d'autres fenêtres ouvertes). Après : 661 et 667 ms, le plus long envoi à 6,6 ms (27/12, trois lancements). Une fois, à l'étape de chargement « Le ciel », puis relu sur le disque (`landscape_*_clouds.bin`) tant que ce code ne change pas. Seul sur un banc, le tout a pris 1 254 ms ; les 590 ms hors des envois ne sont pas expliquées. Compté sur processeur, le travail monte de 1,4 fois en tout, et celui du pire envoi baisse d'un tiers environ, puisqu'il a deux fois moins de lignes. Le journal du jeu l'écrit : `LANDSCAPE: cloud dome <ms>, <bandes>, longest <ms>`. Pas de ligne : la voûte a été relue du disque.
- **Sur disque** : `user://landscape_<empreinte>_clouds.bin` pour la rive, `…_clouds_open.bin` pour le monde ouvert. L'empreinte couvre le code du calcul, le soleil et la taille : changer une constante refait la voûte et efface l'ancienne. Il n'y a pas de numéro de version à monter.

## Les limites

- Un point de la voûte couvre environ deux pixels en 1080p : le bord d'un nuage lointain est un peu mou.
- Seule, elle est immobile et éclairée par un soleil figé à 14° ; `weather/open_sky.gd` la teinte et l'éteint avec l'heure.
- Les ombres au sol ne sont pas les siennes (étape 4).

**Mesuré sur la voûte de la carte** (27/12), grain avant puis après, près de l'horizon : 0,070 à 0,027 ; 0,053 à 0,035 ; 0,056 à 0,033 ; 0,091 à 0,067 (la cible de 0,035 n'est pas tenue partout). Haut du ciel inchangé. En jeu, « élevé », jour et couchant, formes et couleurs inchangées. Mesures faites avant les quatre retouches.

# Les voûtes en marche

Le vent emporte le champ de nuages à 7,5 m/s vers l'est-nord-est. On montre **deux voûtes** calculées pour deux heures du monde, à dix secondes d'écart, en fondu de l'une à l'autre. Pendant ce temps une troisième se calcule, par petites parts.

| Fichier (`godot/weather/`) | Rôle |
|---|---|
| `open_clouds.gd` | ce que le monde appelle : `warm`, `follow`, `bind` ; la dérive et la lumière de chaque voûte |
| `open_clouds_plan.gd` | le calendrier : quelles voûtes, quel glissement, combien de travail par image ; des nombres seulement |
| `open_clouds_bake.gd` | le calcul sur la carte graphique et les textures |
| `open_clouds_glsl.gd` | le nuage lui-même, en GLSL |
| `open_clouds.gdshaderinc` | la lecture, commune au ciel, aux lacs et à la mer |
| `open_clouds_proof.gd`, `open_clouds_trial.gd` | la preuve sans fenêtre, l'essai de textures sans monde |

Le nuage est celui de la voûte fixe adoucie, à quatre choses près : le champ tient au monde (place de l'œil moins dérive, décalée par la graine) ; il se répète tous les 64,512 km, comme le monde ; la distance moyenne des nuages est gardée à côté de leur lumière ; le soleil qui sculpte et celui qui colore sont séparés. L'ombre propre et la base lointaine, plus bas, valent pour les deux.

**Le glissement.** Entre deux calculs, l'œil marche et le vent souffle. Chaque voûte est lue là où elle avait vu le nuage : la direction regardée, à la distance du nuage, décalée du chemin de l'œil moins la dérive. Un nuage proche glisse donc plus vite qu'un lointain. La distance est lue droit devant, puis relue à l'endroit trouvé. Chaque voûte est calculée pour l'œil prévu à son heure, d'après la vitesse du corps.

**Même graine, même heure, même lieu : même ciel.** La dérive est une distance en millimètres, fonction de la seule heure du monde. Rien n'est sauvegardé.

**La lumière.** Le relief est sculpté par le vrai soleil, à son cap et à sa hauteur (3° au moins), puis par la lune quand il est à plus de 6° sous l'horizon. La couleur cuite est celle d'un soleil à 14° au moins : les tables d'`open_sky.gd`, établies pour elle, continuent de teinter et d'éteindre les nuages d'heure en heure. Une voûte cuite avec un soleil couchant serait assombrie deux fois.

**L'ombre propre, sans marches.** Au premier essai, le dessous des gros nuages était fait d'aplats gris en escalier. Cause, vérifiée par le calcul : les sondes vers le soleil sont de plus en plus espacées (70 m, puis jusqu'à 970 m) et la densité passe de rien à tout sur quelques dizaines de mètres. Chaque sonde lointaine valait donc tout ou rien, et l'ombre changeait d'un cran partout où l'une d'elles sortait du nuage. La même image avec 130 sondes serrées n'a aucune marche. Désormais (`shade_at`) :

- les deux premières sondes prennent la densité, détail fin compris : le relief proche ne change pas ;
- les cinq autres lisent la **forme** du nuage, et l'ombre prend la densité moyenne entre une sonde et la suivante, la forme supposée droite entre les deux (`between`). Le bord avance alors sans cran, si long que soit le pas ;
- les petits bourgeons s'arrêtent à la quatrième sonde, les gros à la cinquième ; au-delà, leur moyenne.

Le nuage y perd un peu de clarté, celle que les crans ajoutaient ; `SUNNY` (1,59 au lieu de 1,55) la rend. Clarté moyenne de toute la voûte, avant et après : -3,5 % soleil à 28°, +1,3 % et -1,2 % à 14°, -1,1 % à 3°. Écart à l'image de 130 sondes : 0,16 avant, 0,10 après, `SUNNY` à part (écart type du logarithme).

**Le liseré suit le soleil, et s'éteint au loin.** Vers le soleil, les bords des nuages proches brillent. Soleil dans le dos, les nuages sont éclairés de face, sans liseré tout autour. La voûte fixe, elle, garde les bords de son soleil figé (cap du couchant), à l'aube aussi.

**Pas de ligne sous la base lointaine.** À 6° de hauteur, on voit la base des nuages par la tranche. Plate et lisse, à contre-jour, elle faisait un trait clair continu, plus vif que le nuage, au-dessus de petites dents verticales : les flancs des tours encore plus lointaines. Trois choses l'effacent :

- à partir de 4 km, le bas du nuage s'use (`worn`), jusqu'à 16 % de la couche à 12 km : la forme y est rabotée, puis découpée par les bourgeons et le détail ;
- sur une fois et demie cette hauteur, sa matière se fond dans l'air ;
- l'air éteint le liseré à contre-jour (`rim`), jusqu'à 90 % à la base entre 2 et 8 km, jusqu'à 80 % partout entre 6 et 12 km.

Au-dessus de 20° de hauteur, la forme ne change pas ; au-dessus de 30°, le liseré presque pas. La voûte en marche y perd 4 à 7 % de clarté en tout, la fixe 8 %. Dans cette base fondue, au-delà de 8 km, un point sur deux garde l'ombre du précédent : le travail reste celui d'avant, à 1 % près. Vu en jeu le 27/12, voûte fixe du monde ouvert, à l'aube et au soir.

**Quand ça saute.** Voyage, mort, heure changée : les voûtes montrées suivent l'œil et l'horloge, le ciel ne bouge pas ; la suivante est calculée pour le nouvel endroit et entre en fondu. Quand l'horloge court (gîte, debug), des voûtes sont sautées ; on n'en calcule jamais plus.

**Fenêtre réduite : aucun envoi** (`open_clouds_plan.gd`, `opens`). Ce qui n'a pas été calculé est oublié, jamais rattrapé, et le ciel reprend tel quel. En plus, jamais plus d'un envoi par image que le moteur compte comme dessinée. Il faut les deux conditions. Mesuré le 27/12 avec un calcul vide d'un seul groupe, fenêtre réduite 20 s : le compteur `get_frames_drawn` monte quand même (1 203 images tournées, 1 203 comptées), et les 1 203 envois partent un par un, jamais entassés, au retour non plus ; sans bride, 727 pour 727. Avec le garde, aucun. Seul `window_can_draw` dit que la fenêtre est réduite. **Limite** : c'était un projet vide, pas le jeu.

## Les réglages (`open_clouds_plan.gd`)

| Constante | Valeur | Si on y touche |
|---|---|---|
| `STEP_MS` | 10 s du monde | plus long : la lumière et les formes changent par à-coups, le glissement s'allonge |
| `SPAN` | 8 s | temps d'un calcul ; plus court, plus de travail par image. À 9 s : 11 % de travail en moins par image, mais après des à-coups répétés le retard passe de 9 à 14 s |
| `MOST` | 128 groupes | le plus par image. Ne joue que sous 36 images par seconde ; **la durée d'un envoi de 128 n'a jamais été mesurée** (essai à `--fps=30`, à faire) |
| `PARTS` | 3 | parts d'un rayon, une par image. À 2, 99 envois sur 100 en 3,6 ms selon le calcul |
| `STOP` (`open_clouds_bake.gd`) | 20 ms | l'envoi, sur la carte, au-delà duquel tout s'arrête et la voûte fixe revient |
| `SPEND` (`open_clouds_glsl.gd`) | 180 | où un paquet s'arrête. Plus bas, la dernière part grossit ; plus haut, la première |
| `FADE` | 3 s | fondu le plus court à l'écran |
| `SLIDE` | 1,2 km | glissement le plus long ; au-delà, les nuages s'arrêtent plutôt que de se déformer |

## Le coût

- **Calcul** : 36 864 groupes de 8 × 8 points par voûte. À 60 images par seconde, 77 commencés par image, sur 481 images ; les derniers finissent deux images plus tard (483). Jamais plus de 128 par image, donc 290 images au moins. Rien n'est attendu ni relu.
- **Mesuré** (essais de 2 min sans monde, 480 × 270, 60 images par seconde, 5 800 envois de 77 groupes environ, 27/12) :

| | au milieu | 99 envois sur 100 | au pire |
|---|---|---|---|
| premier calcul | 3,43 ms | 8,17 ms | 10,97 ms |
| calcul allégé, carte à 1 770 MHz | 2,03 ms | 4,92 ms | 5,70 ms |
| rayons en trois parts | 1,90 ms | 2,57 ms | 3,18 ms |

  Au troisième : 12 voûtes en 2 min, aucune image longue, et la voûte écrite par morceaux égale à la même calculée d'un bloc (0 point sur 16 384). Pas mesuré : le même travail pendant que le jeu dessine son monde, et 128 groupes à 30 images par seconde.

- **Cible** : 2 ms au milieu, 4 ms pour 99 sur 100 (l'essai échoue au-delà), 7 ms au pire. Tenue à 60 images par seconde.
- **Ce qui fait durer un envoi** : son paquet de 32 points le plus lent, pas son total. 77 groupes font 154 paquets, à peu près ce que la carte mène de front sans les faire attendre. Trois indices : durée = 0,69 ms + 1,77 × le plus lourd paquet (millions d'opérations) retrouve les trois mesures à 0,4 % près, contre 2,5 % avec le total ; 96 groupes au chargement ne durent pas plus que 77 ; la voûte fixe porte deux fois plus de travail par envoi, en 4,2 ms au plus. Des envois plus petits ne gagneraient donc rien : un groupe lourd envoyé seul durerait autant.
- **Les rayons en trois parts** (`PARTS`) : un paquet qui a payé `SPEND` (180 ; le plus lourd en paie environ 500) arrête ses rayons, les garde dans un tampon, et les reprend à l'image suivante, aux mêmes nombres. Un envoi porte le début de ses 77 groupes et la suite des 154 d'avant, côte à côte. Le travail total ne change pas. Deux tampons de 512 Ko, l'un lu, l'autre écrit, échangent leur rôle à chaque envoi : c'est ce changement d'usage qui fait poser la barrière au moteur d'une image à l'autre.
- **Les gardes des rayons coupés** :
  - *Bornes* : l'indice d'une case est replié sur 256 groupes, puis borné par la taille des deux tampons, lue dans le shader (`.length()`).
  - *Ordre* : à chaque envoi, le tampon qui vient d'être écrit devient le tampon lu. Godot voit l'usage passer d'écriture à lecture et pose la barrière, d'une image à l'autre aussi (source 4.8 : `rendering_device_graph.cpp`, `_add_command_to_graph` et `_group_barriers_for_render_commands` ; `reset_if_outdated` garde l'usage de l'image d'avant).
  - *Croisement* : dans un envoi, les morceaux vont de front, sans barrière entre eux ; deux n'écrivent donc jamais la même case. Le tampon en garde 256, et les deux premières parts y tiennent (128 × 2 au plus). La dernière n'y écrit rien (`keep`) : elle le faisait, pour rien, et au-delà de 256 groupes par envoi (288 au chargement, 384 à 30 images par seconde) sa case était celle d'un rayon qui commençait. Un point pouvait rester jamais écrit. Un seul envoi par image ; au chargement, le même carnet, et chaque envoi est attendu.
  - *Remise à zéro* : les deux tampons naissent à zéro. Avant chaque envoi, celui qui va être écrit est effacé ; l'autre aussi quand il n'y a rien à reprendre (départ, voûte abandonnée).
  - *Boucles* : une part fait 88 pas (`SEEK`) de 5 morceaux (`CUTS`) au plus, quoi que dise le tampon. Une case vide ou folle est refusée et son rayon repart du début : plus long, mais juste.
  - *Arrêt* : un envoi de plus de 20 ms sur la carte (`STOP`), et tout s'arrête : la voûte fixe revient, d'un coup, et le journal dit `CLOUDS: … ms on the card`. Au chargement, la durée se lit tout de suite ; en jeu, deux ou trois images plus tard, sans rien attendre. Un autre programme qui occupe la carte peut donc aussi l'arrêter. L'essai échoue dans ce cas.
  - *Au chargement* : calcul, textures, tampons et taille relue sont vérifiés ; au moindre manque, la voûte fixe reste et le journal dit pourquoi. Fenêtre réduite, on attend qu'elle se rouvre, 30 s au plus. Si le jeu se ferme pendant ce temps, tout est rendu.
- **D'où vient le gain** : on s'arrête dès que la suite ne peut plus rien changer (dans le plein du nuage, ou loin de lui) et un tirage partagé par plusieurs coins n'est fait qu'une fois, sans effet sur l'image ; les sondes lointaines sont plus simples ; l'amas des nuages, très large, est interpolé jusqu'à la cinquième sonde ; sous 5 % de matière encore visible (`FAINT`), un point garde l'ombre du précédent. Taille de la voûte, pas de recherche et pas de découpe inchangés.
- **Lecture** : six lectures de texture par rayon de ciel au lieu d'une (quatre de distance, deux de lumière). La nuit, chaque nuage éclairé par la lune en ajoute dix au lieu de cinq.
- **Mémoire vidéo** : trois paires de 1536 × 1536, 71 Mo, et 1 Mo de rayons arrêtés : 72 Mo, seulement avec `--clouds=move`.
- **Chargement** : deux voûtes entières, par envois d'une demi-bande : 3,6 s mesurées avant l'allègement, l'envoi le plus long à 10,7 ms ; 2,1 s et 5,7 ms après ; 1,65 s et 3,3 ms en trois parts.

## La preuve

`godot --headless --path godot --script res://weather/open_clouds_proof.gd` rend `OPEN-CLOUDS: PASS` (règles 2, 3, 6, 9) ; il relit aussi les bornes et les boucles dans le texte du shader, rejoue le carnet des rayons coupés, dernière part comprise, réduit la fenêtre pour de faux, et vérifie que sans option rien n'est créé, et que la rive et le monde ouvert ont chacun leur voûte fixe, leur texte et leur clé. L'essai des textures : `open_clouds_trial.gd`, en petite fenêtre (`--fps=30` pour les envois de 128 groupes, `--minimise` pour réduire la fenêtre dix secondes et mesurer l'image du retour), rend `CLOUDS-TRIAL: PASS` et écrit `groupes.csv` : par demi-rangée de la voûte, sa hauteur dans le ciel, le travail et la durée prévus, les durées mesurées.

## Les limites

- Sous 30 images par seconde, une voûte n'est plus prête à l'heure : l'ancienne glisse plus longtemps et se déforme un peu.
- Le dessous et les flancs d'un nuage qu'on dépasse ne se découvrent qu'à la voûte suivante. En fondu, un bord proche se dédouble légèrement.
- L'heure figée des pilotes fige aussi les nuages.
- Les nuages lointains ont des flancs verticaux, comme des falaises. C'est leur forme, pas leur lumière : un nuage monte de 1,95 km là où son bord n'en fait souvent que 0,5 à 0,9. À reprendre avec la forme (étape 3).
- Par temps couvert, le moutonnement du voile saute quand la dérive fait le tour du monde : toutes les 2 h 45 de jeu d'est en ouest, toutes les 4 h 47 du nord au sud.
- Le vent est toujours celui du temps clair (étape 5) ; les ombres au sol ne sont pas celles de ces nuages (étape 4).
