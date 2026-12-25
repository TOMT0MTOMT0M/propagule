# Genévrier commun (`juniper`)

*Juniperus communis*. Taïga, toundra et côtes froides, où il est souvent seul et donc très visible. Recette dans `godot/landscape/trees/species.gd`.

## Allure réelle

D'après les descriptions ([conifers.org](https://conifers.org/cu/Juniperus_communis.php) ; aucune photo n'a pu être regardée) : arbrisseau couché à petit arbre, coussin bas en milieu exposé, parfois colonne à l'abri. Aiguilles raides de 0,8 à 2 cm, par trois, écartées de 30 à 90 degrés, vertes à vert bleuté avec une bande pâle. Rameaux serrés, tiges cachées.

## Réglages

- Forme `ball` (comme les buissons du maquis), six lobes, touffes piquantes dans tous les sens.
- Trois ports : dans le bois, colonne trouble (2,1 m, rayon 0,75) ; isolé ou en lisière, coussin plus large que haut (1,25 m, rayon 1,15) ; jeune (0,65 m).
- La fourchette lue par le semis (`range`, 1 à 2,6 m) n'a pas changé.
- Feuille : couche 13, propre à l'essence (`leaf_juniper` dans `tools/tree_textures.py`) : quatre cases, des touffes de pousses courtes aux aiguilles en tous sens, vert gris, quelques brunes mortes en bas.

## Images

`out/essaim/dir-son/genevrier/planche.jpg` : avant et après, au même endroit du monde (graine 1, 34585,5867, cap 0, « élevé », 1080p, midi) et au banc d'aperçu.

## Coût

Triangles inchangés dans leur budget (2 200 de près, 300 de loin au plus ; mesurés 1 792 et 300). Une couche de texture de plus dans les deux tableaux de feuillage, environ 11 Mo de mémoire vidéo (calculé). Les cartes couvrent plus d'écran qu'avant : coût en images par seconde non mesuré.

## Défauts connus

- À 2 m, les cartes se devinent (facettes plates) et les aiguilles fondent en petites folioles : on lit mal le piquant.
- À 40 m et au-delà, la masse ronde ressemble à n'importe quel buisson gris-vert ; rien ne dit « aiguilles ».
- Pas de coussin vraiment rampant, ni de baies, ni de bois mort apparent.
