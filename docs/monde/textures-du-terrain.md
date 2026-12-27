# Textures du terrain et des pierres

État : lot « 4 à 6 » contrôlé à 18 h 17 (log sans erreur, qualité « élevé » seulement ; « bas » non essayé ; non commité). Gains visibles modestes : la répétition des falaises change peu, et le pavage des pierres n'est pas démontré par une capture de grande roche.

Page lue le 22/12/2026 vers 14 h sur l'**état commité** (commit `3a9b9f9` compris). Au même moment, `glsl_textures.gd` et `shaders/terrain.gdshader` étaient en cours de modification par d'autres agents (matières calculées, moteur de traces) : ces changements ne sont pas décrits ici.

## Ce que fait le système

Au chargement, le jeu fabrique deux piles de textures 1024² : les matières (`mat`) et les feuillages (`leaf`). Une couche est soit un scan libre, soit une matière calculée par la carte graphique. Le sol mélange cinq matières selon la pente, l'humidité et la hauteur au-dessus de l'eau. Pour casser la répétition, il mélange par hauteur (le plus haut gagne, au lieu d'une moyenne) et pave le sol proche par hexagones tournés au hasard. Les roches, ruines et écorces sont plaquées sur trois axes, eux aussi départagés par la hauteur.

## Les couches

Chaque pile a deux tableaux : couleur + hauteur (ou découpe), puis normale + rugosité + occlusion (ou finesse).

| Couche `mat` | Matière | Origine |
|---|---|---|
| 0 | litière | scan |
| 1 | mousse | calculée |
| 2 | roche | scan |
| 3 | galets | scan |
| 4 | limon | scan |
| 5 | béton | scan |
| 6 | rouille | calculée |
| 7 | écorce | scan |
| 8 | rides d'eau | calculée |
| 9 | terre craquelée | calculée, seulement si le lieu la demande |
| 10 | gravier fin | calculée, seulement si le lieu la demande |
| 11 | sable | calculée, monde ouvert seulement (`gpu_bake.gd`, `least_mats`) |

Les six couches `leaf` (0 à 5) sont toutes des scans recomposés. Les couches 1, 3 et 4 sont redécoupées au chargement en bouquets de petits rameaux (`_sprigs`).

Le sel, la glace et la neige posés par le lieu et les gîtes sont à part : ce sont des `StandardMaterial3D` faits de bruit 512² (`matter.gd`), projetés en repère du monde, sans hauteur ni occlusion, à rugosité constante.

## Fichiers (sous `godot/landscape/`)

| Fichier | Rôle |
|---|---|
| `textures/mat_*.webp`, `textures/leaf_*.webp` | scans préparés |
| `tools/pack_textures.py` | prépare ces `.webp` à partir des scans téléchargés |
| `glsl_textures.gd` | calcul des matières (shader de calcul) |
| `gpu_bake.gd` | assemble les deux piles (`texture_arrays`) et les met en cache |
| `matter.gd` | sel, glace, neige ; blocs et croûtes irréguliers |
| `shaders/tiling.gdshaderinc` | mélange par hauteur et pavage par hexagones |
| `shaders/terrain.gdshader` | sol |
| `shaders/solid.gdshader` | roche, béton, acier, écorce |

## Cache

Les piles calculées sont écrites dans le dossier `user://` de Godot : `landscape_<empreinte>_<première couche>_<nombre>_<taille>.bin`. L'empreinte dépend du code de `glsl_textures.gd` et du contenu des scans. Un changement refait le calcul et efface l'ancien fichier. Pour forcer : supprimer ces fichiers. Le bouton « Vider » du menu Image ne les touche pas (il vide `user://cache/`).

## Le shader du sol

- **Cinq matières** : litière, mousse, roche, galets, limon. Une matière dont le poids est sous 0,02 n'est pas lue.
- **Matières par lieu** (`ground_kit` de `place.gd`, 23/12) : le lieu choisit la couche, l'échelle et la teinte qui jouent « litière » et « limon ». `red_pit` : gravier et terre craquelée au lieu du tapis de feuilles ; `chimneys` : gravier noir à deux échelles ; `white_lagoon` et `silent_ring` : terre craquelée. Les six autres gardent litière et limon. Le détail fin (moins de 8 m) lit toujours le limon : les fentes de la terre craquelée se dessinaient sur les cailloux. Mémoire vidéo : une couche de plus vaut environ 11 Mo (deux tableaux 1024², mips compris), donc 11 Mo pour `white_lagoon` et `silent_ring`, 21 Mo pour `red_pit` et `chimneys`, rien ailleurs.
- **Bancs de terre** (`band` de `place.gd`, `bank_at`) : sur `red_pit`, la terre craquelée coupe le gravier par bancs, de quelques mètres à vingt, avec sa propre teinte ; elle reste loin de la couleur de danger (écart de couleur médian 62, minimum courant 35, contre 26 avant). Un vecteur à 1 : aucun banc, aucun coût.
- **Variation à trois échelles** (23/12) : 200 m et 20 m calculées au sommet (`macro`), un à deux mètres par `blot`. Elles changent la teinte, la clarté **et la rugosité**, et déplacent les limites (terre nue dans la mousse, roche qui affleure). Aucune lecture de texture en plus.
- **Au loin** (`far_pair`, 23/12) : deux prises de la même matière, tournées et décalées au hasard, dont l'indice suit un bruit lent, départagées par la hauteur (technique publique d'Inigo Quilez). Elles remplacent deux grilles fixes de 1,6 et 4,4 m, qui tissaient un tapis en rangées vu de haut : pic de répétition 0,27 à 0,08 (autocorrélation, `low_streets`, `raccords/crop_grille.png`). Même nombre de lectures ; le motif de 47 m vient maintenant de la carte cuite (une lecture de moins). Rochers au-delà de 30 à 42 m : 4 lectures par axe au lieu de 2.
- **Hexagones** près de la caméra : pleins jusqu'à 34 m, fondus jusqu'à 48 m. Trois prises tournées et décalées, rangées par poids ; une prise battue au mélange par hauteur ne lit pas sa normale (− 0,54 ms de prépasse en « élevé », image indiscernable). Les matières discrètes (poids faible face à la dominante) s'en passent.
- **Roche en pente** : vue de dessus fondue avec deux vues de côté, sans bascule.
- **Grain** sous 3 m pour les petites créatures (`fine_grain`).
- **Zones de teinte et plaques d'échelle** : lues dans une carte cuite ([passes-et-ordre-de-dessin.md](passes-et-ordre-de-dessin.md)).
- **Croûte de sel** (`site_crust`) : bourrelets par grandes plaques, de largeur inégale et en vrai relief (la pente entre dans la normale), bosses de 5 à 25 cm, grain, quelques fentes sombres, par endroits des zones lisses ; tout ce qui est fin s'efface entre 9 et 38 m, sinon la plaine se couvrait de points ; une frange blanche au pied des pierres (`solid.gdshader`).
- Par-dessus : bande mouillée, empreintes, pluie et flaques, neige et givre.
- Le sol lointain (`far_ground`) n'utilise que des teintes et quelques lectures de bruit.

