# Empreintes de pas

Affichage seul : aucune règle de jeu. Un seul moteur de traces (`godot/landscape/traces.gd`), lu par le terrain (`terrain_body.gdshaderinc`, `traces.gdshaderinc`), la neige (`snow/snow_surface.gdshader`, `neve.gdshader`) et les plantes.

## La forme du pied

`godot/landscape/footprints.gd`, une fois par corps, au premier pas :

1. Du maillage en pose de repos (`creature.gd` `feet_mesh`), on garde les triangles de l'os de la patte à moins de 0,6 rayon de patte (6 mm au moins) du point le plus bas.
2. Ils sont vus de dessus, à l'échelle 1, depuis la tête de l'os (là où la pose met le pied), dans une tuile de 128 x 128 points : distance signée au contour, et hauteur sous la plante (la plante s'enfonce plus que les doigts).
3. La tuile va dans un atlas de 64 places. L'aire et la largeur mesurées servent à la pression.

Au contact, l'empreinte prend le cap du pied (`footfall`). Chaque patte a sa tuile.

## La profondeur

Force par pied : `F = masse x 9,81 / appuis x (1 + v / (9,81 x t))`. Pression : `p = F / aire`.

| Allure | appuis | vitesse d'impact `v` | durée d'appui `t` (s, x racine de la hauteur de hanche) |
|---|---|---|---|
| marche | 0,65 x pattes | 0,10 x racine(g x hanche) | 0,20 |
| course | 0,4 x pattes | 0,14 x vitesse | 0,11 |
| réception (0,7 s) | la moitié | chute mesurée (`-motor.rise`) | 0,08 |

Creux : `deep x (1 - exp(-excès))`, multiplié par la largeur du pied / 12 cm (entre 0,45 et 1) ; `excès = (p - from) / span`, ou, au-delà de la charge `load`, `0,25 + 0,8 x (F - load) / load`.

## Les sols

Table `SOILS` de `footprints.gd`.

| Sol | Seuil (kPa) | span (kPa) | Creux max (mm) | Charge qui marque (N) | Glissade |
|---|---|---|---|---|---|
| neige | 1 | 25 | selon le manteau | – | sillon |
| vase | 2 | 100 | 85 | – | sillon |
| cendre | 3 | 120 | 65 | – | sillon |
| boue (sable mouillé) | 4 | 150 | 75 | – | sillon |
| sable sec | 7 | 220 | 50 | – | sillon |
| mousse | 8 | 200 | 35 | 700 | sillon |
| terre, litière | 12 | 200 | 32 | 700 | rayures |
| terre sèche | 60 | 220 | 14 | 700 | rayures |
| galets, gravier | 60 | 250 | 22 | 700 | rayures |
| roche | jamais | – | 2 | 900 | rayures fines |

La matière est celle de `trail.matter_at` ; la terre est « sèche » quand le sol est peu mouillé (< 0,15) et le lieu sans pré (`meadow` < 0,5).

La roche ne se creuse pas : le shader du terrain montre le tassement en marque claire et mate, mouchetée d'éclats (lichen écrasé, poussière chassée).

## La réception d'un saut

`trail.gd` : à l'image qui suit le retour au sol, toutes les pattes frappent (profondeur de réception), avec un bourrelet plus large et plus haut et une couronne d'éjectas (`traces.splash`, rien sur la roche).

## La glissade

`trail.gd` : corps au sol qui glisse (`CreatureBody.footing()`, monde ouvert seulement) ou qui freine à plus de 0,3 g. Sur chaque patte : sillon (ou trois rayures) et croissant de matière poussée devant. La neige y passe aussi (profondeur bornée à 85 % du manteau).

## Le shader

`traces.gd`, sortes : `CAPSULE`, `PAW` (tuile ; -1 : patte inventée ; `packed + 2` : réception), `BLAST`, `LAY`, `GROOVE`, `PILE`, `SPLASH`. Bord cassé par deux bruits (2 à 3 mm), paroi inclinée large de 0,3 x le creux (11 mm au plus, pour garder les doigts), bourrelet en mottes.

Le creux se lit par son relief, pas par sa teinte (`terrain_body.gdshaderinc`, bloc des traces) :
- normale déduite de la hauteur de la trace ;
- paroi tournée vers le soleil éclaircie, paroi opposée assombrie ;
- ombre portée du bord et des mottes, marchée dans la carte vers le soleil (`trace_shade`, 10 lectures, 12 cm), car la carte d'ombres du moteur ne voit pas ces creux. `trace_sun` est donné par `trail.gd` ; sans météo ou la nuit, il reste la normale ;
- fond un peu plus sombre (tassement), davantage quand il est profond (matière humide découverte), bourrelet clair.

Neige (`snow_surface.gdshader`) : la carte est aussi lue sans flou par pixel, avec la même ombre portée et un fond bleuté : la silhouette et les doigts se lisent, la géométrie restant à 3 cm.

Roche : ni creux ni bourrelet. Lichen écrasé et pâli à la forme du pied, poussière et éclats autour. Les marques s'usent comme avant.

## Limites

- La carte fait 2048 points sur la fenêtre des traces (quelques millimètres par point) : une griffe fine d'un petit corps s'y arrondit.
- La neige : géométrie à 3 cm, la silhouette fine y vient de l'éclairage seul.
- Les voiles (palmures) ne sont pas dans le maillage de la patte : elles ne marquent pas.
- La silhouette vient de la pose de repos : doigts repliés ou écartés au contact non suivis.
- Pas de poussière volante sur la roche.
- Un petit pied (2 cm de large, corps de 15 kg) marque juste dans la carte mais se voit à peine à l'écran : quelques ombres sur le sable ou la boue, rien sur la mousse et l'herbe.
- Sur la mousse et sous l'herbe, les empreintes se lisent mal, même lourdes.
- La différence marche / course / réception se voit en lumière rasante ; à midi elle est faible.
- L'ombre portée et l'éclairage des parois sont une approximation propre aux traces : elles ne suivent pas l'ombre des arbres (un creux à l'ombre garde un léger contraste).
- Non vérifié : une partie jouée avec la ronde, le monde ouvert, le coût en temps d'image (décision 119).

## Monde ouvert

`open_land.gd` étend déjà `trail.gd` et lie le matériau proche : les empreintes y marchent sans rien changer. La matière y est lue par `matter_on` sur le sol ouvert, à vérifier en jeu. Côté Rust, il serait utile d'exposer : la vitesse d'impact à la réception, la part de la masse portée par chaque patte, et la patte dans `footfalls`.
