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

## Les bâtis (spec 023, lot C1b, 25/12)

Les espèces du monde et les chasseurs de la rive se tirent sur des **bâtis** : des squelettes lus sur des animaux réels, de profil, puis écartés de leur modèle. Code : `crates/creature_mesh/src/fauna/breeds.rs` (les tables) et `fauna/frame.rs` (du bâti à la recette).

- Un bâti (`Breed`) donne la colonne, le cou, le crâne, la queue et ses paires de pattes, point par point (hauteur, avancée, rayon). L'unité est libre : le plus fort rayon du tronc sert de mesure.
- Une patte est un gabarit en millièmes de la hauteur de sa hanche : hanche, genou, talon, doigts, bout du pied. **Devant n'est jamais derrière** : omoplate oblique, humérus vers l'arrière, avant-bras presque vertical devant ; fémur vers l'avant, tibia vers l'arrière derrière. Gabarits : sabot, patte, pilier, fouisseur, ressort, oiseau, sauteur, rampant, crabe. Changer un angle change la longueur de la patte, donc la vitesse et le saut : `vitesses.csv` du relevé `examples/allure` (pont) les donne avant et après, face aux quatre corps du joueur.
- La patte s'allonge ou se raccourcit d'une pièce, angles gardés, pour toucher le sol (`Builder::settled`).
- `Frame::vary` change ensemble croupe, ventre, poitrail, encolure, tête, queue et pieds ; `Frame::shape` donne la conformation du tronc (tonneau, coffre profond, dos voûté).
- La tête est un crâne et un museau dont les proportions suivent le régime (`head_of`) : `wedge` brouteur, `snout` chien, `short` félin, `gnaw` rongeur, `broad` large, `taper` effilé. La chair de la tête se dessine ailleurs (`anatomy.rs`).
- Ajouter un bâti : une entrée dans `BREEDS`, sa stature, sa marche (dans `UPRIGHT` s'il se tient redressé, décision 325), et une planche regardée.

Photos lues, sans rien télécharger ni copier (pages `https://en.wikipedia.org/wiki/…`) :

| Page | Ce qu'on y a lu |
|---|---|
| `Greyhound`, `Cheetah` | coffre profond, taille creusée, pattes fines, petite tête ronde du guépard |
| `Guanaco` | patte aussi haute que le tronc est long, cou qui part du haut du poitrail |
| `Moose` | bosse au garrot, longues pattes, cou court, longue tête |
| `American_bison` | bosse sur les épaules, tête basse, arrière léger |
| `South_American_tapir` | dos voûté, trompe courte |
| `European_badger`, `Aardvark` | bas et large, tête en coin ; dos voûté, museau en tube, queue épaisse |
| `Nine-banded_armadillo` | dôme, pattes courtes, anneaux |
| `Red_kangaroo` | cuisse courte, jambe longue, pied immense, queue en appui |
| `Common_ostrich`, `Grey_heron` | corps horizontal, talon à mi-patte, cou mince |
| `Asian_water_monitor` | fémur et humérus presque à l'horizontale, longue queue |
| `Stoat` | long tronc, pattes très courtes |

L'antilope et le rhinocéros viennent de `mammals.rs`. Les bâtis de l'Affût (crocodile, crapaud, monstre de Gila) sont faits de mémoire, sans photo relue.

## L'ancienne grammaire

Elle ne sert plus qu'à `species_body`, qu'aucun écran n'appelle. Une esquisse (`Sketch::draw`) tire chaque trait à part.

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

Un chasseur trop lent ou trop rapide n'est plus rejeté : ses pattes et ses cuisses s'allongent ou se réduisent (`Sketch::hunter`), dans les bornes `STRETCHED` et `MUSCLED`. La Coureuse gagne surtout sur la longueur de patte. Après trois essais, le bâti change.

Après 32 échecs, repli sur un plan sûr : le chasseur fixe de `families.rs` réglé au plus près des bornes, ou le chapelet pour une espèce.

## Les trois chasseurs

| Code | Genre | Trait exigé | Masse visée | Bâtis (`breeds::hunting`) |
|---|---|---|---|---|
| 0 | Coureuse | haute sur pattes ; tous ses bâtis en ont quatre | 37,7 kg | `courser`, `hound`, `stalker`, `prowler` |
| 1 | Affût | bas et large | 51,4 kg | `lurker`, `gulper`, `creeper` (à lui seul) |
| 2 | Aplomb | des voiles, plane loin (finesse au moins 5), envergure 5,6 m au plus | 37 kg | `glider`, `soarer`, `pelican` |

Mêmes bâtis et même code que les espèces du monde (`Sketch::standing`), avec les têtes des mangeurs de chair : crâne, museau, deux yeux vers l'avant.

L'Aplomb ne bat pas des ailes à cette masse : il plane.

## Bornes de vitesse

L'effort des pattes est cherché par dichotomie pour mettre la pointe dans les bornes (`drive`). Des bornes qui débordent de la plage du genre (`HunterKind::pace`) y sont ramenées, larges d'au moins 1,5 m/s (`LEAST_WINDOW` ; 0,9 pour la Coureuse, `RUNNER_WINDOW`, qui ne doit pas dépasser 108 % de la pointe du joueur) : on obtient un corps tiré, dont la pointe n'est donc pas celle demandée.

| Genre | Plage, en m/s |
|---|---|
| Coureuse | 5 à 13 |
| Affût | 4,5 à 8,5 |
| Aplomb | 4,5 à 10 |

Côté Godot les bornes sont en m/s (`ShoreSim.speed_bounds`).

## La robe des chasseurs de la rive

`hide` tire un fond (ocre, vert, bleu, violet : teintes de 40 à 330° seulement, le rouge-orangé est réservé au danger), un motif de la même teinte à 10° près, plus sombre ou plus clair de 16 à 24 points (taches, bandes, réseau ; une seconde couleur coupait le corps en deux), ses paramètres de réaction-diffusion, un relief et un duvet (35 %). `FaunaSim.hide` rend `base`, `accent`, `motif`, `relief`, `down`, et `pattern` à passer à `CreatureBody.grow_skin`.

L'allongement du motif (`axis_pm`) ne descend jamais sous 1 000.

## La robe et l'œil d'une espèce (spec 045, règles 24 et 25, 31/12)

Quatre fichiers : `crates/creature_mesh/src/looks.rs` donne à chaque espèce sa **case**, `robe.rs` choisit dans cette case (teintes, motif, gorge, œil), `markings.rs` pose le motif sur le corps, les shaders peignent. Tout se tire en entiers ; la fiche gardée (`sheet.rs`) n'a pas changé de format : la graine de la robe (`hide.seed`) porte la case, `Robe::of(&espèce)` déduit le reste.

- **Case** (`Look`) : ce qu'on lit à cinquante mètres. Quatre motifs de loin (`Far` : uni, bandes, taches, manteau) par trois clartés (`Tier` : 30 à 64, 86 à 108, 130 et plus sur 255), donc au moins 22 points entre deux clartés. Deux cases différentes ne se confondent pas.
- **Tirage** : la case se tire avec des poids, jamais une table fermée. La niche pèse sur le motif (`motifs` : part de chair, vitesse, sous-bois ou découvert, froid, charogne), le milieu sur la clarté (`tiers` : clair sur la neige et le sable, sombre en forêt humide et sur la lave). Animaux et études : `docs/references/robes-et-raccords.md`, « La robe et la niche ».
- **Un tirage stable** (`ranked`) : chaque motif a son propre nombre, dû à la graine de l'espèce, pesé par son poids ; le premier gagne. Les clartés se tirent à part, avec un autre sel, et le `Plan` de même. Toucher une clarté ne change donc le motif de personne, et une voisine de plus ou de moins ne change que celles qui se disputaient sa case. Case prise : la clarté change d'abord, le motif seulement quand ses trois clartés sont prises.
- **Un pays, des robes toutes différentes** : `deal` donne les cases d'un monde entier dans l'ordre des numéros ; deux espèces qui partagent une province n'ont jamais la même tant qu'il reste une case libre autour d'elles. Quand les douze sont prises, `deal` donne la moins portée, jamais une seconde ceinture, et rend le nombre de paires confondues (`Dealt::doubles`), que le pont écrit au journal. Sur la vraie faune (200 vies par lieu de naissance, 103 556 espèces) : aucune. Le pont l'appelle à l'ouverture (`robes`, `godot_bridge/src/herds.rs`), avant tout corps : la robe ne dépend pas de l'ordre des rencontres.
- **Teintes** : un poil ou une plume va du noir au blanc par le brun, le bai, le roux, le fauve, le sable et le gris (`pelts`, par clarté et par milieu). Les gammes se tirent sur **tous les milieux où l'espèce vit** (`Lands`) : la gamme commune, ou la plus neutre s'ils se contredisent (`common_pelts`). Blanc et crème seulement si toutes ses provinces sont en glace ou en toundra ; ailleurs, une **marque** ou un ventre peut être clair (mouffette, blaireau, zèbre), jamais blanc : 190 de clarté au plus (`FAIR`) et un tiers du corps au plus, sauf des rayures. Le roux est un brun chaud, 39 % de saturation au plus. Un cuir nu est de la même gamme, délavée. Écailles, mucus et plaques gardent les teintes de `habitat.rs`, ramenées à une nuance (`muted` : 24 % de saturation pour une teinte chaude, 26 et 17 pour un vert et un bleu) ; aucun vert au désert, en savane, au maquis ni sur la lave (`is_dry`), et une peau claire tire vers le sable, jamais vers le rose. La case donne leur clarté.
- **Un motif se voit de flanc** (`growth`, `markings.rs`) : sa part du corps vu de côté tient entre 22 et 54 % (40 % pour une masse ou des taches), soit 18 à 39 % une fois les bords fondus ; l'essai refuse moins de 15 % et plus de 60 %. En dehors, toutes ses marques s'élargissent ou se resserrent d'autant ; l'espèce ne change pas de motif. Les bandes vont d'abord en travers du tronc, pattes et queue annelées ; la bande de flanc est l'exception.
- **Contre-ombre** : le dos s'assombrit (`back_pm`, uniforme `back_shade`), le ventre est plus clair que le fond. Elle est plus forte sur une robe unie et claire, qui se lisait sinon comme une planche posée dans l'herbe. Elle ne compte pas comme motif.
- **Motif** (`Plan`) : dans la case « bandes », rayures, traits clairs ou bande de flanc ; « taches » : taches, mouchetures, rosaces, plaques, ou un filet clair entre des plaques sombres (`Net`, peaux sans poil) ; « manteau » : dos sombre, ou dos clair de mouffette. Parts selon la niche et la clarté dans `shares`. Il lit le squelette : en travers du tronc, plus petit vers les bouts, rien au ventre, au dedans des pattes ni sur la face. Un élément vise quinze centimètres, deux pixels et demi à cinquante mètres ; sous neuf kilos, le plus souvent une seule masse. **Mouchetures** : gouttes et traits courts, de taille, de longueur et de sens inégaux, plus serrés sur le dos, en rangées le long du flanc comme un faon, rien sur la tête, la queue ni les pattes ; réservées aux proies de sous-bois et aux oiseaux. **Ceinture claire** : une seule bête par monde au plus, un lourd brouteur de forêt humide comme le tapir de Malaisie (`may_be_belted`, tenu par `deal`). Elle est rare : la plupart des mondes n'en ont pas ; un essai force ses conditions et prouve qu'elle sort. Écailles, mucus et carapaces : bandes, réticulé, dos sombre ou uni, jamais de semis. `Plan::Raw` (réaction-diffusion) ne reste que pour un motif choisi dans l'éditeur.
- **Taches semées sur l'ébauche** (`sow`, `markings.rs`) : le corps complet rebâtit son ébauche et lit les mêmes milieux, donc taches et rosaces ne sautent plus quand il la remplace. Le pas du motif est celui du corps complet aux deux finesses. Essai : `a_dot_stays_when_the_full_body_comes`. Reste : les rayures d'une petite bête peuvent encore changer de largeur à ce moment (plancher de sept arêtes). Mesuré le 01/01 sur 73 corps, machine chargée : même nombre de taches à 5 % près et même part du flanc qu'avant ; la robe passe de 37 à 99 ms en moyenne, sur un fil, pour une peau bâtie en 500 ms.
- **Signe franc** : une robe unie sur deux en porte un, jamais deux, jamais sur un motif : masque, face claire, queue annelée ou croupion clair (`sign`, selon la niche). Chez une bête à plumes, à écailles ou à mucus, c'est une fois sur deux une **couleur** : corne orangée, jaune, rouge sombre ou bleu, sur le bec et la face nue (`face_mask`) ou à la gorge (`flush_zone`), hors des teintes du danger et jamais sur du poil. Pas de caroncule, de croupe nue ni de bout de queue coloré : aucune pièce ne les porte.
- **Mesuré** (essais de `robe.rs`, 01/01, après la reprise) : sur 40 mondes de huit espèces d'un même pays, aucune paire confondue ; 173 bêtes à poil sur 274 (63 %) portent un motif net à cinquante mètres, et 923 sur 1 571 (59 %) tirées sans pays. Compté sur la couleur affichée (`lift` éclaircit les sombres ; l'ancien 68 % lisait la fiche), deux bêtes sur trois vivant dans deux milieux, charognards compris. Par milieu : désert 12 sur 16, volcan 13 sur 17, forêt humide 10 sur 15, marais 15 sur 21, toundra 22 sur 32, glace 20 sur 32, littoral 13 sur 21, prairie 14 sur 23, maquis 13 sur 22, savane 11 sur 19, taïga 18 sur 31, **forêt tempérée 12 sur 25**, seule sous la moitié. Deux mondes sur 40 ont moins d'une bête à poil sur deux avec un motif net. Parts sur 4 800 espèces (600 mondes) : uni 29 %, dos clair ou sombre (`Saddle`) 14 %, rayures 13 %, taches 9,4 %, bande de flanc 9 %, manteau sombre (`Cape`) 8 %, rosaces 5,6 %, plaques 4,6 %, traits 3,4 %, mouchetures 2,6 %, filet 1,8 %. L'essai refuse qu'un motif, l'uni excepté, passe le sixième, marge de hasard comprise (trois écarts types) ; compté sur 320 bêtes, il laissait passer des rayures à 15,3 %, tirées un peu moins depuis. Une peau avec son motif se calculait en 11 à 47 ms sur un fil avant la reprise ; la mise à l'échelle du flanc (`growth`) y ajoute un tri des sommets, pas encore mesuré.
- **Écailles** (`scales`, `skin_presets.gd`) : petites et irrégulières (`plate_size` 0,008 pour un corps d'un mètre, `plate_jitter` 0,8), creux adoucis, moitié moins grandes sur la tête (`head_plates`) ; les deux tailles se mêlent par îlots à la nuque (`nape`), la même règle vaut pour la paupière. Le reflet irisé (`sheen`) est retenu : plus fort, il verdissait un reptile de désert. Écailles peu penchées (`plate_tilt` 0,08 à 0,20) et satinées (rugosité 0,54 à 0,66) : plus lisses, chacune jetait son point blanc.
- **Œil** : iris brun, ambre, jaune ou noir ; pupille en barre chez le brouteur de plaine, en fente chez la petite chasseuse et le reptile qui chasse, ronde ailleurs ; de jour, une ronde prend 30 à 41 % de l'iris, une barre 56 à 62 % en largeur, une fente 10 % (`gaze`, mesures dans `yeux.md`) ; l'iris remplit la fente des paupières, aucun blanc. Clos, c'est la peau du corps qui se ferme, en une ligne (`creatures-peau.md`, « L'œil »).
- **Face** : poil ras du museau au front et autour de l'œil, plus long à la joue et à la nuque ; truffe et lèvres nues et sombres (`muzzle`, `sculpted`). La fente d'une tête modelée par la faune n'a plus d'onde peinte, et rien n'est peint devant la lèvre.
- **Touffes** (`fur.gd`) : poils de longueurs inégales au bout, moins levées, élargies de 20 % au plus sur une grande bête. Réunis en pointe et élargis, ils se lisaient comme des feuilles. Surtout, la touffe (`down.gdshader`) rend autant de lumière que la peau qui la porte, et cette peau n'a sous le poil ni reflet, ni rose de chair : le moindre écart de clarté entre les deux redessine chaque touffe. **Bord d'un motif** : une touffe garde la teinte de sa racine (`ALONG` 0,25), prise un peu avant ou après elle (`TONGUES`), et la peau peinte lit le motif de même le long du poil (`tongue`) : le bord se défait en mèches. **Bord du poil ras** : une touffe courte faisait un carré de papier, parce que sa largeur ne descend pas sous 6,5 mm (`NARROWEST`) et que le cou portait sa pleine longueur au ras du crâne. Elle reste au moins deux fois et demie plus longue que large (`SLIMMEST`), le poil s'allonge du museau à la joue (`CHEEK`) puis de la nuque à la crinière (`MANE`), et la touffe se fond dans la peau peinte sous 36 mm (`full`, `down.gdshader`). Compte des touffes inchangé, au plafond de `MOST` : S10 50 656 triangles avant ce lot et 50 664 après, S36 50 682 et 50 662.
- **Corps du joueur** : ses motifs de toujours (réaction-diffusion), et des iris bruns ou ambre par défaut. Ses teintes, et tout motif ou iris choisi dans l'éditeur, restent les siens.

