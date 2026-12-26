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
| `godot/creature/shaders/` | `skin`, `eye`, `down`, `appendage`, `sac` |
| `godot/locomotion/creature.gd` | météo, mouillure, froid, souffle, réception |
| `godot/locomotion/soft_flesh.gd` | chairs molles et plis |
| `godot/locomotion/flesh.gd` | capsules du corps, pour que voiles et organes ne le traversent pas |

La géométrie de la peau, le motif et les creux sont calculés en Rust (`creature_mesh`), dans un fil (`grow_skin`, `skin_ready`, `take_skin`).

## Voir

- Banc qui marche : `godot/scenes/locomotion_proof.tscn` (voir [bancs](creatures-bancs-et-planches.md)).
- `godot/scenes/creature_proof.tscn` montre des peaux **fixes** précalculées (`godot/creature/meshes/`), pas les corps qui marchent.

## L'œil

- Un globe et des paupières par œil, portés par l'os de l'œil, enfoncés dans la peau.
- Sclère sombre, iris fibreux, pupille réglable (`pupil` : fente, barre, rond).
- Éclat de nuit (`shine`, `shine_tone`, `night`), visible selon l'angle.
- La paupière porte le grain de la joue, avec une fente sombre quand elle est close.
- Clignement irrégulier, plus rapide à l'alerte (`organs.gd`, `live`).
- La chasseuse : fente verticale et éclat rouge-orangé (dans `_add_eyes`).
- Une orbite par œil dans la peau, 8 au plus (`MAX_ORBITS`, tableau `orbits`).

## Mouillé, froid, météo

| Fonction | Effet |
|---|---|
| `Creature.set_rain(0..1)` | force la pluie sur ce corps ; négatif : lue sur la météo de la scène |
| `Creature.set_cold(0..1)` | force le froid ; négatif : déduit de la température (buée sous 9 °C) |

Aucun script commité n'appelle ces deux fonctions : la rive passe par sa météo, que le corps trouve seul.

- `soak` monte vite dans l'eau, lentement sous la pluie, redescend ensuite. Le dos et ce qui regarde le ciel sèchent d'abord, le ventre, les plis et les creux en dernier.
- Peau trempée (`skin.gdshader`) : couleur × 0,36 et saturée à 1,35, vernis 0,15 à 0,70 par nappes, grain noyé, filets qui ruissellent sur les flancs ; ce qui regarde le ciel prend une lueur douce, éteinte la nuit.
- Duvet, crins et appendices : collés en mèches (`CUSTOM1` / `CUSTOM0`), raccourcis de 20 % environ, couchés, sombres. Paupières : couleur × 0,45 ; duvet : × 0,55.
- Ailes (`wing.gdshader`) : couleur × 0,45, saturation 0,9, de l'attache (sèche d'abord) au bord libre ; `ROUGHNESS` 0,34, `SPECULAR` 0,18, reflet du soleil resserré. Un reflet large blanchissait la toile.
- La buée part en une bouffée par expiration (deux émetteurs en alternance, 12 particules, 1,3 s), restée dans l'air derrière le corps ; taille `hip_height` × 0,28, opacité 0,5 à 0,65, à moins de 15 m, hors de l'eau.
- La nuit est lue sur la luminosité du ciel.

## Couleurs

