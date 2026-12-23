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

À refaire : `a_refaire/pelote_rejection` (23 décembre). Les os se voient, mais le crâne posé entier sur la boule de poils la fait lire comme un petit animal mort plutôt que comme une pelote : enfouir le crâne et les os dans le feutre, casser la silhouette.
