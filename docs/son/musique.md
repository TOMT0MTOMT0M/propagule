# La musique

Mis à jour le 27/12/2026.

La musique est une partition écrite en code autour d'un motif de quatre notes (ré, mi, si, la, à 72 à la noire). Un chef d'orchestre regarde l'état du jeu et choisit une **scène** ; il ne modifie jamais le jeu. La notation du motif et ses variantes sont dans [references/musique.md](../references/musique.md). Retour à [la vue d'ensemble](README.md).

## Les pièces

- `score.gd` : pour une scène et une mesure, la liste des notes (`bar`). Beaucoup de mesures sont vides, c'est voulu.
- `sequencer.gd` : l'horloge.
- `instruments.gd` : `harp` (corde pincée), `bow` (corde frottée), `flute` (souffle), `wood` (lame de bois), `glass` (bol de verre), `skin` (peau), `water` (goutte).
- `conductor.gd` : ajouté une fois par `game/game.gd` (`add_child(Conductor.new(self))`) ; le monde ouvert a le sien (`Conductor.new(self, true)`, voir « Le monde ouvert »).

## Les scènes

| Scène | Quand le chef la choisit | Cycle (mesures, `CYCLES`) |
|---|---|---|
| `menu` | titre et choix de lignée | 10 |
| `globe` | choix du lieu (harpe seule, motif deux fois plus lent) | 10 |
| `silence` | ouverture, portée, moments où la musique se tait | 1 |
| `germ` | cellule : une note d'eau, deux à partir du palier 5 | 6 |
| `danger` | cellule : danger > 0,6 (retour sous 0,3) ; rive : humeur 3 | 2 |
| `charge` | rive : humeur 4 | 1 |
| `death` | cellule morte (3 mesures) ; rive perdue | une fois |
| `emergence` | passage hors de l'eau | une fois |
| `day` | rive, de jour (une couche de plus quand le corps explore) | 16 |
| `dusk` | rive, heure ≥ 0,85 | 8 |
| `night` | rive, heure ≥ 1,8 | 12 |
| `den` | au gîte à partir du crépuscule | 10 |
| `flight` | en vol (fa dièse) | 8 |
| `under` | sous l'eau | 6 |
| `dawn` | nuit gagnée : la créature chante d'abord le motif | une fois |

Sur la rive, l'ordre de priorité est : portée, fin de partie, `charge`, `danger`, `under`, `flight`, `den`, `night`, `dusk`, `day`. L'« heure » et l'« humeur » viennent des règles de la rive. Pendant l'ouverture, deux gouttes du motif tombent à 47,6 s et 53,8 s. Dans la cellule, la musique est transposée avec la tonique des sons, qui change à chaque palier.

## Le monde ouvert

`world/open_world.gd` ajoute un chef à lui, une fois la vie ouverte. Seule `_open_scene()` y choisit : ni écran, ni cellule, ni rive, ni signature. Écrit pour ce que Tom a reproché à l'ancienne version (trop aigu, « slop ») : rien au-dessus du si 3 (247 Hz de fondamentale), ni souffle, ni verre, deux timbres au plus à la fois, et surtout du silence.

| Scène | Quand | Ce qu'elle joue | Tour |
|---|---|---|---|
| `open_day` | heure < 0,85 | trois passages : le motif au bois grave et deux cordes qui restent ; un archet au plancher (ré 2), puis la tête du motif à la harpe ; deux coups de peau et deux pas de bois. Un tour sur deux, d'autres timbres et d'autres chutes | 48 mesures, 160 s |
| `open_dusk` | 0,85 à 1,8 | le motif deux fois plus lent à l'archet grave ; plus tard fa puis mi, et un ré à la harpe | 32 mesures, 107 s |
| `open_night` | dès 1,8 | l'ombre du motif (si bémol) sur les cordes les plus graves ; deux coups de peau seuls ; un archet au plancher sous deux pas de bois | 40 mesures, 133 s |
| `open_den` | à l'abri dès 0,85 | le motif lent à la harpe ; plus tard un archet, puis deux bois | 28 mesures, 93 s |
| `open_alarm` | une bête nous charge | un seul coup de peau par mesure, le premier 1,25 s après le départ ; de loin en loin, deux notes de bois | 2 mesures, 6,7 s |
| `death` | la créature est morte | la scène de la cellule : le motif brisé, une fois | une fois |

