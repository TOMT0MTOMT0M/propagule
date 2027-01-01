# Le pont Rust, classe par classe

État au 22/12/2026. Lu dans `crates/godot_bridge/src/*.rs`. Le pont convertit et transporte : les règles sont dans les autres crates.

Pour demander un accès ou signaler un manque : [docs/studio/pont.md](../studio/pont.md). Pour reconstruire la DLL : [verifier-et-lancer.md](verifier-et-lancer.md).

## Classes

| Classe Godot | Fichier | Rôle |
|---|---|---|
| `PropaguleBridge` | `lib.rs` (avec `solo.rs`, `presenter.rs`) | la partie de la cellule : serveur local et bots |
| `CreatureBody` | `creature.rs` (avec `walker.rs`, `aloft.rs`) | un corps : recette, os, capacités, peau, mouvement |
| `ShoreSim` | `shore.rs` | les règles de la rive (« la première nuit ») |
| `DealSim` | `deal.rs` | la Donne : tirage par partie et par jour |
| `TrameSim` | `trame.rs` | l'éditeur de créature (la Trame) |
| `FaunaSim` | `fauna.rs` | chasseurs et espèces tirés d'une graine |
| `VeilSolver` | `veil_cloth.rs` | la toile d'une aile, image par image (pas encore dans la DLL) |

Toutes sont des `RefCounted`. Il n'y en a pas d'autre.

## Ce qui est dans la DLL du jeu

La DLL en place (`godot/addons/propagule/bin/godot_bridge.dll`) a été posée le 22/12 à 14 h 59 depuis `out/verif/tree`, construite sur le commit `eec4624` (`VERIFY: PASS`). Elle contient tout ce que cette page décrit, P18 et P19 compris. Le tableau des demandes ([pont.md du studio](../studio/pont.md)) dit ce qui attend la prochaine pose.

**Pas encore dedans** (attend la prochaine reconstruction) :

| Quoi | Commit |
|---|---|
| `TrameSim.spare` | `898d1ee` |
| `TrameSim.lines_ranked`, clés `tail` et `tail_set`, `ranks` de `compose` | `b95a4b8` |
| `VeilSolver` (P22) | à commiter |
| `ShoreSim.stock`, `ShoreSim.water_shift`, `ShoreSim.herd_passing` | `898d1ee` |
| `TrameSim.sizes`, clé `cell` due par `price` et `upkeep`, `mouth_most` et `head` de `compose`, `smile` des peaux | branche `allure/crane` (spec 047) |
| Règles : prix de la Trame revus, étoffe restante en réserves, événements de la Donne sur la rive | `5f44470` (`core_sim`) |

Un script qui appelle une de ces fonctions doit d'abord tester sa présence : `ClassDB.class_has_method("ShoreSim", "stock")`.

## Conventions communes

| Sujet | Règle |
|---|---|
| Longueurs | mètres. Exception : la cellule est en **micromètres** |
| Angles | radians |
| Temps | secondes |
| Repère du corps | Y vers le haut, Z vers l'avant, pieds à `y = 0` |
| Repère de la rive | `Vector2(x, z)` au sol |
| Graines | `int` de Godot, 64 bits de bout en bout. Une graine peut s'afficher négative. Jamais de `float` |
| Recettes | `PackedByteArray`, à transporter sans les lire |
| Entrée mal formée | dictionnaire, tableau ou `PackedByteArray` vide ; `false` ; `-1` ou `0`. Le détail est donné par fonction |

« static » veut dire : s'appelle sur la classe, sans instance (`ShoreSim.speed_bounds(...)`).

---

## `PropaguleBridge` (la cellule)

Positions en micromètres. `heading` en radians, de +X vers +Y (sens des aiguilles d'une montre à l'écran).

### Constantes

`EVENT_BORN` 0, `EVENT_ATE` 1, `EVENT_TIER_UP` 2, `EVENT_TOUCHED` 3, `EVENT_DIED` 4, `EVENT_GRAZED` 5, `EVENT_DIVIDED` 6, `EVENT_DRAFTS` 7, `EVENT_DRAFTED` 8, `EVENT_REFUSED` 9, `KIND_PREY` 4.

### Ouvrir une partie et avancer

| Fonction | Effet |
|---|---|
| `bridge_version() -> String` | version de la crate |
| `start_solo(seed: int)` | partie locale avec 3 lignées rivales, sans les règles de la spec 009 |
| `start_solo_with_bot(seed: int)` | une seule rivale |
| `start_solo_with_rivals(seed: int, rivals: int)` | 0 à 11 rivales (ramené dans ces bornes) |
| `start_game(options: Dictionary)` | **la partie du jeu** (spec 009 allumée) |
| `tick(delta: float)` | avance, 1/3 s au plus par appel |

Clés de `start_game`, toutes facultatives. Une valeur d'un autre type est remplacée par le défaut.

| Clé | Sens | Défaut |
|---|---|---|
| `seed` | graine | 1 |
| `rivals` | 0 à 11 | 3 |
| `site` | 1 à 9 ; 0 neutre | 0 |
| `recipe`, `tier` | reprendre une lignée (`PackedByteArray`, `int` 0 à 5). Ignorés si le palier est sous 3 ou la recette invalide | aucune |

### Commandes