- **Ressemblance** (`apart`, `species.rs`) : deux bêtes à poil d'un même milieu se distinguent à 22 points de clarté, ou à leur motif de loin ; les autres peaux, comme avant, à 40° de teinte ou 40 points. Entre deux milieux, la même règle suffit à deux poils d'un même tronc (décision 306) : `CLOSE_HIDES` seul les disait presque tous proches, parce qu'un poil n'a pas de teinte qui les sépare. L'essai `never_mistaken` suit la règle, changée exprès.

Limites : `deal` ne regarde que les provinces partagées, pas les voisines ; la fiche ne dit pas « charognard » : seul le jeu le sait, par le régime de `core_sim` ; aucun milieu de montagne n'existe, l'altitude ne pèse donc pas ; une espèce déjà gardée dans une partie prend un nouveau motif avec ses anciennes couleurs ; robes jamais regardées de nuit, mouillées ni sous la pluie.

Réunion avec L1 (01/01) : l'écart entre deux robes (`hide_gap`) compte le **motif vu de loin** (`FAR_GAP`, 20), et non plus le motif de la graine, que le jeu ne peint plus. Sans cela, deux poils de motifs opposés passaient pour jumeaux.

Voir sans Godot ni fenêtre : `cargo run --release -p creature_mesh --example robes -- <image.ppm> <graine> <combien>`, ou `… -- <image.ppm> motifs <graine>` pour tous les motifs sur un même corps, ou `… -- <image.ppm> pays <monde>` : huit espèces d'un même pays, pour quatre pays, chacune avec sa vignette à cinquante mètres.

