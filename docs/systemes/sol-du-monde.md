# Le sol du monde ouvert

Le « ruban » : un sol nu et continu sur lequel on court sans arrêt ([spec 020](../specs/020-ruban.md), [ADR 0005](../adr/0005-monde-continu.md)). Lancé par `--world=open`. Sans l'argument, le jeu actuel ne change pas.

## Ce qu'il fait

- `core_sim::planet::height` donne la hauteur du sol en un point, en millimètres, à partir de la graine et de la position. Tout est en entiers, point par point : deux morceaux voisins ont le même bord, et l'est rejoint l'ouest, au bit près.
- La hauteur additionne un relief large (`Relief::altitude_mm`), un bruit amorti par la pente, des ravines qui suivent la pente, et la roche.
- Le relief large est la carte du monde de la [spec 017](../specs/017-monde-ouvert.md) (`WorldMap`, 1,6 s, calculée sur un des fils). `DraftRelief` ne sert plus qu'aux tests du détail.
- La mer (`open_sea`) est un simple plan au niveau 0 qui suit le joueur ; le corps y patauge et y nage comme sur la rive. Ni lacs ni rivières.
- On naît à La Mare de Fonte, sur la terre ferme et presque plate la plus proche (`home_mm`). Sauvegarde version 2 : une place de l'ancien relief est oubliée.
- `WorldGround` (`crates/godot_bridge/src/world_ground.rs`) sert les morceaux à Godot : une file à rangs, quatre fils au plus, arrêtés et attendus quand l'objet est libéré. Le contrat est dans la spec 020.

- `godot/world/` l'affiche : `open_ground` (anneaux fin et moyen, trois finesses de maillage, collision en dalles de 48 m), `open_land` (le décor de la rive sans eau ni plantes), `rebase` (origine décalée de 1 536 m), `ribbon_pilot` (preuve).
- Le shader est celui du jeu : `open_shader` le réécrit au chargement pour que chaque motif se répète tous les 1 536 m. Une forme qu'il ne sait pas réécrire est signalée par `OPEN SHADER: …` : **à vérifier après chaque changement de `terrain_body.gdshaderinc`**.

## Lancer et vérifier

| Besoin | Commande |
|---|---|
| Se promener | `godot --path godot -- --world=open` |
| Hauteurs : carte, collision et Rust en 10 000 points | ajouter `--ribbon=check` |
| Images en marche et autour d'un recentrage | `--ribbon=shots --ribbon-out=<dossier>` |
| Course droite, durée de chaque image, trous | `--ribbon=run --ribbon-length=<mètres> --ribbon-out=<dossier>` |
| Tests | `cargo test -p core_sim planet` |
| Images ombrées du relief, sans Godot | `cargo run --release -p core_sim --example ground_view` |

Géométrie (trous, raccords, écart image/collision/calcul, recentrage, couture) : en accéléré, `--ribbon-speed=<m/s>`, quelques secondes, à chaque essai ; le verdict dit `geometry` et ne juge rien d'autre.
Fluidité et retards : à vitesse réelle seulement (6,6 puis 20 m/s), une course de 4 000 m sur la version finale, seule sur la machine.

Course du pilote, graine 1 : départ (31 373, 9 372) m, cap 325°, quatre kilomètres à sec entre La Fosse Rouge et La Mare de Fonte, le long de la côte puis à 152 m d'altitude (`cargo run --release -p core_sim --example ribbon_line`).

Lignes droites des tests du détail (`DraftRelief`), graine 1, `y` = 16 128 000 mm, toujours à plus de 3 m au-dessus de la mer :
- A : `x` de 28 000 000 à 36 000 000, massif au nord vers `y` = 12 500 000 ;
- B : `x` de 60 512 000 à 68 512 000, par-dessus la couture est-ouest (64 512 000).

## Régler

Dans `planet/height.rs` : `SWELLS` (collines), `GRAINS` (grain fin), `CRAGS` (roche), `GULLIES`, `GULLY_WIDTH_PM` et `GULLY_DEPTH_PM` (ravines). Un test fige l'empreinte des hauteurs : la refaire après tout changement voulu.

Ce que le détail change à la côte de la région pilote, au pas de 12 m : 1,6 % des terres noyées, 0,4 % sorties de l'eau, 52 îles au lieu de 43. Rien n'est retouché.

## Mesuré

