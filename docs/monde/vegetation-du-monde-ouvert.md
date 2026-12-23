# La végétation du monde ouvert

Écrite le 23/12/2026 par `dir-son` (végétation), rien n'est codé. Complète la [spec 017](../specs/017-monde-ouvert.md) de `dir-monde`, qui fixe les douze biomes et les planchers par kilomètre carré : ici, **quelles plantes**, où, et ce que cela coûte. En cas d'écart, la spec 017 l'emporte.

Repères : **[M]** compté ou calculé depuis le code ; **[S]** source citée ; **[R]** réglage de départ, choisi, à corriger sur image.

## Pourquoi c'est vide aujourd'hui

Lu dans `cover.gd` et `place.gd` :

1. **Un nombre fixe d'arbres** : 430 arbres et 1 160 buissons au plus dans un carré de 370 m, soit 31 arbres à l'hectare au mieux [M]. Le plancher de la forêt dans la spec est de 200 à l'hectare : **six à sept fois plus**.
2. **Cinq lieux sur dix n'ont aucun arbre au-delà de 186 m** (`far_woods` à 0 : `meltwater_pool`, `chimneys`, `brine`, `white_lagoon`, `iridescent_slick`) [M].
3. Ailleurs, le semis lointain s'éclaircit dès 31° de pente, s'arrête à 45°, et **rien ne remplace l'arbre** : ni pin couché, ni buisson, ni herbe haute. C'est la montagne nue que Tom a vue.
4. Le semis lointain fait 80 000 tirages (128 000 au plus) pour 1 900 hectares : environ 40 arbres à l'hectare avant tout filtre [M].
5. **Trois essences d'arbres et deux buissons** pour toute la planète, deux variantes chacun, une seule écorce (`mat_7`).

## La règle : ce que l'arbre perd, une autre strate le prend

Chaque point de terre reçoit une couverture totale, partagée entre des strates. Quand une strate recule, la suivante prend sa part ; le sol nu n'est jamais un oubli mais une matière choisie (vire, éboulis vif, sel, lave fraîche).

`part(strate) = biome × pente × altitude × eau × tache de bruit`, puis on normalise. Toutes les entrées existent déjà dans les cartes du terrain, sauf l'altitude rapportée à la limite des arbres.

### Selon la pente [R]

| Pente | Arbres | Arbustes, bois rampant | Herbes, fougères | Mousse, lichen | Ce qu'on voit |
|---|---|---|---|---|---|
| 0 à 20° | 100 % | selon biome | selon biome | sous le couvert | forêt ou pré |
| 20 à 35° | 100 % à 70 % | monte | monte | pierres | forêt de pente, troncs courbés au pied |
| 35 à 50° | 30 % à 5 %, sur replats | **maximum** | touffes sur ressauts | faces à l'ombre | fourré, arbres isolés accrochés |
| 50 à 70° | un par vire | dans les failles | touffes des vires | **30 à 60 %** | paroi rayée de vert par ses vires |
| plus de 70° | 0 | rare | rare | coulures sombres, disques | roche, mais jamais unie |

Accord avec la règle 13 de la spec : forêt pleine sous 35°, pas de face nue de plus de 60 × 60 m.

### Selon l'altitude

La limite des arbres suit la température : 6,4 °C de moyenne sur la saison de végétation [S : `science-du-monde.md` 3.2]. Dans le monde condensé, elle se lit dans la carte de climat, jamais dans une altitude fixe.

| Étage | Contenu [R] |
|---|---|
| Sous la limite | l'essence du biome, puis des résineux dans les 30 % du haut |
| Bande de limite, 40 à 60 m de dénivelé condensé | arbres de 1 à 3 m, tordus, en drapeau sous le vent, par bosquets ; bois mort blanchi |
| Au-dessus, premier étage | bois rampant (pin couché, genévrier, saule nain), 30 à 50 % du sol |
| Deuxième étage | pelouse rase, coussins, fleurs ; éboulis à touffes |
| Sommet | mousses et lichens. Sur les éboulis alpins réels ils couvrent 5 à 40 % du sol, les plantes à fleurs moins de 5 % [S1] |

### Selon l'eau

Hauteur au-dessus des basses eaux, pas distance [S : `science-du-monde.md` 3.1] : roselière de −0,5 à 0,5 m, prairie humide de 0,3 à 1 m, fourré de saules de 0,6 à 2 m, forêt au-dessus de 2 m [R]. Dans les biomes secs, le vert dessine les ravins : c'est ce qui guide vers l'eau.

## Les douze biomes

« Déjà là » : utilisable en changeant teinte et taille. « Manque » : à fabriquer, dans l'ordre d'effet.