**Elle se tait** : pendant un voyage et le chargement (ce qui sonne s'éteint à 30 dB par seconde, l'horloge est remise à neuf : même après un court voyage, la musique repart par du silence), sous l'eau, sous une forte pluie (au-delà de 0,55, retour sous 0,4), et entre les passages. Chaque scène s'ouvre sur 3 à 13 s de silence. Elle recule de 5 dB sous un cri d'alerte, de fuite ou de menace proche ([mixage-et-bus.md](mixage-et-bus.md)).

**Le danger enlève** (pas encore appelé par le jeu au 27/12/2026). Une bête nous a repérés (0,2) : rien ne bouge. Une bête annonce une charge (`danger_level` d'`open_world_sound.gd` à 0,5) : ce qui sonne s'éteint, rien ne le remplace. Elle charge (1) : la scène `open_alarm`, 13 dB plus bas que `danger` sur la rive (`OPEN_TRIM_DB`) ; un double battement ferait cœur de film. On monte d'un cran tout de suite, on n'en redescend qu'après 2,5 s puis 6 s de calme, et la musique repart par du silence, sans le motif à la harpe. Mort, l'alarme tombe aussitôt et la phrase de mort va au bout ; sous l'eau, le battement s'arrête. Détail : [danger-et-taille.md](danger-et-taille.md).

Chaque note est un peu en retard et un peu moins forte que l'écriture (`LOOSE_BEATS`, `LOOSE_DB`), toujours pareil pour la même mesure du même tour.

**Régler**

- Le joueur : options du menu, curseur du groupe `music` (0 = muet). Il n'y a pas encore de menu dans le monde ouvert ; lancé directement par `--world=open`, le réglage enregistré n'est pas relu.
- Couper pour un essai ou un film : `--no-music`, partout (menu, globe, ouverture, cellule, Trame, rive, monde ouvert). Hors du monde ouvert, le chef tourne et son bus `Score` est muet : l'ambiance recule toujours sous un cri. Dans le monde ouvert, il n'est pas créé. Les pilotes `--ribbon=…` n'ont jamais de musique.
- Suivre : `--music-trace` écrit chaque scène et chaque note dans le journal, avec l'heure et le niveau.
- Le volume d'une scène : `SCENE_TRIM_DB` de `sound_buses.gd` (+3 dB pour les quatre scènes). La longueur des silences : `CYCLES` et les numéros de mesure des fonctions `_open_*` de `score.gd`.
- Une scène n'entre que lorsque toutes ses notes sont prêtes (`Bank.OPEN`, voir « La banque des notes »).

**Mesuré** (rendu hors ligne, partition seule, avant les bus qui ajoutent 2,5 dB ; silence : sous -60 dBFS)

| Démo | crête (dBFS) | LUFS | au-dessus de 4 kHz | silence | plus longs silences (s) |
|---|---|---|---|---|---|
| `ouvert-jour` (320 s) | -12,0 | -29,3 | 0,11 % | 88 % | 47, 46, 45 |
| `ouvert-soir` (107 s) | -14,4 | -29,8 | 0,02 % | 83 % | 44, 37 |
| `ouvert-nuit` (134 s) | -13,9 | -30,4 | 0,18 % | 88 % | 37, 34 |
| `ouvert-gite` (94 s) | -13,6 | -32,2 | 0,14 % | 84 % | 39, 35 |

Aucun clic, aucun échantillon à fond. LUFS ne compte que les passages. Au niveau du jeu, un passage est environ 3 dB au-dessus du fond de la prairie (-30,6 contre -33,4 dBFS efficaces). Extraits : `musique_ouverte_*.mp3` dans `out/studio/son/ouvert/`.

## Les bascules

- Par défaut, à la **prochaine barre de mesure** (une mesure dure environ 3,3 s).
- Au **prochain temps** (0,83 s) pour `danger` et `charge`, ou quand on part du silence.
- `danger`, `charge` et `death` éteignent ce qui résonne (30 dB par seconde). En sortant du danger, le motif revient d'un coup à la harpe, sauf dans le monde ouvert.
- Une scène n'est demandée que lorsque les notes de sa première mesure sont prêtes.
- La toute première phrase entre en fondu.

## Les signatures

| Nom | Contenu | Déclenchée par |
|---|---|---|
| `brood` | ré mi au verre, la à l'eau ; la partition se tait 4,4 s | la portée apparaît |
| `chosen` | le motif à la harpe, reste sur le la | un petit est choisi |
| `first_breath` | la musique se tait, une mesure de silence, motif à l'archet et au bois | la naissance à la sortie de l'eau |
| `organelle` | mi vers si, verre | ébauche prise |
| `division` | un ré qui devient deux | division |
| `deposit` | le motif vite, au bois | dépôt de Strate débloqué |
| `night` | le saut puis le ré aigu | à l'aube, 5,2 s après le chant |

Au passage d'un palier, pas de signature : la musique se tait trois mesures.

```gdscript
conductor.signature(&"first_breath")
```

## Sous la pluie

Quand la pluie du son de la rive dépasse 0,55 (retour sous 0,4), les scènes `day`, `dusk`, `night`, `den` jouent une phrase sur deux, sans verre ni eau, à la corde frottée, plus grave et 5,3 dB plus bas, avec un coup de peau.

## La banque des notes

`music_bank.gd` rend ou relit les notes morceau par morceau (une scène ou une signature), à la demande (`want`) :

| Liste | Quand | Notes, mémoire |
|---|---|---|
| `START` : menu, globe, germe, sortie de l'eau, danger, mort, première inspiration, trois signatures courtes | au départ | 45 notes, 21,9 Mo (81 notes et 42,1 Mo avant le 26/12/2026) |
| `SHORE` : les scènes et signatures que seule la rive joue | dès l'Étiage, ou dès que la rive existe | le reste des 91 notes, 47,3 Mo en tout |
| `OPEN` : les quatre scènes du monde ouvert, la charge et la mort | à l'ouverture du monde ouvert | 21 notes, 12,0 Mo si l'on y entre directement ; 11 notes et 6,2 Mo de plus en venant du menu |

Une note demandée reste en mémoire jusqu'à la fermeture du jeu (`shutdown`, par le nœud `MusicKeeper` sous la racine) : changer de scène ne relit rien. Sur disque, la banque garde son empreinte et la plus récente des autres. Avec `--music-trace`, une note jouée avant d'être prête s'annonce : `MUSIC: … is not ready`.

## Rendre une démo (hors du jeu)

```bash
godot --headless --path godot --script res://audio/music/render.gd -- --out=T:/propagule/out/studio/son/wav
```

`--only=motif,vol` n'en rend que certaines ; `--notes` écrit aussi chaque note. Démos (`DEMOS`) : `menu`, `globe`, `vol_danger`, `cellule`, `rive-jour`, `vol`, `danger`, `nuit`, `aube`, `musique_sig_brood`, `musique_sig_chosen`, `musique_sig_first_breath`, `musique_pluie`, `ouvert-jour` (deux tours), `ouvert-soir`, `ouvert-nuit`, `ouvert-gite`, `ouvert-extrait` (jour puis nuit, 90 s), `parcours`, plus `motif`. Les démos utilisent la même partition et la même horloge que le jeu ; les effacements sous les cris n'y sont pas.

## L'archet

`bow` est joué par **un seul archet** : pas de pupitre, donc pas de battement entre joueurs. Mesuré le 26/12/2026 contre les défauts trouvés dans la partition du film (notes de la banque, partition jouée par la vraie horloge) :

| | Jeu avant | Jeu maintenant | Film, avant puis après | Témoin : la flûte du jeu |
|---|---|---|---|---|
| Gonflement lent de la tenue (sous 2,2 Hz), moyen et pire | 0,8 et 2,5 dB | 0,7 et 1,3 dB | 5,7 et 9,8 dB, puis 2,2 et 4,5 dB | 1,0 et 1,7 dB |
| Même enregistrement d'une note rejoué, au plus tôt (en vol) | 3,3 s | 12,1 s | toujours le même, puis jamais | non corrigé |
| La note atteint la moitié de sa force, médiane et pire | 219 et 331 ms | 107 et 231 ms | 6 et 177 ms, puis 13 et 30 ms (elle part avant le temps) | 113 et 129 ms |

- **Attaque** : `_spoken_bow` ôte le premier dixième de seconde, muet, et relève le début de 9 dB au plus pendant 1,6 s (`_help_speak`), sans rien changer à la tenue ni à la fin. Sous 130 Hz (ré 2, la 2), la montée reste douce, en 0,35 s. Le film peut partir avant le temps ; le jeu non, il ne connaît la note qu'au moment de la jouer. La sonie de chaque scène bouge de 0,34 LU au plus (sous la pluie, l'archet est 0,3 dB plus bas dans la partition pour compenser).
- **Second coup d'archet** : les notes de `Instruments.SECOND_STROKES` existent en deux versions (`bow_62` et `bow2_62` : autre main, vibrato à 5,6 Hz au lieu de 5,1). Dans les scènes de `Score.RETURNING`, l'horloge joue l'une puis l'autre. Une scène nouvelle dont une note d'archet revient en moins de 15 s : l'ajouter aux deux listes.
- **Saut de rang** : une corde frottée peut se bloquer sur son troisième rang et sonner une quinte au-dessus de l'octave. `_on_its_note` recommence la note quand cela arrive. Les deux coups d'archet sont gardés ainsi : `bow_50_l`, écrite ré 3 (menu, sortie de l'eau, aube, première inspiration), sonnait la 4 avant le 26/12.

## Ajouter une scène

1. `score.gd` : l'ajouter dans `CYCLES`, écrire sa fonction, l'appeler dans `bar()`.
2. `conductor.gd` : la renvoyer depuis `_scene()` (ou `_shore_scene`, `_cell_scene`, `_open_scene`). L'ajouter aussi à la liste `START`, `SHORE` ou `OPEN` de `music_bank.gd` : elle est alors prête à l'arrivée ; oubliée, elle est demandée au moment où le chef la veut, et entre en retard.
3. Si elle est urgente ou doit couper : `URGENT`, `CUTS` de `sequencer.gd`. Niveau : `SCENE_TRIM_DB` de `sound_buses.gd` ; pour un seul lieu, `CELL_TRIM_DB` ou `OPEN_TRIM_DB`.
4. Ajouter une démo dans `render.gd`.

La banque découvre les notes d'une scène en parcourant la partition (au moins 12 mesures, deux tours) : une note qui n'apparaîtrait qu'à partir du troisième tour ne serait jamais calculée.

## Ajouter une signature

Longue : son nom dans `Score.SIGNATURES` et un cas dans `Score.signature()` (`wait`, `hush`, `notes`). Courte : une entrée `sig_<nom>` dans `Instruments.SIGNATURES`. Puis l'appeler depuis le chef.

## Limites connues

- Jamais écoutée.
- Seul l'archet a un second coup : harpe, bois et souffle rejouent le même enregistrement à chaque fois (en vol, une même note de harpe revient après 0,8 s). Hors du vol, une note d'archet revient au plus tôt après 13 s (`bow_55`, le jour sous la pluie).
- Monde ouvert : vol et plongée n'ont pas de scène (le corps du joueur n'y vole pas encore) ; en vol, la scène de l'heure continue. Un corps qui entre et sort du gîte sans cesse le soir ramène chaque fois la scène à son silence.
- L'horloge avance avec les images du jeu : une image très longue (chargement, capture) retarde la note suivante. Constaté dans le monde ouvert sur machine chargée, jusqu'à 3 s dans un passage.
- Monde ouvert : un cri du joueur (`player.cry`) n'y efface pas la musique, seuls ceux des troupeaux le font.
- Le chef lit des variables internes d'autres systèmes (`_shore`, `_brooding`, `_heir`, `_step` de l'Étiage…) : les renommer le rendrait muet sans erreur visible.
- Pendant la portée, la partition de l'aube se tait : sa résolution sur le ré aigu ne s'entend plus (à trancher).
- `brood` très douce ; les notes d'archet de `first_breath` se chevauchent.
- `game/ebb_sound.gd` joue encore son propre son à la naissance (`born()`), qui chevauche la première inspiration ; retrait demandé à la direction jeu.
