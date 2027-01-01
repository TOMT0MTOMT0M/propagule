# Reste à faire

État au 27 décembre 2026, 2 h 15 (commit `9f0965a`). Relu depuis la liste du 23/12, les tableaux des directions et leurs notes de reprise. Rien n'a été lancé. Ce qui marche déjà : [ETAT.md](../ETAT.md). Le tableau de chaque direction fait foi pour l'avancement heure par heure.

**États.** ⬜ rien d'écrit ; 🟧 commencé : le plus souvent un correctif hors du dépôt, ou du code que le jeu n'appelle pas.
**Valeur pour le joueur.** 1 : se voit dès l'essai ; 2 : se remarque ; 3 : détail ou plus tard.
**[PRÉALABLE]** : une autre ligne attend celle-ci. Les passer d'abord. La colonne « Attend » dit l'inverse.

## Les préalables, dans l'ordre où ils bloquent

| N° | À faire avant | Débloque | Qui | État |
|---|---|---|---|---|
| P1 | **Pose des bêtes et du joueur par le pont** (K3) | la marche (R6), le corps mort, le corps enfoui en altitude ; passe avant « boire » d'un commun accord | `dir-technique` | 🟧 essais verts, dernière relecture |
| P2 | **« Boire » et les vasques**, un seul commit, planète version 8 | messages et repères, horloge du pays, manger une bête (T5), fonds des lacs et des vasques, M6 | `dir-jeu`, `dir-monde` | 🟧 preuves en jeu en cours |
| P3 | **L'horloge du pays** : heure, jour et plantes mangées sortent de la vie du joueur | E7-1b, puis les bêtes partagées à plusieurs | `dir-jeu` | ⬜ après P2 |
| P4 | **La sauvegarde en deux : le monde d'un côté, la vie de l'autre** | la mémoire du pays (E7-3b), la partie hébergée par un ami | `dir-jeu`, avec `dir-technique` | ⬜ avec P3 |
| P5 | **E7-1a**, le pays simulé à terre | E7-1b, et tout l'écosystème après lui | `dir-jeu` | 🟧 écrit, pas commité |
| P6 | **La pose du corps mort** ([spec 034](../specs/034-corps-mort.md)) | tuer (T6), les charognardes (T7) | `dir-creatures` | 🟧 pose acceptée ; après P1 |
| P7 | **La planche des portées** : trois petits qu'on distingue sans lire | la scène des petits, donc toute la couvée | `dir-creatures`, `dir-jeu` | 🟧 planche « avant » : 4 petits sur 12 ; formes en reprise |
| P8 | **La tête qui monte d'un coup** à la deuxième image de vie | la bête en 3D du bestiaire, la naissance des petits | `dir-creatures` | ⬜ après P1 |
| P9 | **Une vraie taille pour les bêtes à +2** | mordre en jeu (T4) | `dir-creatures` | ⬜ |
| P10 | **Les noms des espèces** | le bestiaire en jeu (B3) | `dir-jeu` | 🟧 correctif |
| P11 | **Le menu de pause** | ouvrir le bestiaire en jeu (B5), la musique plus basse en pause | `dir-jeu` | 🟧 correctif |
| P12 | **`species_kin`** : le corps d'une fille ressemble à sa mère | la dérive et les espèces nouvelles (E7-4, E7-5) | `dir-creatures` | ⬜ après les têtes |
| P13 | **La règle de la météo** ([spec 028](../specs/028-meteo-du-monde-ouvert.md), étape 1) | pluie, neige, leurs sons, la pluie qui couvre les pas | `dir-monde` | 🟧 retouches jamais compilées |
| P14 | **Planète 3a** (volcans, cap de départ, biomes) | les rivières dessinées, puis leur son | `dir-monde` | 🟧 une paroi rouge, graine 6 |
| P15 | **Réponse de Tom au choix 1** de la [proposition](../propositions/gameplay-complet.md) | le lot « mourir » | Tom | attend |
| P16 | **Tom joue la première vague** | la deuxième vague, la couleur des années | Tom | attend |
| P17 | **Pilote de la carte réinstallé, alerte levée** | deux fenêtres, mesures d'images par seconde, tri de l'herbe | Tom | attend |
| P18 | **Compte Steamworks et contrat de Valve** | le transport Steam (M7) | Tom | attend |

