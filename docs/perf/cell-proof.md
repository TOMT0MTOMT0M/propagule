# Mesures — scène de la preuve cellule (spec 001)

**Périmé depuis le 22 décembre 2026** (refonte du rendu) : voir [les pistes d'optimisation](../optimisation/cellule-interface-son-chargement.md) ; rien n'a été remesuré.

> **Performance à auditer.** Les mesures ci-dessous datent d'avant la refonte du rendu du 22/12/2026 (membranes vivantes, contacts, ingestion, quatre nourritures, débris, éclats). Rien n'a été remesuré : une douzaine d'autres fenêtres tournaient. Le tableau ne vaut plus comme preuve du budget.
>
> Coûts ajoutés, à regarder en premier :
> - `cell.gdshader` : trois bruits de plus près de la membrane, six vacuoles, treize cils par frange. En échange, les pixels vides autour d'une cellule sortent sans calcul, et les géants n'ont plus de cils.
> - Côté scripts : recherche des contacts (cellules du cadre triées par x), texture de déformation de 9 × 256 pixels envoyée à chaque image, suivi de la nourriture du cadre.
> - 120 débris de plus, quelques bruits de plus dans le fond, 260 éclats au plus.
>
> Nouveaux interrupteurs de `--off=` : `membrane`, `vacuoles`, `contacts`, `engulf`, `debris`, `current`, `sparks`, `shake`, `slowmo`.

**Date :** 22/12/2026. **Budget :** au moins 60 images/s en 1920×1080 (critère 7). **Verdict (avant refonte) : tenu.** La charge de 200 cellules est mesurée sur le faux monde : le pont ne sait pas l'imposer.

## Machine

- Carte lue dans le log de Godot : `Vulkan 1.4.357 - Forward+ - Using Device #0: NVIDIA - NVIDIA GeForce RTX 3060 Ti`, pilote 32.0.16.2140.
- Intel Core i7-10700K, 32 Go, Windows 11. Godot 4.7.2 stable (binaire éditeur, donc scripts en mode débogage).
- Fenêtre sans bordure 1920×1080, vsync coupée, 3 s de chauffe puis 15 s de mesure. D'autres tâches (compilation Rust) pouvaient tourner sur la machine.

## Commande

```bash
"$GODOT4_BIN" --path godot --windowed --resolution 1920x1080 \
  --script res://scripts/bench.gd -- --mock --seed=7 --demo --crowd=200 [--off=effet,effet]
```

Sans `--crowd=200` : une partie ordinaire, paliers compris.

## Résultats

« Pire 1 % » : moyenne des 1 % d'images les plus lentes. Cellules et particules sont comptées dans le cadre à la fin de la mesure.

| Cas | Cellules | Particules | Moyenne | Pire 1 % | Image la plus lente | GPU |
|---|---|---|---|---|---|---|
| **Charge imposée** | 200 | 1 106 | **98,2** | **93,6** | 10,75 ms | 9,81 ms |
| Partie ordinaire, avec paliers | 92 à la fin | 1 060 | 154,7 | 123,7 | 8,12 ms | 6,11 ms |
| Partie ordinaire sur le vrai pont (sans `--mock`) | 6 | 1 114 | 285,7 | 205,6 | 4,93 ms | 3,16 ms |
| Palier 0 figé | 12 | 1 106 | 156,7 | 142,0 | 7,08 ms | 6,02 ms |

La charge imposée est pessimiste : les 200 cellules s'empilent et couvrent presque tout l'écran.

Sur le vrai pont, `tick` coûte 1,25 ms (bibliothèque en mode débogage) et l'affichage 0,23 ms.

Scripts dans la charge imposée : environ 2,4 ms pour le faux monde (il disparaîtra), 1,8 ms pour l'affichage. C'est la carte graphique qui limite.

## Coût de chaque effet (charge imposée, un seul coupé à la fois)

| Effet coupé (`--off=`) | Moyenne | Pire 1 % | GPU | Coût GPU estimé |
|---|---|---|---|---|
| aucun | 98,2 | 93,6 | 9,81 ms | |
| `field`, flou des bords | 99,5 | 96,7 | 9,69 ms | 0,1 ms |
| `split`, aberration | 100,7 | 95,8 | 9,56 ms | 0,3 ms |
| `glow`, halo | 98,2 | 95,6 | 9,81 ms | sous le bruit |
| `grain`, grain du capteur | 95,7 | 91,2 | 10,08 ms | sous le bruit |
| `lens`, tout le post-traitement | 104,6 | 101,3 | 9,19 ms | 0,6 ms |
| `grains`, particules | 96,4 | 92,1 | 10,01 ms | sous le bruit |
| `giants`, silhouettes du fond | 126,9 | 90,4 | 7,27 ms | 2,5 ms |
| `lens,giants,grains` | 141,9 | 112,8 | 6,65 ms | 3,2 ms |

Écart d'une mesure à l'autre : environ 0,3 ms. Une seule passe par ligne, donc les petits écarts ne se comparent pas entre eux.

## Lecture

- Aucun effet ne fait passer sous 60 images/s, rien n'a dû être retiré.
- Le poste principal est le shader des cellules. Premier gisement si le budget se tend : les géants, flous, donc dessinables en demi-résolution.
- `--off` peut devenir un réglage de qualité : les interrupteurs existent déjà.
- Non mesuré : une carte plus faible, la mémoire vidéo, une version exportée.