## Planche de contrôle

```bash
cargo run --release -p creature_mesh --example species -- chasseurs <dossier>   # les trois chasseurs, huit graines, en OBJ
cargo run --release -p creature_mesh --example fauna              # taux de rejet, couverture des motifs
cargo run --release -p creature_mesh --example fauna -- 1 <dossier>   # graines 1 à 8, un OBJ par corps
cargo run --release -p creature_mesh --example fauna -- planche 1 <dossier>   # 9 chasseurs, 6 espèces, le joueur volant
python scripts/render_obj.py <obj> <png> <titre>                  # image d'un OBJ
```

Planche du lot R3 : `out/essaim/dir-creatures/lot-r3/planche.png` (yeux en bleu). Le script qui assemble les images n'est pas dans le dépôt.

## Réglages

En tête de `fauna.rs` : `TRIES`, `HELD`, `LEAST_WINDOW`, `RUNNER_WINDOW`, `MASS_SWING_PC`, `GIRTH`, `WINGED_GIRTH`, `WINGED_MASS_G`, `LEAST_RUN`, `LEAST_SWIM`, `LEAST_SOAR_PM`, `WIDEST_SKY_MM`, `HUES`. Masses par genre : `HunterKind::mass_g`. Voiles : `Rig::pairs`. Têtes : `head_of` dans `frame.rs`, `Face::draw` pour l'ancienne grammaire.

## Limites et reste à faire

- **Plus de bête ailée autour d'un joueur lourd** : aucune sur 52 espèces à 230 kg, 3 sur 52 autour d'un corps léger. Les bâtis ailés s'arrêtent à 20 kg, et la faune suit la masse du joueur depuis le lot L1. Défaut connu, accepté jusqu'au lot des ailes (décision 315). Règle prévue, pas écrite dans le code : de petits volants dont la masse ne suit pas celle du joueur, en plus de la faune (décision 332, [spec 053](../specs/053-un-ciel-habite.md)).
- Une trompe sur une colonne se lit encore un peu comme un nez.
- Le bouclier, de profil, rappelle des oreilles tombantes ; le tandem vu de dessus, une libellule.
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

## Une bête juste (spec 045, lot L1, 31/12)

**Codé** : règles 1 à 8 de la [spec 045](../specs/045-allure-des-betes.md). Code : `src/fauna/breeds.rs` (la table), `niche.rs` (le choix du bâti), `anatomy.rs` (le contrôle).

- **Bâti choisi par la niche.** Chaque bâti déclare régimes, milieux attendus et exclus, vitesses ordinaires et masses, lus sur ses animaux (`Life`). La graine tire parmi ceux dont la masse touche celle du niveau (`Niche::breed`). À contre-emploi (chasseur sur sabots, brouteur sur un plan de chasseur) : une bête sur cinquante, au plus. Moins de six bâtis possibles : les plus proches s'y ajoutent (`LEAST_BREEDS`).
- **La masse seule dit le niveau** (décision 298). Le corps est mis à sa masse d'une pièce (`Sketch::weighed`) ; hauteur et carrure viennent du bâti. Le milieu change encore la garde au sol, de 14 % au plus autour de celle du bâti (`LEG_SWING`, gardé par un essai).
- **Une masse demandée hors de portée.** Les traits demandent parfois une masse que le bâti n'atteint pas à ce niveau. La graine choisit alors une place dans la part commune au bâti et au niveau, régulière en proportion et non en kilos (`between` dans `niche.rs`). Avant, tout finissait au bord : 72 `strider` sur 73 pesaient 383 à 386 kg. **Limite** : face à la dalle (230 kg), tous les `strider` de niveau +1 pèsent encore 377 à 386 kg. Trop faibles pour ce niveau, ils sont poussés jusqu'au haut de leur plage (`press`, borné par `highest`, dans `species.rs`).
- **Condition des 1,35.** Un bâti n'est offert à un niveau que si le haut de leur part commune fait au moins 1,35 fois son bas (`LEAST_SHARED_PC`). En dessous, le bâti est au bout de sa plage : presque toutes ses bêtes seraient trop faibles ou trop fortes pour le niveau.
- **Pattes mesurées** : l'avant-bras fait la longueur de l'humérus (chien, félin, hyène), 1,1 fois (sabots), 0,86 (ours, fouisseurs) ; il en faisait 1,4 à 2 fois. `strider`, `loper` et `newt` ont leur patte à eux, au lieu de celle de l'autruche ou du varan. Les chasseurs de la rive gardent les anciennes (`SHORE_…` dans `breeds.rs`).
- **Contrôle d'anatomie**, en entiers, sur le corps fini : patte, tronc, cuisse, patte sur tronc et avant-bras sur humérus entre 0,75 et 1,33 fois le bâti, puis les bornes des vertébrés ([bornes-des-vertebres.md](../references/bornes-des-vertebres.md), sources et jugements séparés : longueur de patte pour la masse, os, cou, charge de la nuque, ailes, fouisseur, pattes écartées, bipède). Refusé, il perd son trait franc et revient à mi-chemin de son bâti, puis tout à fait, puis la graine suivante prend la place. Les arthropodes n'y passent pas.
- **Exceptions, écrites dans `anatomy.rs`** : `otter`, `tatou` et `wallower` ont une patte plus courte que tout mammifère mesuré (5 au lieu de 7 ou 8) ; `tortoise` n'a pas de minimum ; `strider` peut dépasser 160 kg sur deux pattes, sa queue raide fait balancier ; au-delà de 400 kg, ses os demandent des cuisses hors de son bâti ; `sloper` garde des pattes de girafe au-delà d'une tonne (la girafe réelle fait 15,6, la borne des géants est 13).
- **Limites**
  - *Ce que « 100 % » veut dire* : les quatre rapports se lisent **contre nos bâtis, pas contre des animaux**. Un bâti mal dessiné donne des bêtes fidèles et fausses.
  - *Longueur de patte pour la masse* : bipèdes, oiseaux et bêtes aux pattes écartées n'ont pas cette borne, aucune mesure ne la donne pour eux. Un joueur lourd ou ailé n'y change rien. `otter`, `tatou`, `wallower` et `tortoise` ont la leur, un jugement et non une mesure.
  - *Volants* : trop lourds au-delà de 20 kg, ils disparaissent quand le joueur grossit. Aucun volant plus fort que lui dès qu'il pèse 6 kg ; plus aucun volant du tout au-delà de 74 kg.
  - *Six bâtis par niveau* : ce minimum (`LEAST_BREEDS`) est compté avant le milieu et le régime. Dans un milieu difficile, il en reste parfois moins.
  - *Étirement* : l'essai compte en millièmes entiers ; un corps lu à 1,331 en flottants a passé à 1,330.
  - *Essais perdus* : le rapprochement va de moitié en moitié ; une fois le bâti retrouvé (`calm` à 100), les essais qui restent ne changent plus que le port et la masse. Et `is_doomed`, qui écarte une graine avant de la bâtir, ne sait pas qu'un corps rapproché perd son trait : il peut écarter une graine qui aurait tenu.