## Compte

| Direction | Lignes |
|---|---|
| `dir-jeu` | 36 |
| `dir-monde` | 24 |
| `dir-creatures` | 22 |
| `dir-son` | 10 |
| `dir-technique` | 11 |
| Producteur | 7 |
| Attend Tom | 9 |
| **Total** | **119** |

Une ligne peut réunir plusieurs lignes de la check-list. Les sections « Gelé » et « Retiré » ne sont pas comptées.

## `dir-jeu`

Première vague de la proposition : lignes marquées V1. Deux files au plus, les bêtes et la vie ; la page de lignée et le bestiaire à côté.

| Valeur | Élément | État | Ce qui manque | Attend |
|---|---|---|---|---|
| 1 | **[PRÉALABLE P2]** Boire là où l'on voit de l'eau (demande de Tom, 155) | 🟧 | preuves en jeu, empreintes à figer, commit commun avec les vasques | P1 |
| 1 | Messages et repères (lot O) : textes lisibles sous l'eau, repère « Eau » juste, repère qui saute au recentrage | 🟧 | essais, images, `juge` à nouveau (5,5 et 6,5/10 avant) | P2 |
| 1 | V1. Ce que les bêtes savent de toi : tapi, de nuit, dans l'eau ; Calme, Vive et Rude | 🟧 | assemblé (lot 1) ; corrections des relectures, essai en jeu | |
| 1 | Corps normal au départ direct du menu, au lieu de 230 kg | ⬜ | avec la ligne précédente | |
| 1 | V1. Dormir dehors, sous un arbre (spec 026, règles 12, 13 et 15) | ⬜ | règle, geste, son | P2 |
| 1 | V1. Mourir ramène au gîte à l'aube suivante | ⬜ | tout | P15 |
| 1 | V1. La couvée dans le monde ouvert : la première nuit au gîte, trois petits | ⬜ | règle, scène au gîte, son | P7, P8 |
| 1 | V1. Mordre : règle, réponse des bêtes, gueule (T1 à T3) | 🟧 | assemblé (lot 1) ; essais, images, commit ; geste illisible sur deux corps | |
| 1 | V1. Mordre en jeu, sans tuer (T4) | ⬜ | pont, touche F, clic droit ou RB | T1 à T3, P9 |
| 1 | V1. Se montrer : « Crier » devient un geste qui impose ou provoque | ⬜ | quatre lots, beaucoup de réglages | T4 |
| 1 | V1. Tuer et manger une bête (T5 et T6) | ⬜ | manger, puis la mort montrée | P2, P6, T4 |
| 2 | V1. Page de lignée, « Laisser vivre sans toi » | 🟧 | dernière reprise après refus du `juge` ; `LINEAGE: PASS` sans fenêtre | |
| 2 | V1. Bestiaire, règle et voyage (B1) | 🟧 | essais du lot assemblé, trois relectures | |
| 2 | V1. Bestiaire, le regard et l'écran (B3, B4) | 🟧 | jamais compilés | B1, B2, P2, P10 |
| 3 | Bestiaire : l'ouvrir en jeu (B5), formes et parentés (B6) | ⬜ | tout | P11 ; E7-5 |
| 1 | **[PRÉALABLE P5]** E7-1a, le pays simulé à terre | 🟧 | second tour (planète 8), îlot dans `fauna`, commit | |
| 1 | **[PRÉALABLE P3]** Horloge du pays | ⬜ | petit lot ; relire les parties existantes | P2 |
| 1 | **[PRÉALABLE P4]** Sauvegarde séparée en monde et vie | ⬜ | trois relectures, comme toute sauvegarde | P3 |
| 1 | E7-1b, les groupes grossissent, diminuent, changent de place | ⬜ | brancher `eco_sim`, que rien n'appelle | P3, P5 |
| 2 | E7-3b, le pays se souvient de ta chasse | ⬜ | tout | P4, T6 |
| 2 | E7-2, les bêtes se chassent entre elles | ⬜ | règle 63 à réécrire (60 m, alors que les groupes naissent à 80) | E7-1b |
| 2 | E7-6, confiance et crainte, avec oubli | ⬜ | règle 27 à changer | E7-1b |
| 3 | E7-4 et E7-5, dérive et espèces nouvelles | ⬜ | tout | P12, E7-3b |
| 3 | E7-7 et E7-8, niveaux, berceaux, rivales | ⬜ | tout ; la proposition veut annuler les niveaux qui montent | couvée |
| 1 | **[PRÉALABLE P11]** Menu de pause dans le monde ouvert | 🟧 | relire, essayer, `juge` | |
| 1 | Signes avant une charge : phrase, cri, chevrons, regard en arrière | ⬜ | consigne écrite | |
| 2 | **[PRÉALABLE P10]** Un nom pour chaque espèce | 🟧 | deux documents à reporter, preuve | |
| 2 | Caméra : gros troncs, et intérieur du gîte | 🟧 | troncs à coder, gîte à essayer | |
| 2 | Parois du gîte et bois mort : la créature les traverse | ⬜ | vérifier d'abord : signalé le 25/12, avant les collisions | |
| 2 | Règles du vol : monter à bout de souffle, qui vole ou non | ⬜ | une proposition à montrer à Tom | Tom |
| 2 | Reprendre de l'ancienne rive : réserves de La Trame, allure, secousses réduites, guide coupé, dépôts de la Strate | ⬜ | [liste](../systemes/rive-vers-monde-ouvert.md) | |
| 2 | La Trame : rejouer à la main ; accélérer (J2) ; queue, bipède, squelette affiché sans attendre la peau | 🟧 | boutons et prix ; le bipède est refusé par le `juge` | `dir-creatures` |
| 2 | Verre et affichage (J1), retouches de l'arrivée | 🟧 | images, `juge` | |
| 3 | Règles pures (J3), entrée dans le monde (J5) | 🟧 | essais ; J5 pas écrit | |
| 3 | Maladie et eau croupie à essayer ; zone irradiée, Anneau Muet | 🟧 | essai en jeu ; règle à écrire | |
| 3 | Terrier à creuser, objets à pousser ou casser, grimper | ⬜ | troisième vague pour creuser ; le reste sans date | |

