# La musique

Mis à jour le 22/12/2026.

La musique est une partition écrite en code autour d'un motif de quatre notes (ré, mi, si, la, à 72 à la noire). Un chef d'orchestre regarde l'état du jeu et choisit une **scène** ; il ne modifie jamais le jeu. La notation du motif et ses variantes sont dans [references/musique.md](../references/musique.md). Retour à [la vue d'ensemble](README.md).

## Les pièces

- `score.gd` : pour une scène et une mesure, la liste des notes (`bar`). Beaucoup de mesures sont vides, c'est voulu.
- `sequencer.gd` : l'horloge.
- `instruments.gd` : `harp` (corde pincée), `bow` (corde frottée), `flute` (souffle), `wood` (lame de bois), `glass` (bol de verre), `skin` (peau), `water` (goutte).
- `conductor.gd` : ajouté une fois par `game/game.gd` (`add_child(Conductor.new(self))`).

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

## Les bascules

- Par défaut, à la **prochaine barre de mesure** (une mesure dure environ 3,3 s).
- Au **prochain temps** (0,83 s) pour `danger` et `charge`, ou quand on part du silence.
- `danger`, `charge` et `death` éteignent ce qui résonne (30 dB par seconde). En sortant du danger, le motif revient d'un coup à la harpe.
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

Quand la pluie du son de la rive dépasse 0,55 (retour sous 0,4), les scènes `day`, `dusk`, `night`, `den` jouent une phrase sur deux, sans verre ni eau, à la corde frottée, plus grave et 5 dB plus bas, avec un coup de peau.

## Rendre une démo (hors du jeu)

```bash
godot --headless --path godot --script res://audio/music/render.gd -- --out=T:/propagule/out/studio/son/wav
```

`--only=motif,vol` n'en rend que certaines ; `--notes` écrit aussi chaque note. Démos (`DEMOS`) : `menu`, `globe`, `vol_danger`, `cellule`, `rive-jour`, `vol`, `danger`, `nuit`, `aube`, `musique_sig_brood`, `musique_sig_chosen`, `musique_sig_first_breath`, `musique_pluie`, `parcours`, plus `motif`. Les démos utilisent la même partition et la même horloge que le jeu ; les effacements sous les cris n'y sont pas.

## Ajouter une scène

1. `score.gd` : l'ajouter dans `CYCLES`, écrire sa fonction, l'appeler dans `bar()`.
2. `conductor.gd` : la renvoyer depuis `_scene()` (ou `_shore_scene`, `_cell_scene`).
3. Si elle est urgente ou doit couper : `URGENT`, `CUTS` de `sequencer.gd`. Niveau : `SCENE_TRIM_DB` de `sound_buses.gd`.
4. Ajouter une démo dans `render.gd`.

La banque découvre les notes en parcourant la partition (au moins 12 mesures, deux tours) : une note qui n'apparaîtrait qu'à partir du troisième tour ne serait jamais calculée.

## Ajouter une signature

Longue : son nom dans `Score.SIGNATURES` et un cas dans `Score.signature()` (`wait`, `hush`, `notes`). Courte : une entrée `sig_<nom>` dans `Instruments.SIGNATURES`. Puis l'appeler depuis le chef.

## Limites connues

- Jamais écoutée.
- Le chef lit des variables internes d'autres systèmes (`_shore`, `_brooding`, `_heir`, `_step` de l'Étiage…) : les renommer le rendrait muet sans erreur visible.
- Pendant la portée, la partition de l'aube se tait : sa résolution sur le ré aigu ne s'entend plus (à trancher).
- `brood` très douce ; les notes d'archet de `first_breath` se chevauchent.
- `game/ebb_sound.gd` joue encore son propre son à la naissance (`born()`), qui chevauche la première inspiration ; retrait demandé à la direction jeu.