- Zones vives (`color_flush`, `flush_zone`, nuls par défaut) : gorge et bas des flancs prennent `color_flush`, le dos se densifie, les tissus fins foncent. Bords bruités.
- `flush_for` (préréglage) : le fond auquel la zone vive est liée. Une robe d'éditeur qui change le fond l'éteint (`living_skin.gd`).
- Faune (`Looks.dyed`) : saturation et clarté du tirage relevées (`_vivid`), saturation plafonnée à 0,62 sur les teintes chaudes et 0,52 sur les bleus (ni rouge orangé de danger, ni jaune d'objectif) ; les teintes froides sont éclairées plutôt que saturées, car la saturation seule les noircit.
- Iris plafonné à 0,62.
- Rayons et longerons d'aile (`ray_at`, rempli dans `LivingSkin.dress`) : le motif du corps s'efface sur le premier tiers depuis la racine, puis le tube reste uni (il faisait un pointillé).

## Une pièce prend la robe (spec 023, règles 13 et 14)

Une seule fonction, `coat_tones.gd` (`of`), déduit les teintes de la peau (`look["skin"]`). `LivingSkin.dress` la donne aux organes (`Organs.wear`) avant de les poser ; une robe choisie passe par `Robe.apply`, qui change la peau, et le corps repousse avec ses organes. Une pièce nouvelle lit `_tones` et n'écrit aucune couleur.

| Teinte | Ce que c'est | Qui s'en sert |
|---|---|---|
| `base` | le fond, donc la peau au pied de la pièce | racine de toutes les pièces, bulbes |
| `dark` | le fond × 0,62, plus saturé, jamais sous 0,2 de clarté | bout de la crête, veines, bord du visage du mât |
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
- **Duvet** : la maille n'est posée qu'à moins de 10 m au-delà de `down_range` (35 m par défaut) et retirée passé 20 m (45 m), dans `_wear_down`. Le moteur garde une copie animée des brins par corps, même quand ils sont hors de portée.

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

## Crête, duvet, chairs

- Crête et crins : brins fins et inégaux, couchés par la vitesse, hérissés à l'alerte.
- Duvet : sur le dos et la nuque seulement, planté dans la peau, coupé au loin.
- Leurre : la perle luit à la couleur de la touche vive, à peine le jour, plus pâle quand on a faim ; sa lampe n'éclaire l'eau et la roche que la nuit (`Organs.night`, donné par `LivingSkin.weather`).
- Chairs : ventre, gorge et cuisses retardent sur leur os ; la peau fronce aux articulations pliées, par plis fins et rompus (larges, réguliers et noirs, ils cerclaient les pattes d'anneaux ; adoucis le 25/12).
- Réception d'un saut ou d'un vol : les chairs continuent de descendre (`impact`, vitesse × 1,6) et le corps se tasse (`squash`, de -0,07 à 0,12 × `hip_height`).
- Ébranlement (`jolt`, dans `Creature._land`) : ressort peu amorti (raideur 360, frein 5,5, environ 3 Hz), borné à 0,12 × `hip_height` ; ventre, gorge et cuisses tombent et rebondissent, l'échine tient.

## Réglages

| Quoi | Où |
|---|---|
| Couleurs, écailles, plis, mouillure de base, œil, duvet (`down`, `down_length`) | `skin_presets.gd` |
| Uniformes de la peau et de l'œil | en tête des shaders |
| Vitesse de mouillage et de séchage | `creature.gd`, `_weather_step` |
| Rebond à la réception | `creature.gd`, `_land` |
| Débattement des chairs | `soft_flesh.gd`, `setup` |
| Distance du duvet | réglage vidéo `down_range` (25 m par défaut) |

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

- La bande de `c9` : à trouver (toile ou appendice).
- Ailes ouvertes mouillées, en vol : à capturer.
- Chair à l'atterrissage : à montrer en film.
- Têtes « reptile » de près.
- Peau mouillée et vue sous l'eau : à vérifier sur la rive.
- La recette n'a pas de gène de couleur : les préréglages en tiennent lieu.

## Avant sans museau (lot S3, 22/12 au soir)

`skin.gdshader` ne peint plus de narines, sauf si l'apparence met `"nostrils": true` (aucune ne le fait). Quand au moins deux yeux sont sur pédoncules (Éventail, Aplomb), `living_skin.gd` (`_siphon`) pose à la place de la gueule une fente verticale aux lèvres sombres plissées (uniformes `siphon`, `siphon_color`) ; le souffle en sort. Limites : de trois quarts le bout reste un renflement rayé ; à 10 m le motif ne se lit presque plus ; la géométrie du bout du tronc (Rust) n'a pas changé. Planches : `out/essaim/dir-creatures/lot-s3/planche.png` (lèvres encore claires), `lot-s1/planche.png` (lèvres assombries, état commité).
