# Passes du moteur et ordre de dessin du paysage

Écrit le 23/12/2026, après les lots `6a3c5cd`, `bad8e79` et `e1124f4`. Ce que le moteur (Godot 4.8, Forward+) fait de nos objets opaques, et les choix qui en découlent. Mesures : [studio/perf.md](../studio/perf.md). Revue d'origine : [revue-pipeline-2312.md](../optimisation/revue-pipeline-2312.md).

## Ordre de dessin

Le moteur trie les objets opaques par `render_priority` d'abord, prépasse de profondeur comprise (`sort_key2`, lu dans le code source ; la documentation ne le promet pas, à revoir si la version monte).

| Priorité | Quoi | Où |
|---|---|---|
| 0 | herbe, plantes, troncs, tout le reste | défaut |
| 1 | roches et ruines | `remains.gd`, `material` |
| 2 | sol proche et lointain | `ground.gd`, `_material` |

Le sol a le shader le plus cher. Dessiné en dernier, il n'est plus calculé sous ce qui le cache : prépasse de 5,89 à 4,45 ms en « élevé », image identique. **Une matière opaque nouvelle garde la priorité 0.** Une priorité négative passe tout au début, pas à la fin.

## Prépasse

Elle exécute tout le `fragment()` pour écrire normale et rugosité. Un shader ne peut pas reconnaître cette passe (`IN_SHADOW_PASS` ne couvre que les ombres). Le pilote retire seul ce qui ne sert qu'à la couleur : ce qu'il faut alléger, c'est ce qui change la normale, la rugosité ou la profondeur.

## Passe de mouvement

C'est la passe couleur des objets animés, avec le sommet calculé deux fois ; ce n'est pas une passe en plus. Un shader y va dans deux cas :

- il lit `TIME` au sommet et écrit `VERTEX` ;
- il a `discard` et lit `TIME` au pixel ou dans `light()` (l'ombre des nuages, `cloud_sun`, le lit).

`ALPHA_SCISSOR_THRESHOLD` découpe comme `discard` sans compter dans cette règle.

Les petites choses du sol (`undergrowth.gd`) ont donc trois shaders pour un même corps, `prop_body.gdshaderinc` :

| Shader | Pour | Passe |
|---|---|---|
| `prop.gdshader` | immobile, sans trous | opaque |
| `prop_leaf.gdshader` | feuilles mortes trouées, par seuil | opaque |
| `prop_live.gdshader` | insectes, plantes qui balancent | mouvement |

Un objet sorti de cette passe n'a plus de vecteur de mouvement propre. S'il bouge, FSR 2 l'émiette de près : c'est ce qui a fait refuser l'herbe proche sur une horloge globale.

## Zones de teinte cuites

`tone_bake.gd` calcule une fois, sur la carte graphique, une carte 2048² de la zone jouable : `tone_zones` (r, g), plaques roussies (b), plaques d'échelle du sol (a). `ground.gd` (`bind`) la donne à toute matière liée ; seul le sol proche la lit (`terrain.gdshader`), à la place de six bruits par pixel. Sans calcul sur la carte graphique, le shader garde ses bruits (`tone_baked` faux). Gain non mesuré.

## Limites

- Priorité des roches non mesurée à part.
- Litière : gain mesuré en « ultra » seulement (0,5 à 0,7 ms), sans détail par passe.
