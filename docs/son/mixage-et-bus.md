# Mixage et bus

Mis à jour le 27/12/2026.

Un **bus** est un canal de mixage : on y règle le niveau et les effets de tout ce qui le traverse. Les bus sont créés par le code (`godot/audio/sound_buses.gd`), sans toucher à `project.godot`. Retour à [la vue d'ensemble](README.md).

## La table des niveaux (`LEVELS`, en dB)

| Bus | dB | Ce qu'il transporte | Part vers |
|---|---|---|---|
| `Game` | +3,5 | tout | `Master` |
| `Music` | 0 | porte de l'ouverture, aucun son aujourd'hui | `Game` |
| `Score` | -1 | notes et signatures de la musique | `Game` |
| `Ambience` | -4 | eau de la cellule, et elle seule | `Game` |
| `Sfx` | 0 | événements de la cellule, construction de la Trame, sortie de l'eau : la cellule se règle à part (`CELL_EVENTS_DB`, plus bas) | `Game` |
| `Ui` | 0 | menus, gestes de la Trame | `Game` |
| `Voice` | -5,5 | cris des créatures | `Game` |
| `World` | -3,5 | rive : vent, pluie, pas, faune | `Game` |
| `WorldRiver` | -3,5 | rivière | `Game` |
| `WorldBody` | -7 | plongée, sous l'eau, gestes et souffle du corps | `Game` |
| `OpeningAir`, `OpeningWater` | 0 | ouverture | `Game` |

Bus ajoutés par d'autres fichiers : `WorldBed` (vent et feuilles), `WorldFlood` (crue), `WorldSpot` (mouches), `WorldFauna0` à `3` (appels de faune), `WorldLife0` et `1` (vie sonore de fond), `WorldScurry0` à `2` (petites bêtes qui détalent), `WorldMoves` (pas et gestes : aigus coupés à 4,5 kHz, limiteur à −12 dB), tous vers `World` ; `WorldBite0` à `2` (nos morsures) vers `WorldMoves`, `WorldHerdBite0` à `3` (celles des bêtes) vers `WorldHerdSteps` ; `TrameSkin` vers `Sfx`.

## Effets

- **Limiteur** sur `Master` : crête à `CEILING_DB` = -1 dB, relâchement 0,2 s.
- **Passe-haut de la cellule** : `SUB_CUT_HZ` = 32 Hz, 6 dB par octave, sur `Ambience` et `Sfx` (retire l'infra-grave).
- `Ambience` : passe-bas piloté par la profondeur et le site, échos courts, réverbération. `Sfx` : échos et réverbération courts.

## La musique et l'ambiance s'effacent

Réglé par le chef d'orchestre (`music/conductor.gd`, `_mix`) :

| Quand | Ce qui baisse | De combien |
|---|---|---|
| un cri joue, ou la scène est `danger` ou `charge` | `Score` | `MUSIC_DUCK_DB` = -5 |
| un cri joue | `World`, `WorldRiver`, `Ambience` | `VOICE_DUCK_DB` = -2,5 |
| pause ou options (dans le monde ouvert : `paused` de `open_world.gd`) | `Score` | `PAUSE_DB` = -8 |

Descente en `DUCK_ATTACK_S` = 0,2 s, retour en `DUCK_RELEASE_S` = 1,5 s. Seuls les cris joués par `creature_voice.gd` comptent : le chef les repère et les range sur le bus `Voice`.

Sous les cris d'un troupeau du monde ouvert (alerte, fuite, menace, charge, douleur, blessure rouverte, mort ; jamais un contact), même effacement : `Score` de -5 dB, `World` et `WorldRiver` de -2,5 dB, entiers sous 15 m du joueur, nuls au-delà de 60 m. Descente en 0,2 s, tenue 2,5 s après le dernier cri proche, retour en 3,5 s (`CALL_HOLD_S`, `CALL_RELEASE_S`). Une salve ne fait que prolonger. `herd_voices.gd` appelle `Conductor.heard_call` ; le chef du monde ouvert fait le reste ; sans chef (`--no-music`, pilotes), `open_world_sound.gd` appelle `Conductor.duck_for_calls` et seule l'ambiance recule. Preuve : `open_world_proof.gd -- --mode=cri`.

Dans le monde ouvert, sous un danger, la vie, puis le vent et la mer se retirent par leurs propres bus ([danger-et-taille.md](danger-et-taille.md)) : les cris et les pas n'y perdent rien. Pas encore appelé par le jeu au 27/12/2026.

Dans la cellule, sous le danger, les événements reculent de `DANGER_DUCK` = 7 dB et l'eau de `AMBIENCE_DANGER_DB` = -9 dB, pour que `hit` et `graze` gardent leur avance (voir [cellule.md](cellule.md)).

## Volumes du joueur

```gdscript
const Buses := preload("res://audio/sound_buses.gd")
Buses.set_volume(&"music", 0.5)          # 0 = muet, 1 = le niveau de la table
var now := Buses.get_volume(&"music")
```

| Groupe | Bus touchés |
|---|---|
| `master` | bus 0 |
| `music` | `Score`, `Music` |
| `world` | `Ambience`, `Sfx`, `World`, `WorldRiver`, `WorldBody`, `OpeningAir`, `OpeningWater` |
| `voices` | `Voice` |
| `ui` | `Ui` |

Le volume d'un groupe est un effet à part (`UserVolume`), ajouté par-dessus la table. L'écran des options (`godot/ui/options_menu.gd`) a les curseurs et les enregistre (`ui/settings.gd`, `put_volume`). Un nouveau groupe s'ajoute dans `GROUPS`.

## Cibles et mesures (LUFS)

Le **LUFS** mesure le volume perçu ; plus le nombre est négatif, plus c'est faible. Cibles provisoires du lot 2 : musique -20, ambiance -24, voix et événements -16 en crête courte, crête ≤ -1 dBFS. La table vise en pratique, d'après ses commentaires : musique au menu et le jour vers -24, globe vers -27, rive calme vers -26, voix en crête courte vers -10 dBFS à 5 m.

Mesures relevées (avant les corrections de timbre en cours) :

| Situation | LUFS |
|---|---|
| Musique : menu / jour / globe | -24,1 / -24,0 / -27,2 |
| Rive calme | -26,3 |
| Mélange de jour | -24,3 |
| Nuit, averse et danger | -17,1 puis -18,3 après correction de la pluie |
| Averse seule | -19,7 (cible -20) |
| Cellule calme / poursuite | -24,4 / -22,3 (lot 10, huit bouchées en 12 s ; remplacé par la section suivante) |

Sous l'averse, le cri émerge d'environ 18 dB dans le médium ; la musique presque pas. Choix provisoire : on laisse, à trancher à l'écoute.

## Comment mesurer

`mix_proof.gd` enregistre le maître avec les vrais sons du jeu (PowerShell ou Git Bash, `godot` = l'exécutable 4.8, voir [rendre-et-mesurer.md](rendre-et-mesurer.md)) :

```bash
godot --headless --path godot -s res://audio/mix_proof.gd -- --out=T:/propagule/out/studio/son/wav --only=mix_jour,voix
ffmpeg -nostats -i mix_jour.wav -af ebur128=peak=true -f null -
```

Situations (`TAKES`) : `musique_menu`, `musique_globe`, `musique_jour`, `ambiance_calme`, `ambiance_averse`, `voix`, `cellule`, `mix_jour`, `mix_nuit_danger`. Sans `--out`, sortie dans `user://mix`.

## La cellule, la goutte et la construction

Réglages du 26/12/2026 ([spec 030](../specs/030-niveaux-d-une-scene-a-l-autre.md)), **jamais écoutés**. Seuls des gains changent.

| Réglage | Fichier | Avant | Après | Pourquoi |
|---|---|---|---|---|
| `LEVELS[&"Ambience"]` | `sound_buses.gd` | 0 | -4 | l'eau descend avec ses événements |
| `CELL_EVENTS_DB` | `sound_buses.gd` | 0 | -6 | tous les événements d'un coup, sans toucher au bus `Sfx` (Trame, sortie de l'eau) |
| `CELL_EVENT_TRIM_DB` | `sound_buses.gd` | 0 | `tier_up` -3, `rebirth` -1,5, `graze` -1,4 | trois sons qui dépassent seuls |
| `AMBIENCE_DANGER_DB` | `sound_buses.gd` | -4 | -9 | sous une poursuite, l'eau s'efface pour laisser `hit` et `graze` devant |
| `SCENE_TRIM_DB[&"germ"]` | `sound_buses.gd` | 0 | -4 | la musique calme suit l'eau |
| `LAYER_DB` | `opening_soundtrack.gd` | 0 | `surf` -5, `lapping` -4, `under` -6 | vagues et eau de la goutte |
| `CUES` | `opening_soundtrack.gd` | -8 ; -6, -4, -2 | -11 ; -11, -9, -7 | plongeon ; trois battements |
| `LAYER_DB` | `trame_mix.gd` | muscles -9, peau -8 | muscles -8, peau -3,3 | 2 à 5 LU sous les os |

**D'où venait l'écart avec le film** : l'eau seule est entre -25,6 et -27,7 LUFS avant réglage. Les -21 à -23 des prises viennent des repas (jusqu'à huit bouchées par seconde), pas de l'eau.

Mesuré avec les réglages finaux, avant puis après (LUFS sur 400 ms à l'instant le plus fort, sauf mention) :

| Quoi | Demandé | Avant | Après |
|---|---|---|---|
| Eau au calme (intégré, sept sites) | -32 à -28 | -25,6 à -27,7 | -29,6 à -31,7, calculé (gain de -4 dB) |
| Division ; mort ; palier | -14 au plus | -11,1 ; -11,5 ; -8,2 | -17,0 ; -17,0 ; -15,0 |
| Renaissance ; choc ; proie mangée | -16 au plus | -10,2 ; -13,8 ; -14,8 | -17,6 ; -19,8 ; -20,6 |
| Frôlement au calme ; sous une poursuite | -16 au plus | -7,6 ; -9,4 | **-15,0** ; -16,7 |
| Entrée dans la goutte, deux graines | -14 au plus | -11,2 ; -10,3 | -15,7 ; -14,7 |
| Marche de l'ouverture à la cellule, deux graines | 3 dB au plus | 4,1 ; 7,4 | 2,5 ; 1,8 |
| Poursuite, au-dessus du fond : frôlement ; choc | à 1 dB près | +18,1 ; +11,8 | +17,7 ; +12,8 |
| Muscles ; peau, sous les os (intégré, deux graines) | 2 à 5 dB | 8 à 9, dans le film | 2,7 et 3,6 ; 3,7 et 4,7 |
| Vrai jeu : manger, médiane ; diviser, plus fort | - | -20,7 ; -8,8 | -27,5 ; -16,4 |
| Crête la plus haute | -4 dBFS au plus | -0,9 | -4,9 |

**Pas tenu** : le frôlement au calme, 1 dB trop fort ; au-dessus de l'eau, le frôlement, la renaissance et le palier perdent 2,6 à 3,4 dB, au lieu de 2 au plus (ce sont les trois sons baissés à part) ; à un pas de construction très lent, les muscles restent 11 dB sous les os et la peau 7. **Pas mesuré** : l'écart entre la musique et l'eau. La musique : section suivante.

```bash
godot --headless --fixed-fps 60 --path godot -s res://audio/levels_proof.gd -- --out=<dossier> --only=vie --seed=1
python godot/audio/levels_measure.py <dossier avant> <dossier après> --marks
```

Situations : `eau` (`--sites=` pour en choisir), `vie`, `evenements`, `poursuite`, `goutte`, `construction`, et `musique-calme`, `-danger`, `-mort`, `-signatures` (musique et eau à part, à lire avec `--gap`). Le jeu avance au pas du son enregistré : deux passes de même graine concordent à 0,6 dB sur les événements (2 dB au pire, sur un choc isolé). `--write-movie` plante sans affichage, d'où ce script.

### La musique de la cellule contre son eau (règle 8)

`danger`, `death` et les signatures servent aussi ailleurs. Une table par lieu les règle, sans toucher à la rive : `CELL_TRIM_DB` et `OPEN_TRIM_DB` de `sound_buses.gd`, lues par `music/conductor.gd` selon l'endroit (`_place_trim`), en plus de `SCENE_TRIM_DB`.

Mesuré le 27/12/2026, vraie partition et vraie eau gardées à part, lagon blanc, graine 1 ; musique moins eau, LUFS intégrés. « Avant la spec 030 » est calculé : seuls des gains ont changé.

| Scène | Réglage | Avant la spec 030 | Depuis, sans ce réglage | Maintenant | Écart à l'avant |
|---|---|---|---|---|---|
| calme (`germ`) | -4, inchangé | -5,4 | -5,4 | -5,4 | 0 |
| poursuite (`danger`) | -7 | -6,8 | -0,3 | -7,3 | -0,5 |
| mort (`death`) | -5 | +1,8 | +5,8 | +0,8 | -1 |
| signatures | -5 | -11 | -7 | -12 | -1 |

Règle 8 tenue. Sous une poursuite, l'eau s'efface de 9 dB au plus fort de la tension, puis de 4 quand l'oreille s'habitue : au premier instant, l'écart à l'avant va jusqu'à +2 dB, la limite. Une autre phrase du calme donne -2,0 au lieu de -5,4 : l'écart dépend de ce qui tombe dans la prise, pas du réglage. La mort reste seule devant l'eau, comme avant. La rive n'a pas bougé.

## Les gestes dans le mélange (mesure du 23/12/2026)

**Émergence** : meilleur écart, sur des bandes de tiers d'octave de 100 Hz à 6,3 kHz, entre les 125 ms les plus fortes d'un geste et le niveau moyen du fond dans la même bande. Elle dit si le geste dépasse du fond, pas s'il est agréable.

Fonds : rive calme (vent 0,1, eau à 25 m ; -30,5 dBFS efficaces), vent fort (0,75), averse (pluie 1, vent 0,75), nuit calme. Valeurs en dB, avant puis après correction, corps de 20 kg (bêtes : taille 0,5 / 0,25).

| Geste | Calme | Vent fort | Averse | Nuit |
|---|---|---|---|---|
| pas herbe (inchangé) | 8,7 | 2,9 | -0,8 | 18 |
| pas boue (inchangé) | 6,2 | 0,3 | 0,2 | 11 |
| pas pierre (inchangé) | 4,4 | -5,2 | -5,1 | 10 |
| pas galets (inchangé) | 5,5 | -1,4 | -2,8 | 10 |
| coup de patte, force 0,4 | 3,0 → 9,4 | -4,4 → 2,1 | -4,5 → 1,9 | 8 → 14 |
| coup de patte, force 1 | 7,7 → 11,7 | -0,5 → 3,5 | -0,6 → 3,4 | 12 → 16 |
| tubercule | 10,3 → 12,8 | 0,8 → 3,3 | 0,9 → 3,4 | 15 → 18 |
| choc 1 m/s | -2,0 → 3,8 | -11,6 → -5,7 | -11,5 → -5,6 | 4 → 9 |
| choc 2 m/s | 2,0 → 6,2 | -6,2 → -2,0 | -6,3 → -2,1 | 6 → 11 |
| choc 4 m/s | 6,5 → 7,6 | -1,8 → -0,6 | -1,8 → -0,7 | 11 → 12 |
| raclement 0,5 m/s | -1,2 → 2,9 | -10,8 → -6,7 | -10,7 → -6,6 | 4 → 8 |
| raclement 2,5 m/s | 9,6 → 5,3 | 0,0 → -4,2 | 0,1 → -4,1 | 15 → 11 |
| petite bête à 2 m | -3,5 / -3,9 → 6,4 / 6,1 | -6,9 / -7,2 → 3,0 / 2,6 | -10 → 0 | 6 → 15 |
| petite bête à 5 m | -6,9 / -7,6 → 2,7 / 2,0 | -10 → 0 | -13 → -3 | 2 → 12 |
| petite bête à 10 m | -14 → -5 | -17 → -8 | -18 → -9 | -6 → 3 |

Un cri reste loin devant (25 dB au calme, crête -9,7 dBFS). La crête la plus haute d'un geste est de -15 dBFS.

Cibles : geste du joueur 6 à 15 dB au calme, petite bête 4 à 10 dB à 2 m et 2 dB au moins à 5 m ; par vent fort, 3 dB au moins pour creuser, le tubercule et un choc à partir de 2 m/s. Hiérarchie : le raclement reste au niveau du pas de même masse, le choc à 4 m/s au plus 6 dB au-dessus d'un pas sur pierre.

Ce qui ne tient pas :

- **Choc** : sous 6 dB au calme à 1 m/s, et pour un corps de 5 kg à toute vitesse ; couvert par le vent fort. Le monter davantage le mettrait à plus de 6 dB d'un pas sur pierre.
- **Raclement** : 3 à 5 dB au calme, pour rester au niveau du pas. Ses 125 ms les plus fortes dépassent encore celles du pas sur pierre de 0,5 à 3 dB (selon la masse) ; ses crêtes restent dessous.
- **Pas** (non modifiés) : pierre et galets sous 6 dB au calme, presque tous couverts par le vent fort.
- **Vent fort** : 2,1 dB pour le premier coup de patte (force 0,4), 1,6 dB pour le tubercule d'un corps de 5 kg.
- **Nuit calme** : tubercule, coups de patte et petite bête proche montent à 14 à 18 dB ; rien ne baisse avec la nuit.
- **Petite bête** : en niveau brut (125 ms), à 2 m elle dépasse maintenant le pas du joueur. À juger à l'oreille.

Commande, depuis la racine (mode film : le son est mixé au pas fixe, la charge de la machine ne compte pas ; 4 min par passe) :

```bash
godot --path godot --write-movie <x.avi> --fixed-fps 60 -s res://audio/ambience/moves_mix_proof.gd -- --marks=<x.json> --mode=measure
python godot/audio/ambience/moves_mix_measure.py <x.avi> <x.json>
```

Deux passes identiques concordent à 0,5 dB en niveau et 0,35 dB en moyenne en émergence ; au pire 1,6 dB (chocs d'un corps de 5 kg). Le film a la taille de la fenêtre du projet : un `godot/override.cfg` temporaire (`window/size/viewport_width=160`, `viewport_height=90`) le rend trois fois plus rapide ; ne pas le commiter.

## Limites connues

- Les niveaux de la Trame ne sont pas calés contre la musique.
- Le curseur général des options agit directement sur le bus 0, sans passer par `set_volume`.
- Aucun équilibre n'a été jugé à l'oreille.
