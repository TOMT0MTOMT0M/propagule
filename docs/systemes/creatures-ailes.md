# Les ailes en tissu

> **Chantier en cours** : atterrissage, piqué, croisements de rayons (lot A2). Plusieurs de ces fichiers sont modifiés et non commités. Cette page décrit l'état commité (`9d467f0` et suivants).

Entrée : [creatures.md](creatures.md). Référence animale : [ailes-repliees.md](../references/ailes-repliees.md).

## Ce qui s'affiche

- **Ailes** (membrane sur un membre qui se divise en rayons) : une étoffe simulée à chaque image.
- **Nageoires et palmures** : une nappe pondérée sur les os, comme Rust la donne (`creature_mesh/src/veil.rs`, shader `veil.gdshader`).

Visuel seulement : le vol lui-même est calculé en Rust (`crates/godot_bridge/src/aloft.rs`) et ne dépend pas de la toile.

## La chaîne

| Fichier | Rôle |
|---|---|
| `godot/locomotion/wing_pose.gd` | où **doivent** aller épaule, coude, poignet et rayons (`pose`) |
| `godot/locomotion/veil_cloth.gd` | où ils vont **vraiment** : `aim` puis `solve` (`_bend_rays`, `_stretch`, `_packed`, `_outside`, `_over`), `faults` |
| `godot/locomotion/veil_rig.gd` | toutes les ailes d'un corps : air, eau, sol (`advance`), os de rendu (`add_bones`, `write_bones`), `crossings` |
| `godot/creature/scripts/veil_sheet.gd` | découpe la nappe (`blocks`) et envoie les points au shader par une texture (`drape`) |
| `godot/creature/shaders/wing.gdshader` | plis, veines, contre-jour, eau |

Ordre par image (`creature.gd`, `_drape`) : le corps se pose, puis les voiles se posent contre lui.

## Comment ça marche

- **Repli** : l'éventail se ferme, puis le bras se plie en Z contre l'épaule. Fermée, l'aile devient une lame plissée contre le haut du flanc. L'aile arrière se range la première et s'ouvre la dernière.
- **Étoffe** : dynamique par positions ; les liens ne résistent qu'à l'étirement. Les plis fins viennent de l'étoffe en trop.
- **Rayons** : raides à la racine, souples au bout.
- **Collisions** : capsules du corps (`flesh.gd`), échine, sol (un rayon physique sous le pli et le bout de chaque rayon), aile du dessous.
- **Air** : vent moins vitesse ; freiner gonfle la toile ; dans l'eau seul le fond compte.
- Les deux côtés du corps se résolvent en parallèle (`WorkerThreadPool`).

## Voir et juger

Scène `godot/locomotion/veil_film.tscn` : douze vignettes (repos, dépliage, battement haut et bas, plané, contre-jour, piqué, cabré, contact, repli, sous l'eau). Arguments : [bancs](creatures-bancs-et-planches.md).

Le journal donne deux mesures :

- `VEIL_FAULTS` : pires défauts en mètres (sous la peau, au-delà de l'échine, sous le sol) et leur instant ;
- `VEIL crossed` : des rayons percent une autre aile.

## Réglages (`veil_cloth.gd` sauf mention)

| Constante | Rôle |
|---|---|
| `ROWS` 10, `COLS` 5 | finesse de la nappe simulée |
| `PLEATS` 6, `PASSES` 2 | nombre de plis, passes de résolution |
| `SKIN` 0,026 | écart à la peau (pour une hanche à 1 m) |
| `LAYER` 0,034, `RELIEF` | écart et maillage du relief de l'aile du dessous |
| `JOINTS` (`veil_rig.gd`) | rangs où un rayon ploie dans la peau |
| `HINGE` (`wing_pose.gd`) | pli transversal |
| `ACROSS` 36, `ALONG` 27 (`veil_sheet.gd`) | finesse du maillage affiché |

Raideur et traînée des rayons : dans `_bend_rays`. Apparence : entrée `veil` d'un préréglage de `skin_presets.gd`.

## État honnête (lot A2, commit `8409b11`, jugé sur `out/essaim/dir-creatures/lot-a2/tour-3/planche.png` et `lot-a2/atterrissage/planche-atterrissage.png`)

| Point | État |
|---|---|
| Aile fermée lisible, veines, contre-jour | vu sur planche |
| Contact à l'atterrissage | plus de ruban : ailes tenues à plat 0,18 s puis repliées ; les deux ailes restent dissemblables, l'une vue par la tranche |
| Piqué | ailes ramenées en V vers l'arrière : lisible |
| Cabré | deux ailes lisibles |
| Dépliage | petit amas, illisible |
| Sous l'eau | lisible mais sombre ; les seuls croisements restants y sont (4 relevés) |
| Traversée du corps et du sol | 2 à 3 cm au pire (`VEIL_FAULTS`), pas tenu |
| Étirement | plafonné à 1,09 sur l'atterrissage ; 1,62 relevé une fois sur le film complet, cause non trouvée |
| En jeu sur la rive | non vérifié |

Mesures en plus dans le journal : `stretch` dans `VEIL_FAULTS` (longueur / repos). Arguments du banc en plus : `--landing=<s>` (8 vues toutes les 3 images), `--record=a,b` (images à 30/s), `--probe=a,b` (journal par aile). Film de l'atterrissage : `out/essaim/dir-creatures/lot-a2/atterrissage/film-atterrissage.webp`.

## Reste à faire

- Lot A3 : attache unilatérale et sous-pas de [tissu-stable.md](../references/tissu-stable.md) (pas encore appliqués), traversée du corps à zéro, dépliage lisible, ailes symétriques au toucher, pic d'étirement à 1,62.
- Coût des passes de collision par point en GDScript : à mesurer.
- Ailes fermées et immobiles résolues une image sur deux (pas fait).
- Voiles sans rayons (planeur) : elles se dessinent mais ne se déploient pas.
- Ailes mouillées avec le corps.
- Plus tard : os de rayon et solveur en Rust (P5 et P6 de [pont.md](../studio/pont.md)).
