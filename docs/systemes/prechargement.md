# Préchargement du monde ouvert

État au 25/12/2026, premier lot (décision 137). `start` est branché, `settle_on` accepte le lieu sans rien préparer encore.

## Ce que ça fait

Pendant que la planète se calcule dans ses fils, `godot/world/open_warm.gd` compile à part ce qui ne dépend pas du lieu.

| Quand | Quoi | Où |
|---|---|---|
| `start(graine)` | la planète (partagée par graine), puis les shaders du sol, de l'herbe, de la mer, des lacs, de la peau, du duvet, des yeux, des organes, des voiles et des ailes | `open_warm.gd`, une vue de 64 points jamais montrée |
| monde construit, planète en cours | tout ce que le paysage sait dessiner, et les arbres proches qui n'existent pas encore | `OpenWarm.collect` et `ShaderWarmup`, sous l'écran d'attente |
| `settle_on(lieu)` | rien encore | à faire : terrain autour, corps et duvet des premières espèces |

Le sol et l'herbe portent des shaders fabriqués au chargement : `OpenShader.shared` les garde, pour que le monde porte ceux mêmes qui ont été compilés.

## Le lancer plus tôt

```gdscript
var warm := preload("res://world/open_warm.gd").new()
add_child(warm)
warm.start(graine)
# le lieu choisi
warm.settle_on(site)
# avant add_child(open_world)
open_world.warm = warm
```

- Garder le nœud en vie jusqu'à l'ouverture du monde. Il peut être libéré à tout moment ; le calcul de la planète est alors attendu.
- `budget_usec` : 1 500 par défaut (on joue, un exemplaire toutes les 24 images) ; 8 000 ou plus sous un écran d'attente. Il règle l'écart entre deux exemplaires, pas la durée d'une compilation, qui ne se coupe pas.
- Sans `warm`, le monde crée le sien et montre son propre écran d'attente. Avec un `warm` donné, l'écran est à l'appelant : le monde émet `loading_progress(ratio, ligne)`, ratio négatif quand il ne change pas.

## Essayer

`godot --path godot -- --world=open --quality=2 --seed=1 --ribbon=warm --ribbon-out=<dossier>` : l'attente, puis une minute de marche depuis le lieu de naissance. Rend une ligne `WARM: wait … walk …` et `frames.csv` (chaque image, avec les pipelines compilés, le morceau posé, la bête posée, le duvet, l'eau).

## Limites

- **La chauffe des shaders est éteinte par défaut** (`ON` dans `open_warm.gd`) : elle n'a pas été vue à l'écran. `--warm` l'allume. La planète en avance et les lignes d'attente sont actives.
- Les couples chauffés dans la petite vue n'ont ni éclairage global ni ambiance : le shader est compilé, un pipeline propre à la vue du jeu peut rester à faire.
- Les matières (textures cuites) et les arbres sont toujours préparés par le monde, pas par `start`.
- Poser la première bête coûte toujours son habillage sur le fil principal (environ 0,1 s relevé avant ce lot).
- Sons : la banque du monde ouvert se remplit dans ses fils comme avant, rien n'est avancé.
