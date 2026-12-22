# Petits objets du monde (`godot/props/`)

Des objets 3D procéduraux, petits, qui donnent de l'échelle et de la vie au monde (Terre vers l'an 6200, après les humains). Chacun tient en un fichier, sans dépendance au reste du jeu.

## Contrat

```gdscript
extends RefCounted
static func build(rng_seed: int) -> Node3D
```

- Tout vient de la graine : même graine, même objet. Pas de hasard système, pas d'horloge.
- Unités : mètres, taille réelle. L'objet repose sur le sol en `y = 0`, centré en `x`, `z`.
- Faces avant dans le sens horaire (convention de Godot). Normales générées.
- Couleurs par sommet (`vertex_color_use_as_albedo` et `vertex_color_is_srgb`) ou `albedo_color` ; pas de texture externe, pas de fichier ajouté.
- Budget : 3 000 triangles au plus par objet.
- Rien de repris d'un autre jeu, aucune marque, aucun texte.

## Aperçu et preuve

```
godot --path godot --script res://props/_preview.gd -- <nom>
```

Construit trois graines, affiche sommets, triangles et taille, écrit `out/props/<nom>.png`, finit par `PROP: PASS` ou `PROP: FAIL`. Modèle : `_exemple.gd`.

## Intégration

Ces objets ne sont pas encore semés dans le monde. `dir-monde` les place (semis, collisions, distances d'affichage, coût mesuré) après la passe d'optimisation.
