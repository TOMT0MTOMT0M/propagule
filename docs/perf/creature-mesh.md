# Maillage des créatures : mesures

Mesuré le 22/12/2026. Intel Core i7-10700K à 3,80 GHz, 32 Go, Windows 11, rustc de cargo 1.100.1, build `--release`, un seul fil d'exécution. D'autres compilations pouvaient tourner sur la machine : lire les ordres de grandeur.

Refaire : `cargo run --release -p creature_mesh --example measure`

Le temps couvre toute la chaîne depuis la recette décodée : squelette, champ, surface nets, normales, poids. Il ne couvre ni UV, ni atlas, ni LOD, ni envoi au GPU, qui n'existent pas encore.

## Cinq créatures typiques (profil crédible, graines 1 à 5, médiane de 21 passages)

| Graine | Os | Recette (octets) | Aperçu (ms) | Aperçu (triangles) | Cuit (ms) | Cuit (triangles) | Pas de grille cuit (mm) |
|---|---|---|---|---|---|---|---|
| 1 | 16 | 162 | 5,1 | 9 420 | 24,4 | 37 412 | 6,3 |
| 2 | 16 | 138 | 4,9 | 9 800 | 23,6 | 38 796 | 27,2 |
| 3 | 31 | 246 | 6,4 | 8 780 | 28,9 | 35 564 | 31,8 |
| 4 | 18 | 150 | 5,2 | 9 784 | 25,0 | 39 532 | 11,3 |
| 5 | 17 | 150 | 5,5 | 9 620 | 26,5 | 38 444 | 7,1 |

## 200 graines par profil (un passage chacune)

| Profil | Qualité | Médiane (ms) | 95e centile (ms) | Pire cas (ms) | Triangles |
|---|---|---|---|---|---|
| Crédible | Aperçu | 5,9 | 7,2 | 7,6 | 6 780 à 11 096 |
| Crédible | Cuit | 27,6 | 31,7 | 36,0 | 27 448 à 44 448 |
| Extrême | Aperçu | 5,0 | 9,2 | 13,0 | 976 à 15 688 |
| Extrême | Cuit | 23,0 | 46,9 | 104,1 | 3 952 à 62 720 |

Budgets du master prompt : aperçu sous 30 ms, cuit sous 2 s. Tenus sur cette machine pour les étapes présentes. Taille maximale d'une recette au format 1 : 774 octets (64 segments).

## Continuité des poids

Écart de poids entre deux sommets voisins (0 = mêmes influences, 1 = aucun os commun), maillage cuit, graines 1 à 5 : 99e centile de 0,17 à 0,24, maximum de 0,37 à 0,97. Le maximum de 0,97 (graine 2) marque un saut brutal local, visible comme un pli si l'os tourne beaucoup.
