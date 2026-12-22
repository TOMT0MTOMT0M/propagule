# L'effet « waouh » : l'impression de jeu fini

22/12/2026, direction Monde. Demande de Tom : l'image manque de cette impression de jeu fini qui vient de plein de petits détails ; la nuit, des reflets du ciel plus travaillés (étoiles, lune, aurore, nuages dans l'eau) ; des nuages volumétriques bien optimisés. Recherche web et lecture du code seules : rien n'a été lancé ni mesuré. Les coûts en millisecondes sont des estimations (1080p, RTX 3060 Ti). Tout reste à nous : aucune image ni aucun nom repris d'un jeu.

## 1. Où nous en sommes (lecture du code)

Chemins sous `godot/`.

| Sujet | Aujourd'hui | Manque |
|---|---|---|
| Nuages | Cumulus calculés une fois au chargement dans une texture de voûte (`landscape/glsl_clouds.gd`, lue par `sky.gdshader:91`) | Ils ne bougent pas et gardent la lumière du soleil de départ (`glsl_clouds.gd:52`) |
| Ombres des nuages | Un bruit qui glisse avec le vent (`cloud_light.gdshaderinc:15-21`) | Sans lien avec les nuages qu'on voit |
| Ciel de nuit | Étoiles, voie lactée, lune, aurore, étoiles filantes dans `sky.gdshader:19-74` ; la lune éclaire la scène | Lune fixe, sans phases |
| Reflet dans l'eau | Reflets à l'écran, puis repli sur le dégradé du ciel seul (`water.gdshader:150`) | **Ni lune, ni étoiles, ni aurore, ni nuages dans le reflet** ; pas de chemin de lune |
| Brume | Brouillard volumétrique, une nappe dans les creux et sur l'eau (`landscape_proof.gd:333-357`) | Rayons peu marqués ; pas de nappes locales |
| Vent | Fonction partagée par herbe, feuillage, objets (`wind.gdshaderinc`) : houle en sinus et rafale | Pas de vagues qui se lisent de loin |
| Vie dans l'air | Pollen, moucherons, scarabées | Lucioles, graines, plancton lumineux |
| Eau | Caustiques simples sous 25 m, ronds de pluie | Lueur au passage du nageur |
| Mouillé | Sol, herbe, feuilles assombris et lissés ; flaques | Rosée pour toutes les tailles ; reflets locaux dans les flaques |
| Image | AgX, halo léger, flou du lointain (profils élevé et ultra) | Exposition automatique, grain, vignettage, étalonnage par heure |

## 2. Ce qui fait « jeu fini »

Synthèse de la recherche (aucune conférence ne donne cette liste telle quelle) : ancrer chaque objet au sol (ombres de contact, occlusion) ; fondre le lointain dans la couleur du ciel ; varier teinte, taille et orientation ; ne rien laisser immobile ; soigner les jonctions (berge mouillée, écume au bord, débris) ; faire réagir le monde au joueur (herbe couchée, sillage) ; garder des silhouettes lisibles.

## 3. Les techniques, par effet sur effort

### La nuit

| Rang | Technique | Principe | Coût | Chez nous |
|---|---|---|---|---|
| N1 | **Le ciel évalué le long du rayon réfléchi** | La fonction de ciel de nuit passe dans un fichier commun au ciel et à l'eau ; l'eau l'appelle là où le reflet à l'écran ne touche rien | 0,3 à 1,5 ms | `night_sky()` de `sky.gdshader:19-74` → `.gdshaderinc`, appelé à `water.gdshader:150`. Nuages et aurore lus dans des textures basses, pas recalculés |
| N2 | **Chemin de lune et étincelles** | Reflet de la lune étalé selon les pentes des vaguelettes (distribution gaussienne des pentes, plus étroite pour une mare que pour la mer), piqué d'étincelles par cellule | < 0,3 ms | Dans `water.gdshader`, même terme pour le soleil (corrige la traînée blanche sous ciel couvert) |
| N3 | **Lucioles** | Quelques centaines de points additifs, sans tri, qui clignotent ; halo par le glow | 0,1 à 0,5 ms | Même boîte que pollen et moucherons (`fauna.gdshader`) |
| N4 | **Lueur de plancton** au passage du nageur | Émission proportionnelle à la variation de la carte d'ondes, grain de points, extinction en une à deux secondes | < 0,3 ms | `trail.gd` (ondes) lu par `water.gdshader:92-101` |
| N5 | **Phases de la lune** | Disque éclairé selon l'angle au soleil | nul | `sky.gdshader:48-57` ; phase tirée de la graine de partie |
| N6 | Étoiles du reflet stables | Disque élargi selon la taille du pixel pour éviter le fourmillement | nul | Avec N1 |

