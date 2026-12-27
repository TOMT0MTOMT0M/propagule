# Les corps dans l'eau

Mis à jour le 27/12/2026. Spec : [032](../specs/032-eau-qui-reagit.md), partie son. Système : [l'eau qui réagit](../systemes/eau-qui-reagit.md). Retour à [la vue d'ensemble](README.md).

`godot/audio/ambience/water_touch.gd` fait entendre, dans le monde ouvert, un corps qui entre dans l'eau, en sort ou nage, joueur et bêtes. Il écoute le signal `touched` de `landscape/water_stir.gd`, seule source de ces trois sons, et n'invente aucun rythme. **Personne ne l'a écouté** : les niveaux sont mesurés, pas jugés à l'oreille.

## Brancher

`open_world_sound.gd` crée le nœud (`water`) si `water_heard` est vrai avant `setup`, prépare ses sons, et lui relaie `moved` et `quiet`. Sans lui (`--water-stir=off`), le monde sonne comme avant ce lot.

| Appel | Quand | Effet |
|---|---|---|
| `water.touched(kind, at, force, body)` | relié au signal | `enter`, `leave`, `stroke` ; `step` est ignoré |
| `water.follow(delta, oreille, joueur)` | à chaque image, après `WaterStir.follow` | joue ce qui vient d'arriver |
| `dive(entering, speed)` de `open_world_sound.gd` | la tête du joueur passe la surface (`open_moves._voice`) | muet si son corps vient de sonner |
| signal `heard(kind, id, at, db, own)` | un son part | pour les preuves |

Le pas dans l'eau n'est pas ici : `open_world._matter` rend `eau` dès que la surface dépasse le sol de 2 cm sous la patte, pour le joueur et les bêtes.

## Ce qu'on entend

Aucune recette neuve : tout vient de la rive et de la sortie de l'eau, sans rien recalculer dans le cache.

| Événement | Sons |
|---|---|
| entrée | `wake_land` (un clapot) pour un petit corps ou une entrée lente, `dive_in` pour un plongeon, en fondu de l'un à l'autre (`PLUNGE`) ; au-delà de `SPRAY_FROM`, des gouttes retombent un peu après (`mouth_drip`) |
| sortie | `dive_out`, plus bas |
| brasse | `wake_eddy`, abaissé ; jamais deux fois la même variante, niveau, hauteur et instant tirés au sort ; une brasse faible du joueur se tait parfois, jamais deux de suite |

- **Une entrée, un son.** Le corps et la tête qui passent la surface à moins d'une seconde (`TWICE_S`) ne font qu'un son, dans les deux ordres. Pareil à la sortie. Une sortie entre deux entrées les sépare.
- **Le joueur** a quatre voix à lui, sur `WorldMoves` : la plus vieille cède, aucun son n'est sauté.
- **Les bêtes** en ont cinq pour toutes (`SLOTS`), sur `WorldHerdWater0..4`, vers `WorldHerdSteps` : même limiteur que leurs pas, et même recul devant un cri d'alerte, de fuite ou de menace. Entre deux brasses de bêtes, 0,15 à 0,45 s. Distance, côté et portée : les lois de `herd_steps.gd`.
- **Tête sous l'eau**, tout passe par le filtre de `World`, comme le reste de la surface.

## Une grande chute

Au-dessus de la force 1 (`enter` seulement, 2 au plus), ce qui grandit est d'abord le claquement et la matière : l'eau ne glougloute presque plus.

**Le plafond des bonds est plus bas** (`LEAP_DB`, rejoint en arrondi), pour laisser sa place à la chute ; il remonte à celui d'avant entre les forces 1 et 1,31 (`LEAP_FADE`). Un corps plus lourd n'est jamais plus discret. Pour un bond d'un mètre, rien ne change jusqu'à 15 kg ; 20 kg perd 0,2 dB, 30 kg 0,8, 50 kg 1,8, 80 kg 2,8, 150 kg 3,6. À la force 1 juste, rien ne change jusqu'à 10 kg ; 20 kg perd 0,8 dB, 80 kg et plus 3,6. Sorties et brasses n'ont pas bougé.