`solid.gdshader` utilise le mélange par hauteur entre ses trois axes et, depuis le lot 4-6, le pavage par hexagones (voir ci-dessous).

## Sols du monde ouvert (spec 017, règle 9)

État au 25/12/2026 : **étape 1**, plages et rives, et **étape 2a**, un sol par biome. Restent l'eau des marais et la berge des lacs (2b), et les transitions larges (3). Rien de ceci ne touche la rive ni ses dix lieux.

**Chaîne.** `world/soil_maps.gd` tire des champs de la carte (`PlanetMap.overview` 0, 1, 2) cinq images d'une valeur par case de 48 m, calculées une fois au chargement. Le shader les lit au sommet, sauf dans les passes d'ombre (`IN_SHADOW_PASS`), par B-spline cubique (ni case ni losange), à la place vraie dans la carte (`open_home`, est-ouest enroulé). Le reste se joue au pixel, avec un bruit à trois échelles (30 m, 4 m, 0,5 m). Aucun identifiant de biome n'arrive au shader.

| Carte | Canaux |
|---|---|
| `coast_map` | part de plage, part de galets, part de vase, voisinage de la mer |
| `sand_map` | couleur du sable sec (réflectance linéaire), part de feu (volcan) |
| `lawn_map` | herbe : part couverte, taille, sécheresse, bois ou roseaux |
| `earth_map` | couleur de la terre nue, à sec ; mousse (positif) ou lichen (négatif) |
| `cloak_map` | ce qui couvre la terre : litière, chaume, pierres ; part de sable dans la terre |

