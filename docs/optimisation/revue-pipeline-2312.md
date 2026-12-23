# Revue de performance du pipeline graphique (23/12/2026)

Lecture seule : aucun code modifié, rien lancé, **rien mesuré**. Les gains sont des estimations tirées des relevés de [perf.md](../studio/perf.md) ; ils ne s'additionnent pas exactement. Chemins depuis `godot/`. Lignes relevées sur l'arbre de travail du 23/12, que d'autres sessions modifient.

« Moteur » renvoie au code source de Godot, étiquette `4.8-stable`, lu en ligne : `render_forward_clustered.cpp` et `.h`, `scene_shader_forward_clustered.cpp`, `scene_forward_clustered.glsl`, `shader_compiler.cpp`, `ffx_fsr2_callbacks_glsl.h`.

**Point de départ : « élevé » ≈ 19,3 ms, but 16,7 ms, soit 2,6 ms à trouver.** Les points 1 à 5 visent ensemble 2 à 4 ms si les estimations tiennent.

## Trois corrections à la lecture actuelle

1. **La passe de mouvement n'est pas une passe en plus : c'est la passe couleur des objets animés.** Le moteur retire ces objets de la passe opaque (`color_pass_inclusion_mask`). Seul le shader de sommet y tourne deux fois (`#ifdef MOTION_VECTORS`). En sortir l'herbe ne rend donc pas 4,95 ms : ses pixels et un calcul de sommet passent dans la passe opaque. Le relevé le montre : sans l'herbe, la passe opaque monte de 3,4 à 4,7 ms (elle découvre du sol).
2. **« C'est l'herbe, presque seule » est inexact.** La coupe `herbe` cache tout le nœud `_cover` (`landscape/bench.gd`). Il contient aussi litière, brindilles, cailloux et laisses, que `undergrowth.gd` y ajoute par `add_bed`, plus les arbres et les fougères.
3. **Figer l'herbe lointaine se verrait.** La règle « moins d'un quart de pixel » ne tient pas aux portées actuelles. Calcul à la main, champ de 58°, vent courant (`wind_force` = 1), pointe d'un brin de 30 cm : environ 10 cm de balancement, soit 3 pixels à 30 m et 0,6 pixel à 165 m. Une variante sans vent est à écarter ; le point 5 garde le vent.

## Constats, du plus gros gain au plus petit

### 1. Le sol est ombré sous l'herbe dans la prépasse, puis recouvert

**Mécanisme confirmé dans le code. Ordre actuel « sol d'abord » plausible. Gain : 0,7 à 1,3 ms (confiance moyenne).**

- **Où** : `landscape/ground.gd:310-318` (`_material`) ne pose aucun `render_priority`. Aucune matière opaque du paysage n'en a.
- **Ce qui se passe** : la prépasse écrit aussi normale et rugosité, donc elle exécute presque tout `terrain.gdshader` (parallaxe, hexagones). Le moteur trie les objets opaques par priorité, puis shader, matière et maillage, et **pas de l'avant vers l'arrière**. Le shader du sol est chargé avant celui de l'herbe (`_stage_ground` précède `_stage_cover`), donc le sol passe probablement en premier. Chaque pixel de sol ensuite caché par un brin, un tronc ou une pierre a été payé pour rien.
- **Indice** : le sol coûte plus cher en prépasse (2,7 ms, sans éclairage) qu'en couleur (2,5 ms, avec éclairage, sur les seuls pixels visibles).
- **Remède** : `render_priority = 2` sur `near_material` et `far_material`, `1` sur les matières de `solid.gdshader`. Le sol passe en dernier et le test de profondeur précoce rejette ses pixels cachés. C'est permis car `terrain.gdshader` n'a ni `discard`, ni `ALPHA`, ni `DEPTH`.
- **Piège** : la priorité est rangée sur 8 bits non signés. Une valeur négative passerait donc après tout le reste ; n'utiliser que des valeurs positives.
- **Preuve moteur** : `sort.priority` occupe les bits de poids fort de `sort_key2`, et `RENDER_LIST_OPAQUE.sort_by_key()` sert à la prépasse comme à la couleur. La documentation de `Material.render_priority` ne décrit pas cet effet : à revérifier à chaque montée de version.
- **Risque pour l'image** : nul, hors égalité exacte de profondeur entre deux surfaces.