Machine chargée, en release, un fil, à confirmer au calme :
- morceau fin : 0,15 s en médiane, 0,48 s au pire en montagne (seuil 1 s) ; morceau moyen : 0,27 s ;
- `poll(1)` : 0,05 ms au pire, il ne recopie plus rien ; une copie de carte : 1,1 ms au pire ;
- 10 000 points : 0,50 mm d'écart au plus entre la carte et `height_mm`, 0,51 mm avec le rayon physique.
- Course de 2 000 m à 6,6 puis 20 m/s (15 h 05, carte graphique à 98 %, d'autres jeux tournaient), un recentrage et le passage est-ouest : aucun trou, aucune dalle de collision manquante, aucun morceau proche en retard ; 91 images avec un morceau de l'anneau moyen en retard. Verdict du pilote : **FAIL** sur les images longues, 378 au-dessus de 33,3 ms sur 7 033, 116,6 au pire. À refaire au calme.
- Pose au pire : `poll` 4,2 ms, dalle 3,9 ms, affichage 3,8 ms, recentrage 6,7 ms. Le budget de 2 ms par image n'est pas tenu dans ces conditions.
- **Course de 4 000 m au calme (23/12, 15 h 45, seule sur la machine, 1080p, « ultra ») : PASS.** 14 034 images, médiane 15,96 ms, 99 % sous 23,24 ms, pire 28,26 ms, aucune au-dessus de 33,3 ms. Trois recentrages, couture est-ouest passée, aucun trou, aucune dalle manquante, aucun morceau proche en retard. Pose au pire : `poll` 3,2 ms, carte 1,0, dalle 1,7, affichage 1,4, recentrage 4,0 (avant l'allègement ci-dessous).
- **Pose allégée (23/12, au calme, « ultra »)** : le pont tient le morceau fini et rend un tableau à la fois (`heights`, `map`), chacun posé à son image ; la mémoire des morceaux quittés part tableau par tableau. Course de 1 600 m : aucune image au-dessus de 2 ms de pose, 1,70 au pire (avant : 110 sur 14 034, 5,51 au pire) ; recentrage 1,9 ms, seul dans son image. Course de 4 000 m juste avant le dernier correctif (mémoire des morceaux quittés) : PASS, une image de pose à 5,33 ms, cause corrigée depuis.
- **Vraie carte, course de 4 000 m le long de la côte (23/12, 16 h 30, seule sur la machine, 1080p)** : « élevé » PASS, médiane 15,42 ms, pire 31,95, pose 1,74 ms au pire ; « ultra » FAIL de peu, 7 images sur 12 849 entre 33,4 et 34,5 ms, sans lien avec la pose. Aucun trou, aucun morceau proche en retard, 0,50 mm d'écart au calcul. Un morceau fin attend 0,5 s en médiane, 1 s au pire (0,2 sur l'ancien relief).
- Marge de vitesse, « élevé », un passage de 15 à 25 s par vitesse : à 30, 45, 60, 90 et 130 m/s, aucun morceau proche en retard. À 200 m/s (« ultra »), 388 images sur 786 avec un retard, toujours aucun trou là où le sol est arrivé.
- Images juste avant et juste après un recentrage : écart au sol 1,92 (sur 255), contre 1,96 entre deux images sans recentrage.

## Limites

- Aspect vu par le `juge` sur la vraie carte : 4,5/10, relief jugé moins bon que l'actuel (détail dans `docs/studio/dir-technique.md`). Faibles : plaine trop uniforme, vert du sol trop vif, horizon vide (pas d'anneau lointain) ; au massif, vu en images ombrées seulement, ravines « en plume » et plateaux trop lisses.
- Le squelette du corps se calcule en GDScript : `BodyRig` ne sait pas changer d'origine, il faudrait un `BodyRig.shift`.
- Lieu fixé à `low_streets` ; ronds de pluie et croûte de sel ne sont pas périodiques.
- Beaucoup de fuites à la fermeture (1 560 objets), pas cherchées.
- Mer sans vagues, limitée au sol dessiné (1 536 m) ; elle ne reflète ni nuages ni rives.
- Humidité, roche, occlusion et taches reprennent les formules de `glsl_terrain.gd` ; leurs valeurs n'ont pas été comparées à celles du jeu actuel.
- Pas prouvé : absence d'éclair sur un film.
