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
- Couleurs par sommet (`vertex_color_use_as_albedo` et `vertex_color_is_srgb`) ou `albedo_color` ; pas de texture externe, pas de fichier ajouté. Exception admise : une texture **calculée par un script du dépôt** (`props/tools/`), rangée dans `props/textures/` (ignoré par l'import de Godot, donc lue en octets), quand la couleur par sommet ne suffit pas (`lichen_buisson`).
- Budget : 3 000 triangles au plus par objet.
- Rien de repris d'un autre jeu, aucune marque, aucun texte.

## Aperçu et preuve

```
godot --path godot --script res://props/_preview.gd -- <nom>
```

Construit trois graines, affiche sommets, triangles et taille, écrit `out/props/<nom>.png`, finit par `PROP: PASS` ou `PROP: FAIL`. Modèle : `_exemple.gd`.

## Intégration

`godot/landscape/props_sow.gd` sème ces objets dans la vallée, à la fin du sous-bois. Page du système : `docs/systemes/petits-objets-du-monde.md`.

Ajouter un objet :

1. le fichier `props/<nom>.gd`, au contrat ci-dessus, vu par `_preview.gd` ;
2. une ligne dans `THINGS` (`props/_sow_table.gd`) : sa niche, sa matière (`plain` garde la couleur du sommet ; `bark`, `soil`, `concrete` prennent la matière du paysage et ne lisent du sommet que le creux), sa taille, son enfoncement, et `solid` s'il dépasse 3 cm sans plier ;
3. son nombre de groupes dans chaque lieu de `SITES` où il a un sens, et sa place dans une scène de `SCENES` s'il y ajoute quelque chose ;
4. `res://props/_sow_proof.gd` sur ces lieux (`SOW: PASS`), puis un gros plan (`--shots=<dossier> --only=<nom>`).

Les matériaux du modèle ne servent qu'à l'aperçu : la conversion ne garde que les triangles et les couleurs. Un objet qui compte sur la transparence deviendra opaque, sauf avec la matière `lichen`, qui garde les UV et la découpe.

`plant_berry.gd` et `toadstools.gd` ne suivent pas ce contrat : ce sont les plantes à manger du sous-bois, construites par `landscape/undergrowth.gd` (page `docs/monde/sol-de-pres.md`).

## État au 23 décembre (vingt-sept objets gardés, un à refaire)

Les vingt premiers viennent d'agents Haiku, triés par le producteur sur image ; six ont été refaits ensuite.

« Gardé » veut dire reconnaissable seul, pas semé : la liste des objets retirés du semis, avec la raison, est dans `docs/systemes/petits-objets-du-monde.md` (Limites).

Gardés, reconnaissables à l’image (`out/props/planche-1.png`, `planche-2.png`, `planche-refaits.png`) : `champignons`, `cone_conifere`, `coquille_spirale`, `coussin_fleuri`, `crosses_fougere`, `fourmiliere`, `galets_stries`, `lichen_buisson`, `nid`, `os_blanchis`, `plume`, `branche_morte`, `souche`, `terrier`, `coquillages`, `bois_flotte`, `beton_arme`, `tole_rouillee`, `glace_echouee`, `verre_poli`. Tous restent simples : formes lisses, peu de grain. À reprendre par `dir-monde` au moment de les semer (matière, détail, niveaux de détail).

Des vingt premiers, plus aucun n'est à refaire.

Nouveaux le 23 décembre (sept gardés sur un lot de huit) : `carapace_insecte`, `mousse_coussin`, `oeuf_eclos`, `racine_affleurante`, `flaque_gelee`, `brique_erodee`, `tas_feuilles_mortes` (image : `out/props/planche-file3.png`, avec les couleurs corrigées de la tôle et du béton).

Pas encore gardée, **ne pas semer** : `a_refaire/pelote_rejection`, refaite deux fois le 23 décembre (image `out/props/pelote_rejection.png`). Elle ne se lit plus comme un animal mort (9/10), mais le `juge` demande encore de la refaire : matière trop lisse, « motte de boue » (4/10), à remplacer par des touffes courtes, denses et courbes qui débordent la silhouette, et des miettes en bourre ; os trop petits et trop nombreux (4/10), en garder deux ou trois gros à têtes renflées et une demi-mandibule, à demi noyés ; cassure en creux noir (4/10), y montrer un feutre plus clair et un ou deux os.