- **Donne des planches** (`species::draw`) : une stature ne va qu'à un milieu où l'un de ses bâtis vit (`Niche::houses`), et quatorze bêtes sur vingt gardent un crâne.
- **`glider` est fermé au tirage** (décision 301) : six membres. Les deux oiseaux pèsent 20 kg au plus ; un niveau plus lourd n'a pas de volant.
- **La Coureuse de la rive ne change pas** : elle garde ses anciens bâtis (`SHORE_COURSER`, `SHORE_HOUND`, `SHORE_STALKER`, `SHORE_PROWLER`) ; le chasseur volant aussi (`SHORE_GLIDER`, `SHORE_PELICAN`).

Relevé sur les mêmes demandes (2 033 sur 40 mondes, 1 209 pour `dalle`), avant puis après :

| Mesure | 15 kg avant | 15 kg après | 6 kg avant | 6 kg après | 99 kg avant | 99 kg après | `dalle` avant | `dalle` après |
|---|---|---|---|---|---|---|---|---|
| Quatre rapports entre 0,75 et 1,33 fois le bâti | 39,4 % | 100 % | 39,4 % | 100 % | 39,7 % | 100 % | 38,0 % | 100 % |
| Hors des bornes du vivant, règle stricte | 22,4 % | 9,2 % | 18,7 % | 9,5 % | 28,6 % | 7,3 % | 32,3 % | 7,4 % |
| Hors des bornes, avec les cinq exceptions nommées | 13,0 % | 0 % | 9,4 % | 0 % | 18,1 % | 0 % | 19,9 % | 0 % |
| Avant-bras hors de 0,55 à 1,35 humérus, à quatre pattes | 78,0 % | 0 % | 77,6 % | 0 % | 80,1 % | 0,1 % | 79,1 % | 0 % |
| Chasseurs et charognards sur sabots | 22,9 % | 0,5 % | 22,9 % | 0,8 % | 23,1 % | 0,6 % | 23,1 % | 1,0 % |
| Brouteurs sur plan de chasseur, oiseaux compris | 25,1 % | 1,2 % | 25,0 % | 1,1 % | 25,5 % | 0,7 % | 24,0 % | 0,9 % |
| Bâtis par monde, min / moyenne / max | 21 / 25,5 / 30 | 20 / 24,2 / 28 | 21 / 25,5 / 30 | 20 / 22,9 / 26 | 21 / 25,3 / 30 | 17 / 21,7 / 26 | 21 / 25,2 / 29 | 18 / 20,8 / 25 |
| Graines sautées, moyenne / pire | 0,02 / 2 | 0,00 / 1 | 0,02 / 2 | 0,02 / 1 | 0,04 / 2 | 0,01 / 1 | 0,09 / 3 | 0,01 / 1 |

Avant et après sont mesurés par le même outil et la même règle. La règle stricte applique 8 (7 chez un fouisseur ou un cuirassé) et 13 à tous ; l'autre retire `otter`, `tatou`, `wallower`, `tortoise` et `sloper`, les exceptions d'`anatomy.rs`. Le métatarse n'y compte pas. À 99 kg, l'avant-bras restant fait 1,35 à l'arrondi près.

Temps de tirage des corps d'un monde (une cinquantaine d'espèces, médiane des mondes du relevé, `bilan-final.txt`) : 65 ms avant, 38 après face à un joueur de 15 kg ; 344 avant, 49 après face à la dalle.

