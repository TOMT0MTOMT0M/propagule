# Mesures de performance

Tenu par `dir-technique`, seule direction à mesurer. Machine : le PC de Tom, RTX 3060 Ti, 1080p. Cible : Depuis la décision 85 de Tom (22/12/2026, 18 h 30) : photoréalisme d'abord, plancher à 30 images/s, soit 33,3 ms par image, en 1080p sur RTX 3060 Ti ; 60 images/s (16,7 ms) reste un objectif d'optimisation, plus un critère de refus. Les relevés d'avant 18 h 30 sont commentés contre 16,7 ms.

Chaque ligne dit dans quelles conditions la mesure a été prise. Une mesure faite avec d'autres fenêtres Godot ouvertes gonfle les durées : seuls les écarts entre lignes d'une même série sont fiables.

## 22/12/2026, 13 h 50 — netteté de la 3D sur la rive

Banc du paysage : `godot --path godot res://scenes/landscape_proof.tscn -- --bench=2` (profil « élevé », trajet de 10 s à la troisième personne, synchronisation verticale coupée). État commité `29a8b68` : textures par hexagones, reflet du ciel dans l'eau, GI en demi-résolution. **Deux autres fenêtres Godot ouvertes pendant la mesure.**

| Échelle 3D | Moyenne | Médiane | 99e centile | GPU | Triangles par image | Appels de dessin | Mémoire vidéo |
|---|---|---|---|---|---|---|---|
| 1,0 | 24,7 ms | 22,9 ms | 63,3 ms | 23,1 ms | 17,5 M | 1 598 | 1 218 Mo |
| 0,77 | 23,6 ms | 20,6 ms | 46,9 ms | 22,4 ms | 17,5 M | 1 590 | 1 135 Mo |
| 0,67 | 20,1 ms | 18,8 ms | 42,3 ms | 18,7 ms | 17,5 M | 1 579 | 1 094 Mo |

Ce que la série montre :

