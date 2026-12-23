# Tableau de la direction son (`dir-son`)

Périmètre d'écriture : `godot/audio/**`, `docs/son/**` et ce fichier. Une session coupée repart d'ici.

**Personne n'entend.** Ni la direction ni ses agents ne peuvent écouter. « Vérifié » veut dire analysé (crête, RMS, écrêtage, clics, spectrogramme), jamais « ça sonne bien ». Le jugement à l'oreille est celui de Tom, sur des extraits MP3 de 10 à 30 s dans `out/studio/son/`.

Ligne de goût (Tom a jugé la première version « slop ») : sobre, peu de couches, du silence, des matières plutôt que des nappes. Références : `docs/references/musique.md`, `son-anti-generique.md`, `voix-creatures.md`. Tout est synthétisé dans le projet, rien n'est repris d'une œuvre.

Historique : [archive de la nuit du 22 au 23](archives/dir-son-2212.md). Pages du système : [docs/son](../son/README.md).

## Reprise à neuf (23/12/2026, matin)

**Aucun son n'a jamais été écouté.** Rien de nouveau à composer tant que Tom n'a pas écouté.

### Fait et prouvé
`verify-commit.sh` PASS sur `e1124f4` : le jeu charge et tourne sans erreur, cela ne dit pas que les sons sont bons.
- Coût du son : 0,10 à 0,14 ms par image sur la rive, 0,04 à 0,05 dans la cellule (`c6aa683`).
- Garde-fous des pas et gestes (`27f13fd`) ; six sols dont les galets (`5e1fa0e`), galets branchés par `dir-monde` (`e018438`).
- Mesure des pas dans le dépôt : `godot/audio/ambience/steps_export.gd` et `steps_measure.py` (24 WAV identiques à l'ancien export, mêmes chiffres).
- Vie sonore de fond, active en jeu (`eba6197`, niveau `88d9142`).

### Non branché (chez d'autres)

| Son | Commit | Attend | Point de branchement |
|---|---|---|---|
| Sillage de la sortie de l'eau | `42f0d3b` | `dir-jeu` | `dir-jeu.md`, « Sons prêts à brancher » |
| Déterrage | `9c77966` | `dir-jeu` | idem, « suite » |
| Petites bêtes qui détalent | `8dd11ad` | `dir-jeu` | idem, « suite » |
| Frottement et choc | `b32a982` | `dir-jeu` (matière : `dir-monde`, `obstacles.gd`) | idem, « suite » |
| Manger et boire en gestes | `1013d06` | instants d'animation de `dir-creatures`, puis `dir-jeu` | `docs/son/ambiance-de-la-rive.md`, « Manger et boire » |
| Point de pose passé à `footstep` (`at`) | `27f13fd` | `dir-jeu`, `shore_stage.gd` `_on_step` | `docs/son/ambiance-de-la-rive.md`, « Garde-fous » |

### Fait, non prouvé
- Reproche de Tom (« très aigus et saturés ») : aigus plafonnés et mesurés, aucune saturation retrouvée dans les pas seuls. Seul son prochain essai le dira.
- Niveau du sillage et des gestes de manger et boire contre le vent : jugé faible, jamais mesuré dans le mélange complet.

### En cours
Rien ne tourne. La direction attend le branchement de `dir-jeu` ou une demande.

### Rendu à une autre direction
Pelote de réjection : refaite deux fois, le `juge` dit encore « refaire » (deux itérations épuisées), donnée à `dir-monde` avec les défauts (`godot/props/README.md`). Essais : `out/essaim/dir-son/pelote/`.

### Reste à faire, dans l'ordre
3. Quand `dir-jeu` a branché les cinq sons : mesurer leur niveau dans le mélange complet contre le vent (`godot/audio/mix_proof.gd`), corriger.
4. Après l'écoute de Tom : corriger. Doutes : déterrage et frottement trop sourds, pierre et métal presque pareils, couinement d'une petite bête sur quatre.
5. Refaire les extraits 14 et 30, dépassés.
6. Les trois lignes `dir-son` de [reste-a-faire.md](reste-a-faire.md) : musique, voix (régime et bouche), silence qui trahit. Toutes attendent l'écoute.

### À écouter par Tom
`out/studio/son/` : `31-manger-boire.mp3`, `32-sillage.mp3`, `33-deterrer.mp3`, `34-petites-betes.mp3`, `35-frottement.mp3` ; les plus anciens : liste dans [rendre-et-mesurer.md](../son/rendre-et-mesurer.md).

### Leçons
1. Un son se commande avec son branchement, par la direction qui tient l'appelant.
2. On mesure les recettes exportées hors ligne, jamais une scène enregistrée sur une machine chargée.
3. Un agent bien briefé (cibles chiffrées, fichiers permis, rapport court), puis contrôle par la direction.

## Demandes reçues, ouvertes

- `dir-jeu` (23/12) : les cinq sons sont branchés. Pas (`at`), déterrage, petites bêtes, choc et raclement : `8c65620`, déjà sur la branche de travail. Sillage (`67ca49e`) et repas (`ecc22fd`) : sur `dir-jeu/integration`, à intégrer. Tu peux mesurer les niveaux.