| Biome | Ce qu'on y trouve vraiment | Déjà là | Manque |
|---|---|---|---|
| Banquise, glacier | rien ; mousses et lichens sur les rochers qui percent ; algues roses sur la neige | lichens (refaits le 23/12), pierres | neige teintée, bois flotté au bord |
| Toundra | bouleau nain et saule nain rampants, camarine, airelles, linaigrettes, lichens en tapis, sphaigne | baies, lichens, tapis bas | **bois rampant**, linaigrette, tapis de lichen continu |
| Taïga | pins, sapins, épicéas, mélèzes, bouleaux ; sol de mousse, airelles, troncs couchés partout | pin, baies, mousse, champignons | **sapin étroit**, bouleau à écorce blanche, barbes de lichen |
| Forêt tempérée | chêne, hêtre, érable, charme ; noisetier, houx, fougères, lierre, chandelles | feuillu large, feuillu clair, fougère, lierre | **deuxième et troisième écorces**, jeunes arbres serrés, chandelles |
| Forêt humide | arbres à contreforts, palmiers, fougères arborescentes, lianes, plantes posées sur les branches | silhouettes « parasol » et « colonne » | **palmier et fougère arborescente**, lianes, contreforts, grandes feuilles |
| Prairie, steppe | graminées en touffes, armoise, chardons ; saules et peupliers le long de l'eau | pré, roseaux, buissons | **touffes hautes** isolées, armoise grise, fleurs par nappes |
| Maquis | chêne vert, arbousier, ciste, lentisque, genévrier, pin parasol ; sol pierreux | parasol, buissons | **buisson dense en boule**, chêne vert bas |
| Savane | acacias en parasol, herbe de 1 à 2 m, termitières, arbres renversés | parasol, herbe haute | acacia à épines, termitière, tronc bouteille |
| Désert | buissons épars, plantes grasses, acacias dans les lits secs, palmiers aux oasis | buisson, salicorne | **plantes grasses**, palmier, bois sec éolien |
| Marais, mangrove | palétuviers à racines arquées, cyprès chauves, roseaux, nénuphars | roseaux, saule pleureur, racines | **racines arquées**, cyprès à base renflée, feuilles flottantes |
| Littoral | oyat, tamaris, salicorne, pins couchés par le vent, laisses de bois et d'algues | salicorne, moules, laisse de crue | touffes d'oyat, arbre en drapeau, varech |
| Terre volcanique | mousse vive épaisse, lichens, fougères dans les fissures, arbustes pionniers | mousse, fougère | tapis de mousse épais sur blocs |

**Terre de 6200** : les étages sont décalés, pas inventés. Les villes rendues à la forêt portent des arbres dans les joints, des saules et des bouleaux sur les gravats ; les zones irradiées gardent des pins roux et morts debout.

### Bois mort

C'est lui qui fait les recoins. En forêt boréale non exploitée du nord-ouest de la Russie : environ 148 m³ à l'hectare pour l'épicéa, 74 pour le pin ; 227 m³ dans une vieille forêt feuillue de Suède [S2]. Pour le jeu [R], par hectare de forêt : 12 troncs couchés, 6 chandelles, 6 souches, 3 galettes de racines arrachées ; un quart en maquis et en marais ; rien au-dessus de la limite des arbres, sauf le bois blanchi. Existent : tronc couché, branche, racine. La souche est à refaire (`petits-objets-du-monde.md`).

## Ce qu'il faut fabriquer, dans l'ordre

1. **Le semis par strates** dans `cover.gd`, par morceau de terrain, à densité par hectare et non à nombre fixe ; la compensation ci-dessus.
2. **Bois rampant** : un seul modèle couché, trois teintes (pin, genévrier, saule nain). Il habille à lui seul la montagne, la toundra et le littoral.
3. **Sapin étroit** et **arbre rabougri en drapeau**.
4. **Trois écorces** de plus : claire lisse, crevassée brune, blanche à lenticelles.
5. **Buisson dense en boule** (maquis, steppe, pente raide).
6. **Palmier et fougère arborescente** (même construction), puis lianes et racines arquées.
7. Souches, chandelles, galettes de racines ; plantes grasses ; termitières.

Les points 1 à 3 suffisent à supprimer les montagnes nues ; le reste apporte la variété.

## Coût attendu

Rien n'est mesuré. Ce que le calcul dit [M] :

- Les arbres sont dessinés en géométrie jusqu'à 82 m, soit 2,1 hectares. À 200 à l'hectare : **environ 420 arbres en géométrie contre 65 au plus aujourd'hui**. C'est là qu'est le danger, pas au loin.
- Au loin, un arbre est une carte. Un kilomètre de rayon à 200 par hectare : environ 63 000 cartes, du même ordre que le semis lointain actuel.
- Remèdes, dans l'ordre : passer de la géométrie à la carte vers 45 m en forêt dense, où les troncs proches cachent le reste (130 arbres) ; un tirage groupé par essence au lieu d'un nœud par arbre ; les ombres lointaines par la carte ; une carte de bosquet entier au-delà de 400 m.
- Enveloppe proposée [R] : 1,5 ms en « élevé » pour toute la végétation ajoutée. À tenir au lot 4 de la spec 017, mesure avant de généraliser. Si elle casse, on réduit la portée, pas le plancher proche.
- Mémoire vidéo : les écorces et les feuilles neuves s'ajoutent aux tableaux de textures de 1 024 px ; à chiffrer avant le point 4.