Chasseurs plus forts que le joueur (niveau +1), à 99 kg : 72 `stalker` (jusqu'à 768 kg), 53 `prowler` (384), 46 `strider` (384), 33 `bruin` (754). Face à la dalle : 49, 29, 26 et 18. Les `strider` et les `prowler` de niveau +1 y pèsent presque tous 377 à 386 kg : ils sont arrêtés à leur plafond (384 kg = 400 × 0,96), ce n'est pas un besoin de masse.

Relevé rejoué sur les mêmes demandes par une sonde ; à 15 kg, elle redonne corps pour corps l'outil officiel `examples/allure`. Joueur lourd : `wader`, `stilt`, `jerboa`, `hellbender`, `soarer` et `pelican` n'existent plus, trop légers pour ses niveaux ; `bulwark` n'existe que chez lui. Joueur de 6 kg : ni `hulk` ni `wallower`.

À venir : un seul écart par espèce (299), une forme de mythe sur huit (300), têtes construites, corps du joueur compris, voisines distinctes.

## Les espèces du monde (spec 018, lot E2, 23/12)

**Branché dans le monde ouvert** : `godot_bridge/src/herds.rs` appelle `standing_species`. Règles de vie et de comportement : [especes-du-monde.md](especes-du-monde.md).

Code : `crates/creature_mesh/src/species.rs` et `habitat.rs`. En entiers ; mêmes entrées, mêmes octets ; rien n'est écrit à la main, sauf les plages.

| Fonction | Rôle |
|---|---|
| `species_from(seed, &traits, climate, level, &reference)` | une espèce : recette, robe, matière, faits visibles. Rend `None` pour 1 à 9 % des graines, selon le niveau et le corps du joueur : prendre une autre graine |
| `species(...)` | idem, en tirant aussi les traits (pour les planches) |
| `draw(world_seed, count, &reference)` | une faune entière, espèces comparées deux à deux |
| `Climate { habitat, fat, fur, limbs }` | le milieu (0 à 11, ordre de la spec 017 ; 12 : amphibie) et trois entiers de 0 à 3 |
| `Reference::of(&recipe)` | masse, menace, hauteur et carrure du joueur. **À figer et à sauvegarder avec l'espèce** (graine, traits, climat, niveau, référence) : sinon la faune change dès que le joueur change de corps |

- **Niveau** (−1, 0, +1) : présence, griffes, crochets, pointes, cuirasse ; une menace calculée sur le corps classe les trois niveaux. Les corps hors de leur bande sont écartés.
- **Présence** (`fauna::Presence`) : la taille qu'on voit. Hauteur : du sol au point haut du dos ou de la tête. Carrure : aire de profil de la chair. Ni voile, ni queue, ni pointe, ni antenne. Le tirage ne l'impose plus (décision 298) : une bête faible peut être haute, une forte peut être basse.
- **Masse**, en % du joueur (`species::band`) : 20 à 60 au niveau −1, 70 à 180 au niveau 0, 250 à 800 au niveau +1, coupée à la plage du bâti. Un joueur très dense ou très creux n'impose pas sa densité : la bande va de sa masse à celle d'un corps ordinaire de sa carrure (`Reference::built_g`). Même correction pour l'écart de menace entre niveaux (`Reference::met_menace`).
- **Tête** : un crâne est un os long de quatre à cinq fois sa nuque et nettement effilé (`head_of`, `src/fauna/frame.rs`) : `heads.rs` relit l'avant tiré sur ces proportions, puis les pattes et le régime, et y pose une des cinq familles de têtes ([creatures-chair.md](creatures-chair.md), « Les têtes »). Le cou finit plus fin que la nuque, sinon il avale la tête. Trompe, étoile, bouclier et salamandre géante ont leur propre tête ; mât, dôme et tiges gardent leur forme.
- **Pieds** : le bâti choisit selon l'allure (sabot des coureurs de plaine et des brouteurs, doigts des chasseurs et des oiseaux, plante des fouisseurs, des rampants et des massifs), la masse fait la colonne (`feet.rs`, environ 400 kg). Sur un sol mou (glace, toundra, taïga, désert, marais), une bête lente à doigts pose toute la plante. Sur 100 mondes, le 25/12, avant les arthropodes : 35 % de plantes, 40 % de doigts, 26 % de sabots.
- **Pattes écartées** : sous le genou, l'axe de chaque jambe reste à un rayon et demi du plan médian, au moins ; la cuisse écarte le genou au plus juste, le tibia fait le reste. L'ancien tirage (`species_body`) écarte une graine dont les pattes se traversent. `tests/legs.rs` : aucune patte croisée sur 132 corps.
- **Clarté** : fond, motif et ventre ne dépassent pas 205 sur 255 (`LIGHTEST`, provisoire, choisi à l'œil). Là où le plafond rognerait l'écart entre fond et motif, le motif part vers le sombre. Un fond trop clair se retire dans la palette plutôt que d'être rogné : sinon tous les pâles se ressemblent.
- **Os et voiles** : plus lourd, un corps a besoin de pieds, de cuisses et de voiles plus grands à proportion. `Sketch::strengthened` les agrandit au lieu de refuser la graine, et remet les pattes sous le poids.
- **Force** : une bête plus forte a la cuisse, la nuque et le poitrail un peu plus épais ; une plus faible est un peu plus gracile (`Fit::at_level`). Jamais au point de quitter son bâti.
- **Palettes** (`habitat.rs`) : six à huit fonds par milieu, clairs et sombres. Forêt humide : que des fonds sombres. Le fond ne dépend que de la graine et du milieu : `draw` écarte une couleur prise avant de bâtir le corps.
- **Stature** (`fauna::Stature`) : le plan d'ensemble. Elle vient du bâti ; la graine varie à l'intérieur. Aucune n'est plus liée à un niveau : seule la masse de l'animal compte.

| Stature | Ce qu'on voit | Bâtis et leurs masses, en kg |
|---|---|---|
| `runner` | coureur à quatre pattes | `courser` 7,5 à 130, `hound` 2 à 120, `stalker` 2 à 800 |
| `tall` | longues pattes, cou ou garrot haut | `camelid` 18 à 1 000, `browser` 8 à 1 000, `sloper` 15 à 2 400 |
| `massive` | tonneau sur quatre piliers | `bulwark` 250 à 4 600, `wallower` 80 à 6 000, `rooter` 8 à 600 |
| `biped` | tronc incliné, queue en balancier | `strider` 7,5 à 400, `ratite` 10 à 160, `loper` 12 à 160 |
| `wader` | petit corps perché sur deux pattes fines | `wader` 0,6 à 20, `stilt` 0,4 à 8 |
| `withers` | avant haut, arrière bas | `prowler` 5 à 400, `grazer` 18 à 540 |
| `rump` | croupe haute, prête à bondir | `springer` 1 à 130, `duiker` 1,5 à 160 |
| `hump` | bosse sur les épaules, tête basse | `hulk` 75 à 2 000, `bruin` 13 à 1 200 |
| `long` | long tronc au ras du sol | `otter` 2,5 à 90, `weasel` 0,5 à 50 |
| `digger` | basse, avant-bras puissants | `badger` 3 à 36, `burrower` 1,5 à 70, `delver` 2 à 80 |
| `hopper` | deux grandes pattes, longue queue, petits bras | `bounder` 2,5 à 160, `jerboa` 0,5 à 8 |
| `armoured` | dôme cuirassé, pattes courtes | `tatou` 1,5 à 100 |
| `crown` | huit pattes en éventail, corps en deux parties | `spider`, `scorpion` (fermés, voir plus bas) |
| `hexapod` | six pattes, corps en trois parties | `scarab`, `ant`, `mantis` (fermés) |
| `myriapod` | long corps d'anneaux, sept paires de pattes | `scolopendra`, `trundler` (fermés) |
| `squat` | sans cou, large, au ras du sol | `hellbender` 0,75 à 12, `tortoise` 0,5 à 500 |
| `sprawled` | pattes écartées | `monitor` 2,5 à 100, `newt` 1 à 100 |
| `winged` | voiles | `soarer` 1,5 à 20, `pelican` 2 à 20 ; `glider` fermé |

  `reared` (arrière posé, avant dressé) est retirée le 25/12 : aucun animal ne se tient ainsi.
  `scarab` est le nom du bâti dans le code ; vu de près, c'est un **coléoptère allongé, proche d'un staphylin**, pas un scarabée.
- **Ni mammifère ni oiseau** (`Stature::STRANGE`) : `armoured`, `crown`, `sprawled`, `hexapod`, `myriapod`, `squat`. Une faune de vingt compte tous ceux qui sont ouverts au tirage, un de chaque, quatre au plus : un au plus à 0 ou à +1, au hasard du monde ; jusqu'à trois à −1. Aujourd'hui trois, `armoured`, `sprawled` et `squat` : les statures d'arthropodes sont fermées. Elles étaient cinq jusqu'au 26/12 au soir.
- **Bâtis fermés au tirage** (décision 202, `Breed::drawn`, `src/fauna/breeds.rs`) : `glider` (décision 301) et `spider`, `scorpion`, `scarab`, `ant`, `mantis`, `scolopendra`, `trundler`, tant que le juge les refuse. Une stature dont aucun bâti n'est ouvert ne se tire plus, ni dans une faune de vingt ni dans le monde ouvert. Rouvrir un bâti : passer son `drawn` à `true`, ce qui change presque toutes les bêtes du niveau −1 ; il faut donc monter `SPECIES_VERSION`, refaire l'empreinte et retirer le nom de `CLOSED` (`tests/species.rs`). Essayé une fois pour de vrai avec `spider` le 26/12 : tous les tests passent sauf l'empreinte. Un bâti fermé se construit toujours si on le nomme : `FaunaSim.species_of(nom, graine, traits, climat, niveau, joueur)` depuis Godot, même dictionnaire que `species` ; `creature_mesh::species::species_of` en Rust ; `cargo run --release -p creature_mesh --example species -- bati <nom> <graine> <dossier> [obj]` pour les planches. Une telle bête ne se refait qu'avec son nom et sa graine.
- **Masse d'un arthropode** (décision 200) : une plage en grammes par bâti (`Breed::mass_g`, `src/fauna/breeds.rs`), jamais une part du joueur : `spider` 1 à 12 kg, `scorpion` 1 à 15, `ant` 1 à 8, `mantis` 1,5 à 10, `scarab` 2 à 20, `scolopendra` 3 à 30, `trundler` 3 à 50. Plafond commun : 50 kg, le plus gros fossile terrestre (`docs/references/plans-de-corps.md`). La graine choisit, les petites plus souvent (carré du tirage). Face à un joueur léger, la plage est coupée à 60 % de sa masse ; si ce plafond passe sous le bas de la plage, la bête pèse entre la moitié du plafond et lui. Le corps vise cette masse et la tient à 12 % près, sans la dépasser ni sortir de la plage ; carrure, hauteur et menace plancher du niveau ne s'appliquent pas à lui, la menace plafond si. La taille que l'écosystème lui donne (`SpeciesTraits::size`) ne sert donc plus à son corps.
- **Pattes articulées** : hanche soudée, fémur qui monte au genou, tibia qui redescend presque au sol, tarse court posé à plat, deux crochets au bout. Le dernier os est le pied : sa descente ne compte pas dans la hauteur, le tibia doit donc arriver en bas. Chaque bâti a ses longueurs (troisième patte courte chez l'araignée, première courte chez le scorpion) et chaque espèce son port (écart de 76 à 116 %, genou de 70 à 126 %).
- **Tête d'arthropode** (`src/fauna/arthropods.rs`, lot du 26/12) : la famille du bâti décide, pas le tirage. Trois choses communes : la couverture est toujours `plates`, jamais duvet ni peau nue ; la cuticule fait 55 ‰ du rayon du corps, comme le tatou, et 30 ‰ chez les `myriapod` (réglage, voir plus bas) ; aucun crâne de `heads.rs`.

| Famille | Tête et cou | Yeux | Autour de la bouche (`Kin::mouth`) |
|---|---|---|---|
| `spider` | tient au corps, pas de cou | huit : deux grands de face, deux plus haut en arrière, quatre petits en rang au-dessus de la bouche | deux chélicères verticaux côte à côte, larges ensemble comme la moitié de la face, un crochet au bout ; deux palpes coudés |
| `scorpion` | tient au corps, pas de cou | deux serrés au milieu de la carapace, deux ou trois paires aux coins de devant | deux petits chélicères au bord de devant, entre les pinces |
| `scarab` | tient au corps, pas de cou | un œil composé de chaque côté | deux mandibules qui s'ouvrent de côté, deux palpes courts dessous |
| `ant` | une taille d'une demi-tête au plus | un œil composé de chaque côté | les mêmes, plus longues |
| `mantis` | visage étroit et penché, entre les yeux : un triangle ; long prothorax qui porte les bras ravisseurs, son dernier os reste libre | deux gros yeux composés aux coins hauts, trois ocelles entre eux | petites mandibules et palpes au bas du triangle |
| `scolopendra` | tient au corps, pas de cou | quatre ocelles de chaque côté | deux forts crochets à venin, nés sous la tête, courbés vers l'avant et l'intérieur |
| `trundler` | courte, prise dans la carapace | un amas de chaque côté | rien ne dépasse |

  Le bout de la tête est court : un arthropode n'a pas de museau. Sans cou, la tête ne dépasse jamais 1,6 fois le bout du tronc.
  **Pattes et pièces en tubes** (`Skeleton::shelled`, `Anatomy::dress_tube`) : chaque article est droit, plus mince à sa base, évasé avant le bout, avec un coude net. Ni cuisse, ni rotule, ni doigts, ni mâchoire, ni narines de vertébré. Le corps se reconnaît à sa recette : l'os s'épaissit de la hanche au tarse (165, 205, 235). Aucun des 4 250 corps comparés (joueur, chasseurs, bâtis de vertébrés, ancien tirage) n'y répond.
  **Bout de la patte** (`Anatomy::hooks`, 26/12) : le tarse finit par deux crochets cousus au bout de l'os. Avant, chaque tarse recevait un pied de chien (paume, coussinet, doigts, ergot), et une colonne d'éléphant à trois ongles au-delà de 380 kg.
  **Pose** (`rig/plan.rs`, `Skeleton::shelled` et `Bone::petal`, transmis à Godot par `CreatureBody.bones()`) : pour manger ou menacer, seuls les rayons d'une étoile s'écartent de la bouche ; mandibules, chélicères, palpes, forcipules et joues restent en place. Sur une pente, le tangage se lit entre les pieds et non entre les hanches, cinq à quinze fois plus proches chez une araignée : sans cela le corps se cabrait (42° sur une pente de 20°). Et pas de galop : la mante, à quatre pattes au sol, le prenait à sa pointe. Sans les clés `petal` et `shelled` (pont plus ancien), la couronne, la pente, la prise et le galop de `rig.gd` sont ceux d'avant. Le tri entre bras et pattes d'appui, et les organes portés par la tête, suivent la règle nouvelle pour tous les corps, avec ou sans ces clés.
  **Os** : 80 au plus. Le cloporte en compte 77, le plus proche de la limite, la scolopendre 76 et n'a donc pas de palpes. En milieu amphibie, la lame de nage des `myriapod` n'a que deux os au lieu de quatre (79 et 77) ; les mâchoires, les soies et la lèvre manquent partout.

  Sources : pièces buccales d'après des photos et des planches de Wikimedia Commons, regardées le 26/12, rien de téléchargé : [forcipules](https://commons.wikimedia.org/w/index.php?title=Special:MediaSearch&type=image&search=centipede+forcipules), [chélicères d'araignée](https://commons.wikimedia.org/w/index.php?title=Special:MediaSearch&type=image&search=spider+chelicerae+front), [mandibules de coléoptère](https://commons.wikimedia.org/w/index.php?title=Special:MediaSearch&type=image&search=beetle+mandibles+head), [chélicères de scorpion](https://commons.wikimedia.org/w/index.php?title=Special:MediaSearch&type=image&search=scorpion+chelicerae) ; mandibules de la fourmi et pièces de la mante, sans photo de face trouvée. `docs/references/tetes-etranges.md` (mandibules latérales ; mante, cou d'une demi-tête au plus), `yeux.md` § 6 (œil composé, quatre paires chez l'araignée sauteuse) ; [yeux des scorpions](https://pmc.ncbi.nlm.nih.gov/articles/PMC4254604) (une paire médiane, zéro à cinq paires latérales) ; [araignées-loups](https://dnr.illinois.gov/education/wildaboutpages/wildaboutinvertebrates/wildaboutspiders/family-lycosidae/waspwolfspiderva.html) ; [scolopendres](https://www.ento.csiro.au/biology/centipedes/key2Text/scolopendraOrder.htm) (quatre ocelles de chaque côté). Places et tailles jugées à l'œil sur les photos de Wikimedia Commons ([mante](https://commons.wikimedia.org/w/index.php?title=Special:MediaSearch&type=image&search=mantis+religiosa+head), [araignée-loup](https://commons.wikimedia.org/w/index.php?title=Special:MediaSearch&type=image&search=Lycosidae+eyes), [scorpion](https://commons.wikimedia.org/w/index.php?title=Special:MediaSearch&type=image&search=scorpion+eyes), [scolopendre](https://commons.wikimedia.org/w/index.php?title=Special:MediaSearch&type=image&search=Scolopendra+head), [cloporte](https://commons.wikimedia.org/w/index.php?title=Special:MediaSearch&type=image&search=Armadillidium+vulgare), [scarabée](https://commons.wikimedia.org/w/index.php?title=Special:MediaSearch&type=image&search=Scarabaeus+head)). Aucune photo de tête de fourmi regardée.
  Pattes ([`robes-et-raccords.md`](../references/robes-et-raccords.md), point 3) : les huit de l'arachnide naissent toutes à l'avant du corps (celles du scorpion ont été avancées le 26/12, pieds au même endroit), les six de l'insecte toutes au thorax ; les quatre pattes au sol de la mante au thorax, ses deux bras au prothorax. Chez le scarabée, la troisième paire naît sous les élytres, au milieu du corps : c'est encore le thorax.
  **Cuticule, mesurée le 26/12** (30 graines par bâti et par niveau, médianes, avec contre sans) : elle pèse 2 à 10 % du corps.

| Bâti | Masse | Pointe |
|---|---|---|
| `spider` | +11 % (−1), +8 % (0), +6 % (+1) | −2 à −5 % |
| `scorpion` | +1 à +6 % | −3 % |
| `scarab` | +7 % (−1), 0 (0), −3 % (+1 : la carrure commande) | −2 à +1 % |
| `ant` | +10 à +12 % | −3 à −4 % |
| `mantis` | +1 % (−1), +10 % (0, +1) | −3 à −5 % |
| `scolopendra`, `trundler` (30 ‰) | +3 %, 0 | −3 %, −1 % |

  Aucune ne devient lourde ni lente. À 55 ‰, la `scolopendra` perdait un tiers de ses naissances (20 sur 30 contre 30) : d'où 30 ‰ chez les `myriapod`, qui les rend toutes.
  Écart voulu avec le vivant : un œil au moins fait un cinquième de la largeur de la tête, plus grand que nature chez le scorpion, la scolopendre et le cloporte (on doit trouver le visage).
- **Ancien tirage** (`species_body`, que seul `build_proof.gd` appelle encore) : à trois paires de pattes ou plus, plus de tronc en colonne, de cou, de mât ni d'étoile ; un dôme porte deux yeux composés. À cinq paires, les cuisses sont plus fines. Reste la graine 39 (dix pattes) : en aperçu, une peau relie deux pattes, comme avant.
- **Pièces du bâti** (`breeds::Kit`, posées par `Builder::kit`) : mandibules, antennes, crochets, pinces, bras ravisseurs, joues. Pinces et bras suivent la longueur du tronc, pas son épaisseur : sinon une bête lourde a deux boules devant la tête. Ce ne sont pas des pattes : elles n'ont pas de pied et ne portent pas. Le contrôleur du corps (`rig/plan.rs` et son jumeau `body_plan.gd`) compte les pattes comme la simulation (`stats::supports`) : un membre porte si son bout descend au huitième de la hauteur debout. Les antennes, portées par la tête, ne raidissent pas le cou. Mandibules, crochets, pinces et bras n'ont pas d'effet propre sur la menace : c'est une forme, à reprendre à la suite de C4.
- **Bâtis de mammifères et d'oiseaux retouchés le 26/12** : `bulwark` perd le tronc en dalle, `ratite` échange le tronc caréné contre un tronc courbé. Deux corps que la direction avait refusés.
- **Retirés le 26/12** : crabe (une araignée à petit corps, la carapace large ne tient pas dans la carrure demandée), crapaud (une taupe : il lui faut la gueule large de `heads.rs`, lot D2), iule (hors budget de 80 os), `carapace` (un pain sur des pattes).
- **Trait franc** (`fauna::Quirk`) : une espèce sur dix environ, seulement `long`, `digger`, `armoured` et `sprawled` ; les `myriapod` ont toujours leurs anneaux. `sail` : une voile de dos. `ballast` : une queue grasse. `rings` : un tronc en anneaux. Retirés le 25/12 (avis de Tom : trop irréels) : la crosse, la selle, le cou sous la poitrine, la tête en marteau, le jabot, après l'anse, la boule sur tige et la fourche.
- **Avants rares** : étoile, trompe, bouclier, mât, pédoncules. Une espèce sur quatre au plus par tirage, deux au plus dans une faune de vingt (`MOST_ODD`, cinq avant le 26/12 : les têtes nues des arthropodes s'y ajoutent), et toujours sur un vrai crâne. L'étoile n'est plus donnée qu'aux `digger`, comme chez la taupe qui la porte. Les bâtis à pattes articulées ont un avant nu ou un dôme, et leurs pièces à eux : ces avants-là ne comptent pas comme rares.
- **Épines** : `massive`, `hump`, `armoured`, `digger`, `sprawled` seulement ; quatre au plus dans une faune de vingt.
- **Pattes** : la cuisse n'est jamais plus épaisse qu'un tiers de son os environ, et le pied suit la cuisse montrée. Au-delà, on voit une boule. Si la patte ne porte pas, la graine est refusée.
- **Yeux** (`gaze` dans `fauna.rs`, sauf les arthropodes) : une paire, parfois une seconde plus petite. Diamètre d'un sixième de la largeur de la tête au moins, sur la tête et non sur le tronc : la graisse ne les noie plus. Un chasseur regarde devant lui, une proie sur les côtés. Les yeux sur tige et sur mât gardent leur dessin.

- **Quotas** : `draw` distribue les statures par paquet de vingt et par niveau (`Stature::pool`). Toujours là : parmi les statures que la masse du niveau offre à ce joueur, à −1 `winged` et `wader` ; à 0 et à +1 `tall`, `massive` et `biped`. Puis les plans ni mammifère ni oiseau qui sont ouverts. Le reste se tire sans remise. Donc au moins huit statures, deux hautes, deux massives, deux bipèdes ; au plus quatre bêtes à pattes écartées. Plus aucune à six ou huit pattes tant que les arthropodes sont fermés, trois au plus sinon. Un même bâti ne revient dans une faune que faute de place. Une seule graine refait l'espèce, à demande égale (joueur, niveau, milieu, traits) : c'est la niche qui en tire le bâti (`Niche::breed`), et le bâti porte sa stature. Passé la vingtième espèce, celle qui ne trouve pas sa place peut prendre une autre stature de son niveau. Dans les vingt premières aussi, mais seulement au dernier quart des essais : plutôt une stature de moins qu'une espèce manquante. Une espèce qui ne trouve pas sa place échange d'abord sa carte de stature avec une suivante du même paquet (quatre essais, `SWAPS`) : les statures sûres et les plans étranges restent au complet dans le paquet, mais l'échange peut les changer de niveau. En dernier recours, jamais un plan étrange autre que celui de sa propre carte.
- **Matière** (`Breed::covers`, `Milieu::cover`, lot R4) : chaque bâti déclare les matières que porte son animal, avec la fiche en commentaire. Le milieu choisit parmi elles ; la fourrure du froid met du duvet à qui peut en porter. Si le milieu n'en admet aucune, la bête garde sa matière ordinaire (la première de la liste) et aucune graine n'est refusée : une tortue des glaces a ses écussons, et un hippopotame (`wallower`) des glaces reste nu, faute de règle qui l'écarterait d'un milieu. Le rhinocéros (`bulwark`) n'est en poil qu'au froid (fourrure 2 ou 3). Au désert, en savane et en prairie, un triton a des verrues. Donc jamais de poil sur une tortue ou un arthropode, et toujours une peau humide sur `hellbender`. La matière se tire avant la cuirasse : ni le poil ni le mucus n'en cachent une ; si elle dépasse 4 % de la masse et que le bâti a des plaques ou des écailles, elles se voient. Sous un cuir, elle en est l'épaisseur. Les trois bâtis de l'Affût (`lurker`, `creeper`, `gulper`) déclarent aussi une matière, mais personne ne la lit : la peau d'un chasseur vient de ses propres réglages.

| Matières | Bâtis |
|---|---|
| duvet (poil) | `courser`, `hound`, `stalker`, `camelid`, `browser`, `sloper`, `prowler`, `grazer`, `springer`, `duiker`, `hulk`, `bruin`, `otter`, `weasel`, `badger`, `burrower`, `bounder`, `jerboa`, `glider` |
| duvet (plume : le plus proche que l'on sache peindre) | `ratite`, `wader`, `stilt`, `soarer`, `pelican` |
| duvet ou cuir | `rooter`, `delver`, `loper` |
| cuir, poil au froid | `bulwark` |
| cuir | `wallower` |
| écailles | `monitor`, `creeper` |
| écailles ou duvet | `strider` |
| plaques | `tatou` (boucliers et bandes), `tortoise` (écussons alignés), et les sept arthropodes, où Godot les dessine en cuticule |
| plaques ou écailles | `lurker` (l'Affût seul) |
| mucus | `hellbender` |
| mucus ou verrues | `newt`, `gulper` |

- **Milieu** : la graine donne le plan (tronc, avant, port) ; `habitat.rs` borne volume, extrémités, pieds, fourrure et robe, et choisit la matière parmi celles du bâti. Amphibie : pieds palmés, queue en lame aux muscles endurants, peau lisse, dos sombre et ventre clair.
- **Écart** : jamais deux fois le même bâti avec le même tronc et la même tête (`same_plan` ; avant les bâtis, c'était le couple tronc et avant, qui dit moins depuis que le bâti fait la silhouette) ; le bâti pèse 30 points dans `gap` (`BREED_GAP`) ; dans un même milieu, teintes à 40° ou clartés nettement différentes, et entre deux poils 22 points de clarté ou un autre motif de loin ; une espèce trop proche n'est jamais gardée. Entre milieux qui se touchent (`Habitat::is_near`), jamais le même port (nombre de pattes, dressé ou écarté, queue ou non) sous une robe voisine. Queue et trait franc pèsent ensemble 14 points dans `gap` (`TAIL_GAP`).
- **À quinze mètres** : le fond d'une égale ou d'une plus forte évite la teinte et la clarté de l'herbe en plein jour (`is_grassy`, plage mesurée sur une image de la rive), et les verts plus sombres que l'herbe, qui se lisent comme son ombre. La règle regarde aussi le mélange du fond et du motif (`is_hidden`) : de loin, l'œil les fond. Une petite proie a le droit de s'y fondre. La clarté du soir et l'herbe sèche ne sont pas prises en compte.
- **Faits** (`Species::facts`) : la hauteur est celle de `Presence`, donc du dos ou de la tête, jamais d'une voile ou d'une pointe. Une cuirasse de moins de 3 mm n'est pas dite, ni les poches du flanc.
- **Peau dans Godot** : `Looks.species(espèce, échelle)` dans `skin_presets.gd`. `cover` choisit la famille de matière, les réglages fins viennent de la graine. Les couleurs de la robe passent telles quelles, sans `dyed`. Les yeux portés par un mât restent où la recette les met : le visage fabriqué d'`organs.gd` (boule et trois gros yeux) ne sert plus qu'aux corps fixes et aux chasseurs de la rive.

**Voir :** `cargo run --release -p creature_mesh --example species -- <graine> <dossier>` écrit les recettes et `species.json` ; puis `godot/locomotion/species_shot.tscn -- --fauna=<dossier> --out=<dossier> [--only=1,2] [--place=studio|shore]` les photographie (jeton des captures). Avec `--walk`, chacune passe de profil au pas puis à sa vitesse de croisière ; la ligne « SPECIES: walk » donne la glissade et l'écart entre pattes gauche et droite.

**Preuves :** `cargo test --release -p creature_mesh --test species` ; en debug, la suite est très lente.

**Photos de référence** (liens seulement, rien de téléchargé ; les neuf pages ont été ouvertes le 26/12, espèce et licence libre lues dans leur description ; les images n'ont pas été regardées, et seule celle de la mante dit son angle, de côté) : [araignée-loup](https://commons.wikimedia.org/wiki/File:California_Wolf_Spider.jpg), [scorpion empereur](https://commons.wikimedia.org/wiki/File:Pandinus-imperator-6609.jpg), [scarabée sacré](https://commons.wikimedia.org/wiki/File:Scarabaeidae_-_Scarabaeus_sacer.JPG), [fourmi](https://commons.wikimedia.org/wiki/File:Camponotus_consobrinus.jpg), [mante, vue de côté](https://commons.wikimedia.org/wiki/File:Mantid_August_2007-2.jpg), [scolopendre](https://commons.wikimedia.org/wiki/File:Giant_Redhead_Centipede_(Scolopendridae,_Scolopendra_heros)_(30247704795).jpg), [cloporte](https://commons.wikimedia.org/wiki/File:Armadillidium_vulgare_001.jpg), [salamandre géante](https://commons.wikimedia.org/wiki/File:Hellbender_Cryptobranchus_alleganiensis.jpg), [tortue d'Aldabra](https://commons.wikimedia.org/wiki/File:Aldabra.giant.tortoise.arp.jpg).

**Photos regardées le 26/12, contre les planches de profil** (Wikimedia Commons, liens seulement) :
- [Tarse d'araignée](https://commons.wikimedia.org/wiki/File:Neosparassus_Patellatus_tarsal_claw.jpg) : long, posé à plat, coude net avec l'article d'avant, griffes courbes au bout. Le nôtre a la forme et les griffes ; il lui manque les soies et la brosse sous le pied, et il est plus court.
- [Scorpions qui mangent](https://commons.wikimedia.org/w/index.php?title=Special:MediaSearch&type=image&search=scorpion+eating+prey) : corps au ras du sol, pinces devant qui tiennent la proie. Même posture chez nous ; leurs pinces sont bien plus grosses et leur corps plus large.
- [Fourmis au miel](https://commons.wikimedia.org/wiki/File:Dolichoderus_quadripunctatus_20260531_114231.jpg) (vues de dessus) : tête au bord du liquide, corps en trois boules nettes, pattes très fines. Les nôtres ont le thorax et les pattes plus épais.
- [Staphylin](https://commons.wikimedia.org/wiki/File:Ocypus_olens_qtl1.jpg) : tête, thorax et abdomen long presque de même largeur. C'est à lui que ressemble notre `scarab` allongé, pas à un scarabée.

**Limites**
- Faune de vingt : complète sur 100 graines face à `fan_wing`, et sur 12 graines face à chacun des quatre corps, brut ou à la taille d'une héritière. Mesuré le 26/12 face à `fan_wing` : aucune manquante sur 60 mondes de vingt ; sur douze mondes, 4 sur 480 à quarante espèces, 12 sur 576 à quarante-huit, 21 sur 624 à cinquante-deux (avant les nouveaux plans : 3, 10 et 20).
- Traits francs : le contrôleur du corps tient sur 200 espèces (arrêt, marche, virage, course), sans os perdu ; pas encore vus en mouvement dans Godot.
- **Hauteur et carrure ne viennent plus du niveau** (décision 298) : elles sont celles du bâti à sa masse. Une haute de niveau 0, une bipède de niveau +1 dépassent donc le joueur, ou non, selon leur animal. Les parts mesurées le 25/12 (qui tenait à la fois sa carrure et sa hauteur) n'ont plus d'objet.
- Les bâtis n'ont pas encore été vus dans Godot. En mouvement, au banc hors du jeu (26/12, pas à vitesse de croisière, 19 corps) : trépied à six pattes, glissade moyenne de 0 à 3 % du pas ; pire pied 43 % chez la scolopendre, 33 % chez une petite fourmi, 21 % chez une araignée. Deux pattes voisines se croisent par moments (araignée, scarabée, fourmi) : le rig ne connaît pas la place des pattes voisines.
- **Même défaut de pente dans l'ancien tirage** : ses corps à pattes en éventail (écart des pieds jusqu'à 6,9 fois celui des hanches) et, à moindre degré, les corps du joueur à pattes écartées (1,4 à 1,6 fois) se cabrent encore ; leur pose est gardée telle quelle.
- **Au désert, ni `wader` ni `stilt`**, à aucun niveau : leurs animaux n'y vivent pas, la table l'écrit (`never` dans `breeds.rs`). Ni `newt`, ni `hellbender`, ni `pelican`. Le cloporte n'y vit pas non plus, et il est fermé au tirage.
- `monitor`, `newt` et `hellbender` prennent toujours le galop du rig à pleine vitesse.
- Hors du lot, pas corrigé : la profondeur d'eau où une bête à pattes en arche a pied ; la voix de grillon des araignées ; la queue d'une bête à queue propre (scorpion, salamandre), remplacée en milieu amphibie.
- **Parties déjà commencées** : une partie garde la fiche des espèces déjà bâties ([especes-du-monde.md](especes-du-monde.md#une-partie-garde-ses-espèces)) : leur corps et leur robe ne changent plus quand la façon de bâtir les corps change. Les autres se refont de leur graine. Avec le gabarit de la décision 326, elle mêle donc anciens et nouveaux sabots ; une espèce pas encore bâtie peut même changer de bâti, hors des six aussi : un refus de plus ou de moins décale le tirage. La province et les traits viennent de `core_sim` : si ses tables changent les traits demandés, l'espèce est redessinée, fiche ou pas. `SPECIES_VERSION` (`species.rs`) monte à chaque changement de corps, avec une empreinte figée dans `tests/species.rs` ; elle ne touche pas `SAVE_VERSION`. Au 26/12, sur 561 graines comparées avant et après les nouveaux plans, 490 changent de stature et 501 de corps.
- **Coût du tirage** (26/12, avant la fermeture des arthropodes ; à refaire ; 600 graines, puis 12 mondes de vingt) : 22 graines refusées, comme avant ; 131 corps retirés parce que trop proches contre 355 ; aucune espèce manquante.
- **Le monde ouvert ne passe pas par `draw`** : `standing_species` laisse la niche choisir le bâti de chaque graine (régime, milieu, vitesse, défense, masse ; `Niche::breed`), et ces poids ne sont pas égaux. Les quotas ci-dessus (plans ni mammifère ni oiseau, deux avants rares) ne valent que pour les planches et les faunes de vingt.
- Têtes d'arthropode (bâtis fermés au tirage) : la bouche reste une fente sous la tête, et mandibules, crochets et pinces (deux mors qui reviennent l'un vers l'autre) sont des formes portées par la tête : elles la suivent, mais ne s'ouvrent ni ne se ferment. Les yeux composés ont le globe et l'iris d'un vertébré, sans facettes. La tête du scarabée n'a ni pelle ni dents, celle de la scolopendre n'est pas aplatie en bouclier, l'araignée n'a pas ses soies.
- **Coléoptère et scorpion trop étroits**, vus de dessus, une des raisons de leur fermeture au tirage : le tronc du coléoptère fait un cinquième environ de sa longueur (il faudrait 45 % au moins), celui du scorpion est une tige à peine plus large que sa queue. Ils n'ont plus de carrure à tenir depuis qu'ils ont leur propre masse, mais le dessin du bâti n'a pas changé. Des flancs portés plus loin (essai du 26/12) donnent des palettes séparées chez l'un, des bosses chez l'autre : il faut une vraie carapace d'un seul tenant. Celle de la tortue, en volume, part dans un correctif à part ; celle des arthropodes ira au lot R11. Le cloporte, lui, est ovale : ses quatre flancs suivent la longueur du tronc.
- **Sept paires de pattes chez la scolopendre**, accepté : une vraie en a 21 ou 23, mais une recette ne porte que 80 os.
- **Segments des arthropodes** : dessinés par la cuticule de `skin.gdshader` depuis le lot R4 ([`creatures-peau.md`](creatures-peau.md), « Cuticule »), plus par un pavage.
- D'une graine à l'autre, une espèce sur cinq environ a une proche de même plan.
- Graisse : un rayon de tronc, pas un tissu. Fourrure : une image, sans effet sur le froid. Largeur des pieds : sans effet sur la neige.
- Niveaux −2 et +2 : lot E5. Nageuses sans pattes : lot E9.
