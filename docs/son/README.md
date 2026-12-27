# Le son de PROPAGULE : vue d'ensemble

Mis à jour le 23/12/2026.

Tout le son du jeu (musique, ambiance, voix, gestes, menus) est **calculé par le code** : aucun enregistrement, aucun échantillon. Tout vit dans `godot/audio/`.

**Personne n'a encore écouté ces sons.** Ils ont été vérifiés par mesure seulement (niveaux, écrêtage, clics, spectrogrammes, hauteurs). « Vérifié » ne veut jamais dire « ça sonne bien ». Des extraits MP3 attendent l'oreille de Tom dans `out/studio/son/` (dossier non versionné : il n'existe que sur sa machine). Liste : [rendre-et-mesurer.md](rendre-et-mesurer.md).

## Les pages

| Je veux… | Page |
|---|---|
| faire jouer un son depuis une autre partie du jeu | [brancher-un-son.md](brancher-un-son.md) |
| comprendre le calcul, le cache, le premier lancement | [banques-et-caches.md](banques-et-caches.md) |
| régler les volumes | [mixage-et-bus.md](mixage-et-bus.md) |
| la musique | [musique.md](musique.md) |
| les cris des créatures | [voix-des-creatures.md](voix-des-creatures.md) |
| les voix des troupeaux | [voix-des-troupeaux.md](voix-des-troupeaux.md) |
| les pas des troupeaux | [pas-des-troupeaux.md](pas-des-troupeaux.md) |
| les corps qui entrent dans l'eau, en sortent et nagent | [eau-touchee.md](eau-touchee.md) |
| mordre, être mordu, la chute d'une bête | [morsure.md](morsure.md) |
| dormir dehors, la pluie sur les pas | [nuit-dehors-et-pluie.md](nuit-dehors-et-pluie.md) |
| le silence sous le danger, les bruits fins selon la taille | [danger-et-taille.md](danger-et-taille.md) |
| les sons de la rive | [ambiance-de-la-rive.md](ambiance-de-la-rive.md) |
| le son du monde ouvert | [monde-ouvert.md](monde-ouvert.md) |
| le son de la planète vue de haut | [planete.md](planete.md) |
| le sillage de la sortie de l'eau | [sortie-de-l-eau.md](sortie-de-l-eau.md) |
| les sons de la phase cellule et des menus | [cellule.md](cellule.md) |
| les sons de l'éditeur de créature (la Trame) | [trame.md](trame.md) |
| produire un extrait et le contrôler | [rendre-et-mesurer.md](rendre-et-mesurer.md) |

## Le trajet d'un son

1. **Recette** : une fonction qui calcule des échantillons (`*_voices.gd`, `instruments.gd`, `voice_synth.gd`).
2. **Banque et cache** : la recette tourne dans un fil de travail, le résultat est gardé en mémoire et, pour trois banques, sur disque.
3. **Lecteur** : un nœud joue le son sur un **bus** (un canal de mixage de Godot).
4. **Mixage** : les bus vont dans `Game`, puis dans `Master`, qui porte un limiteur.

Les voix des créatures et la Trame n'ont pas de cache sur disque.

## Carte des fichiers de `godot/audio/`

| Fichier | Rôle |
|---|---|
| `sound_buses.gd` | crée les bus, table des niveaux, volumes du joueur |
| `sound_canvas.gd` | outils de synthèse (chocs amortis, bruit filtré, courbes) |
| `sound_director.gd` | nœud de la phase cellule : eau, événements, pouls |
| `sound_voices.gd` | recettes de la cellule et des menus |
| `sound_bank.gd` | banque de la cellule |
| `ambience/world_ambience.gd` et `.tscn` | nœud de la rive : vent, pluie, rivière, pas, faune, gestes |
| `ambience/ambience_voices.gd` | recettes de la rive et de l'ouverture |
| `ambience/motion_voices.gd` | recettes du déterrage, des petites bêtes et du frottement |
| `ambience/wake_sound.gd` | nœud du sillage de la sortie de l'eau |
| `ambience/open_world_sound.gd`, `open_voices.gd`, `open_biomes.gd` | nœud, recettes et table des biomes du monde ouvert |
| `ambience/bite_sound.gd`, `bite_voices.gd` | nœud et recettes de la morsure |
| `ambience/night_out.gd`, `rain_cover.gd` | nœud du sommeil ; ce que la pluie couvre des pas |
| `ambience/fine_size.gd` | gain et coupure des bruits fins selon notre masse |
| `ambience/planet_sound.gd` | nœud de la planète vue de haut (choix du lieu, satellite) |
| `ambience/ambience_bank.gd` | banque d'ambiance |
| `ambience/ambience_mix.gd` | petits outils communs (bus, boucle, coup unique, fondu) |
| `ambience/opening_soundtrack.gd` | bande son de l'ouverture, calée sur son horloge |
| `music/conductor.gd` | chef d'orchestre : lit l'état du jeu, choisit la scène |
| `music/score.gd` | la partition, mesure par mesure |
| `music/sequencer.gd` | l'horloge : bascules à la mesure ou au temps |
| `music/motif.gd` | le motif de quatre notes, le tempo |
| `music/instruments.gd` | instruments et signatures courtes |
| `music/music_bank.gd` | banque des notes |
| `music/mixing.gd` | niveaux et fondus de la musique |
| `voice/voice_body.gd` | anatomie sonore déduite du corps |
| `voice/voice_gestures.gd` | les émotions (contours d'un cri) |
| `voice/gestures_reply.gd` | les gestes d'une bête mordue ou qui répond, lus par `voice_gestures.gd` |
| `voice/voice_synth.gd` | synthèse d'un cri |
| `voice/creature_voice.gd` | lecteur d'un individu |
| `voice/herd_voices.gd` | voix des troupeaux du monde ouvert : qui parle, quand, d'où |
| `voice/herd_render.gd` | leur synthèse et leur volume, sans état |
| `voice/herd_form.gd` | la forme de voix d'une espèce, tirée de sa graine |
| `voice/herd_steps.gd` | pas des troupeaux du monde ouvert |
| `trame/trame_sound.gd` | nœud du son de la Trame |
| `trame/trame_mix.gd` | règles : quel son, à quel niveau |
| `trame/trame_voices.gd` | recettes de la Trame |
| `audio_proof.gd`, `audio_bench.gd`, `mix_proof.gd`, `ambience/ambience_proof.gd`, `ambience/steps_proof.gd`, `ambience/life_proof.gd`, `ambience/feed_proof.gd`, `ambience/wake_proof.gd`, `ambience/moves_proof.gd`, `ambience/open_world_proof.gd`, `ambience/bite_proof.gd`, `ambience/danger_proof.gd` (et `danger_measure.py`), `voice/voice_proof.gd`, `voice/herd_proof.gd`, `voice/reply_proof.gd`, `trame/trame_proof.gd`, `music/render.gd` | exports et essais, pas utilisés en jeu |

Un autre son existe hors de ce dossier : `godot/game/ebb_sound.gd` (sortie de l'eau), tenu par la direction jeu.

## Règle de goût et limites

Sobre, peu de couches, du silence, des matières plutôt que des nappes. Aucune mélodie ni échantillon d'une œuvre existante.

État du code, des preuves et de ce qui reste à brancher : [tableau son](../studio/dir-son.md), section « Reprise à neuf ».
