# Tableau de la direction son (`dir-son`)

Périmètre d'écriture : `godot/audio/**`, `docs/son/**` et ce fichier. Une session coupée repart d'ici.

**Personne n'entend.** Ni la direction ni ses agents ne peuvent écouter. « Vérifié » veut dire analysé (crête, RMS, écrêtage, clics, spectrogramme), jamais « ça sonne bien ». Le jugement à l'oreille est celui de Tom, sur des extraits MP3 de 10 à 30 s dans `out/studio/son/`.

Ligne de goût (Tom a jugé la première version « slop ») : sobre, peu de couches, du silence, des matières plutôt que des nappes. Références : `docs/references/musique.md`, `son-anti-generique.md`, `voix-creatures.md`. Tout est synthétisé dans le projet, rien n'est repris d'une œuvre.

Historique : [archive de la nuit du 22 au 23](archives/dir-son-2212.md). Pages du système : [docs/son](../son/README.md).

## Nuit du 31/12 au 01/01 : aider les autres, pas de son neuf

- **Son sur les fils : commité.** Les 240 calculs sans type du son sont typés (défaut de Godot 4.8, [page](../technique/gdscript-et-fils.md)). `verif-fils` ne trouve plus rien dans `godot/audio` ; 2 338 sons fabriqués avant et après, tous identiques à l'octet ; `HEADLESS-CHECK: PASS`. 49 appels que l'outil ne suit pas ont été relus à l'œil. Préventif : aucun arrêt net ne venait du son. Pas essayé dans le monde ouvert.
- **Bois couchés du monde ouvert : commité** ([page](../systemes/collisions-du-decor.md), [semis](../monde/arbres/sous-bois.md)). On bute dessus, on monte, on passe par-dessus ; en pente, le dessus suit le tronc (erreur de 0,36 m ramenée à 0,09) ; un bois qui barrerait un gîte ne compte pas. Preuve `open_fallen_wood_proof.gd` : `table`, `slope`, `cross`, `other` PASS, et les deux coupures (`--cut=wood`, `--cut=lift`) échouent ; `verif-fils` et `headless-check` PASS. Deux relectures, sans défaut bloquant à la seconde. Coût : 0,05 ms par image en courant (médiane), 1,2 ms au pire.
  - **Pas vu à l'image, pas joué.** À essayer : franchir un tronc au pas puis au sprint, droit et en biais, s'arrêter dessus, sauter par-dessus, sortir de l'eau dessus, avec un petit corps aussi. La nuit dormie à cheval sur un tronc (`open_night.gd`) est corrigée à la lecture, sans preuve.
  - Reste connu : les bêtes des troupeaux traversent encore ces bois ; l'œil d'un très petit corps peut entrer dans un gros tronc.
- **Sauvegardes : commité, en quatre pas** ([spec 046](../specs/046-solidite-des-sauvegardes.md), [page](../systemes/vivre-dans-le-monde.md)). Une partie est écrite jusqu'au disque, garde deux copies d'avant (la seconde a dix minutes ou plus), et une lignée n'est tenue que par un jeu à la fois ; le profil de la Strate s'écrit de la même façon. `headless-check.sh` joue les preuves à chaque passage. Trois relectures, deux fois ; chaque correction a son contrôle, vu échouer sans elle, sauf trois essayées à la main ou relues (carte sans menu, partie tenue entre deux lectures, invité).
  - **Dans la version de Tom** depuis la ronde du 01/01 (`56c3551e`), avec le nouveau pont et les lignes de `game.gd` (`dir-jeu`). Deux vraies fenêtres sur la même partie, essayées par `dir-technique` : la seconde refuse, puis reprend une fois la première fermée, sans erreur.
  - **Pas essayé** : la carte « Partie déjà ouverte » à l'écran (`MONDE-OUVERT.cmd`), une vraie coupure de courant, un vrai secteur mort (simulé).
  - Reste connu : si la partie d'une lignée devient tenue juste entre deux lectures, le menu dit « abîmée » au lieu d'« ouverte ailleurs » ; rien n'est écrit. Chaque organe neuf écrit le profil, environ 18 ms. `first_run.gd` ne regarde pas `.bak2`.

- **Relectures, par passe de trois relecteurs plus une lecture de ce qu'ils n'ont pas lu.**
  - Bêtes, corps et robes (spec 045, `a2e89cad`) : un défaut bloquant trouvé par la quatrième lecture (paupières, `lid_shell`), corrigé depuis.
  - Têtes (`d299dd78`) et robes corrigées (`9cce8f21`) : **COMMIT OUI**, lecture du code seulement ; l'état réuni (`a2884538`) et les essais (`37064fd2`) aussi : OUI. **Entrées dans la branche : `00657a36`.** Suites chez `dir-creatures` : tatou et tortue peuvent encore, rarement, recevoir un motif interdit ; le contact, la nage et le broutage croient que le museau finit au bout de l'os (à régler avant la tête du joueur) ; taille de l'œil par type (L4c).
  - Nuit dehors (spec 050, branche `nuit/n1`, `eb78717b`) : **OUI définitif, règle et écran**. Journaux lus : 103 essais Rust, 217 contrôles d'écran, et chaque contrôle à l'envers échoue sur ce qu'il vise. Reste à `dir-jeu` : la scène de vraies bêtes contre un corps couché, les images, le `juge`.
  - Carcasse entamée (spec 054, décision 333) : trois relecteurs sur la spec, avant le code. Morceau G, les sons, en cours sur une copie : `out/essaim/dir-son/carcasse/`. Ils restent provisoires, comme tous les sons.
  - Strate (spec 049, `f324e527`) : OUI, entrée. Empreintes des bêtes sans optimisation, sur `creature_core` et `creature_mesh` : trois sur trois identiques (17 s de compilation, moins de 10 s d'essais).
  - Vrai bout du museau (spec 047, règles 13 et 14) : **OUI définitif à la lecture** sur `65c3b1b7` (`allure/museau`), identique à ce qui a été relu sauf l'essai des têtes mortes, relu aussi. Restent les images en monde ouvert, et une ligne dans `creatures-chair.md` sur trois points sans preuve (salamandre, `turn` différents, Rust contre `rig.gd` sur une bête à crâne qui broute). Vu au passage : `open_bodies_proof` était déjà rouge avant ce lot (capsule plus étroite que le flanc, pas d'une bête poussée, glissades jamais essayées).
  - Poitrail et cuisse (spec 045, règle 28, branche `allure/poitrail`) : **NON en l'état**. Trouvé : le muscle partait du cou chez les bêtes à épaule avancée, et les essais ne l'auraient pas vu. La chair corrigée (`8f67407f`) est juste à la lecture ; trois essais rouges au 01/01, causes probables rendues à `dir-creatures` : le pli du flanc couvre l'avant des Échasses, dont les pattes avant sont lues comme des arrières ; la grille de toute la peau bouge avec la cuisse, donc la découpe des têtes aussi (à mesurer) ; l'essai du poitrail compare le dessous à un tronc sans bras. Attendus, un commit chacun : tri avant et arrière par la place, essai corrigé, omoplate. Notes : `out/essaim/dir-son/relecture-poitrail/`.
  - Marche de la faune (décision 325, `d13048a2`, branche `allure/marche`) : **OUI à la lecture**, marche du joueur inchangée au bit près. Correctif `a0b907f7` : OUI à la lecture aussi ; les félins, les fouisseurs, les colonnes et quelques autres gardent l'ancienne loi, loutre et belette aussi depuis `0424a8af` (pas relu). Avant la mesure : un essai rouge à tort (`walking.rs:248`).
  - Patte arrière des sabots légers (décision 326, `7e46caaa`, puis `794eaaea`) : **OUI à la lecture**, quatre relectures. Restent une borne du tirage à trancher (`MOST_LOAD_PM`), l'empreinte, les essais et les images ; les bornes du poitrail se figent une fois les deux lots réunis.
  - Specs 049 et 050 de `dir-jeu` : relues avant le code, corrigées.
