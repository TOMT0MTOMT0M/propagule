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

Au-dessus de la force 1 (`enter` seulement, 2 au plus), ce qui grandit est d'abord la matière et la durée. Jusqu'à 1, rien n'a changé.

| Moment | Son | Ce qui change avec la chute |
|---|---|---|
| le choc | `dive_in`, et `downpour` ralentie : la nappe qui se déchire | plus grave (`SLAM_*`) et plus large, pas plus fort |
| la cavité se referme, 0,27 s après à 15 kg, 0,36 à 80, 0,43 à 230 | `boue`, une succion très ralentie | plus forte et plus basse (`SEAL_*`) |
| l'eau retombe en pluie, de 0,4 à 2,4 s selon le corps | la même averse, sous une enveloppe | plus longue, plus forte, plus grosse (`RAIN_*`) |

**Un choc sur l'eau n'est pas une note.** Seule la cavité a une hauteur. `life_plop` avait été essayé pour elle, et écarté : 83 à 95 % de son énergie dans un tiers d'octave, un tom une fois ralenti.

**Calé sur l'image.** `fall_of` retrouve la vitesse d'entrée à partir de la force et de la masse, puis refait le calcul de `landscape/water_stir_burst.gd` : la cavité sonne quand la colonne part, la pluie commence avec les premières gouttes de la nappe, culmine avec les plus hautes, et finit quand tout est retombé. Si cette loi change, changer aussi les constantes d'ici ; la preuve compare les deux.

**Ce que disent les études**, idées seulement :