### 2. La moitié des touffes envoyées sont écrasées par le shader

**Confirmé dans le code. Gain : 0,3 à 0,8 ms (confiance moyenne).**

- **Où** : `landscape/cover.gd:438-447` (`_settle`) et `:72` (`BASES`).
- **Ce qui se passe** : le rang de tirage est choisi sur la couverture maximale de **la tuile entière**. La couverture de chaque quart est pourtant calculée ligne 447, mais elle ne sert qu'à cacher les quarts vides. De plus il n'y a que quatre rangs (25, 50, 75, 100 %) et une marge de 0,1 : un quart couvert à 2 % envoie 25 % de ses touffes.
- **Coût** : `perf.md` compte 1,2 M de triangles affichés sur 2,8 M envoyés par passe. Une touffe écrasée paie quand même ses sommets en prépasse, deux fois en mouvement, et dans les cascades pour les familles à ombre. Alléger le sommet ne rapportait rien (`a1d5362`, `bbde11d`) : c'est le nombre envoyé qu'il faut baisser.
- **Remède, étape A** : calculer `rank` dans la boucle des quarts, avec la couverture du quart, et ajouter des rangs (5, 12, 25, 37, 50, 62, 75, 87, 100 %). `_lists` range déjà ses listes par rang et par quart.
- **À ne pas manquer** : le préfixe de densité (`visible_instance_count`, profil « élevé » à 0,85) se compte dans la liste de base du rang. Changer de rang déplacerait quelques touffes à la coupure. Pour garder exactement les mêmes, conserver la base de la tuile d'aujourd'hui, ou couper sur l'indice d'origine. Rejouer `lists_check.gd`.
- **Remède, étape B, si A ne suffit pas** : tri exact par touffe sur la carte graphique, avec `RenderingServer.multimesh_allocate_data(…, use_indirect = true)` et `multimesh_get_command_buffer_rd_rid` (présents en 4.8). Il remplace le tri par fil `503acc6`, annulé pour une erreur `meta 'tile'` et non pour son principe.
- **Risque pour l'image** : nul si la densité est traitée comme ci-dessus ; le shader garde son test final. Surveiller la mémoire des listes et la marge de crue.

### 3. Trois prises d'hexagone toujours lues, dans les deux passes du sol

**Confirmé dans le code. Gain : 0,4 à 0,9 ms (confiance moyenne).**

- **Où** : `landscape/shaders/tiling.gdshaderinc:74-79` (`hex_skin`), appelé par `terrain.gdshader` et `solid.gdshader`.
- **Ce qui se passe** : chaque matière lit trois prises de deux textures en anisotrope, soit six lectures par vue, même quand une prise a déjà perdu. `height_mix` ne garde que ce qui est à moins de 0,16 du plus haut. Le même défaut existe dans `sample_flat` pour ses deux échelles.
- **Pourquoi c'est la bonne réponse au « sol payé deux fois »** : la normale et la rugosité dépendent de presque toutes ces lectures. Le compilateur ne peut donc pas les retirer de la prépasse, et tout ce qu'on enlève compte double.
- **Remède** : lire d'abord la prise de plus fort poids. Sauter la prise `i` si `poids_i + 0,6 <= hauteur_max_lue * 0,6 + son poids - 0,16`. C'est la borne déjà employée entre matières par `1b18ef6` (− 0,8 ms mesuré). Avec une hauteur moyenne de 0,5, elle joue sur environ un pixel sur deux (calcul à la main).
- **Risque pour l'image** : quasi nul, mais pas « au bit près ». Le terme `w * 0.001` de `height_mix` laisse à la prise perdante moins de 0,2 % du mélange, sous un niveau sur 255. Renormaliser et comparer une paire à temps figé.

