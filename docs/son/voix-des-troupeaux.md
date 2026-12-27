# Les voix des troupeaux

Mis à jour le 27/12/2026. Spec : [024](../specs/024-son-du-monde-ouvert.md), règles 10 à 15. Synthèse : [voix-des-creatures.md](voix-des-creatures.md). Retour à [la vue d'ensemble](README.md).

`godot/audio/voice/herd_voices.gd` donne une voix aux bêtes du monde ouvert. Il ne décide rien : il lit les fiches de `HerdSim.step`. La synthèse est à part, sans état : `herd_render.gd` (`render_call`, `render_reply`). **Personne ne l'a écouté** : tout ce qui suit est mesuré.

## API

```gdscript
var voices := preload("res://audio/voice/herd_voices.gd").new()
add_child(voices)
voices.setup(world_seed)
```

| Appel | Quand | Effet |
|---|---|---|
| `species(numero, entry)` | une espèce est prête | `HerdSim.body` (`seed`, `mass_g`, `legs`, `recipe` ; facultatifs : `diet`, `temperament`) ; 13 rendus partent sur un fil, 11 pour une craintive |
| `follow(delta, orders, bodies, listener, night)` | à chaque image | `orders` : `HerdSim.step` ; `bodies` : `id -> Vector3` (mètres) des bêtes posées ; `listener` : la caméra |
| `moved(by)` | recentrage | l'origine s'est rapprochée de `by`, en mètres |
| `bitten(by, on, issue)` | une morsure | voir « Ce qu'une bête répond » |
| `answer(id, issue, gap, wear)` | le joueur s'est montré | idem |
| `prepare_answers(numero)` | le joueur peut se montrer à cette espèce | calcule « cède », « hésite » et « charge » ; sans cet appel, la première demandée manque |
| `clear()` | voyage | tout se tait en fondu |

**Moins de calcul.** Une craintive (`temperament` 0) fuit ou ignore, même attaquée (`core_sim::fauna::react`) : ses deux menaces ne sont pas calculées, soit un quart de ses secondes de son (22 à 28 % sur cinq craintives). Si une fiche la faisait menacer quand même, le premier cri manquerait, le calcul partirait et les suivants sonneraient. Sans `temperament`, tout est calculé. Si cette règle change dans `react.rs`, revoir `kinds_of`.

**Squelette déjà lu.** `species(numero, entry.merged(HerdVoices.measures_of(plan)))` reprend cou, tête et ailes d'un `BodyPlan` existant ; il faut aussi `diet`. Sans eux, la recette est relue. La voix est la même.

**File de calcul.** Deux fils au plus (`BUILDERS`) pour toutes les espèces, une voix à la fois : d'abord les quatre appels d'origine de chaque espèce, l'alerte en tête, puis les voix de la morsure, puis celles de `answer`. Une espèce neuve passe donc devant les réponses d'une autre. Les 24 appels de six espèces neuves prennent 6 à 14 s, machine partagée.

**Une carcasse** (posture `Down`, 7) reste dans les fiches mais ne compte plus dans son groupe : elle ne donne ni alerte ni contact, et ses voisines reparlent au calme.

Une bête sans place dans `bodies` se tait. Aucune vitesse n'est demandée : la posture suffit.

## La voix d'une espèce

Masse (hauteur), cou et tête lus sur la recette (résonance), pattes et ailes (source), régime (rudesse), graine de l'espèce (accent). Un petit écart de hauteur par bête. Au-dessus de 420 Hz la hauteur se tasse ; la râpe des stridulantes est plafonnée à 1 500 Hz de porteuse ; les voix des créatures et des chasseuses de la rive ne changent pas (48 rendus comparés avant et après, identiques).

La **forme** (`herd_form.gd`) est tirée de la graine, parfois orientée par le corps :

| Trait | Valeurs |
|---|---|
| rythme de l'alerte | un long ; deux coups ; trois serrés (pas au-dessus de 600 kg) ; coup puis tenue ; tenue puis coup |
| contour, repris par les quatre appels | monte, descend, cloche, saut |
| timbre | clair, soufflé, râpé (plus souvent chez les mangeurs de chair) |
| formants | gorge lâche, moyenne, serrée |
| fuite | 4 à 6 coups, réguliers, par paires ou pressés |
| menace | battement de 15 à 31 Hz |

## Les quatre appels

| Appel | Sens | Quand |
|---|---|---|
| contact | bref et doux, attaque de gorge puis note mobile | au calme, par groupe toutes les 12 à 40 s (jusqu'à 2,5 fois plus la nuit), une réponse une fois sur trois |
| alerte | nette, au rythme de l'espèce | la majorité du groupe fixe le joueur ; une par groupe, 25 s au moins entre deux |
| fuite | hachée | passage à `Flee` : une à trois bêtes |
| menace | tenue environ 1,5 s | passage à `Threaten` ou `Charge` ; prioritaire |

Chaque appel vise le même volume pour toutes les espèces (contact -24, alerte -19, fuite -20, menace -18 LUFS, crête -6,6 dBFS au plus), et met son corps entre 120 et 800 Hz (harmoniques et formants relevés pour les grosses bêtes) : une grosse bête s'entend sur une petite enceinte.

Quatre voix au plus, la menace d'abord. Pas de cri au réveil d'un groupe.

**La menace n'est prouvée que hors ligne** : des espèces qui menacent vivent en jeu depuis le 25/12, mais leur cri n'y a pas été relevé.

### Reconnaître une alerte

Au calme, une bête au moins guette et elles se relaient : la majorité est souvent levée sans raison (7 % du temps à trois). Si les fiches portent `wary` (la bête regarde le joueur), le nœud compte les bêtes `wary`. Sinon, repli : il compare `gaze` et `at` (un coup d'œil au calme porte à 25 m devant la bête, `look_out` de `core_sim::herds`, donc `LOOKOUT_M` doit suivre la règle). Sans `gaze` non plus, il faut tout le groupe, levé à l'instant.

## Ce qu'une bête répond

Huit voix de plus, pour la morsure ([spec 026](../specs/026-vivre-dans-le-monde-ouvert.md), règles 18 à 26) et pour le joueur qui se montre (règle proposée, **pas encore validée par Tom**). Le jeu dit l'issue, ce nœud la fait entendre : aucune conduite ne change, et sans ces appels rien ne sonne autrement qu'avant, carcasses mises à part. **Pas encore branché, jamais écouté.**

Gestes, volumes et priorités : `gestures_reply.gd`. Preuve : `reply_proof.gd`, `reply_measure.py`.

| Appel du jeu | Ce qu'on entend | Volume visé | Silence après le choc |
|---|---|---|---|
| `bitten`, 0, raté | rien | | |
| `bitten`, 1, trop forte | un seul souffle bas, sans voix ; une craintive reste muette | -28 LUFS | 0,30 s |
| `bitten`, 4, elle se débat | trois coups d'effort de plus en plus faibles, gorge serrée | -24 | 0,12 s |
| `bitten`, 2, blessée | un cri court et clair, qui part haut et retombe | -19,5 | 0,08 s |
| le même, moins de 60 s après | la plaie rouverte : plus bas, plus long, cassé en deux, l'air manque | -20 | 0,08 s |
| `bitten`, 3, tuée | la voix lâche à mi-chemin, l'air seul finit ; une seule fois, puis rien | -24 | 0,32 s |
| `answer(id, &"yield")` | cède : bas, bref, qui s'éteint | -25 | |
| `answer(id, &"waver")` | hésite : une menace qui monte de cinq à six demi-tons et se coupe net, puis l'air retenu | -23 | |
| `answer(id, &"charge")` | tout monte, et tombe juste avant le départ | -17 | |

`gap` (-2 à 2, force de la bête) vaut 1 dB par cran, `wear` (0 à 1, le joueur s'est trop montré) jusqu'à -5 dB ; jamais sur la charge.

Les silences après le choc (`AFTER_BITE_S`) laissent s'entendre les mâchoires : quand la bête est tuée, leur bruit occupe la bande de la voix pendant 250 ms. Blessée ou tuée, ce qu'elle disait s'éteint au choc ; et aucune mordue ne dit rien d'autre avant sa réponse.

**L'annonce attend, elle ne se perd pas.** Une bête mordue répond souvent en menaçant à l'image même (règle 23). Son grondement (`THREAT`) garde son heure, attend que le cri ou le souffle soit fini, puis part ; il s'abandonne passé 1 s de retard (`LATE_MOST_S`) ou si elle ne menace plus. La charge de `answer` attend de même derrière un cri de blessée.

**La charge est une horloge.** Elle dure toujours autant, quels que soient l'espèce, la taille et l'individu : la hauteur monte, la gorge s'ouvre, la force gagne 12 dB (la première demi-seconde est 9 dB sous le sommet, pour prévenir tôt), un battement presse de 5 à 19 coups par seconde. Sommet à 1,40 s, silence à 1,54 s, départ à 1,60 s. Si une autre voix de la même bête la retarde, elle est prise en route pour finir à l'heure.

**Qui parle.** Entre deux bêtes : la mort, puis la morsure, puis la charge, avant tout appel ordinaire. Deux bêtes d'une espèce au plus répondent à la fois ; une plus pressante prend la place de l'autre. Une exception : quand les deux chargent, une troisième mordue crie quand même, car une bête ne coupe jamais l'annonce d'une autre.

Dans une même gorge (`THROAT`) : le souffle, puis la fuite et l'alerte, l'effort, la menace, l'hésitation, la retraite, la charge, la blessure, la mort. Ce qui pèse plus coupe ce qui pèse moins : **une bête blessée pendant sa propre annonce la perd**. Deux gueules dans la même image : elle crie sa blessure, pas son effort. Une bête qui mord se tait, sauf son dernier souffle.

Une craintive n'a ni charge, ni hésitation (c'est une demi-menace).

**Les tempéraments.** « Rude » est la territoriale, « vive » la chasseuse, « calme » la sociable. Le tempérament ne change que ces huit voix ; les quatre appels d'origine n'en dépendent pas.

| | craintive | calme | vive | rude |
|---|---|---|---|---|
| hauteur demandée | x 1,32 | x 0,94 | x 1,00 | x 0,76 |
| cri de douleur, durée | 0,21 s | 0,35 s | 0,22 s | 0,35 s |
| retraite, durée | 0,29 s | 0,49 s | 0,31 s | 0,49 s |
| battement de la gorge | aucun | aucun | 46 Hz | 26 Hz |
| battement mesuré (douleur ; retraite) | 0,27 ; 0,30 | 0,21 ; 0,26 | 0,32 ; 0,37 | 0,34 ; 0,39 |
| part périodique (douleur ; retraite) | 0,36 ; 0,71 | 0,53 ; 0,84 | 0,46 ; 0,73 | 0,39 ; 0,64 |
| à l'oreille, attendu | aiguë, brève, soufflée | longue, pure | brève, serrée, rêche | grave, longue, râpeuse |

Une mesure automatique retrouve le tempérament d'une espèce jamais vue 78 fois sur 100 au cri de douleur et 88 à la retraite (hasard : 25 ; huit espèces de 60 kg). Les plus confondues à la douleur : la craintive (4 sur 8) et la vive (5 sur 8).

**Une voix, pas une sinusoïde.** Un formant tombé sur la note ne laissait presque qu'elle : `enrich` tire de la voix elle-même les harmoniques qui manquent (`EDGE`). Chaque réponse a trois ou quatre prises, de longueurs et de silences différents (`LENGTHS`) ; on ne rejoue jamais une des deux dernières. La charge garde sa durée.

Deux exceptions. **La mort** n'a pas d'harmoniques ajoutées : tenue et riche, elle avait les mesures d'un gémissement d'homme ; l'air (`expire`) la couvre dès le début et finit sans elle. **La douleur** est éclaircie de 1 à 3 kHz (`BRIGHT_SHARE`, 6 dB au plus).

La première résonance suit déjà l'ouverture de la bouche. Mesuré sur deux tempéraments à 60 kg, du début à la fin : +35 à +68 % dans la charge, -16 % dans « cède ».

**Coût.** 22,0 s de son et 1 373 Ko par espèce (26 rendus), 4,9 à 6,1 s de calcul sur un fil, machine partagée ; moins pour une craintive, qui a trois voix de moins. Rien n'est libéré avant la fin de la partie, comme pour les quatre appels d'origine. Les voix de la morsure se calculent quand une bête de l'espèce est à moins de 60 m : elle ne répond qu'à 20 m au plus, le reste est le temps du calcul. Celles de `answer` attendent `prepare_answers`. Une réponse demandée trop tôt manque, la suivante sonne.

**Au premier lancement**, le cache d'ambiance se refait une fois : son empreinte couvre `voice_gestures.gd`, qui lit maintenant la table des réponses.

**D'où vient la forme.** Un son bas et rauque menace, un son plus haut et plus pur apaise ([Morton 1977](https://www.semanticscholar.org/paper/On-the-Occurrence-and-Significance-of-Rules-in-Some-Morton/d3751f0b299ff490940df1ce9dc7ee665d155e08), [essai de 2024 sur des sons de synthèse](https://www.nature.com/articles/s41598-024-68165-5)). Avec la douleur montent la hauteur, l'amplitude et la part de voix irrégulière ([porcelets, 2005](https://www.sciencedirect.com/science/article/abs/pii/S0168159105001103)) ; ces irrégularités marquent l'excitation négative chez beaucoup de vertébrés ([Massenet et al. 2025](https://comm.ucla.edu/wp-content/uploads/2026/01/Massenet-et-al.-2025-Nonlinear-phenomena-in-vertebrate-vocalizations-mechanisms-and-communicative-functions.pdf)). Le souffle d'une bête trop forte est un ébrouement : de l'air par les naseaux, sans voix ([cheval, 2018](https://link.springer.com/article/10.1007/s00114-018-1582-9)). Lus en résumé, pas en entier. La plaie rouverte, l'effort, la mort et le battement qui presse sont des choix de jeu, sans étude derrière eux.

## Distance et côté

Plein jusqu'à 6 m, puis -12 dB par décade, éteint à 150 m (250 m à partir de 400 kg), coupure des aigus de 8 à 1,2 kHz, côté selon la caméra. Bus `WorldHerd0..3`, vers `Voice`.

## Preuves

Les réponses :

```bash
godot --headless --path godot -s res://audio/voice/reply_proof.gd -- --out=<dossier> [--before=<res://ancien.gd>]
python godot/audio/voice/reply_measure.py <dossier> [<extrait.mp3>]
```

Mesures (27/12/2026) : 380 réponses mesurées, corps de 4, 18, 60 et 230 kg. Crête -6,7 dBFS au pire, au plus 4,3 % au-dessus de 4 kHz, au moins 34 % entre 120 et 800 Hz (douleur et mort, plus claires), aucun clic aux bords. Même graine, mêmes échantillons, deux rendus de suite. Charge : sommet entre 1,31 et 1,42 s, silence à 1,52 s au plus ; en jeu simulé, à l'heure à 0,004 s près, même après un grondement coupé. Les quatre appels d'origine : 16 rendus sur 16 identiques à ceux d'avant, et les mêmes cris décidés sur dix minutes de postures tirées au hasard.

Harmoniques et variation (la règle du juge : 2e harmonique à -10 dB au moins, 80 % de l'énergie sur 0,8 octave au moins, 12 à 20 % d'une prise à l'autre) :

| | 2e harmonique, médiane (pire) | bande des 80 %, médiane (pire) | durée, écart type médian (étendue) |
|---|---|---|---|
| blessée | -2,0 dB (-11,5 ; une prise sur 83 sous -10) | 2,98 octaves (2,16) | 17 % (12 à 19) |
| plaie rouverte | -3,2 (-6,3) | 2,27 (1,61) | 19 % (14 à 22) |
| se débat | -3,7 (-7,3) | 1,74 (1,36) | 16 % (15 à 18), intervalles 16 % |
| meurt | dispensée | 2,89 (2,48) | 17 % (9 à 23) |
| trop forte (souffle) | sans note | 2,04 (1,87) | 20 % (16 à 23) |
| cède | +0,3 (-8,6) | 1,64 (1,09) | 15 % (13 à 20) |
| hésite | -3,2 (-5,2) | 1,97 (1,44) | 19 % (16 à 20) |
| charge | +1,8 (-5,9) | 2,45 (2,10) | moins de 1 %, voulu |

Sept cris de douleur sur 90 n'ont pas de note assez nette pour cette mesure.

**Meurt** : part périodique 0,34, et 0,31 dans la seconde moitié, sans voix (0,43 à l'essai d'avant). Le juge visait 0,2 ; de l'air seul dans une telle bande donne déjà 0,25 à 0,32 à cette mesure. **Blessée** : 42 % de l'énergie au-dessus de 1 kHz (27 à 59). **Charge**, à 6 m sous une averse de prairie : au moins 16 dB au-dessus de la pluie dans son meilleur tiers d'octave, dès les 0,2 premières secondes.

Les issues d'une morsure, au pire des cas, même masse et même tempérament : « se débat » a trois coups, « trop forte » un seul, sans note, et 2,8 dB plus bas ; « blessée » est au moins 4,7 dB plus forte que « se débat » et 7,7 dB plus forte que « trop forte ». La plaie rouverte est au moins 0,29 s plus longue que le premier cri, et en deux temps.

Mordue et menaçante dans la même image (territoriale) : le cri puis le grondement, 0,65 s après le choc ; le souffle ou l'effort puis le grondement, 0,84 s. Les preuves suivent l'horloge du son.

Extrait (`--only=scene`, `--fixed-fps 60`) : bêtes à 6 à 8 m dans le vrai son d'une prairie du monde ouvert, enregistré au maître. Le pilote muet avance par paquets de 93 ms : dans la prise, une voix peut tomber de 0 à 90 ms à côté de son silence prévu. C'est l'enregistrement, pas le code.

Les quatre appels d'origine :

La faune tirée et les traces du vrai troupeau ont été supprimées le 27/12 ; leurs scripts sont dans `out/essaim/dir-son/vieux-lots-textes.zip` (`dir-son/voix/`).

```bash
godot --headless --path godot -s res://audio/voice/herd_proof.gd -- --mode=calls --fauna=<faune.json> --out=<dossier>
python godot/audio/voice/herd_measure.py <dossier> [<dossier des MP3>]
godot --headless --path godot -s res://audio/voice/herd_proof.gd -- --mode=trace --fauna=<faune.json> --trace=<x.jsonl>
godot --path godot --resolution 160x90 --write-movie <x.avi> --fixed-fps 60 \
  -s res://audio/voice/herd_proof.gd -- --mode=scene --fauna=<faune.json> --marks=<x.json>
```

Mesures (25/12/2026) : 13 espèces de 11 graines, 169 rendus. Au pire 0,3 % d'énergie au-dessus de 4 kHz, crête -7,1 dBFS, montée 8,8 ms ; au moins 66 % entre 120 et 800 Hz ; alertes de -21,1 à -19,4 LUFS ; 99 % des paires d'espèces se distinguent par la forme de l'alerte ou par 9 demi-tons (62 % par le seul nombre de coups, 76 % par le seul contour). Même graine, mêmes échantillons. Vrai troupeau (`core_sim::herds`, pré plat) : dix minutes au calme à 3, 5 et 8 bêtes sans alerte ; une approche : une alerte puis la fuite, avec `wary`, avec `gaze` seul et sans rien. Extraits et tableaux : `out/studio/son/faune/` (`appels_treize_especes.mp3`, `mesures.txt`). Calcul : 0,15 à 0,5 s par seconde de son sur un fil, machine chargée.

## Limites

- Les réponses ne sont ni branchées ni écoutées ; leur mélange avec les mâchoires n'est pas rendu ; elles sont prouvées sur des corps de synthèse à quatre pattes, pas sur de vraies recettes ni sur une bête à râpe, à syrinx ou à clics.
- Jamais écouté, jamais joué avec de vraies bêtes à l'écran.
- Deux espèces peuvent tirer le même rythme et le même contour : seuls le timbre, la hauteur et la gorge les séparent alors.
- Chez les très grosses, l'alerte et la fuite ont la même couleur : seul le rythme les distingue.
- Le volume commun arrondit les crêtes (saturation douce) des appels très pointus.
- Aucune espèce de moins de 15 kg ni à râpe dans les parties tirées : cette voie n'est pas mesurée sur une vraie bête.
- Chaque cri est annoncé au chef d'orchestre (`Conductor.heard_call`) : la musique et l'ambiance s'effacent devant l'alerte, la fuite et la menace. Pas encore devant les voix de la morsure ni la charge : elles manquent à sa liste `URGENT_CALLS`.
- `wary` n'existe pas encore dans le pont : prouvé seulement sur des traces.
