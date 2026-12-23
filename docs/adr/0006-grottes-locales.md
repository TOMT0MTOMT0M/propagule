# 0006 — Grottes locales : des volumes posés sur le champ de hauteur

**Statut :** proposé (23/12/2026). Complète l'[ADR 0005](0005-monde-continu.md) pour le lot 7 bis de la spec 017. Rien n'est essayé. **[M]** mesuré, **[C]** calculé, **[S]** supposé.

## Contexte

L'outil unique proposé par la [recherche](../references/grottes-et-merveilles.md) (champ de distance en entiers, surface nets, éclairage précalculé) est **retenu, avec trois obstacles qu'elle ne voit pas** :

- le corps et les pattes cherchent le sol **depuis 100 m au-dessus** (`feet.rs:155`, `creature.gd:731`) : sous terre, ils trouveraient le toit ;
- la caméra est toujours remontée au-dessus du terrain (`shore_camera.gd:779`) ;
- les règles de la rive sont planes (`shore.rs:5-6`) : une bête en surface toucherait un joueur dix mètres dessous.

## Décisions

### 1. Géométrie et déterminisme

- **Champ** neuf, en `i32` millimètres, dans `core_sim::planet::cave`. Celui de `creature_mesh` ne sert pas : flottant, fait d'os et de muscles (`field.rs:23-129`).
- **Maillage** : `fast-surface-nets` 0.2.1 (MIT ou Apache-2.0), **déjà dans le dépôt** (`creature_mesh/Cargo.toml:10`). Une petite crate interne, `world_mesh`, garde `core_sim` en entiers.
- Pas de 0,375 m, sur les points du sol. Cristaux et stalactites : maillages posés sur des points donnés par Rust.
- `grotte = f(graine du monde, version du générateur, identifiant)`. La carte à 48 m garde type, place, cap et rayon (96 m au plus). Le maillage, en flottants, ne décide de rien.

Écartés : godot_voxel (dépendance) ; champs sur carte graphique (illisibles par les règles).

### 2. Règles et collisions

La hauteur unique reste vraie dehors. Une grotte ajoute des **travées** : par colonne de 0,375 m, les vides (sol, plafond) tirés du champ.

- `floor_under(x, z, y)` et `ceiling_over(x, z, y)` lisent la travée qui contient `y`, sinon le terrain. Les rayons du corps, des pattes et de la caméra partent sous ce plafond.
- **Parois** : distance et direction lues dans le champ, pour les trois disques qui arrêtent déjà le corps (`obstacle_walk.gd`).
- `Senses` reçoit l'identifiant de la grotte : deux corps de lieux différents ne se touchent ni ne se voient, sauf à une bouche.
- Godot garde un `ConcavePolygonShape3D` par bloc, pour les rayons seulement.

### 3. Entrée

- **Bouche dans un affleurement**, qui fait partie du champ et s'enfonce d'un mètre sous le sol ; éboulis sur le joint.
- **Trou** : la dalle de 48 m reçoit un maillage **sans ces cases**, comme son double d'ombre. Pas de `discard` : avec le `TIME` du shader (`terrain.gdshader:553`), il mettrait ce sol dans la passe de mouvement (`revue-pipeline-2312.md:56`). Collision : [`NaN`](https://docs.godotengine.org/en/stable/classes/class_heightmapshape3d.html) aux mêmes sommets.
- **Herbe et arbres** : masque d'emprise existant (`cover.gd:339`) ; ailleurs, 3 m de roche au moins.
- **Anneaux** : grotte prête à 300 m, sous la portée fine de 384 m ; au-delà, l'affleurement seul.
- **Recentrage** : nœud à origine locale, déplacé avec l'ancre.

### 4. Lumière

**Le ciel traverse la roche : oui, d'après le code.** Ambiante et reflets viennent du ciel sans test de visibilité (`landscape_proof.gd:641-642`). Seul SDFGI les corrige, et il est coupé en « bas », en « moyen » (`:53-54`) et la nuit (`day_light.gd:146-157`).

**Le soleil : sans doute arrêté de jour, pas toujours.** Le terrain projette son ombre jusqu'à 190 m en « élevé ». Mais une paroi tournée vers l'intérieur n'en projette pas ([documentation](https://docs.godotengine.org/en/stable/classes/class_geometryinstance3d.html)), et par nuit voilée l'opacité des ombres tombe à 0,3 (`day_light.gd:18, 90`) : la lune passe.

**Essai qui le prouve** : boîte fermée de 4 m sous 6 m de terrain, sphère grise, caméra dedans ; midi, nuit claire, nuit voilée ; « moyen » et « élevé » ; chaque source éteinte à son tour. L'écart de luminance est la fuite.

**Retenu** : **ciel visible** et **lueur reçue**, calculés en Rust par sommet.

- Roche : `ambient_light_disabled`, ambiante refaite avec ces valeurs, soleil multiplié par le ciel visible dans `light()`, ombre double face.
- Créature : après le coude, ambiante générale baissée et soleil retiré par masque de lumière.
- Puits et lucarnes : vrai soleil. SDFGI n'est pas requis.

### 5. Caméra

Garder le resserrement du gîte (`_tuck_in`, `_keep_off`), qui repose sur `open_along` (`den_room.gd:96`), lu ici dans le champ. Couloir de 6 m et 4 gabarits du corps au moins [S].

### 6. Coût

| Poste | Valeur | Nature |
|---|---|---|
| Chaîne des corps, 43 000 à 56 000 triangles | 171 à 348 ms | [M] `creature-mesh.md:13-17` |
| Tube de 60 m, 28 000 triangles | 0,2 s sur un fil | [C], à 0,3 µs par point [S] |
| Salle de 100 × 60 × 30 m, 380 000 triangles | 2,6 s sur un fil | idem |
| Mémoire vidéo par grotte | 1 à 13 Mo, + 11 par matière neuve | [C] |
| Image à la bouche | + 1 à 2 ms | [S] |
| Image au fond, dehors masqué (− 8,7 ms, somme de `perf.md:58`) | 10 à 12 ms contre 15,1 | [C], roche à 4 à 6 ms [S] |

### 7. Premier essai

La boîte du § 4, puis un tube sur la rive actuelle, derrière `--cave=tube` : 60 m, un coude, deux bouches, une lucarne.
| Réussite, « élevé » et « moyen » | Seuil |
|---|---|
| Vingt traversées au pilote, petit et grand corps | aucune chute ni remontée, œil jamais dans la roche |
| Travées contre rayons, 10 000 points | 10 cm d'écart au plus |
| Fond du coude, soleil ou lune allumés puis éteints | même image, au bruit près |
| Pose de la grotte | aucune image de plus de 33,3 ms |
| Debug et release | champ et travées identiques |
| `juge` sur la bouche | aucune couture vue |

**On renonce** après cinq essais. Couture visible : bouches en paroi rocheuse seulement. Caméra ou corps en échec : **failles ouvertes en haut**, en champ de hauteur, avec lueurs et cristaux posés.

## Conséquences et révision

Pluie, neige, brume et son doivent aussi savoir qu'on est dedans. Rouvrir si la boîte contredit le § 4, si le tube échoue, ou si Tom veut creuser.