| Moment | Son | Ce qui change avec la chute |
|---|---|---|
| le choc | les 75 premières millisecondes de `dive_in`, un claquement large, et `downpour` ralentie : la nappe qui se déchire | claque plus fort (`STRIKE_DB`) et plus grave (`SLAM_PITCH`) ; la déchirure élargit surtout le choc d'un corps léger (`TORN_DB`) |
| juste après | la suite de `dive_in`, ses bulles | 9 dB plus bas, puis 17 quand la pluie culmine, et rien après elle (`GURGLE_DB`) |
| la cavité se referme, 0,27 s après à 15 kg, 0,36 à 80, 0,43 à 230 | `boue`, une succion très ralentie, coupée après son premier gonflement (`SEAL_CUT_S`) | plus forte et plus basse (`SEAL_*`) |
| l'eau retombe en pluie, de 0,4 à 1,7 s selon le corps | la même averse, sous une enveloppe | plus longue, plus forte, plus grosse (`RAIN_*`) |
| l'eau brassée continue, une mousse qui pétille et s'éteint | la même averse encore, 17 dB sous la pluie, puis de moins en moins | plus longue avec la masse et la chute (`FOAM*`) : un peu plus que les bulles du bond |

Les gouttes isolées (`mouth_drip`, 95 % de l'énergie dans un tiers d'octave) disparaissent en fondu de la force 1 à 1,15. Toutes les doses suivent ce que la force dépasse 1 : pas de marche. La version d'avant en avait une pour un corps de plus de 100 kg, dont l'énergie passe 1 kJ avant que sa force ne passe 1.

**Un choc sur l'eau n'est pas une note**, et une bulle en est une, de 30 ms. La part du tiers d'octave le plus fort se mesure donc par tranche de 43 ms (`leading` de `water_touch_measure.py`) : 13 à 26 % dans de l'eau réelle (mesures du juge, enregistrements non gardés), **30 % au plus ici**. Sur le son entier, l'ancienne chute paraissait large (20 %) alors qu'elle gargouillait (41 à 50 % par tranche). `life_plop` avait été essayé pour la cavité, et écarté : 83 à 95 %.

**Calé sur l'image.** `fall_of` retrouve la vitesse d'entrée à partir de la force et de la masse, puis refait le calcul de `landscape/water_stir_burst.gd` : la cavité sonne quand la colonne part, la pluie commence avec les premières gouttes de la nappe, culmine à 90 % de son vol, tombe de 13 dB quand la colonne est retombée, et finit avec la dernière goutte ; seule la mousse dure après, comme l'écume de l'image. Ces constantes sont groupées sous « Une grande chute : l'image ». Si la loi change, les changer aussi ; la preuve compare les deux.

**Ce que disent les études**, idées seulement :