### 4. Litière, brindilles, cailloux et laisses passent pour des objets animés

**Confirmé dans le code. Gain : 0,3 à 0,6 ms (confiance moyenne).**

- **Où** : `landscape/shaders/prop.gdshader:62` et `:113` (`TIME` au sommet), `:203` (`discard`), `surface_light.gdshaderinc:7` (`TIME` dans `light()`).
- **Règle du moteur** : `is_animated() = (TIME au pixel et discard) ou (TIME au sommet et VERTEX écrit)`. Elle se décide **à la compilation du shader**, pas selon les uniformes. `light()` compte comme du pixel.
- **Ce qui se passe** : `TIME` ne sert qu'aux insectes (`niche == 4`) et aux plantes à `sway > 0`. Mais toutes les familles partagent ce shader. Des objets immobiles paient donc deux fois un sommet lourd (`drawn_height` lit trois fois la carte des hauteurs, plus les bruits de couverture).
- **Volume** : au point `depart` de `count-b.txt`, laisses, litière, cailloux et brindilles font 1,36 M de triangles sur 5,63 M de la vue.
- **Remède** : deux shaders tirés d'un corps commun (`.gdshaderinc` et `#define`).
  - **Immobile** : aucun `TIME` au sommet, et `discard` seulement dans la variante des feuilles mortes (`kind == 3`).
  - **Feuilles mortes** : elles gardent `discard`, donc `light()` ne doit pas y lire `TIME` directement. Passer l'heure des nuages par un paramètre global (voir point 5).
  - **Mobile** : insectes et plantes qui balancent, shader actuel.
- **Risque pour l'image** : nul. Pour un objet immobile, FSR 2 reconstruit le même vecteur depuis la profondeur (`DERIVE_INVALID_MOTION_VECTORS`), comme il le fait déjà pour le sol.

### 5. Herbe : `discard` partout, et double calcul du sommet au loin

**Confirmé dans le code. Gain : 0,2 à 0,6 ms (confiance faible à moyenne).**

- **Où** : `landscape/shaders/grass.gdshader:77` (`TIME` au sommet), `:121-124` (`discard` et `TIME`), `leaf_light.gdshaderinc:10` (`TIME` dans `light()`).
- **Défaut a, `discard`** : l'effacement devant l'objectif ne concerne que les brins à moins de 2,7 m environ (`_lens_fade`, avec `clear` borné à 0,8). Le `discard` est pourtant compilé pour toutes les familles, y compris `shade` et les doubles d'ombre, qui ne passent jamais devant l'objectif. Il gêne l'écriture précoce de la profondeur en prépasse et dans les cascades.
- **Défaut b, double sommet** : **retirer `TIME` du sommet, comme le propose `perf.md`, ne suffirait pas.** Le `TIME` du pixel et le `discard` gardent à eux seuls l'herbe dans la passe de mouvement. Il faut lever les deux conditions.
- **Remède a** : variante sans `discard` pour `shade`, `reeds ombre`, et pour `mid`, `far`, `sweep` quand `bed.lead` est faux. Choix dans `_apply`. Image identique.
- **Remède b, vent gardé** : pour `far` et `sweep` seulement, lire l'heure dans un paramètre global `wx_time` au lieu de `TIME`. Le brin bouge pareil, le moteur ne le classe plus comme animé, et son sommet n'est calculé qu'une fois.
  - `wx_time` s'accumule à chaque image avec le `delta` de `_process`, et reprend à zéro comme `rendering/limits/time/time_rollover_secs`. Un écart d'une ou deux images avec `TIME` ne se voit pas au relais entre familles.
  - Les familles proches (`micro`, `near`, `mid`) gardent `TIME` : lu dans un paramètre global, le vent y aurait un vecteur de mouvement nul, donc un risque de traînées.
