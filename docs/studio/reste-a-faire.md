# Reste à faire

Toutes les lignes ⬜ ou 🟧 de [CHECKLIST.md](../CHECKLIST.md), à l'état du commit `ee41f09` (23 décembre 2026), rangées par direction propriétaire ([charte](README.md)) puis par valeur pour le joueur (1 : se voit dès l'essai ; 2 : se remarque ; 3 : détail ou plus tard). Établie en lisant le code, rien n'a été lancé.

« Court » : seulement à brancher, à mesurer ou à essayer. « Long » : à écrire. Une rangée peut regrouper plusieurs lignes voisines (colonne « Lignes »). Un même sujet peut compter deux fois quand la check-list le suit dans deux sections (retour de Tom et ligne d'origine).

| Direction | Lignes ouvertes | dont court | dont long |
|---|---|---|---|
| dir-jeu | 129 | 30 | 99 |
| dir-monde | 78 | 26 | 52 |
| dir-creatures | 35 | 15 | 20 |
| dir-son | 3 | 3 | 0 |
| dir-technique | 9 | 9 | 0 |
| Tom seul (à la fin) | 3 | 3 | 0 |
| **Total** | **257** | **86** | **171** |

**À faire d'abord** : reconstruire la DLL et refiger la version jouable (`dir-technique`) ; la version que lance `JOUER.cmd` date de `77e2deb` et ne contient presque rien des corrections des retours.

## `dir-jeu`

| Valeur | Élément | État | Ce qui manque | Durée | Lignes | Section |
|---|---|---|---|---|---|---|
| 1 | Trame : muscles et peau sur le squelette | 🟧 | brancher les choix de chair (pont puis écran) | court | 1 | Retours |
| 1 | Trame jugée buggée | 🟧 | rejouer à la main, nommer les défauts, corriger | court | 1 | Retours |
| 1 | Se cacher dans l'herbe haute | 🟧 | appeler `ShoreSim.look(cap, hauteur d'herbe)` avant chaque pas dans `shore_stage.gd` ; il donne aussi le cap du corps à la règle | court | 1 | 2.8 |
| 1 | Murs invisibles (retour) | 🟧 | revoir les rayons des ruines et `features.clear` (avec `dir-monde`) | court | 1 | Retours |
| 1 | Caméra qui traverse (retour) | 🟧 | essayer à la main : gîte, mur, sol, vol | court | 1 | Retours |
| 1 | Monde vivant, première tranche | 🟧 | essayer petites bêtes et mottes à la main | court | 1 | Retours |
| 1 | Courbe des vingt premières minutes | 🟧 | jamais jouée à la main | court | 1 | 4.2 |
| 1 | Âge I, la Goutte | 🟧 | rejouer à la main le rythme adouci | court | 1 | 4.7 |
| 1 | Manette | 🟧 | jouer tous les écrans à la manette | court | 1 | Spec 008 |
| 1 | Sons prêts non branchés | 🟧 | appels à poser dans `shore_stage.gd`, `shore_mounds.gd`, `shore_critters.gd`, `ebb.gd` (détail dans `dir-jeu.md`) | court | 1 | 5, 011-016 |
| 1 | Son de pas en boucle (retour) | 🟧 | passer le point de pose à `footstep` (`_on_step`) ; DLL | court | 1 | Retours |
| 1 | Trame : squelette d'abord | 🟧 | D1 au pont (`dir-technique`) et aux boutons du temps 1 ; queue, appuis, jambes (D2 à D4, `dir-creatures`) à écrire | long | 1 | Retours |
| 1 | Trame : placer librement yeux et bouche | ⬜ | zones (`dir-creatures`), `TrameSim.spots` (`dir-technique`), visée à l'écran | long | 1 | Retours |
| 1 | Collisions sur tout le décor (retour) | ⬜ | `landscape/obstacles.gd` (`dir-monde`) puis déplacement joueur et faune dans `shore/` | long | 1 | Retours |
| 1 | Monde trop vide : carcasse, nids, troupeau, volées, poissons | ⬜ | à écrire sous `shore/life/` (poissons `dir-monde`, silhouettes `dir-creatures`) | long | 1 | Retours |
| 1 | Monde trop vide : proies, happer, découvertes, rivaux, congénère | ⬜ | spec, règle Rust, DLL, affichage | long | 1 | Retours |
| 1 | Événements de la Donne visibles | 🟧 | troupeau, carcasse, éboulis, éclosion à dessiner (avec `dir-monde`, `dir-creatures`) | long | 1 | 5, 011-016 |
| 1 | Six chasseurs | 🟧 | Affût et Aplomb à voir en jeu ; Éventail, Pilleuse, Rivale à écrire | long | 1 | 4.7 |
| 2 | Trame : rien à travers le corps | 🟧 | codé, à essayer à la main | court | 1 | Retours |
| 2 | Sortie de l'eau (retour) | 🟧 | juger en jeu ; brancher `wake_sound.gd` dans `ebb.gd` | court | 1 | Retours |
| 2 | Nids d'œufs | 🟧 | donner des places à `trame_passage.apply` et les dessiner | court | 1 | 2.8 |
| 2 | Règles de justice | 🟧 | rejouer à la main ; rien pour les cellules | court | 1 | 4.2 |
| 2 | Énergie et étoffe | 🟧 | écrit dans `rules.rs`, à rejouer | court | 1 | 4.1 |
| 2 | Options (image, son, commandes) | 🟧 | essayer à la main, clavier et manette | court | 1 | 4.7 |
| 2 | Sauvegarde et trois lignées | 🟧 | test de reprise ; migrations à écrire | court | 1 | 4.7 |
| 2 | Nuit toujours finissable | 🟧 | essai sur 200 graines | court | 1 | Spec 008 |
| 2 | Maladie, eau croupie, irradiation | 🟧 | essayer l'eau croupie ; zone irradiée à écrire | court | 1 | 4.7 |
| 2 | Interface de cellule lisible | 🟧 | revoir à l'image | court | 1 | 3.1 |
| 2 | Météo par région | 🟧 | essayer une nuit entière | court | 1 | 7 |
| 2 | Trame : couleur et personnalisation | ⬜ | temps « Robe » : reprendre `out/essaim/dir-jeu/robe`, le garder sur la rive | long | 1 | Retours |
| 2 | Le Kyste relié aux règles | 🟧 | prix, achats, `send_reshape` au pont (`dir-technique`) | long | 1 | 4.1 |
| 2 | Âge II, le Souffle | 🟧 | suite d'âge après les premiers jours | long | 1 | 4.7 |
| 2 | Accessibilité | 🟧 | vitesse du monde à écrire ; manette à essayer | long | 1 | 4.2 |
| 2 | Météo en Rust | 🟧 | sol glissant, brouillard, pluie qui couvre les pas | long | 1 | Spec 006 |
| 2 | Spec 013, branchements de la rive | ⬜ | spec puis règle | long | 1 | 5, 011-016 |
| 2 | Espèces minimales, valeur de la nourriture et dangers par site | 🟧 | `eco_sim` par site et valeurs par site à écrire | long | 2 | 7 |
| 2 | Écosystème relié au jeu | ⬜ | `eco_sim` à brancher (spec 012, tranche 4) | long | 1 | Spec 002 |
| 2 | Les neuf sites : espèces et dangers propres | 🟧 | à écrire (avec `dir-monde` pour le relief) | long | 9 | 4.5 |
| 2 | Cuvette en zones, champs locaux, Souffle du soir | ⬜/🟧 | à écrire dans `core_sim` | long | 3 | 4.1 |
| 2 | La forme agit ; organites actuels | 🟧 | défense par la forme à écrire | long | 2 | 4.1 |
| 2 | 5 à 8 espèces à niches | 🟧 | une à quatre espèces à ajouter | long | 1 | 4.1 |
| 2 | Proie vivante, perles, découvertes | 🟧 | compléter en cellule | long | 3 | 4.2 |
| 2 | Arbre de lignée, pistes, conditions de déblocage | 🟧 | à écrire | long | 3 | 4.2, 4.3 |
| 2 | Mort d'une créature qui coûte | 🟧 | à écrire | long | 1 | 6 |
| 3 | Objets non libérés à la fermeture | 🟧 | nommer le `Node2D` orphelin (`print_orphan_nodes`) et le libérer | court | 1 | Retours |
| 3 | Sauvegarde écrite très souvent | ⬜ | ne pas récrire un contenu identique (`game/save_file.gd` `write`) | court | 1 | Retours |
| 3 | Déterminisme 10 minutes | 🟧 | allonger le test de `core_sim` | court | 1 | Spec 008 |
| 3 | Le courant porte | 🟧 | tester la traversée par le gué | court | 1 | Spec 008 |
| 3 | Anneau Muet | 🟧 | cliquer à la main ; règle d'irradiation et mémoire à écrire | court | 1 | 7 |
| 3 | Contraste et réfraction de l'interface | 🟧 | remesurer | court | 1 | Spec 003 |
| 3 | Dire qui est dangereux | 🟧 | juger les chevrons (`marks.gd`) | court | 1 | 3.1 |
| 3 | Voile de vent | 🟧 | envoyer le vent ordinaire et les ascendances à `set_updraft` | court | 1 | 4.4 |
| 3 | Couvée : partenaire | 🟧 | à écrire | long | 1 | 4.7 |
| 3 | Nom de la lignée | 🟧 | à écrire | long | 1 | 4.7 |
| 3 | Tempête | 🟧 | règle à écrire | long | 1 | 4.7 |
| 3 | Organites de site, héritage, Cuvette par site | ⬜ | à écrire | long | 3 | 4.5 |
| 3 | Onze organites sans code | ⬜ | à écrire | long | 11 | 4.1 |
| 3 | Grappe, kyste dormant | ⬜/🟧 | à écrire | long | 2 | 4.1 |
| 3 | Multijoueur (mis de côté) | 🟧 | hors session | long | 3 | 4.1, 6 |
| 3 | Dix moments mis en scène | ⬜ | à écrire | long | 1 | 4.2 |
| 3 | Familles de déblocages absentes, défis par site | ⬜ | à écrire | long | 9 | 4.3 |
| 3 | Parures, lueurs, sons et récompenses restants | 🟧 | à écrire (`dir-son` pour les sons) | long | 4 | 4.3, 4.7 |
| 3 | Profil tenu par le serveur | 🟧 | à écrire | long | 1 | 4.3 |
| 3 | Âges III à V, souches et milieux | ⬜ | hors prototype : à décider par Tom avant | long | 4 | 4.7 |
| 3 | Dents, queue, mains, maîtrise (spec 005) | ⬜ | à écrire (avec `dir-creatures`) | long | 1 | Spec 005 |
| 3 | Mort qui nourrit | 🟧 | nourriture rendue en Rust | long | 1 | 1.1 |
| 3 | Abri, pluie de nourriture, courant, nuit soudaine (cellule) | ⬜/🟧 | règles et événements à écrire | long | 4 | 1.1 |
| 3 | Falaise et ascendance | 🟧 | reprendre `flight/` avec le vrai relief | long | 1 | 2.8 |
| 3 | Objets à manipuler (secouer, pousser, casser, gué, boue, tronc) | ⬜/🟧 | règles d'interaction à écrire (décor `dir-monde`) | long | 12 | 2.8, 2.7, 2.9 |
| 3 | Terrier à creuser | 🟧 | à écrire | long | 1 | 2.8 |

## `dir-monde`

| Valeur | Élément | État | Ce qui manque | Durée | Lignes | Section |
|---|---|---|---|---|---|---|
| 1 | Effets d'objectif (retour) | 🟧 | corriger les franges, paires en « élevé », coût, commiter un effet par commit (spec 016) | court | 1 | Retours |
| 1 | Nuit lisible et noire | 🟧 | juger en jeu | court | 1 | 3.2 |
| 2 | Pas sur galets | 🟧 | `trail.gd` `matter_on` doit rendre `galets` | court | 1 | 1.3 |
| 2 | Neige détruite par la créature | 🟧 | battement d'ailes, branches, boue et herbe | court | 1 | Ajouts de Tom |
| 2 | Traces et empreintes | 🟧 | juger la lisibilité | court | 1 | 1.2 |
| 2 | Objets 3D de vestiges et de métal | 🟧 | semer `godot/props/` dans le paysage | court | 4 | 1.5, 2.6, 4.5 |
| 2 | Ouverture qui suit le site | 🟧 | jouer de bout en bout | court | 1 | 7 |
| 2 | Liste du rendu réaliste depuis les fiches | ⬜ | à dresser avec coûts | long | 1 | Retours |
| 2 | Insectes et ce qui vole | 🟧 | papillons, aigrettes (avec `dir-jeu`) | long | 2 | 1.2 |
| 2 | Petite faune et grands vols | ⬜/🟧 | larves, vers, vols au loin | long | 2 | 1.3 |
| 2 | Kit des 30 matières | 🟧 | matières à compléter | long | 6 | 2.6 |
| 3 | Macro-variation, LUT, contre-jour | 🟧 | compléter et juger | court | 3 | 2.5 |
| 3 | Sol : densités, éboulis | 🟧 | juger à la main | court | 3 | 2.7, 2.9 |
| 3 | Lierre, béton, terre au pied | 🟧 | compléter | court | 1 | 2.10 |
| 3 | Halo, organites, effets de cellule | 🟧 | juger à l'image | court | 3 | 3.1 |
| 3 | Arbres, éclair, ouverture, cratère | 🟧 | vérifier à l'image | court | 4 | 3.2 |
| 3 | Éclair adouci des abysses | 🟧 | option à appliquer | court | 1 | 6 |
| 3 | Détail selon la taille | 🟧 | vérifier à la main | court | 1 | 7 |
| 3 | BC7 et couverture alpha dans les mips | ⬜ | à écrire dans `gpu_bake.gd` | long | 1 | Optimisation |
| 3 | Géants en demi-résolution | ⬜ | à écrire | long | 1 | Optimisation |
| 3 | Ombre géante, éclair au contact (cellule) | 🟧 | événements à écrire | long | 2 | 1.1 |
| 3 | Éboulement, marée qui ouvrent un passage | 🟧 | images et passage à écrire | long | 2 | 1.4 |
| 3 | Lumière du vivant et lueurs qui répondent | 🟧 | à écrire | long | 2 | 1.2, 1.4 |
| 3 | Lichen, croûte calcaire, strate humaine | ⬜/🟧 | à écrire | long | 3 | 1.2 |
| 3 | Pierre taillée, verre, rouille, vestiges de 2200 | ⬜/🟧 | à écrire | long | 4 | 1.5, 6 |
| 3 | Tessons, ménisques, branches qui plient | 🟧 | à écrire | long | 3 | 1.3 |
| 3 | Alevins, sillage, vapeur, floraison | ⬜/🟧 | à écrire | long | 4 | 1.4 |
| 3 | Détails de cellule (ciliés, rotifère, fuseau, halo par lieu) | 🟧 | à écrire | long | 5 | 1.3, 1.4 |
| 3 | Blessure qui se referme | ⬜ | à écrire (règle `dir-jeu`) | long | 1 | 1.4 |
| 3 | Cellule : gouttes, barillet, absorption, réfraction | ⬜/🟧 | à écrire | long | 4 | 1.1, 2.4 |
| 3 | Débandage, anisotrope, matériaux par biome | ⬜ | à écrire | long | 2 | 2.4, 2.5 |
| 3 | Affluents, lacs, eaux dormantes, rivière en Rust | ⬜ | à écrire | long | 3 | 2.7, 2.9 |
| 3 | Abri dans un vestige creux | 🟧 | intérieur à écrire | long | 1 | 2.8 |
| 3 | De vraies forêts | ⬜ | âges, arbres morts | long | 1 | 2.9 |
| 3 | Terre de 6200 racontée | 🟧 | chronologie à montrer | long | 1 | 4.5 |
| 3 | Abysses noirs en jeu | 🟧 | brancher `abyss/` | long | 1 | 7 |

## `dir-creatures`

| Valeur | Élément | État | Ce qui manque | Durée | Lignes | Section |
|---|---|---|---|---|---|---|
| 1 | Manger et boire (retour) | 🟧 | finir et commiter `feeding.gd` et la pose ; DLL ; puis `dir-jeu` appelle `feed` dans la rive | court | 1 | Retours |
| 1 | Chasseurs sous la montagne (retour) | ⬜ | faire partir les rayons du sol de plus haut (`creature.gd`, `rig.gd`, `feet.rs`) | court | 1 | Retours |
| 1 | Joueur sous la montagne (retour) | 🟧 | même correction ; garde-fou posé | court | 1 | Retours |
| 2 | Ailes : traversées et tissu | 🟧 | finir atterrissage et piqué ; juger en jeu | court | 2 | Ajouts de Tom |
| 2 | Peau souple | 🟧 | essayer en jeu | court | 1 | Ajouts de Tom |
| 2 | Yeux crédibles | 🟧 | juger en jeu | court | 1 | Ajouts de Tom |
| 2 | Pattes en vol, galop et nage | 🟧 | finir le galop et la nage | court | 1 | Ajouts de Tom |
| 2 | Faune tirée : espèces | 🟧 | poser `species_body` sur la rive (avec `dir-jeu`) | court | 1 | Ajouts de Tom |
| 2 | Matières de créature et peau mouillée | 🟧 | juger en jeu, LOD à mesurer | court | 2 | 2.4 |
| 3 | Mouillé : un seul include | 🟧 | unifier (avec `dir-monde`) | court | 1 | 2.5 |
| 3 | Vernis de la peau, écailles | 🟧 | juger à l'image | court | 2 | 2.5, 3.2 |
| 3 | Motifs par réaction-diffusion | 🟧 | les porter sur plus de corps en jeu | court | 1 | 6 |
| 3 | Corps étranges justifiés | 🟧 | document seulement | long | 1 | 6 |
| 3 | Grimpe | 🟧 | geste et état de marche à écrire | long | 1 | 4.4 |
| 3 | Fouissage | 🟧 | geste des pattes et terrier à écrire | long | 1 | 4.4 |
| 3 | Amplitudes et muscles animés | 🟧 | à écrire ou à juger en jeu | long | 4 | 2.1, 2.2, 4.4 |
| 3 | Marche sans pattes | 🟧 | à écrire | long | 1 | 2.1 |
| 3 | Phrase « pourquoi » chiffrée | ⬜ | limite à afficher dans la Trame (avec `dir-jeu`) | long | 1 | 4.4 |
| 3 | Organes étranges : peau noire, plastique, métal, électricité, gaz | ⬜/🟧 | à écrire | long | 5 | 4.4 |
| 3 | Lanternes, gorge, venin, mue, branchies | ⬜/🟧 | à écrire | long | 5 | 4.4 |
| 3 | Poses de sommeil, parade, groupe | 🟧 | à écrire | long | 1 | 1.4 |

## `dir-son`

| Valeur | Élément | État | Ce qui manque | Durée | Lignes | Section |
|---|---|---|---|---|---|---|
| 2 | Musique à quatre notes | 🟧 | écoute de Tom puis retouches | court | 1 | 4.7 |
| 2 | Voix des créatures | 🟧 | passer régime et bouche ; écoute | court | 1 | 7 |
| 3 | Silence qui trahit | 🟧 | écouter ; autres effets à décider | court | 1 | 1.2 |

## `dir-technique`

| Valeur | Élément | État | Ce qui manque | Durée | Lignes | Section |
|---|---|---|---|---|---|---|
| 1 | Pont et version jouable à jour | 🟧 | reconstruire la DLL et refiger `out/jouable` sur HEAD : rien des corrections des retours n'y est | court | 1 | 5, 011-016 |
| 1 | Vitesse du quadrupède (retour) | 🟧 | écrit (`077582b`) ; DLL à refaire, puis essayer (avec `dir-creatures`) | court | 1 | Retours |
| 1 | Pattes qui tressautent (retour) | 🟧 | écrit (`4c4f186`) ; DLL à refaire, puis `--rig=both` et la rive (avec `dir-creatures`) | court | 1 | Retours |
| 2 | Cache disque et chauffe au chargement | 🟧 | relire, prouver et intégrer les arbres `out/essaim/dir-technique/` | court | 1 | 5, 011-016 |
| 2 | 30 images/s au moins | 🟧 | mesure au calme sur HEAD à faire | court | 1 | Optimisation |
| 2 | Finir la passe d'optimisation (retour) | 🟧 | mesure finale au calme et tableau avant/après | court | 1 | Retours |
| 3 | Niveaux d'animation selon la distance | 🟧 | écrit, gain à mesurer (avec `dir-creatures`) | court | 1 | Optimisation |
| 3 | GI en demi-résolution | 🟧 | gain seul à mesurer | court | 1 | Optimisation |
| 3 | Coût de l'interface sous 1 ms | 🟧 | niveaux allégé et minimal à mesurer | court | 1 | Optimisation |

## Ce que seul Tom peut faire

Lignes ouvertes qui n'attendent que lui :

| Élément | État | Geste | Section |
|---|---|---|---|
| Sons aigus et saturés (retour) | 🟧 | écouter en jouant | Retours |
| Rendu « enregistré » (décision 26) | 🟧 | juger à l'oreille | 2.10 |
| Plaisir de jeu | 🟧 | test des cinq questions | Spec 008 |

Et, sans ligne propre :

- **Écouter** : aucun son n'a jamais été entendu (extraits dans `out/studio/son/`) : musique, voix, pas, gestes, sons de la Trame.
- **Jouer à la main**, clavier puis manette, du menu au deuxième jour, sur une version jouable à jour.
- **Valider les décisions provisoires** 40 à 96 de [decisions.md](../propositions/decisions.md) (hors 85, 86, 88, 89, qui viennent de lui), et les valeurs des specs 009 à 016.
- **Juger en jeu** la vitesse, la sortie de l'eau, les effets d'objectif, la nuit.