## `dir-monde`

| Valeur | Élément | État | Ce qui manque | Attend |
|---|---|---|---|---|
| 1 | **[PRÉALABLE P2]** Vasques : règle et dessin livrés à `dir-jeu` | 🟧 | commit commun ; essais longs (graines 11 à 40) après | |
| 1 | Nuages qui avancent (spec 036, étape 2) | 🟧 | essai après la ronde, puis images | |
| 1 | Nuit : reprise de la lune et de l'aube (7 et 7,5/10) | 🟧 | correctif attendu ; sous les arbres, trop clair | |
| 1 | Fond des lacs et des vasques, galets au ras du sol, boue | 🟧 | lacs 6,5 et vasques 5,5 acceptés ; galets 4,5 et boue 6 à reprendre | P2 pour les fonds |
| 1 | **[PRÉALABLE P13]** Règle de la météo | 🟧 | compiler, trois relectures | |
| 1 | Pluie, neige et brume à l'écran dans le monde ouvert | ⬜ | variante du sol à préparer | P13 |
| 1 | **[PRÉALABLE P14]** Planète 3a : volcans, cap de départ, biomes | 🟧 | graine 6 ; change la planète, donc à grouper | |
| 1 | Rivières dessinées, puis ravines et gorges | ⬜ | méthode écrite ; prévenir `dir-son` | P14 |
| 2 | Étoiles, puis mer de nuit (spec 037, étapes 3 et 4) | ⬜ | la mer est dans le lot en cours | |
| 2 | Eau : grandes chutes, sillage de dos, ondes en mer | 🟧 | écrits, images à prendre | |
| 2 | Sols : touffes trop régulières, biomes jamais vus, lisières, rives mouillées | 🟧 | étapes 2a-bis et 2b ; `juge` à repasser | |
| 2 | Sable des rives de lac | ⬜ | consigne écrite | sols |
| 2 | Points noirs sur l'écorce au soleil bas | ⬜ | cause supposée, aucun remède essayé | |
| 2 | Feuilles mortes au pied des troncs ; ombre des branches tombées | ⬜ | la seconde tient en une ligne | |
| 2 | Traces : petits corps sur sable sec, neige et boue de près | 🟧 | jamais vues ; sous 400 g, presque rien | |
| 2 | Rivages variés, falaises, canyons, mesas | ⬜ | après la planète 3a | P14 |
| 2 | Vraies ombres des nuages, puis météo dans le ciel | ⬜ | spec 036, étapes 3 à 5 | nuages |
| 3 | Couleur des bonnes et mauvaises années | 🟧 | écrite, branchée nulle part, volontairement | P16 |
| 3 | Glace des vasques en pays froid | ⬜ | correctif proposé | P2 |
| 3 | Lieux remarquables de la planète : ruines, voûtes, vestiges, grottes (ADR 0006) | ⬜ | le paysage façonné n'existe que sur la rive | |
| 3 | Petite vie : insectes, vols au loin, poissons, papillons | ⬜ | avec `dir-jeu` | |
| 3 | Aurore, étoiles filantes, orages dans le monde ouvert | ⬜ | existent sur la rive | P13 |
| 3 | Départ du film (M5), génération (M6) | 🟧 | jamais lancés ; à reporter sur la branche | P2 pour M6 |
| 3 | Tri de l'herbe (spec 029) | 🟧 | sept mesures dues | P17 |
| 1 | **Carrés d'herbe qui sautent en marchant** (`jet/herbe-carres`, `05d5aaca`) | 🟧 | **verdict du 1/01 : entre tel quel**, dès que la machine est libre : lecture par Godot et ouverture du monde à passer sur la branche du jour. Images de prairie regardées, plus un carré visible. Jamais vus : neige, joncs et roseaux ; +4,4 % de triangles en « élevé », environ 6 % en « moyen » | la place de Tom |
| 2 | Troupeaux et bois, suite (spec 048, lot 2) : au-delà de 20 à 24 m du joueur, les bêtes traversent encore les troncs ; de près, les pattes y entrent encore (15 à 30 cm) | ⬜ | rien d'écrit ; pistes dans la spec 048 | la morsure finie |
| 2 | Films avant/après de la marche | 🟧 | outils et trajets gardés (`out/essaim/dir-monde/betes-milieu/avant-apres/`) ; S03 et S31 au trot à refaire avec le pied avant à 12 cm | `jet/marche` (créatures) |

