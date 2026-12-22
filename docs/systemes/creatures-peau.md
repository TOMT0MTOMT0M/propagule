# La peau, l'œil et les chairs

État au 22/12/2026 : dans le code et utilisé par tout corps qui marche (`3040082`, `e8f7826`). Jugé sur planches, **non jugé en jeu**. `skin.gdshader` a des changements non commités (animation de construction) : cette page décrit l'état commité. Entrée : [creatures.md](creatures.md).

## Où est le code

| Fichier | Rôle |
|---|---|
| `godot/creature/scripts/living_skin.gd` | `dress` (maillage, matières, yeux, duvet, buée), `live`, `weather`, `wobble`, `stir`, `exhale`, `call_out`, `startle`, `vigor` |
| `godot/creature/scripts/organs.gd` | outils : crins, vibrisses, membranes, poches, clignement, recherche du sommet le plus proche |
| `godot/creature/scripts/organs_heritage.gd` | qui porte quoi : organes hérités de la cellule (`grow_heritage`), chasseuse, trois héritages (`grow`) |
| `godot/creature/scripts/skin_presets.gd` | préréglages de peau, d'œil, de duvet, de voix |
| `godot/creature/shaders/` | `skin`, `eye`, `down`, `appendage`, `sac` |
| `godot/locomotion/creature.gd` | météo, mouillure, froid, souffle, réception |
| `godot/locomotion/soft_flesh.gd` | chairs molles et plis |
| `godot/locomotion/flesh.gd` | capsules du corps, pour que voiles et organes ne le traversent pas |

La géométrie de la peau, le motif et les creux sont calculés en Rust (`creature_mesh`), dans un fil (`grow_skin`, `skin_ready`, `take_skin`).

## Voir

- Banc qui marche : `godot/scenes/locomotion_proof.tscn` (voir [bancs](creatures-bancs-et-planches.md)).
- `godot/scenes/creature_proof.tscn` montre des peaux **fixes** précalculées (`godot/creature/meshes/`), pas les corps qui marchent.

## L'œil

- Un globe et des paupières par œil, portés par l'os de l'œil, enfoncés dans la peau.
- Sclère sombre, iris fibreux, pupille réglable (`pupil` : fente, barre, rond).
- Éclat de nuit (`shine`, `shine_tone`, `night`), visible selon l'angle.
- La paupière porte le grain de la joue, avec une fente sombre quand elle est close.
- Clignement irrégulier, plus rapide à l'alerte (`organs.gd`, `live`).
- La chasseuse : fente verticale et éclat rouge-orangé (dans `_add_eyes`).
- Une orbite par œil dans la peau, 8 au plus (`MAX_ORBITS`, tableau `orbits`).

## Mouillé, froid, météo

| Fonction | Effet |
|---|---|
| `Creature.set_rain(0..1)` | force la pluie sur ce corps ; négatif : lue sur la météo de la scène |
| `Creature.set_cold(0..1)` | force le froid ; négatif : déduit de la température (buée sous 9 °C) |

Aucun script commité n'appelle ces deux fonctions : la rive passe par sa météo, que le corps trouve seul.

- `soak` monte vite dans l'eau, lentement sous la pluie, redescend ensuite. La peau sèche du dos vers le ventre ; elle fonce et luit ; les paupières et le duvet suivent.
- La buée sort des narines quand le flanc redescend, à moins de 15 m de la caméra, hors de l'eau.
- La nuit est lue sur la luminosité du ciel.

## Crête, duvet, chairs

- Crête et crins : brins fins et inégaux, couchés par la vitesse, hérissés à l'alerte.
- Duvet : sur le dos et la nuque seulement, planté dans la peau, coupé au loin.
- Chairs : ventre, gorge et cuisses retardent sur leur os ; la peau fronce aux articulations pliées.
- Réception d'un saut ou d'un vol : les chairs continuent de descendre (`impact`) et le corps se tasse (`squash`, dans `Creature._land`).

## Réglages

| Quoi | Où |
|---|---|
| Couleurs, écailles, plis, mouillure de base, œil, duvet (`down`, `down_length`) | `skin_presets.gd` |
| Uniformes de la peau et de l'œil | en tête des shaders |
| Vitesse de mouillage et de séchage | `creature.gd`, `_weather_step` |
| Rebond à la réception | `creature.gd`, `_land` |
| Débattement des chairs | `soft_flesh.gd`, `setup` |
| Distance du duvet | réglage vidéo `down_range` (25 m par défaut) |

## Limites et reste à faire

- Stade « à moitié sec » peu lisible ; les ailes restent sèches à l'œil.
- Chair à l'atterrissage invisible sur les images fixes : à amplifier et montrer en film.
- Buée à peine visible sur la chasseuse, ne traîne pas en course.
- Têtes « reptile » de près.
- Peau mouillée et vue sous l'eau : à vérifier sur la rive.
- La recette n'a pas de gène de couleur : les préréglages en tiennent lieu.
