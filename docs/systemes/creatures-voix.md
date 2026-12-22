# La voix tirée du corps : le branchement côté créature

La synthèse, les émotions et le mixage sont à la direction Son : voir [voix-des-creatures.md](../son/voix-des-creatures.md). Ici, seulement ce que le corps lui donne. Entrée : [creatures.md](creatures.md).

## Le branchement

Code : `godot/locomotion/creature.gd`.

| Point | Détail |
|---|---|
| `_build_voice` | à `setup`, donne à `setup_from_body` : `mass_kg` (masse), `neck_m` (longueur des os du cou), `head_m` (os de la tête), `preset` (entrée `voice` du préréglage de peau) |
| `species_seed` | graine de l'espèce, à poser **avant** `setup` |
| `individual_seed` | écart propre à l'individu, avant `setup` |
| `set_voice_state(d)` | état (faim, froid, peur, fatigue) ; sans effet tant que la voix n'est pas construite |
| `cry(emotion)` | pousse un cri et met le corps en alerte |
| volume | baisse avec la distance caméra-tête |

## Qui appelle

`godot/shore/shore_stage.gd` (direction Jeu) :

- graine de la chasseuse : tirée de la graine de la partie et du genre ;
- genre du chasseur posé sur la voix après l'entrée dans l'arbre ;
- `set_voice_state` pendant la partie.

## Essayer

Dans `locomotion_proof.tscn` : touche V (manette : X). La scène `godot/scenes/voice_proof.tscn` appartient au son.

## Limites

- La bouche et le régime du format 3 ne sont pas passés à la voix.
- Le saut déclenche un cri « alert » (`Creature.jump`).
- Personne n'a écouté le résultat : vérifié par un cri sans erreur dans le journal seulement.
