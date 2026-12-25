# Réutiliser ce qui existe

22/12/2026. Lecture du code seule : rien lancé, rien mesuré ; heures et risques estimés. Quatre agents modifiaient le code pendant la lecture : les numéros de ligne peuvent bouger. **Chantiers en cours, à ne pas toucher sans leur auteur : `snow/`, `landscape/{place,shelter,glsl_terrain}.gd`, `opening/`.** Chemins depuis `godot/`, sauf `crates/`. Ne répète pas les cinq autres listes de ce dossier.

**R** : réemploi direct. **D** : doublon (ce qu'on garde est dit). **I** : innovation. Toute règle nouvelle passe d'abord par la spec 010 et s'écrit en Rust.

## 1. À faire tout de suite (moins de 2 h chacune)

| # | | Quoi | Vient de | Va où, et ce que ça apporte | Pour le partager | h | Risque |
|---|---|---|---|---|---|---|---|
| 1 | R | **Chaque sol garde la trace à sa façon** : vase profonde, mousse tassée, roche nette | `landscape/shaders/terrain.gdshader:188` (`soft`), poids des sols `:83-88` | Aujourd'hui seul le limon compte, et le plancher de 0,30 marque aussi la roche. Réaliste, sans passe de plus | Tirer `soft` des cinq poids au lieu de `w[4]` seul, avec 0 sur la roche | 1 | Faible |
| 2 | R | **Tous les corps laissent des traces** | `snow/snow.gd:173`, `:196-200` (herbe couchée), `shore/shore_stage.gd:767` (pas) | Les listes `[player, hunter]` sont écrites à la main (`snow.gd`, `shore_shine.gd:36`, `:123`, `shore_stage.gd:427`) : les petits ne marquent rien, une faune future non plus | Une fonction `bodies()` sur la rive, et `_bend_grass` sorti de la neige | 1 | Faible ; `snow/` en chantier |
| 3 | R | **Sillage continu** du corps qui nage ou patauge | `landscape/trail.gd:124` (`ripple`) | N'est appelé que par les pas, les gerbes et la gorgée. À ajouter dans `_carry` (`shore_stage.gd:677`) | Une onde tous les tant de centimètres parcourus, car la carte n'a que 16 places | 1 | Faible |
| 4 | I | **Le sillage luit la nuit** : l'eau brassée éveille le plancton, et trahit le nageur à l'œil | Ondes lues par `water.gdshader:92-101` (`crest`), principe de `abyss/microbes.gdshader:30-43` | Les abysses servent enfin en jeu, sans passe de plus. À réserver aux eaux salées ou saumâtres, où vivent ces organismes | Ajouter `crest × night_dim × teinte` à l'émission, et une valeur par site | 1,5 | Faible ; suppose le n° 3 |
| 5 | R | **Peau mouillée** par la pluie et la nage, qui sèche ensuite | `locomotion/veil_rig.gd:77` (`soak`), `creature/shaders/skin.gdshader:43`, `:329` | L'humidité ne va qu'aux voiles ; celle de la peau est figée par préréglage | Calculer `soak` dans `creature.gd`, même pour un corps sans ailes, et l'écrire dans la peau | 1 | Faible |
| 6 | R | **Ascendances** : le vent remonte les pentes, l'air chaud monte au soleil | `flight/terrain.gd:46-70`, `set_updraft` (`crates/godot_bridge/src/creature.rs:358`) | `_gusts` (`shore_stage.gd:744`) n'envoie que rafales et pluie. Planer devient un choix de trajet (checklist 2.8, n° 23) | Remplacer hauteur et vent d'essai par `land.ground` et la météo | 2 | Moyen : réglage du vol |
| 7 | I | **La pluie couvre le bruit des pas** | `Senses.raining` (`crates/core_sim/src/shore.rs:198`), `noise()` `:403` | La donnée arrive déjà à la règle et ne sert qu'à mouiller. Le mauvais temps devient une occasion | Un facteur dans `noise()`, et une ligne de guide | 1,5 | Moyen : équilibre, tests à compléter |
| 8 | R | **Pas sur la pierre** | Son « pierre » (`audio/ambience/ambience_voices.gd:10`), roche du terrain en `ground.sample().w` | Son déjà fabriqué, jamais joué par la rive (`shore_stage.gd:771-781`) | Une condition de plus dans `_on_step` | 0,5 | Nul |
| 9 | D | **Un seul nom par lieu** | Voir ci-dessous, « cinq tables » | `eco_sim` dit `melt_pool`, `vents`, `oil_slick`, `two_waters` ; le jeu dit `meltwater_pool`, `chimneys`, `iridescent_slick`, `two_water_lake`. Préalable à l'écosystème | Garder les noms de `globe/sites.gd` ; `CLIMATES` (`shore_stage.gd:35`) disparaît | 1,5 | Faible ; vérifier empreintes et tests d'`eco_sim` |
| 10 | D | **Une seule couleur par sens** | `ui/membrane.gd` | Trois rouges de danger (`game/chips.gd:11` et `shore_hud.gd:40`, `ebb.gd:31`, `marks.gd:7`), trois jaunes d'objectif (`shore_hud.gd:39`, `ebb.gd:30`, `spores.gd:7`) | Déclarer `DANGER` et `GOAL` dans `membrane.gd`, puis y renvoyer | 0,5 | Nul |

## 2. Ensuite

| # | | Quoi | Vient de | Va où, et ce que ça apporte | Pour le partager | h | Risque |
|---|---|---|---|---|---|---|---|
| 11 | D | **Une seule carte de déformation** pour neige, boue, sable, mousse, cendre | `snow/snow_map.gd` (capsules, pas, souffles ; `:97-107`) et `landscape/trail.gd` | **Garder le moteur de `snow_map`** : il ne calcule que la zone de chaque empreinte (`:174-186`), `trail` parcourt toute la carte. Donne à la boue le sillon du ventre et de la queue. Aujourd'hui, sur la neige, les deux cartes tournent et la patte est décrite deux fois | Sortir du moteur la loi de recomblement et la taille de fenêtre ; ondes et herbe couchée restent dans `trail` | 6 | Moyen ; après la fin du chantier neige |
| 12 | R | **Éclats de boue, sable, poussière, vase** | `snow/spray.gd:41` (`burst`, réserve fixe de 1 400) | Course, atterrissage, décollage hors neige ; nuage de vase sous l'eau | Couleur par grain, et `advance` sorti du test de neige | 2 | Faible |
| 13 | D | **Une seule réserve de gouttes** | `landscape/splash.gd:46-77` | Un plongeon crée trois nœuds et jusqu'à 1 560 particules. **Garder `spray.gd`** ; idem pour les bulles de `shore/underwater.gd:175` | Un aspect « goutte » étirée dans `spray.gdshader` | 3 | Moyen : rendu à revoir |
| 14 | R | **Affût et Aplomb visibles** | Règle (`shore/beasts.rs`), corps (`creature.rs:83`, `:89`), état `beasts` du pont : tout existe | Deux chasseurs de plus. Aucun appel côté Godot ; `pools` et `open_sky` ne sont pas envoyés (`shore_stage.gd:468`) | Une petite scène qui pose un corps là où la règle le dit | 6 | Moyen |
| 15 | R | **Tubercules et eau croupie** | `mounds`, `dig`, `foul` (`crates/godot_bridge/src/shore.rs:119-124`), règle dans `core_sim/src/shore.rs` (creuser) et `vitals.rs` (eau croupie) | Règles écrites, jamais nourries : creuser et se méfier de l'eau | Poser des mottes et des mares, envoyer leurs places et `dig` | 4 | Faible |
| 16 | I | **L'odeur portée par le vent et lavée par l'eau** | Vent du directeur météo, `Mood::Sniff` (`shore.rs:770`), `Senses` | La chasseuse n'a que l'ouïe. Approcher sous le vent, ou marcher dans la rivière, devient une parade lisible (herbe, pluie et voiles montrent déjà le vent) | Un champ `wind` en entiers dans `Senses` ; portée allongée sous le vent, nulle dans l'eau | 5 | Moyen : à enseigner |
| 17 | I | **Suivre une piste** : elle lit tes traces, tu lis les siennes ; pluie, neige et rivière les effacent | `trail` de la règle (`shore.rs:310`, huit places récentes), n° 11 et 16 | Les empreintes cessent d'être un décor | Une liste bornée de places datées en Rust, sauvegardée ; jamais de lecture de la carte GPU | 6 | Moyen |
| 18 | R | **Le temps agit sur le corps** : sol glissant, brouillard, froid | `weather/director.gd:234` (`gameplay()`), lu seulement par la scène d'essai | Spec 006 déjà calculée, sans utilisateur | Porter en Rust les seuls termes retenus, un par un | 4 | Moyen : équilibre |
| 19 | I | **Neige et boue ralentissent** selon le poids et la taille | `_sink_of` (`snow.gd:233`), `depth_at` `:137` | Les échasses passent, la dalle peine : le corps choisit le chemin | Une profondeur molle donnée au moteur de marche, calcul en Rust | 4 | Moyen |
| 20 | R | **Capsules mesurées sur la peau** pour creuser la neige | `locomotion/flesh.gd:18-22` | `_carve_bones` (`snow.gd:324`) prend le rayon brut des os : sillon trop étroit pour un corps musclé | Donner `rig.flesh` à la neige | 0,5 | Faible ; chantier neige |
| 21 | D | **Une seule ombre de contact par corps** | `terrain.gdshader:246-249` (une sphère, joueur seul) et décalques de `shore_shine.gd:122-140` | **Garder le calcul du shader**, nourri de quelques capsules de `flesh` : ombre juste sous chaque patte, pour tous | Un petit tableau de capsules envoyé au sol | 3 | Moyen : coût par pixel |
| 22 | D | **Retirer la passe d'ombres maison** | `landscape/contact_shadows.gd` | Jamais active : le réglage du moteur est allumé (`project.godot:88`, test `landscape_proof.gd:196`). **Garder celle du moteur** | Rien | 0,5 | Faible |
| 23 | D | **Une seule caméra par état** | `shore_stage.gd:823-899`, `shore_shine.gd:82-98` | Deux cadrages du repos se disputent l'image ; **garder celui de `shore_shine`**, qui passe en dernier. Le reste sort du fichier de 1 232 lignes | Un script nourri par `creature.travel()` (`locomotion/creature.gd:209`), écrit pour cela | 3 | Moyen : sensations |
| 24 | D | **Un seul guide** | `game/guide.gd` et `_say`, `_coach`, `_advise` (`shore_stage.gd:1117-1207`) | **Garder `guide.gd`** : file, rangs, gestes appris, touches réassignées. La rive écrit ses touches en dur (`shore_lines.gd:5`) | Séparer le moteur de la lecture du monde cellule (`_read_world`) | 4 | Moyen |
| 25 | D | **Une seule banque de sons** | `audio/sound_bank.gd`, `ambience/ambience_bank.gd`, `music/music_bank.gd` | **Garder la première** (écriture puis renommage) ; l'ambiance écrit sans protection (`:61`) | Recettes, dossier et version en paramètres | 2 | Faible |
| 26 | R | **Lucioles** | `landscape/shaders/fauna.gdshader` (essaims tout GPU) | Nuits vivantes pour un coût connu ; même boîte pour cendre, spores et particules sous l'eau | Une teinte, une clarté et la nuit en paramètres | 1,5 | Faible |
| 27 | R | **Faune qui a une vraie voix** | `audio/voice/voice_synth.gd:15`, `voice_body.gd:24` | Les quatre animaux d'ambiance sont des recettes à part, sans direction (`world_ambience.gd:22`, `:166`). Appels lointains situés, accordés au corps | Quelques corps types rendus d'avance par la banque, joués en 3D | 3 | Faible |
| 28 | I | **Lichen, givre et rouille par réaction-diffusion** | `gray_scott` (`crates/creature_mesh/src/coat.rs:190`), `landscape/gpu_bake.gd:86` | Une couche de plus, cuite une fois, lue sur roches et ruines (`solid.gdshader:91-104`). Le lichen manque (checklist P16) | Réécrire le calcul en 2D raccordable : la version Rust suit un maillage | 4 | Moyen : 3 lectures par pixel |
| 29 | R | **La rivière emporte** feuilles, écume et graines | `landscape/river.gd:102` (`flow_at`) et sa carte | Seuls les corps dérivent. Le courant se lit avant d'y entrer | Un semis dont le shader lit la carte d'écoulement ; décor seul | 3 | Faible |
| 30 | R | **Parties automatiques en contrôle** | `game/autopilot.gd`, `shore/shore_pilot.gd`, `shore/flight_pilot.gd` | Chaque âge joué avant fusion, et plans tout prêts pour la bande-annonce | Un code de sortie quand l'âge n'aboutit pas à temps, appelé par `scripts/verify.sh` ; fixer le `randf` de `shore_pilot.gd` | 2 | Faible |

## 3. Plus tard

| # | | Quoi | Vient de | Va où, et ce que ça apporte | Pour le partager | h | Risque |
|---|---|---|---|---|---|---|---|
| 31 | I | **L'écosystème peuple la rive** : espèces, nombres, tailles et voix de chaque lieu | `crates/eco_sim` (`World::at_site`, `population`, `genome`), sans aucun utilisateur ; plans de `creature_mesh/src/families.rs` | Trop chasser une espèce la raréfie vraiment (`harvest`). Relie les âges | Traduire un génome (taille, vitesse, défense, nutrition) en recette de corps, puis borner le nombre affiché | 24 et plus | Élevé |
| 32 | I | **Le tempérament de ta cellule revient chez les bêtes** : craintive, opportuniste, à l'affût, grégaire | `Temperament` (`crates/core_sim/src/behavior.rs:28`) | Conduites déjà éprouvées, reconnues d'un âge à l'autre | Séparer la décision des types de la cellule | 8 | Moyen ; après le n° 31 |
| 33 | D | **Une famille de bruits et d'effets météo** | `landscape/shaders/weather.gdshaderinc` et `weather/shaders/common.gdshaderinc` | Même hachage sous deux noms, deux ronds de pluie, deux couvertures de neige. **Garder l'interface du paysage et y ajouter l'abri** (`wx_open`) : pas de neige sous les dalles | Un seul fichier inclus | 3 | Moyen : aspect à recomparer |
| 34 | R | **Chairs et organes qui traînent avec leur os** | `locomotion/soft_flesh.gd:51-78` | Les organes partagent un seul retard (`creature/scripts/organs.gd:276`) : fanons et barbillons bougent en bloc | Lire le retard de l'os porteur | 2 | Faible |
| 35 | D | **Archiver les prototypes remplacés** | `kyste/`, `flight/`, `weather/tracks.gd` | **Garder** `editor/`, `crates/godot_bridge/src/aloft.rs` et la carte du n° 11. `kyste/swim_model.gd` recopie des règles Rust et finira par mentir | Reprendre d'abord la ligne d'eau (`kyste/water_line.gd`) et l'air (n° 6) | 1 | Faible |

## 4. Les systèmes, en bref

| Système | Reçoit → rend | Branché aujourd'hui |
|---|---|---|
| Traces, herbe, ondes (`landscape/trail.gd`) | pas, corps, gouttes → deux textures | sol, herbe, feuillage, eau |
| Neige (`snow/`, en chantier) | os, pieds, météo → creux, bourrelets, gerbes, manteau | rive : joueur et chasseuse |
| Corps (`flesh`, `soft_flesh`, `veil_cloth`) | pose, vent, pluie → capsules, retards, voiles | créatures |
| Rivière (`landscape/river.gd`) | lit, rochers → vitesse, écume, profondeur | eau, dérive des corps |
| Météo (`weather/director.gd`) | lieu, saison, heure → `wx_*`, `gameplay()`, signaux | décor, sons, voiles et vol ; ni la cellule ni la musique |
| Cuisson GPU (`landscape/gpu_bake.gd`) | shaders → terrain, matières, nuages, roches | paysage |
| Son (`audio/`) | corps, état → voix, ambiance, musique | tous les âges |
| Rive (`crates/core_sim/src/shore.rs`) | `Senses` → faim, froid, chasse, événements | une chasseuse sur trois |
| Cellule (`core_sim`) | intentions → monde, tempéraments | phase cellule |
| Écosystème (`eco_sim`) | lieu, graine → espèces, populations | **rien** |
| Recettes (`creature_core`, `creature_mesh`) | cellule ou graine → corps, capacités, portée | joueur, chasseuse, petits |
| Strate (`game/progress/`) | compteurs → dépôts, parures | cellule, et `count()` pour la rive |
| Abysses (`abyss/`) | cisaillement de l'eau → lumière | scène d'essai seule |

**Cinq tables pour les mêmes lieux :** `globe/sites.gd` (fiche), `landscape/place.gd` (décor), `weather/climate.gd` (climat), `crates/core_sim/src/complements.rs:59` (cellule, par numéro), `crates/eco_sim/src/site.rs:169` (milieu). Leur contenu diffère à raison ; seule la clé doit être commune.

## 5. Pistes écartées

- **Étoffe simulée pour algues, feuilles, mousses, membranes :** `veil_cloth.gd` est taillé pour une aile (rayons, pli) et calculé en GDScript. Le vent des shaders et le n° 34 suffisent.
- **Toiles :** annulées dans la checklist (« Fil et toile »).
- **Boue qui colle au corps :** annulée (L12). Les n° 1 et 11 ne touchent que le sol.
- **Fusionner les tirages au sort :** trois copies de SplitMix64, mais figées exprès, car graines et sauvegardes en dépendent.
- **`game/lineages.gd` et `editor/lineages.gd` :** pas un doublon. L'un teinte les rivales, l'autre décrit les lignées de départ ; un renommage suffirait.
- **`gpu_bake` pour les peaux :** leur motif suit le maillage, sans couture. Le cache prévu dans `precalcul.md` rapporte plus.
