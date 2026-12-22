# Maillage des créatures : mesures

Mesuré le 22/12/2026. Intel Core i7-10700K à 3,80 GHz, 32 Go, Windows 11, build `--release`, quatre fils pour la grille et la projection, un seul pour le reste. D'autres agents compilaient sur la machine : lire les ordres de grandeur.

Refaire : `cargo run --release -p creature_mesh --example measure`

Le temps couvre toute la chaîne depuis la recette décodée : squelette, anatomie, champ, surface nets, projection et lissage, subdivision des membres fins (cuit seulement), normales, poids et diffusion. Il ne couvre ni UV, ni atlas, ni LOD, ni envoi au GPU, qui n'existent pas encore.

## Cinq créatures typiques (profil crédible, graines 1 à 5, médiane de 11 passages)

| Graine | Os | Aperçu (ms) | Aperçu (triangles) | Cuit (ms) | Cuit (triangles) | Pas de grille cuit (mm) |
|---|---|---|---|---|---|---|
| 1 | 16 | 16,0 | 7 736 | 171 | 43 224 | 6,0 |
| 2 | 16 | 17,5 | 8 588 | 202 | 49 200 | 26,3 |
| 3 | 31 | 24,7 | 6 912 | 348 | 56 254 | 30,7 |
| 4 | 18 | 18,7 | 7 828 | 229 | 51 484 | 10,6 |
| 5 | 17 | 17,4 | 8 352 | 220 | 51 854 | 6,7 |

## 200 graines par profil (un passage chacune)

| Profil | Qualité | Médiane (ms) | 95e centile (ms) | Pire cas (ms) | Triangles |
|---|---|---|---|---|---|
| Crédible | Aperçu | 18,6 | 28,2 | 33,0 | 5 216 à 10 548 |
| Crédible | Cuit | 234 | 426 | 6 577 (voir plus bas) | 38 398 à 61 786 |
| Extrême | Aperçu | 29,9 | 50,8 | 59,0 | 1 288 à 23 448 |
| Extrême | Cuit | 318 | 648 | 853 | 6 460 à 117 136 |

Budgets du master prompt :

- Cuit sous 2 s : tenu. Le pire cas de 6,6 s (graine 11) ne se reproduit pas : relancée trois fois, la même graine prend 0,4 s, export compris. Un pic semblable était tombé sur une autre graine lors d'une mesure précédente ; la charge de la machine est la cause probable, à confirmer au calme.
- Aperçu sous 30 ms : tenu pour les corps crédibles jusqu'au 95e centile, dépassé de peu dans le pire cas. **Non tenu pour les corps extrêmes** (médiane à 30 ms, 95e centile à 51 ms).
- 30 à 60 k triangles en LOD0 : tenu à peu près pour les corps crédibles (62 k au plus), non borné pour les extrêmes (117 k).

## Continuité des poids

Écart de poids entre deux sommets voisins (0 = mêmes influences, 1 = aucun os commun), maillage cuit, graines 1 à 5.

| | 99e centile | Maximum |
|---|---|---|
| Avant diffusion (ancienne version) | 0,17 à 0,24 | 0,37 à 0,97 |
| Maintenant | 0,11 à 0,13 | 0,20 à 0,24, sauf graine 3 : 0,52 |

En aperçu, le maximum va de 0,35 à 0,69. La cause du 0,52 de la graine 3 n'a pas été cherchée.
