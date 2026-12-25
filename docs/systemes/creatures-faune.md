# La faune tirée d'une graine

État au 22/12/2026 : Rust écrit et testé (lot R3, non jugé), pont `FaunaSim` fait. `godot/shore/shore_cast.gd` appelle `FaunaSim.hunter_body` quand la donne est tirée ; les corps du lot R3 n'ont pas encore été vus dans Godot (DLL à refaire). Entrée : [creatures.md](creatures.md). Règles du tirage : [la-donne.md](la-donne.md).

## Ce que ça fait

Même graine, mêmes octets. Le code produit une recette de chasseur, une recette d'espèce et une robe.

Code : `crates/creature_mesh/src/fauna.rs`.

| Fonction | Entrée | Sortie |
|---|---|---|
| `hunter_body(kind, seed, sprint_min, sprint_max)` | genre, graine, bornes de pointe en mm/s | recette |
| `species_body(&SpeciesTraits, seed)` | taille, vitesse, défense, rythme, chair, lumière | recette |
| `hide(seed)` | graine | `Hide` : deux teintes, motif, réaction-diffusion, relief, duvet |
| `hunter_drawn`, `species_drawn` | idem | recette et nombre d'essais rejetés |

## La grammaire

Une esquisse (`Sketch::draw`) tire chaque trait à part.

| Trait | Choix |
|---|---|
| Tronc (dû à la graine) | goutte, dalle, perles, colonne dressée, arche, joug |
| Pattes | paires d'appui, six ports (zigzag, pilier, échasse, arqué, bas, coudé), pied |
| Autres membres | voile, rame, antenne |
| Avant du corps (dû à la graine) | dôme, pédoncules, trompe, bouclier, nu, mât, étoile |
| Queue | absente, courte, longue, en lame |
| Reste | régime, organes, muscles rapides |

Un seul trait est exagéré par espèce : pattes, voile, avant ou nombre.

### Le tour des graines

Le tronc, l'avant et le gréement ne sont pas tirés : ils tournent avec la graine (`turn`). Pour une espèce : 6 troncs, 7 avants, donc 42 graines avant de revoir le même couple. **Donner des graines qui se suivent aux espèces d'une même faune** : `species_body` ne connaît pas ses voisines, c'est la seule garantie d'écart. Des graines éparpillées peuvent retomber sur le même plan. Après 24 essais rejetés (`HELD`), tout se tire au hasard : l'écart n'est alors plus garanti.

### L'avant du corps (`Front`)

Formes dans `crates/creature_mesh/src/fronts.rs`, partagées avec les corps de départ ([creatures-recette.md](creatures-recette.md)).

Aucun n'a de museau : la bouche est dessous, sauf pour la trompe et l'étoile.

