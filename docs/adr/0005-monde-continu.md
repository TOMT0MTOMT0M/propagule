# 0005 — Monde continu : coordonnées, morceaux, hauteur unique

**Statut :** proposé (23/12/2026). Répond à la spec 017. Rien n'est codé ni mesuré pour cet ADR.

**[M]** mesuré (lu dans un document), **[C]** calculé d'après le code, **[S]** supposé.

## Contexte

- La rive est un carré de 384 m dans un décor de 6 km (`ground.gd:8-11`), refait à chaque lieu.
- Le relief sort d'une érosion itérée sur la carte graphique, en flottants (`glsl_terrain.gd:156`), qui bloque le fil principal (`gpu_bake.gd:83-84`). La collision relit ce tableau (`landscape_stage.gd:227-237`) ; le Rust ne connaît aucune hauteur.
- L'eau suit un plan incliné (`ground.gd:60`) : 97 m d'écart du nord au sud du monde.
- La rive appelle `ShoreSim` dans le pont (`shore_stage.gd:769`), sans `crates/server` : écart à l'invariant, antérieur à cet ADR.

## Décisions

### 1. Coordonnées

**Millimètres entiers en Rust, origine recentrée dans Godot.**

- **Taille : 64 512 × 32 256 m**, soit 336 × 168 morceaux de 192 m : les « 64 × 32 km » de la spec, divisibles sans reste.
- **Rust** garde `Vec2` en `i32` (`vec2.rs:4`), qui porte 33 tours du monde [C]. Le x est **déroulé** : il croît sans fin vers l'est, seul l'indice du morceau est ramené modulo 336. Aucune règle ne voit de couture.
- **Godot** : ancre entière, multiple de 1 536 m, déplacée toutes les 4 min de course. Arrondi près du joueur : environ 0,1 mm, contre 2 à 4 sans recentrage [C].
- **Shaders** : 188 lignes de 30 fichiers lisent une position `.xz` (pas toutes sur la rive). Un fichier inclus fournit `world_noise(p, n)`, à `n` cases entières par 1 536 m, avec décalage et hachage entiers (`tone_hash` est en flottants), et un décalage calculé en 64 bits pour les textures à hexagones.

