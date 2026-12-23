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

## État au 23 décembre (vingt-sept objets gardés, un à refaire)

Les vingt premiers viennent d'agents Haiku, triés par le producteur sur image ; six ont été refaits ensuite.

Gardés, reconnaissables à l’image (`out/props/planche-1.png`, `planche-2.png`, `planche-refaits.png`) : `champignons`, `cone_conifere`, `coquille_spirale`, `coussin_fleuri`, `crosses_fougere`, `fourmiliere`, `galets_stries`, `lichen_buisson`, `nid`, `os_blanchis`, `plume`, `branche_morte`, `souche`, `terrier`, `coquillages`, `bois_flotte`, `beton_arme`, `tole_rouillee`, `glace_echouee`, `verre_poli`. Tous restent simples : formes lisses, peu de grain. À reprendre par `dir-monde` au moment de les semer (matière, détail, niveaux de détail).

Des vingt premiers, plus aucun n'est à refaire.

Nouveaux le 23 décembre (sept gardés sur un lot de huit) : `carapace_insecte`, `mousse_coussin`, `oeuf_eclos`, `racine_affleurante`, `flaque_gelee`, `brique_erodee`, `tas_feuilles_mortes` (image : `out/props/planche-file3.png`, avec les couleurs corrigées de la tôle et du béton).

Pas encore gardée, **ne pas semer** : `a_refaire/pelote_rejection`, refaite deux fois le 23 décembre (image `out/props/pelote_rejection.png`). Elle ne se lit plus comme un animal mort (9/10), mais le `juge` demande encore de la refaire : matière trop lisse, « motte de boue » (4/10), à remplacer par des touffes courtes, denses et courbes qui débordent la silhouette, et des miettes en bourre ; os trop petits et trop nombreux (4/10), en garder deux ou trois gros à têtes renflées et une demi-mandibule, à demi noyés ; cassure en creux noir (4/10), y montrer un feutre plus clair et un ou deux os.
