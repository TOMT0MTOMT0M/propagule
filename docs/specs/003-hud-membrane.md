# 003 — HUD et menus « Membrane »

**Jalon :** 0 (preuve visuelle, au-dessus de la scène de la spec 001).
**Statut :** fait côté Godot, 22/12/2026 (`ui/membrane.gd`, `ui/membrane_theme.tres`, branchés dans `ui/cell_ui.gd` et `game/game_ui.gd`). Demande de Tom : une interface en verre, légère, blanche, traversée par la lumière, en temps réel et optimisée ; du verre épais et arrondi, au caractère organique, sans rien de glacé. **Précision de Tom le même jour :** garder les formes, mais une matière moderne, bien plus transparente, sans chrome ni gel laiteux ; un voile seulement où la lecture l’exige ; textes et pictogrammes fins et plats.

## But

Donner à PROPAGULE son langage d'interface, « Membrane » : des vésicules de verre tiède posées sur le monde, qui le courbent en direct. Références : la goutte d'eau, la lentille, la vésicule, la membrane cellulaire. Aucune interface existante n'est imitée.

**Principe : un écran est une colonie.** Chaque élément est une vésicule. Deux vésicules voisines se rejoignent par un col, comme deux gouttes. L'élément qui a le focus gonfle, sa paroi se double. Une colonie se dessine en une fois.

## Éléments

1. **Un shader de verre**, `godot/shaders/ui/glass.gdshader`, et trois niveaux : complet, allégé, minimal.
2. **Des composants** (`godot/ui/`) : corps de verre, colonie (panneau), pastille, bouton, jauge, curseur, interrupteur, case d'organite, pictogrammes dessinés par code, thème.
3. **HUD de la cellule** : lentille du palier (chiffre et couronne graduée pour la progression), capillaire d'énergie, trois cases d'organites. Il s'efface quand rien ne change et reste visible si l'énergie est basse.
4. **Menu de pause** : reprendre, options, quitter.
5. **Options** : qualité du verre, taille de l'interface, réduire la transparence et les animations.
6. **Maquette du panneau du Kyste** : étoffe, liste d'organites avec coût, validation. Aucune logique d'édition.
7. **Scène de démonstration**, `godot/scenes/hud_proof.tscn`, par-dessus `cell_proof.tscn`. Arguments : `--hud=hud|pause|options|editor|none`, `--night` (fond assombri), `--glass=full|light|minimal`, `--reduced`.

L'interface lit des valeurs et émet des signaux. Elle ne contient aucune règle de jeu.

## Critères d'acceptation

1. **Lisibilité.** Sur les captures claires et sombres, tout texte a un contraste d'au moins 4,5:1 avec les pixels qui l'entourent (mesuré sur le PNG). Aucun texte sous 18 px en 1080p.
2. **Réfraction.** Sur une capture, une forme du monde qui passe sous un bord de verre y est visiblement décalée ou courbée, et adoucie au centre de la pièce.
3. **Lumière sans clinquant.** Le liseré ne dépasse pas 2 px, le reflet est discret, une lueur de lumière transmise se voit du côté opposé à la source. Aucune frange de couleur ne se remarque avant de zoomer.
4. **Le monde reste le sujet.** En jeu, aucun élément n'entre dans les 60 % centraux de l'écran (en largeur et en hauteur), le HUD couvre moins de 4 % de l'image et disparaît après 4 s sans changement.
5. **Coût.** Interface affichée moins interface masquée : moins de 1 ms par image en 1920×1080 au niveau complet sur RTX 3060 Ti, pour chaque écran.
6. **Manette.** Un test automatique atteint et actionne les éléments de la pause, des options et du Kyste avec les seuls boutons de manette, et un élément a toujours le focus. Le focus se voit sur les captures.
7. **Rien n'évoque la glace.** Ni givre, ni cristal, ni arête vive, ni grain gelé, ni dominante bleue ajoutée par le verre (blanc neutre à chaud).
8. **Formes organiques, alignement rigoureux.** Aucun bord droit de bout en bout, des cols visibles entre voisines ; bords, axes et espacements des éléments tombent sur une même grille.
9. **Originalité et cohérence.** Mêmes formes, même lumière et même encre partout ; aucune police, icône ni image importée ; pictogrammes distincts entre eux à 40 px.

## Hors périmètre

Logique de l'éditeur, enregistrement des réglages, choix des touches, sons d'interface, écran-titre, interface multijoueur, traduction (les textes passent par `tr`, sans fichier de langue).

## Preuves de fin

Captures sous `out/boucle/hud-membrane/iter-N/`, mesure dans `docs/perf/hud-membrane.md`, `SMOKE: PASS`, verdict du `juge`.