### Le jour

| Rang | Technique | Principe | Coût | Chez nous |
|---|---|---|---|---|
| J1 | **Ancrage et lointain** | Ombres de contact du soleil et occlusion à rebonds de Godot 4.8 ; brouillard fondu dans la couleur du ciel, halo côté soleil | 0,3 à 1,5 ms | Réglages de `landscape_proof.gd` ; ombres de contact déjà actives au projet, à vérifier sur la lumière |
| J2 | **Image** | Exposition automatique bornée, étalonnage par heure (heure dorée), grain discret, vignettage léger, halo réservé aux sources vives | 0,3 à 1 ms | Réglages et une petite passe maison (grain, vignette) |
| J3 | **Rafales visibles** | Une carte de bruit qui défile, commune à l'herbe, aux feuilles et aux rides de l'eau ; l'herbe couchée s'éclaircit, la vague se lit de loin | < 0,2 ms | `wind.gdshaderinc` |
| J4 | **Ombres des nuages vraies** | La carte des nuages visibles, vue du dessus, remplace le bruit dans le terme d'ombre du soleil | < 0,3 ms | `cloud_light.gdshaderinc:15-21`, déjà branché partout |
| J5 | **Rayons et brume du matin** | Énergie volumétrique du soleil montée quand il est bas ; nappes de brume locales dans les creux, selon l'heure et l'humidité | 0,5 à 2 ms | `landscape_proof.gd:286`, `:349-357`, `mist.gdshader` |
| J6 | **Graines, aigrettes, insectes** | Quelques centaines d'éléments, selon la saison et le site | 0,1 à 0,8 ms | `fauna.gdshader`, `undergrowth.gd:673-701` |
| J7 | **Rosée, berge mouillée, caustiques** | Étincelles sur l'herbe à l'aube pour toutes les tailles ; liseré sombre et luisant au bord de l'eau ; caustiques projetées selon le soleil | 0,2 à 0,8 ms | `grass.gdshader:116-121`, `terrain.gdshader`, `water.gdshader:133-143` |
| J8 | **Nuages qui vivent** | Voir section 4 | 0,5 à 2 ms | `glsl_clouds.gd` |

## 4. Les nuages volumétriques, sans payer chaque image

La proposition de Tom tient, à une condition : ne pas calculer le volume à chaque image.