## Créatures : rangés à l'ouverture du chantier de la morsure (1/01/2027)

Aucun n'est dans le jeu. Tout est commité sur sa branche, rien n'est supprimé. Dossier : `out/essaim/dir-creatures/allure/`.

| Valeur | Lot | Branche et commit | Ce qui manque |
|---|---|---|---|
| 1 | **Poitrail, épaule et cuisse** (spec 045, règle 28) | `allure/poitrail`, `c9b41d78` (dernier essayé : `aee4da49`) | la carène passait sous le cou des bêtes à cou bas ; correction écrite, jamais compilée. L'essai des crânes était rouge le matin du 1er sur l'ancienne chair (11 ratés), jamais rejoué sur la nouvelle. Jamais vu en jeu. Première commande : `l6/carene.sh figee carene1` |
| 1 | **Oreilles** | `allure/oreilles-pose`, `64c1823c` | essais et planche bons le 1er janvier, jamais vues en jeu. À réunir avec la tête de l'Éventail, qui touche cinq des mêmes fichiers (`heads.rs`, `creature.rs` du pont, `living_skin.gd`, `down.gdshader`, `creature.gd`), puis les trois contrôles |
| 1 | **Petits corps ronds couchés** : le ventre ne reste plus en l'air | `carcasse/e0`, `69074694` | 9 corps sans défaut, 149 sur 160 inchangés, avant commit ; à rejouer sur le commit, puis images (1-51, tatou 9, la chute). Le plus près d'entrer |
| 2 | **Coude en broutant** | `carcasse/e0`, `36117f4d` | forme finale jamais compilée ; aucune image. Trois corps du joueur à longues pattes mangent encore coude fermé (26 à 39°) |
| 2 | **Tête des ours** | `allure/ours-oreilles`, `b880e924`, posé sur les oreilles | deux essais rouges (creux du front 0,081 à 0,097 pour 0,080 ; cinq ours sans un repère) ; œil à 7 % jamais compilé |
| 2 | **Marche, suite** : pas de S31 en montée, patte avant qui se repose à l'arrêt | `allure/marche-suite`, `7a735e90` | jamais compilé ; S37 en descente pas commencée. La marche elle-même est dans `jet/marche` |
| 2 | **Carcasse vidée** (F2) | dans les plaies, éteinte (`LEAN_SHOWN` 0) | un intérieur au ventre, la peau au sol qui s'affaisse ; détail dans [creatures-mort.md](../systemes/creatures-mort.md) |

