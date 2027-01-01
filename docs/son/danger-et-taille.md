# Le silence qui trahit, et les bruits fins selon notre taille

Écrit le 27/12/2026 par `dir-son`. **Jamais écouté.** Retour à [la vue d'ensemble](README.md).

Deux façons, pour le monde ouvert, de répondre au joueur sans un son de plus : la vie se tait quand une bête nous menace, et les petits bruits s'entendent selon la taille de notre corps. Aucune règle ici : le son reçoit un niveau de danger et une masse.

## Le silence

`open_world_sound.gd`, `danger(level)`. **Le jeu ne l'appelle pas encore** (01/01/2027) : `dir-jeu` pose l'appel avec le morceau C de la [spec 054](../specs/054-la-carcasse-entamee.md), pour 0,5 et 1 seulement.

**Ce qui manque : le niveau 0,2** (« elle nous a repérés », décision 239). Le son le joue déjà, mais le jeu ne sait pas encore dire quelle bête, parmi celles qui nous regardent, peut nous charger. C'est le lot des signes avant une charge qui l'apporte (`menace()`, dans `out/essaim/dir-jeu/decor/signes/signes-final.patch`, notes dans `REPRISE.md` à côté), arrêté le 27/12. À reprendre avec lui, au prochain lot des bêtes : `_life.danger()` rendra alors aussi 0,2.

| Niveau | Ce qu'il veut dire | Ce qu'on entend |
|---|---|---|
| 0 | calme, au gîte, endormi, mort | le monde |
| 0,2 | une bête capable de charger nous a repérés | la vie se tait ; vent, eau et musique ne bougent pas (2 dB au vent) |
| 0,5 | elle annonce sa charge (1,6 s, [troupeaux.md](../systemes/troupeaux.md), « Danger ») | le vent et l'eau reculent, la musique s'éteint |
| 1 | elle charge | un peu plus bas encore, et un coup de peau toutes les 3,3 s |

La plus menaçante décide. **À appeler à chaque image** tant que ça dure : après 1 s sans appel (`DANGER_FORGET_S`), la valeur retombe à 0, donc un appel oublié ne laisse jamais le monde muet. Un voyage la remet à 0 aussi.

| Ce qui baisse | Repérés | Annonce | Charge | Retour (secondes de calme) |
|---|---|---|---|---|
| insectes (cigales, sauterelles) | muets | muets | muets | deux essais brefs vers 5 s et 8 s, puis de 12 à 17 s ; les sauterelles 2,5 s après les cigales |
| vie proche, appels lointains, insecte près de l'oreille | muets | muets | muets | dès 7 s |
| vent, herbe, feuilles | -2 dB | -13 dB en 0,35 s, puis -17 | -22 dB, aigus coupés à 6 kHz | de 1,5 à 10 s |
| mer, rivières | 0 | -6 dB | -7 dB | de 1,5 à 10 s |
| pluie | -1 dB | -3 dB | -4 dB | comme le vent |

- **Il tombe avant la charge.** 0,35 s de descente (`HUSH_S`), pour 1,6 s d'annonce, par les bus : la tension de la rive (`set_tension`), plus lente, ne fait que s'y ajouter.
- **Il ne clignote pas.** Une bête qui hésite entre 0 et 0,2 ne rend rien : la vie reste muette pendant les calmes courts, et son retour repart du début à chaque fois.
- **Il revient par petits retours.** Chaque retour est étiré au hasard de 0,8 à 1,25 (`CHORUS_PACE`) : on ne peut pas compter les secondes. Une annonce neuve pendant le retour refait le silence. À 24 s, l'alerte est close (`CALM_DONE_S`) : les insectes retrouvent leurs fondus lents. D'ici là, les rafales sont bornées (`GUST_AFTER`) : la première vague d'herbe ne dépasse pas celles du calme.
- **Il se lève sans marche.** Un voyage sous la charge rend le fond en 0,5 s (`HUSH_BACK_S`).
- **Il ne couvre et ne coupe rien d'utile.** Ce qui baisse, ce sont les bus `WorldBed`, `WorldSea`, `WorldStream`, `WorldFauna0..3`, et `WorldNear` (l'insecte près de l'oreille et l'appel de secours, coupés même déjà lancés). Cris (`Voice`), pas des bêtes (`WorldHerdSteps`), nos pas et nos gestes (`WorldMoves`), eau remuée et petites bêtes qui détalent n'y passent pas.