| Fonction | Effet |
|---|---|
| `send_move(direction: Vector2)` | direction voulue, longueur ramenée à 1 au plus ; reste valable |
| `send_burst(active: bool)` | effort tenu ou relâché ; peut être appelé à chaque image |
| `send_divide()` | diviser ; refusé (`EVENT_REFUSED`) si `drafts_ready` vaut 0 |
| `send_choose(index: int)` | garder l'ébauche de ce rang |

Sans partie, les commandes sont ignorées.

### Lire la partie

**`player() -> Dictionary`** (vide sans partie) :

| Clé | Type, unité |
|---|---|
| `id` | int ; 0 entre la mort et la renaissance |
| `pos`, `heading`, `radius` | Vector2 µm, rad, µm |
| `tier`, `lineage_tier` | int, palier du corps et de la lignée |
| `energy`, `progress`, `gut` | 0 à 1 |
| `protected`, `protected_left` | bool, s |
| `streak`, `appetite` | int, bool |
| `bursting`, `burst_left`, `burst_wait` | bool, s, s |
| `drafts_ready`, `drafts_open` | int |
| `winded`, `chase` | 0 à 1 (essoufflement de poursuite) |

**`cells() -> Array[Dictionary]`** : toutes les cellules visibles, joueur compris. Vide sans partie.

| Clé | Type, unité |
|---|---|
| `id`, `species` | int |
| `owner` | int : joueur ou bot, 0 sans maître |
| `pos`, `heading`, `radius` | Vector2 µm, rad, µm |
| `recipe` | PackedByteArray |
| `threat` | bool : assez grande pour manger le joueur |
| `edible` | bool : assez petite pour être mangée |
| `refusal` | int : 0 mangeable ou disparue, 1 trop grosse, 2 trop petite, 3 même lignée, 4 protégée à la naissance |

Le protocole ne dit pas qu'une cellule est une sœur : `threat` ou `edible` peuvent être vrais pour elle. À l'appelant de l'écarter (voir `EVENT_DIVIDED`).

| Fonction | Rend | En cas d'absence |
|---|---|---|
| `food() -> PackedVector2Array` | positions de la nourriture (µm) | vide |
| `food_kinds() -> PackedByteArray` | sorte 0 à 3, même ordre que `food()` | vide |
| `events() -> Array[Dictionary]` | événements depuis le dernier appel (256 gardés au plus) | vide |
| `drafts() -> Array[Dictionary]` | `kind` (organite), `recipe` | vide |
| `phase_complete() -> bool` | le palier voulu est transmis | false |
| `surplus() -> bool` | le joueur porte un surcroît | false |
| `temperament(species: int) -> int` | 0 ordinaire, 1 craintive, 2 opportuniste, 3 embusquée, 4 grégaire | 0 |
| `touch_loss() -> float` | part de réserve perdue au contact d'une chasseuse | 0 hors `start_game` |
| `force_tier(tier: int)` | change le palier, pour les captures (local) | ignoré |
| `debug_state_hash() -> int` | empreinte de l'état, pour les tests | 0 |

Clés des événements. Tous ont `type`.

| `type` | Autres clés |
|---|---|
| `EVENT_BORN` | `id`, `sister` (bool), `pos` |
| `EVENT_ATE` | `id`, `kind` (0 à 3 nourriture, 4 proie), `value`, `gained`, `streak`, `pos` |
| `EVENT_TIER_UP` | `tier`, `pos` |
| `EVENT_TOUCHED` | `id`, `species`, `pos` |
| `EVENT_DIED` | `id`, `species`, `lost`, `pos` |
| `EVENT_GRAZED` | `id`, `gained`, `pos` |
| `EVENT_DIVIDED` | `id` (la sœur), `tier`, `pos` |
| `EVENT_DRAFTS` | `count` |
| `EVENT_DRAFTED` | `kind` |
| `EVENT_REFUSED` | `reason` : 0 joueur inconnu, 1 hors bornes, 2 trop vite, 3 pas prêt |

### Bilan et lignée

| Fonction | Clés | Vide si |
|---|---|---|
| `report()` | `seconds`, `food` (PackedInt32Array, grains par sorte), `prey`, `divisions`, `organelles` (PackedInt32Array), `deaths`, `lost` (paliers), `touched`, `grazed` | sans partie |
| `ranking() -> Array` | `owner`, `points` (sur 100) | sans partie |
| `lineage()` | `recipe`, `tier` | sans partie |
| `experience()` | `meals`, `prey`, `grazed`, `touched`, `famine` (s) ; à lire avant `send_divide` | sans partie |
| **`cell_life()`** | `tier`, `surplus` (bool), `reserves` (% du plein), `grain_matter`, `prey_matter`, `retort` (bool), `ember` (bool), `fled`, `sought`, `charged` | sans partie |

`cell_life()` sert à `TrameSim.budget` et `TrameSim.leanings`. **À lire avant de fermer la partie de la cellule.**

`report`, `ranking`, `lineage`, `experience`, `surplus`, `temperament` et `cell_life` lisent le monde local, sans passer par le protocole : solo seulement.

### Dessiner une cellule

| Fonction | Rend | Recette invalide |
|---|---|---|
| `cell_outline(recipe, points: int) -> PackedVector2Array` | contour dans le cercle de rayon 1, depuis l'avant ; `points` ramené entre 3 et 4096 | vide |
| `cell_organelles(recipe) -> Array` | `kind` (0 battant, 1 cornue, 2 grenier, 3 braise), `pos`, `size` (rayon 1), `angle` (rad) | vide |
| `cell_traits(recipe, radius: float) -> Dictionary` | `thrust`, `digestion`, `reserve`, `mass`, `upkeep` (entiers des règles), `burst` (s). `radius` en µm, ramené entre 1 et 1000 | vide |