- **Risque de traînées avec FSR 2 (remède b)** : le vecteur ignoré vaut, au pire, environ 0,1 pixel par image à 30 m et 0,08 à 46 m par vent courant ; près de trois fois plus en tempête. `sweep` (dès 46 m) est le candidat sûr. `far` (dès 20 m) n'est à garder que si la paire en mouvement, par grand vent, est indiscernable.
- **Limite** : `far` et `sweep` ne font que 0,74 M de triangles sur 5,63 M. Le remède b vaut sans doute 0,1 à 0,3 ms, loin des 2 ms espérées. Le gros du coût de l'herbe se prend au point 2.

### 6. Doubles d'ombre des fougères et des roseaux

**Confirmé dans le code. Gain : 0,1 à 0,2 ms (confiance moyenne).**

- **Où** : `landscape/cover.gd:159` (`_shadow_double`) et `:438-440`.
- **Ce qui se passe** : au point `depart`, fougères 0,26 M et roseaux 0,14 M de triangles, sur 2,29 M dans les cascades. Avant les quarts, un comptage donnait 26 à 32 % de touffes utiles pour l'ombre des roseaux.
- **Remède** : celui du point 2 s'applique tel quel, car les doubles partagent `lists` et `COVERED[bed.of]`. Rien d'autre à écrire.
- **Plafond** : toute la passe d'ombre vaut 1,1 ms, dont 0,7 ms pour le couvert. Le moteur 4.8 n'a pas de cache d'ombre pour le soleil.
- **Déjà fait** : la règle d'eau des doubles (`bed.of == "reeds"`) est corrigée dans l'arbre de travail.
- **Risque pour l'image** : nul.

### 7. Processeur : travail refait à chaque image sans rien changer

**Confirmé dans le code. Gain : 0,2 à 0,4 ms de scripts au total (confiance moyenne), sans effet sur la moyenne tant que la carte limite.**

| Où | Ce qui est refait | Remède |
|---|---|---|
| `snow/neves.gd:52-70` | `_process` rebâtit et trie 49 cases avec une fonction GDScript, à chaque image, même quand tous les pavés sont posés | trier une fois dans une constante ; ne chercher que si la case du joueur change ou s'il manque un pavé |
| `landscape/cover.gd:274-278` | trois `set_shader_parameter` par matière de `living`, à chaque image ; chaque matière renvoie alors tout son bloc d'uniformes | `focus` en paramètre global (un seul envoi) ; `clear` et `lens` seulement s'ils changent |
| `shore/landscape_stage.gd:116`, appelé par `shore_stage.gd:813` | distance à **tous** les arbres, pour un simple test « moins de 2,4 m » | ranger les troncs par case, comme `_cases` et `_crowns` le font déjà |
| `landscape/landscape_proof.gd:470-485` | neuf paramètres du ciel relus et recopiés dans l'eau | n'écrire que si la valeur change |

Les corps (`creature.gd`, `rig.gd`) ne cachent pas de travail inutile évident : régime allégé, corps cachés et rayon réutilisé sont en place. Le reste du coût est la pose elle-même, dont le déport en Rust est en cours.

## Le sol payé deux fois : ce qui est possible et ce qui ne l'est pas

- **Supprimer le second calcul est impossible en 4.8 à image identique.** La prépasse avec normale et rugosité est exigée par SDFGI, SSAO et les ombres de contact.
- **Un shader ne sait pas qu'il est dans la prépasse.** `IN_SHADOW_PASS` y est faux et il n'existe pas d'équivalent.
- **Relire le tampon `hint_normal_roughness_texture` ne marche pas** : ce shader quitterait les objets opaques pour la passe transparente (`uses_alpha_pass`). Le tampon est aussi trop peu précis pour l'éclairage.
- **Une normale simplifiée en prépasse** changerait SSAO et la lumière rebondie : exclu par la décision 88.
- **Restent deux leviers** : ombrer moins de pixels en prépasse (point 1) et lire moins par pixel dans les deux passes (point 3).

