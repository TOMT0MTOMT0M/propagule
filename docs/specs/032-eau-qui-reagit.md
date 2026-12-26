# Spec 032 : l'eau qui réagit

Projet du 26/12. Origine : [bilan du film](../studio/bilan-film-2026-12-26.md), rang 3 ; décision 166. Étude : `out/essaim/dir-monde/eclaireur/eau-reagit/ETUDE.md`. Direction : `dir-monde`. Agent : `render-dev`, un seul à la fois. Durées : une à deux heures par étape, estimation. Provisoire (`dir-monde`, décision 169).

## But

Un corps qui entre dans l'eau, y marche, y nage ou y boit la fait bouger, et s'y reflète sans se déchirer. En mer, sur les lacs et dans les vasques. La rive ne change pas.

**Fichiers et directions.** Neufs, à `dir-monde` : `godot/landscape/water_stir.gd` (événements, ondes, gerbes), `godot/landscape/water_stir_proof.gd`. `landscape/splash.gd` (`dir-monde`) est appelé, pas modifié. `world/open_lakes.gd`, `world/shaders/open_lake.gdshader`, `open_sea.gd`, `open_sea.gdshader`, `open_world.gd`, `open_land.gd` : `godot/world` est à `dir-technique` (accord du 23/12), **la prévenir** ; les vasques écrivent aussi dans les deux premiers et passent avant. `world/open_herds.gd` : `dir-jeu`. `godot/audio/**` : `dir-son`.

**Témoin commun.** `--water-stir=off` rend l'image d'aujourd'hui. Lieux, graine 1 : rive nue et profonde `6552,13308`, grand lac boisé `9850,14658` ; plus une plage et une vasque.

| Étape | Donne | Dépend de |
|---|---|---|
| 1. Le joueur dans un lac | ronds sous les pas, sillage à la nage, gerbe à l'entrée | vasques commitées |
| 2. Le reflet | corps entier, plus d'éclats blancs | rien (même shader que 1 : pas de front) |
| 3. Mer et vasques | la même eau partout | 1 |
| 4. Bêtes, boire, ruissellement | les troupeaux et les petits gestes | 1, et la demande à `dir-jeu` |

## Ordre et choix de `dir-monde` (26/12)

- **L'étape 2 passe la première** : elle corrige ce qui se voit déjà, et `open_lake.gdshader` n'est pas touché par les vasques. L'étape 1 attend leur image commitée (`open_lakes.gd`, `open_world.gd`).
- Les fichiers de `godot/world` sont écrits par l'agent de `dir-monde` ; `dir-technique` est prévenue avant chaque commit.
- Les bêtes prennent le niveau commun à l'étape 4, pas avant.
- Son, accord de `dir-son` : `touched` est la seule source pour `enter`, `leave` et `stroke`. Le branchement et le retrait de la chute dans `open_moves._voice` partent dans le même commit, sinon elle devient muette. La tête qui passe sous l'eau reste dans `_voice`. `step` n'est pas écouté : `open_world._matter(at)` rend l'eau quand `level(at)` dépasse le sol de 2 cm. Une seule entrée et une seule sortie par passage, `at` à la surface, rien d'émis à la pose, au voyage ni au recentrage.

## Règles vérifiables

