# Tuiles d'herbe : ne dessiner que ce qui peut se voir

État au 23/12/2026. Direction : jeu et interface pour ce chantier (décision 88 : plus d'images par seconde, même image).

## Ce que ça fait

`godot/landscape/cover.gd` pose l'herbe, les roseaux et les fougères par tuiles. Le shader décide touffe par touffe si elle pousse ; les tuiles évitent d'envoyer à la carte ce qu'il jetterait.

| Commit | Ce qui n'est plus envoyé |
|---|---|
| `0b91a07` | les tuiles dont la liste est vide |
| `610fc5c` | les quarts de tuile hors du champ, hors de portée ou sans couverture ; mêmes touffes, mêmes places |
| `5344a5e` | rien de moins : l'ombre des roseaux suit enfin la règle d'eau des roseaux |
| `5f71046` | les touffes que la couverture du terrain ne peut jamais montrer |

## Le tri par un fil (`5f71046`)

- Un fil compare chaque touffe au **majorant** de la couverture à sa place, marge `SIFT_MARGIN` et balancement de l'eau compris. Le shader garde son test final : l'image est la même par construction.
- Les listes prêtes sont posées sur le fil principal, 0,4 ms par image au plus (`SIFT_BUDGET`), 400 tuiles gardées (`SIFT_KEEP`).
- Aucune métadonnée de nœud : c'était le défaut du lot retiré `503acc6`.

## Preuves

- Mêmes touffes à toute densité : `out/essaim/dir-jeu/herbe/lists_check.gd`, 96 cas, 0 écart.
- Triangles en « élevé », trois vues : 10,00 / 6,12 / 9,64 M avant les quarts, 7,91 / 4,84 / 7,80 M après.
- Tri par un fil : 6,98 / 3,92 / 6,35 M aux mêmes vues, soit 12 à 19 % de moins (`count-d.txt` contre `count-b.txt` ; le décor a aussi un peu changé entre les deux comptes).
- Temps de carte : à mesurer par `dir-technique` (file de `docs/studio/perf.md`).