---

## `CreatureBody` (le corps)

Une instance par corps : `load`, puis `grow_skin`, puis `take_skin`.

### Recettes (static)

| Fonction | Rend | Entrée invalide |
|---|---|---|
| `sample(which: int) -> PackedByteArray` | 0 quadrupède, 1 bipède, 2 six pattes, 3 éventail (vole), 4 dalle, 5 échasses, 6 chapelet | vide |
| `heir(cell: PackedByteArray) -> PackedByteArray` | corps hérité d'une cellule | cellule invalide : corps de la cellule de départ |
| `heir_family(cell) -> int` | 0 éventail, 1 dalle, 2 échasses, 3 chapelet | 0 |
| `heir_size(family: int) -> float` | taille de ce plan chez une héritière, pour l'échelle de sa peau ; écrite dans `families::HEIR_SIZES`, nulle part ailleurs | 1,0 et une erreur au journal |
| `hunter()`, `ambusher()`, `plunger()` | la Coureuse, l'Affût, l'Aplomb fixes | vide |
| `litter(recipe, habits: Dictionary, seed: int) -> Array` | trois petits ; bloque de 0,1 à 1 s, pour les essais seulement | tableau vide |
| `lay_litter(recipe, habits: Dictionary, seed: int)`, puis `litter_ready() -> Variant` | la même portée, calculée sur un fil ; `null` tant qu'elle n'est pas prête | tableau vide |

