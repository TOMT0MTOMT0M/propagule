# La peau, l'œil et les chairs

État au 22/12/2026, 18 h 25 : lot B3 (mouillé, chair, buée) **non commité**, décrit ci-dessous. Jugé sur planche (`out/essaim/dir-creatures/lot-b3/planche-b3.png`), **non jugé en jeu**. Références photo : [pelage et cuir mouillés](../references/pelage-et-cuir-mouilles.md). Entrée : [creatures.md](creatures.md).

## Où est le code

| Fichier | Rôle |
|---|---|
| `godot/creature/scripts/living_skin.gd` | `dress` (maillage, matières, yeux, duvet, buée), `live`, `weather`, `wobble`, `stir`, `exhale`, `call_out`, `startle`, `vigor` |
| `godot/creature/scripts/organs.gd` | outils : crins, vibrisses, membranes, poches, clignement, recherche du sommet le plus proche |
| `godot/creature/scripts/organs_heritage.gd` | qui porte quoi : organes hérités de la cellule (`grow_heritage`), chasseuse, trois héritages (`grow`) |
| `godot/creature/scripts/coat_tones.gd` | les teintes des pièces, déduites de la robe |
| `godot/creature/scripts/skin_presets.gd` | préréglages de peau, d'œil, de duvet, de voix |
| `godot/creature/scripts/fur.gd` | pelage : longueur et sens par os (`regions`), semis (`sow`), robe (`tint`), sens du poil pour la peau (`comb`), matière d'un corps à poil (`worn`) |
| `godot/creature/shaders/` | `skin`, `eye`, `down`, `appendage`, `sac` |
| `godot/locomotion/creature.gd` | météo, mouillure, froid, souffle, réception |
| `godot/locomotion/soft_flesh.gd` | chairs molles et plis |
| `godot/locomotion/flesh.gd` | capsules du corps, pour que voiles et organes ne le traversent pas |

La géométrie de la peau, le motif et les creux sont calculés en Rust (`creature_mesh`), dans un fil (`grow_skin`, `skin_ready`, `take_skin`).

### Shaders de la peau

- `skin.gdshader` : la peau en jeu. Ni `discard` ni réglage de construction : la carte peut écarter un pixel caché avant de le calculer.
- Sous le pixel, les écailles (27 cases lues par pixel) ne se calculent plus (`seen_plates`), sauf si la robe est irisée (`sheen`) ou sous le masque du museau, qui les lisent à toute distance. Leur rugosité varie alors d'une moyenne et non plus d'une écaille à l'autre : paires de 1,5 à 30 m, écart égal au bruit entre deux lancements. De face, 1080p : l'appel cesse vers 7 m pour des écailles de 1 cm [calculé]. Même règle pour les paupières (`eye.gdshader`).
- `skin_build.gdshader` : la même, avec `SKIN_BUILD` : la peau qui gagne le corps dans l'éditeur (voir [la construction](creatures-construction.md)).
- `skin_body.gdshaderinc` (réglages, `vertex`, fonctions) et `skin_pixel.gdshaderinc` (contenu de `fragment`) : le code commun. Toute retouche de la peau se fait là. Deux fichiers et non un : Godot 4.8 n'inclut pas deux fois le même, et ne le dit pas.

### Shaders des poils, des organes et du bruit