## Critères sur image

- Aucune vue de montagne à 200 m avec une face unie de plus de 60 × 60 m.
- À 20 m en forêt, on ne voit pas plus loin que 40 à 60 m entre les troncs.
- Trois essences au moins, trois âges et un bois mort dans toute vue de forêt.
- La limite des arbres se lit comme une bande déchirée, jamais comme une ligne.

## Ce que le monde d'un tenant change pour le son

1. Aujourd'hui, un seul nœud (`world_ambience.gd`) joue l'ambiance de la rive. Dans un monde continu, il doit suivre le point où l'on est.
2. Une ambiance par biome, faite des mêmes familles : lit d'air, feuillage, vie proche, vie lointaine, eau.
3. Le lit de feuillage dépend de la **strate autour du joueur**, pas du nom du biome : aiguilles qui soufflent, feuilles qui bruissent, herbes sèches qui crépitent, vent nu sur la roche.
4. Fondu entre biomes sur la largeur de la transition (150 à 400 m), par part de couverture lue sur place : jamais plus de deux ambiances à la fois.
5. Les espèces sonores se fondent une par une, pas en bloc : l'oiseau de la forêt s'entend encore, rare, dans le pré voisin.
6. L'altitude enlève : moins de vie, vent plus haut, long silence. La montagne se reconnaît à ce qui manque.
7. La forêt dense étouffe le lointain et raccourcit l'écho ; vallée et paroi l'allongent.
8. L'eau devient un repère : rivière et mer s'entendent avant de se voir, donc distance à l'eau la plus proche, pas à une rivière unique.
9. Les voix des espèces du monde ([spec 018](../specs/018-especes-du-monde.md)) s'ajoutent à la faune de fond ; elles doivent rester distinctes d'elle, car elles informent le joueur.
10. Mémoire : ne garder en charge que les biomes à moins de 500 m. Budget actuel du son sur la rive, 0,10 à 0,14 ms par image, à ne pas doubler. Rien n'est composé tant que Tom n'a pas écouté l'existant.

## Références

Photos regardées en ligne, aucune copiée : [pin de Sibérie, taïga](https://commons.wikimedia.org/wiki/File:Pinus_sibirica_Taiga_149104692.jpg) (CC BY 4.0) : arbres clairs, fourré d'arbrisseaux continu entre eux ; [laurisylve de Madère](https://commons.wikimedia.org/wiki/File:Baumveteran_im_Laurisilva_von_Madeira_zwischen_Paul_da_Serra_und_Fanal_VI.jpg) (CC BY-SA 4.0) : tronc noueux couvert de plantes, aucune écorce nue ; [palétuvier](https://commons.wikimedia.org/wiki/File:Rhizophora_mangle-roots.jpg) (CC BY-SA 2.5) : arceaux de racines plus larges que hauts ; [bois rampant du Groenland](https://commons.wikimedia.org/wiki/File:Greenland,_tree_(js)1.jpg) (CC BY-SA 3.0) : branches grises plaquées au sol, feuilles rouges et vertes mêlées ; [maquis de Corse](https://commons.wikimedia.org/wiki/File:Maquis_and_garrigue_in_Corsica1.jpg) (CC BY-SA 3.0) : boules denses de verts et de gris différents sur une pente, paille entre elles ; [genévrier alpin](https://commons.wikimedia.org/wiki/File:Juniperus_communis_ssp_alpina.JPG) (CC BY-SA 3.0) et [pin mugo](https://commons.wikimedia.org/wiki/File:Pinus_mugo_cone_02.jpg) (CC BY 2.5).

**Pas encore regardés en photo** : savane, désert, terre volcanique, littoral, forêt humide tropicale, limite des arbres en paysage. À faire avec `/reference` avant de fabriquer chacun ; leurs lignes viennent de connaissances générales.

- [S1] Éboulis alpins à mousses et lichens : [classification américaine de la végétation](https://www1.usgs.gov/csas/nvcs/unitDetails/900073), lue par extrait de recherche seulement ; la fiche exacte reste à vérifier.
- [S2] Bois mort : [chapitre boréal, Springer 2023](https://link.springer.com/10.1007/978-3-031-15988-6_6) et [inventaire de Dalby Söderskog](https://stud.epsilon.slu.se/17414/1/sugali_bn_211206.pdf), lus par extraits de recherche seulement ; quel chiffre vient de quelle page reste à vérifier.
- Nombre d'arbres par grand biome : [Crowther et al. 2015](https://www.nature.com/articles/nature14967). L'article donne des totaux par biome, pas des densités de forêt utilisables ici : les planchers restent des réglages.
