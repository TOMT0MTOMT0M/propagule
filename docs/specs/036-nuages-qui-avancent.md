# Spec 036 : des nuages qui avancent

Écrite le 26/12/2026, validée par `dir-monde` (provisoire, décision 199). Origine : [bilan du film](../studio/bilan-film-2026-12-26.md), rang 4. Étude : `out/essaim/dir-monde/eclaireur/nuages/ETUDE.md`. Direction : `dir-monde`. Agent : `render-dev`, un seul à la fois.

## But

Dans le monde ouvert, les nuages avancent avec le vent, changent lentement de forme et prennent la lumière de l'heure. Leurs ombres au sol sont les leurs. Les cumulus lointains sont lisses. La rive garde des nuages immobiles.

**Principe.** Deux voûtes calculées à dix secondes d'écart. Chacune glisse selon la distance de ses nuages, et l'image passe en fondu de l'une à l'autre. Une troisième se calcule pendant ce temps, par bandes.

**Fichiers et directions.** Neufs, à `dir-monde`, dans `godot/weather/` : `open_clouds.gd` (l'interface), `open_clouds_plan.gd` (le calendrier), `open_clouds_bake.gd` et `open_clouds_glsl.gd` (le calcul), `open_clouds.gdshaderinc` (la lecture), `open_clouds_proof.gd` et `open_clouds_trial.gd` (la preuve, l'essai). À `dir-monde` aussi : `landscape/glsl_clouds.gd`, `gpu_bake.gd`, `landscape_proof.gd`, `shaders/night_sky.gdshaderinc`, `shaders/cloud_light.gdshaderinc`, `weather/globals.gd`. À `dir-technique`, **la prévenir** : `world/open_land.gd`, `open_world.gd`, `open_shader.gd`, `open_sea.gd`, `shaders/open_sea.gdshader`, `project.godot`.

**Témoin commun.** `--clouds=still` rend la voûte fixe. Dans le monde ouvert, c'est la **voûte adoucie** (ombre moyennée, `SUNNY` à 1,59, base usée, liseré éteint au loin), du même texte que les voûtes en marche, et non celle d'avant cette spec ; la rive, elle, garde la sienne à la lettre. Depuis le 27/12, c'est aussi le défaut : `--clouds=move` met les nuages en marche, tant que l'étape 2 n'est pas prouvée en jeu ([page](../systemes/nuages.md)). Lieux, graine 1 : ceux des plans 7b (prairie), 7e (lac au couchant) et 7f (taïga).

| Étape | Donne | Dépend de |
|---|---|---|
| 1. Le grain | cumulus lointains lisses | rien ; un seul fichier |
| 2. Ils avancent | nuages en marche, lumière de l'heure, reflets des lacs et de la mer | 1 |
| 3. Le beau temps | nuages plus petits et plus rares, propres à chaque graine, qui changent de forme | 2 |
| 4. Leurs ombres | l'ombre qui passe est celle d'un nuage du ciel | 3 |
| 5. La météo | couverture et vent venus de la spec 028 | 2, et la règle de la spec 028 |

## Règles vérifiables

1. **Affichage seulement.** Aucune règle de jeu ne lit la voûte ni la carte des ombres.
2. **Même graine, même heure du monde, même champ de nuages.** Le champ ne dépend que de la graine, de l'heure et du lieu. Les voûtes sont calculées à des heures fixes, multiples de dix secondes du monde, jamais « maintenant ».
3. **La dérive est une distance**, donnée en millimètres par une fonction de l'heure. Jamais « vent × heure » dans un shader : un changement de vent ferait sauter le ciel.
4. **Vitesse** : 7,5 m/s par temps clair, vers l'est-nord-est, comme les ombres d'aujourd'hui. À 45° de hauteur, une base de nuage passe de 2 à 3° en dix secondes.
5. **Aucun saut** : entre deux images de suite, caméra fixe, aucun point du ciel ne change de plus de 2 niveaux sur 255, passage d'une voûte à l'autre compris.
6. **Aucun à-coup** : le travail par image est proportionnel au temps écoulé et plafonné. Une voûte en retard n'est jamais finie d'un bloc : l'ancienne glisse plus longtemps.
7. **Aucune attente de la carte graphique en jeu** : ni `submit`, ni `sync`, ni relecture.
8. **La lumière des nuages suit le soleil** : une fois le soleil sous l'horizon, plus aucun nuage blanc.
9. Recentrage, voyage, reprise, mort, sommeil, passage de la couture est-ouest : le ciel ne saute pas. Quand l'horloge accélère, on saute des voûtes, on n'en calcule pas plus.
10. **Le ciel et l'eau montrent les mêmes nuages au même instant.**
11. **Disque du soleil caché par un nuage : le joueur est à l'ombre**, et l'inverse, soleil au-dessus de 20° (étape 4).

