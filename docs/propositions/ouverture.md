# Séquence d'ouverture

**Statut : prototype, à valider par Tom.** 22/12/2026. Scène : `godot/scenes/opening_proof.tscn`.

**Idée.** Un seul mouvement, de l'orbite à une cellule. La caméra perd à peu près une puissance de dix par seconde et demie ; elle ne coupe jamais. On quitte un monde immense et vide, on entre dans une goutte, et c'est là que quelqu'un attend.

## Découpage

| Temps | Plan | Échelle | Ce qu'on voit | Passage au plan suivant |
|---|---|---|---|---|
| 0 à 13 s | **La nuit sans lumières** | 17 500 à 4 200 km | Europe et Afrique de vraies données, coupées par l'aube. La moitié nocturne est noire : aucune ville. | On tombe vers le sud-ouest de l'Europe |
| 13 à 24 s | **L'aube** | 4 200 à 40 km | Le jour gagne la côte, la vue pivote du nord vers le soleil levant | Les nuages plats prennent du volume |
| 24 à 30 s | **La traversée** | 40 à 1,6 km | On perce la couche ; le blanc remplit l'image | Le blanc cache le passage au relief proche |
| 30 à 38 s | **La baie** | 1 600 à 30 m | Forêt, plage, rochers, ressac ; neuf piles de pont usées, seul vestige | On franchit la cime des arbres |
| 38 à 42 s | **Au ras de l'eau** | 30 à 2 m | La houle, à contre-jour ; le temps ralentit, des embruns restent suspendus | Le point se fait sur une goutte |
| 42 à 48 s | **La goutte** | quelques millimètres | Le paysage entier, renversé dans la goutte ; on touche sa surface, on entre | Le monde pâlit derrière l'eau |
| 48 à 54 s | **Le microscope** | 1 mm à 0,1 mm | Diatomées et filaments passent devant l'œil ; au centre, une cellule terne, presque immobile | Trois battements traversent l'eau |
| 54 à 57 s | **L'éveil** | 0,1 mm | La couleur revient depuis la cellule, le temps reprend | L'image devient celle du jeu, sans fondu |
| 57 s | **La main** | jeu | Phase cellule. Les commandes répondent dès 55 s. | |

## Texte

Trois lignes, à gauche, sans bandeau :
1. « La Terre, longtemps après 2200. »
2. « Plus aucune lumière. L'eau, elle, est restée. »
3. « Dans une seule goutte, quelque chose attend. »

## Règles de mise en scène

- **Raconter par l'image.** L'absence de villes la nuit dit la catastrophe ; aucune explosion, aucun récit.
- **Le soleil guide l'œil** : il est toujours du côté où l'on va, puis devient la lampe du microscope.
- **Passer la séquence** : Échap, Entrée, Espace ou A mènent droit à l'éveil, jamais à un écran noir.
- **Rejouer** : à proposer entière à la première partie seulement, puis 10 secondes à partir de la goutte.

## Comment c'est fait

La Terre, l'air, les nuages, le relief et la mer sont un seul shader plein écran, dans un seul repère dont l'origine est le point d'arrivée : c'est ce qui évite les coupures. Une seconde passe dessine la goutte et l'eau vue au microscope. La houle vient d'une FFT libre, les continents de la NASA, les sols de Poly Haven (`THIRD_PARTY.md`).

## À décider

- Le lieu d'arrivée est fixe. Il devrait suivre le site choisi par le joueur : changer deux nombres suffit pour la vue de l'espace, la baie resterait la même partout.
- La durée : 57 secondes avant de jouer. Une version de 35 secondes est possible en raccourcissant l'aube et la traversée.
- Le son manque. Proposition : silence dans l'espace, vent dans les nuages, ressac, puis tout s'étouffe à l'entrée dans la goutte et il ne reste que les trois battements.