- **Plage** dans les anses douces ; **côte nue** (roche et galets, frange de 50 cm) aux caps raides ou durs.
- **Galets** : roche dure, pente, froid. **Vase** : part de marais alentour, sur rivage plat. **Sable noir** : à moins d'un demi-kilomètre d'un volcan.
- Sur la plage (`open_beach`) : le haut varie de 1 à 5 m au-dessus de la mer ; les galets montent en crête et sèment des pierres éparses dans le sable ; la laisse (chaume teinté en algues séchées) serpente vers le milieu, à moins de 77 m de la mer ; le sable reste sombre et humide sous elle (`open_damp`), lustré au ras de l'eau (bande mouillée d'avant).
- **Graine 1** : 78 % des cases de côte ont une plage, 53 % des galets dominants, 17 % de la vase, 8 % du sable noir.

**Les rôles ne changent pas** : 0 litière, chaume et laisse, 1 mousse ou lichen, 2 roche, 3 galets ou gravier, 4 terre, limon, sable ou vase (le moteur de traces lit `part[4]`). `open_country` puis `open_weights` changent leurs poids, `open_layers` choisit la couche des rôles 0 (feuilles 0, chaume et laisse 12), 3 (galets 3, gravier anguleux 10) et 4 (sable 11, terre et vase 4), qui se mêlent en mouchetures sur la transition ; `open_dye` les teinte : grain de la couche divisé par sa moyenne, multiplié par la couleur que donne la carte. De loin il ne reste que cette couleur : la teinte lointaine suit la matière proche.

**Dans `terrain_body.gdshaderinc`**, quatre petits blocs `#ifdef OPEN_WORLD` : poids avant la lecture des matières, teintes après, couche du grain de près, teinte du pré au loin. `RELIEF_DEPTH` a deux valeurs de plus (sable, 12 mm ; chaume, 7 mm).

| Pour régler | Où |
|---|---|
| Couleur des sables | `COLD_SAND`, `MILD_SAND`, `WARM_SAND`, `BLACK_SAND` dans `soil_maps.gd` |
| Part de plages, de galets, de vase | `beach`, `stony`, `mud` à la fin du même calcul |
| Hauteur de plage, crête de galets, laisse | `open_beach` (et son double dans `soil.gd`) |
| Humidité sous la laisse | `open_damp` |
| Couleur des galets, de la vase, de la laisse | `open_dye` |
| Terre, mousse ou lichen d'un biome | `EARTH` dans `soil_maps.gd`, une ligne par biome |
| Litière, chaume, pierres, sable d'un biome | `CLOAK`, au même endroit |
| Couleur du chaume, du lichen, des pierres | `open_dye` |
| Grain du sable | matière 11 de `glsl_textures.gd` |