## `dir-creatures`

| Valeur | Élément | État | Ce qui manque | Attend |
|---|---|---|---|---|
| 1 | Lot 1 : matière et cuticule (R4), organes (R9), nageoire, pelage | 🟧 | essais Rust verts à 2 h 14 ; clippy, DLL, images, `juge` | |
| 1 | Têtes et museaux (D2) | 🟧 | reprise : trompe, gueule écartée, étoile | |
| 1 | **[PRÉALABLE P7]** Portées : trois petits distincts | 🟧 | formes à changer, dérive des lignées à tenir | aile repliée |
| 1 | **[PRÉALABLE P6]** Corps mort | 🟧 | commit, puis la chute | P1 |
| 1 | Marche (R6) : cuisse, foulée, pentes | 🟧 | rendu ; un essai à rejouer ; prévenir `dir-son` | P1 |
| 1 | Peaux qui font jouet : brillance (R2), robes (C5) | ⬜ | cause trouvée, règles 21 à 23 de la spec 023 | R4, D2 |
| 1 | Aile repliée du joueur : hachures en course, paquet en lambeaux | 🟧 | troisième série de prises | |
| 1 | Cou qui se pince en fuite | ⬜ | cause trouvée avec R6 | R6 |
| 2 | **[PRÉALABLE P8]** Tête qui monte à la deuxième image | ⬜ | défaut ancien | P1 |
| 2 | **[PRÉALABLE P9]** Vraie taille des bêtes à +2 | ⬜ | `species.rs` | |
| 2 | Pattes avant du joueur à l'endroit (R7) | 🟧 | échasses à pattes longues : coude contre genou | |
| 2 | Bestiaire : la bête en 3D depuis sa fiche (B2) | 🟧 | planche à prendre | P8 |
| 2 | Arthropodes : formes et pièces (R11), carapaces | 🟧 | rendu, à assembler ; retour au tirage un par un, après le `juge` (202) | |
| 2 | Dix plans de corps neufs (décision 209) | 🟧 | écrits, fermés au tirage ; à voir un par un | |
| 2 | Cornes et oreilles (C4), recette au format 4 | 🟧 | relecture, planche | |
| 2 | **[PRÉALABLE P12]** `species_kin` | ⬜ | chiffres dans la spec 018 | R4, D2 |
| 2 | Moins de sosies d'un monde à l'autre (R3) | ⬜ | 16 sur 39 comparaisons, viser 9 | R4 |
| 2 | Corps du joueur au niveau de la faune (R8), R5, R10 | ⬜ | spec 023 | R6, R7 |
| 2 | Glissade et nage : appuis, nuque, palmures | ⬜ | vus par le `juge` dans la pose par le pont | R6 |
| 2 | Bipède ou quadrupède (D3), jambes (D4) | 🟧 | course des échasses, croupe de la dalle | |
| 3 | Pose quand une bête bute ou pousse | ⬜ | piloter par `against` | R6, corps mort |
| 3 | Grimpe, fouissage, sommeil, parade, organes étranges, corps sans pattes | ⬜ | sans date | |

## `dir-son`