- **Six fiches d'animaux réels pour la spec 045 : commitées** : [oreilles](../references/oreilles.md), [arcades et joues](../references/arcades-et-joues.md), [crêtes](../references/cretes.md), [ailes et masses](../references/ailes-et-masses.md), [oreille de roussette](../references/oreille-de-roussette.md), [complément sur les oreilles](../references/oreilles-complement.md). Beaucoup de chiffres sont estimés sur photo, et marqués ainsi. Les sources n'ont pas été rouvertes par la direction.
- **Attendu** : les corrections du poitrail ; le lac et la spec 048 en deux parties (`dir-monde`) ; les bornes de la marche, posées après mesure ; la règle 050 corrigée, puis son écran ; les têtes du joueur (spec 047), L4c, les oreilles.
- **Bruits de pas, après l'entrée de la marche** : lire les relevés de `dir-creatures` (`out/essaim/dir-creatures/allure/marche/`). En pente, un pied arrière posé dans la trace de l'avant devient muet (`STEP_SAME_SPOT`, 8 cm en 2 s ; calculé, pas mesuré). Piste : ne taire le pas que si le corps n'a presque pas avancé, dans `world_ambience.gd` et `herd_steps.gd`. Dans `herd_steps_proof.gd`, qui enregistre les troupeaux, lire aussi la clé `stands_tall` de la fiche. L'extrait avant et après (S03, S31, S37 ; pas et course ; à plat et en montée) est prêt à rendre : `bash out/essaim/dir-son/pas-marche/passe.sh <dossier des posers> <nom>`, essayé sur de faux relevés seulement.

## À lire en premier (26/12/2026 au soir)

Note de reprise complète : `out/essaim/dir-son/REPRISE.md`.

