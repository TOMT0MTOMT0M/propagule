# Mixage et bus

Mis à jour le 22/12/2026.

Un **bus** est un canal de mixage : on y règle le niveau et les effets de tout ce qui le traverse. Les bus sont créés par le code (`godot/audio/sound_buses.gd`), sans toucher à `project.godot`. Retour à [la vue d'ensemble](README.md).

## La table des niveaux (`LEVELS`, en dB)

| Bus | dB | Ce qu'il transporte | Part vers |
|---|---|---|---|
| `Game` | +3,5 | tout | `Master` |
| `Music` | 0 | porte de l'ouverture, aucun son aujourd'hui | `Game` |
| `Score` | -1 | notes et signatures de la musique | `Game` |
| `Ambience` | 0 | eau de la cellule | `Game` |
| `Sfx` | 0 | événements de la cellule, construction de la Trame, sortie de l'eau | `Game` |
| `Ui` | 0 | menus, gestes de la Trame | `Game` |
| `Voice` | -5,5 | cris des créatures | `Game` |
| `World` | -3,5 | rive : vent, pluie, pas, faune | `Game` |
| `WorldRiver` | -3,5 | rivière | `Game` |
| `WorldBody` | -7 | plongée, sous l'eau, gestes et souffle du corps | `Game` |
| `OpeningAir`, `OpeningWater` | 0 | ouverture | `Game` |

Bus ajoutés par d'autres fichiers : `WorldBed` (vent et feuilles), `WorldFlood` (crue), `WorldSpot` (mouches), `WorldFauna0` à `3` (appels de faune), `WorldLife0` et `1` (vie sonore de fond), `WorldScurry0` à `2` (petites bêtes qui détalent), `WorldMoves` (pas et gestes : aigus coupés à 4,5 kHz, limiteur à −12 dB), tous vers `World` ; `TrameSkin` vers `Sfx`.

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
| pause ou options | `Score` | `PAUSE_DB` = -8 |

Descente en `DUCK_ATTACK_S` = 0,2 s, retour en `DUCK_RELEASE_S` = 1,5 s. Seuls les cris joués par `creature_voice.gd` comptent : le chef les repère et les range sur le bus `Voice`.

Dans la cellule, les événements reculent devant le danger de `DANGER_DUCK` = 7 dB (voir [cellule.md](cellule.md)).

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
| Cellule calme / poursuite | -24,4 / -22,3 (lot 10) |

Sous l'averse, le cri émerge d'environ 18 dB dans le médium ; la musique presque pas. Choix provisoire : on laisse, à trancher à l'écoute.

## Comment mesurer

`mix_proof.gd` enregistre le maître avec les vrais sons du jeu (PowerShell ou Git Bash, `godot` = l'exécutable 4.8, voir [rendre-et-mesurer.md](rendre-et-mesurer.md)) :

```bash
godot --headless --path godot -s res://audio/mix_proof.gd -- --out=T:/propagule/out/studio/son/wav --only=mix_jour,voix
ffmpeg -nostats -i mix_jour.wav -af ebur128=peak=true -f null -
```

Situations (`TAKES`) : `musique_menu`, `musique_globe`, `musique_jour`, `ambiance_calme`, `ambiance_averse`, `voix`, `cellule`, `mix_jour`, `mix_nuit_danger`. Sans `--out`, sortie dans `user://mix`.

## Limites connues

- Les niveaux de la Trame ne sont pas calés contre la musique.
- Le curseur général des options agit directement sur le bus 0, sans passer par `set_volume`.
- Aucun équilibre n'a été jugé à l'oreille.