| Valeur | Élément | État | Ce qui manque | Attend |
|---|---|---|---|---|
| 1 | Sons de la morsure et réponses des bêtes | 🟧 | assembler, mesurer ; voix en reprise | commit avec T4 |
| 2 | Dormir dehors, pluie sur les pas, naissance des petits | 🟧 | correctifs | leurs règles |
| 2 | Se montrer : céder, hésiter, charger | 🟧 | correctif | la règle, validée par Tom |
| 2 | Grandes chutes dans l'eau : son au-delà de la pleine force | ⬜ | plafond de `parts_of` | lot d'eau de `dir-monde` |
| 2 | Mesurer de nouveau le galop | ⬜ | la foulée sonne boiteuse | R6 |
| 2 | Musiques de danger et de mort au niveau des nouvelles scènes | ⬜ | `conductor.gd` ; écart entre musique et eau à mesurer | |
| 2 | Souffle du joueur dans le monde ouvert | ⬜ | pas branché | |
| 3 | Rivières et météo audibles | 🟧 | prêtes, muettes | P13, P14 |
| 3 | Planète : l'essayer avec l'image, sur quatre lieux | 🟧 | une fenêtre | |
| 3 | Racines du hêtre, contact des troncs sur la roche | 🟧 | 7/10 ; fichiers tenus par `dir-monde` | |

## `dir-technique`

| Valeur | Élément | État | Ce qui manque | Attend |
|---|---|---|---|---|
| 1 | **[PRÉALABLE P1]** Pose des bêtes et du joueur par le pont (K3, lot 3) | 🟧 | dernière relecture, commit | |
| 1 | Corps enfoui au-dessus de 140 m : **défaut de la version jouable** | 🟧 | correction en cours, relue par `dir-creatures` ; à voir en jeu | P1 |
| 1 | Prochaine ronde : lune et fougères (`b061b1d`), puis « boire » | ⬜ | se recaler avant de copier une DLL neuve | P2 |
| 1 | Mesures finales : toundra sous 30 images/s le 26/12, rien depuis | ⬜ | « élevé » et « ultra », une à la fois | P17 |
| 2 | Deux arrêts de 26 et 44 s, non expliqués | 🟧 | pas reproduits | |
| 2 | Première image floue après un recentrage | ⬜ | cause supposée : le flou de mouvement | |
| 2 | Attente avant le monde ouvert (22,5 s) et préchargement | 🟧 | chaîne essayée, retirée faute de gain | |
| 2 | Reflets des lacs : mèches blanches, bords en escalier | 🟧 | avec `dir-monde` | |
| 3 | Semis des bois par le lecteur de zone | ⬜ | mêmes valeurs, plus vite | P2 |
| 3 | Cache de terrain commun aux essais ; captures compressées d'office | ⬜ | pas commencé | |
| 3 | Objets non libérés à la fermeture | 🟧 | 19 au dernier compte (23/12), notés, non bloquants | |

## Producteur

Multijoueur entre amis (décisions 211 à 213). Les cinq directions n'y prennent aucune tâche.

| Valeur | Élément | État | Ce qui manque | Attend |
|---|---|---|---|---|
| 2 | **[PRÉALABLE]** Socle : lien, hôte et invités en processus séparés, rencontre (M1 à M3) | 🟧 | essais Rust lancés à 2 h 10 ; `NET-AMIS` de bout en bout, relecture, commit avec la spec 038 | |
| 2 | Le corps d'un ami dans le monde ouvert (M4) | ⬜ | premier pas visible ; une visite n'écrit rien | M1 à M3 |
| 2 | Écran « Héberger, Rejoindre » (M5) | ⬜ | tout | M4 |
| 2 | Manger une carcasse à plusieurs | ⬜ | le pont (`godot_bridge/src/herds/feast.rs`, `Feast`) ne garde que la prise d'un joueur, l'hôte | M4 |
| 2 | Transport Steam, salon entre amis (M7) | ⬜ | derrière l'option `steam`, éteinte par défaut | P18 |
| 3 | Bêtes, coups et sauvegarde partagés | ⬜ | une spec et un ADR ; 58 appels directs à sortir | P3, P4, E7-1b |
| 2 | Second temps du débranchement de la rive | ⬜ | déménager ce que le monde ouvert lui emprunte, puis supprimer | choix 10 de Tom |
| 3 | Trier les décisions provisoires et les textes dépassés | ⬜ | note 9 de la proposition : 26 contradictions | réponses de Tom |