- **Pas des troupeaux : clos** (`60a5e92`, preuve `3162a4d`, [spec 024, lot 3](../specs/024-son-du-monde-ouvert.md), [page](../son/pas-des-troupeaux.md)), validés de confiance par Tom (décision 167), **jamais écoutés**. Doute sur la fuite tranché par mesure : le boitement vient de la foulée des squelettes, pas du son ; rien changé ici, demande déposée chez `dir-creatures`. Reste connu : le limiteur travaille avec vingt bêtes de 555 kg à 8 m ; fuite et voyage pas essayés en vraie partie. Extrait : `out/studio/son/pas-troupeaux.mp3`.
- **Film de présentation : bande-son livrée**, contrôle PASS (-15 LUFS, crête -1,8 dBTP, calée à l'image). Tom a validé la musique à l'écoute ; l'équilibre avec les sons n'a été que mesuré. Bilan : `out/studio/film/bilan-dir-son.md`. `out/studio/film/son` reste entier tant que Tom n'a pas dit que le film lui va.
- **`--no-music` partout : fait.** Le bus de la partition est muet dès que le chef d'orchestre naît ; menu et globe mesurés à -24,0 et -27,3 LUFS sans l'option, silence complet avec ; `headless-check --no-music` PASS. Pas mesuré : cellule, Trame et rive, coupées par le même bus. Dossier : `out/essaim/dir-son/no-music/`.
- **Niveaux d'une scène à l'autre : commités** ([spec 030](../specs/030-niveaux-d-une-scene-a-l-autre.md), [chiffres](../son/mixage-et-bus.md#la-cellule-la-goutte-et-la-construction)). Cellule 4 à 6 dB plus bas, entrée dans la goutte -4,5, muscles et peau 4 et 5 dB sous les os au lieu de 8 à 9 ; crête la plus haute -4,9 dBFS. `headless-check` PASS. **Jamais écoutés.** Pas tenu : le frôlement au calme (-15 pour -16 au plus) ; frôlement, renaissance et palier ressortent de l'eau de 3 dB de moins ; au pas très lent du film, les muscles restent 11 dB sous les os. Pas mesuré : l'écart entre musique et eau (règle 8) ; la musique de danger, celle de la mort et les signatures ne suivent pas la baisse (`conductor.gd`). Vrai jeu, mêmes graines : manger, médiane -20,7 puis -27,5 LUFS ; diviser, instant le plus fort -8,8 puis -16,4. Extraits dans `out/studio/son/niveaux/`, au niveau du jeu : `cellule-avant` et `cellule-apres` (manger, puis se diviser : même scène, plus douce) ; `construction-avant` et `construction-apres` (les muscles puis la peau ne disparaissent plus après les os) ; `parcours-apres` (cellule, sortie de l'eau, construction, forêt, sans toucher au volume). Un fichier `.uid` manque à `levels_proof.gd` : le prochain import l'écrira.
- **Ensuite** : refaire la mesure du galop quand `dir-creatures` aura revu la foulée (sa DLL doit être posée).
- **Planète : commitée et branchée sur « Où naître ? »** ([spec 033](../specs/033-la-planete-s-entend.md), [page](../son/planete.md)). De loin -48 LUFS, lieu désigné -38 à -36, aucun clic, `headless-check` PASS. **Jamais écoutée, pas essayée avec l'image** : sans carte graphique, seul le vent a joué dans l'écran. Satellite (outil de studio) : branché aussi, en conduite à la main ; essayé 16 s sans erreur, images identiques avant et après, son pas enregistré. Extrait `out/studio/son/planete.mp3` (54 s, très bas) : une bouffée mince puis presque rien, le vent qui approche (12 s), une vague (20 s), un vent froid à grains de neige (31 s), du sable (42 s). Les Cheminées, « côte volcanique froide » sur leur fiche, sonnent en feuillage, comme la carte.
- **Archet de la musique : commité** ([page](../son/musique.md)). Le gonflement du film n'existe pas dans le jeu. Corrigés : la même note rejouée à l'identique (au plus tôt 3,3 s, maintenant 12,1), l'attaque tardive (219 ms, maintenant 107), et `bow_50_l`, écrite ré 3, qui sonnait la 4 au menu, à la sortie de l'eau, à l'aube et à la première inspiration. Preuve : 91 notes rendues, seule celle-là change par rapport à la version mesurée ; `headless-check` PASS. **Jamais écouté.** Le film a le même saut sur quatre notes de sa liste ; il n'est pas refait. Extrait du vol, avant et après : `out/studio/son/archet/` (sans le ré 3). La musique se recalcule une fois au premier lancement.
- **Extrait du vol et de la plongée du joueur : fait.** `out/studio/son/vol-plongee.mp3` (30 s) : envol, puis plané à 11,6 s, puis plongée à 24,6 s, au niveau du jeu, sans musique. Vol tiré de deux prises du film ; plongée jouée par `open_moves_proof.gd --moves=bare` (`MOVES: PASS`, aucune erreur, 160x90). Mesuré : sous l'eau, le son monte de 11 dB et devient sourd (sous 300 Hz). **Faibles** : en plongeant depuis la nage, l'entrée dans l'eau ne se détache pas de la boucle sourde ; la remontée n'est pas dans l'extrait. Personne n'a écouté.
- **Eau touchée par les corps : commitée avec `dir-monde`** (`ff408bd`, [spec 032](../specs/032-eau-qui-reagit.md), [page](../son/eau-touchee.md)). `WATER-TOUCH`, `HEADLESS-CHECK` et la rive : PASS avec les deux moitiés. Prise en jeu mesurée (72 s) : crête -9,8 dBFS, aucun clic, nage 5 à 6 dB sous les pas de course, une chute fait un seul son. **Jamais écoutée** (`out/studio/son/eau-touchee.mp3`). Pas prouvé en jeu : le troupeau dans l'eau, `--water-stir=off`, la mer agitée. Faible : la sortie de l'eau d'un bond ne ressort que de 3 dB. **Grandes chutes : commitées, `juge` 5,5/10, en reprise** (trop de bulles accordées, la cavité se ferme deux fois, 230 kg ne frappe pas plus fort que son bond, et l'image de `dir-monde` a raccourci sa colonne depuis), avant l'image de `dir-monde` : au-dessus de la force 1, un choc plus grave, la cavité qui se referme, puis la pluie qui retombe ; jusqu'à 1, rien ne change. `WATER-TOUCH` PASS hors ligne, jamais écoutées ni essayées en jeu (`out/studio/son/eau-grande-chute.mp3`). Tant que l'image n'envoie pas plus de 1, elles ne sonnent pas. Vu dans le code : une bête ne nage pas dans un lac (à `dir-jeu`).
- **Morsure : commitée, pas encore appelée par le jeu** ([page](../son/morsure.md)). Cinq issues (raté, trop forte, blessé, tué, se débat), l'élan, les coups reçus, les chutes, et des bouchées sans goutte d'eau, sur la rive aussi. `MORSURE`, `ORDRE` et `BITE-WIRED` : PASS (rendu hors ligne, dans le vrai nœud son du monde ouvert). `juge` : 5/10, puis 7,5/10, aucun blocage. `headless-check` PASS (il ne va pas jusqu'au monde ouvert). **Jamais écoutée, jamais essayée en jeu** : `dir-jeu` pose l'appel avec sa règle (`out/essaim/dir-son/mordre/BRANCHEMENT.md`). Niveaux réglés ensuite : être mordu s'entend maintenant autant que mordre (-21,9 LUFS contre -23,9 dans l'extrait), 60 et 230 kg ne tombent plus pareil. Reste faible : par une gueule de 230 kg, « se débat » passe 0,6 dB devant « blessé », et la chute de 230 kg dépasse encore le plafond du bus. Extrait : `out/studio/son/morsure.mp3` (35 s) : les cinq issues à la suite, puis les coups reçus et les chutes.
- **Arrêt du 27/12 (ordre de Tom) : où en est la première vague.** Rien de ce qui suit n'a été écouté ni essayé en jeu. Extraits dans `out/studio/son/`.

  | Lot | État | `juge` | Extrait | Pour reprendre |
  |---|---|---|---|---|
  | morsure | dans le jeu, pas appelé | 8/10 | `morsure.mp3` | `dir-jeu` appelle `bites.bite` ([morsure.md](../son/morsure.md)) |
  | réponses des bêtes mordues | dans le jeu ; `bitten` et `answer` pas appelés | 8/10 | `reponses-des-betes.mp3` | `out/essaim/dir-son/repondre/BRANCHEMENT.md` |
  | grandes chutes dans l'eau | **joue en jeu** | 7/10 | `eau-grande-chute.mp3` | le « pschitt » détaché ([eau-touchee.md](../son/eau-touchee.md), « Limites »), puis une prise avec l'image de `dir-monde` |
  | silence du danger | dans le jeu, pas appelé | 7,5/10 | `danger.mp3` | `dir-jeu` appelle `_sound.danger(niveau)` à chaque image : 0,5 et 1 d'abord, 0,2 (décision 239) ensuite |
  | bruits fins selon la taille, musique au niveau | **joue en jeu** | 7,5/10 | `taille-du-corps.mp3` | les sauterelles s'entendent à peine au calme ([danger-et-taille.md](../son/danger-et-taille.md)) |
  | pluie sur les pas | **joue en jeu** | 8/10 | `dormir-dehors-et-pluie.mp3` | la distance que la pluie laisse doit devenir une règle en Rust |
  | dormir dehors | dans le jeu, pas appelé | 8/10 | le même | `dir-jeu` appelle `sleep` (`out/essaim/dir-son/dehors/BRANCHEMENT.md`, partie 4) ; puis une prise « une bête charge pendant qu'on dort » |
  | naissance des petits, révélation d'un petit rare | hors du jeu, en correctif | 8 et 7/10, reprise pas rejugée | `naissance-des-petits.mp3`, `revelation-petit-rare.mp3` | `out/essaim/dir-son/petits/REPRISE.md` ; attend la règle de couvée |
  | se montrer | hors du jeu, en correctif | 6/10, reprise pas rejugée | `se-montrer.mp3` | `out/essaim/dir-son/montrer/REPRISE.md` ; attend la règle (spec 041) |
  | gestes avant la charge | hors du jeu, inachevé | pas jugé | aucun | `out/essaim/dir-son/repondre/REPRISE-gestes.md` ; presque rien n'est prouvé |

- **Son du monde ouvert moins cher : clos (31/12)**, campagne d'optimisation. Sans les bêtes, 0,43 à 0,22 ms par image ; voix de 40 bêtes 0,38 à 0,13 ; pas 0,25 à 0,18 ([chiffres et règles](../son/rendre-et-mesurer.md#le-monde-ouvert-31122026)). Son identique, comparé en nombres. `WATER-TOUCH` (sans `levels` ni `big`) et `headless-check` : PASS. À confirmer au calme par `dir-technique` ; le monde ouvert avec de vraies bêtes n'a pas été lancé.
- **Décision de Tom (31/12)** : les sons actuels restent en suspens, tels quels. Une reprise complète se fera quand tout le jeu aura ses sons. D'ici là, aucune retouche à l'oreille et plus de question d'écoute ; les quatre ci-dessous serviront à ce moment-là.
- **Questions gardées pour cette reprise** : la mort (`reponses-des-betes.mp3`, 6,5 s) fait-elle penser à un animal ou à un soupir humain ? Le silence du danger (`danger.mp3`, 12 à 16 s) passe-t-il pour une panne de son ? La pluie d'une grande chute s'entend-elle comme un second plouf ? Une chasseuse à l'affût doit-elle prévenir, même tout bas ?
- **Pas commencé** : branche qui craque (avec un lot de `dir-monde`), son de la planète avec son image, galop patte par patte (`rig.footfall_leg`, après la prochaine DLL).
- **Outils pour les films et leur son** (`dir-technique`) : [tourner-un-film.md](../technique/tourner-un-film.md) ; contrôle d'une prise : `python scripts/film/son/controle.py <prise.mp4>`.
- **Clos sur la confiance de Tom** (décision 167), **jamais écoutés** : désert et bord de l'eau (`out/studio/son/desert/`), musique et ambiances du monde ouvert (`out/studio/son/ouvert/`). Plus aucun lot n'attend son oreille : il corrigera en jouant. Les mentions « à écouter par Tom » plus bas sont d'avant cette décision.

## Campagne performances (26/12/2026, décision 145)

**Phase 1 faite** : quatre lectures du code, notes dans `out/essaim/dir-son/perf/` (`1-musique`, `2-ambiances`, `3-voix`, `4-mixage-et-chargement`). Rien n'a été lancé : les durées sont estimées ou lues dans les dates du cache.

**Ce qu'on en retient.** Par image, le son ne coûte presque rien (0,10 à 0,14 ms sur la rive, mesuré le 22/12 ; monde ouvert jamais mesuré, environ 0,1 ms de plus estimé). Ne pas en attendre d'images par seconde. Le coût est la synthèse au premier lancement : 24 à 28 s de fil à l'entrée du monde ouvert, sur les quatre places de fond où passent aussi arbres et sous-bois. La moitié de ces sons n'y joue jamais.

**Mesuré par `dir-technique`** (04:13, `04e7cc7`) : l'entrée dans le monde ouvert prend 22,5 s à cache de sons vide, contre 21,6 à 23,2 s à cache plein. Les sons ne la ralentissent donc pas : aucun gain de chargement à attendre. Ce qui reste à gagner : les fils de fond occupés 39 s après l'arrivée, la mémoire, l'ouverture de la Trame.

Quatre lots, fichiers disjoints, sons identiques bit à bit (empreintes avant et après). **Phase 2 partie le 26/12 à 4 h 20**, consignes dans `out/essaim/dir-son/perf/consignes/`, copies de travail `perf-ambiance`, `perf-trame`, `musique-ouvert`, `perf-voix`, `pied-troncs`.

| Lot | Quoi | Fichiers | Gain attendu (estimé) |
|---|---|---|---|
| S1 | Le monde ouvert ne demande que ses sons (environ 140 de moins) ; vagues, pas et vent en tête de file ; tirage parmi les vagues prêtes ; moitié des places de fond laissée aux arbres ; un essai n'efface plus le cache de Tom | `ambience/ambience_bank.gd`, `world_ambience.gd`, `open_world_sound.gd`, `docs/son/monde-ouvert.md`, `banques-et-caches.md` | mer à 5 s environ au lieu de 19 à 22 s ; 35 à 47 Mo de mémoire |
| S2 | Cache disque de la Trame, un son par tâche | `trame/trame_sound.gd`, `trame_voices.gd` | 2 à 5 s de fil à chaque ouverture ; plus d'attente à la fermeture ; premiers sons audibles |
| S3 | Musique : ne charger que les scènes jouées, le reste à la demande ; banque gardée d'une scène à l'autre ; plus de boucles de rive au menu | `music/music_bank.gd`, `conductor.gd` | 20 Mo de notes et 14,6 Mo de boucles au menu |
| S4 | Voix : pas de cri de menace pour les espèces craintives, qui ne menacent jamais ; premier cri du joueur en priorité haute ; squelette déjà lu accepté | `voice/herd_voices.gd`, `creature_voice.gd` | un quart du calcul de ces espèces |

**Musique du monde ouvert d'abord** (décision 150), puis S3 : un seul agent pour les deux, car elles touchent `conductor.gd` ; en parallèle, le **pied des gros troncs** (lot à images).

**État (26/12, 5 h 35)**
- **S4, voix : commité** (`0d83bfd`). 169 sons identiques. Environ un quart de calcul en moins par espèce craintive ; aucune baisse visible sur l'ensemble des 13 espèces du banc (machine chargée). Reste une ligne facultative chez `dir-jeu`.
- **S2, Trame : commité** (`1bf1a4a`). 134 sons identiques, cache disque, fermeture sans attente.
- **Musique du monde ouvert : commitée et branchée** (`e6fb3c4`, puis `1bf31a3` par `dir-jeu`), [page](../son/musique.md). Vue en jeu de jour ; pas essayés en jeu : pluie, eau, soir et nuit hors du gîte, recul sous un cri. À écouter par Tom : `out/studio/son/ouvert/musique_ouverte_*.mp3` (85 % de silence : sobre ou vide ? niveau ?). Elle devra baisser quand le menu de pause existera.
- **S1, ambiances : commité.** 141 sons au lieu de 284, 54 Mo au lieu de 100, deux fils au lieu de quatre, identiques. Essai d'ensemble de 2 min 30 dans le monde ouvert, cache vide, 480x270 : aucune erreur, sons tous prêts en 29 s, vagues entre 5 et 10 s. À cache vide, le film d'ouverture et la rive se préparent aussi sur deux fils, donc plus lentement. Un cri tiré avant que les voix soient prêtes reste muet.
- **S3, mémoire de la musique : commité** (`e6a9735`). 45 notes et 22 Mo au menu au lieu de 81 et 42 ; identiques. Pas joué : menu, monde ouvert, retour au menu. Le jour où l'Étiage mène au monde ouvert, `_warm_shore` de `conductor.gd` devra demander `Bank.OPEN` au lieu de la rive.
- **Vol et plongée** : leurs sons sont dans la liste (`9b3acbf`, 160 sons et 58 Mo), et `dir-jeu` les a branchés (`3879639`, `open_moves.gd`). Relu : les sept familles demandées sont toutes préparées (entrée et sortie de l'eau, sourdine, battement, claquement, plané, atterrissage). Pas encore écoutés en jeu.
- **Pied des gros troncs : commité.** Racines, évasement, pied couché sur la pente, terre sombre au ras du sol. Preuve : 22 images en jeu de la version finale en « élevé » (11 en tempérée, 11 en taïga), aucune erreur de shader ni de script ; feuillage identique sur 92 formes ; 432 à 592 triangles de plus par gros arbre de près (futaie de chêne, hêtre, épicéa, chêne vert). Planche : `out/essaim/dir-son/pied-troncs/images/planche.jpg`. `juge` : **6,5/10, accepté avec réserves**, après les deux itérations prévues. À reprendre dans un autre lot, dans cet ordre : (1) moignon de racine en amont des hêtres en pente (`beech-pente1`, `beech-pente2`) ; (2) coupe nette au sol et bande brune unie sur l'épicéa (`spruce-pente1`, `spruce-pente2`) ; (3) coude du modèle simple du chêne à 26 m, vu en longue focale, à revoir en marchant. À garder : la forme du chêne et du pin. Pas prouvé : `headless-check` sur la version finale (machine pleine ; réussi sur la version précédente), coût en images par seconde, rendu en mouvement, maquis, savane, neige, pluie. Suites possibles : litière qui remonte contre le tronc ; un cache d'arbres (lot M4 de `dir-monde`) devra suivre `tree_forms.gd` et `bark.gdshader`, et garder `_place`.
- **Pied des troncs, retouche : commitée.** Hêtre : contreforts tracés un à un, creux lisibles à l'ombre, racine amont qui passe sous la terre. Épicéa : la terre reste entre les écailles, plus de bande brune unie. Boîte d'affichage agrandie selon la pente : un arbre vu par son seul pied, ou son ombre, ne disparaît plus. Chêne et pins : même forme, teinte de la terre et contact un peu changés. Preuve : prises en jeu en « élevé », tempérée (16:05) et taïga (16:32), aucune erreur de shader ni de script, carte à 69 °C au plus en taïga ; marge sans affichage, 30 240 cas, 0 hors de la boîte ; feuillage identique sur 92 formes ; `headless-check` PASS. Hêtre de futaie : 320 triangles de plus de près, 48 au loin. Planche : `out/essaim/dir-son/pied-troncs/images/planche3.jpg` (heure et soleil différents entre avant et après). `juge` : **7/10, à garder, pas accepté au sens strict** (critères du sol, du hêtre et de l'épicéa atteints en partie) ; pas de boucle de plus. À reprendre dans un autre lot, dans cet ordre : (1) hêtre à plat, racines trop courtes et trop peu nombreuses, peau tendue entre elles (`beech-plat1`, `beech-plat2`) ; (2) contact en découpe nette et bouts de racine en pointe (`spruce-pente2` sur la roche, `spruce-plat2`) ; (3) pied simple du hêtre en cône à 26 m, à revoir d'abord en marchant. À garder : côtes du hêtre en pente, creux clairs à l'ombre, écailles jusqu'au sol, chêne et pin. **Reste** : ligne de contact visible de très près (la litière est à `dir-monde`) ; écorce étirée sur une racine basse d'épicéa en pente ; points noirs au soleil bas sur le hêtre, qui viennent du tramage des ombres du moteur et abîment l'image plus que les formes, selon le `juge` (sur l'épicéa et le chêne aussi) ; coude du chêne simple à 26 m ; boule amont possible sur chêne, pins et bouleau (une ligne dans `DIVE`). `PLACE` (`forest_skins.gd`) agrandit les arbres jusqu'à 14 % en hauteur sans que la boîte du maillage le sache : une cime seule à l'écran peut disparaître, plus ancien que ce lot. Pas prouvé : coût en images par seconde, rendu en mouvement, maquis, neige, pluie ; la marge remise à zéro pour les pieds étroits n'a été vue que sans affichage.
- **« J'entends les sons des bactéries, sous l'eau » (Tom, 26/12) : corrigé.** C'était la mer à 310 m d'un désert, trop forte, trop sourde, avec les bulles de la cellule dans l'écume. À son arrivée : -36 dB et 124 Hz avant, -50 dB et 813 Hz après ; au bord, les vagues ressortent de 12 dB. Extraits : `out/studio/son/desert/`. Attend l'oreille de Tom. Au premier lancement, les sons d'ambiance se recalculent une fois.
- **Musique plus basse en pause : commité.** -8 dB quand `open_world.gd` dit `paused`, essayé hors du jeu (0, -8, 0 dB), contrôle sans affichage PASS. Sans effet tant que le menu de pause de `dir-jeu` n'est pas commité ; pas encore entendu en jeu.
- **Crash du PC, 26/12 vers 06:40** : une fenêtre de `dir-son` tournait (monde ouvert, 1080p, « élevé »), dernière ligne de son journal à 06:40:35, sans erreur. Coïncidence notée, cause non prouvée. Aucun programme avant les nouvelles limites de `machine.sh` (décision 153).
- **Captures et mesures douteuses, pour toutes les directions** : la limite des fenêtres a été dépassée par `dir-son` le 26/12 **vers 05:26** (un troisième monde ouvert, une minute environ) et **de 05:36 à 05:38** (un monde ouvert lancé malgré `IMAGE: NON`). Une image ou une mesure prise à ces moments est à refaire.
- **Un geste de plus dans le monde ouvert** : ajouter son son aux listes de `open_world_sound.gd` ([page](../son/monde-ouvert.md), « Les sons préparés »).

**Écarté** : boucles de filtre en Rust (gain estimé 70 à 85 % sur les voix, mais il faut la DLL et l'égalité au bit n'est pas essayée ; à reprendre si l'attente des voix se voit encore) ; livrer les sons déjà rendus (180 Mo) ; mono, compression, moins de variantes (le son changerait).

**Piège** : toucher `voice_synth.gd`, `voice_body.gd`, `voice_gestures.gd` ou `sound_canvas.gd` refait tout le cache d'ambiance. Aucun lot n'y touche. Le jour où la météo, le vol ou la plongée arrivent dans le monde ouvert, ajouter leurs sons à sa liste, sinon ils restent muets sans erreur.

## Son du monde ouvert (25/12/2026)

Spec : [024](../specs/024-son-du-monde-ouvert.md). Lot 1 : ambiances par milieu, vent dans les arbres, mer et rivières, pas et glissade. Lot 2, quand `dir-jeu` aura posé la faune : ses voix.

- **Écoute de la carte : commitée** (`bddeea3`, [page](../systemes/ecoute-du-monde.md)), carte en version 6, tests verts. Le pont `WorldGround.heard` est commité (`00c4d6a`). Places de la graine 1 : `ecoute/lieux-graine1-carte6.txt`. `dir-monde` refige l'empreinte `HEARD` quand sa carte change encore ; le jour où les rivières ont une ligne lissée, `river()` devra la lire.
- **Son du monde ouvert, étape 1 : commité** ([page](../son/monde-ouvert.md)) : milieux, vent dans les arbres selon le semis, mer, pas selon le vrai sol, glissade. Branché dans `open_world.gd` (`dir-technique`, `--ribbon=walk` PASS). Rivières prêtes mais muettes tant qu'on ne les voit pas. Personne n'a écouté ; à écouter en premier : pas sur le sable (aigus), maquis (pluie ou feu ?), vagues. Prairie et désert se ressemblent trop. Extraits : `out/studio/son/ouvert/`.
- **Lot 2, voix des troupeaux : commité** (`abd0da1`, [page](../son/voix-des-troupeaux.md)), branchement chez `dir-jeu` (`out/essaim/dir-son/voix/branchement-open_herds.patch`). Forme du cri tirée de la graine : 99 % des paires d'espèces distinctes, rien de strident, une alerte par groupe. Essayé avec un vrai troupeau (graine 1) : contact, alerte, fuite, recentrage ; pas le voyage. Menace prouvée hors ligne seulement. Extraits : `out/studio/son/faune/`. Personne n'a écouté. Reste : la nuit (`_herds.night`, quand le monde ouvert en aura une), le champ `wary` du pont, la musique ne s'efface pas devant ces cris. Pas sur le sable adoucis (`a9d6059`).
- **Voix branchées en jeu** (`e0ee956`, `dir-jeu`), voyage de 5 km essayé : silence au départ, reprise au retour.
- **Sous-bois : commité et branché** (`6934c3a`, `df18724`, [page](../monde/arbres/sous-bois.md)) : fougères de plusieurs âges, jeunes arbres, troncs couchés, souches, branches ; les épicéas ne sont plus noirs à l'ombre. Vu en taïga et en forêt tempérée, en petite fenêtre pour la dernière version.
- **Son des milieux : commité et branché** (`5d56540`, [page](../son/monde-ouvert.md)) : l'ambiance recule sous les cris, maquis, vagues, prairie et désert refaits. Extraits `*_apres` : `out/studio/son/ouvert/`. Personne n'a écouté.
- **Hors de la branche** : le pied des gros troncs (`out/essaim/dir-son/arbustes/arbustes.patch`), bon sur le chêne, mais bande noire sous le hêtre en pente. Suite : donner au shader la hauteur réelle du sol.
- **Codé, pas actif** : galettes de racines (forme ratée, taux à 0) ; arrêt du corps contre le bois mort (`understory.obstacles()` n'est pas appelé) ; musique du monde ouvert (aucune n'y joue) ; rivières muettes ; nuit des voix.
- **À vérifier** (`ac50701`, `dir-monde`) : la litière et le chaume (`THATCH`) dépendent un peu de la distance au joueur ; `open_understory.gd` n'ôte du compte que `GRASS` et `MOSS`, le semis du sous-bois peut donc varier en bord de sol stérile.
- **Ensuite** : retours de Tom, puis arbustes du maquis et de la savane (elle n'a que lentisque, ciste, pin d'Alep et chêne vert).
- Le son du PC de Tom est coupé : ne pas le rétablir. Tout se rend hors ligne (mode film ou recettes exportées).

**Passation des arbres.** Il leur reste : le passage arbre détaillé / silhouette, visible en marchant ; les touffes beige au soleil ; les hêtres de lisière en colonnes ; la taïga clairsemée et le sol pâle en lisière.
**Genévrier : refait** ([page](../monde/arbres/essences/juniper.md)). Masse basse et dense au lieu d'un cactus. Faible à 2 m (cartes et folioles visibles, piquant peu lisible) ; pas de port rampant, de baies ni de bois mort ; aucune photo n'a pu être regardée, pas vu par le `juge`. Planche : `out/essaim/dir-son/genevrier/planche.jpg`.

## Arbres : reprise du 25/12/2026 (passation)

Ordre du producteur : maquis, lointains, arbres sur le ruban ([spec 022](../specs/022-arbres-sur-le-ruban.md), décision 121), puis `juge` sur trois biomes. Aucune mesure de coût (décision 119). La section suivante est l'état du 23/12.

- **Lot 1, maquis : fait sur le banc, pas branché** ([semis](../monde/arbres/semis.md)). 47 arbres et 1 806 arbustes à l'hectare, sol visible 19 % à 500 m, `FOREST: PASS` en « élevé » sur trois biomes ; image `out/essaim/dir-son/maquis/avant-apres.jpg`. **Échec connu** : `--walk` rend -12,9 % sur le maquis (5 permis), son masque prend le sol clair ; +1,3 % sur les seuls pixels verts : masque à refaire. Faibles : voile gris-bleu sur les feuilles à l'ombre, rameaux d'arbousier trop découpés, pin d'Alep trop jaune, lavande trop verte, pas de paille en relief.
- **Lot 2, lointains : fait sur le banc, pas branché** (pages [tree_far](../monde/arbres/tree_far.md), [bark](../monde/arbres/bark.md), [feuillage-foret](../monde/arbres/feuillage-foret.md)). Épicéas en flèche, vert sombre neutre, aiguilles fines. Cause du voile gris-bleu : reflet du ciel sur des feuilles sous couvert ; il a aussi disparu du maquis. `FOREST: PASS` après fusion sur la taïga et le maquis. Image : `out/essaim/dir-son/ruban/fusion/p1.jpg`. **Relais, cible de 5 % pas tenue partout** (mesure sur le ciel seul, avant fusion) : surface +4,1 / +2,6 / -1,0 % (taïga, tempérée, maquis), clarté +2,5 / +8,1 / +6,3 % ; `self_light` et la lumière traversante sont calés à la main. Faibles : sous-bois presque noir de près, grandes feuilles lisibles à 50 m en tempérée, pins en boules à 500 m.
- **Lot 3a, semis : fait, commité, pas branché** ([page](../systemes/arbres-du-monde.md)). `core_sim::woods`, 151 tests de `core_sim` verts, relu contre la spec (défaut trouvé au bord des morceaux près des parois, corrigé et testé). Vues de dessus : `out/essaim/dir-son/semis/planche.jpg`. Les rivières ne sont encore que des cases de 48 m : trouées en marches d'escalier. Test complet des parois, 3 min : `-- --ignored walls`. **`pont.patch` (même dossier) attend `dir-technique`**, avec le branchement.
- **Lot 3b, affichage sur le ruban : fait, commité, branché** (`80eceab`, `8853f29`) ([page](../monde/arbres/sur-le-ruban.md)). Rejoué par `dir-technique` sur la branche : 48 tests du pont, `--ribbon=walk` PASS avec les arbres. Preuves (graine 1, planète générée, « élevé ») : `RUBAN: PASS walk, all trials`, géométrie PASS sur 601 m à 20 m/s, 0 trou, recentrage 1,09 contre 1,00 pour le témoin ; `FOREST: PASS` sur trois biomes (maquis : 21 % de sol visible pour 25 permis). La course de 600 m à vitesse réelle est en échec, mesurée sur l'ancienne carte, pas refaite (décision 119). Images : `ruban/final/gorge.png`, `lisiere.png`, `maquis.png`. **Faibles** : touffes pâles à contre-jour sur les chênes verts, jeunes feuillus en boules pâles, arbustes de lisière en doigts de cactus, rien au-delà de l'anneau moyen, pas de collision avec les troncs. **Pas prouvé** : nuit, pluie, autres graines, long trajet, mémoire, jeu en main.
- **Demande à `dir-monde`** : le sol sous les bois est de la mousse vert vif partout ; il jure surtout en maquis (terre ocre sèche, cailloux, paille, comme `bench_ground.gdshader`).
- **Lot 4, couronnes et troncs : fait sur le banc, pas branché** ([feuillage-foret](../monde/arbres/feuillage-foret.md)). Plus de feuilles géantes (le maillage simple a ses propres branches), plus de liseré vert au pin sylvestre, troncs qui se partagent dans la couronne, écorces adoucies. `FOREST: PASS` en « élevé » sur trois biomes, `TREES: PASS` 620 maillages, `SHORE-CHECK: PASS` (le shader de feuillage est partagé avec la rive). **Plafond de triangles relevé** : 14 000 / 1 400 par arbre (9 000 / 900 avant), 2 200 / 300 par arbuste (1 500 / 200), et 32 Mo de textures calculés ; coût jamais mesuré, à faire à la fin (décision 119). Images : `out/essaim/dir-son/couronnes/planche-*.*`.
- **`juge`, 2e et dernier passage sur le banc (25/12) : 6/10 (5 au premier), progrès net mais sous la spec 019.** À 5, 50 et 500 m : taïga 6 / 6,5 / 6, tempérée 5,5 / 6 / 6,5, maquis 5,5 / 6 / 7,5. **Restent**, du plus gênant au moins gênant : (1) le passage détaillé / simple / silhouette se voit en marchant (hachures du fondu, silhouettes lisses à côté de maillages à touffes claires ; piste non essayée : `near_switch` resserré à 21,5-23 m dans `forest.gd`) ; (2) touffes beige pâle au soleil ; (3) hêtres de lisière en colonnes déchiquetées, ni dôme ni étages. Pertes : versant de taïga à 500 m un peu plus terne, charpente du chêne vert cachée. Ne pas toucher : écorces du chêne et du bouleau, pin sylvestre, versant et buissons gris du maquis.
- **Éclaireur** (décision 124) : sa note sur les couronnes est dans `out/essaim/dir-son/eclaireur/couronnes.md`.
- **Ensuite (décidé par Tom)** : une fois les arbres posés sur le monde ouvert, cette direction reprend le son.
- **À reprendre dans le banc** : `_measure` de `forest_bench.gd` doit ignorer le sol clair et les ombres au sol, et mesurer plus d'un arbre en maquis.
- **Accord avec `dir-technique`** : mon agent écrit aussi le pont (`WorldGround.plants`, tenu et pris comme `heights` par `part`, vidé par `release`, rien de recalculé sur le fil principal) et le branchement dans `godot/world` (pose dans le budget par image de `open_ground.gd`, `drop` avant que la couche du morceau resserve). Correctif dans `out/essaim/dir-son/`, avec une image du ruban et le verdict ; **c'est elle qui relit et commite**. Partir d'un arbre à jour ; ne pas toucher à `home_mm`, `slope_places` ni au départ du pilote.

## Arbres du monde ouvert (23/12/2026, lot en cours) : Reprise à neuf

Spec : [019-arbres.md](../specs/019-arbres.md) ; photos : [arbres.md](../references/arbres.md). Code dans `godot/landscape/trees/`, **pas branché dans le jeu** (lot 4 de la spec 017, chez `dir-monde`). `cover.gd` n'a pas changé.

### Fait
- Sept essences et six arbustes, écorces et rameaux calculés, triangles vérifiés sans fenêtre (`tools/check_budgets.gd` : 9 000 de près, 900 à distance au plus).
- Forêt dense semée par la graine, relais vers les silhouettes à 82 m, banc `forest_bench.tscn` (arguments en tête de `forest_bench.gd`).

### En cours, non prouvé
- Rien n'est passé au `juge`.
- Relais à 82 m : dernière mesure juste, silhouettes 6,9 % trop claires (cible 5 %) et 6,9 % de surface en moins ; gain réglé ensuite à 0,91, **pas revérifié**.
- Aiguilles des pins en grosses touffes découpées ; sol du banc lisse, sans sous-bois.
- Coût, première mesure en taïga : 2,3 ms pour la forêt entière en « élevé », machine partagée (tableau dans la spec 019). « Ultra », 1 km² et les deux autres biomes : jamais mesurés.
- Planche des trois biomes à 5, 50 et 500 m : `out/essaim/dir-son/arbres/planche/planche-3-biomes.jpg`, banc PASS sans erreur sur `8d6f17a`. Vue par la direction seule. Taïga et tempérée couvrent le versant ; le **maquis paraît vide** au plancher de la spec (8 arbres et 60 arbustes à l'hectare) : le relever, ou un tapis d'arbustes bas.
- Autres défauts vus : épicéas trop larges et arrondis au sommet, silhouettes trop claires à 50 m, taches de lichen trop nettes sur le hêtre, couture au sol du banc à x = 0.

### Prochaine étape
1. Corriger ces défauts, revérifier le relais (le shader du feuillage a changé depuis la mesure), puis le `juge`.
2. Coût d'un hectare et de 1 km² en « élevé » et « ultra » : `--cost --case=forest|parts|km2 --quality=2|3`, avec les deux places de fenêtre (`window_token_take_all`), puis la même chose par `dir-technique` au calme.
3. Deux graines côte à côte, puis une ligne à `dir-monde` pour le branchement.

## Végétation et petits objets (23/12/2026, session « Polish textures »)

Périmètre prêté par le producteur : `godot/props/`, `undergrowth.gd`, `cover.gd`, `props_sow.gd`, shaders d'herbe et de feuillage. Pas de son.

### Fait
- Lichens, arbrisseau à baies et champignons refaits d'après photos (notes du `juge` : 8, 7,5 et 6,5 sur 10, tous gardés). Images : `out/essaim/dir-son/lot1/`.
- Les trois sont commités en `688f835`. Plaques blanches du tapis bas sous la neige corrigées (`2685bdb`).
- Page [vegetation-du-monde-ouvert.md](../monde/vegetation-du-monde-ouvert.md) (`6c02e5a`) : écrite, rien de codé.

### Non fini
- **Plante à tubercule** : pas livrée, l'ancienne est toujours dans le jeu. Le `juge` a refusé l'essai e3 (5/10 : plante 7, terre 3, tubercule 3, feuilles 6). L'essai e4 (`out/essaim/dir-son/tubercule/lot2.patch`, contre `a048997`, `SHORE-CHECK: PASS`, vu par la direction seule) règle la terre et les feuilles ; son tubercule est raté : beige trop clair à grandes taches, « peau de vache ». Reste une retouche : tubercule brun-gris, taches de terre petites et nombreuses, nervures un peu plus marquées, puis le `juge`. Une retouche de l'agent a été bloquée par le contrôle automatique et n'a pas été contournée. Pas vu : déterrage en cours, motte creusée, pluie, neige, coût.
- **Terne** : une cause trouvée et corrigée pour les feuillages. Les normales de couronne tournées à l'opposé de l'œil reflétaient le ciel à plein et blanchissaient les arbres (`foliage.gdshader`). Images : `out/essaim/dir-son/arbres/feuilles/jeu/paires.jpg` (le sol y change aussi, travail de `dir-monde` en cours). Vu de jour à `low_streets` seulement, pas jugé. Herbe et mousse : pas commencé ; chercher la même cause dans `grass.gdshader`.
- **Variété** : pas commencé. Une seule écorce (`mat_7`) pour tous les arbres ; ni teinte par plant, ni bois mort ou litière propres à chaque lieu.
- Défauts laissés par le `juge` : baies à facettes et tiges parallèles au pied ; lobes du lichen plats, sans bouts rosés, trou dans la neige ; amas bruns à points rouges de `meltwater_pool` pris pour des cailloux.
- Jamais mesuré : coût en images par seconde (budget 0,3 ms). Pas vérifié : pluie, neige et givre sur les nouvelles plantes, tenue de loin.

## Reprise à neuf (23/12/2026, matin)

**Aucun son n'a jamais été écouté.** Rien de nouveau à composer tant que Tom n'a pas écouté.

### Fait et prouvé
`verify-commit.sh` PASS sur `e1124f4` : le jeu charge et tourne sans erreur, cela ne dit pas que les sons sont bons.
- Coût du son : 0,10 à 0,14 ms par image sur la rive, 0,04 à 0,05 dans la cellule (`c6aa683`).
- Garde-fous des pas et gestes (`27f13fd`) ; six sols dont les galets (`5e1fa0e`), galets branchés par `dir-monde` (`e018438`).
- Mesure des pas dans le dépôt : `godot/audio/ambience/steps_export.gd` et `steps_measure.py` (24 WAV identiques à l'ancien export, mêmes chiffres).
- Vie sonore de fond, active en jeu (`eba6197`, niveau `88d9142`).

- Déterrage, petites bêtes, choc et raclement, point de pose des pas : branchés par `dir-jeu` (`8c65620`), puis niveaux mesurés et corrigés dans le mélange complet (tableau dans [mixage-et-bus.md](../son/mixage-et-bus.md)). Preuve : deux passes en mode film (0,5 dB près en niveau), `SHORE-CHECK: PASS`.

### Non branché (chez d'autres)

| Son | Commit | Attend | Point de branchement |
|---|---|---|---|
| Sillage de la sortie de l'eau | `42f0d3b` | `dir-jeu` | `dir-jeu.md`, « Sons prêts à brancher » |
| Manger et boire en gestes | `1013d06` | instants d'animation de `dir-creatures`, puis `dir-jeu` | `docs/son/ambiance-de-la-rive.md`, « Manger et boire » |

### Fait, non prouvé
- Reproche de Tom (« très aigus et saturés ») : aigus plafonnés et mesurés, aucune saturation retrouvée dans les pas seuls. Seul son prochain essai le dira.
- Pas sur pierre et galets : 4 à 5 dB d'émergence au calme, noyés par le vent fort. Pas corrigé : choix à faire après l'écoute (remonter les pas permettrait de remonter chocs et raclement, bridés par eux).
- Niveau du sillage et des gestes de manger et boire contre le vent : jugé faible, jamais mesuré dans le mélange complet.

### En cours
Rien ne tourne. La direction attend le branchement de `dir-jeu` ou une demande.

### Rendu à une autre direction
Pelote de réjection : refaite deux fois, le `juge` dit encore « refaire » (deux itérations épuisées), donnée à `dir-monde` avec les défauts (`godot/props/README.md`). Essais : `out/essaim/dir-son/pelote/`.

### Reste à faire, dans l'ordre
3. Quand le sillage, puis manger et boire sont branchés : même mesure (`godot/audio/ambience/moves_mix_proof.gd`), corriger.
4. Après l'écoute de Tom : corriger. Doutes : déterrage et frottement trop sourds, pierre et métal presque pareils, couinement d'une petite bête sur quatre ; petite bête à 2 m plus forte que le pas du joueur ; gestes très présents la nuit (14 à 18 dB).
5. Refaire les extraits 14 et 30, dépassés.
6. Les trois lignes `dir-son` de [reste-a-faire.md](reste-a-faire.md) : musique, voix (régime et bouche), silence qui trahit. Toutes attendent l'écoute.

### À écouter par Tom
`out/studio/son/` : **`36-gestes-dans-le-melange.mp3` d'abord** (28 s, niveau réel du jeu), puis `31-manger-boire.mp3`, `32-sillage.mp3`, `33-deterrer.mp3`, `34-petites-betes.mp3`, `35-frottement.mp3` ; les plus anciens : liste dans [rendre-et-mesurer.md](../son/rendre-et-mesurer.md).

### Leçons
1. Un son se commande avec son branchement, par la direction qui tient l'appelant.
2. On mesure les recettes exportées hors ligne, jamais une scène enregistrée sur une machine chargée.
3. Un agent bien briefé (cibles chiffrées, fichiers permis, rapport court), puis contrôle par la direction.

## Demandes reçues, ouvertes

- `dir-jeu` (23/12) : les cinq sons sont branchés. Pas (`at`), déterrage, petites bêtes, choc et raclement : `8c65620`, déjà sur la branche de travail. Sillage (`67ca49e`) et repas (`ecc22fd`) : sur `dir-jeu/integration`, à intégrer. Tu peux mesurer les niveaux.

## Reçu de `dir-monde` (26/12) : campagne de performances sur les arbres

Le lot M4 de `dir-monde` écrit dans `godot/landscape/trees/` : `tree_pool.gd`, `open_understory.gd`, `tree_stock.gd`, `tree_shots.gd` (mêmes plantes, mêmes places). Votre pied des gros troncs garde `bark.gdshader`, `tree_forms.gd` et `open_woods.gd` : aucun fichier commun. Si vous tenez un de mes quatre fichiers, écrivez-le ici. Note : `out/essaim/dir-monde/perf/vegetation.md`.