- **Principe retenu** : nous avons déjà un calcul de cumulus en volume (`glsl_clouds.gd`), fait une fois. On le relance **par tranches, réparti sur une soixantaine d'images**, dans une seconde texture, puis on fond de l'ancienne à la nouvelle. Les nuages dérivent, se font et se défont, et suivent le soleil ; le coût par image reste faible et constant. C'est le principe de la démonstration de Clay John (MIT), qui évite la reprojection d'une image sur l'autre.
- **Une seule carte pour trois usages** : le ciel, le reflet dans l'eau (N1) et les ombres au sol (J4). Les ombres correspondent alors aux nuages qu'on voit.
- **Limite** : le soleil doit bouger lentement entre deux calculs (c'est le cas : journée de dix minutes).
- **Piège** : la carte de lumière ambiante du ciel est recalculée dès que le shader de ciel lit le temps ou qu'un paramètre change. La passer en mise à jour étalée, et la garder petite.
- **Écarté pour l'instant** : nuages traversables en volume complet autour de la caméra (utile seulement en vol haut), reprojection temporelle maison.

## 5. Par quoi commencer

1. **N1 + N2** : le ciel de nuit dans l'eau et le chemin de lune. C'est la demande la plus précise de Tom, et le manque est localisé.
2. **J1 + J2** : ancrage, lointain et image. Des réglages, effet sur chaque capture.
3. **N3 + N4 + N5** : lucioles, lueur de plancton, phases de la lune.
4. **J3 + J4** : rafales visibles et ombres de nuages.
5. **J8** : nuages qui vivent, puis J5 à J7.

Chaque effet coûteux (N1, J5, J8) est placé derrière le niveau de qualité, avec `dir-technique`.

## 6. Sources et licences

Emprunts de code possibles :

| Source | Licence | Usage et réserve |
|---|---|---|
| [godot-volumetric-cloud-demo-v2](https://github.com/clayjohn/godot-volumetric-cloud-demo-v2) (Clay John) | MIT (fichier lu) | Calcul réparti sur 64 images. Ne pas reprendre ses textures de bruit (provenance non vérifiée) : nous avons les nôtres |
| [GodotGrass](https://github.com/2Retr0/GodotGrass) | MIT | Rafales par carte qui défile |
| [Sky3D](https://github.com/TokisanGames/Sky3D) | MIT | Idées pour la lune ; sa carte d'étoiles ne nous sert pas |
| [compositor-effect-lens-effects](https://github.com/ARez2/compositor-effect-lens-effects) | MIT, inspiré de Shadertoys : à contrôler avant emprunt | Passe d'image (grain, vignette) : plus sûr de l'écrire nous-mêmes |
| [SunshineClouds2](https://github.com/Bonkahe/SunshineClouds2) | MIT annoncée, mention AGPL ambiguë ailleurs | **Ne pas reprendre** tant que ce n'est pas clair |
| Documentation Godot 4.8 : [shader de ciel](https://docs.godotengine.org/en/4.8/tutorials/shaders/shader_reference/sky_shader.html), [Sky](https://docs.godotengine.org/en/4.8/classes/class_sky.html), [brouillard volumétrique](https://docs.godotengine.org/en/4.8/tutorials/3d/volumetric_fog.html), [Environment](https://docs.godotengine.org/en/4.8/classes/class_environment.html), [lumières](https://docs.godotengine.org/en/4.8/tutorials/3d/lights_and_shadows.html) | — | Réglages |

Idées seulement (articles, pas de code repris) : nuages, [Schneider 2015](https://www.advances.realtimerendering.com/s2015/The%20Real-time%20Volumetric%20Cloudscapes%20of%20Horizon%20-%20Zero%20Dawn%20-%20ARTR.pdf) et [Hillaire 2016](https://media.contentapi.ea.com/content/dam/eacom/frostbite/files/s2016_pbs_frostbite_sky_clouds.pdf) ; pentes de l'eau, [Cox et Munk](https://oceanopticsbook.info/view/surfaces/cox-munk-sea-surface-slope-statistics) ; reflets de l'océan, [Bruneton 2010](https://artis.inrialpes.fr/Publications/2010/BNH10/index.php) ; caustiques, [Evan Wallace](https://medium.com/@evanwallace/rendering-realtime-caustics-in-webgl-2a99a29a0b2c) ; herbe et vent, [conférence GDC 2021](https://gdcvault.com/play/1027214/contactUs).

**À ne pas reprendre** : le shader d'aurore de godotshaders (affiché CC0 mais dérivé d'un Shadertoy sans doute non commercial) — notre aurore est déjà la nôtre ; tout code dont la licence n'est pas vérifiée.

Non vérifié par la recherche : le coût d'une sonde de réflexion mise à jour en continu ; le fait qu'un shader d'eau ne puisse pas lire directement la lumière ambiante du ciel (source : forum), d'où le choix d'évaluer la fonction de ciel.