## Attend Tom

| Élément | Geste |
|---|---|
| **Jouer** la version du 27/12, 2 h 13 (`4ad71df`) | du menu au deuxième jour, puis ses retours |
| **[PRÉALABLE P15]** Les dix choix de gameplay | numéro et « oui » ou « non » ; seul le 1 retient la première vague |
| **[PRÉALABLE P16]** Jouer la première vague quand elle sera là | la deuxième ne s'ouvre pas avant |
| **[PRÉALABLE P17]** Pilote de la carte graphique | le réinstaller, puis faire lever l'alerte à une fenêtre |
| **[PRÉALABLE P18]** Steam | compte Steamworks, contrat du SDK ; avis juridique avant la vente |
| Règles à trancher | vol à bout de souffle ; qui vole ; corps carnivore du joueur ; carcasse qui ne change pas ; deux secondes pour le bestiaire |
| Écouter et essayer la manette | jamais fait ; extraits dans `out/studio/son/` |
| Antivirus de Windows | exclure ou non les dossiers du projet : pas le goulot, d'après la mesure |
| Décisions provisoires | de 40 à 213 dans [decisions.md](../propositions/decisions.md), hors celles qui viennent de lui |

## Gelé

À ne pas rouvrir sans une décision. Gardé pour ne rien perdre de la liste du 23/12.

- **Phase cellule**, fermée par Tom le 25/12 : organites sans code, grappe et kyste dormant, abri, pluie de nourriture, courant, cuvette en zones, défense par la forme, perles et découvertes, prix du Kyste, effets d'image de la cellule.
- **Ancienne rive** (décision 140) : chasseurs fixes, événements et présages de la Donne, neuf sites façonnés, nids, falaises, gué, anneau de vent, abri dans un vestige, matières et lueurs propres à ses sites. Ce qui mérite de survivre est dans la [liste de passage](../systemes/rive-vers-monde-ouvert.md).
- **Progression** : arbre de lignée, familles de déblocages, défis par site, dix moments mis en scène, trois souches. La proposition demande d'en annuler une partie.
- **Âges suivants** : tribu, civilisation, espace. Choix 9 de Tom.
- **Optimisation** (décision 119) : BC7, demi-résolution, niveaux d'animation, coût de l'interface. À la fin, sauf ce qui casse.

## Retiré depuis le 23/12, fait

| Ce qui était ouvert | Commit |
|---|---|
| Trame : squelette et chair choisis, robe, yeux et bouche placés | `30d83ba`, `efdd96c`, `4c6add6`, `bec0e20` |
| Collisions du décor et murs invisibles (rive) ; troncs (monde ouvert) | `379b76e` ; `e540260` |
| Manger et boire avec un geste | `7f22e87`, `b3ccc35` |
| Personne sous la montagne | `7b7a5eb`, `b49b103`, `319bd63` |
| Sons prêts et point de pose des pas branchés | `8c65620`, `22d0315` |
| Herbe haute lue par les chasseurs de la rive | `8c65620` |
| Sauvegarde récrite sans raison ; objet orphelin | `b7c980d` |
| Effets d'objectif | `46dd4f8`, `d8a6949`, `b364bb9` |
| Pas sur galets ; petits objets semés | `e018438` ; `657d8f9` |
| Cache et chauffe au chargement | `43564aa`, `bddfd08`, `8efcad7` |
| Faune tirée de la graine, posée dans le monde | `37d0ad1`, `cacd4fd`, `930443d` |
| Planète, globe et film tirés de la graine | `311308f`, `9fdb0f5`, `a449646` |
| DLL et version jouable à jour | ronde `4ad71df`, 27/12, 2 h 13 |

Fait ne veut pas dire validé : Tom n'a rejugé ni La Trame, ni la caméra, ni les sons.