**La musique** (`music/conductor.gd`, `_follow_danger`) lit le même nombre, `danger_level`. À l'annonce, ce qui sonne s'éteint et rien ne le remplace. À la charge, la scène `open_alarm` : un seul coup de peau toutes les 3,3 s, le premier 1,2 s après le départ, sous les pas de la bête. On monte d'un cran tout de suite ; on n'en redescend qu'après 2,5 s (charge), puis 6 s (annonce) plus bas : deux charges de suite ne font qu'une alarme. La sortie repart d'une horloge neuve, donc de silence : le motif à la harpe qui salue la fin du danger sur la rive ne sonne pas ici, il romprait le retour du monde. Plonger sous la charge arrête le coup de peau. Mort, l'alarme tombe aussitôt, sans toucher à la phrase de mort. Les cris de charge et de douleur n'effacent pas la musique deux fois : la plus forte des deux raisons l'emporte.

### Pourquoi

- Une sauterelle (*Neoconocephalus ensiger*) coupe son chant 34 ms après l'ultrason d'une chauve-souris ([Faure et Hoy, 2000](https://doi.org/10.1007/s003590050013)). La descente est donc franche. Toutes les espèces ne se taisent pas.
- Les oiseaux de la Sierra Nevada chantent et appellent moins après le cri d'un autour ([Pardo et al., *Ecology*, 2026](https://www.eurekalert.org/news-releases/1127958)) ; des bruants chantants baissent d'un tiers dans les minutes qui suivent ([Ellison, thèse, SFU](https://summit.sfu.ca/_flysystem/fedora/sfu_migrate/15781/etd9248_AEllison.pdf)).
- **Choix de jeu.** Dans la nature, le retour prend des minutes, parfois plus ; ici, une vingtaine de secondes. Le vent, lui, ne se tait pas : il recule pour l'oreille du joueur, qui n'écoute plus que la bête.

## Les bruits fins

`audio/ambience/fine_size.gd`, fonctions pures : `of(masse, genre)` rend un gain et une coupure, `answer(masse)` la hauteur de l'herbe que le corps frôle. **De 15 à 20 kg, la taille de départ, rien ne change.** Une masse nulle vaut « inconnue » : la rive, qui n'en donne pas, sonne comme avant.

| Masse | insecte, grattement | feuille, herbe | goutte | coupure | hauteur |
|---|---|---|---|---|---|
| 0,5 kg | +6,0 dB (borne) | +6,0 dB (borne) | +6,0 dB (borne) | aucune | 1,20 |
| 4 kg | +3,8 | +3,1 | +2,7 | aucune | 1,17 |
| 18 kg | 0 | 0 | 0 | aucune | 1,00 |
| 60 kg | -3,2 | -2,5 | -2,2 | 7,5 kHz | 0,88 |
| 230 kg | -7,1 | -5,7 | -4,9 | 2,9 kHz | 0,75 |

- **Gain** : l'oreille s'éloigne du sol comme la longueur du corps, masse^(1/3), et le son faiblit de 6 dB par doublement de la distance : 6,7 dB par décade de masse. Bornes : -12 et +6 dB.
- **Coupure** : plus la tête est grosse, moins on entend haut (corrélation de -0,79 sur 69 espèces ; 17,6 kHz pour l'homme, 10,5 kHz pour l'éléphant d'Asie : [Heffner, *Acoustics Today*, 2016](https://acousticstoday.org/issues/2016AT/2016Spring/files/basic-html/page24.html) ; jusqu'à 92 kHz pour la [souris](https://www.utoledo.edu/al/psychology/research/psychobio/audiograms/wildhousemouse.html), 33,5 kHz pour le [cheval](https://www.utoledo.edu/al/psychology/research/psychobio/audiograms/horse2.html)). C'est la tête qui compte, pas la masse ; la masse en tient lieu ici. **Forcé pour le jeu** : nos petits sons n'ont presque rien au-dessus de 4 kHz, la vraie pente ne s'entendrait pas.
- Au ras du sol, l'herbe mange les aigus, jusqu'à 18 dB par mètre à 40 kHz ([Lang 2000](https://whale.am28.uni-tuebingen.de/git/j_hartling/paper_2025/raw/commit/f1957a147ffbe9f1b506d41c462e2096043a1c6f/literature/Lang_2000.pdf)) : une raison de plus pour qu'un insecte n'arrive pas jusqu'à une oreille haute.

Appliqué à : pépiements, bourdonnements, froissements et clapotis de la vie proche, petites bêtes qui détalent, gouttes après la pluie, insecte près de l'oreille, herbe au vent, chœurs d'insectes ; hauteur seule pour le frôlement d'herbe. Une goutte de pluie garde sa hauteur : elle ne dépend pas de qui l'écoute. Nos pas, nos repas et nos chocs suivaient déjà la masse (`step_law`, `_heft_pitch`).

**Pas encore entendus** : dans le monde ouvert, rien n'appelle aujourd'hui les petites bêtes qui détalent (`scurry`) ni le frôlement (`brush`), et leurs sons ne sont pas dans la liste d'`open_world_sound.gd`. Le réglage les attend.

## Mesures

Sans affichage, le 27/12/2026, vrais lecteurs et vrais bus, dès 40 Hz. Bête de 90 kg partie de 25 m, joueur de 18 kg qui marche. L'histoire : 6 s de calme, repérés 3 s, annonce 1,6 s, charge et contact 4 s, retour 25 s.

**Le fond** (dBFS, moyenne du moment, sans danger puis avec ; le bord de mer n'a que la prise avec danger)

| Lieu, graine | Calme | Repérés | Annonce | Charge | Retour |
|---|---|---|---|---|---|
| prairie, 1 | -37,3 | -40,1 → -40,9 | -40,5 → -54,2 | -36,0 → -58,8 | -37,8 → -42,4 |
| prairie, 2 | -39,8 | -41,4 → -43,0 | -40,6 → -54,3 | -35,0 → -59,0 | -40,3 → -42,0 |
| prairie, 3 | -35,7 | -37,2 → -40,0 | -38,2 → -56,4 | -34,0 → -62,7 | -36,9 → -40,7 |
| bord de mer, 1 | -36,8 | -41,3 | -43,0 | -47,6 | -38,6 |

**La chute à l'annonce** : 14 à 15 dB de moins un quart de seconde plus tard, en prairie. Dans la prise de l'extrait, une vague d'herbe à -33,8 dBFS tombe à -47,9 ; sans danger, la même vague tient à -34,7. Au bord de mer, 5,5 dB seulement : la mer recule moins que le vent.

**La première vague au retour** (0,5 s la plus forte, dBFS ; calme, puis la plus forte du retour)

| Prairie 1 | Prairie 2 | Prairie 3 | Extrait | Bord de mer |
|---|---|---|---|---|
| -33,3, -38,0 | -37,1, -36,3 | -31,6, -35,2 | -33,7, -35,1 | -34,5, -29,0 |

Au bord de mer, c'est une vague de la mer, que rien ne borne.

**Les temps** (courbe de chaque retrait) : appels lointains revenus à 7,3 s, vie proche à 7,6 s, vent à 8,7 s, mer à 8,0 s, insectes entre 18,5 et 20,5 s après deux essais. Tout ce qui vit est muet moins de 0,7 s après avoir été repéré.

**Le coup de peau** : sa fondamentale est à 73 Hz. -43,1 dBFS, 2 dB sous les pas de la bête au même moment (-41,1, elle est encore loin), 9 dB sous ses pas les plus forts (-34,4). Premier coup 1,21 s après le départ. Crête du mélange la plus haute : -10,9 dBFS.

**Émergence** au-dessus du fond du même moment, en prairie (graine 1, dB, sans puis avec) : cri de la bête à l'annonce 20,8 → 34,3 ; nos pas à la charge 8,4 → 34,0. Les niveaux propres des cris et des pas ne changent pas.

**Les bruits fins**, au marais, mêmes tirages, gardés à part du fond (dBFS, 125 ms les plus fortes ; mêmes boucles au même endroit pour chaque corps)

| Masse | pépiement | bourdon | feuilles | goutte | grattement | frôlement, centre du spectre |
|---|---|---|---|---|---|---|
| 0,5 kg | -40,4 | -36,3 | -36,6 | -27,7 | -33,4 | 1 171 Hz |
| 4 kg | -42,3 | -38,3 | -39,0 | -31,1 | -35,6 | 1 203 Hz |
| 18 kg | -46,1 | -42,0 | -41,8 | -34,1 | -39,6 | 1 004 Hz |
| 60 kg | -49,4 | -45,2 | -44,1 | -36,8 | -42,9 | 893 Hz |
| 230 kg | -54,4 | -49,3 | -48,5 | -40,2 | -48,1 | 777 Hz |

## Régler

| Quoi | Où |
|---|---|
| descente, profondeur, retour du silence | `HUSH_*`, `BED_BACK`, `LIFE_BACK_S`, `GUST_AFTER`, `CHORUS_*`, en tête de `open_world_sound.gd` |
| seuils et mémoire de l'alarme | `OPEN_ALARM`, `OPEN_ALARM_FALL_S`, `conductor.gd` |
| coup de peau du monde ouvert | niveau : `OPEN_TRIM_DB`, `sound_buses.gd` ; notes : `_open_alarm`, `score.gd` |
| bruits fins | en tête de `fine_size.gd` |

## Refaire la preuve

```bash
godot --headless --fixed-fps 60 --path godot -s res://audio/ambience/danger_proof.gd -- --out=<dossier> --mode=danger [--place=prairie|maquis|cote|marais] [--mute]
godot --headless --fixed-fps 60 --path godot -s res://audio/ambience/danger_proof.gd -- --out=<dossier> --mode=taille --place=marais
godot --headless --fixed-fps 60 --path godot -s res://audio/ambience/danger_proof.gd -- --mode=cas
python godot/audio/ambience/danger_measure.py danger <dossier avec --mute> <dossier sans>
python godot/audio/ambience/danger_measure.py taille <dossier>
```

Une minute par passage, le son est enregistré en temps réel. `--mute` : sans l'appel `danger`. `--still` : joueur immobile ; `--at=herbe:12.75,sauterelles:19` : où en sont les boucles à l'annonce (l'extrait).

`--mode=cas` n'enregistre rien et rend `CAS: PASS` : 0,2 tenu une minute, bête qui hésite, tué sous la charge, plongée sous la charge, appel oublié, voyage sous la charge, accalmie de nuit une minute après une alerte, cri de charge et musique.

## Limites

- **Verdict du `juge`** (27/12, 7,5/10, sur mesures) : bon en prairie. **Au bord de la mer, le silence s'entend peu** : le fond ne perd que 6 dB et revient en 0,75 s ; là, seul le cri prévient.
- **Réserve à écouter** : en prairie, le fond tombe 23 dB sous le calme pendant 4 s. Si cela passe pour une panne de son, `HUSH_BED_DB` de -16 à -12.
- **Le 0,2 à brancher en dernier** : la vie reste muette tant qu'une bête nous regarde, même des minutes (décision 239, à juger en jouant).
- Le coup de peau est à peine audible sur un casque ordinaire, et le second peut tomber juste après la fin du danger. On pourra le retirer.
- Jamais écouté, jamais essayé en jeu : `danger` n'est pas encore appelé.
- **On entend à peine les sauterelles, même au calme.** Entre 3 et 5 kHz elles sont à -55 dBFS en moyenne, -46 au plus fort, sous l'herbe au vent (-47 à -52) ; elles la dépassent de 3 dB de 8 à 20 % du temps, 45 % dans la prise choisie pour l'extrait. En prairie, le silence à 0,2 s'entend donc peu ; c'est la chute du vent, à l'annonce, qui trahit. Leur gain (`GAIN`, 0,14) n'a pas été touché.
- Au bord de mer, les insectes sont inaudibles et la mer couvre presque tout le silence.
- Tant que 0,2 dure, la vie reste muette, même des minutes.
- Au désert, en altitude ou sur la glace, il n'y a presque rien à taire.
- La coupure des gros corps s'entend peu : ces sons sont déjà sourds (de 200 à 1 600 Hz). Le centre ne bouge qu'à 230 kg, de 1 385 à 1 240 Hz pour les feuilles. Le gain fait l'essentiel.
- Les chœurs d'insectes et l'herbe ne reçoivent que le gain, pas la coupure.
- Trois graines en prairie, une au bord de mer ; ni marais ni maquis. La pluie sous le danger n'a pas été mesurée ici.