- `appendage.gdshader` : crins, antennes, crête, branchies, tige et filaments du leurre, barbillons. Appelé par `organs.gd` (`material`), une matière par sorte de pièce. Réglages : `sway` (balancement), `droop` (chute), `raise` (dressé ou couché), `give` (part de la traîne suivie), `ribs` et `ragged` (rayons et bord entaillé d'une voile), `glow`. Limites : le balancement est une onde fixe, le vent n'agit que par `lag`, le même pour toutes les pièces du corps ; un ruban sans `ribs` est éclairé selon sa pousse, pas selon sa face.
- `down.gdshader` : les touffes du pelage, rubans courbes d'une image de mèches peinte par `fur.gd`. Appelé par `living_skin.gd` (`dress`), si `down` dépasse 0. Réglages : `root_gain`, `tip_gain`, `grizzle`, `reach`.
- `sac.gdshader` : les poches molles (gorge, bulbes) et la perle du leurre, avec veines et cœur lumineux. Appelé par `organs.gd` (`sac`) et `organs_heritage.gd` (`_lure`). Réglages : `skin_color`, `vein_color`, `glow`, `glow_color`, `opacity` ; le gonflement est l'échelle du nœud (`live`), pas le shader. Limite : aucun `soak`, une poche ne fonce pas sous la pluie.
- `organic.gdshaderinc` : ne dessine rien. Bruit avec gradient (`noise_d`), cellules d'écailles et de pores (`cells`), relief (`bump`), sans texture ni UV. Inclus par `skin`, `eye`, `down`, `appendage`, `sac`, `veil`, `wing`, le sol du studio (`ground`) et `build_bone`, `build_muscle` (construction du corps). Aucun réglage. Limites : `cells` lit 27 cases par appel ; rien ne s'efface au loin, c'est à l'appelant de le faire.

## Boîtes de tri (31/12/2026)

`custom_aabb` dit au moteur où un nœud peut se dessiner : il en tire le tri à l'écran, les cascades d'ombre touchées et la distance du niveau de détail. Elle était fixe (8 × 6 × 8 m), trop grande pour une petite bête, trop petite pour une grande ailée, dont les ailes en sortaient de 5 à 6 m et pouvaient disparaître au bord de l'écran.

- `living_skin.gd`, `box_of` : les os tournent sans s'allonger, donc aucun sommet ne s'éloigne du milieu du corps de plus que le chemin, d'articulation en articulation, jusqu'à lui. S'y ajoutent l'allongement des rayons d'aile (`RAY_STRETCH`), la chair (`FLESH`), la mâchoire et une marge (`SPARE`). La boîte vaut pour toutes les poses, sans en essayer aucune.
- Calculée une fois par espèce, gardée avec sa peau (`held`). Pelage : la même, plus la longueur du poil. Organes : plus leur pousse et leur balancement (`organs.gd`, `_around`). Voiles et ailes : la même, plus leur étoffe (`veil_sheet.gd`, `_room`).
- **Coût (31/12/2026)** : ce que porte chaque os (`held_by`) demande de lire chaque poids de chaque sommet. Une peau sans ailes le fait dans le fil de `prepare` ; celle d'une ailée, dont `VeilRig.add_bones` réécrit les os, et les nappes le font sur le fil principal, à la première bête de l'espèce. Sur ce fil, `held_by` appelle `CreatureBody.bone_room` (`crates/godot_bridge/src/bone_room.rs`), moins de 1 ms pour 40 000 sommets, au bit près ; sans cette fonction, ou dans un fil, la boucle GDScript `_met_here`, 11 à 55 ms.
- Un mort finit à côté de son nœud : ses boîtes s'élargissent de `FALLEN`, puis reviennent s'il revit (`_spread`).
- Mesuré sans affichage, sommets posés un à un pendant marche, course, saut, vol, nage et mort, 7 corps connus et 20 espèces de quatre mondes : tout reste dedans, 0,5 m de marge au moins. Tailles de la peau : 2,6 à 5,5 m pour une petite espèce, 7 à 8 m pour une lourde, 26 à 28 m pour une grande ailée.
- Limite : c'est une borne, pas la taille vue ; le corps n'en occupe que 50 à 75 %. Les organes longs du quadrupède, du bipède et du six-pattes gardent une boîte de 10 à 11 m, comme avant.

## Voir

- Banc qui marche : `godot/scenes/locomotion_proof.tscn` (voir [bancs](creatures-bancs-et-planches.md)).
- `godot/scenes/creature_proof.tscn` montre des peaux **fixes** précalculées (`godot/creature/meshes/`), pas les corps qui marchent.

## L'œil

- Sous une tête de roussette, les paupières sont fines (`THIN_LIDS`, `coat.rs`) : pas d'orbite creuse, une amande presque
  ronde, et une seule pente du bord de la paupière à la peau. Le shader en reçoit l'ouverture par `lid_open`.
- Un globe et des paupières par œil, portés par l'os de l'œil, enfoncés dans la peau. Le bord de la paupière passe sous la
  surface du globe : aucun jour entre les deux, vu de face. La hauteur de la paupière est une seule
  fonction (`lid_rise` : ourlet arrondi, pli, arcade), lue par les sommets et par le relief de chaque pixel. Le dos du globe
  est rentré de 16 % : il ne dépasse plus dessous. Bord de paupière mouillé, larme contre la paupière du bas.
- Sclère sombre, iris fibreux, pupille réglable (`pupil` : fente, barre, rond). La nuit elle s'ouvre, et une fente
  ou une barre devient presque ronde : c'est ce que fait l'œil d'un chat.
- **Cornée** : un seul point de soleil, net. Le ciel n'y laisse qu'un voile (`SKY_LEFT`), éteint vers le sol et sous la
  paupière du haut, qui assombrit aussi le tiers haut de l'iris (`brow`) : tête, arcade et cils cachent presque tout le
  ciel d'un œil réel. Miroir plein sur une grande pupille noire, c'était une bille chromée. Seul le bord même de la
  paupière est mouillé (`skin_pixel.gdshaderinc`) : verni, le relief des écailles autour faisait du verre brisé.
- Éclat de nuit (`shine`, `shine_tone`, `night`), visible selon l'angle.
- **L'œil se ferme par la peau du corps** (`close_lids`, `skin_body.gdshaderinc`) : le capuchon que `coat.rs::eyelid` cuit
  autour de chaque œil glisse jusqu'à une seule ligne courbe, creusée vers le bas, avec un pli léger au-dessus. C'est la
  même peau que la joue, avec sa teinte, son poil et ses écailles : aucun disque. Globe et coque rentrent dessous à mesure
  (`hooded`, `eye.gdshader`). Avant, la coque se fermait seule et croisait ce capuchon resté ouvert : deux surfaces de
  deux matières, une tête de vis. Place, taille et sens viennent des yeux de la recette (`hoods`, `organs.gd`) ; seule
  l'amande ouverte (`lid_open`) suit les angles d'`eyelid` : le pont la donne avec la peau (`take_skin`, paupières fines
  de la roussette comprises), le défaut du shader vaut pour les autres. Les changer ensemble. Œil ouvert, rien n'est calculé
  (`lids_move`). Un mort garde les paupières à 0,8 : `lids_move` y reste vrai, sinon la peau se rouvrirait d'un coup ;
  une fois le corps posé, plus aucune pose n'est écrite, donc les paupières ne sont plus tournées. Un œil sans capuchon (visage de mât, yeux en plus, paupière qui se ferme de côté) garde l'ancienne coque.
  Éventail aussi (`lid_shell`, `skin_presets.gd`) : son globe, agrandi 1,35 fois, couvre le bout du pédoncule et
  dépassait de la peau fermée, qui s'y pliait en facettes ; sa coque se ferme seule, comme la tourelle d'un caméléon.
  Une espèce ne prend au corps de départ que les clés d'`OF_START` (`skin_presets.gd`) : de `a2e89cad` à `d0265d56`,
  `lid_shell` passait à toute la faune, qui refermait l'œil avec l'ancienne coque. `robe_check.gd` refuse toute autre clé.
  Limites : la ligne peut se décaler au coin où la joue passe devant le capuchon ; sur le pédoncule d'Éventail, vu de
  côté, on voit le ciel entre le globe et la paupière du haut, car l'intérieur de la coque n'est pas dessiné.
  Vu de près le 01/01 (planche `planche-yeux-03d0f201.jpg`, dossier `allure/l6` de la direction) et à reprendre ensemble
  après les têtes : coin de paupière anguleux de S42, ouverture taillée à facettes de S39 et S27, éclats gris au bord
  de l'œil de S09 (sans doute la coque qui perce sous la peau).
- La fente peinte de la bouche s'arrête à la lèvre sur un bec ou une trompe (`lip_ahead` à 0, clés `beaked` et `trunked`).
- Clignement irrégulier, plus rapide à l'alerte (`organs.gd`, `live`).
- La chasseuse : fente verticale et éclat rouge-orangé (dans `_add_eyes`).
- Une orbite par œil dans la peau, 8 au plus (`MAX_ORBITS`, tableau `orbits`).

## La forme des organes hérités

Règle commune : une pièce naît de la peau. `settle` donne le sommet qui la porte, choisi parmi les seuls os permis (tronc, cou,
tête), et une place qui ne saute pas d'un sommet à l'autre. `along_bones` donne le dos et le flanc d'après les os.

| Organe | Forme | Fonction |
|---|---|---|
| Crête | une voile à deux joues, épaisse au pied, tendue entre des rayons ronds ; nulle aux deux bouts, bord entaillé entre les rayons ; du bassin au bas du cou, ou basse sur garrot et nuque pour un corps ailé | `_crest`, `crest` |
| Branchies | trois panaches par côté : tige ronde courbée et deux rangs de filaments, sortis d'une fente bordée d'un pli de peau | `_gills`, `plume`, `welt` |
| Leurre | hampe ronde sur un pied de chair, perle, filaments ronds | `_lure`, `tube` |
| Taille des antennes et du leurre | une part du crâne (`ORGAN_SPAN`), environ 5 cm sur les corps de départ, comme avant qu'ils aient un museau | `grow_heritage`, `_lure` |
| Bulbes | couchés sur la peau du tronc, enfoncés de presque la moitié ; bas sur les flancs pour un corps ailé ; une réserve de graisse n'éclaire pas : à peine une lueur (`BULB_GLOW`), le leurre seul brille | `_bulbs`, `sac` (`lean`) |

`appendage.gdshader` lit la sorte de chaque sommet dans `CUSTOM0.w` (0 ruban, 1 tube, 2 peau de crête) ; tubes et peau portent
leur vraie normale dans `TANGENT`, car `NORMAL` y porte la pousse. Un tube bouge d'un seul tenant avec un autre s'ils ont mêmes
`way`, `length` et `phase` : c'est ce qui tient les filaments à leur tige.

## Mouillé, froid, météo

| Fonction | Effet |
|---|---|
| `Creature.set_rain(0..1)` | force la pluie sur ce corps ; négatif : lue sur la météo de la scène |
| `Creature.set_cold(0..1)` | force le froid ; négatif : déduit de la température (buée sous 9 °C) |

Aucun script commité n'appelle ces deux fonctions : la rive passe par sa météo, que le corps trouve seul.

- `soak` monte vite dans l'eau, lentement sous la pluie, redescend ensuite. Le dos et ce qui regarde le ciel sèchent d'abord, le ventre, les plis et les creux en dernier.
- Peau trempée (`skin.gdshader`) : couleur × 0,5 et saturée à 1,35 (`pelage-et-cuir-mouilles.md` : la moitié de la clarté reste), vernis 0,15 à 0,70 par nappes, grain noyé, filets qui ruissellent sur les flancs ; ce qui regarde le ciel prend une lueur douce, éteinte la nuit.
- Pelage : un corps à poil trempé n'a ni goutte, ni filet, ni vernis ; sa teinte tombe de moitié, ses touffes s'affinent et se collent.
- Crins et appendices : collés en mèches (`CUSTOM0`), raccourcis de 20 % environ, couchés, sombres. Paupières : couleur × 0,45.
- Ailes (`wing.gdshader`) : couleur × 0,45, saturation 0,9, de l'attache (sèche d'abord) au bord libre ; `ROUGHNESS` 0,34, `SPECULAR` 0,18, reflet du soleil resserré. Un reflet large blanchissait la toile.
- La buée part en une bouffée par expiration (deux émetteurs en alternance, 12 particules, 1,3 s), restée dans l'air derrière le corps ; taille `hip_height` × 0,28, opacité 0,5 à 0,65, à moins de 15 m, hors de l'eau.
- La nuit est lue sur la luminosité du ciel.

