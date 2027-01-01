# 048. Les troupeaux et les bois couchés

État : **proposée**, rien d'écrit. Attend l'accord de `dir-creatures` sur `open_herds.gd`. Décision 319, point 3.

## Le défaut

Une bête de troupeau marche à travers les troncs couchés, les souches et les galettes de racines du sous-bois ; elle peut aussi entrer dans un arbre debout. Le joueur, lui, bute dessus, monte ou contourne (`docs/systemes/collisions-du-decor.md`).

## Où cela se décide (lu dans le code, le 1/01/2027)

- `godot/world/open_herds.gd::_drive` fait avancer la bête par `body.advance` sans passer par `guide` (`shore/obstacle_walk.gd`), la règle qui arrête le joueur et qui s'appelle juste avant. Elle sait déjà traiter un corps qui contourne de lui-même (`seeks`).
- `godot/world/open_trunks.gd::look` ne range les bois que dans 24 m autour **du joueur**. Une bête plus loin n'aurait rien à lire.
- La règle des troupeaux (Rust, `Herds`) ne voit ni arbre ni bois. Elle sait en revanche déjà contourner quand une bête n'avance plus (1,5 s en fuite, 3 s au pas), puisque l'affichage lui rend la vraie place (`moved`). Rien à changer en Rust.

## Règles

1. Une bête posée et visible à moins de 24 m du joueur passe par la même règle que lui : un bois trop haut pour elle l'arrête et elle le longe ; un bois assez bas se franchit. Aucune liste d'espèces : sa taille décide.
2. Les arbres debout suivent la même règle.
3. Une bête ne reste pas coincée : arrêtée, elle repart par le contournement qui existe déjà.
4. Une bête posée ou réveillée dans un bois en sort sans saut visible.
5. Le joueur ne voit aucun changement pour son propre corps.

## Hors périmètre

- Au-delà de 24 m : la bête traverse encore. À étendre seulement si cela se voit sur les images.
- Chercher un chemin à l'avance, et voir l'obstacle avant de le toucher.
- Poser les pattes d'une bête sur le dessus d'un tronc : ces surfaces ne portent que le joueur (`rest`). Un bois bas se franchit donc pattes dans le bois, comme aujourd'hui.

## Preuves de fin

Dans le monde ouvert, en forêt (`44544,21000`), graine 1 :

1. Sans fenêtre : une petite et une grande bête, menées droit sur un tronc couché, une souche et un arbre, au pas et en fuite. Aucun point du corps n'entre de plus de 5 cm dans un bois qui doit l'arrêter ; chacune est de l'autre côté ou a renoncé en moins de 20 s. **Le même essai sans la correction doit échouer.**
2. Les preuves existantes passent toujours : `open_fallen_wood_proof.gd` (quatre parties) et `open_bodies_proof.gd`.
3. Coût : un troupeau de huit bêtes en bois serré ajoute au plus 0,5 ms par image au milieu [provisoire], mesuré avec et sans.
4. Une image en jeu, en « ultra » : une bête qui longe un tronc.