1. **Affichage seulement.** Aucune règle de jeu ne lit les ondes ni la gerbe. Le niveau de l'eau vient du pont, jamais d'un calcul refait ici.
2. **Un appui = un événement** : place, heure, taille, force. Trois sources : le pied (`footfall` à plus de 15 mm sous la surface), le corps qui passe la surface, la nage (toutes les 0,125 s au-dessus de 0,2 m/s, un rond faible toutes les 1,2 s à l'arrêt). 64 au plus ; le plus vieux s'efface d'abord, en fondu.
3. **Vraie loi des ondes** : les longues devancent les courtes ; à la nage, demi-angle du sillage de 19 à 20° à 0,7 comme à 1,1 m/s. Un rond de 10 cm avance à 0,4 m/s, son train à 0,2.
4. **Gerbe selon la vitesse d'entrée**, verticale d'abord, jamais plus haute que v²/2g : rien au pas lent, 0,1 à 0,2 m en courant à 2,4 m/s, 0,4 m au plus à 3 m/s, 1,2 m au plus au-delà de 5. La vitesse est celle de l'image d'avant le contact.
5. **Pas d'onde sans contact** : un corps qui survole l'eau n'en laisse aucune (défaut d'aujourd'hui).
6. **Rien ne coûte quand personne n'est dans l'eau ni à moins de 15 m au-dessus** : aucun envoi à la carte graphique, et chaque nappe porte la variante sans ondes du shader. La variante avec ondes est compilée au chargement. Seule exception : la règle 8, payée devant tout lac.
7. **Le corps se reflète d'un bloc** : aucune colonne de couleur étirée, à la nage, debout dans l'eau, en saut et en vol bas.
8. **Aucun éclat de ciel** au pied d'une rive boisée, et **pas de voile vert** sur l'eau devant un feuillage proche.
9. Recentrage, voyage, mort et reprise, changement de corps : aucune onde qui saute, aucune gerbe à l'arrivée.
10. De nuit, gouttes et écume restent sous la clarté du ciel : pas de points blancs.

## Interface

`water_stir.gd` observe les corps lui-même ; les autres ne font que les inscrire.

```gdscript
var level: Callable               ## func(at: Vector2) -> float ; -INF sans eau
signal touched(kind: StringName, at: Vector3, force: float, body: Node3D)
                                  ## &"step", &"enter", &"leave", &"stroke" ; force de 0 à 1
func add_body(body: Node3D) -> void       ## corps avec motor, plan et rig ; se retire seul s'il est libéré
func remove_body(body: Node3D) -> void
func sip(at: Vector3) -> void             ## un coup de langue
func follow(eye: Vector2, delta: float) -> void    ## une image, après les corps
func recentre(shift: Vector2) -> void
func clear() -> void                      ## voyage, reprise
func bind(matter: ShaderMaterial) -> void
```

- **À `dir-technique`** (`open_world.gd`, `open_land.gd`) : créer le nœud, donner `level` (mer, lacs, vasques : le plus haut), appeler `follow`, `recentre`, `clear`, et inscrire le joueur là où il l'est déjà dans `land.trail`. La gerbe passe au préchauffage du chargement (`splash.warm`).
- **À `dir-jeu`** (`open_herds.gd:168` et `:546-549`) : lire ce même niveau pour les bêtes, aujourd'hui aveugles aux lacs ; `add_body` à la pose, `remove_body` au retrait. Appeler `sip` à chaque lampée. **Rien à écrire pour l'entrée dans l'eau du joueur** : `motor` et `_wade` suffisent.
- **À `dir-son`** : écouter `touched`, selon l'accord noté plus haut ; le prévenir au commit de `water_stir.gd`.

## Étape 1. Le joueur dans un lac

- Regarder d'abord trois vidéos ou photos d'un chien dans l'eau : entrée, marche, nage (`/reference`).
- `water_stir.gd` : calcul graphique de 512 points pour 16 m autour du joueur, un seul passage par image, qui additionne les trains et écrit **la pente** : une seule lecture dans le shader. Reprendre de `trail.gd` la création, l'envoi et la libération ; `trail.gd` ne change pas.
- Formule, `r` et `t` depuis l'événement, `a` son rayon : `k = g·t² / 4r²`, hauteur `∝ (t²/r³) · exp(−k²a²/4) · cos(g·t² / 4r)`. Taire les ondes de moins de trois points et le centre, que la gerbe cache. Exemple qui tourne : `out/essaim/dir-monde/eclaireur/eau-reagit/essai/sillage.js`.
- `open_lake.gdshader` : corps du shader dans un `.gdshaderinc`, deux variantes. `body_wave` et `_tell_body` partent ; le liseré contre le corps reste, avec la hauteur du corps.
- Gerbe : `splash.gd` tel quel, `trail` nul, force selon la règle 4.
- **Preuve** : `water_stir_proof.gd` sans fenêtre (règles 2, 4, 5 et 9 sur des trajets écrits ; aucun envoi au sec) ; `--ribbon=lake` ; images de l'entrée en marchant, en courant, en sautant, puis de la nage, de près et à 10 m ; `juge`.

## Étape 2. Le reflet

- **D'abord prouver la cause en jeu** : deux images avec une couleur vive, l'une pour les touches acceptées sur le corps, l'autre pour les rayons finis cachés. Si les bandes ou les éclats ne prennent pas la couleur, s'arrêter et revenir à la direction.
- **Corps** : pour quatre corps au plus (centre, rayon), croiser le rayon avec un panneau debout face à l'œil et y lire l'image ; ignorer les touches du pas à pas tombées sur un corps.
- **Éclats** : compter les mètres cachés à moins de 12 m au-dessus de l'eau ; le ciel cède d'autant à la teinte de l'entrée, assombrie. `sky_part` baisse avec lui.
- **Preuve** : la boucle modifiée d'abord dans `out/essaim/dir-monde/eclaireur/eau-reagit/essai/reflet.js` ; puis `6552,13308` en saut et à la nage, `9850,14658` au même cadre que `7d-lac`, et une rive au feuillage proche (`--lake=8`, `10443,14613`) pour le voile vert ; lac sans personne : seul le pied des rives change ; `juge` contre les défauts 3 et 4 de sa note sur `e794cfc`.

## Étape 3. Mer et vasques

- `open_sea.gdshader` : même lecture, même paire de variantes. La mer ne reflète que le ciel : le panneau du corps y vient en plus, sans lancer de rayon.
- Vasques (3 à 8 m) : même matière que les lacs, variante choisie par nappe. L'onde s'éteint sur les derniers 20 cm d'eau, sinon son bord se lit.
- **Preuve** : plage et vasque, entrée et marche ; recentrage dans l'eau ; `juge`.

## Étape 4. Bêtes, boire, ruissellement

- Bêtes à moins de 40 m : ronds sous les pas, gerbe quand un groupe fuit dans l'eau.
- Boire : un rond de 3 à 5 cm par lampée.
- Sortie de l'eau : gouttes sous le ventre et les pattes pendant 3 à 5 s, tant que `soak` est haut ; chacune fait son rond si elle tombe dans l'eau. La peau mouillée existe déjà (`skin.gdshader`, `soak`).
- **Preuve** : troupeau au bord d'un lac, joueur qui boit puis sort ; `juge`.

## Hors périmètre

Rivières et courant ; vagues de la mer, écume de plage ; onde qui rebondit ou contourne un tronc ; flottaison d'objets ; odeur ou bruit qui alerterait un troupeau (règle de jeu, à `dir-jeu`) ; surface vue d'en dessous ; la rive et la cellule.

## Preuves de fin

- Chaque étape : `--water-stir=off` rend l'image de référence ; `shore-check` PASS, aucune image de la rive ne change.
- Film de 20 s en « élevé » : courir, sauter à l'eau, nager, sortir ; sur un lac, en mer, dans une vasque, de jour et de nuit. `juge` dessus.
- Page `docs/systemes/eau-qui-reagit.md` : événements, formule, réglages, limites. Décision provisoire notée. Physique et sources dans `docs/references/`.
- Coût : pas mesuré ici (décision 119). `dir-technique` le relèvera à la fin ; cible estimée, 0,5 ms au plus dans l'eau.