## Couleurs

- Zones vives (`color_flush`, `flush_zone`, nuls par défaut) : gorge et bas des flancs prennent `color_flush`, le dos se densifie, les tissus fins foncent. Bords bruités.
- `flush_for` (préréglage) : le fond auquel la zone vive est liée. Une robe d'éditeur qui change le fond l'éteint (`living_skin.gd`).
- Faune (`Looks.dyed`) : saturation et clarté du tirage relevées (`_vivid`), saturation plafonnée à 0,62 sur les teintes chaudes et 0,52 sur les bleus (ni rouge orangé de danger, ni jaune d'objectif) ; les teintes froides sont éclairées plutôt que saturées, car la saturation seule les noircit.
- Iris plafonné à 0,62.
- Rayons et longerons d'aile (`ray_at`, rempli dans `LivingSkin.dress`) : le motif du corps s'efface sur le premier tiers depuis la racine, puis le tube reste uni (il faisait un pointillé).

### Plancher de clarté

Rien sur un corps n'est plus noir que ce qui existe : un pelage noir réel rend 3 à 4 % de la lumière, un brun 11 à 12 % (`robes-et-raccords.md`, « Clarté des robes »). Plus bas, un corps à l'ombre n'est plus qu'une silhouette.

- `coat_tones.gd` (`legible`) remonte une apparence entière : fond, ventre, touche vive, visage et pointe du duvet à 4 % de clarté linéaire au moins ; marques, bords, voile et pied du duvet à 2 %. Les yeux et les creux dessinés par le shader gardent leurs noirs.
- Appelée aux deux seules portes par où une couleur entre dans une matière : `LivingSkin.dress` (peau, duvet, paupières, pièces) et `VeilSheet._color`. Préréglages, robes de la Trame et bêtes tirées y passent donc toutes ; un corps nouveau n'a rien à faire.
- La teinte est gardée. Sous une fois et demie le plancher, les clartés sont resserrées au tiers, sans être coupées : deux sombres distincts le restent.
- **Contrôle** : `robe_check.gd`, sur toutes les robes de tous les corps et 400 bêtes à graine fixe, dont une sur quatre presque noire.
- **La nuit**, le plancher ne fait pas de lumière : le corps se détache par la lune et ses lueurs.

## Une pièce prend la robe (spec 023, règles 13 et 14)

Une seule fonction, `coat_tones.gd` (`of`), déduit les teintes de la peau (`look["skin"]`). `LivingSkin.dress` la donne aux organes (`Organs.wear`) avant de les poser ; une robe choisie passe par `Robe.apply`, qui change la peau, et le corps repousse avec ses organes. Une pièce nouvelle lit `_tones` et n'écrit aucune couleur.

| Teinte | Ce que c'est | Qui s'en sert |
|---|---|---|
| `base` | le fond, donc la peau au pied de la pièce | racine de toutes les pièces, bulbes |
| `dark` | le fond × 0,62, plus saturé, jamais sous 0,2 de clarté ni sous le plancher des marques | bout de la crête, veines, bord du visage du mât |
| `light` | le fond aux 55 % vers le ventre | bout des antennes, tige, filaments, perle |
| `throat` | le ventre, mêlé à la touche vive selon sa force | poche de gorge et pied des branchies du bas, qui prolongent la touche ; celles du haut glissent vers `base` |
| `flesh` | le ventre aux 65 % vers le sang de la peau, saturation 0,5 et clarté 0,6 au plus | bout des branchies, sans lueur |
| `accent`, `glow` | la touche vive ; la même, en lumière | lueur du leurre et des bulbes |

- **Touche vive** : celle du préréglage si la peau la montre, sinon le fond plus franc (`accent_of` : saturation 0,6 à 0,75, clarté 0,6 à 0,8). Les six teintes de la Trame la portent maintenant (`flush_zone` 0,55) : franche à la gorge, à peine au bas des flancs, et jamais sur une patte ni un mât (`skin.gdshader` l'éteint où le membre est mince). La robe héritée de l'Éventail suit la règle : corps pourpre sombre, marbrures de la même teinte, roux à la gorge seulement, comme le collier d'une roussette (décision 158).
- **Lueurs** du corps du joueur : 8 % de leur force en plein jour (`DAY_GLOW`), toute leur force la nuit. L'ombre d'un rocher à midi compte comme le jour : le shader ne la connaît pas, seul l'œil s'y adapte.
- **Hors de la règle** : la chasseuse garde ses crins et ses braises (signal de danger), les trois héritages (lichen, veilleur, pâle) leurs couleurs écrites. L'antenne de la chasseuse (hors braise) et le visage du mât, faits par les outils communs, suivent la robe.
- **Contrôle** : `godot --headless --path godot --script res://creature/build/robe_check.gd` (aucune couleur écrite ; relevé des familles de teintes vives).
- **Vu en jeu** (26/12, monde ouvert, 1080p, « élevé », deux robes, même pose avant et après) : crête, branchies et lanterne tiennent au corps ; la nuit, la lanterne éclaire le sol à la teinte de la robe, plus en turquoise. Le `juge` a refusé la première version (crête grise, orange sur plus de la moitié du corps, bout du museau gris) ; reprise le même jour. La crête était grise parce que sa lumière suivait la direction de pousse : une voile (`ribs` > 0) prend maintenant sa vraie face. Reste la forme des pièces, plates et posées : lot R9 de la spec 023.
- Connu : sur un visage de mât, `_on_face` impose un iris ambre, même si un autre iris est choisi dans la Trame.

## La voilure

`wing.gdshader` (ailes en étoffe), `veil.gdshader` (nageoires, palmures), motifs et couleur partagés dans `wing_coat.gdshaderinc`.

- **Motif** (`motif`, envoyé par `trame_robe.gd`) : 0 hérité (bandes), 1 uni, 2 ronds (maille 34 cm), 3 bandes en travers des rayons (28 cm), 4 filet sombre (maille 19 cm), 5 points (6,5 cm). Trois tons (demi-ton, marque, liseré) aux bords déchirés par le bruit des veines ; serré près du corps, plus ouvert vers le bout ; les rayons et les veines le coupent et le décalent. Sous quelques pixels, il devient sa teinte moyenne.
- **Raccord et fond** (`hide_pull`, robe choisie ou voile sans couleurs à soi) : le fond est ramené à 80 % vers la couleur de la peau, sa luminance linéaire bornée aux trois quarts de celle de la peau (0,30 en Sable), racine assombrie, bord externe sombre et déchiré (5 à 12 % de l'aile). La toile part de la peau sur une lisière bruitée.
- **Matière** : veines marquées et densité inégale ; la lumière traversante est saturée et arrêtée par les marques et le bord.
- **Ocelles** : un ou deux par aile (rang du panneau), de tailles inégales, halo dans le ton de la toile ; moitié moins forts sous un motif choisi.
- **Repliée** : plis à 0,4 de leur profondeur ; motif agrandi (bandes larges, ronds rares) et ni coupé ni décalé par les rayons.

## Ce qu'une espèce partage

`LivingSkin.dress` ne refait pas pour chaque bête ce qui ne dépend que de sa peau. Un lot par peau, douze au plus (`KITS_KEPT`), la plus anciennement servie part ; vidé à la fermeture (`_close`).

| Dans le lot | Ce que c'est |
|---|---|
| `meshes` | le maillage de peau envoyé à la carte, commun à toutes les bêtes de l'espèce |
| `grid` | les sommets rangés par case, pour `Organs.nearest` et `Organs.within` |
| `spots` | autour de chaque œil : sommet le plus proche, attributs de la joue pour la paupière |

- **Clé** : l'empreinte des tableaux reçus (`vertices`, `coat`), pas la recette. Deux corps d'une recette dont la peau diffère (ébauche et cuit, autre motif) ont donc deux lots. Le maillage a sa clé à lui (`bones`, `life`...) : `VeilRig.add_bones` réécrit les os d'un corps ailé, l'éditeur range sa pousse dans `life`.
- Rien de ce qui est gardé n'est modifié ensuite. Matières, squelette, `Skin` et organes restent propres à chaque bête.
- **En fond** : `prepare_ahead(données, apparence, avec_maillage)` fait ce travail dans un fil et rend un billet, `ready`. `prepare_here` sert à un appelant déjà dans un fil. Un corps posé avant la fin prépare tout lui-même, sans attendre.
- **Buée** : volute, fondu et gonflement sont communs à tous les corps (`_brew`).
- **Pelage** : la maille des touffes n'est posée qu'à moins de 10 m au-delà de `down_range` (35 m par défaut) et retirée passé 20 m (45 m), dans `_wear_down`. Le moteur garde une copie animée des touffes par corps, même quand ils sont hors de portée.

## Bancs de la peau et des ailes

Fenêtre 1080p, avec le jeton des fenêtres.

- `godot/locomotion/skin_shot.tscn -- --out=<dossier> [--site= --hour= --weather= --quality= --only=heir,robe,runner,plunger]` : joueur hérité, joueur « Roux + Taches », Coureuse, Aplomb posé ; 3 m, 15 m, 3 m trempé, et les paires avec et sans corps qui donnent le masque de mesure. L'Affût n'y est pas : sa pose part à 8 m du point posé (cause non établie).
- `godot/locomotion/wing_shot.tscn` (`--fixed-fps 60 -- --shots=<dossier> [--tint=1..6] [--cost]`).

## Limites de la peau et des ailes

- À 15 m, aile repliée, on ne distingue pas les motifs ; les mouchetures n'y sont qu'une teinte.
- Ailes ambre en plein soleil, rayons raides ; dos encore ternes (joueur hérité, Roux) ; brillance mouillée faible ; l'Aplomb fait un peu céramique peinte.
- Peau sans coutures d'UV (tout est calculé sur la pose de repos) ; mais le grain saute d'un os au suivant : une arête droite, en triangle, se voit de près au genou (vu le 25/12, `out/essaim/dir-creatures/chair-2/verif/plis-1.jpg`), pas corrigé.
- Coût : peau 14,4 à 14,6 ms par image avant comme après ; ailes non mesurées. À confirmer au calme.
- Non regardés dans l'état final : contre-jour, ailes mouillées en Roux, vue de l'éditeur, le jeu lui-même.

## Crête, pelage, chairs

- Crête et crins : brins fins et inégaux, couchés par la vitesse, hérissés à l'alerte.
- Pelage (`fur.gd`) : tout ou rien. Un corps à poil a toute sa peau peinte en poil couché (`fur`, `nap` de `skin.gdshader`) et des touffes par-dessus (`down.gdshader`) là où le poil dépasse 9 mm ; un corps à écailles, à cuir ou nu n'en a aucune. Longueur par os (dos, garrot, nuque et queue longs ; ventre 0,3 ; jambe 0,2 ; pied 0,08 ; museau 0,07), mêlée par les poids. Densité tirée de l'aire de peau : 4,4 épaisseurs, 76 000 sommets au plus (9 500 à 12 600 touffes). Couleur calculée à la racine comme celle de la peau : un changement du pigment dans `skin.gdshader` se reporte dans `pigment_at`. Au loin, moins de touffes, toujours les mêmes, et plus larges ; elles rentrent dans la peau avant `down_range`. Le bout est tramé par pixel et par image : il compte sur FSR 2. Dans une vue sans anticrénelage temporel (éditeur, portrait), il garde un grain fin.
- Leurre : la perle luit à la couleur de la touche vive, à peine le jour, plus pâle quand on a faim ; sa lampe n'éclaire l'eau et la roche que la nuit (`Organs.night`, donné par `LivingSkin.weather`).
- Chairs : ventre, gorge et cuisses retardent sur leur os ; la peau fronce aux articulations pliées, par plis fins et rompus (larges, réguliers et noirs, ils cerclaient les pattes d'anneaux ; adoucis le 25/12).
- Réception d'un saut ou d'un vol : les chairs continuent de descendre (`impact`, vitesse × 1,6) et le corps se tasse (`squash`, de -0,07 à 0,12 × `hip_height`).
- Ébranlement (`jolt`, dans `Creature._land`) : ressort peu amorti (raideur 360, frein 5,5, environ 3 Hz), borné à 0,12 × `hip_height` ; ventre, gorge et cuisses tombent et rebondissent, l'échine tient.

## Réglages

| Quoi | Où |
|---|---|
| Couleurs, écailles, plis, mouillure de base, œil, pelage (`down` : 0 non, 1 oui ; `down_length`) | `skin_presets.gd` |
| Touffes : largeur sur longueur (`ASPECT`), motif suivi sur la longueur (`ALONG`), touffes couchées du ventre (`HUNG`), plafond de sommets (`MOST`) | `fur.gd` |
| Uniformes de la peau et de l'œil | en tête des shaders |
| Vitesse de mouillage et de séchage | `creature.gd`, `_weather_step` |
| Rebond à la réception | `creature.gd`, `_land` |
| Débattement des chairs | `soft_flesh.gd`, `setup`, et `soft.rs` |
| Distance du pelage | réglage vidéo `down_range` (25 m par défaut) |

## Cuticule des arthropodes (lot R4, 26/12)

La matière `plates` d'une stature `crown`, `hexapod` ou `myriapod` devient, dans Godot seulement, une cuticule : ni écailles ni pavage, des coupures aux seules limites de segments et articulations. Rien ne change dans la recette. `tatou` et `tortoise` ont leur propre dessin (section suivante). À `cuticle = 0`, le shader rend la même image qu'avant : antilope identique au pixel sur trois vues au studio, aux quatre prises de la cuticule. Pas confirmé depuis l'ajout de `armour` : à la prise des plaques l'antilope était ailleurs dans la scène, et le sol changeait aussi. À la lecture, tout le code ajouté est sous condition ou multiplié par un.

- **Où couper** (`godot/creature/scripts/cuticle.gd`) : lu sur le plan du corps. Scolopendre et cloporte, un arceau par paire de pattes ; scorpion, le dos en arceaux et chaque anneau de queue ; fourmi et mante, l'abdomen ; coléoptère, deux élytres (corps à six pattes, sans taille fine, avec un creux avant le pronotum) ; araignée, l'abdomen d'un bloc.
- **Sans dents de scie** : chaque os porte une abscisse, et le shader la mêle par les poids de la peau. Couper sur l'os dominant du sommet crantait les bords. Là où membre et tronc se partagent la peau, aucune coupure.
- **Les hanches soudées suivent les arceaux du tronc** (`host`).
- **Toutes les longueurs sont des parts du corps** (article, hauteur de hanche), jamais des mètres.

| Uniforme | Effet | Réglé par |
|---|---|---|
| `cuticle` | 0 : rien ; 1 : cuticule | `COVERS["cuticle"]` |
| `cuticle_grain` | grain fin d'une cuticule mate | tirage (`depth_pm`), 0,20 pour l'araignée |
| `hatch` | piqûres, microrayures, éclat inégal | 1 vernie, 0,5 mate |
| `color_cuff` | liseré au bord des articles, dans le ton du fond | robe éclaircie, un dixième d'accent |
| `color_base` | plafonné à une clarté de 0,42 : plus clair, l'élytre faisait porcelaine | `CUTICLE_BRIGHTEST` |
| `plate_mark` | par segment : 1 bande, 2 tache, 3 deux taches | motif de la robe |
| `shell`, `span`, `host` | coupures, abscisses et porteurs, os par os | `cuticle.gd` |
| `elytra`, `folium` | où finissent les élytres (plus sombres que le pronotum, striés) et l'abdomen d'araignée (file de losanges flous) | `cuticle.gd` |
| `dry_roughness` | 0,21 à 0,35 vernie, 0,64 à 0,74 mate | tirage (`gloss_pm`, `density_pm`) |

Dans le shader : dos plus sombre que les flancs, bord arrière de chaque plaque plus sombre, poussière dans les coupures. Coût non mesuré (décision 119) : un mélange de quatre os par sommet et un semis de cellules par pixel, seulement sur ces corps.

Défauts connus au 27/12 (quatre prises au studio, `R4-cuticule-4.jpg` ; pas vu en jeu, ces bâtis sont fermés au tirage) :

- Taches du cloporte recalculées après la quatrième prise, revues entières à celle des plaques (`R4-plaques.jpg`).
- Poils de l'araignée : retirés, 9 000 brins étaient animés sans se voir. À reprendre avec le pelage.
- Paupières de l'araignée, et du duvet là où on n'en attend pas : à regarder à R11.
- Cloporte déchiré au départ des pattes, avec de petits trous : le maillage nu l'est déjà, la peau n'y peut rien (lot R11, dans la chair).
- Formes, pour R11 : cloporte en étoile autour des pattes, boule du scorpion trop grosse, bosses des hanches le long des élytres, yeux de vertébré, pattes finies en pied, pinces trop petites.

## Cuirasse du tatou et carapace de la tortue (lot R4, 27/12)

`plates` ne donne plus de pavage au hasard. Dans Godot seulement, la stature `armoured` (`tatou`, seul de sa stature) devient `banded` et la stature `squat` (`tortoise`, seule à plaques de la sienne) devient `scuted`. Référence : [`tatou-et-tortue.md`](../references/tatou-et-tortue.md). La recette ne change pas. Une autre bête à plaques garderait le pavage `COVERS["plates"]`, mais aucune n'arrive jusque-là : le tirage n'en a pas d'autre, et les chasseurs de l'Affût (`lurker`) ne passent pas par `species()`. Plus personne ne dessine donc ce pavage.

- **Tatou** : boucliers d'épaules et de croupe en petites écailles rangées, 3 à 9 bandes entre les deux (`density_pm`), queue annelée, petites écailles sur la tête et le bas des pattes, ventre et haut des pattes nus.
- **Tortue** : cinq écussons au milieu du dos, quatre de chaque côté en quinconce, une rangée au bord ; le reste comme le tatou. Son bâti n'a que cette matière.
- **Où** (`cuticle.gd`, `shields`) : tout vient du tronc, des ceintures et de la nuque, au repos. Le dessin suit donc la peau quand le corps plie.

| Uniforme | Effet |
|---|---|
| `armour` | 0 : rien ; 1 : tatou ; 2 : tortue |
| `hull` | avancée de l'arrière et de l'avant de la coque, hauteur de son axe, angle de son bord |
| `dome` | demi-largeur, hauteur sur l'axe, écailles sur un tour (54), longueur d'une rangée ou largeur d'un joint |
| `bands` | début et fin des bandes, leur nombre, relief en mètres |
| `naked` | nuque, hauteur où la patte s'écaille, longueur d'un anneau de queue |
| `bare_row` | ventre nu du tatou : écart de deux rangées de verrues, en mètres ; 0 : rien (tortue, toutes les autres) |

**Ventre du tatou** (01/01/2027, **vu en jeu** de jour, sur une bête morte de 25 kg : teinte, plis et plages réussis ; verrues réduites et coque corrigée depuis, pas encore revues). Il était blanc et lisse pour deux raisons : la robe donne au dessous la teinte du dos éclaircie, à demi-saturation, donc un gris-bleu clair ; et la peau nue n'avait ni pli, ni verrue, les écailles s'y éteignant. Maintenant, vivant comme mort :

- **Teinte** : `BARE_BELLY`, rosée et un peu jaune, où la robe n'entre que pour `BELLY_OF_COAT` (`skin_presets.gd`) ; des plages grisâtres et jaunâtres, plus foncée vers la coque et aux aines (`skin_pixel.gdshaderinc`, `bare_col`).
- **Relief** (`bare_warts`, `skin_body.gdshaderinc`) : verrues en rangées travers mal tenues, de tailles et d'écarts inégaux, un tiers ou plus manquent ; plis mous en travers, plus serrés aux aines et aux aisselles ; un pli rompu au milieu. Essayé et retiré : trois poils pâles par verrue, qui se lisaient comme des griffures en pattes d'oie.
- **Coque** : la teinte du ventre s'arrête à son bord (`belly` annulé sous `shield`).
- **Distance** : les verrues se lisent de près, les plis et les plages à 8 m ; chacun s'éteint avant le pixel.
- **Régler** : `BARE_ROW` (`cuticle.gd`, part de la demi-largeur du tronc) grossit ou resserre tout le dessin.
- **La tortue n'est pas touchée** : elle gît sur le ventre, et il lui faut un plastron à écussons, pas une peau molle.
- Lu : [Animal Diversity Web](https://animaldiversity.org/accounts/Dasypus_novemcinctus) (dessous sans cuirasse, plus pâle, un peu jaune) et [Missouri](https://mdc.mo.gov/discover-nature/field-guide/nine-banded-armadillo) (poils sur la peau molle du dessous). Les verrues en rangées viennent de la demande, aucune source lue ne les décrit. Coût non mesuré : deux bruits par pixel de peau nue, et un tirage de verrue de près.

Vu au studio le 27/12 : deux tatous, deux tortues, de profil, de dos et au pas ; pas encore en jeu. Reste : la rangée du bord de la tortue s'interrompt sur les cuisses, son cou et ses pattes sont trop longs pour une tortue (à reprendre au lot des bâtis), le tatou garde la teinte tirée, parfois verte, et l'un des deux (graine 3) a des pointes à la croupe (à reprendre au lot des bâtis).

Rugosité 0,60 à 0,70 ; le tatou est toujours uni, la tortue unie ou sous un filet, à 65 % (`worn_by`, `looks.rs`) ; `deal` sert ces deux bâtis avant les autres bêtes du pays. Essayé et retiré le 01/01 : de grandes plaques sur la tortue, qui coupaient les écussons au hasard. Vu en image (planche `planche-cuirasses-2.jpg`, même dossier `allure/l6`) : le filet va bien à la tortue sombre ; sur la claire il se lit peu, et la moyenne tourne au rose au soleil (fond brun rouge), à reprendre. Suite possible : un motif aligné sur les écussons, comme le cœur noir de ceux d'Hermann. Coût non mesuré : quatre calculs du dessin par pixel, sur ces deux bâtis seulement, et un seul au loin.

**Au loin**, un dessin plus fin que le pixel scintillerait en marche : écailles, bandes, anneaux de queue et bord de coque se fondent dans leur valeur moyenne. Les bandes du tatou, plus larges, deviennent une onde douce ; les joints de la tortue s'élargissent au pixel et pâlissent d'autant. Pas encore regardé en image.

Un corps qui ne se lit pas (sans plan, sans pattes, un os de longueur nulle) garde une peau sans cuticule ni cuirasse.

## Tenu, pas tenu (planche B3, bancs `c3` ailée et `c9` chasseuse)

| Critère | État |
|---|---|
| Corps sec, à moitié, mouillé distincts à 6 m | tenu sur le corps ; les ailes de `c3` se distinguent surtout sec contre mouillé |
| Ailes mouillées plus sombres et saturées | tenu sur `c3`, repliées ; **ouvertes, non capturées** |
| Buée visible, traîne en course | tenu sur les images fixes |
| Chair à l'atterrissage | visible sur `c9`, à peine sur `c3` ; non montré en film |
| Silhouette de `c9` | **pas tenu** : une longue bande s'étire depuis le corps (pâle une fois mouillée), absente de la planche de 15 h 25 ; cause non cherchée |

Coût : 5,6 à 8,8 ms de GPU sur la dernière série du banc (`--shots=wet`), sec et mouillé du même ordre ; la série précédente montait à 13,8 ms, sec compris. Mesures bruitées, pas de comparaison avant et après.

## Limites et reste à faire

- **Le motif d'une bête déjà rencontrée n'est pas dans sa fiche** : elle garde le corps, les deux teintes, la clarté et la
  graine. Le plan du motif, son échelle, ses signes, la gorge et l'œil se recalculent à chaque ouverture avec les tables du
  jour (`shares` et `marks`, `robe.rs`). **Toute** retouche de ces tables, pas seulement celle du 01/01, change donc la robe
  des bêtes connues. À régler avant la sortie, avec le bestiaire : écrire le motif et l'œil dans la fiche, et donner à `deal`
  les cases déjà prises.
- La bande de `c9` : à trouver (toile ou appendice).
- Ailes ouvertes mouillées, en vol : à capturer.
- Chair à l'atterrissage : à montrer en film.
- Têtes « reptile » de près.
- Peau mouillée et vue sous l'eau : à vérifier sur la rive.
- La recette n'a pas de gène de couleur : les préréglages en tiennent lieu.

## Avant sans museau (lot S3, 22/12 au soir)

`skin.gdshader` ne peint plus de narines, sauf si l'apparence met `"nostrils": true` (aucune ne le fait). Quand au moins deux yeux sont sur pédoncules (Éventail, Aplomb), `living_skin.gd` (`_siphon`) pose à la place de la gueule une fente verticale aux lèvres sombres plissées (uniformes `siphon`, `siphon_color`) ; le souffle en sort. Limites : de trois quarts le bout reste un renflement rayé ; à 10 m le motif ne se lit presque plus ; la géométrie du bout du tronc (Rust) n'a pas changé. Planches : `out/essaim/dir-creatures/lot-s3/planche.png` (lèvres encore claires), `lot-s1/planche.png` (lèvres assombries, état commité).
