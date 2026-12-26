# Le son de la phase cellule

Mis à jour le 26/12/2026.

`godot/audio/sound_director.gd` fait l'eau de la cellule, les sons de ses événements, le pouls et les sons de menu. Le jeu lui pousse des valeurs et des noms d'événements. La musique est à part ([musique.md](musique.md)). Retour à [la vue d'ensemble](README.md).

```gdscript
_sound.set_danger(0.7)          # à chaque image
_sound.set_energy(0.8)
_sound.play_bite(2, 3)          # nourriture n° 2, troisième bouchée d'affilée
_sound.play_event("divide")
```

## Les réglages

| Méthode | Valeur | Effet |
|---|---|---|
| `set_danger(v)` | 0 calme à 1 contact | tension par paliers |
| `set_energy(v)` | réserve du joueur, 0 à 1, à chaque image | pouls lent et plein si haute, rapide et faible si basse |
| `set_effort(bursting, wait)` | effort en cours ; secondes d'attente | poussée, halètements, soupir à la fin |
| `set_player_size(v)` | 0 à 1 | enregistré ; aucun effet sur le son trouvé dans le code actuel |
| `set_depth(v)` | 0 surface à 1 obscurité | assombrit l'eau |
| `set_site(nom)` | un des neuf sites de `SITES` | couleur d'eau, profondeur, bulles, grésil |

Le pouls ne joue pas tant que `set_energy` n'a pas été appelé, et se tait s'il ne l'est plus depuis 0,5 s (pause, menu).

**Tension.** Le danger reçu devient un palier entendu (seuils de montée 0,08, 0,42, 0,78 ; valeurs 0,35, 0,65, 1). Après 4 s sans aggravation, elle retombe vers 45 %. Elle baisse l'eau jusqu'à 9 dB et les autres sons jusqu'à 7 dB, sauf les alertes (`hit`, `graze`, `death`, `shell_clap`, `pulse`) et l'interface.

## Les événements (`EVENTS`)

`play_event(nom, strength := 1.0, level := 0)`. Un nom inconnu affiche un avertissement.

| Famille | Noms |
|---|---|
| Manger | `eat_crumb`, `eat_fiber`, `eat_drop`, `eat_pearl`, `eat_prey`, `grain`, `chain` |
| Vie | `divide`, `rebirth`, `death`, `tier_up`, `hit`, `graze` |
| Effort | `effort`, `pant`, `sigh`, `brush`, `pulse` |
| Organites | `draft_offer`, `draft_hover`, `draft_pick`, `place_organelle`, `shell_clap` |
| Menus | `ui_hover`, `ui_accept`, `ui_back` (l'ancien `ui_confirm` vaut `ui_accept`) |

Pour manger, utiliser `play_bite(kind, streak, strength)` : il combine la matière, une poussière et l'épaisseur de la série, sans effet mitraillette. `tier_up` change la tonique et fait un creux de silence ; `death` fait aussi un creux, plus long, sans changer la tonique.

## Les trois gestes propres

La **voix d'eau** (chapelet de bulles, `voice_*`), le **craquement de membrane** (`creak_*`) et le **claquement de coque** (`shell_clap`). Les deux premiers jouent seuls dans l'eau, avec des bulles, des grésillements et des rumeurs lointaines, à intervalles irréguliers et avec de longs silences.

## Sons de menu

`ui_hover`, `ui_accept`, `ui_back` : des touchers de verre et de bois très courts, trois variantes chacun, sur le bus `Ui`. Leurs recettes sont en cours de correction au 22/12/2026 (ils sonnaient comme des bips).

## Ce que `game/game.gd` appelle aujourd'hui

- Chaque image : `set_danger`, `set_player_size`, `set_effort`, `set_energy` ; `brush` au premier contact.
- À la création : `set_depth`, `set_site`.
- Événements : `play_bite`, `tier_up`, `hit`, `graze`, `divide`, `draft_offer`, `draft_pick`, `death`, `rebirth`.
- Kyste : `shell_clap`, `place_organelle`.
- Boutons : `ui_hover`, `draft_hover`, `ui_back`, `ui_accept`.
- Fermeture : `SoundDirector.shutdown()`.

`game/progress/progress.gd` joue aussi `draft_pick` et appelle une méthode privée (`_play("voice_2", …)`) pour un soupir.

## Essayer et régler

La scène `res://scenes/audio_proof.tscn` offre des curseurs (danger, taille, profondeur) et un bouton par événement. `-- --cellule` exporte les détails et deux scènes ([rendre-et-mesurer.md](rendre-et-mesurer.md)). Dans `EVENTS`, chaque ligne vaut : variantes, bus, volume en dB, écart de hauteur au hasard, accordé ou non.

**Le niveau d'ensemble** ne se règle pas ligne par ligne, mais dans `sound_buses.gd` : `LEVELS[&"Ambience"]` pour l'eau, `CELL_EVENTS_DB` pour tous les événements d'un coup (cartes d'ébauche comprises, menus exclus), `CELL_EVENT_TRIM_DB` pour les rares qui dépassent seuls (`graze`, `tier_up`, `rebirth`). Mesures et commande : [mixage-et-bus.md](mixage-et-bus.md#la-cellule-la-goutte-et-la-construction).

## Limites connues

- Jamais écouté.
- Spectre très chargé sous 200 Hz. Depuis le lot 10, un passe-haut à 32 Hz et un pouls à 73 et 146 Hz ; si le grave paraît maigre, remonter `WATER_LOOP_DB`.
- La phase cellule doit être ralentie : les sons liés à la vitesse seront à réaccorder.
