# Effets d'objectif : ce que fait un vrai objectif

Fiche de la spec 016. Images regardées le 23/12/2026 sur Wikimedia Commons (copies de travail dans `out/refs/objectif/`, hors dépôt). Aucune n'est reprise : elles servent à mesurer. Les images de film sont sous droits : la règle du dépôt les exclut, les valeurs de cinéma (obturateur, grain) viennent donc de la pratique courante, pas d'un photogramme.

## Images

| Effet | Image | Licence, auteur | Ce qu'on y voit |
|---|---|---|---|
| Profondeur de champ | [Bokeh 200mm f2.8](https://commons.wikimedia.org/wiki/File:Bokeh_200mm_f2.8.jpg) | GFDL 1.2, G. Maxwell | Fleur nette, voisines à quelques dizaines de centimètres déjà fondues, premier plan aussi flou que le fond |
| Profondeur de champ | [Dof blocks f1 4](https://commons.wikimedia.org/wiki/File:Dof_blocks_f1_4.jpg) | CC BY-SA 4.0, Alex1ruff | À f/1,4 le flou monte vite puis plafonne : les deux derniers cubes sont presque aussi flous l'un que l'autre |
| Profondeur de champ | [DOF-ShallowDepthofField](https://commons.wikimedia.org/wiki/File:DOF-ShallowDepthofField.jpg) | CC BY-SA 3.0 | Une bande nette, du flou devant et derrière, sans marche entre les deux |
| Frange colorée | [Chromatic aberration (comparison)](https://commons.wikimedia.org/wiki/File:Chromatic_aberration_(comparison).jpg) | CC BY-SA 3.0, S. Zurek | Rouge d'un côté de l'arête, bleu de l'autre, en s'éloignant du centre ; l'exemple du bas est un mauvais objectif, bien au-delà de ce qu'on veut |
| Frange colorée | [Purple fringing](https://commons.wikimedia.org/wiki/File:Purple_fringing.jpg) | domaine public | La frange n'apparaît qu'aux arêtes très contrastées (oreilles sur ciel) |
| Halo, reflet sur l'eau | [Sun reflection on the Thames](https://commons.wikimedia.org/wiki/File:Sun_reflection_on_the_Thames_from_Rotherhithe.jpg) | CC BY-SA 4.0, Acabashi | Soleil saturé, halo doux de deux à trois diamètres du disque brûlé ; la traînée sur l'eau garde ses vaguelettes, elle ne bave pas |
| Halo, scintillement | [Fulica atra](https://commons.wikimedia.org/wiki/File:20210417_Fulica_atra.jpg) | CC BY 4.0, Flocci Nivis | Des milliers de points brillants, chacun petit et net : le halo n'en fait pas une nappe |
| Reflets d'objectif | [Example of Lens Flare, Imbros](https://commons.wikimedia.org/wiki/File:20100525_Imbros_Marmaros_Turkey_example_of_Lens_Flare.jpg) | CC BY-SA 3.0, Ggia | Une file de disques cyan et verts, de tailles inégales, sur la droite soleil – centre ; pâles, sans contour dur |
| Flou de mouvement | [Tottenham Hale, par la vitre](https://commons.wikimedia.org/wiki/File:Greater_Anglia_Tottenham_Hale_to_Liverpool_Street_looking_out_window_08.jpg) | CC BY-SA 4.0, Acabashi | Le quai proche file en traits, le bâtiment plus loin est presque net : le flou dépend de la distance |
| Flou de mouvement | [London bus](https://commons.wikimedia.org/wiki/File:London_bus_and_telephone_box_on_Haymarket.jpg) | CC BY-SA 2.0, E01 | Sujet immobile parfaitement net contre un fond en traînées |
| Vignettage | [Swanson tennis center](https://commons.wikimedia.org/wiki/File:Swanson_tennis_center.jpg) | CC BY-SA 2.5 | Chute continue du centre au coin, sans anneau visible ; ici extrême (coins noirs) |

## Valeurs physiques

Caméra du jeu : champ vertical de 58°, soit une focale de 21,6 mm sur un capteur de 24 mm de haut. 1 pixel en 1080p = 22 µm sur ce capteur.

- **Profondeur de champ.** Le disque de flou d'un point très lointain mesure f² / (N · s), avec N l'ouverture et s la distance de mise au point. À f/1,4 : 7,5 px de rayon pour un sujet à 1 m, 3,7 px à 2 m, 1,5 px à 5 m. Entre le sujet et l'infini, le flou croît en 1 - s/d : la moitié à deux fois la distance, 80 % à cinq fois. L'ancien réglage plafonnait à 1,4 px de rayon, à partir de 130 m : invisible, d'où le retour de Tom.
- **Obturateur à 180°.** L'image est exposée la moitié du temps entre deux images. Au cinéma (24 images/s) cela fait 1/48 s ; au jeu, la moitié du déplacement d'une image à l'autre, jamais plus. On garde 90° (25 %), traînée bornée à 19 px : en course vue de côté, à 180°, le terrain ne se lit plus.
- **Frange.** 1 à 2 px au coin en 1080p pour un bon objectif grand-angle non corrigé, proportionnelle au carré de la distance au centre ou plus ; nulle au centre.
- **Vignettage.** Un objectif lumineux perd 1 à 2 diaphragmes au coin à pleine ouverture. 1 diaphragme au coin = lumière divisée par deux, soit 27 % de moins sur la valeur affichée (2,2). L'ancien 16 % valait un demi-diaphragme.
- **Halo.** La lumière étalée par les lentilles reste à quelques pour cent de la source : elle ne se voit qu'autour de ce qui dépasse le blanc (soleil, ses reflets), pas autour d'un nuage.
- **Reflets.** Une surface traitée renvoie moins de 1 % de la lumière et un reflet fantôme en demande deux : seul le soleil est assez fort.
- **Grain.** Sur un film 35 mm, les amas de grain font 10 à 20 µm, soit un pixel en 1080p. Le grain se voit surtout dans les tons moyens, peu dans le noir et le blanc.

## Ce qu'on en retient

1. Mise au point sur la créature. Force du flou proche du réel (80 % d'un f/1,4), bornée à 3 px.
2. Écart voulu avec le réel : le flou du fond ne commence qu'à 7,5 longueurs de corps derrière la créature, le joueur doit lire le terrain où il va. La nuit, il est réduit de moitié : les étoiles restent des points.
3. La frange et le vignettage n'ont aucun seuil visible : ils partent du centre et croissent en continu.
4. Les reflets sont pâles, cyan, verts et ambrés, sans polygones durs ni anneaux arc-en-ciel.

## Ce que Godot 4.8 offre

Relevé dans la classe elle-même (`ClassDB`, 4.8 stable) : `CameraAttributesPractical` a la profondeur de champ (rayon maximal = `dof_blur_amount` × 64 px, en demi-résolution, appliquée après FSR 2) ; `Environment` a le halo (`glow_*`). **Aucune propriété de flou de mouvement, de reflet d'objectif ni d'aberration chromatique n'existe** dans aucune classe. `CompositorEffect` (toujours marqué expérimental) donne accès aux vecteurs de mouvement et à la profondeur.