- La cavité se referme environ 2,3·√(rayon / g) après le choc, **selon la taille du corps et presque pas selon la hauteur** : [Glasheen et McMahon 1996](https://pubs.aip.org/aip/pof/article-abstract/8/8/2078/260058/Vertical-water-entry-of-disks-at-low-Froude) (résumé lu). Une chute plus haute ne la retarde donc pas ; un corps plus gros, si. L'image fait de même.
- Sous l'eau, le choc rayonne peu ; c'est la fermeture qui donne l'impulsion la plus forte, puis plus de vingt oscillations qui s'éteignent, et un bruit large venu des petites bulles. La note baisse quand la vitesse monte : f = 709 - 42·Fr (Hz), pour un projectile de quelques centimètres : [Liu et coll. 2026](https://arxiv.org/abs/2602.22761).
- Une bulle sonne d'autant plus bas qu'elle est grosse, environ 3,26 / rayon (Minnaert). À l'échelle d'une bête, la cavité entière serait sous 20 Hz, inaudible : la note est donc **un choix**, en 1 / rayon à partir d'un petit corps, jamais sous 0,3 fois le son d'origine.

Aucune des études lues ne mesure le son d'un gros corps dans l'air.

**Bond d'un mètre contre chute de 15 m**, joueur, même tirage, dans le moteur (27/12) :

| Masse | Force | Volume (400 ms) | Durée au-dessus de -52 dBFS | Centre du choc seul | Centre de tout | Limiteur à la chute |
|---|---|---|---|---|---|---|
| 15 kg | 0,89 puis 1,23 | -28,0 puis -25,7 dBFS : **+2,3 dB** | 1,41 puis 1,55 s | 479 puis 427 Hz | 490 puis 545 Hz | 0 dB |
| 80 kg | 0,89 puis 1,71 | -23,8 puis -21,9 dBFS : **+1,9 dB** | 1,98 puis 2,58 s | 377 puis 306 Hz | 386 puis 415 Hz | 2,6 dB |
| 230 kg | 1,12 puis 2,00 | -22,4 puis -21,4 dBFS : **+1,0 dB** | 2,00 puis 3,26 s | 308 puis 248 Hz | 361 puis 415 Hz | 3,5 dB |

Le choc descend, mais le centre de l'ensemble monte de 7 à 15 % : la pluie apporte des aigus. Crête à -12 dBFS, tenue par le limiteur de `WorldMoves`.

| Chute de 15 m | Choc | Cavité | Pluie |
|---|---|---|---|
| part du tiers d'octave le plus fort | 20 à 22 % | 30 à 32 % | 9 à 11 % |
| largeur qui porte 80 % de l'énergie, 15 / 80 / 230 kg | 2,6 / 2,8 / 3,1 octaves | 2,1 / 2,3 / 2,4 octaves | 4,2 à 4,5 octaves |

La preuve compare aussi les temps à ceux de l'image : cavité et fin de retombée au centième de seconde, et 8 à 10 des 10 plus grosses gouttes retombent pendant la pluie.

## Régler

Constantes en tête du fichier. Niveaux : `SLIP_DB`, `SPLASH_DB`, `LEAVE_DB`, `STROKE_DB` (à force 0, puis 1) ; masse : `HEFT_DB`, `PITCH`. Plongée depuis la nage : `DIVE_DB`.

## Mesures

Dans le moteur, sans fenêtre, le 26/12/2026 : ce que chaque lecteur a joué est relevé à chaque image, puis remixé hors ligne avec les mêmes filtres et limiteurs. Émergence au-dessus du fond calme de la rive (-30,8 dBFS), et entre parenthèses au-dessus du fond calme d'un lac du monde ouvert (-44,5 dBFS) :

| Son du joueur | Émergence | Crête | Visé |
|---|---|---|---|
| entrée, 20 kg, force 0,2 | +12,4 dB (+25,6) | -20,1 dBFS | |
| entrée, 20 kg, force 0,5 | +14,1 dB (+27,3) | -17,5 dBFS | |
| entrée, 20 kg, force 1 | **+20,2 dB** (+32,6) | -14,4 dBFS | 12 à 20 : dépassé de 0,2 |
| entrée, 3 kg, force 1 | +13,8 dB (+26,5) | -14,8 dBFS | |
| entrée, 400 kg, force 1 | +25,6 dB (+36,8) | -12,0 dBFS | crête : -12 |
| sortie, 20 kg, force 0,2 | **+6,0 dB** (+21,4) | -20,1 dBFS | 6 à 12 : manqué de moins de 0,1 |
| sortie, 20 kg, force 0,7 | +10,4 dB (+25,8) | -17,1 dBFS | 6 à 12 |
| brasse, force 0,35 | +5,5 dB (+21,4) | -22,0 dBFS | 4 à 10 |
| brasse, force 1 | +9,3 dB (+24,7) | -18,3 dBFS | 4 à 10 |

Les deux valeurs en gras sont aux bornes et le contrôle les compte ratées. Au passage d'avant, avec les mêmes réglages et les mêmes crêtes, elles valaient +19,4 et +6,1 : c'est le fond, vivant, qui bouge d'un passage à l'autre. Rien n'a plus de 0,4 % de son énergie au-dessus de 4 kHz.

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

`--only=levels`, puis `far,under,moved,travel,matter`, puis `twice,herd,real,fall`, puis `big` (les grandes chutes), chacun dans son dossier ; `--mode=extract`, puis `extract <dossier> <x.mp3>`, pour l'extrait. `matter` appelle `open_world._water_over` et demande `WaterStir` branché dans `open_world.gd`.

## Limites

- Jamais écouté, jamais essayé en jeu.
- **Au loin, l'eau faiblit bien plus qu'elle ne s'assourdit.** Le filtre est bien appliqué (3 844, 2 890 puis 1 614 Hz à 5, 15 et 35 m), mais ces sons sont déjà sourds au départ : leur centre ne descend que de 491 à 441 Hz.
- Une grande chute : le joueur seul est mesuré, pas une bête ni une harde qui saute ; au-delà de 32 kJ (force 2), la force ne dit plus la vitesse et la pluie d'un corps très lourd peut finir un peu avant l'image.
- Un corps de 20 kg ne s'entend plus au-delà de 45 m, comme ses pas.
- **Une bête ne nage pas dans un lac** : `open_herds.gd` lit sa profondeur d'eau par `depth_at`, qui ne connaît que la mer. Dans un lac, elle entre et sort, sans brasse.
- Une bête qui appelle au calme ne fait pas reculer l'eau, seulement un cri d'alerte, de fuite ou de menace.