## Examiné et écarté

- **Ondes de l'eau et neige hors saison** : déjà endormies (`trail.gd`, `_calm` ; `snow.gd`, `_sleep`).
- **Ciel** : cuit, refait seulement quand le soleil bouge.
- **Maillages d'herbe** : déjà indexés, sans sommet en double.
- **Effets d'écran** : aucun au-dessus de 0,45 ms hors FSR 2.
- **Occlusion** : la prépasse fait déjà ce travail, et la vallée est ouverte.

## Actions, dans l'ordre

Un lot par ligne, avec paire d'images regardée et `scripts/tour.sh` sans erreur.

| # | Action | Propriétaire | Effort | Gain estimé |
|---|---|---|---|---|
| 1 | `render_priority` 2 sur le sol, 1 sur les roches (point 1) | `dir-monde` | quelques lignes | 0,7 à 1,3 ms |
| 2 | Rang de tirage par quart et rangs plus fins, densité préservée (points 2 et 6) | `dir-jeu` (`cover.gd`) | moyen | 0,4 à 1,0 ms |
| 3 | Prises d'hexagone perdantes non lues (point 3) | `dir-monde` | petit | 0,4 à 0,9 ms |
| 4 | `prop.gdshader` coupé en immobile et mobile (point 4) | `dir-monde` | moyen | 0,3 à 0,6 ms |
| 5 | Variante d'herbe sans `discard` (point 5a) : shader, puis choix par famille | `dir-monde`, puis `dir-jeu` | petit | 0,1 à 0,3 ms |
| 6 | `wx_time` pour `sweep`, puis `far` si la paire par grand vent passe (point 5b) | `dir-monde`, puis `dir-jeu` | petit | 0,1 à 0,3 ms |
| 7 | Névés, distance aux arbres, uniformes répétés (point 7) | `dir-jeu` ; `dir-monde` pour `landscape_proof.gd` et `neves.gd` | petit | 0,2 à 0,4 ms de scripts |
| 8 | Tri exact des touffes sur la carte graphique, seulement si 1 à 6 ne suffisent pas (point 2, étape B) | `dir-jeu` | gros | à estimer après le lot 2 |

**État au 23/12, 3 h (`dir-monde`).** 1 : fait, `bad8e79`, prépasse − 1,4 ms. 3 : le remède du point 3 (lire une prise, puis décider de la suivante) perd 0,37 ms en opaque ; remplacé par « normales des seules matières gagnantes », − 0,5 ms de prépasse, fait : prépasse de 4,70 à 4,16 ms, opaque inchangé (3,43 ms), cinq paires d'images indiscernables (`out/essaim/dir-monde/hexagones/images/`). 4 : fait, `e1124f4`. 5 et 6 : shaders en patch (`out/essaim/dir-monde/herbe/B-…`), à brancher dans `cover.gd` ; de près, l'horloge globale émiette les brins. 2, 7 et 8 : non traités par `dir-monde`.

`dir-creatures` : aucune action nouvelle ; finir le déport de la pose en Rust.

Pour la mesure, relever les lots 1 et 3 avec `--passes` : le lot 1 doit baisser la seule prépasse, le lot 3 la prépasse et la passe opaque. Si la prépasse ne bouge pas au lot 1, le sol passait déjà après l'herbe et le lot peut être retiré.

## Sources

- Code du moteur : https://github.com/godotengine/godot/tree/4.8-stable (`servers/rendering/renderer_rd/forward_clustered/`, `servers/rendering/shader_compiler.cpp`, `thirdparty/amd-fsr2/shaders/`).
- Documentation des classes `Material` et `RenderingServer` de la même étiquette (`doc/classes/`).
- Relevés du projet : `docs/studio/perf.md`, `out/studio/bench/socle-586ee1f.log`, `out/essaim/dir-jeu/herbe/count-b.txt`, `out/essaim/dir-monde/optim88/count3.log`.