| Avant | Yeux | Bouche |
|---|---|---|
| Dôme | un seul grand, ou une grappe de 3, 5 ou 6 | dessous |
| Pédoncules | au bout de deux pédoncules courts, parfois un médian | dessous |
| Trompe | sur le tronc (aux flancs d'une colonne) | au bout de la trompe |
| Bouclier | 5, sur un croissant de chair | dessous |
| Nu | 3 ou 4 paires en rangée le long du tronc | sous le tronc |
| Mât | 3, autour d'un mât court | sous le tronc |
| Étoile | 2 paires en retrait | au milieu de 6 à 10 rayons charnus |

Côté maillage (`anatomy.rs`, `is_stubby`), une tête plus courte que 1,5 fois son rayon n'a ni mâchoire, ni arcades, ni narines. Les corps de départ du joueur suivent la même règle depuis le lot R4.

### Le gréement (`Rig`)

| Gréement | Voiles | Tronc, queue |
|---|---|---|
| Cape | une paire ronde au milieu | goutte courte, sans queue |
| Tandem | deux lames égales, une à chaque bout | perles, sans queue |
| Traîne | une paire qui file loin derrière | colonne, longue queue |
| Échelle | trois paires de lames | perles, sans queue |
| Flèche | une paire tout à l'arrière, long avant | goutte longue, queue courte |
| Crête | une paire dressée vers l'avant | arche, sans queue |

Aucun ne reprend le corps volant du joueur (grande paire devant, petite derrière, queue en lame).

## Le rejet

`TRIES` (32) essais au plus. Un essai est jeté si :

- il ressemble à un animal connu ou devient illisible (`familiar`) ;
- il ne tient pas debout, est `fragile`, s'écarte de plus de 20 % de la masse visée, ou ne va nulle part (`viable` : course ou nage) ;
- un chasseur ne remplit pas le trait de son genre.

Après 32 échecs, repli sur un plan sûr : le chasseur fixe de `families.rs` réglé au plus près des bornes, ou le chapelet pour une espèce.

## Les trois chasseurs

| Code | Genre | Trait exigé | Masse visée |
|---|---|---|---|
| 0 | Coureuse | au moins deux pattes, haute sur pattes | 37,7 kg |
| 1 | Affût | bas et large | 51,4 kg |
| 2 | Aplomb | des voiles, plane loin (finesse au moins 5), envergure 5,6 m au plus | 37 kg |

L'Aplomb ne bat pas des ailes à cette masse : il plane.

## Bornes de vitesse

L'effort des pattes est cherché par dichotomie pour mettre la pointe dans les bornes (`drive`). Des bornes qui débordent de la plage du genre (`HunterKind::pace`) y sont ramenées, larges d'au moins 1,5 m/s (`LEAST_WINDOW` ; 0,9 pour la Coureuse, `RUNNER_WINDOW`, qui ne doit pas dépasser 108 % de la pointe du joueur) : on obtient un corps tiré, dont la pointe n'est donc pas celle demandée.

| Genre | Plage, en m/s |
|---|---|
| Coureuse | 5 à 13 |
| Affût | 4,5 à 8,5 |
| Aplomb | 4,5 à 10 |

Côté Godot les bornes sont en m/s (`ShoreSim.speed_bounds`).

## La robe

`hide` tire un fond (ocre, vert, bleu, violet : teintes de 40 à 330° seulement, le rouge-orangé est réservé au danger), un motif qui tranche (taches, bandes, réseau), ses paramètres de réaction-diffusion, un relief et un duvet (35 %). `FaunaSim.hide` rend `base`, `accent`, `motif`, `relief`, `down`, et `pattern` à passer à `CreatureBody.grow_skin`.

L'allongement du motif (`axis_pm`) ne descend jamais sous 1 000.

## Planche de contrôle

```bash
cargo run --release -p creature_mesh --example fauna              # taux de rejet, couverture des motifs
cargo run --release -p creature_mesh --example fauna -- 1 <dossier>   # graines 1 à 8, un OBJ par corps
cargo run --release -p creature_mesh --example fauna -- planche 1 <dossier>   # 9 chasseurs, 6 espèces, le joueur volant
python scripts/render_obj.py <obj> <png> <titre>                  # image d'un OBJ
```

Planche du lot R3 : `out/essaim/dir-creatures/lot-r3/planche.png` (yeux en bleu). Le script qui assemble les images n'est pas dans le dépôt.

## Réglages

En tête de `fauna.rs` : `TRIES`, `HELD`, `LEAST_WINDOW`, `RUNNER_WINDOW`, `SKY_GIRTH`, `MASS_SWING_PC`, `GIRTH`, `WINGED_GIRTH`, `WINGED_MASS_G`, `LEAST_RUN`, `LEAST_SWIM`, `LEAST_SOAR_PM`, `WIDEST_SKY_MM`, `HUES`. Masses par genre : `HunterKind::mass_g`. Voiles : `Rig::pairs`. Têtes : `Face::draw`.

## Limites et reste à faire

- Une trompe sur une colonne se lit encore un peu comme un nez.
- Le bouclier, de profil, rappelle des oreilles tombantes ; le tandem vu de dessus, une libellule.
- Les pattes se ressemblent d'un corps à l'autre (mêmes pieds).
- Le tirage ne pose pas d'œil sur l'arrondi du bout de la tête ; la peau et la Trame le permettent depuis le lot R4.
- Robes jamais vues dans Godot. Marque rouge-orangé des chasseurs à poser côté peau.
- `species_body` n’est appelé que par un banc (`build_proof.gd`) : aucune espèce tirée sur la rive.

## Refaire vite un corps de la Trame

Un choix de bouche, d'yeux ou de régime ne change pas les segments, donc ni le maillage ni le motif. `grow(mesh, motif)` rend un corps sans visage (`Grown`), à garder ; `Grown::wear(recette.parts())` pose le visage, au bit près comme `dress`. Clé de cache : `recette.segments()` et le motif. Le motif se calcule sur 4 fils, au bit près comme sur un seul. Mesures : `cargo run --release -p creature_mesh --example preview`. Le pont ne s'en sert pas encore.

## Chasseuses fixes : une silhouette à elles (lot S1, 22/12 au soir)

Les trois corps fixes (`families::hunter`, `ambusher`, `plunger`) servent quand la Donne n'a pas tiré de corps (`ShoreCast.recipe` : corps tiré par `FaunaSim`, sinon corps fixe). Jusqu'ici la Coureuse était les échasses agrandies et l'Affût la dalle agrandie.

- **Coureuse** (`families.rs`, `dart`) : un trait horizontal. Bassin étroit, taille pincée, poitrail profond en avant, longue queue raide en balancier, mât dressé au-dessus des épaules. 40,7 kg, pointe 13,4 m/s (avant : 37,8 kg, 13,5 m/s).
- **Affût** (`boulder`) : un rocher. Dos en bosse, moignon de queue en lame, pattes courtes palmées, couronne de sept rayons relevée. 48,7 kg, 7,8 m/s à terre, 2,5 m/s dans l'eau (avant : 49,8 kg, 8,0 et 2,2).
- **Aplomb** (`sickle`) : une faux. Une seule paire de voiles longues et pointues, bréchet profond, longue queue en fouet à la place des voiles arrière. 38,7 kg, plane toujours (`Glide`), envergure 5,3 m (limite de la faune : 5,6 m ; avant : 36,9 kg, 5,2 m).

**Sans DLL** : la DLL posée ne connaît pas ces plans. Godot les lit dans `godot/creature/scripts/fixed_bodies.gd` (recettes encodées en hexadécimal), fichier écrit par `cargo run -p creature_mesh --example fixed_bodies -- godot/creature/scripts/fixed_bodies.gd` puis `gdformat`. À relancer après tout changement de ces plans. Quand la DLL sera refaite, pont et fichier donneront les mêmes octets ; on pourra alors supprimer le fichier et rendre `ShoreCast.recipe` à `CreatureBody`.

Limites : en partie normale les chasseurs sont tirés par la Donne, ces corps ne se voient donc que sans tirage ; jamais vus chasser sur la rive ; la simulation (`ShoreSim`, dans la DLL) garde les chiffres des anciens corps fixes. Planches : `out/essaim/dir-creatures/lot-s1/planche.png`, `planche-aplomb.png` (au sol et en vol).

## Les espèces du monde (spec 018, lot E2, 23/12)

**Pas branché dans le jeu** : aucun pont, aucun écran ne l'appelle. Règles de vie et de comportement : [especes-du-monde.md](especes-du-monde.md).

Code : `crates/creature_mesh/src/species.rs` et `habitat.rs`. En entiers ; mêmes entrées, mêmes octets ; rien n'est écrit à la main, sauf les plages.

| Fonction | Rôle |
|---|---|
| `species_from(seed, &traits, climate, level, &reference)` | une espèce : recette, robe, matière, faits visibles. Rend `None` pour 1 à 9 % des graines, selon le niveau et le corps du joueur : prendre une autre graine |
| `species(...)` | idem, en tirant aussi les traits (pour les planches) |
| `draw(world_seed, count, &reference)` | une faune entière, espèces comparées deux à deux |
| `Climate { habitat, fat, fur, limbs }` | le milieu (0 à 11, ordre de la spec 017 ; 12 : amphibie) et trois entiers de 0 à 3 |
| `Reference::of(&recipe)` | masse, menace, hauteur et carrure du joueur. **À figer et à sauvegarder avec l'espèce** (graine, traits, climat, niveau, référence) : sinon la faune change dès que le joueur change de corps |

- **Niveau** (−1, 0, +1) : présence, griffes, crochets, pointes, cuirasse ; une menace calculée sur le corps classe les trois niveaux. Les corps hors de leur bande sont écartés.
- **Présence** (`fauna::Presence`) : la taille qu'on voit. Hauteur : du sol au point haut du dos ou de la tête. Carrure : aire de profil de la chair. Ni voile, ni queue, ni pointe, ni antenne. L'échelle donne la carrure, les pattes donnent la hauteur, la masse suit. En % du joueur, bornes puis valeurs médianes sur 100 mondes :

| Niveau | Carrure | Hauteur | Masse |
|---|---|---|---|
| −1 | 25 à 60 (42) | 90 au plus (63) | 20 à 60 (31) |
| 0 | 95 à 130 (113) | 86 à 128, ou 71 et plus si la carrure atteint 116 (100) | 70 à 180 (149) |
| +1 | 185 et plus (256) | 132 et plus, ou 102 et plus si la carrure atteint 242 (152) | 250 à 800 (613) |

- **Corps du joueur** : ces hauteurs et ces masses sont celles de `fan_wing`. Les autres corps n'ont pas ses proportions : à carrure égale, `slab` pèse deux fois plus et fait 0,6 fois sa hauteur, `stilts` fait 1,7 fois sa hauteur. La carrure commande donc toujours ; le reste se mesure à un corps ordinaire de même carrure.
  - Masse : de la plus basse à la plus haute des deux bornes, celle du joueur et celle de ce corps ordinaire (`Reference::built_g`).
  - Hauteur : on essaie d'abord les bornes du tableau. Si la stature n'y entre pas, elle garde sa hauteur propre, à mi-chemin entre celle du joueur et celle d'un corps ordinaire (`Reference::stature_mm`).
  - Menace : même écart entre les niveaux, pris sur une menace corrigée de la densité (`Reference::met_menace`).
- **Os et voiles** : plus lourd, un corps a besoin de pieds, de cuisses et de voiles plus grands à proportion. `Sketch::strengthened` les agrandit au lieu de refuser la graine, et remet les pattes sous le poids.
- **Force** : une bête plus forte a la cuisse, la nuque et le poitrail épais ; une plus faible est gracile (`Fit::at_level`).
- **Palettes** (`habitat.rs`) : six à huit fonds par milieu, clairs et sombres. Forêt humide : que des fonds sombres. Le fond ne dépend que de la graine et du milieu : `draw` écarte une couleur prise avant de bâtir le corps.
- **Stature** (`fauna::Stature`) : le plan d'ensemble. Tronc, cou, appuis, port, tête et queue sont choisis ensemble, dans `Stature::frame` ; la graine varie à l'intérieur. Les rapports partent d'animaux réels, sans en suivre un. La tête est toujours détachée du tronc.

| Stature | Ce qu'on voit | Niveaux |
|---|---|---|
| `tall` | longues pattes, cou haut | 0, +1 |
| `massive` | tonneau sur 4 ou 6 piliers | 0, +1 |
| `biped` | deux pattes, corps en balance, queue | tous |
| `wader` | petit corps perché sur deux pattes fines | −1 |
| `withers` | dos en pente, avant haut | tous |
| `rump` | dos en pente, croupe haute | tous |
| `hump` | bosse sur les épaules, tête basse | tous |
| `long` | long tronc au ras du sol | −1, 0 |
| `reared` | arrière posé, avant dressé | tous |
| `armoured` | dôme cuirassé, pattes courtes | tous |
| `crown` | colonne sur 8 ou 10 pattes | −1, +1 |
| `sprawled` | pattes écartées | −1, 0 |
| `winged` | voiles | tous |

- **Proportions** (`Frame::vary`) : dans sa stature, chaque espèce a sa croupe, son ventre, son épaule, sa longueur de tronc et d'encolure, sa nuque, sa tête, l'épaisseur de ses cuisses devant et derrière, l'amincissement de la patte et la longueur du pied. La diversité vient de là d'abord. Une forte encolure va avec une lourde tête ; la chair tient à la cuisse, le bas de la patte est presque nu.
- **Trait franc** (`fauna::Quirk`) : une espèce sur deux environ, parmi ceux de sa stature (`Stature::quirks`) que son tronc et son avant laissent lire (`Quirk::suits`). Une masse ou une charpente du corps, née du dos, du cou ou des flancs, avec une raison ; jamais un objet posé dessus. Dans un paquet de vingt, trois espèces au plus portent le même (`MOST_KIN`).

| Trait | Ce qu'on voit | Raison |
|---|---|---|
| `plain` | rien de plus | |
| `sail` | une voile tout le long du dos, tendue par des épines, haute sur les épaules ou sur la croupe | chaleur, signal |
| `ballast` | une croupe lourde qui déborde derrière les pattes, sans queue | réserve, contrepoids |
| `saddle` | deux garrots, hanches et épaules, une selle creuse entre eux | leviers du cou et des reins |
| `stoop` | le cou sort sous la poitrine, les épaules surplombent la tête | broute au sol, nuque à l'abri |
| `hammer` | une tête large, un œil à chaque bout | vue de tous côtés |
| `crop` | un jabot, de la gorge au poitrail | réserve, signal |
| `rings` | un tronc en anneaux qui se recouvrent vers l'arrière | cuirasse souple |
| `crook` | cou en crosse, tête pendante | cueille sans bouger |

  Retirés le 25/12 (avis de Tom : trop irréels) : l'anse, la boule sur tige, la fourche, les flèches, le cou planté au milieu du dos. Ils se lisaient comme des objets collés. Pour la même raison, les poches (`Extra::Sacs`) gonflent le flanc au lieu du dos, un tronc en perles n'a qu'une taille légère, une trompe ne dépasse pas trois os.
- **Pattes** : la cuisse n'est jamais plus épaisse qu'un tiers de son os environ, et le pied suit la cuisse montrée. Au-delà, on voit une boule. Si la patte ne porte pas, la graine est refusée.
- **Yeux** (`gaze` dans `fauna.rs`) : une paire, parfois une seconde plus petite. Diamètre d'un sixième de la largeur de la tête au moins, sur la tête et non sur le tronc : la graisse ne les noie plus. Un chasseur regarde devant lui, une proie sur les côtés. Les yeux sur tige et sur mât gardent leur dessin.

- **Quotas** : `draw` distribue les statures par paquet de vingt et par niveau (`Stature::pool`). Toujours là : à −1 `winged`, `wader`, `long` ; à 0 `tall`, `massive`, `biped` ; à +1 les trois mêmes et `winged`. Le reste se tire sans remise. Donc au moins huit statures, deux hautes, deux massives, deux bipèdes ; au plus quatre bêtes à pattes écartées et trois à huit pattes ou plus. Une seule graine refait l'espèce : `Stature::of(graine, niveau)`. Passé la vingtième espèce, celle qui ne trouve pas sa place peut prendre une autre stature de son niveau.
- **Milieu** : la graine donne le plan (tronc, avant, port) ; `habitat.rs` borne volume, extrémités, pieds, duvet, matière et robe. Amphibie : pieds palmés, queue en lame aux muscles endurants, peau lisse, dos sombre et ventre clair.
- **Écart** : jamais deux fois le même couple tronc et avant dans une faune de vingt ; dans un même milieu, teintes à 40° ou clartés nettement différentes ; une espèce trop proche n'est jamais gardée. Entre milieux qui se touchent (`Habitat::is_near`), jamais le même port (nombre de pattes, dressé ou écarté, queue ou non) sous une robe voisine. Queue et trait franc pèsent ensemble 14 points dans `gap` (`TAIL_GAP`).
- **À quinze mètres** : le fond d'une égale ou d'une plus forte évite la teinte et la clarté de l'herbe en plein jour (`is_grassy`, plage mesurée sur une image de la rive). Une petite proie a le droit de s'y fondre. La clarté du soir et l'herbe sèche ne sont pas prises en compte.
- **Faits** (`Species::facts`) : la hauteur est celle de `Presence`, donc du dos ou de la tête, jamais d'une voile ou d'une pointe. Une cuirasse de moins de 3 mm n'est pas dite, ni les poches du flanc.
- **Peau dans Godot** : `Looks.species(espèce, échelle)` dans `skin_presets.gd`. `cover` choisit la famille de matière, les réglages fins viennent de la graine. Les couleurs de la robe passent telles quelles, sans `dyed`. Les yeux portés par un mât restent où la recette les met : le visage fabriqué d'`organs.gd` (boule et trois gros yeux) ne sert plus qu'aux corps fixes et aux chasseurs de la rive.

**Voir :** `cargo run --release -p creature_mesh --example species -- <graine> <dossier>` écrit les recettes et `species.json` ; puis `godot/locomotion/species_shot.tscn -- --fauna=<dossier> --out=<dossier> [--only=1,2] [--place=studio|shore]` les photographie (jeton des captures). Avec `--walk`, chacune passe de profil au pas puis à sa vitesse de croisière ; la ligne « SPECIES: walk » donne la glissade et l'écart entre pattes gauche et droite.

**Preuves :** `cargo test --release -p creature_mesh --test species` ; en debug, la suite est très lente.

**Limites**
- Faune de vingt : complète sur 100 graines face à `fan_wing`, et sur 12 graines face à chacun des quatre corps, brut ou à la taille d'une héritière. Faune de quarante-huit : une manquante sur deux mondes environ (6 pour 12 mondes, deux au plus par monde), en 1 à 2 s. `draw` n'a que 41 couples tronc et avant au plus, et la place se remplit.
- Une dressée (`reared`) rappelle encore un dinosaure à long cou.
- Traits francs : le contrôleur du corps tient sur 200 espèces (arrêt, marche, virage, course), sans os perdu ; pas encore vus en mouvement dans Godot.
- **Hauteur face à un corps hors norme.** Face à un corps très plat ou très perché, une stature ne peut pas toujours tenir à la fois la carrure et la hauteur du tableau : à niveau égal, face aux échasses, une longue devrait faire 1,4 m de haut pour 0,85 m² de profil. Part des espèces qui tiennent quand même les deux, sur 720 graines par case, à −1, 0, +1 : `fan_wing` 100, 100, 100 % ; `beads` 77, 68, 100 % ; `slab` 55, 41, 100 % ; `stilts` 100, 63, 88 %. Les autres gardent la carrure et la menace de leur niveau. Face à `slab`, une égale fait donc 0,9 à 2 fois sa hauteur (médiane 1,5) ; face à `stilts`, une plus forte peut être plus basse que lui (0,7 à 1,6 fois).
- Une haute de niveau 0 reste modeste : sa carrure et sa hauteur (128 % au plus) sont celles du niveau.
- Avants sages, trompes et bipèdes ordinaires sont écartés quand ils rappellent un animal connu (`Sketch::familiar`).
- D'une graine à l'autre, une espèce sur cinq environ a une proche de même plan.
- Graisse : un rayon de tronc, pas un tissu. Fourrure : une image, sans effet sur le froid. Largeur des pieds : sans effet sur la neige.
- Niveaux −2 et +2 : lot E5. Nageuses sans pattes : lot E9.
