# Brancher un son (pour les autres directions)

Mis à jour le 22/12/2026.

« Je veux qu'un son joue quand X arrive. » Voici où appeler quoi. Le son obéit : il ne décide jamais d'une règle. Retour à [la vue d'ensemble](README.md).

## Où est le nœud

| Où | Nœud | Détail |
|---|---|---|
| Rive (`shore/shore_stage.gd`) | `_ambience` | [ambiance-de-la-rive.md](ambiance-de-la-rive.md) |
| Cellule (`game/game.gd`) | `_sound` | [cellule.md](cellule.md) |
| Une créature | `creature.cry(emotion)`, `creature.set_voice_state(d)` | [voix-des-creatures.md](voix-des-creatures.md) |
| Musique | rien à appeler : le chef lit l'état tout seul | [musique.md](musique.md) |
| Trame | un `trame_sound.gd` ajouté à l'écran | [trame.md](trame.md) |

## Règles

1. **Ne pas renommer une méthode publique du son sans prévenir** la direction son.
2. Attention aussi dans l'autre sens : le chef d'orchestre lit des variables d'autres systèmes (`_ui.screen`, `_passage`, `_shore`, `_stage`, `_world`, `_sound`, `_progress` du jeu ; `now`, `player.motor`, `_brooding`, `_heir`, `_finished`, `_won` de la rive ; `_step` de l'Étiage). Les renommer casse la musique **sans erreur visible** : prévenir.
3. Un son manque ? Le demander à la direction son : un message, et une ligne dans son [tableau](../studio/dir-son.md). Ne pas écrire dans `godot/audio/**`.
4. Un son ne change jamais une règle de jeu.
5. Unités : masses en **kg**, vitesses en **m/s**, distances en **mètres**, niveaux et forces de **0 à 1**.
6. Un appel peut rester muet si les sons ne sont pas encore calculés : ne rien attendre de lui.

## Événement du jeu vers appel

« Fait » : l'appel existe dans le code. Aucun n'a été essayé en jouant pour cette page.

| Événement | Appel | État |
|---|---|---|
| Un pas | `_ambience.footstep(surface, kg, impact_speed, leg, at)` | fait (5 surfaces sur 9) |
| Atterrissage | `_ambience.land(kg, vitesse)` | fait |
| Sortir de l'eau, au sec | `_ambience.shake(kg)` | fait |
| Entrer ou sortir de l'eau | `_ambience.dive(entre, vitesse)` | fait |
| Tête sous l'eau | `_ambience.set_submerged(0 à 1)` | fait |
| Boire | `_ambience.drink()` | fait |
| Manger | `_ambience.chew(&"tendre")` | fait ; `dur`, `chair` non utilisés |
| Se coucher | `_ambience.lie_down(kg)` | fait |
| Battement, toile, plané | `_ambience.wing(...)`, `set_glide(...)` | fait |
| Respiration du joueur | `_ambience.set_breath(rythme, profondeur, froid)` | fait |
| Neige creusée, projetée | `_ambience.snow_dig(f)`, `snow_throw(f)` | fait |
| Déterrer un tubercule | `_ambience.dig(force, kg)` à chaque coup, `unearth(kg)` à la sortie | **à brancher** |
| Petite bête qui détale | `_ambience.scurry(distance_m, pan, taille)` à la fuite | **à brancher** |
| Heurter ou frotter un obstacle | `_ambience.bump(v, matiere, kg)` au contact, `scrape(v, matiere, kg)` à chaque image | **à brancher** (collisions à venir) |
| Frôler l'herbe haute | `_ambience.brush(vitesse)` | **pas branché** |
| La nuit tombe | `_ambience.set_night(niveau)` | fait |
| Une chasseuse avertit ou charge | `_ambience.set_tension(1.0)`, puis `0.0` | **à brancher** (`shore_stage.gd`, après `_hud.threaten(angle)`) |
| Événement du jour annoncé | `_ambience.announce(&"crue", 0.5)` | fait |
| Aurore, étoile filante | `_ambience.aurora(l)`, `meteor()` | fait |
| Éclair | `_ambience.strike(m)` ou `thunder(m, force)` | `thunder` fait |
| Une créature crie | `body.cry("alert")` | fait |
| Faim, froid, peur, fatigue | `player.set_voice_state({...})` | fait (joueur) |
| Cellule : danger, énergie, effort | `_sound.set_danger`, `set_energy`, `set_effort` | fait |
| Cellule : bouchée | `_sound.play_bite(sorte, série)` | fait |
| Cellule : autre événement | `_sound.play_event("divide")` | fait |
| Bouton de menu | `_sound.play_event("ui_accept")` | fait en jeu (cellule) |
| Portée, choix du petit, première inspiration (musique) | rien à faire | automatique |
| Choix dans la Trame | `sound.gesture(&"diet", prix)` | appelé par l'écran, écran pas dans le jeu |
| Règle « la pluie couvre les pas » | lire `_ambience.masking()` | **aucune règle ne le lit** |

## Exemple : ajouter un frôlement sur la rive

Dans le code de la rive, quand le corps traverse de l'herbe haute, à chaque image si l'on veut (le nœud espace lui-même les sons) :

```gdscript
_ambience.brush(player.motor.speed)
```

## Le volume

Ne pas régler de bus depuis le jeu : la table est dans `sound_buses.gd` ([mixage-et-bus.md](mixage-et-bus.md)). Pour les réglages du joueur : `SoundBuses.set_volume(groupe, 0..1)`.

## À la fermeture

Appeler `SoundDirector.shutdown()` avant `get_tree().quit()` (déjà fait dans `game.gd`).

## Accès publics ajoutés au lot 13

- `creature_voice.set_genre(genre)` : pose le genre de chasseur. À utiliser à la place de l'écriture dans `_voice.body.genre` (`shore_cast.gd`, `shore_stage.gd`).
- `sound_director.play(sound, bus, db, semitones)` : joue un son brut de la banque. À utiliser à la place de `_sound._play` (`progress.gd`).

Les anciens accès marchent encore ; les appelants ne sont pas encore passés sur ces méthodes.
