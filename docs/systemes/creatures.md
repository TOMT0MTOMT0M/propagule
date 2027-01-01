# Les créatures : page d'entrée

Rattrapage écrit le 22/12/2026 par la direction Créatures, d'après le code commité. Rien n'a été lancé pour l'écrire. Suivi au jour le jour : [tableau de la direction](../studio/dir-creatures.md).

## L'idée en une phrase

Une créature est une **recette** (quelques Ko d'entiers). Rust en tire ce qu'elle sait faire, son squelette et sa peau. Godot la met en mouvement et l'affiche. Aucune animation enregistrée.

```
recette  ->  creature_core : capacités, sens (entiers)
         ->  creature_mesh : maillage, robe, voiles
         ->  godot_bridge : CreatureBody, TrameSim, FaunaSim
         ->  godot/locomotion et godot/creature : pose, ailes, peau, voix
```

## Les pages

| Page | Sujet |
|---|---|
| [creatures-recette.md](creatures-recette.md) | Recette format 4, bouche et yeux, type de tête, régime, `compose`, lignes de trame |
| [creatures-sens.md](creatures-sens.md) | Vue et bouche mesurées sur le corps |
| [creatures-faune.md](creatures-faune.md) | Corps et robes tirés d'une graine |
| [creatures-chair.md](creatures-chair.md) | Épaule, croupe, cuisse, section du tronc : des os à la chair |
| [creatures-peau.md](creatures-peau.md) | Peau, œil, mouillé, froid, duvet, chairs |
| [creatures-ailes.md](creatures-ailes.md) | Ailes en tissu et repli (chantier en cours) |
| [creatures-pose-et-allures.md](creatures-pose-et-allures.md) | Marche, trot, galop, vol, repos (chantier en cours) |
| [creatures-optimisations.md](creatures-optimisations.md) | Ce qui est coupé quand on ne le voit pas |
| [creatures-voix.md](creatures-voix.md) | Branchement de la voix sur le corps |
| [creatures-bancs-et-planches.md](creatures-bancs-et-planches.md) | Scènes d'essai, arguments, captures, comment juger |

Pages voisines : [la Trame (règles)](la-trame.md), [la Donne](la-donne.md), [caméra de la rive](camera-de-la-rive.md), [voix des créatures (son)](../son/voix-des-creatures.md). Specs : [005](../specs/005-corps-et-capacites.md), [011](../specs/011-la-trame-editeur-de-creature.md), [012](../specs/012-la-donne-tirage-par-partie.md).

## Où est le code

| Dossier | Contenu |
|---|---|
| `crates/creature_core/src/` | recette, codec, capacités, sens, lignes de trame, constantes (`tuning.rs`) |
| `crates/creature_mesh/src/` | maillage, peau cuite, voiles, familles, `compose`, faune |
| `crates/godot_bridge/src/` | `creature.rs`, `walker.rs`, `aloft.rs`, `trame.rs`, `fauna.rs` (direction Technique) |
| `godot/locomotion/` | corps à l'écran : pose, ailes, chairs, bancs d'essai |
| `godot/creature/` | peau, œil, organes, voiles, shaders |

## Ce qui est en jeu, ce qui ne l'est pas

| Élément | État |
|---|---|
| Corps de la joueuse et de la chasseuse sur la rive, marche, saut, nage, vol | en jeu |
| Peau, yeux, pluie et vent lus sur la météo de la scène, voix | en jeu ; l'image n'a pas été rejugée en jeu après les lots du jour |
| Recette format 4, sens, `compose`, `TrameSim` | en jeu : l'écran de La Trame les appelle ([la-trame.md](la-trame.md)) |
| Faune tirée (`FaunaSim`) | pont fait ; aucun appel dans Godot : la chasseuse reste le corps fixe |
| Animation de construction (`godot/creature/build/`) | à venir : en cours d'écriture, elle aura sa page à sa livraison |

## Reconstruire après un changement de Rust

Seule `dir-technique` compile `godot_bridge` et copie la DLL ([pont.md](../studio/pont.md)). Sans DLL à jour, Godot garde l'ancien comportement sans le dire. Les pages notent ce qui demande une DLL récente.