- La cavité se referme environ 2,3·√(rayon / g) après le choc, **selon la taille du corps et presque pas selon la hauteur** : [Glasheen et McMahon 1996](https://pubs.aip.org/aip/pof/article-abstract/8/8/2078/260058/Vertical-water-entry-of-disks-at-low-Froude) (résumé lu). Une chute plus haute ne la retarde donc pas ; un corps plus gros, si. L'image fait de même.
- Sous l'eau, le choc rayonne peu ; c'est la fermeture qui donne l'impulsion la plus forte, puis plus de vingt oscillations qui s'éteignent, et un bruit large venu des petites bulles. La note baisse quand la vitesse monte : f = 709 - 42·Fr (Hz), pour un projectile de quelques centimètres : [Liu et coll. 2026](https://arxiv.org/abs/2602.22761).
- Une bulle sonne d'autant plus bas qu'elle est grosse, environ 3,26 / rayon (Minnaert). À l'échelle d'une bête, la cavité entière serait sous 20 Hz, inaudible : la note est donc **un choix**, en 1 / rayon à partir d'un petit corps, jamais sous 0,3 fois le son d'origine.

Aucune des études lues ne mesure le son d'un gros corps dans l'air.

**Bond d'un mètre, chutes de 5 et de 15 m**, joueur, moyenne de six tirages. relevé dans le moteur le 27/12 :

| Masse, hauteur | Force | 50 ms les plus forts | Claquement seul | 400 ms | Énergie, dB(A), contre le bond | Durée au-dessus de -52 dBFS | Tiers d'octave par tranche | Limiteur, moyen et pire |
|---|---|---|---|---|---|---|---|---|
| 15 kg, 1 m | 0,89 | -23,9 dBFS | -27,6 | -28,2 | | 1,45 s | 61 % | 0 |
| 15 kg, 5 m | 1,00 | -23,3 | -27,0 | -27,6 | +0,6 | 1,49 s | 61 % | 0 |
| 15 kg, 15 m | 1,23 | -23,7 | -23,6 | -27,2 | +3,0 | 1,57 s | 25 % | 0,4 et 1,2 dB |
| 80 kg, 1 m | 0,89 | -22,7 | -26,1 | -26,6 | | 1,72 s | 60 % | 0 |
| 80 kg, 5 m | 1,40 | -21,6 | -21,4 | -25,2 | +3,8 | 2,12 s | 26 % | 1,5 et 3,2 dB |
| 80 kg, 15 m | 1,71 | **-20,6** | -20,4 | **-24,0** | +4,7 | 2,26 s | 25 % | 1,4 et 3,1 dB |
| 230 kg, 1 m | 1,12 | -22,2 | -22,1 | -26,1 | | 2,04 s | 23 % | 0,7 et 1,3 dB |
| 230 kg, 5 m | 1,70 | -20,2 | -20,1 | -23,9 | +2,0 | 2,71 s | 25 % | 1,1 et 2,1 dB |
| 230 kg, 15 m | 2,00 | **-20,0** | -19,9 | **-23,2** | +2,6 | 2,95 s | 28 % | 1,6 et 2,0 dB |

La chute de 15 m contre le bond, sur 50 puis 400 ms : +0,2 et +1,0 dB à 15 kg, +2,1 et +2,5 à 80, +2,2 et +2,9 à 230. À 15 kg, le bond est sous le plafond et n'a pas baissé : la chute s'y distingue surtout par le claquement (+4,0 dB). Un bond de 80 kg garde sa note de bulle sur ses 50 ms les plus fortes ; une grande chute, non. Le limiteur dépend du morceau d'averse et du niveau tirés au sort ; 3,5 dB au pire sont admis. Au-delà, baisser d'abord `TORN_DB`.

Avant cette reprise, le bond de 230 kg durait 2,55 s ; une mesure coupée à 2 s l'avait écrit 2,00.

## Régler

Constantes en tête du fichier. Niveaux : `SLIP_DB`, `SPLASH_DB`, `LEAVE_DB`, `STROKE_DB` (à force 0, puis 1) ; masse : `HEFT_DB`, `PITCH`. Plongée depuis la nage : `DIVE_DB`. Une grande chute : `LEAP_DB` pour l'écart avec un bond, `STRIKE_DB` pour un claquement plus fort, `GURGLE_DB` pour plus ou moins de bulles, `RAIN_DB` pour la pluie, `FOAM_DB` et `FOAM` pour la mousse ; surveiller la part par tranche et le limiteur.

## Mesures

Dans le moteur, sans fenêtre, le 27/12/2026 : ce que chaque lecteur a joué est relevé à chaque image, puis remixé hors ligne avec les mêmes filtres et limiteurs. Émergence au-dessus du fond calme de la rive (-30,5 dBFS), et entre parenthèses au-dessus du fond calme d'un lac du monde ouvert (-44,2 dBFS) :

| Son du joueur | Émergence | Crête | Visé |
|---|---|---|---|
| entrée, 20 kg, force 0,2 | +11,9 dB (+25,9) | -20,1 dBFS | |
| entrée, 20 kg, force 0,5 | +13,4 dB (+27,7) | -18,3 dBFS | |
| entrée, 20 kg, force 1 | +18,7 dB (+32,4) | -15,2 dBFS | 12 à 20 |
| entrée, 3 kg, force 1 | +13,1 dB (+26,8) | -16,7 dBFS | |
| entrée, 400 kg, force 1 | +21,6 dB (+33,3) | -14,9 dBFS | crête : -12 |
| sortie, 20 kg, force 0,2 | **+5,8 dB** (+20,8) | -20,1 dBFS | 6 à 12 : manqué de 0,2 |
| sortie, 20 kg, force 0,7 | +10,1 dB (+25,6) | -17,1 dBFS | 6 à 12 |
| brasse, force 0,35 | +5,2 dB (+21,4) | -22,0 dBFS | 4 à 10 |
| brasse, force 1 | +9,1 dB (+25,0) | -18,3 dBFS | 4 à 10 |

La valeur en gras est à la borne et le contrôle la compte ratée. Avec les mêmes réglages et la même crête, elle a valu +6,1, puis +6,0 : c'est le fond, vivant, qui bouge d'un passage à l'autre. Rien n'a plus de 0,4 % de son énergie au-dessus de 4 kHz. Le plafond des bonds a baissé les entrées à force 1 : +20,2 dB avant lui à 20 kg, +25,6 à 400.

**Dans un lac calme du monde ouvert, l'eau ressort donc 11 à 16 dB de plus qu'au bord de la mer.** C'est un choix : un simple pas dans l'eau y dépasse déjà le fond de 21 dB, et des sons calés sur ce fond-là mettraient un plongeon plus bas qu'un pas.

- **Bête contre joueur**, même masse, à 5 m : -2,9 dB à l'entrée, -2,1 dB à la brasse. À 5, 15 et 35 m : -27, -33 et -44 dBFS. À 10 m sur le côté, 9 à 14 dB d'écart entre les oreilles.
- **Vingt bêtes de 90 kg** qui entrent en deux secondes, à 10 m : -30,8 dBFS, crête -12,9, limiteur jamais atteint. Les 14 sons du joueur partent tous. Avec tout le reste, crête -12,5.
- **Tête sous l'eau** : le filtre de `World` (650 Hz) retire 11,7 dB au-dessus de 1 kHz, mesuré sur les mêmes sons avec et sans lui. Le contrôle en demande 12 entre deux tirages différents : il a donné -12,8, -12,5, puis -11,4, compté raté.
- **Plongée lente** (0,8 m/s) : elle se perdait 5,9 dB sous la boucle sourde, elle passe 3,4 dB au-dessus.

## Refaire la preuve

Sans fenêtre, une place Rust, `APPDATA` à part ; en trois passages de moins de trois minutes (`--only`) :

```bash
godot --headless --fixed-fps 60 --path godot -s res://audio/ambience/water_touch_proof.gd -- --out=<dossier>
python godot/audio/ambience/water_touch_measure.py check <dossier>
```

`--only=levels`, puis `far,under,moved,travel,matter`, puis `twice,herd,real,fall`, puis `big` (les grandes chutes, avec `--before=<water_touch.gd d'avant>` : 1, 5 et 15 m, trois masses, les trois variantes du choc), chacun dans son dossier ; `--mode=extract`, puis `extract <dossier> <x.mp3>`, pour l'extrait. `matter` appelle `open_world._water_over` et demande `WaterStir` branché dans `open_world.gd`.

## Limites

- **Le « pschitt » d'une grande chute** (`juge`, 7/10, 27/12) : après le choc, le son se creuse de 12 à 16 dB, puis la pluie remonte presque au niveau du choc et retombe en 0,2 s. Il peut passer pour un second plouf. Piste non essayée : `RAIN_DIP_DB` de -16 vers -10, et une descente plus lente après le sommet.
- Jamais écouté, jamais essayé en jeu.
- **Au loin, l'eau faiblit bien plus qu'elle ne s'assourdit.** Le filtre est bien appliqué (3 844, 2 890 puis 1 614 Hz à 5, 15 et 35 m), mais ces sons sont déjà sourds au départ : leur centre ne descend que de 491 à 441 Hz.
- Une grande chute : le joueur seul est mesuré, pas une bête ni une harde qui saute ; au-delà de 32 kJ (force 2), la force ne dit plus la vitesse et la pluie d'un corps très lourd peut finir un peu avant l'image.
- Un corps de 20 kg ne s'entend plus au-delà de 45 m, comme ses pas.
- **Une bête ne nage pas dans un lac** : `open_herds.gd` lit sa profondeur d'eau par `depth_at`, qui ne connaît que la mer. Dans un lac, elle entre et sort, sans brasse.
- Une bête qui appelle au calme ne fait pas reculer l'eau, seulement un cri d'alerte, de fuite ou de menace.