**Calculs partagés** (26/12, même image) : la teinte lointaine du pré reprend le bruit des plaques roussies déjà calculé pour `toned` (`open_burnt`, gardé avant que la plage ne l'efface) ; le couvert des arbres est lu une fois par pixel (`open_under`) pour l'herbe et pour la litière, par `open_meadow` ; `meadow` reste la forme de l'herbe ; `open_dye` ne teinte que les matières présentes dans le mélange.

**Repères réels** (vignettes regardées sur Wikimedia Commons, recherches « sand and shingle beach » et « black sand beach iceland », aucune copiée) : le sable est en bas, les galets en haut et en langues ; des pierres isolées en avant de la crête ; le sable mouillé deux fois plus sombre que le sec et presque miroir au ras de l'eau ; une plage de basalte est gris-brun à sec, noire mouillée ; la limite avec l'herbe est en plaques.

### Un sol par biome (étape 2a)

`EARTH` et `CLOAK` (`soil_maps.gd`), une ligne par biome, fondues sur quelques cases : aucun code de biome n'arrive au shader. `open_country` en tire les poids, avec le bruit à trois échelles.

- **Litière** : sous les arbres seulement (`canopy_map`, la carte du couvert, jusqu'à 66 à 86 m ; au-delà, la moyenne du pays).
- **Chaume** (couche 12, calculée : tiges mortes couchées) : prairie, savane, maquis, littoral, un peu au marais et en toundra ; plus dru au pied de l'herbe.
- **Terre nue** : ce que litière et chaume laissent. Brune en prairie, ocre en savane, claire au maquis, noire au marais, sable au désert, cendre près d'un volcan, neige tassée sur la glace.
- **Pierres** : gravier anguleux du désert (reg, plus sombre que le sable), du maquis (pâle), de la toundra et des volcans.
- **Mousse** : taïga (en tapis, même entre les arbres), forêts, un peu au marais ; plus aucune sous l'herbe des pays secs. **Lichen** : la toundra, croûtes pâles, taches rousses et vert sombre.
- **Au loin** : chaque matière tend vers la couleur que donne la carte, et entre les brins trop fins pour l'écran le sol prend la teinte du pré dès 6 m.

**Repères réels** (vignettes regardées sur Wikimedia Commons, aucune copiée ; recherches « desert pavement », « tundra lichen ground », « garrigue landscape », « tallgrass prairie grass », « savanna dry grass », « red soil savanna », « rainforest floor soil ») : un reg est un pavage serré de pierres vernies, plus sombres que le sable entre elles ; la garrigue montre des dalles et cailloux gris pâle sur une terre ocre, herbe rase entre les buissons ; la terre de savane est rouge orangé, l'herbe paille par-dessus ; la toundra est une lande brune semée de pierres sombres ; la grande prairie est blonde et rousse, en touffes vertes au pied ; le sol de jungle est noir et brun, feuilles éparses. Marais, taïga, volcan et glace sont réglés sans photo regardée.

**Vus en jeu** : prairie, savane, désert, toundra, marais, forêt, haut de plage. **À voir et à régler (2a-bis)** : maquis, taïga, glace, forêt humide, clairière, volcan, littoral.

### Herbe (étape 1 bis)

`lawn_map` : part couverte, taille (1 : le pré de la rive), sécheresse, bois (positif) ou roseaux (négatif). Se règle dans `LAWN`, `soil_maps.gd`, une ligne par biome. `meadow()` (`open_ground.gdshaderinc`) donne la part d'herbe au sol, à l'herbe et à `soil.gd` (`_lawn`) : `soil_proof.gd` compare le shader et `soil.gd`. Le reste est dans [herbe-tuiles.md](../systemes/herbe-tuiles.md).

### Type de sol sous un point

`world/soil.gd`, posé sur le sol du monde ouvert (`ground.soil`), ou `Soil.new(ground)` sur la rive.

- `kind_at(at: Vector2) -> int` : le sol dominant ; `weights_at(at: Vector2) -> PackedFloat32Array` : la part de chacun, rangée par identifiant, de somme 1. `at` : repère de Godot (x, z).
- `Soil.name_of(kind)` et `Soil.step_sound(kind)` : son nom, et celui de `trail.gd::matter_on` pour les sons de pas.

| Id | Nom | Son de pas | Id | Nom | Son de pas |
|---|---|---|---|---|---|
| 0 | `none` (sous l'eau) | eau | 8 | `litter` | herbe |
| 1 | `dry_sand` | sable | 9 | `bare_earth` | herbe |
| 2 | `wet_sand` | sable | 10 | `grass` | herbe |
| 3 | `mud` | vase | 11 | `cracked_earth` | pierre |
| 4 | `pebbles` | galets | 12 | `ash` | cendre |
| 5 | `gravel` | galets | 13 | `snow` | neige |
| 6 | `rock` | pierre | 14 | `ice` | pierre |
| 7 | `moss` | mousse | 15 | `wrack` (laisse) | herbe |
| 16 | `thatch` (chaume) | herbe | 17 | `lichen` | mousse |

Les identifiants sont stables : on ajoute à la fin, on ne renumérote jamais. `cracked_earth` et `ice` ont leur place mais ne sont pas encore rendus ; `snow` est la neige tassée du pays de glace, celle de la météo se lit par `trail.gd` (`_snow_at`).

`soil.gd` refait les poids du shader avec les mêmes constantes. **Contrôle** : `godot --path godot --resolution 200x120 --script res://world/soil_proof.gd` fait tourner le vrai texte du shader sur 4 096 points et compare ; rend `SOIL: PASS`. À relancer après tout changement de poids, dans le shader ou dans `soil.gd`.

**Limites.** C'est du calcul flottant côté Godot : si une règle de jeu s'en sert un jour, il faudra le porter en Rust. Les poids sont ceux du profil « élevé » : en « ultra », le shader ajoute des plaques nues que `soil.gd` ignore. Le mélange par hauteur, lui, n'est pas refait : un galet isolé dans le sable rend « sable ».

## Teintes du lieu sur le sol (23/12/2026)

`Place.bind` pose sur une matière les teintes de `place.gd` (`soil`, `stone`, `moss`, `silt`, pré, croûte de sel, givre, cendre). Les rochers, l'herbe et l'eau les recevaient, **pas le sol** : de `017dd5e` au 23/12, les dix lieux avaient le même sol brun-olive, des rochers teintés posés dessus sans lien, et ni croûte de sel ni cendre. `ground.gd` (`_material`) les pose maintenant sur le sol proche et lointain.

Palettes jamais vues sur le sol, donc retouchées : `red_pit` (litière trop orange, proche de la couleur du danger), `chimneys` et `silent_ring` (sol sous 0,03 d'albédo, illisible ; basalte réel 0,06 à 0,08), cendre de `chimneys` 0,55 à 0,35.

**Règle** : une matière de sol neuve passe par `ground.bind()` ou `Place.bind()`, sinon elle perd le lieu sans erreur.

## Pentes, pierres, détail (lot « textures 4 à 6 », 22/12/2026)

- **Pentes du sol** : les cinq matières (plus seulement la roche) passent de la vue de dessus aux deux vues de côté entre les pentes 0,55 et 1,05 (`sample_slope`). La pente est la plus raide de celle de la carte et de celle du triangle dessiné, moins 0,15. Les bruits fins (touffes de mousse, taches) et les teintes du sol lointain suivent les mêmes vues.
- **Tenue des matières sur la pente** (22/12 au soir, `terrain.gdshader`, d'après `docs/references/science-du-monde.md` §1.1) : la bascule entre vue de dessus et vues de côté est resserrée aux pentes 0,70 à 0,96 (35° à 44°) ; deux vues fondues à parts égales donnaient une matière baveuse. Litière, galets et limon s'effacent entre les pentes 0,45 et 0,75 (24° à 37°, sauf sous l'eau), la roche prend leur place et domine dès 30° ; la mousse tient jusqu'à 0,85–1,25 (40° à 51°). Un bruit décale la limite de quelques degrés. Le sol lointain passe à la roche entre 0,50 et 0,85. Aucune lecture de texture en plus. Paires : `out/essaim/dir-monde/sol-soir/paires/`. **Limite** : la berge en pente douce vue à 50 cm reste floue ; aucune variante (sans relief, sans hexagones, sans taches) ne la rend nette : c'est la définition des matières (1024² pour 1,6 m), à traiter par des scans 2K (`docs/references/terrain-photorealiste.md`, étape 7).
- **Albédos et bord d'eau** (22/12 au soir) : albédos mesurés à l'écran contre des cartes de gris (0,09 à 0,72) : roche 0,12, berge 0,11, mousse 0,06 sans bleu, neige 0,70 (`SNOW_TINT`, inchangée). La mousse du sol est éclaircie (×1,45) et désaturée (18 %) pour approcher 0,10, valeur d'une végétation verte dans le visible. Bande mouillée au-dessus de l'eau portée à 10–55 cm ; l'assombrissement dépend de la porosité (limon et litière ×0,40, roche ×0,74) et la teinte mouillée se sature. Aucune lecture en plus. Paires : `out/essaim/dir-monde/sol-soir/paires/mousse-albedo.png`, `bord-mouille.png`. **Limites** : gain discret ; brins d'herbe (`grass.gdshader`) et teinte lointaine du pré non recalés sur la même mesure ; neige fraîche encore à 0,70 au lieu de 0,85.
- **Pierres** : pavage par hexagones jusqu'à 30 m, fondu à 42 m (mousse : 10 à 16 m), sauf l'écorce (couche 7, à fil). Un axe de poids inférieur à 0,03 n'est pas lu. Coupé par `hex_tiling`.
- **Mousse** : mélange avec sa teinte moyenne ramené de 0,55 à 0,2, sol et pierres ; bosses un peu plus fortes.
- **Terre au pied des pierres** : projetée sur trois axes (à plat, elle filait sur les flancs).
- **Détail de près** (sol) : une couche fine de normales et de hauteur sous 8 m, fondue avec la distance, coupée par `hex_tiling`.
- **Variation** : taches sèches ou sombres de un à deux mètres sur le sol, plaques de teinte sur les pierres (bruit seul, aucune lecture de texture).
- **Frontières d'hexagones** : la grille est tordue par un bruit, pour les matières à hauteur plate (mousse). Les taches à bords droits du sol nu de près restent visibles : leur cause n'est pas trouvée.

Lectures de texture ajoutées par pixel (estimation, non mesurée) : pierre proche, +6 à +12 pour le corps et autant pour la mousse ; sol proche, +2 sous 8 m ; sol en pente de plus de 29 degrés, une à deux vues de plus par matière (6 lectures chacune avec hexagones) ; sol lointain, +1 à plat, jusqu'à +5 en pente.

Capture : `out/essaim/dir-monde/textures2/tmp/run.sh <dossier> <heure> <vues> [debug]` (script jetable, hors dépôt) ; paires `out/essaim/dir-monde/textures2/paire-*.png`.

**Sol « étiré » au premier plan des versants : cause mesurée (22/12/2026, lieu `brine`).** C'est la vue rasante : la face est vue à 13 degrés, sa matière se tasse 4 à 8 fois en travers du regard et se lit en traînées.
Preuve : `out/essaim/dir-monde/etire/preuve-rasance.png` (haut : en biais ; bas : le même point de face, sans aucune traînée ; colonne 2 : étirement des projections, de 1 à 2 ; colonne 3 : tassement par la vue, jusqu'à 8 et plus).
Écartés (`preuve-projections.png`, `diag/`) : seuils de projection, hexagones (traînées présentes sans eux et sur une lecture unique du dessus), carte des matières, densité de texels. L'anisotropie 4x, 16x ou coupée change peu la bande. FSR2 à 0,67 ne l'enlève pas ; en mouvement, non essayé.
Aucun shader modifié. Suite possible : relief vrai du sol de près (parallaxe avec occlusion) ; `anisotropic_filtering_level` à 16x dans le projet (défaut actuel 4x, gain faible ici).
Diagnostic : `out/essaim/dir-monde/etire/tmp/run.sh <dossier> <lieu> [vues] [modes]` (jetable ; les modes remplacent le shader en mémoire).

## Lancer et capturer

Depuis la scène d'essai du paysage (PowerShell) :

```powershell
& "T:\tools\godot\4.8\Godot_v4.8-stable_win64_console.exe" --path T:\propagule\godot res://scenes/landscape_proof.tscn -- --quality=2 --shots=T:\propagule\out\textures --only=troisieme-personne,riviere,sous-bois
```

La scène prend ses captures dans le dossier donné puis quitte. Le log affiche `LANDSCAPE: textures N ms`. Une fenêtre est obligatoire : sans carte de calcul (`--headless`), rien n'est dessiné. `--site=<id>` change de lieu.

Planche avant/après de la direction : `out/essaim/dir-monde/textures/planche-avant-apres.png`.

## Régler

| Réglage | Où | Effet |
|---|---|---|
| `hex_tiling` | clé de `PROFILES` / `OPTIONS` ([réglages vidéo](reglages-video-du-paysage.md)), uniform du sol | pavage par hexagones ; coupé en « bas » |
| `ground_kit` | clé de `place.gd` : `{"litter": [couche, lectures par mètre, teinte], "silt": […]}` | matières propres au lieu |
| `band` | clé de `place.gd`, vecteur 3 | teinte des bancs de terre ; 1, 1, 1 : aucun |
| `fine_grain` | uniform du sol, posé selon la taille de la créature | grain au ras du sol |
| `print_depth` | uniform du sol, posé selon la taille | profondeur des empreintes |
| `HEX_GRID` (1,8) | constante de `tiling.gdshaderinc` | taille des hexagones |
| `layer`, `tiles`, `moss`, `stains`, `relief`, `bury`, `facets`, `tint` | uniforms de `solid.gdshader` | matière, échelle, mousse, coulures, relief, terre au pied |

## Limites connues

- Lot du 23/12 : la croûte de sel garde de près un grain de peau d'orange et des traits trop dessinés ; les cailloux du gravier ont presque tous le même calibre ; la mousse de `low_streets` fait encore des ronds.
- Selon la direction, le sol nu d'herbe rase reste un tapis vert mou, et la mousse garde un grain de tissu.
- Pas encore fait : matières complètes pour sel, glace, neige ; parallaxe.
- Non vérifié : que les scans raccordent bien sur leurs bords (supposé dans l'étude).
- **Bruit du sol et du sel** : lu dans le volume de tirages de `remains.gd` (`dice`, fonctions `roll` et `roll_flat` de `terrain.gdshader`), quatre bruits par lecture. La première version (`9f08909`) calculait tout et coûtait +2,75 ms à 2 m sur `white_lagoon`. Au-delà de 34 m en « ultra » et de 15 m ailleurs, fentes et bosses du sel ne sont plus calculées. Le corps du shader est dans `terrain_body.gdshaderinc` ; `terrain_salt.gdshader` y ajoute la croûte (`SALT_CRUST`) pour les lieux dont `crust` dépasse 0, choisi dans `ground.gd` : un `if` sur un uniforme ne suffisait pas, le bloc coûtait 0,77 ms à un lieu sans sel. `rich_ground` (« ultra » seulement) ajoute aussi en matière les plaques nues, les bancs et les affleurements ; ailleurs, seules leurs teintes restent. Un nouveau motif du sol passe par `roll_flat`, pas par `tone_noise`.
- **Coût non mesuré.** Les chiffres de l'étude sont des estimations.
- Vérification : `VERIFY: PASS` sur l'état commité `f72e8d6`, d'après le tableau de la direction (`verify-commit.sh`) ; il ne juge ni l'image ni le coût.

## Sources et licences

| Source | Licence | Usage |
|---|---|---|
| Poly Haven (matières et atlas de plantes) | CC0 | scans `mat_*`, `leaf_0`, `leaf_3`, `leaf_5` |
| ambientCG (LeafSet014, 016, 017, 024) | CC0 | `leaf_1`, `leaf_2`, `leaf_4` |
| [mmikk/hextile-demo](https://github.com/mmikk/hextile-demo) (Mikkelsen, JCGT 2022) | MIT | pavage par hexagones, réécrit d'après l'article |

Détail dans [THIRD_PARTY.md](../../THIRD_PARTY.md). Étude d'origine : [references/textures.md](../references/textures.md) (ses numéros de ligne datent d'avant le lot).

Relief vrai de près (22/12) : parallaxe à occlusion dans `terrain.gdshader` (hauteur alpha des deux matières dominantes, mêmes hexagones : `relief_at` dans `tiling.gdshaderinc`), pleine sous 6 m × taille, nulle au-delà de 15 m ; uniform/clé `ground_relief` (élevé, ultra ; banc `--off=ground_relief`), profondeurs `RELIEF_DEPTH`.
Captures avant/après : `out/essaim/dir-monde/relief/paires/` (script `relief/tmp/run.sh <dossier> <site> <vues>`).
Limites : pas d'auto-ombre portée vers le soleil (il faudrait toucher `surface_light.gdshaderinc`), coulures légères sur les flancs raides des bosses, glissement en mouvement et coût en images/s non vérifiés.

## Glace : bleue seulement en épaisseur (22/12 au soir)

`landscape/shaders/ice.gdshader` (nouveau), `matter.gd` (`ice()` rend un `ShaderMaterial`, bruit 512² fabriqué une fois), `shelter.gd` (uniforme `foot`), `features.gd` (teintes du front par exp(−k·L)). D'après `docs/references/science-du-monde.md` §4.2 : la glace absorbe le rouge (0,28 /m), peu le vert (0,052 /m), presque pas le bleu (0,005 /m). La surface exposée est blanc-gris, mate, salie vers le bas ; le bleu n'apparaît que là où la lumière traverse de l'épaisseur : envers de la voûte, tranches, encoche du pied, creux, fentes. Pas de transparence ni de passe en plus ; environ 6 lectures par pixel de glace, comme avant ; temps d'image non mesuré. Planche : `out/essaim/dir-monde/glace-bleue/paire-glace.png`. **Limites** : encoche du pied un peu turquoise, petits blocs mouchetés, intérieur de la voûte très sombre, front du fond encore facetté et rayé.

## Roche nue des versants : coulures, patine, mousse des creux (22/12, second chantier du soir)

Depuis le lot des 30°, la roche des versants était une grande surface sombre et uniforme. Dans `terrain.gdshader`, juste après les taches d'un à deux mètres, un bloc ne s'applique qu'à la roche nue (`bare` = part de roche × `crag`) :

- **Coulures d'eau** : traînées sombres et un peu lustrées (rugosité − 0,30), fines en travers et longues dans le sens de la chute, qui ne partent que de certaines zones (`source`). Deux champs fixes (chute selon z, chute selon x) mélangés en valeur par `facing` ; mélanger les coordonnées dessinait des anneaux de niveau.
- **Patine** : plaques claires et chaudes (jusqu'à × 1,34) contre plaques froides (× 0,94).
- **Mousse des creux** : là où la hauteur de la texture de roche est basse (`skins[2].h`), par plaques humides, jusqu'à ~50° ; aucune matière meuble.

Coût : une quinzaine de bruits calculés par pixel de roche nue, aucune lecture de texture ; non mesuré en temps d'image. Régler : seuils de `seep` (densité des coulures), bornes de `patina`, seuils de `cup` et `damp_patch` (mousse).

Le grain de détail de près s'efface là où la projection bascule du dessus au côté (`steep` = 0,5) : la bascule est un saut net.

**L'arc net en bas à droite de `brine-versant.png` n'est pas une tache** : c'est la silhouette d'une bosse du relief devant le sol qui la suit, en segments droits (arêtes du maillage). Preuve : `out/essaim/dir-monde/sol-soir/tmp/arc4.png`. Il faudrait un maillage de terrain plus fin de près ; non fait.

Paires : `out/essaim/dir-monde/sol-soir/paires/versant-vivant.png`, `travers-vivant.png`. Gain modeste au crépuscule ; à revoir en plein jour.

## Front du glacier du fond : plus de pans en accordéon (22/12, second chantier du soir)

Dans `features.gd`, la langue de glace du fond n'est plus faite de piliers droits à une normale par face : paroi bombée à épaule ronde, déplacée par un bruit à plusieurs échelles, fentes étroites et sombres, séracs au sommet, normales lissées. Sa matière est un shader intégré au fichier (`FRACTURED_ICE` : blocs et fissures par pixel, deux bruits 3D, aucune texture, `cull_disabled`) ; `ice.gdshader` n'est pas touché. Environ 8 700 → 17 136 triangles, construits une fois au chargement. Temps d'image non mesuré.

Limites : de près la glace fait un peu cire drapée plutôt que cassante ; pied de la paroi brunâtre ; les pics rocheux voisins (`_valley_side`) restent facettés. Paire : `out/essaim/dir-monde/glace-bleue/paire-front.png` ; vue `front-pres` ajoutée au banc de la glace.

## Litière posée sur le sol (22/12, second chantier du soir)

Les feuilles mortes en petits maillages planaient au-dessus des berges en pente (`brine`, vue « bord ») : `shaders/prop.gdshader` posait chaque touffe sur un plan pris en son centre, et `litter_forms.gd` (`leaves`) empilait les feuilles de 8 à 30 mm. Litière, brindilles et mousse suivent maintenant le terrain sommet par sommet (3 lectures de texture de plus par sommet, étage des sommets seulement), feuilles à 2–8 mm, moins courbées. Coût non mesuré. Limite : les feuilles, plates et nettes, tranchent encore sur le sol. Paire : `out/essaim/dir-monde/sol-soir/paires/feuilles-posees.png`.
