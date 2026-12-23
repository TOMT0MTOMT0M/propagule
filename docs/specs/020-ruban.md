# Spec 020 — Le ruban : marcher sans arrêt sur un sol nu

Premier lot de code du monde ouvert ([spec 017](017-monde-ouvert.md), lot 2 ; [ADR 0005](../adr/0005-monde-continu.md), § 1, 2, 3 et 7). Feu vert du producteur le 23/12/2026. Statut : en cours.

## But

Courir 2 km en ligne droite sur le vrai sol du monde continu, sans arrêt, sans trou ni marche. Le reste du monde ouvert repose là-dessus.

## Règles vérifiables

1. Lancé par `--world=open`. Sans l'argument, le jeu actuel ne change en rien : mêmes shaders une fois compilés, même sauvegarde. Sauvegarde du ruban à part (`user://partie-monde`).
2. La hauteur vient de Rust, en entiers, par une fonction pure de (graine, version, position). Image, collision et lecture d'un point rendent la même valeur à 5 mm près.
3. Deux anneaux : fin (morceaux de 192 m, pas de 0,375 m, 5 × 5) et moyen (768 m, pas de 1,5 m, 3 × 3). 513 points par côté, posés sur les sommets, bord partagé avec le voisin. L'anneau moyen est un sous-ensemble exact des points fins.
4. Relief provisoire derrière la signature `altitude_mm(&self, at: Vec2) -> i32` de la spec 017 : la carte de `dir-monde` le remplacera sans autre changement.
5. Le monde boucle d'est en ouest : le morceau `cx` et le morceau `cx + 336` sont identiques au bit.
6. L'origine de Godot est recentrée par pas de 1 536 m. Rien ne doit se voir : ni saut du corps, ni motif du sol qui change, ni éclair.
7. La collision du morceau du joueur et de ses voisins n'est jamais en retard.
8. Aucun travail de génération sur le fil principal ; pose de 2 ms par image au plus.

## Hors périmètre

Arbres, herbe, eau, objets, gîtes, faune, biomes, anneau lointain, rivières, lecture de la vraie carte, passage dans `crates/server`.

## Contrat entre Rust et Godot

Classe `WorldGround` (`RefCounted`, `crates/godot_bridge`), sur `core_sim::planet::height` :

| Appel | Rend |
|---|---|
| `configure(seed: int)` | rien ; lance au plus 4 fils |
| `request(ring: int, cx: int, cy: int, rank: int)` | rien ; `ring` 0 fin, 1 moyen ; le plus petit `rank` d'abord ; redemander change le rang |
| `forget(ring: int, cx: int, cy: int)` | rien ; annule ce qui n'est pas commencé |
| `poll(most: int)` | `Array[Dictionary]` : `ring`, `cx`, `cy`, `map_a` et `map_b` (`PackedByteArray`, 513 × 513), `heights` (`PackedFloat32Array`, mètres, 513 × 513, ligne par ligne vers le sud), `low`, `high`, `micros` |
| `height_mm(x_mm: int, y_mm: int)` | `int`, même fonction que les cartes |

- `cx`, `cy` : indices de morceau dans l'anneau, `cx` croît sans fin vers l'est. Point (i, j) du morceau = `(cx × côté + i × pas, cy × côté + j × pas)`, en millimètres.
- `map_a` : quatre flottants de 32 bits, mêmes canaux que `ground.gdshaderinc` (hauteur en mètres, humidité, ruissellement, roche). `map_b` : quatre flottants de 16 bits (pente x, pente z, occlusion, taches). Hauteurs absolues, 0 au niveau de la mer. Axe `y` du monde = axe `z` de Godot.
- `cy` hors du monde : valeur du bord, sans erreur.

## Preuves de fin

| Preuve | Seuil |
|---|---|
| `cargo test -p core_sim planet` : bord commun, bouclage, anneau moyen dans le fin, empreinte figée, debug et release | tout vert |
| Morceau fin, un fil, release | 1 s au plus |
| 10 000 points : carte, rayon physique, `height_mm` | 5 mm |
| Pilote : 4 km, à 6,6 puis 20 m/s, deux recentrages et le passage est-ouest, « élevé », machine au calme | aucune image de plus de 33,3 ms après 5 s, aucun trou |
| Images avant et après recentrage, temps figé, puis série d'images en marche | écart au niveau du bruit |
| Ancien jeu : `headless-check.sh`, `shore-check.sh`, paires d'images | inchangé |
| `juge` sur le relief, contre l'actuel | pas moins bon |

Cinq essais au plus sur un même problème, puis les points de renoncement de l'ADR 0005, § 7.