`habits` : `run`, `swim`, `jump`, `fly` (entiers, voir `ShoreSim.habits`). Par petit : `nature` (0 pattes, 1 palmures, 2 bond, 3 torse, 4 voiles, 5 vessie, 6 lame, 7 griffes, 8 corps affiné), `recipe`, `gain` et `cost`. Chacun des deux : `measure` (0 pointe m/s, 1 durée du sprint s, 2 bond m, 3 nage m/s, 4 sous l'eau m/s, 5 vol battu s, 6 finesse, 7 creuser m/s, 8 frugalité), `before`, `after`, `share` (0,1 = 10 %). Même parent, même graine : même portée.

### Corps

| Fonction | Rend |
|---|---|
| `load(recipe) -> bool` | faux si recette invalide ; l'ancien corps est gardé |
| `bones() -> Dictionary` | un tableau par champ, un parent précède ses enfants (tableaux vides sans corps) |
| `capabilities() -> Dictionary` | vide sans corps |
| `veils() -> Dictionary` | maillage des voiles ; vide s'il n'y en a pas |

**`bones()`** : `parent` (-1 pour la racine), `side` (0 axe, 1 original, -1 miroir), `limb`, `fused` (octets 0 ou 1), `head`, `tail` (PackedVector3Array, m), `radius_head`, `radius_tail` (m), `veil` (0 rien, 1 membrane, 2 plumage, 3 palmure, 4 nageoire).

**`capabilities()`** :

| Clé | Unité |
|---|---|
| `mass` | kg |
| `legs`, `leg_length` | int, m |
| `walk`, `run_from`, `gallop_from`, `cruise`, `sprint` | m/s. `gallop_from` vaut `INF` si le corps ne galope pas |
| `sprint_time` | s ; `INF` sans limite |
| `jump_speed`, `jump_height`, `jump_length` | m/s, m, m |
| `can_fly` | bool |
| `flight` | texte : `None`, `Glide`, `Burst`, `Flap`, `Hover` |
| `flight_limit` | texte : `Nothing`, `NoWings`, `WingLoading`, `Power` |
| `wing_area`, `wing_span` | m², m |
| `stall_speed`, `fly_speed` | m/s |
| `glide_ratio`, `beat`, `flap_time` | rapport, Hz, s (`INF` sans limite) |
| `swim`, `dive` | m/s |
| `swim_mode` | texte : `None`, `Paddle`, `Undulation`, `TailBlade`, `UnderwaterWings`, `Jet` |
| `breath_hold` | s ; `INF` avec des branchies |
| `dig`, `dig_soft`, `climb` | m/s |
| `safe_fall` | m |
| `senses` | dictionnaire ci-dessous |

**`senses`** : `field`, `overlap`, `blind_rear` (rad d'horizon), `eye_height` (m, au repos), `night` (part de la portée de jour), `mouth_reach` (m, devant l'épaule), `bite` (part de la masse du corps), `head_down` (bool), `diet` (0 aucun, 1 brouteur, 2 mêle-tout).

### Peau

| Fonction | Effet |
|---|---|
| `grow_skin(pattern: Dictionary)` | lance le calcul dans un fil ; sans corps, ne fait rien. Clé `draft` vraie (P20, pas encore dans la DLL au 22/12 à 15 h 20) : ébauche rapide (maillage d'aperçu, motif plus gros, mêmes os), jamais gardée en cache ; la prendre avec `take_skin()`, puis rappeler sans `draft` pour le corps complet |
| `skin_ready() -> bool` | le calcul est fini |
| `take_skin() -> Dictionary` | la peau, une seule fois ; **attend** si le calcul n'est pas fini ; vide en cas d'échec |

`pattern` : `feed` (0,037), `kill` (0,0605), `axis` (1, au moins 1), `steps` (3000, ramené entre 0 et 20 000), `seed` (1). Entre parenthèses, les défauts.

**Cache des peaux** : en mémoire, 10 entrées, clé = recette et les cinq valeurs du motif. La plus anciennement rangée sort. Il disparaît à la fermeture du jeu ; rien sur disque. Un échec n'est pas gardé.

**Cache des corps** (P19, dans la DLL depuis le 22/12 à 14 h 59) : sous le cache des peaux, 10 corps sans visage gardés en mémoire, clé = segments de la recette et motif. Deux recettes aux mêmes segments (même corps, autre bouche, autres yeux, autre régime) ne refont ni le maillage, ni les poids, ni le motif : seules les pièces du visage sont reposées (4 à 6 ms mesurés en Rust par `dir-creatures`, contre environ 3 s). Rien ne change côté GDScript : `grow_skin` puis `take_skin`.

Détruire un `CreatureBody` pendant une croissance attend la fin du fil.

**`take_skin()`** :

| Clé | Contenu |
|---|---|
| `vertices`, `normals` | PackedVector3Array |
| `rest` | PackedFloat32Array, x y z par sommet |
| `coat` | PackedFloat32Array, 4 par sommet : motif, dos-ventre, finesse, courbure |
| `bones`, `weights` | 4 par sommet |
| `life` | PackedVector2Array : (souffle, 0) |
| `muscle` | PackedVector2Array : (os dominant, gonflement) |
| `indices` | PackedInt32Array, sens horaire (celui de Godot) |
| `head` | int, os de la tête |
| `eyes` | Array : `bone`, `center`, `out`, `up`, `forward`, `radius` (m) |
| `mouth` | Vector4 : museau, hauteur de la fente, longueur, pente |
| `nostril` | Vector4 : x, y, z, rayon |

**`veils()`** : `vertices`, `normals`, `uv`, `panel` (PackedVector2Array), `bones`, `weights`, `indices`.

**Os de rendu des ailes** (static, `wing_bones.rs`) : deux boucles par sommet de GDScript passées au pont, avec les mêmes nombres au bit près. GDScript calcule en 64 bits et range ses vecteurs en 32 : le Rust garde chaque passage, et `normalized()` divise.

| Fonction | Rend | Entrée incohérente |
|---|---|---|
| `wing_bones(points, bones, weights, heads, tails, rays: Array[PackedInt32Array], firsts, lengths, joints) -> PackedInt32Array` | les os de la peau, quatre par sommet, une fois chaque rayon confié à ses os de rendu : la boucle d'`add_bones` (`veil_rig.gd`) | vide, et une erreur au journal |
| `shader_bones(bones, weights, limit: int) -> Dictionary` | `held` et `pull` (CUSTOM2 et 3 de la peau), un os de rang `limit` ou plus y valant 0 : la boucle de `_surface` (`living_skin.gd`) | tableaux de la longueur du plus court |

`points`, `bones`, `weights` : la peau de `take_skin()`. `heads`, `tails` : tous les os, comme `bones()`. Par rayon : ses os de la racine au bout, son premier os de rendu, sa longueur. `joints` : les rangs où un rayon ploie (`VeilRig.JOINTS`), le dernier étant le bout. `rays` doit être un tableau typé. `shader_bones` s'appelle après `wing_bones`.

### Mouvement

| Fonction | Effet |
|---|---|
| `place_at(position: Vector2, heading: float)` | pose le corps (x, z ; rad autour de +Y, 0 regarde +Z) |
| `shift_to(position: Vector2)` | repousse sans toucher à l'élan |
| `set_water(depth: float)` | eau sous le corps (m) |
| `set_pool(surface: float, bed: float)` | hauteurs de surface et de fond ; permet de flotter et plonger ; `-INF` en surface : pas d'eau |
| `set_draft(depth: float)` | profondeur des pieds d'un corps qui flotte (0,05 m au moins) |
| `steer(climb: float, flap: bool, brake: bool)` | vol et plongée ; `climb` 1 monter, -1 piquer ; gardé jusqu'au prochain appel |
| `set_updraft(rise: float)` | air ascendant (m/s) |
| `set_burden(burden: float)` | gêne du temps en vol, 0 à 1 |
| `bump(keep: float, floor: float)` | choc en vol : part de vitesse gardée, sol à ne pas traverser |
| `drift(flow: Vector2, delta: float)` | courant (m/s) ; `delta` ramené à 0,1 s au plus |
| `jump() -> bool` | faux si le corps ne peut pas sauter. Une pente qui monte plus vite que le saut porte le corps ; il se pose en redescendant |
| `take_fall() -> float` | hauteur de chute du dernier choc (m), une seule fois ; 0 sinon |
| `advance(wish: Vector2, speed: float, floor: float, delta: float) -> Dictionary` | avance ; `delta` ramené entre 0,0001 et 0,1 s ; vide sans corps |

**Retour de `advance`** :

| Clé | Sens |
|---|---|
| `position`, `heading`, `speed`, `turn_rate`, `acceleration` | Vector2 (x, z), rad, m/s, rad/s, m/s² |
| `air` | 0 sol, 1 armement du saut, 2 en l'air |
| `height`, `rise`, `altitude` | m, m/s, m au-dessus du sol ou de l'eau |
| `coil`, `breath`, `lungs` | 0 à 1 |
| `winded`, `swimming`, `flying`, `under` | bool |
| `bank`, `pitch`, `airspeed`, `stall`, `flap`, `beat`, `tuck`, `brake`, `load` | vol porté ; `beat` en tours, `load` portance sur poids. Sous l'eau, `pitch` est l'inclinaison du corps |
| `stumble` | temps restant au sol après une mauvaise arrivée (s) |

---

## `ShoreSim` (la rive)

Godot dit où sont les corps ; `ShoreSim` répond. Pas fixe de 30 par seconde.

### Constantes

Événements : `ATE` 0, `DRANK` 1, `WARNED` 2, `CHARGED` 3, `ESCAPED` 4, `BITTEN` 5, `DUSK` 6, `NIGHT` 7, `SHELTERED` 8, `DIED` 9, `DAWN` 10, `SPARED` 11, `FELL` 12, `SCORCHED` 13, `FOUL` 14, `SICKENED` 15, `CURED` 16, `WASHED` 17, `DUG` 18. Nourriture : `FOOD_EGGS`, `FOOD_CARRION` (après les plantes 0 à 2).

Chasseurs : 0 Coureuse, 1 Affût, 2 Aplomb.

### Commencer

**`begin(place: Dictionary, saved: PackedByteArray) -> bool`** : `saved` = octets de `save()`, ou vide. Faux si la sauvegarde est inutilisable ; une partie neuve commence alors.

| Clé de `place` | Sens | Défaut |
|---|---|---|
| `seed` | graine | 1 |
| `den`, `lair` | Vector2 (x, z, m) : gîte, tanière | zéro |
| `plants`, `kinds` | positions (PackedVector2Array) et sortes 0 à 2 (PackedByteArray) | vide |
| `cold` | rigueur en % (0 à 1000) | 100 |
| `day` | à partir de 1 | 1 |
| `temper` | 0 calme, 1 vive, 2 rude | 1 |
| `walk`, `cruise` | m/s | 0 |
| `safe_fall`, `dig` | m, m/s | 0 |
| `pools` | cachettes de l'Affût (PackedVector2Array) | vide |
| `foul` | eaux croupies (PackedVector3Array : x, z, rayon) | vide |
| `open_sky` | l'Aplomb est affiché | false |
| `mounds` | mottes à creuser | vide |
| `mercy` | première mort encore offerte | false |
| `hardy` | résiste aux maladies | false |

Juste après `begin` (reprise comprise : rien de ceci n'est sauvegardé) :

| Fonction | Effet |
|---|---|
| `set_cast(cast: Dictionary) -> bool` | chasseurs tirés par la Donne ; faux sans partie ou dictionnaire mal formé |
| `set_build(build: Dictionary) -> bool` | corps composé par la Trame ; faux de même |
| `stock(spare: int)` | réserves en plus, % d'une réserve pleine ; partie neuve seulement |

`set_cast`, toutes les clés attendues : `hunters` (comme `DealSim.describe()["hunters"]`), `drawn_ambush`, `drawn_sky` (bool), `ground_bank`, `ground_thicket`, `ground_open`, `ground_height` (PackedVector2Array), `gentle` (bool : accueil ou Calme), `event` (code de `DealSim.day`, -1 si aucun).

`set_build`, toutes les clés attendues : `senses` (forme de `capabilities.senses`, après `TrameSim.sharpen`), `upkeep` (int, faim en plus en %), `nests`, `carrion` (PackedVector2Array).

### Chaque image

1. `look(heading: Vector2, grass: float)` : cap (la longueur ne compte pas, zéro garde le précédent) et hauteur d'herbe (m).
2. `tick(senses: Dictionary, delta: float) -> Dictionary` : avance, rend l'état. Vide sans partie. 10 pas au plus par appel.

| Clé de `senses` | Sens (absente : 0 ou false) |
|---|---|
| `player`, `hunter`, `bank` | Vector2 (x, z, m) ; `bank` : où guetter |
| `speed`, `depth`, `altitude` | m/s, m, m |
| `fall`, `leapt` | chute (m, voir `CreatureBody.take_fall`), bond (bool) |
| `warmth`, `sun` | °C, 0 à 1 |
| `running`, `airborne`, `crouching`, `swimming`, `winded`, `flying` | bool |
| `at_water`, `acting`, `raining`, `cover`, `under`, `hunter_winded` | bool |

**État** (rendu par `tick` et par `state()`) :

| Clé | Sens |
|---|---|
| `hunger`, `thirst`, `heat` | réserves, 0 à 1 |
| `hour`, `night_left` | 0 départ, 1 crépuscule, 2 nuit, 3 aube ; s |
| `mood`, `goal` | chasseuse : 0 rôde, 1 flaire, 2 suit, 3 avertit, 4 charge, 5 renonce ; son but (Vector2) |
| `sheltered`, `resting`, `wet`, `wounded`, `sick`, `unwashed` | bool |
| `drowning`, `stew`, `illness`, `digging` | 0 à 1 (noyade, échauffement, maladie, creusement) |
| `pace` | allure permise, 0 à 1 |
| `over`, `cause` | fini ; -1 aucune, 0 chasseuse, 1 faim, 2 soif, 3 froid, 4 noyade, 5 Affût, 6 Aplomb, 7 chute, 8 chaleur, 9 maladie |
| `pressing`, `fierce`, `mercy` | menaces à la fois ; part de sa pointe que la Coureuse engage ; première mort offerte |
| `beasts` | Affût puis Aplomb : `phase` (0 absent, 1 guette, 2 avertit, 3 frappe, 4 repart), `at`, `height`, `aim`, `from`, `since` (s), `share` (0 à 1) |
| `awake` | Array[bool] : Coureuse, Affût, Aplomb |
| `hunter_eager` | la Coureuse rôde loin : la faire venir au trot |

`tick` ajoute : `target` (action possible : 0 rien, 1 manger, 2 boire, 3 se reposer, 4 creuser), `gait` (0 arrêt, 1 pas, 2 trot, 3 course), `noise` (m), `foul` (bool : eau croupie ici).

### Lire et agir

| Fonction | Rend | Sans partie |
|---|---|---|
| `state()` | l'état (sans les quatre clés de `tick`) | vide |
| `events() -> Array` | `type`, `detail` (sorte de plante, cause, source du mal, ou chasseur) | vide |
| `bare() -> PackedInt32Array` | rangs des plantes vidées | vide |
| `dug() -> PackedInt32Array` | rangs des mottes creusées | vide |
| `habits()` | `run`, `swim`, `jump`, `fly`, pour `CreatureBody.litter` | zéros |
| `tally()` | `bites`, `drinks`, `wounds`, `escapes`, `deaths`, `distance` (m), `falls`, `cures`, `dug` | zéros |
| `last_place() -> Vector2` | dernière place du joueur | `Vector2.INF` |
| `save() -> PackedByteArray` | la sauvegarde | vide |
| `retry() -> bool` | reprend après une mort | false |
| `force_prowl()`, `force_hour(hour: float)` | pour les captures (`hour` ramené entre 0 et 2,999) | sans effet |

### Repérages (corps composé)

| Fonction | Rend | Sans partie |
|---|---|---|
| `sightings() -> Array` | chasseurs signalés maintenant : `by`, `how` (1 vu, 2 entendu, 3 averti), `toward` (Vector2 unitaire), `gap` (m), `lost` (s) | vide |
| `drain_sightings() -> Array` | les nouveaux depuis le dernier appel, mêmes clés | vide |
| `spotting() -> float` | distance de repérage de la nourriture et du gîte, en part de l'affichage (1 sans corps composé) | 0 |
| `field() -> float` | champ de vision (rad) ; tour complet sans corps composé | 0 |
| `sight(kind: int) -> float` | d'où ce chasseur se voit (m) | 0 |
| `mouth_reach() -> float` | portée de la bouche (m) | 0 |
| `bite_pace() -> float` | vitesse à manger, part de l'ordinaire | 0 |
| `bites_per_plant() -> int` | bouchées pour vider une plante | 0 |
| `picked()` | `nests`, `carrion` (PackedByteArray) : bouchées prises | tableaux vides |
| `refused() -> int` | nourriture refusée par le régime au dernier `tick` (`FOOD_EGGS`, `FOOD_CARRION`) | -1 |
| `water_shift() -> float` | plan d'eau du jour : +0,3 crue, -0,3 étiage (m) | 0 |
| `herd_passing() -> bool` | un troupeau passe | false |

**`speed_bounds(kind: int, player_top: float) -> Vector2`** (static) : pointe la plus basse et la plus haute admises (m/s) pour le corps d'un chasseur. `Vector2.ZERO` si le genre est inconnu.

---

## `DealSim` (la Donne)

Ordre : `draw`, `set_places`, puis `day(n)`.

| Fonction | Rend | En cas de refus |
|---|---|---|
| `draw(seed: int, site: String, temper: int, welcome: bool) -> bool` | `site` : clé de `globe/sites.gd` ; `temper` 0 calme, 1 vive, 2 rude (autre : 1) | site inconnu : false, plus de Donne |
| `describe() -> Dictionary` | la partie | vide avant `draw` |
| `set_places(places: Dictionary)` | places candidates du site | clé absente : liste vide ; triplet incomplet ignoré |
| `day(day: int) -> Dictionary` | la journée (à partir de 1) | vide avant `draw` |
| `fingerprint() -> int`, `day_fingerprint(day) -> int` | empreintes 64 bits | 0 |
| `version() -> int` (static) | version des tirages, à sauvegarder | |

**`describe()`** : `version`, `seed`, `site`, `temper`, `welcome`, `year` (0 sèche, 1 humide, 2 froide, 3 douce), `hunters`, `pack` (PackedInt32Array d'événements).
Chaque chasseur : `kind` (0 à 2), `body_seed`, `watch` (0 jour, 1 crépuscule, 2 nuit, 3 aube), `patience` (%), `ground` (0 berge, 1 fourré, 2 découvert, 3 hauteur), `enters` (premier jour de chasse).

**`set_places`** : `start` (Vector2i, x z en **décimètres**), `pace` (int, dm/s ; 0 : course par défaut), et `plants0`, `plants1`, `plants2`, `mounds`, `foul`, `nests`, `springs`, `dens` : PackedInt32Array de triplets `x, z, atteignable`. L'ordre des listes doit être stable.

**`day()`** : `day`, `event`, `tomorrow`, `weather` (`seed` ; `warmth` en dixièmes de degré, à ajouter au climat ; `weights` : 7 pour cent dans l'ordre de `weather/climate.gd`), les rangs retenus dans chaque liste (mêmes noms que `set_places`), `safe_den` (rang du gîte garanti, -1 s'il n'y en a pas), `floors` (Array[bool] : nourriture, eau sûre, gîte).

Codes d'événement : 0 aurore, 1 étoile filante, 2 pluie d'étoiles, 3 météorite, 4 halo, 5 arc-en-ciel, 6 brume épaisse, 7 nuit sans lune, 8 orage sec, 9 crue, 10 étiage, 11 floraison, 12 troupeau, 13 carcasse, 14 éclosion, 15 gel précoce, 16 éboulis.

---

## `TrameSim` (l'éditeur de créature)

Que des fonctions static.

Une **place** est `{segment, attach, angle}` : à renvoyer telle quelle. Son `segment` se compte sur le corps **d'avant la queue choisie**. 255 : un os de la queue choisie ; `choice_bytes` refuse cette place, elle ne se renvoie pas.

Les **choix** : `diet` (0 aucun, 1 brouteur, 2 mêle-tout), `mouth` (place ; vide : d'office), `mouth_size` (% de l'hérité, bornes dans `sizes()`), `eyes` (place de la **seconde** paire : la première est dans les orbites), `eyes_size` (% de l'œil hérité, bornes dans `sizes()`), `eye_pairs`, `head` (type de tête, 1 à 17, du régime choisi ; 0 : hérité ; codes de `creature_core::HeadType`) ; squelette et chair : `size`, `legs`, `brawn`, `flesh`, `leather` (0 hérité, 1 à 3 du moins au plus). Clé absente : corps hérité. `price` et `upkeep` comptent ces cinq dernières clés (décision 105 ; un code inconnu rend -1). La queue : `tail` (0 héritée, 1 aucune, 2 courte, 3 longue) et `tail_set`, son port (0 hérité, 1 basse, 2 droite, 3 dressée ; refusé avec « aucune », et « basse » pourrait l'être sur un corps trop bas, cas jamais rencontré dans les tests) ; `price` et `upkeep` ignorent la queue et la tête.

Une clé inconnue est **refusée et dite au journal** (`TRAME: …`) par `choice_bytes`, `price` et `upkeep`. `eyes` avec une seule paire sur un crâne l'est par `compose` seul : les trois autres ne voient pas le corps. `price` et `upkeep` lisent en plus `cell` (octets de la cellule), **toujours due** : une bouche ne se paie que jusqu'à `mouth_most`. Absente ou illisible, ils rendent -1 et le disent au journal. `choices(bytes)` relit aussi les choix d'avant le crâne : yeux ramenés à 130 %, places laissées de côté.

| Fonction | Rend | En cas de refus |
|---|---|---|
| `choice_bytes(choices) -> PackedByteArray` | 32 octets ; `choice_bytes({})` ne change rien | type faux ou hors bornes : vide |
| `choices(bytes) -> Dictionary` | l'inverse | vide |
| `sizes() -> Dictionary` | `mouth_size` et `eyes_size` : [la plus petite, la plus grande], en % de l'héritée | sans objet |
| `compose(cell, choices: PackedByteArray) -> Dictionary` | `recipe`, `capabilities`, `diet`, `head`, `mouth_most`, `parts`, `ranks` | vide |
| `lines(recipe) -> Array` | lignes où glissent bouche et yeux ; `segment` compté sur cette recette | vide |
| `lines_ranked(recipe, ranks: PackedByteArray) -> Array` | les mêmes, `segment` compté comme dans une place : à préférer dès qu'une queue est choisie. **Pas encore dans la DLL** | vide |

`mouth_most` : le plus grand `mouth_size` qui se voie sur cette tête, en % de la bouche héritée (60 à 160 ; 160 sans crâne, ou bouche posée hors de lui). `compose` accepte davantage et ramène la bouche à ce plafond.

`parts`, par pièce : `kind` (1 bouche, 2 yeux, 3 narines, 4 oreilles), `place`, `size` (m), `mirrored`, `written` (faux : place d'office), `positions` (une ou deux).

`ranks` : un octet par os de `recipe`, le `segment` à écrire dans une place (255 : aucun). Sans choix de queue, chaque os rend son propre rang, et `lines_ranked` rend la même chose que `lines`.

`lines`, par ligne : `kind` (0 dorsale, 1 haut du crâne, 2 flanc, 3 ventrale), `mouth`, `eyes` (bool : ce qu'elle porte), `positions`, `segment`, `attach`, `angle` (de l'arrière vers l'avant). Plusieurs lignes peuvent être du même genre : l'orbite d'un crâne coupe une ligne d'yeux en deux.

### Étoffe et prix

| Fonction | Rend | En cas de refus |
|---|---|---|
| `budget(life: Dictionary) -> int` | étoffe amassée ; `life` = `PropaguleBridge.cell_life()`, toutes les clés | -1 |
| `leanings(life) -> Dictionary` | `diet`, `easy_mouth` (bool), `night` (%), `gift` (0 aucun, 1 ouïe, 2 flair, 3 yeux devant) | vide |
| `price(leanings, site: String, choices: Dictionary) -> int` | prix ; `site` : clé du lieu, vide : aucun ; `choices` porte en plus `cell` (due), et accepte `mouth_moved`, `eyes_moved` | -1 |
| `upkeep(leanings, choices) -> int` | faim en plus (%), pour `ShoreSim.set_build` | -1 |
| `accept(budget: int, price: int) -> bool` | le prix tient dans le budget | false |
| `spare(budget, price) -> int` | 0 à 15 ; pour `ShoreSim.stock`. **Pas encore dans la DLL** | 0 |
| `sharpen(leanings, senses) -> Dictionary` | les sens avec ce que la cellule ajoute | vide |

Limite : la commande `Compose` qui ferait refuser un corps trop cher par le serveur n'est pas exposée par le pont (**à vérifier** côté `core_sim` et jeu).

---

## `FaunaSim` (la faune)

Que des fonctions static.

| Fonction | Rend | En cas de refus |
|---|---|---|
| `hunter_body(kind: int, seed: int, sprint_min: float, sprint_max: float) -> PackedByteArray` | recette ; bornes en m/s, données par `ShoreSim.speed_bounds` | genre inconnu : vide |
| `species_body(traits: Dictionary, seed: int) -> PackedByteArray` | recette d'une espèce | clé absente, pas `int`, hors 0 à 255 : vide |
| `hide(seed: int) -> Dictionary` | `base`, `accent` (Color), `motif` (0 taches, 1 bandes, 2 réseau), `relief` (0 à 1), `down` (bool), `pattern` | |

Des bornes de vitesse hors de portée (moins de 6 m/s, plus de 16) donnent le chasseur fixe du genre, réglé au plus près.

`traits` : `size` (0 à 40, quarts d'octave de masse, de 0,6 à 614 kg), `speed` (0 à 63), `defence` (0 à 63), `tempo` (0 à 31), `flesh` (0 à 64), `light` (0 à 100). Au-delà de l'échelle, ramené.

`pattern` se passe tel quel à `CreatureBody.grow_skin`.

---

## `VeilSolver` (la toile d'une aile)

Une instance par aile. **Pas encore dans la DLL au 22/12/2026, 18 h 30.** Mètres, Y vers le haut. Calcul : `creature_mesh::veil_cloth`.

**Fil principal seulement** : sans `experimental-threads`, gdext panique (ou a un comportement non défini sans garde-fous) sur un appel depuis `WorkerThreadPool`.

| Fonction | Rend | En cas de refus |
|---|---|---|
| `setup(shape: Dictionary, body: Dictionary) -> bool` | l'aile est prête | false, l'aile reste vide |
| `set_body(body: Dictionary) -> bool` | nouvelles capsules ; l'étoffe renaît au `step` suivant | false, l'ancien corps reste |
| `reset()` | oublie le mouvement acquis | |
| `step(scalars: PackedFloat32Array, origin: Vector3, jump: Vector3, axes: Basis, air: Vector3, push: Vector3, spar, aim, pins, from, axis: PackedVector3Array, floors: PackedFloat32Array, below: PackedVector3Array) -> PackedVector4Array` | la nappe du shader | vide, l'étoffe ne bouge pas |
| `points() -> PackedVector3Array` | panneaux × 10 × 5, relatifs à `origin` | vide avant le premier `step`, après `reset` ou `set_body` |
| `rays() -> PackedVector3Array` | rayons × 10, relatifs à `origin` | idem |

Il y a autant de panneaux que de rayons (le dernier est celui du flanc).

`shape` (toutes les clés) :

| Clé | Type | Sens |
|---|---|---|
| `side` | float ou int | +1 ou -1 |
| `fore` | bool | aile de devant (`wing.pair == 0`) |
| `scale` | float | hauteur de hanche, m |
| `length` | PackedFloat32Array | longueur de chaque rayon, m |
| `spar` | int | points de l'épaule au poignet (2 ou plus) |
| `width` | PackedFloat32Array | largeur au repos, panneaux × 10, m |
| `long` | PackedFloat32Array | fil au repos depuis la rangée d'avant, panneaux × 10 × 5, m |
| `rim` | PackedVector2Array | 10 couples : tronçon du bras (-1 : dernier rayon), fraction |

`body` (toutes les clés) : `square` (PackedFloat32Array, m²), `thick` (rayon au départ, m), `taper` (rayon d'arrivée moins rayon de départ, m), `near` (PackedInt32Array : dos, queue, pattes de ce côté), `front` (PackedInt32Array : cou et tête). Ce sont `square`, `thick`, `taper`, `rear` + `legs[côté]` et `front` de `flesh.gd`.

Arguments de `step` :

| Argument | Sens et unité |
|---|---|
| `scalars` | `[delta s, fan 0 à 1 (1 fermé), open 0 à 1, rate (vitesse du geste), soak 0 à 1, load (charge), speed m/s]` |
| `origin` | point qui suit le corps, monde |
| `jump` | déplacement de `origin` depuis l'image d'avant ; plus de 1,5 m : l'étoffe renaît |
| `axes` | `fold.frame` : x travers, y haut, z avant |
| `air`, `push` | air relatif, poids du corps ressenti |
| `spar` | épaule, coudes, poignet, **monde** |
| `aim` | cibles des rayons, rayons × 10, **relatives à `origin`** |
| `pins` | pinces du flanc, 10, relatives à `origin` |
| `from`, `axis` | départ (monde) et axe de chaque capsule, autant que `square` |
| `floors` | hauteur du sol, monde, sous le pli puis le bout de chaque rayon (rayons × 2) ; `-INF` : pas de sol |
| `below` | `points()` de l'aile du dessous, avancée avant dans la même image ; vide : aucune |

La nappe rendue est le `sheet` de `veil_cloth.gd` : panneaux × 10 × 5 (xyz relatif à `origin`, w repli), puis autant de plis (xyz sens, w ampleur).

---

## Autres limites

- Le pont est testé par `cargo test --workspace` sur ses conversions et sur la partie solo, pas depuis Godot.
- Un Godot ouvert verrouille la DLL : la fermer avant de la remplacer.