| Écarté | Raison |
|---|---|
| Moteur en double précision | Le binaire officiel est en simple ; la double demande de recompiler moteur et extension ([documentation 4.8](https://docs.godotengine.org/en/stable/tutorials/physics/large_world_coordinates.html)), contre l'ADR 0001, et les shaders restent en simple |
| Ne pas recentrer | La même page conseille 8 192 m au plus à la troisième personne |
| Morceau + reste, ou 64 bits (master prompt, § 5) | Inutile à cette taille ; à reprendre pour l'espace |

### 2. Découpage

**Trois anneaux de cartes de 512 cases, à places fixes.**

| Anneau | Morceau | Pas | Gardés | Portée minimale |
|---|---|---|---|---|
| Fin | 192 m | 0,375 m (actuel) | 5 × 5 | 384 m |
| Moyen | 768 m | 1,5 m | 3 × 3 | 768 m |
| Lointain | 3 072 m | 6 m (actuel) | 3 × 3 | 3 072 m |

- Un `Texture2DArray` par anneau, couches réutilisées (`update_layer`). Les shaders choisissent la couche dans `map_uv`, qu'ils appellent déjà.
- **Passage d'un anneau à l'autre** : le pas change de 4 et non de 2, le relief sauterait. Un anneau grossier évalue donc la même fonction, toutes octaves comprises, sur un sous-ensemble exact des points fins ; le shader glisse d'une hauteur à l'autre sur une bande large ([recherche, § 5.1](../references/generation-du-monde-ouvert.md)).
- **Ordre** : hauteur, collision, sol, eau, obstacles, arbres, herbe ; le plus proche d'abord, puis l'avant de la marche.
- **Fils** : calcul en Rust, 4 fils au plus. Godot ne fait que poser, **2 ms par image au plus**, avec des nœuds pris dans une réserve.
- **Collision** en dalles de 48 m : le carré actuel coûte 90 ms d'un bloc [M, machine chargée, `chargement-rive.md:42`], une dalle environ 1,5 [C].
- **Débit** : un morceau fin toutes les 5,8 s à 6,6 m/s, toutes les 1,9 s à 20 m/s (vol [S]) [C].
- En retard, le sol montre l'anneau moyen. La collision autour du joueur n'est jamais en retard : le vol est freiné avant.

Écartés : Terrain3D et godot_voxel (dépendances nouvelles, terrain déjà calculé) ; quadtree continu (raccords à écrire sans gain ici).

### 3. Hauteur unique

**Rust calcule la hauteur jusqu'au pas de 0,375 m, en virgule fixe. Image, collision et règles lisent ce tableau.**

1. **Carte du monde**, une fois par graine : grille de 48 m, érosion et rivières simulées en entiers, gardée sur disque. Le globe (5 400 × 2 700, `pack_globe.gd:16`) ne donne que les continents et la place des massifs : recopier son altitude multiplierait les pentes par 50 environ. Méthode : « Étape 0 » de la spec.
2. **Détail**, par morceau : bruits et filtre d'érosion calculés **point par point**, donc sans raccord. Chaque maille divise 64 512 m : l'est rejoint l'ouest exactement.
3. Le morceau porte aussi pente, humidité, ruissellement, roche, occlusion, taches et niveau d'eau.

Filtre à **porter**, sans dépendance : [Advanced Terrain Erosion Filter](https://blog.runevision.com/2026/03/) (MPL-2.0 selon son auteur ; à noter dans `THIRD_PARTY.md`). Ses ravines s'arrêtent parfois à mi-pente : les vraies rivières viennent de l'étape 1.

**Cela précise la règle 5 de la spec** : la carte graphique ne garde que le détail sous 0,375 m (parallaxe, normales, herbe), sans collision, comme aujourd'hui.

À corriger au passage : l'image pose ses sommets entre les points de la carte (`ground.gd:372` contre `:308`), la collision dessus. Le morceau aura 513 points par côté, posés sur les sommets.

Écartés : érosion itérée par morceau (le bord dépend du voisin) ; relecture de la carte graphique (résultat propre à chaque carte) ; formule en double, Rust et GLSL ; hauteur grossière au serveur (les pieds quittent l'image).

**Volumes hors champ de hauteur** (grottes, surplombs) : [ADR 0006](0006-grottes-locales.md).

### 4. Lieux, règles, sauvegarde

- **Dix lieux** : dix entrées de `planet` (600 m pleins, 400 m de fondu). Relief et rivière passent en Rust ; `place.gd` ne garde que l'aspect, demandé **en un point** au lieu d'un lieu unique (`place.gd:315`).
- **`SiteModifiers`** ne sert aujourd'hui qu'à la cellule et à la Trame. Ajouter `SiteModifiers::at(point)` : préréglage du lieu, climat ailleurs, mélange en entiers.
- **Serveur** : un morceau est une fonction pure de (graine, version du générateur, indice). Seules les différences seraient à transporter. `Shore` reste dans le pont ; le ramener dans `crates/server` est un autre chantier.
- **Sauvegarde** : clé `world` dans le JSON (version, graine, générateur, position, cap) et différences par morceau (plante mangée, motte, gîte), par identifiant stable et non par rang.
- **Migration** (lot 8) : copie de côté, puis réveil au gîte de la région enregistrée, le matin du même jour. Corps, lignée, jour et Donne gardés ; **la journée entamée est perdue** (10 min au plus).
- Générateur changé : corps et position gardés, joueur reposé au sol, différences oubliées.

### 5. Budget (1080p)

| Temps d'image | « Élevé », ms | Nature |
|---|---|---|
| Paysage seul | 15,1 (« ultra » 22,2) | [M] `perf.md:46-48` |
| Vrai jeu, rive | 18 le jour, 20 à 22,7 la nuit | [M] `perf.md:60` |
| Sol en anneaux | + 0,5 | [S] |
| Arbres : 3 140/km² au plus aujourd'hui, × 6,4 ; + 2,7 à 6,3 M de triangles à 1,5 ms par million | + 4 à 9, borne haute | [C] `cover.gd:19-21`, `triangles-de-la-rive.md:85`, `perf.md:45-46` |
| Silhouettes lointaines | + 1 à 2 | [S] |
| **Forêt, vrai jeu** | **24 à 30 le jour, 26 à 34 la nuit** | [C] |

| Mémoire vidéo | Mo | Nature |
|---|---|---|
| Paysage seul, « élevé » | 1 393 | [M] `perf.md:46` |
| Anneaux et teintes, moins les cartes actuelles | + 470 | [C] |
| 15 matières de plus | + 160 | [C] |
| Arbres de trois biomes | + 300 à 600 | [S] |
| **Total** | **2 300 à 2 600** | [C] |

**Cibles de la spec**

- **6 Go : tenable.**
- **30 images/s : tenable en « élevé » le jour, au bord la nuit en forêt.** En « ultra », le réglage de Tom, sans doute manqué en forêt (28 à 34 ms avant la faune [C]).
- **60 images/s : intenable en forêt avec les techniques actuelles.** Le vrai jeu ne les tient déjà pas sur la rive.
- **Aucun arrêt de plus de 50 ms : tenable pour le monde, faux pour le jeu d'aujourd'hui** : petits (240 ms), premier plouf (343), débuts (104 à 212) [M, `perf.md:62-66`]. À lever par `dir-jeu` avant la preuve de fin.

### 6. Existant

| Fichier | Sort |
|---|---|
| `sky_bake.gd`, `shapes.gd`, `obstacle_rule.gd`, `globe/sites.gd` | tels quels |
| `trail.gd`, `traces.gd` | gardés, décalés au recentrage |
| `ground.gd`, `tone_bake.gd`, `river.gd` | adaptés : cartes et tracé venus de Rust, une couche par morceau |
| `place.gd` | adapté : aspect en un point |
| `glsl_terrain.gd`, `terrain()` de `gpu_bake.gd` | jetés au lot 10 ; formes des lieux portées en Rust |
| `cover.gd` | herbe adaptée ; arbres refaits : réserve de nœuds sous 82 m, silhouettes par morceau au-delà |
| `remains.gd`, `undergrowth.gd`, `features.gd` | formes gardées, semis refait par morceau |
| `obstacles.gd`, `obstacle_walk.gd` | adaptés : une liste par morceau, sans borne de 384 m |
| `shelter.gd`, `den.gd` | formes gardées ; construction (504 ms d'un bloc [M]) à étaler |
| `landscape_stage.gd`, `shore_stage.gd` | adaptés : dalles, montage sans rideau |
| `core_sim/shore` | gardé, sauvegarde refaite |
| `crates/server`, `protocol` | inchangés |

### 7. Premier lot : « le ruban »

**Sol nu, en marche, derrière `--world=open`** : relief provisoire en Rust, anneaux fin et moyen, collision, recentrage, shader actuel. Ni arbres ni herbe ; n'attend pas le lot 1. Il attaque les trois inconnues : recentrage visible, à-coups, aspect et durée du relief en Rust.

| Réussite (« élevé », machine au calme) | Seuil |
|---|---|
| Pilote : 4 km tout droit à 6,6 puis 20 m/s, deux recentrages, passage est-ouest | aucune image de plus de 33,3 ms après 5 s, aucun trou |
| Morceau fin, un fil | 1 s au plus |
| Hauteur Rust, carte et rayon physique, 10 000 points | 5 mm d'écart au plus |
| Même morceau en debug et en release, bords est et ouest | identiques au bit |
| Images avant et après recentrage, puis film | écart au niveau du bruit, aucun éclair |
| Relief contre l'actuel, `juge` | pas moins bon |

**On renonce**, après cinq essais au plus :

- recentrage visible : pas de 6 144 m, fait quand l'écran est couvert ;
- morceau à plus de 3 s : pas de 0,75 m, avec l'accord de Tom car le relief y perd ;
- arrêts de plus de 50 ms : régions de 6 km reliées par des passages qui masquent le chargement. Décision de Tom.

**Cohabitation** : sans l'argument, rien ne change. Scène et sauvegarde à part (`user://partie-monde`) ; ancre nulle dans l'ancien décor, prouvée par paires d'images. Bascule au lot 8, retrait au lot 10.

## Conséquences

- Les taches fines du sol changent de place (nouveau hachage), pas d'aspect.
- L'eau devient une donnée : tout appel à `river_x` et `water_y` est à reprendre.
- Changer le générateur change le monde : version figée à chaque publication.
- Le vrai risque sur les images par seconde est le lot 4 : le mesurer sur 1 km² de forêt avant les autres biomes.

## Non vérifié

Effet du recentrage sur FSR 2 ; sur SDFGI, un passage visible est probable : la [documentation](https://docs.godotengine.org/en/stable/tutorials/3d/global_illumination/using_sdfgi.html) compte 30 images pour converger et signale les décalages de cascades ; coût d'`update_layer` ; dalles de 129 points sous Jolt (la documentation n'indique aucune limite de taille) ; vitesse de vol réelle ; durée du filtre en virgule fixe.

## Révision

Rouvrir si le ruban échoue, si la forêt dépasse 33,3 ms au lot 4, si le monde dépasse 64 km ou devient creusable.