- Aucune échelle ne tient 16,7 ms dans ces conditions, même 0,67 (l'ancien défaut).
- Passer de 0,67 à 1,0 coûte 4,6 ms ; de 0,77 à 1,0, 1,1 ms. L'échelle pèse peu.
- 17,5 millions de triangles par image, passes d'ombre comprises : le rendu est limité par la géométrie, pas par les pixels.

Décision (provisoire, n° 80 de `docs/propositions/decisions.md`) : netteté à 100 % par défaut, puisque Tom trouvait l'image pixelisée et que l'échelle n'est pas le poste lourd. Le gain est à chercher dans les triangles : ombres des petits objets, densité et portée de l'herbe, dalles lointaines, niveaux de détail. Demandé à `dir-monde`, avec un compte par famille. Objectif : sous 8 millions de triangles en « élevé ».

À refaire au calme (aucune autre fenêtre), profils « moyen » et « élevé », à l'intégration de 19 h 30.

## Pas encore mesuré

- GI en demi-résolution, seule (avant et après).
- Optimisations de `dir-creatures` (corps lointains à 30 Hz, duvet coupé à 25 m, détails de peau fondus).
- Optimisations sans changement d'image de `dir-monde` (`2ab8392`).
- Temps de chargement de la rive après le découpage en étapes (`a60e3ae`) ; avant : 11 s caches chauds, voir `chargement-rive.md`.
- La phase cellule, l'ouverture, le globe.

## Autres relevés du 22/12/2026

Tirés du journal de `dir-technique`, fenêtres des autres directions ouvertes.

- Parcours complet du menu à l'aube (`--autoplay --haste`), vers 12 h 50 : 552 s, 21 captures. Ce n'est pas une durée de jeu : le pilote abrège les âges.
- Rive, vers 12 h 55, avant le découpage en étapes : environ 19,5 s de construction avec quatre gels (3,1 ; 2,5 ; 7,9 ; 4,7 s). Le diagnostic qui a suivi n'en a retrouvé que 11 s et trois gels (voir `chargement-rive.md`).
- Aperçu de la Trame, mesuré par `dir-jeu` avec la DLL de 14 h 59 (P19, corps gardé) : choix neuf 3,2 s → 0,4 à 0,5 s ; retour sur un choix déjà vu 40 à 65 ms ; première ouverture encore 2,3 à 2,9 s (une fois 9 s) ; image figée 0,35 à 0,45 s à `Creature.setup` (côté GDScript, `dir-creatures`). Chiffres rapportés, non remesurés par `dir-technique`.

## Relevé du 22/12/2026, 18 h 30 (sous charge, non concluant pour le temps)

Banc de la rive (`landscape_proof.tscn -- --bench=N`), 1080p, arbre de travail au commit `d0c9584`, DLL de 18 h 24. **Trois autres fenêtres Godot ouvertes, carte graphique à 99 % avant et après le banc** : les temps ne valent pas mesure, seuls les comptes de triangles et d'appels de dessin sont sûrs.

| Profil | Moyenne | Médiane | p99 | GPU | Triangles | Appels | Mémoire vidéo |
|---|---|---|---|---|---|---|---|
| élevé (1er passage) | 54,2 ms | 52,3 | 73,0 | 51,5 ms | 9,58 M | 1 376 | 1 254 Mo |
| élevé (2e passage) | 52,4 ms | 52,2 | 91,4 | 49,7 ms | 9,57 M | 1 372 | 1 254 Mo |
| moyen | 16,4 ms | 15,8 | 24,3 | 15,1 ms | 5,38 M | 959 | 843 Mo |

- Triangles en « élevé » : 17,5 M (13 h 50) → 9,6 M après le lot « triangles » de `dir-monde` (`3a9653d`). Appels de dessin : environ 1 590 → 1 375.
- Temps en « élevé » : 24,7 ms à 13 h 50 (deux fenêtres ouvertes) contre 52 ms ici (trois fenêtres, carte saturée). Charge des autres fenêtres ou régression (étalonnage, brume, ombres de contact, reflets du ciel, doubles d'ombre entrés depuis) : **non établi**. À refaire au calme à l'intégration de 20 h, puis en coupant un effet à la fois si l'écart reste.
- « Moyen » tient le plancher de 33,3 ms avec marge, et même 60 images/s en moyenne, sous cette charge (16,4 ms de moyenne, p99 à 24 ms). « Élevé » ne tient pas 33,3 ms dans ces conditions (52 ms).

## Relevé du 22/12/2026, 19 h 07 (au calme) : la référence du jour

Banc de la rive (`landscape_proof.tscn -- --bench=N`), 1080p, état commité `10c48f0` (`VERIFY: PASS`, DLL correspondante, parcours `TOUR: PASS` juste avant). **Aucune autre fenêtre Godot, carte graphique à 0 % avant le banc.** Un passage par profil. Plancher : 33,3 ms (30 images/s).

| Profil | Moyenne | Médiane | 99e centile | GPU | Triangles | Appels | Mémoire vidéo | Contre 33,3 ms |
|---|---|---|---|---|---|---|---|---|
| moyen | 14,7 ms (68 images/s) | 14,5 | 16,4 | 14,4 ms | 5,38 M | 960 | 845 Mo | tenu, 18,6 ms de marge |
| élevé | 21,0 ms (48 images/s) | 20,2 | 39,5 | 20,7 ms | 9,56 M | 1 373 | 1 256 Mo | tenu en moyenne, 12,3 ms de marge ; le 99e centile dépasse (pics à 39,5 ms) |

- « Élevé » comprend tout ce qui est commité à 19 h : traces au sol, ombres de contact, étalonnage, relief du sol de près (`ground_relief`), toile d'aile en Rust. Il reste environ 12 ms de moyenne à dépenser en réalisme avant le plancher, mais les pics (99e centile) sont déjà au-dessus : toute dépense nouvelle doit d'abord ne pas les aggraver.
- Les 52 ms relevés à 18 h 30 venaient de la charge des autres fenêtres, pas d'une régression.
- Les coupures d'effets une à une n'ont pas été mesurées (consigne de Tom).

## Règle de mesure (Tom, 22/12/2026)

On mesure l'état courant du jeu, une fois, aux points de contrôle (raccords, intégration), fenêtres des autres directions fermées. Pas de mesure par variante ni d'effet coupé un à un, sauf si un profil passe sous le plancher de 30 images/s : alors un seul passage de plus, sur l'effet suspect.

## Relevé du 26/12/2026, 4 h 06 à 4 h 13 : référence de la campagne de performances (monde ouvert)

C'est le point de départ à comparer à la mesure de fin (décisions 145 et 147). Version jouable `04e7cc7` (ronde PASS), graine 1, « élevé », 1080p, aucune autre fenêtre ni compilation, `PERF: CLEAN` aux quatre passages. Un passage court d'abord, non compté, pour remplir le cache de shaders. **Un seul passage par ligne** : un petit écart à la fin ne prouvera rien.

Méthode : `scripts/perf-bench.sh`, vrai jeu, `--world=open`, pilote `--ribbon=run`, sonde `--perf=`. Le banc plafonne à 60 images/s, sans effet ici : le jeu est en dessous. Les colonnes « carte » et « scripts » viennent des tranches de 10 s d'après le chargement.

| Passage | Lieu | Médiane | 99e centile | Pire | Carte | Scripts | Triangles | Appels |
|---|---|---|---|---|---|---|---|---|
| Toundra, à l'arrêt, 55 s | `24,23784` (naissance) | **34,4 ms, 29 images/s** | 38,6 ms | 182 ms | 34 ms | 7,5 ms | 13,7 M | 4 160 |
| Course, 310 m à 6,6 m/s | `46872,14808`, cap 160 | 32,8 ms | 65,5 ms | 261 ms | 31 à 33 ms | 17 à 22 ms | 12 à 13,7 M | 3 100 à 3 400 |
| Course, 2 170 m à 20 m/s | suite de la même ligne | 35,4 ms | 158 ms | 390 ms | 33 à 36 ms | 16 à 35 ms | 9,7 à 14,9 M | 2 600 à 3 400 |

- **La toundra est sous le plancher de 30 images/s**, et c'est la carte graphique qui limite.
- Gels de la course à 20 m/s (vitesse d'essai, le corps en fait 7) : 49 images de plus de 100 ms, 8,1 s en tout, par séries d'environ 8 images à 160 ms, dans les scripts. **Cause, lue dans le journal : la pose des bêtes ailées**, 43 poses de 127 à 140 ms, une par image, contre 19 à 29 ms pour les autres espèces ; elles suivent 44 des 64 images de plus de 100 ms du passage, chargement compris. Recentrage : 245 ms au pire (12 ms mesurés le 23/12, avant les bêtes, l'herbe et les arbres). Aucun trou du sol ; 247 images avec un morceau lointain en retard.
- Entrée dans le monde ouvert, du lancement à l'ouverture : 23,2 s (toundra) et 21,6 s (course) à caches pleins ; 22,5 s à cache de sons vide, avec 20 sons prêts à l'arrivée et 284 au bout de 39 s.
- Mémoire vive du jeu : 5,2 à 5,4 Go à l'arrivée, 5,9 à 6,1 au plus. Mémoire vidéo : 3 369 Mo occupés sur la carte, dont 767 avant le lancement, soit environ 2,6 Go pour le jeu.
- Lignes `ERROR:` : six par passage, toutes à la fermeture (objets non libérés).

**Pas couvert** : la nuit, la pluie, la vie du joueur (plantes à manger, gîte, affichage : fermés sous pilote), le menu, le globe, le film, la cellule, l'éditeur, « ultra ». Le trajet depuis le menu n'est pas chronométré.

Pour refaire la même mesure : version figée, puis `bash out/essaim/dir-technique/perf/reference.sh <nom>` (trois passages, 8 minutes).

**Tom joue en « ultra », la référence est en « élevé »** (vu dans la console de sa partie du 26/12, 11:37 : `OPEN WORLD: land ready 10776 ms, quality ultra`). Les chiffres ci-dessus sont donc plus favorables que ce qu'il voit. **En phase 3, mesurer aussi en « ultra »**, toundra et course, aux mêmes lieux. Il n'existe pas de référence « ultra » : la version de départ (`04e7cc7`) et la version finale se mesurent alors toutes les deux, en alternance, le même jour.

**La référence a été prise avec les calques de capture de Twitch et d'OBS chargés** dans la fenêtre. Depuis le 26/12 à midi, nos scripts écartent celui de Twitch ; celui d'OBS reste. Leur coût n'est pas connu. La phase 3 ne se compare donc pas aux chiffres ci-dessus : elle remesure la version de départ sans le calque de Twitch, en « élevé » comme en « ultra », en alternance avec la version finale.

### Temps de carte par famille, même lieu, 4 h 23 (diagnostic, un passage)

Un seul passage, au calme : toundra de la naissance à l'arrêt (`24,23784`, graine 1), « élevé », 1080p, version `04e7cc7`. Une famille cachée à la fois, dans la même fenêtre. Total **34,3 ms** (quatre témoins : 34,1 à 34,5) ; 13,7 M de triangles, 4 180 appels. Il faut passer sous 33,3 ms partout, viser 16,7.

| Rang | Famille | Gain si elle disparaît | Où | Triangles (vue + ombres) | Appels (vue + ombres) |
|---|---|---|---|---|---|
| 1 | **Herbe** (`cover.gd`, `grass.gdshader`) | **13,9 ms** | mouvement 11,1 ; prépasse 3,0 ; ombres 0,6 | 5,5 M + 1,5 M | 1 790 + 690 |
| 2 | **Sol** | **8,3 ms** | passe opaque 6,4 ; prépasse 2,0 | 0,6 M + 0,7 M | 10 + 60 |
| 3 | **Ombre du soleil**, toutes familles | **5,2 ms** | 4,0 à la dessiner, le reste à la lire | 6,1 M | 1 830 |
| 4 | Bois entiers (arbres et sous-bois) | 3,9 ms | ombres 2,9, déjà comptées au rang 3 | 1,4 M + 3,0 M | 500 + 1 010 |
| | dont arbres / sous-bois | 2,8 / 0,6 ms | | 0,5 + 1,4 M / 0,7 + 1,5 M | 100 + 770 / 320 + 240 |
| 5 | Lissage (FSR2) | 1,0 ms | | | |
| 6 | Éclairage global (SDFGI) | 0,9 ms | | | |
| 7 | Corps du joueur / 24 bêtes au plus | 0,7 / 0,3 ms | | 0,1 + 0,2 M / 0 + 0,5 M | |
| 8 | Profondeur de champ, lacs, mer | 0,4 / 0,2 / 0,2 ms | aucun lac dans la vue | | |

- **La passe « mouvement » (13,4 ms) est la plus chère** : elle redessine ce qui bouge, donc l'herbe au vent. Piste, pas vérifiée : le programme de sommet y calcule la place d'aujourd'hui et celle de l'image d'avant, donc le vent et ses lectures deux fois par brin, en plus de la prépasse.
- Occlusion ambiante, SSIL, SSR, brume volumétrique, halo : rien de mesurable ici.
- Les familles se recouvrent (les arbres comptent aussi dans l'ombre) : ces gains ne s'additionnent pas. Un seul lieu, de jour, sans pluie : la forêt et la nuit auront un autre ordre.
- La part des sommets et celle des pixels dans l'herbe : passage suivant, plus bas.

**Exceptions à « aucune mesure avant la phase 3 », accordées par le producteur le 26/12** : (1) les deux diagnostics de la toundra (temps par famille, puis herbe seule à deux échelles), parce que sans eux on allégerait au hasard ; (2) trois passages au plus pour comparer les variantes de l'herbe (lot M7 de `dir-monde`) avant de commiter, parce que l'herbe pèse 40 % de l'image ; (3) sept passages au plus pour le tri de l'herbe ([spec 029](../specs/029-herbe-triee-et-cuite.md), lot 4), quand `dir-monde` donne son arbre avec l'image tenue : toundra et prairie avec et sans tri (quatre), puis trois en course pour les gels. Le tri n'entre pas s'il rend moins de 2 ms en toundra, ou si sa pose cause un gel de plus de 50 ms. Un à la fois, au calme, par `dir-technique`. Aucun autre lot n'y a droit : leur mesure reste à la phase 3.

### L'herbe : sommets ou pixels ? (4 h 40, même vue, un passage)

| Échelle 3D | Image avec herbe | Sans herbe | Coût de l'herbe | dont mouvement / prépasse / ombre |
|---|---|---|---|---|
| 100 % (deux fois) | 34,2 et 34,4 ms | 20,7 ms | 13,6 et 13,7 ms | 11,1 / 2,8 / 0,6 ms |
| 71 % | 28,9 ms | 15,0 ms | 13,9 ms | 11,0 / 2,9 / 0,6 ms |
| 50 % | 26,0 ms | 12,1 ms | **13,9 ms** | 10,9 / 2,9 / 0,6 ms |

**Quatre fois moins de pixels, et l'herbe coûte autant : son prix est dans les sommets et les triangles, pas dans la matière du brin.** Il faut donc envoyer moins de touffes et de sommets, ou alléger `vertex()`. Le reste de l'image, lui, passe de 20,7 à 12,1 ms : le sol dépend des pixels. Réserve : le programme garde les brins à 2 pixels de large environ, ils couvrent donc plus d'image à 50 % ; la passe opaque baisse avec l'herbe, qui cache du sol.

### Herbe allégée, puis sommets écrasés, toundra, 26/12, 12 h 38 (exception 2, trois passages)

Trajet de 400 m à 6,6 m/s depuis `24,23784`, graine 1, « élevé », 1080p, sans bêtes, sans calque de Twitch. Seule fenêtre ouverte ; des compilations Rust tournaient pendant le troisième passage. Un seul passage par ligne, médianes des images du trajet, temps de carte en ms.

| Passage | Mouvement | Prépasse | Ombres | Opaque | Somme | Carte, total |
|---|---|---|---|---|---|---|
| Herbe allégée (`394539c`) | 10,9 | 6,1 | 6,7 | 4,3 | 27,9 | **32,1** |
| Sommets écrasés en tête de `vertex()` | 2,1 | 5,9 | 6,1 | 8,1 | 21,7 | 25,8 |
| Sommets écrasés à la fin de `vertex()` | 10,0 | 6,6 | 6,5 | 6,0 | 28,9 | 33,1 |

- **`fin − tete` = 7,2 ms** (6,8 à 7,1 sur chaque quart du trajet) : c'est le calcul du sommet de l'herbe, et le plus que le tri et la cuisson sur la carte (ADR 0007, spec 029) puissent rendre. Il est presque tout dans la passe de mouvement.
- L'herbe allégée pèse encore 6,3 ms de plus qu'une herbe écrasée en tête. Les triangles et les pixels dessinés ne coûtent presque rien de plus : sans herbe, le sol découvert reprend 2 à 4 ms à l'opaque.
- Non mesuré ici : le gain de `394539c` contre l'ancienne herbe, et la prairie. En phase 3.
- Sous débogueur, relever `debug/settings/profiler/max_timestamp_query_elements` (256 par défaut) : sinon le chargement des arbres écrit 112 752 erreurs et dure 150 s au lieu de 7. Script : `out/essaim/dir-technique/perf/m7/m7.sh`.

## Images bloquées plus d'une seconde en course, 26/12/2026 (cause non trouvée)

Course de 1 300 m dans le monde ouvert, graine 1, « élevé », 1080p. Dix courses relues dans `out/essaim/dir-technique/perf-betes/*.csv` ; les heures viennent de la fin de chaque relevé, à une seconde près. **Les deux courses de la nuit (`avant2`, `etale-v1`) auraient dû être signalées le matin même : on n'avait regardé que le temps des scripts, qui n'y dépasse pas 371 ms.**

| Course | Lot 2 des bêtes (`d2abd02`) | Images de plus d'1 s | Quand, combien |
|---|---|---|---|
| `avant`, 05:13 | non | 0 | |
| `avant2`, 05:40 | non | **1** | 05:39:35, 1 354 ms |
| `etale-v1`, 06:04 | non (poses étalées, premier état) | **15** | 06:02:42, 4 439 ms ; les autres de 1,0 à 2,2 s, dont onze de 06:03:30 à 06:03:59 |
| `avant3`, 13:11 | non | 0 | |
| `tete`, 16:19 | non | 0 | |
| `fils`, 16:25 | oui | **1** | 16:23:33, 4 729 ms |
| `fils-bis`, 16:36 | oui | 0 | |
| `avec1`, 16:59 | oui | **2** | 16:58:19, 5 482 ms ; 16:58:24, 5 697 ms |
| `sans1`, 17:01 | non | 0 | |
| `avec2`, 17:04 | oui | **1** | 17:02:35, 4 084 ms |

- Le lot 2 est retiré par prudence (`4c19e3a`), pas parce qu'il est prouvé coupable.
- Pour les trois gels de `avec1` et `avec2`, relevés un par un : tout le temps est entre `frame_pre_draw` et `frame_post_draw`, aucun pipeline préparé, 18 Go de mémoire libre. Les autres n'ont pas ce relevé.
- Ces courses n'étaient pas au calme : des compilations Rust tournaient, et une seconde fenêtre du jeu pendant `fils`. `sans1` avait aussi du Rust à côté, sans gel.
- **Windows n'a rien noté de l'affichage ce jour-là**, ni `nvlddmkm`, ni `dwm`, ni délai de carte dépassé. Le délai de Windows est à sa valeur d'origine (2 s) : une carte bloquée 4 s sur une seule tâche aurait normalement laissé une trace. Cela oriente vers une attente plutôt que vers une panne de la carte, sans le prouver.
- Suite : un banc qui sépare le tri des objets de l'attente de la carte, machine vide.