## Interface

```gdscript
func _init(world_seed: int) -> void
func warm(clock_ms: int, eye: Vector2) -> void       ## au chargement : deux voûtes entières
func follow(clock_ms: int, eye: Vector2, speed: Vector2, delta: float) -> void   ## une image ; mètres du monde, non repliés
func bind(matter: ShaderMaterial) -> void            ## ciel, lacs, mer
func light(at_ms: int) -> Array                      ## direction et couleur de l'astre à cette heure ; la nuit la remplace
func drift(at_ms: int) -> Vector2i                   ## mm ; remplacée par la règle à l'étape 5
static func wanted(option: String) -> bool           ## ce que demande `--clouds=` ; faux, le monde ne crée rien
```

Paramètres globaux neufs : `wx_cloud_slide_a` et `wx_cloud_slide_b` (km), `wx_cloud_mix` ; étape 4, `wx_cloud_shade` et `wx_cloud_drift`.

## Étape 1. Le grain

- `glsl_clouds.gd` : garder les 88 pas pour chercher le nuage, sondés sans détail fin en deux points, puis, dès qu'on le touche, le découper en pas de **45 m au plus**. Là où le pas est déjà plus court (haut du ciel), rien ne change. Garder le tirage par point : il ne porte plus que sur un pas court. **Piège essayé** : 44 pas longs au lieu de 88 manquent des bords et laissent des traits horizontaux, même avec des pas courts ensuite. Exemple qui tourne : `essai/nuage.js`, variante `s88_45m` de `essai/grain.js`.
- **Preuve** : grain mesuré comme dans `essai/grain.py`, sous 0,035 (0,070 aujourd'hui) ; 7b et 7f avant et après ; `juge`. La rive reçoit ce mieux : une image d'elle aussi.

## Étape 2. Ils avancent

- **D'abord un essai d'une heure** : une texture calculée sur la carte graphique, lue par le ciel et par un lac pendant qu'une autre s'écrit. Modèle : `sky_bake.gd` et `traces.gd`.
- Calcul sur l'appareil de rendu principal, par bandes de lignes. Sortie en plus : la distance moyenne du nuage (`far`, déjà calculée), à garder dans une seconde texture.
- Glissement, `d` le regard, `r` la distance lue, `s` = (œil − œil du calcul) − (dérive − dérive du calcul) : lire la voûte dans la direction `normalize(d * r + s)`, relire `r` à cet endroit, recommencer une fois. Sans nuage, `r = 1,35 / d.y` km. Exemple qui tourne : `essai/derive.js`.
- Calculer chaque voûte pour l'œil **prévu** d'après sa vitesse : en planant à 16 m/s, on s'éloigne de 160 m en dix secondes.
- `night_sky.gdshaderinc` : `dome_at` mélange les deux voûtes. Le voile du temps couvert (`lid`, ligne 27) lit aussi la voûte, comme un simple bruit : lui donner un bruit à lui, sinon il battra toutes les dix secondes.
- La mer reflète le ciel sans nuages : lui ajouter `sky_cover`.
- Garder `TIME` dans le ciel : la carte d'environnement continue de se refaire et suit les nuages.
- **Preuve** : `open_clouds_proof.gd` (règles 2, 3, 6 et 9 sur des heures écrites) ; film de 40 s caméra fixe, plus un autre en marche et un en vol plané ; règle 5 comptée sur les images ; 7b, 7e et 7f à trois heures, dont après le coucher ; `juge`.

## Étape 3. Le beau temps

- Le ciel d'aujourd'hui couvre trop. Départ proposé : seuil de naissance relevé de 0,06, nuages 1,8 fois plus petits, amas de 0,24 à 0,10 (`essai/couverture.js`). **Changer le ciel est un choix d'image : trois planches à `dir-monde` avant de fixer.** Cible retenue : 20 à 30 % du temps à l'ombre par beau temps, contre 57 % avec le ciel d'aujourd'hui.
- La graine décale le champ. Le bruit se répète tous les 64 512 m, largeur du monde.
- La forme change avec l'heure : la troisième coordonnée du bruit `cell` avance d'une unité en 15 minutes.
- **Preuve** : deux graines, deux ciels ; même graine rechargée, même ciel ; film de deux minutes accéléré dix fois, sans nuage qui apparaît d'un coup.

## Étape 4. Leurs ombres

- Carte vue de dessus, 256 points pour 8 km, tirée du même champ sans détail fin, refaite avec chaque voûte. `cloud_sun` y lit une fois, au point où le rayon du soleil coupe la base des nuages.
- **Le soleil du jeu est 144 fois plus rapide que le vrai** : l'ombre file à 18 à 35 m/s en journée. Accepté : une ombre juste vaut mieux qu'une ombre lente qui ne vient d'aucun nuage. L'effacer entre 20 et 15° de hauteur ; si le film montre une gêne, le dire et revoir ici.
- Garder le retrait de la distance (`open_eye`) et l'accord avec `open_shader.gd`, qui réécrit cette fonction.
- **À essayer d'abord** : cette texture passée en paramètre global. Si cela échoue, la poser matière par matière (une vingtaine de fichiers lisent `cloud_sun`).
- **Preuve** : règle 11 sur vingt heures tirées ; part du temps à l'ombre de 20 à 30 % ; film de 30 s dans la prairie ; `juge`.

## Étape 5. La météo

- `wx_cloud` déplace le seuil de naissance : 0 rend le beau temps, 0,5 un ciel chargé. Au-delà, le voile gris prend le relais.
- Un front traverse en une à trois minutes, donc à plus de 50 m/s : **il change la couverture sur place, il ne pousse pas les nuages**. La règle est lue à l'heure de la voûte à venir.
- Demande à la spec 028 : une dérive des nuages, en millimètres, fonction de l'heure seule. Le vent d'un lieu ne suffit pas.
- **Preuve** : du clair au couvert en une minute, sans saut (règle 5).

## Ce que cette spec offre à la nuit

La voûte est rééclairée toutes les dix secondes par l'astre que rend `light` : le ciel de nuit n'a qu'à y mettre la lune. `dome_at` garde son nom et rend la lumière et la transmission des nuages en marche : étoiles et lune passent derrière en multipliant par la transmission. `night_sky` fait dériver ses propres masses avec `TIME * 0.004` (ligne 60) : à raccorder à la même dérive, par le lot de la nuit. Les deux lots écrivent `night_sky.gdshaderinc` : **pas de front**.

## Hors périmètre

Nuit, étoiles, lune ; cirrus et altocumulus (à proposer ensuite : une couche mince à 9 km, qui paraît deux fois plus lente) ; traverser un nuage ; orage ; nuages du globe et du film ; la rive en mouvement ; exposition qui baisse à l'ombre.

## Preuves de fin

- `--clouds=still` rend la voûte fixe adoucie, sans marches ni ligne claire ; la rive rend son image d'avant ; `shore-check` PASS.
- Film de 60 s en « élevé », marche puis vol, de jour et au couchant, au bord d'un lac et en mer. `juge` dessus.
- Page `docs/systemes/nuages.md` : champ, calendrier, réglages, limites. Chiffres du réel dans `docs/references/`. Décision provisoire notée.
- Coût : pas mesuré ici (décision 119). Estimation : 1 ms par image à 60 images/s, 2 à 30. Mesuré depuis, essai sans monde : 1,9 ms à 60 images/s, 72 Mo de plus. Réglage par profil : durée entre deux voûtes (10 s en « élevé », 20 en « moyen ») et taille de la voûte. Si `dir-technique` relève plus de 1,5 ms à 60 images/s : remplacer les bruits calculés par des textures de bruit, puis revoir la piste de repli de l'étude.
