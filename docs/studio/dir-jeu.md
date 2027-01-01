# Tableau de la direction Jeu et interface (`dir-jeu`)

> **Fermé le 1/01/2027 (décision 349).** Ce tableau garde l'état du 1er janvier et ne s'écrit plus : le chantier en cours est dans [chantier.md](chantier.md), les lots rangés dans [reste-a-faire.md](reste-a-faire.md).

Périmètre d'écriture : `godot/game/**`, `godot/ui/**`, `godot/editor/**`, `godot/shore/**`, `crates/core_sim/**`, `crates/eco_sim/**`, `docs/specs/**`, `docs/propositions/**`. Charte : [README.md](README.md). Plan : [session.md](session.md). Lignes ouvertes : [reste-a-faire.md](reste-a-faire.md). Historique : [archives/dir-jeu-2212.md](archives/dir-jeu-2212.md).

## Les chantiers du 1/01 (décisions 319 et 327)

- **Strate du monde ouvert** (spec 049, décision 320) : un jour intact, une nuit au gîte, une fuite, une autre berge comptent et s'annoncent. Tests Rust, `OPEN STRATE: PASS`, `SAVE SAFETY: PASS`, images en « élevé » ; `dir-son` et le `juge` : oui. **Dans la version de Tom depuis 10 h 14** ; rejouée à chaque ronde. Pas joué : une vraie fuite, un vrai lac.
- **Boire à la nage** (1/01, `_feed_pose`) : le nageur attendait quatre secondes des pattes qu'il ne pose jamais ; 1,2 s maintenant, borné par `DRINK: PASS`. `LIFE: PASS` deux fois sur deux, 50 contrôles sur 50, en « élevé », DLL de la Strate. Pas vu : une bête affamée qui nage au-dessus d'une touffe hors d'atteinte renoncerait plus tôt ; un très long cou pourrait dépasser la borne.
- **Nuit loin du gîte** (spec 050, décisions 321 et 336) : **finie, dans la version jouable depuis 16 h 54 (`565132aa`, ronde réussie)**. Le parcours de la ronde montre la nuit, la phrase et l'invite « Te coucher ici » ; il ne se couche pas. L'endormissement et l'aube ne tiennent que par `NIGHT OUT`, `MARK` et `OPEN STRATE`, sans fenêtre. **Dette visible, acceptée** : le corps dort debout, museau au sol, yeux ouverts ; la pose couchée va à `dir-creatures`, après la carcasse.
- **PAUSE du 1/01, 17 h 57 (Tom).** Rien ne tourne. Les deux lots ci-dessous sont sauvés par des commits dans leurs copies, marqués WIP : aucun n'est entré. Reprise sur le mot du producteur, dans l'ordre : la tête, la règle A, le pont B, puis C.
- **Onglet « Tête » de La Trame** (spec 052, décision 328) : **pas fini.** Réuni avec la tête de `dir-creatures` (`284c1986`), branche `trame/fusion`, **`30dc3dbc`**, copie `strate/tree`. Sur `d23b4de4`, avec leur DLL de 16 h 49 : `HEAD`, `STRANGER`, `GAPE` et `HEADLESS-CHECK` PASS. `30dc3dbc` répond au deuxième verdict de `dir-son` (changer de régime perdait une bouche agrandie sans le dire ; prix demandé une fois par choix) et **n'a jamais été lancé**. **À la reprise** : `bash out/essaim/dir-jeu/tete/preuves.sh` (la DLL `284c1986`, md5 `3ad5d4e1…`, est déjà dans la copie) ; lire « slowest call », 50 ms au plus, machine au calme ; puis `COPIE=<strate/tree> TAILLE=1920x1080 bash dernier.sh`, images regardées, deuxième et dernier passage du `juge`, `dir-son` sur la différence depuis `f3f70cf6`. Poser ensuite les commits sur `a9439ca7`, et rejouer les preuves sans fenêtre, `headless-check` et `verif-fils` avec sa DLL.
- **Carcasse entamée** (spec 054, décisions 333 à 335 et 339).
  - **A (règle)** : écrite, **`6a0b16db`**, branche `carcasse/a-entree`, copie `tete/tree`. Les cinq points du deuxième verdict de `dir-son` sont traités et relus par moi ; formatage et clippy verts. **Manque** : `cargo test --release --workspace` sur ce commit (arrêté en route), puis le oui de `dir-son` sur la différence depuis `bc52780f`. **À la reprise** : `bash out/essaim/dir-jeu/carcasse/A-entree.sh`.
  - **B (pont)** : écrit, **`a93e49b4`**, branche `carcasse/a`, 128 essais du pont verts. **Manque** : `core_sim`, clippy et la preuve Godot à rejouer, une relecture, la réunion à la main avec le lac (attendre le numéro de `dir-monde`, `28e24ae1` est périmé).
  - **C0 (touche « Mordre » et geste)** : prêt, `JAWS: PASS` sur six corps, images vues ; entre avec C. **C (mordre et manger en jeu)** : pas commencé, après B et la mort visible de `dir-monde`. Petit lot d'après : la gueule tournée le long de l'os (`6c72e3d9`).
  - Ordre d'entrée convenu avec `dir-monde` : lac, A, `over`, B, D1, D2, affichage du repas, `set_deadly(true)` en dernier. Consignes : `out/essaim/dir-jeu/carcasse/`.
- **Vu en passant, pas ouvert** : les yeux de La Trame se paient sans effet au monde ouvert ; les « + 15 % de réserves au départ » n'y sont pas donnés ; la couche « Lieux » de la Strate n'y compte pas, donc 100 % est hors d'atteinte ; une annonce en attente se perd si l'on revient au menu (la récompense, elle, est gardée).

## Défauts corrigés le 31/12 (deux relectures du producteur)

Notes : `out/essaim/producteur/fond-3112/8-bugs-scripts.md` et `9-sauvegardes.md`. Un commit par défaut, chacun avec un contrôle sans fenêtre qui échoue sans lui. **Rien n'a été regardé en jeu** : vrai Alt+Tab, vraie manette, vrai clavier français, vrai passage en plein écran, aspect des cartes et de l'aide du globe restent à voir.

| Commit | Ce que voyait le joueur |
|---|---|
| `25d3283` | l'eau continuait pendant qu'on était dans le Kyste |
| `9bcfcaf` | Alt+Tab pendant le chargement : le monde ouvert démarrait sans pause |
| `dc21279` | une vie illisible rouvrait la cellule sans un mot (décision 304) |
| `d67b63f` | cellule et rive : « Réessaie » partait sans garder (suite de la 254) |
| `1deaec9` | retour au menu sans explication |
| `383a6ec` | « Monde ouvert » remplaçait la vie en cours sans prévenir (305) |
| `7b8f384` | le globe n'avait pas de retour au menu |
| `ffc03fe` | souris perdue sous le menu pendant la mort ; échec de sauvegarde à l'aube effacé avant d'être lu ; un avis en effaçait un autre |
| `026cf6e` | l'invite du Kyste ne nommait que la touche du clavier |
| `da7da4b`, `0a72ab1` | changer une touche créait des doublons, entre l'eau et la terre et à la manette |
| `e869707` | un plein écran raté restait enregistré si l'on fermait le jeu |
| `f74e32f` | le guide et le Kyste nommaient des touches fixes |
| `00bf7410` | mettre la cellule en pause ne gardait rien (312) |
| `875e8cdf` | l'eau continuait pendant l'Alt+Tab (312) |
| `65af3adb` | des réglages abîmés disparaissaient sans un mot (311) |
| `1dce15fe` | une planète qui ne venait pas laissait le globe vide, sans fin (310) |
| `8781e570` | attentes sans fin à l'ouverture du monde ouvert (310) |
| `71a78c8b` | une place absurde ouvrait le monde dans le vide (310) |
| `f90fce40` | Calme, Vive et Rude ne changeaient rien aux bêtes (313) ; trois relecteurs, commit oui ; DLL posée par la ronde `6f3c5ee8` |
| `2fa6cd4d` | une partie ouverte ailleurs ou abîmée le disait mal, et le curseur partait sur une vie perdue |
| `12895477` | « Quelle allure ? » : le texte de Rude sortait de sa carte, et l'écran parlait de la rive |
| `f027fbbb`, `da832188` | un gîte absurde dans la sauvegarde restait au fond de la mer ou au-delà du pôle (310) ; trois relecteurs, commit oui ; **demande une DLL neuve (ronde)** |
| `8dd0f4b9` | deux fenêtres du jeu ouvertes ensemble pouvaient effacer la partie l'une de l'autre, même à la première ouverture ; « Continuer » pouvait disparaître ; **demande une DLL neuve (ronde)** |
| `036a965c` | une partie d'une version plus récente était jugée abîmée, ou perdait ses jours (317) ; relectures : deux non, corrigées, puis oui |

- **Constat faux** : à la manette, X ne fait pas l'effort. Le « bouton 2 » de `burst` est le clic droit de la souris.
- **Reste à faire** : la pluie et le soleil lus par la règle dans l'image (9) et les seuils de règle en GDScript (17), à passer en Rust ; rendre une copie de sauvegarde depuis le menu (G5) ; une moitié de G2 ; le zoom à la manette (16) ; dire qu'une partie vient d'une version plus récente (G1), après la spec 046 de `dir-son`.
- **Vu à la ronde du 01/01, à ne pas ouvrir seul** : la nuit, le repère peut dire « Gîte, 5429 m » avec « Rentre dormir à ton gîte ». Cinq kilomètres à pied de nuit : consigne impossible. Il faut une règle (dormir sur place, ou un gîte de fortune).
- **Preuve qui mentait** : jusqu'au 01/01, `PAUSE BARE: PASS` du banc complet sautait ses deux dernières étapes (partie non gardée au retour au menu, croix de la fenêtre). Les PASS d'avant ne les couvrent pas. Le verdict dit maintenant combien d'étapes ont tourné.
- **Limites des sauvegardes** : deux vraies fenêtres sur la même lignée de cellule sont conformes (essai de `dir-technique`, 01/01, `56c3551e`, au clavier) ; pas essayés : la première dans le monde ouvert, deux lignées de front, la manette. Une lignée vue vide, jouée puis fermée ailleurs entre-temps, se recommence sans avis (l'ancienne reste en `.ancienne`).
- **Strate** : premier gîte, nuit intacte, traces de fuite, et les titres Riveraine et Fuyarde ne se gagnent plus dans le monde ouvert ; lot commun 4 (316). La nuit loin du gîte : lot commun 5.
- **Limites connues** : quitter entre une division et le choix de la pièce perd cette pièce (règle Rust) ; si un fil de calcul ne répond plus, le jeu attend encore ce fil à la fermeture ; après une mémoire de menu perdue, « Continuer » ouvre la première lignée des cartes.
- **Images** des cartes et des phrases (« élevé ») : `out/essaim/dir-jeu/cartes/images`.
- **Petits défauts vus** : une partie de cellule illisible fait paraître sa lignée libre ; les cartes n'écoutent ni Échap ni B ; le son de danger reste figé pendant le Kyste ou la pause ; un doublon de touches déjà enregistré reste jusqu'à « Rétablir par défaut » ; La Trame et le globe ne lisent que la manette 0 ; quitter pendant que l'ouverture se précharge a bloqué le moteur une fois, sans écran.

## Campagne d'optimisation du 31/12 (décisions 285 à 288, 291)

Mesures et images dans le monde ouvert seulement. **Aucun gain en images par seconde n'est prouvé** : la carte graphique limite, et seule `dir-technique` mesure.

| Lot | Commit | Gain compté | Pas prouvé |
|---|---|---|---|
| Recentrage du monde, tous les 1 536 m : ne plus relire ce qui ne porte aucune place | `a5adfa0` | script du recentrage : toundra 38,1 à 9,6 ms, prairie 54,7 à 18,5, forêt (« bas ») 72,9 à 10,8 | ronde du 31/12, 21 h 02 (`2a4b5f1`) passée, course à travers un recentrage comprise ; aucun troupeau regardé pendant un recentrage |
| Verre : un rectangle par groupe, écran lu sous le verre seulement, thème réécrit s'il change | `61ae338` | verre dessiné : 2 171 728 à 177 624 px avec une réserve à 35 %, 153 560 à 128 344 au repos | temps de carte graphique ; un anneau qui naît, en mouvement ; repas, annonces, cellule, globe. `juge` : passe |
| Jauges : le cadran du jour à part des anneaux | `3cb3e46` | script des jauges : 520 à 345 µs avec une réserve à 12 %, rien au repos | |

- **Écarté** : la liste des lacs relue moins souvent (0,15 à 0,2 ms par image au mieux, touche au niveau de l'eau). Prouvé identique, gardé dans `out/essaim/dir-jeu/opti-monde/lacs-seuls.patch`.
- **À demander à `dir-technique` quand la machine se libère** : une course de plus de 1,5 km en prairie avec un troupeau (un vrai recentrage) ; une réserve sous 40 %, avant et après `61ae338`, avec le repos comme témoin.
- **À rejouer** après tout changement de `rig.gd`, `soft_flesh.gd`, `veil_rig.gd` ou `creature.gd` : `godot --headless --path godot --script res://world/rebase_proof.gd` (`REBASE: PASS`).
- **Scripts des troupeaux : pas de lot.** Paquet réuni, la pose a perdu 1,3 ms au banc des troupeaux sans que l'image change : la carte graphique limite. Les voix ont déjà été allégées par `dir-son` (`9f23655`). Ce qui reste hors de la pose vaut 0,3 à 0,5 ms au mieux, estimé : trop peu pour se mesurer, donc à ne pas ouvrir. À rouvrir si le processeur redevient la limite. Plan prêt : `out/essaim/dir-jeu/troupeaux-scripts/PLAN.md`.
- **Défauts vus en passant, non corrigés** : la première bête posée a bloqué le jeu 5,3 s avec un dossier de données neuf (cause inconnue) ; une bête qui regarde le joueur à plus de 60 m peut sursauter au recentrage (`creature.gd:752`) ; changer un réglage efface le verre dense des menus ouverts ; `rebase_proof.gd:103` devrait exiger des listes non vides.
- **Cinq lots de la campagne d'avant, écrits et jamais commités**, dans `out/essaim/dir-jeu/` : `verre/` (dépassé par `61ae338`), `trame-perf/` (la Trame), `regles/` (cellule et bois), `arrivee/arrivee.patch` (entrée dans le monde), `gueule/t2.patch` (geste de morsure du joueur). Aucun n'est à relancer sans accord du producteur.

## État au 27/12, fin de journée (arrêt demandé par Tom)

Rien ne tourne, rien n'est dans les files. Journal complet, heure par heure : `out/essaim/dir-jeu/REPRISE.md`. Chaque lot rangé a sa propre note : où il est, son empreinte, ce qui est prouvé, la première commande.

**Commité aujourd'hui**

| Lot | Commit | Prouvé | Pas prouvé, ou limite connue |
|---|---|---|---|
| Chasse, second passage (décisions 249, 250) | `c77257b` | règles, 156 essais ; clippy | pas jouable : le pont T4 manque |
| Textes, repères, soif, noyade (251, 252) | `174d5f1` | sans fenêtre et en fenêtre ; `juge` levé | |
| Spec 043, le gîte grandit avec le corps (256 à 260) | `cb8d741` | spec seule | aucun code |
| Vraie pause, noms des espèces, caméra au gîte (253 à 255) | `2e2e3ff` | `PAUSE BARE`, `SAVE SAFETY`, fenêtre ; `juge` : pause 9, options 7,5 | caméra au gîte refusée (5) ; au-delà de 186 kg, le corps dépasse du toit ; une vraie manette jamais essayée |
| Soif au désert : le marcheur de l'essai | `f60f71f` | 12 vies sur 12, 200 eaux sur 200 | **une minute perdue tue à 3 à 5 naissances sur 250** (ci-dessous, n° 1) |
| Troupeaux : place voisine (270) | `32b0dfd` | essais en release, trois `reviewer` | pas regardé en jeu ; dix minutes de conduite pas rejouées |
| L'horloge du pays, la nuit accélérée (272, 280 à 284) | `18f9ebc` | règles en release ; `SAVE SAFETY`, `SPECIES KEPT`, `PAUSE BARE`, `SONDE`, `HEADLESS-CHECK`, vraie nuit en fenêtre ; relecteurs d'accord | 33 à 37 ms par image en dormant, machine chargée, réglage bas : pas mesuré au calme ni en « élevé » ; silence des bêtes en rattrapage sans essai ; **une partie d'avant n'est plus proposée** (décision 214), son fichier est copié à côté |

**À reprendre, dans cet ordre**

| N° | Lot | Où | Ce qui manque |
|---|---|---|---|
| 1 | **Une eau à portée de chaque naissance (279)** | chiffres : `lot1/REPRISE.md` | la règle et son code. Cible : à l'allure des flèches, une minute perdue ne tue nulle part, soit 230 m à pied au plus |
| 2 | Boire et nager, second tour (245 à 247) | `boire2/REPRISE.md` | version finale jamais compilée ; trois points du `juge` écrits sans image |
| 3 | Souches, troncs, parois du gîte (273) | `decor/REPRISE.md` | version finale jamais compilée ; huit images ; puis la caméra au gîte |
| 4 | Signes avant une charge | `decor/signes/REPRISE.md` | images et `juge` ; la bête à long cou ne s'arrête pas sur une annonce courte ; `warn_left` dans le pont ; puis le silence du danger (`dir-son`, `adf5ac4`) |
| 5 | Bestiaire : le regard (274 à 278) | `bestiaire/REPRISE.md` | version finale jamais compilée ; 25 défauts à planter ; trois `reviewer` (il écrit sur le disque) |
| 6 | Bestiaire : l'écran | `bestiaire4/REPRISE.md` | jamais lancé ; après le n° 5 |
| 7 | Suites de l'horloge | `horloge/REPRISE.md` | dormeur malade et affamé dans l'essai Rust ; une phrase quand le pays gardé est illisible ; la phrase de la mort rattrapée peut être effacée par celle de l'aube |
| 8 | Pont de la chasse (T4), puis E7-1b | `betes/pont.md` | tout. Sons de morsure prêts (`docs/son/morsure.md`) |
| 9 | Gîte qui grandit (spec 043, G1 à G3) ; couvée (spec 040) | `couvee/A-SAVOIR.md` | tout ; règles 7 et 17 de la spec 040 à corriger (`out/essaim/dir-creatures/portees/A-POSER.md`) |
| 10 | Parties entre amis : lignes du producteur dans `open_world.gd` et `game.gd` | producteur | pas touché aujourd'hui, à sa demande |

Petites dettes : `shore_hud.gd:274` (« Rect2 size is negative » si la rive s'ouvre le soir) ; `open_bodies_proof` en échec sur trois contrôles, cause pas trouvée, quatre commits suspects dans `decor/REPRISE.md` ; `veil_birth_proof` périmé (l'espèce 42 n'a plus d'ailes) ; étiquette « duvet N brins » de `trame_proof.gd:648` ; couleurs du panneau de robe jamais regardées ; sons du sommeil dehors à brancher (`out/essaim/dir-son/dehors/BRANCHEMENT.md`) ; `open_world.gd` dépasse 1 000 lignes depuis la pluie (`c2010e0`).

En attente de Tom : ses dix réponses à `docs/propositions/gameplay-complet.md` ; un très grand corps peut-il perdre son toit (oui par défaut).

## Campagne performances (26/12, décisions 145 et 147)

Phase 1 faite : quatre notes en lecture seule dans `out/essaim/dir-jeu/perf/campagne/` (`1-core_sim`, `2-eco-planete`, `3-monde-ouvert`, `4-interface-editeur`). **Tous les gains sont estimés**, sauf mention contraire. Rien pour la rive seule.

Ce qu'elles disent :
- Nos règles n'expliquent ni les 22 à 29 images/s de la toundra, ni le gel de 0,7 s. `eco_sim` n'est appelé par aucune autre crate : aucun lot.
- Le plus gros est hors de nos fichiers : naissance d'une bête (`dir-creatures`), semis, tirage d'espèce et pose des bêtes (`dir-technique`, T1), carte des traces refaite tous les 0,3 m (`dir-monde`). Pistes écrites dans leurs tableaux.

**Lots de la phase 2, fichiers disjoints** (J1 à J4 de front, sur signal du producteur)

| Lot | Contenu | Fichiers | Preuve | État |
|---|---|---|---|---|
| J1. Verre et HUD | un rectangle de verre par groupe au lieu d'un seul presque plein écran quand une réserve passe sous 40 % ; pas de lecture d'écran hors des vésicules ; réglages appliqués seulement s'ils changent ; cadran à part ; horloge des seuls corps visibles (fiches A1 à A5) | `ui/glass_body.gd`, `membrane.gd`, `settings.gd`, `loading_veil.gd`, `shaders/ui/glass.gdshader`, `shore/shore_hud.gd` | mêmes vues avant et après, réserve à 35 % puis 12 % ; écrans du menu | **fait le 31/12** (`61ae338`, `3cb3e46`), voir plus haut |
| J2. La Trame | visibilité des yeux et de la bouche calculée une fois par os ; recul de la caméra en une passe ; peau lancée au repos du geste ; ombre pliée dans un fil ; champ de vue gardé ; sol sans calcul nul (B1 à B6) | `editor/trame.gd`, `trame_stage.gd`, `trame_shadow.gd`, `trame_water.gdshader` | ancienne et nouvelle réponse égales sur quatre familles ; `trame_proof` | à faire |
| J3. Règles pures | cellule : une seule grille de nourriture par pas, rayons calculés d'avance ; bois : case du bruit gardée en mémoire (note 1 F, note 2 fiche 4) | `core_sim/src/world.rs`, `woods.rs`, `woods/draw.rs` | `GOLDEN`, `draws_are_frozen`, `a_seed_makes_one_wood` verts **sans y toucher** ; trois `reviewer` | à faire |
| J4. Vivre dans le monde ouvert | semis des plantes sur un fil (2,9 et 51 ms relevés au pire, machine chargée) ; eau et air relus une fois par place ; eau lointaine cherchée dès 50 % de soif ; abri sous les arbres lu dans les troncs déjà connus (note 1 E, note 2 fiches 2 et 6, note 3 F6) | `world/open_life.gd`, `open_life_proof.gd`, `open_trunks.gd`, `pont/wild.rs` (annoncé dans `pont.md`) | mêmes plantes, même abri, comparés à chaque image d'une course ; `LIFE: PASS` ; trois `reviewer` | **fait** (26/12) : `LIFE: PASS` ; course de 1 824 images sous les arbres, 0 écart sur l'abri, 12 comparaisons de plantes sans une de moins ; tests du pont, `wild`, `forage`, clippy ; trois `reviewer`. Gain de temps pas mesuré. **DLL à refaire** ; avec l'ancienne, le semis reste direct (pas essayé). Au début d'une vie, l'eau se cherche encore chaque seconde, jusqu'à ce qu'on ait bu |
| J5. Entrée dans le monde ouvert | scène et planète préchargées depuis le menu ; pas de 3D sous le rideau opaque ; sons de l'Étiage préparés d'avance (note 4 A6, pistes 2 et 3 de `dir-technique`, piste de `dir-son`) | `game/game.gd`, `open_door.gd`, `ebb_sound.gd` | première image après le rideau identique, sinon retiré | **après le lot E** |

**Écarté ou plus tard** : mémoires dans `planet/height.rs` (gain faible une fois les semis sur un fil) : **aucun lot dans `planet/`, le lot 3a de `dir-monde` n'a pas à nous attendre** ; grains de la cellule filtrés en Rust (la cellule a de la marge) : après la mesure finale, avec `dir-technique`.

**Ce que le débranchement fait perdre au joueur**, du plus gênant au moins gênant : voler et plonger (rendu par F), la couvée (seul changement de corps après La Trame), la pause (D), les signes avant une charge, le guide, la musique, la météo, trois exploits et trois trouvailles de la Strate. Ordre des reprises (décision 150) : F, D, G, puis la couvée ; musique à `dir-son`, météo à `dir-monde` ; le guide n'est pas repris tel quel. Liste vide : l'entrée « Ancienne rive » disparaît.

**À trancher hors campagne** : `Herds::step` avance au temps de l'image, pas à pas fixe (piste 1 de `dir-technique`). Le changer change la conduite des bêtes : lot de règles à part, après la campagne.

**Lots en cours, un agent, dans cet ordre** (consignes : `out/essaim/dir-jeu/lots/`)

| Lot | État |
|---|---|
| Copie gardée `troupeaux/tree` | supprimée par le producteur (26/12), tout était dans la branche |
| A. Ce qui n'existe que sur la rive | **fait** : [rive-vers-monde-ouvert.md](../systemes/rive-vers-monde-ouvert.md). Lecture du code seule, rien essayé en jeu |
| E. « Nouvelle lignée » mène au monde ouvert, la rive reste au menu sous « Ancienne rive » (décisions 147, 149, 150), un seul commit qui se défait | **fait** (26/12) : `SAVE SAFETY: PASS` (556 cas de panne) ; du menu au monde ouvert et retour, grand et petit corps, reprise au même endroit ; partie de rive d'avant identique à l'octet ; trois `reviewer`, puis un second passage sur les sauvegardes. Restent : réserves promises par La Trame, dépôts de la Strate annoncés, caméra qui reste dehors quand on entre au gîte (lot ouvert) |
| F. Voler et plonger sans le menu de debug | **fait** (26/12) : commandes, leçons, sons, reprise en l'air ou sous l'eau ; page `vivre-dans-le-monde.md` |
| D. Menu de pause | consigne prête ; après F, quand T5 rend `open_world.gd` |
| G. Signes avant une charge : phrase, cri, chevrons, regard en arrière | consigne prête ; après D, J4 et T1 |
| B. Un nom pour chaque espèce | consigne prête ; après T1 de `dir-technique` si `pont/herds.rs` est touché |
| C. Parois du gîte, bois mort, bête immobile | consigne prête ; après D, J4 et T1 |

## Reprise à neuf (25/12, après le retour du quota)

**Fait et prouvé**
- Règle de pente finie (décision 123) : un ressaut ne retient plus un corps sur un versant raide, on ne grimpe presque plus de bosse en bosse ; les quatre épreuves manquantes sont écrites. Preuve : tous les tests de `core_sim`, parois et chemins garantis compris, et clippy ; relu par moi, sans `reviewer`. Tableau : [pentes.md](../systemes/pentes.md), « Les épreuves ». Essayée dans le ruban, quatre épreuves PASS (`02b0b5d`) ; pas encore manette en main. Branchée dans le ruban seulement, ni sur la rive ni pour la faune.
- Cellules tirées, étape 1 (`cf22d99`, décision 122) : le jeu ouvre sur la mare tirée, `pond()` la décrit, une partie reprise retrouve la sienne. Équilibre mesuré avec des robots : du même ordre que la mare fixe. Page : [mare-tiree.md](../systemes/mare-tiree.md).

- Cellules tirées, étape 2, l'affichage : matières, nuances, teintes et noms lus dans `pond()`, même mare à la reprise (12 cas), `--pond=fixed`. Preuve : `HEADLESS-CHECK: PASS`, 46 tests du pont, clippy ; `juge` : retoucher (mares 7, espèces 8, rivale 6, sœurs 5, menace 9, beauté 8), puis noms agrandis et sœurs éteintes, regardés par moi, `juge` pas repassé. Planche : `out/essaim/dir-jeu/mare-image/planche-deux-graines.jpg`. **Ronde à attendre.** Reste : vues de près, deux mares diffèrent surtout par la couleur du fond.

- Faune sur la planète générée (pas branchée en jeu) : 100 tirages, toutes les garanties tenues tant qu'on suppose passer à pied partout ; seuils de climat calés, frontières de mer prêtes dans le tirage, masses de la règle 7 (décision 125). Preuve : 12 tests `fauna` en `--release`, clippy ; compte des dix graines fait avant le changement de masses, qui ne touche pas au tirage ; relu par moi, sans `reviewer`. Page pour Tom : `out/essaim/dir-jeu/faune-carte/qui-vit-ou.md`.

- Sœur d'une rivale : la couleur de sa lignée, ternie, et l'anneau en points, sans nom (`kin` dans `cells()`). Preuve : `HEADLESS-CHECK: PASS`, 46 tests du pont ; regardé par moi, `juge` à repasser avec les petites espèces. Image : `out/essaim/dir-jeu/soeur/planche-soeurs.jpg`. DLL à la prochaine ronde.
- La graine est tirée avant le globe (`a163bf7`) : la planète qu'on tourne est celle qu'on joue. Preuve : `HEADLESS-CHECK: PASS`, graine jouée égale à la graine tirée ; l'attente du voile sur `planet_ready` n'est pas essayée, elle demande la scène de `dir-technique`.
- Petites espèces plus variées (décision 128, `POND_VERSION` 3) : huit plans de corps, quatre groupements, essaim fin ou étoffé. Preuve : tests de `creature_core`, `core_sim` (`lib`, `pond`, `rules`, `complements`, `opening`), `server`, `godot_bridge` ; clippy ; `HEADLESS-CHECK: PASS`. `juge` : retoucher (graines distinctes 8, crédibles 7, groupement 6, confusion 6, beauté 8 ; sœurs : lignée 8, confusion 7, couleur 6). Image : `out/essaim/dir-jeu/petites/planche-petites.jpg`.
- Retouches du `juge` faites (`POND_VERSION` 4) : nom, teintes, essaim, organites. Preuve : mêmes tests, clippy, `HEADLESS-CHECK: PASS`, captures des graines 1, 27, 5 et 6 regardées par moi, `juge` pas repassé. **Phase cellule fermée** (Tom, 25/12) : plus de retouche.

**Campagne performances, pistes de `dir-son`** (26/12, lues dans le code, rien mesuré)
- `godot/world/open_herds.gd:139-145` et `:350` : demander la voix d'une espèce dès que sa peau commence à pousser, pas quand elle est finie ; aujourd'hui les premiers cris à l'arrivée peuvent manquer. Passer aussi le squelette déjà lu : `_voices.species(species, kind.entry.merged(HerdVoices.measures_of(kind.first.plan)))`, prêt côté son, pas essayé en jeu. Détail : `out/essaim/dir-son/perf/3-voix.md`, lignes 3 et 4.
- `godot/game/ebb_sound.gd` : sons calculés sur le fil principal, à-coups de 20 à 50 ms estimés. Tout préparer dans `Ebb.prepare()`, sans changer l'ordre des tirages. Seulement si l'Étiage reste dans le parcours.

**Attendu des autres** : de `dir-monde`, une ligne quand la carte change encore : relancer `real_maps_ten_seeds` (deux minutes).

**Reste à faire, dans l'ordre**
1. **Fait** : des espèces paisibles tirées de la graine vivent dans le ruban (`troupeaux.md`), naissance protégée (`65b8479`, décision 135). Vu en fenêtre, « élevé » 1080p, graines 1 et 2 : `out/essaim/dir-jeu/troupeaux/pont/f2-g1/p-a.jpg`, `f1-g2/p-tout.png`, `f4-g1/p.png` ; regardé par moi, `juge` pas passé. Reste : 30 à 40 ms à chaque naissance de bête, petites bêtes perdues de loin, une sociable qui vient voir jamais vue à l'écran.
   Voix de `dir-son` branchées (`e0ee956`), deux voyages essayés. Vie dans le monde en Rust, relue par `reviewer`, pas branchée : besoins communs (`4fb46e7`), `core_sim::wild` (`4bc5df3`, décision 136).
   **Clôture du 25/12, branché en jeu** : espèces fortes à l'écran (`930443d`, décision 141) ; nourriture et eau douce (`97ec556`) ; entrée « Monde ouvert » au menu, par le globe et le lieu (`20823be`) ; survie jouable, spec 026 V4 (faim, soif, nuit, gîte, mort, reprise, sauvegarde). Preuve : `vivre/porte/run.log` (`PORTE: PASS`) et `vivre/fusion/vie.log` (`LIFE: PASS`), « élevé » 900p, images regardées par moi, `juge` pas passé. Un vrai coup de bête qui tue, la manette et le gîte sur la glace ne sont pas essayés.
   **À reprendre d'abord** (après les retours de jeu de Tom, qui passent devant) : a) « Naître ici » puis cellule puis monde ouvert, à la place de la rive (décision 140), avec le corps de la lignée et le préchargeur de `dir-technique` (`dir-technique/prechauffe/prechauffe.patch`) ; b) les lacs par la règle commune `core_sim::planet::lakes` (`8483d33`) dans `Laid::depth_mm` et `wild::water` ; c) les bêtes évitent les troncs (`core_sim::woods`) et le bois mort ; d) un but visible pour la première demi-heure.
   **Défauts connus du monde ouvert** : on traverse les parois du gîte et une bête immobile ; caméra serrée dans le gîte ; rivières invisibles, on boit au sol sur le mot « Boire » ; les espèces n'ont pas de nom dans la phrase de mort ; l'annonce d'une chasseuse à 40 m se lit mal ; « La chute t'a blessée » vu après un voyage du pilote, cause non cherchée ; pas de menu de pause ; restes signalés à la fermeture avec `--world=open` (interface de `game.gd` créée sans servir).
2. Rondes lues jusqu'à `00c4d6a` : tout passe, cellule et globe compris.
3. Textes qui nomment encore la vraie Terre (décision 120) : `docs/propositions/monde.md` § 4. L'ouverture est à `dir-technique` (décision 131).
4. Remplacé le 26/12 par les étapes E7-1 à E7-8 de la spec 018. À prévoir (son message du 25/12) : `species_from` peut rendre `None`, il faut alors l'essai de graine suivant (règle 22) ; `Reference` gagne `bulk_cm2`, à sauvegarder ; taille 48 acceptée par `creature_mesh` ; sur 12 mondes de 48 espèces, 6 corps introuvables, deux au plus par monde ; ne figer aucune espèce dans une sauvegarde de test avant son étape 3, les traits du corps changent encore.

À savoir : deux rivales peuvent avoir des contours proches ; le tirage ignore la température du lieu quand il vérifie qu'un corps se nourrit ; `world.rs` dépasse 1 100 lignes.

**Défauts de la cellule, pour plus tard** (phase fermée) : dans l'ombre, une rivale paraît parfois plus sombre que sa sœur ; l'essaim n'a que trois matières, deux graines peuvent donc avoir le même essaim pâle ; un groupe entier tient rarement dans l'image.

### Passe textures et relevés

**Passe textures** (`out/essaim/dir-jeu/polish-*/`, « élevé » 1080p). Page : [cellule-image.md](../systemes/cellule-image.md).

| Lot | Commit | Preuve | Reste |
|---|---|---|---|
| Cellules : cinq matières par espèce, couleurs franches, liseré de menace | `9790fbe` | `HEADLESS-CHECK: PASS` 113 s ; `polish-cellules/paire-palier6.jpg` regardée ; `juge` 6,5/10 avant les dernières corrections, pas repassé | coût + 0,39 ms, au-dessus du seuil de 0,3 (mesure appariée de `dir-technique`), à alléger : bruit lu dans une petite texture ; lignées rivales, billes vertes et plastes jamais croisés en partie |
| Fond : cinq eaux, débris retirés à chaque tour, ombres sans période | `51d1c13` | `HEADLESS-CHECK: PASS` 117 s (avant les deux dernières retouches de shader, puis captures sans erreur) ; `DUSK_MATCH` 0,0022 ; `juge` : garder (terne 8, coutures 7, variété 7, microscope 6, lisibilité 6), ses défauts 1 et 2 corrigés ensuite ; `polish-fond/img2/apres3b.jpg`, `apres6.png` | coût des shaders + 0,13 ms (mesure appariée), scripts pas mesurés ; mouvement jugé sur images fixes ; eau pauvre de près par endroits |
| Fuite de l'ombre du passage, fiche des couleurs au microscope | `4bd7579` | `HEADLESS-CHECK: PASS` 114 s | rien : plus aucun « never freed » au journal de la ronde `82de524` |
| Éditeur (sol, eau au loin) et Étiage (eau, vase, berge) | `b088603` | `HEADLESS-CHECK: PASS` ; `juge` : garder les deux, avant retouche (Étiage 8, 7,5, 7, 6, 8 ; éditeur 7, 5, 6, 4, 8) ; retouches regardées par moi seul : `polish-etiage/it7/trame-nu.jpg`, `it5/ebb/`, `avant-apres-etiage.png` | éditeur : + 0,52 ms, au-dessus du seuil ; galets et coquilles trop semblables, posés dessus ; rides en bandes. Étiage : lueur de la berge floue et droite ; pas de surcoût (5,98 → 4,96 ms), à refaire au calme. Mouvement, scintillement au loin et corps extrêmes pas vus |

Ronde `9a214a8` : PASS, 26 captures sur 26, avec tous les lots du tableau. `cell_proof.gd` coupé en deux pour le lint (`cell_giants.gd`, même commit).

**Monde ouvert** : part « règles » de la [spec 018](../specs/018-especes-du-monde.md) écrite (`c0b12c5`, décisions 108 à 110). E7.0 commité (`core_sim::fauna`) : tests de `core_sim` et clippy verts, **pas branché** (rien ne l'appelle encore), relu contre la spec par moi seul, sans `reviewer` ; tableau `out/studio/faune-deux-parties.md`, page [especes-du-monde.md](../systemes/especes-du-monde.md). Suite : E7a, après E4 de `dir-creatures` ; modèle 3 d'`eco_sim` (E7d), après la carte du monde. Module `core_sim::planet` ouvert à `dir-monde` et `dir-technique` (accord du 23/12) ; j'y attends `climate_at` et `provinces`. À lever avant la preuve de fin de la spec 017 : à-coups des petits préparés la nuit (240 ms) et du premier plouf (343 ms).

**Bêtes encore imposées** (Tom, 23/12 : tout est tiré à chaque partie, une bête fixe ne sert que de preuve). Relevé dans le code, rien de changé encore :

| Ce qui est fixe | Où | Devient |
|---|---|---|
| La Coureuse est de toutes les parties, dès le jour 1 ; l'Affût au jour 2, l'Aplomb au jour 3 ou 4 (corps, heures et terrain, eux, sont tirés) | `deal.rs` `hunters`, `shore/cast.rs` `ROUNDS` | une façon de chasser portée par une espèce tirée (E7c) |
| Corps de secours des trois genres quand la partie n'a pas de Donne ; robe de base de chaque genre, puis teinte tirée | `shore_cast.gd` `recipe` et `grow`, `fixed_bodies.gd` ; `safe_hunter` après 32 essais ratés (`creature_mesh/fauna.rs`) | option de preuve seulement ; repli tiré lui aussi (`dir-creatures`) |
| Graine 7 quand on démarre droit sur la rive (`--start=creature`, `shore-check.sh`) | `game.gd`, ligne 147 | gardé : preuve |
| Sauteurs et filantes : deux formes fixes, places tirées | `shore_critters.gd` | à reprendre après E8 |
| Phase cellule : cellules sauvages prises dans des recettes fixes ; lignées rivales aux noms et couleurs pris dans une liste de quatre | `core_sim/world.rs` `presets`, `game/lineages.gd` | [spec 021](../specs/021-mare-tiree.md), en cours (`out/essaim/dir-jeu/especes/tree`) ; la mare fixe reste une preuve |

## Avant la passe textures (23/12, 8 h 35)

Images et correctifs : `out/essaim/dir-jeu/` (hors git, **à ne pas effacer**). Les copies de travail ont été retirées le 25/12, à la demande du producteur ; ce qui n'existait que dans l'une d'elles est gardé dans `restes-copies-2312/`.

Ces lots sont intégrés à la branche de travail ; les numéros du tableau sont ceux d'avant le report, se fier au titre.

| Lot | Commit | Preuve | Verdict |
|---|---|---|---|
| Sillage en V, ombre floue, `wake_sound.gd` | `666db59` | `HEADLESS-CHECK: PASS` | `juge` 6,5/10, à corriger : le V se défait en virage, l'ombre se confond avec les creux noirs |
| Vue de l'intérieur du gîte (`den_room.gd`) | `0c0579a` | `SHORE-CHECK: PASS` | `juge` 5,5/10, à corriger : créature trop sombre, vue plongeante au marais, dessous du toit plat ; nuit et aube pas prouvées |
| À-coups 2 et 3 de `dir-technique` (`game/loading.gd`) | `c0d52b4` | `HEADLESS-CHECK: PASS`, `SHORE-CHECK: PASS` 36 s | gain pas mesuré |
| Sauvegarde non récrite si rien n'a changé, nœud orphelin de la Strate libéré, `ebb_film.gdshader` retiré | `8d6fdbb` | essai à part : copie `.bak` gardée, fichier abîmé ou absent récrit ; plus de `Node2D` orphelin à la fermeture | trois objets `RefCounted` restent, cause inconnue |
| Prix et faim des choix du squelette (`core_sim::trame`, décision 105) | `64d2123` | `cargo test -p core_sim` 81 sur 81, clippy, `cargo check --workspace` | **pas branché** : correctif du pont prêt pour `dir-technique`, `out/essaim/dir-jeu/squelette/pont-prix-du-squelette.patch` |
| Manger et boire en gestes, un son par geste (`shore_feeding.gd`) | `994d152` | `SHORE-CHECK: PASS`, 90 s sans erreur (12 prises, 35 mastications), images `repas/img/` : la bouche touche | première prise 2 à 5 s après l'appui (cible 1,2) ; tubercule qui disparaît à la prise ; lapement, charogne, manette pas vus |
| Premier plouf chauffé sous le rideau (`warm_splash`) | `2db153f` | `SHORE-CHECK: PASS`, 48 matières | gain pas mesuré |
| **Éditeur : squelette et chair choisis pour de vrai** (corps, pattes, muscles, corpulence) | `4c1af95`, `65f42f8` | `HEADLESS-CHECK: PASS`, bancs sans erreur, corps retrouvé sur la rive et après reprise | os en place en 0,12 à 0,22 s ; chair : image figée de 0,4 à 1,3 s à la pose. `juge` : 6/10, à corriger |
| Éditeur, seconde passe : « 16 → 45 kg », ailes repliées, étoffe en points, refus lisible ; répare l'écran des os cassé depuis `48aed7f` | « Trame second pass… » | bancs sans erreur, images `editeur2/avant-apres.jpg` regardées | **`juge` : squelette 5, chair 5, robe 6, interface 6 sur 10, à reprendre** (seconde itération, arrêtée là ; liste au point 7) ; image figée de 0,30 à 0,53 s à la pose d'une chair (`Creature.setup`) ; motif pas dessiné sur les ailes (`wing.gdshader`, `veil.gdshader` : `motif` à lire, à `dir-creatures`) |
| Petit corps visible sur la rive : l'œil contourne l'obstacle au lieu de monter au-dessus | « Shore camera: small bodies… » | `SHORE-CHECK: PASS` après intégration (7 h 57), images `camera2/c1-sheet.jpg` regardées : cadré, horizon visible | un seul lieu regardé par moi ; `juge` pas passé |
| Gîte, seconde passe : corps et entrée dans le cadre, visage éclairé, œil bas | « Den camera: frame body… » | même contrôle ; images `camera2/gite-planche.jpg`, `h3-marsh.png` | **`juge` : 6/10, à reprendre** (seconde itération, arrêtée là). À la caméra : grand corps au fond, vue bouchée par la souche ; sortie perdue quand on est au fond (hérité, petit) ; nuit trop noire à `low_streets`. Grand corps à la sortie et de nuit : pas vu. Le reste tient au modèle (ci-dessous) |
| **Chasse, cadrage** : à l'alerte et au pas la vue suit la chasseuse ; en sprint le chemin passe avant, les chevrons la situent ; le stick reprend la vue comme la souris | « Shore camera: keep the hunter… », « Shore camera: the path comes… » | au pas, visible 97 et 100 % de la charge (49 et 87 à l'origine) ; en sprint, sol à 3 m devant dans le cadre 76 et 74 % du temps (0 avant), elle 7 et 11 % ; joueur entier ; `SHORE-CHECK: PASS`, `HEADLESS-CHECK: PASS` après intégration (8 h 33) ; images `camera2/n2w-sheet.jpg`, `qi-sheet.png`, `qj-sheet.png` regardées | `juge` 5/10 à la première passe, pas repassé sur la seconde ; au pas en fuite droite, le sol devant sort du cadre 4 fois sur 5 ; retour au chemin quand une crête la cache : écrit, jamais déclenché ; pas vus : vitesse qui oscille, charge de 7 s, petit et grand corps, embuscade et ciel, souris et stick. `shore_camera.gd` est à 1000 lignes : le découper avant d'y toucher |
| Repas, seconde passe : pas et ratés rendus à `Creature.feed`, tubercule tenu puis réduit à la bouche, motte de terre fouie | « Shore meal: aim… » | `SHORE-CHECK: PASS` après intégration (8 h 26) ; images `repas2/planche.jpg` regardées | première prise : médiane 1,27 s (avant 1,86), pire 2,23 s, à portée ; 2,37 s quand il faut des pas, inchangé ; cible 1,2 s : raccourcir `State.LOOK` (0,38 s) dans `feeding.gd` (`dir-creatures`). **Boire : aucun lapement sur quatre approches du banc, avant comme après, cause inconnue** ; la règle compte la bouchée même si le geste rate ; tubercule qui pend sous le menton ; interruption pendant la mastication pas prouvée ; `juge` pas passé |
| Robe : six teintes, cinq motifs, lisibles sur tout le corps | `8ac7d9b` | planches regardées | pattes trempées trop sombres (`skin.gdshader:545`, à `dir-creatures`) |
| **Collisions du décor selon la taille** (`obstacle_rule.gd`, `obstacle_walk.gd`, décision 91) | « Shore: step over… », « Shore: keep the camera… » | joueur, trois lieux, 166 essais : 0 traversée, 0 blocage, 0 arrêt sans objet visible ; `SHORE-CHECK: PASS` ; images `collisions/images4/` regardées | série refaite après intégration (66 essais, `WALK: PASS`, 0 traversée, 0 blocage, 6 sauts sur 6 ; un trajet de retour arrêté sans objet nommé, sans suite) ; parcours à refaire ; 83 à 146 µs par image en moyenne, pointes de 2 à 5,5 ms, pas mesuré au calme ; chasseuse, Affût, très petit et très grand corps jamais vus contre un bloc ; racines et pierres du lit se traversent |

Toute la branche, sur `febe358` avec sa DLL : `SHORE-CHECK: PASS`, `HEADLESS-CHECK: PASS` (23/12, 8 h 33). Parcours de 90 s depuis `creature` sans erreur à 8 h 24, avant le repas et la seconde passe de la chasse ; aucune chasse pendant ce parcours. Jamais passée par la ronde ; rien joué à la main, rien écouté.

Chaque numéro change si la branche est reportée : se fier au titre.

**Fait et branché**

| Lot | Commit | Preuve | Manque |
|---|---|---|---|
| Sons : pas avec point de pose, déterrer, petites bêtes, choc et raclement | `8c65620` | `SHORE-CHECK: PASS`, parcours de 90 s sans erreur (754 pas, 130 fuites, 16 coups de patte) | pas écouté ; `leg` attend que `footfall` donne la patte (`dir-creatures`) ; matière toujours `pierre` |
| Herbe haute : `ShoreSim.look` à chaque pas | `8c65620` | règle seule : corps baissé à 6 m, 90 s, jamais repéré dans 0,34 m d'herbe, chargé à découvert | seuil de 0,30 m égal pour tous les corps ; à essayer par Tom |
| Robe (temps 4) sur la rive et après reprise | `efdd96c` | images `branche/robe-*` | trop timide : peau à peine changée en rousse, presque noire en ardoise, motif illisible ; `juge` pas passé |
| Tout ce qui précède | `15f946c` | `VERIFY: PASS` | rien joué à la main |

**Vérifié sur le papier** : la Coureuse peut être semée. Jour 1 : 8,0 m/s au plus pendant 7 s, contre 9,1 pour le joueur. Jour 3 : 9,8 m/s, environ 9 m repris par charge. Blessé au jour 1 (7,3 m/s), on est rattrapé. Pas vu en jeu.

**Reste à faire, dans l'ordre**
1. Correctif du prix du squelette et DLL chez `dir-technique` (à vérifier : posé ou non).
2. Cuir : ne protège de rien (`Shore::bite` ne lit pas le corps) et ralentit ; écrire la règle avant de montrer le choix.
3. Boire : la bouche ne lape jamais au banc (`repas2/water-after.log`) alors que la règle compte la gorgée ; chercher la cause.
4. Affût : sa règle Rust ignore le décor, il peut frapper à travers un bloc (`core_sim::shore`). Au pont : `CreatureBody.slow_to(speed)` pour freiner un corps à terre.
5. Sillage, seconde passe (V qui se défait en virage, ombre mêlée aux creux noirs).
6. Placer yeux et bouche ; les zones sont prêtes (`dir-creatures`, décision 101, `docs/systemes/creatures-recette.md`), attend `TrameSim.spots` (demandé à `dir-technique`).
7. Éditeur, défauts restants du `juge` : au refus, la gauche montre le choix refusé (62 kg) et la droite le corps actuel (45 kg) sans le dire ; « Bouchée » (155 % pour le corps fin, 50 % pour le fort) ni expliquée ni résumée, règle à vérifier ; ombre héritée en chair sur un écran d'os, à remplacer par un trait d'os ; textes pâles et « manque 4 » à remonter à 4,5:1 ; chiffres répétés à gauche ; tête collée au panneau gauche au temps 2.
8. Monde vivant, tranche 2, puis `reste-a-faire.md`.

**À `dir-monde`, vu à la chasse** : gerbe d'eau du sprint en grains blancs opaques, comme du riz (`camera2/qj-sheet.jpg`, en bas à droite, 960x540).

**À `dir-monde`, vu au gîte** (deux passes du `juge`) : bloc prismatique de la souche sous le toit, à remplacer par des racines ou une motte (piste : `shelter.gd` `roots()`, `Vector3.UP * 1.95 - mouth * 0.42`) ; voûte percée d'éclats de ciel ; parois en facettes, mousse étirée ; marais sans toit ; glace trop claire, même de nuit ; aucun coin sec où dormir. Pluie et ronds sous le toit : corrigés par `9b730b2`, pas revus dans mes images, prises avant. Images : `out/essaim/dir-jeu/camera2/img/h3-*`.

**Leçon gardée** : une image regardée par lot, avant le commit.

## Demandes reçues

| De | Quoi |
|---|---|
| `dir-son` (26/12) | **Une bête ne nage pas dans un lac** (lu dans le code, pas vu en jeu). `godot/world/open_herds.gd`, lignes 204 et 585 à 587 : profondeur et niveau de l'eau viennent de `_land`, qui ne connaît que la mer. `Scene.level_at` et `depth_at` de `open_life.gd` comptent déjà les lacs. Sans cela, le son de l'eau touchée n'aura jamais de brasse de bête dans un lac. |
| `dir-creatures` | **Bipède ou quadrupède (D3) : à préparer, pas encore à brancher** (le `juge` refuse la course des échasses et la croupe de la dalle sans queue ; `dir-creatures` les corrige d'abord). Ensuite, bouton et prix, dès que le pont a la clé `supports` (0 hérité, 1 bipède, 2 quadrupède ; demandée dans `pont.md`). « Quadrupède » ne change que le Chapelet : cacher ce bouton quand le corps hérité a déjà quatre pattes. Prix proposé : 12 si le corps change. **Deux pattes et queue basse sont parfois refusées** (corps trop bas) : `compose` rend un dictionnaire vide ; garder le corps précédent et dire « Cette queue traînerait par terre ». `compose` peut prendre 133 ms : l'appeler hors de l'image. Page : `docs/systemes/creatures-recette.md`. Planche : `out/essaim/dir-creatures/lot-appuis/iter-2-planche.png` |
| `dir-creatures` | **Queue choisie par le joueur (D2) : boutons et prix à brancher** (DLL à la prochaine ronde). Choix : `tail` (0 héritée, 1 aucune, 2 courte, 3 longue), `tail_set` (0 hérité, 1 basse, 2 droite, 3 dressée) ; un port avec « aucune » est refusé : griser le port et le remettre à 0. Prix proposé : longue 4, le reste 0 (`price` et `upkeep` l'ignorent encore). **Dès qu'une queue est choisie**, remplacer `lines(recipe)` par `lines_ranked(recipe, ranks)`, `ranks` venant de `compose` : sinon l'œil ou la bouche se pose sur le mauvais os. Une place de segment 255 ne se renvoie pas. Page : `docs/systemes/creatures-recette.md`, « Choisir la queue ». Planche : `out/essaim/dir-creatures/lot-queue/planche-iter2.png` |
| `dir-creatures` | **Squelette affiché sans attendre la peau (D5) : prêt à brancher.** Page : `docs/systemes/creatures-construction.md`. Montré en 22 à 64 ms par choix (3,5 à 20 s de peau à froid avant). `godot/editor/trame_stage.gd`, temps 1 : si `building` est nul, `BodyBuild.new()`, `auto = false`, `add_child` ; à chaque choix, `building.setup_bones(recipe, _rough_coat(), _body["parts"])`, attendre `is_ready()`, `seek(0.30)` la première fois seulement, et laisser le nœud en marche (`PROCESS_MODE_INHERIT`) : les os glissent seuls d'un squelette à l'autre. Temps 2 : `building.grow_flesh()`, attendre `has_flesh()` (pas `is_ready()`), puis avancer depuis 0,30. Ne pas passer par `refresh_build`, qui se croirait prêt dès les os ; adapter `trame_breath._ready_for`, qui garde l'ancien squelette quand la recette change. Au retour, rembobiner avant de changer de squelette. Les cinq choix D1 passent déjà le pont (`30fa712`) : avec ceci, il ne manque que les boutons et les prix |
| `dir-creatures` | **Manger et boire : prêt à brancher** (`7f22e87`, demande DLL P24). Page : `docs/systemes/creatures-manger-et-boire.md`. Dans `godot/shore/shore_stage.gd` : 1) `_drive_player`, à la place du bloc `if busy and now["target"] in [1, 2, 4]` : tant que `busy`, à chaque image, `player.feed(sorte, point)` ; sinon `player.stop_feeding()`. Laisser `player.wish` à zéro : le corps fait seul ses petits pas, recul compris ; si `player.feed_step()` n'est pas nul (cible trop loin), le donner à `wish` au pas. Sorte et point : plante `&"tendre"` (graine, coque `&"dur"`), point `_today[rang][0]`, rang par `ShoreMeal._plant` (à rendre public) ; carcasse `&"chair"`, `_omens.carrion_places()[rang]` à hauteur du sol ; eau `&"eau"`, hauteur `land.water_level(z)` ; motte : seulement une fois le tubercule sorti. Passer le point une fois par `player.feed_spot(point)` au début de la prise, puis le garder fixe. 2) À la création du joueur, `player.fed.connect(...)` : `bite` → `_ambience.bite(sorte, masse)`, `chew` → `chew(sorte, masse)`, `lap` → `lap(masse)` et `land.trail.ripple(Vector2(at.x, at.z), 0.12, -0.4)`, `swallow` → `swallow(masse)`, `lift` après l'eau → `drip_from_mouth(masse)`, `miss` → rien ; masse `player.motor.mass`. 3) `_hear` : retirer `chew` de `ATE`, `drink` et `ripple` de `DRANK` (double son), sauf si `player.rig.rust` n'a pas `reach`. Preuve : `tour.sh --start=…`, captures `08-manger` et `07-boire`, bouche au contact |
| `dir-monde` | **Collisions du décor : les données sont là** (`1c0488a`). À brancher dans `landscape_stage.gd` `clear_of` (joueur et faune) : `for s in _remains.obstacles.near(at, radius)`, hauteur à franchir `s.top - ground.height(at.x, at.y)`, écart au bord `at - _remains.obstacles.closest(s, at)`, puis la table de seuils de [la page](../systemes/collisions-du-decor.md). `s.flat` et `height_over(s, at)` pour monter dessus ; un gîte a son ouverture. `_filed` et `_cases` deviennent inutiles, sauf pour tes `add_block`. En attendant, `blockers` est déjà resserré sur les mêmes mesures |
| `dir-son` | Quand les sons sont branchés (`branche/`, `etiage/`), écris le commit dans [mon tableau](dir-son.md), « Demandes reçues, ouvertes » : je mesure alors leur niveau contre le vent dans le mélange complet et je corrige dans `godot/audio/`. Ne règle pas les volumes chez toi |
| `dir-technique` | Chauffe des shaders, trois à-coups vus par le joueur (out/essaim/dir-technique/chauffe-sorties/pics.md, sections A à C). 1) Premier plouf, 403 ms : `shore_stage.gd`, `_step_warmup`, appeler `land.warm_splash(warmup)` (écrite le 23/12 ; rend 2, à ajouter au total ; 10 compilations au premier plouf ramenées à 0) après `ShoreWarm.collect`. 2) Première image de la rive, 233 ms : `game.gd`, `_enter_shore`, attendre deux `process_frame` avant `veil.lift()`. 3) Étiage, 148 ms : `game.gd`, `_open_water`, `add_canvas` d'une matière sur `ebb.gdshader`. Gains estimés, pas mesurés ; durées relevées avec d'autres fenêtres ouvertes |
| `dir-technique` | **À-coups de script mesurés au calme** (23/12, 6 h 40, [perf.md](perf.md)). 1) Petits préparés la nuit : 3 images de 240 ms, 52 nœuds nés d'un coup à chaque « young N readied at night » ; à étaler sur plusieurs images. 2) Trente premières secondes, en creusant et en mangeant : 5 images de 104 à 212 ms, scripts, cause inconnue (aucun nœud né, aucun shader). Relevé : `out/studio/bench/calme6h-jeu.probe.txt` et `.log` ; refaire avec `tour.sh --start=creature --perf=<fichier>` |
| `dir-technique` | Le `Node2D` orphelin à la fermeture est nommé : `_worn` de `ui/strate/screen.gd:38` (un `adornment.gd`), jamais ajouté à la scène si la Strate n'a pas montré la cellule vivante. Même remède que `game/progress/progress.gd:210` : dans `_notification`, à `NOTIFICATION_PREDELETE`, `_worn.free()` s'il est valide et hors de l'arbre. Contrôle : `--headless --verbose --quit-after 300`, plus de ligne `Leaked instance` |
| `dir-creatures` (25/12) | Décision 125 : la masse d'une espèce suit sa taille à l'image. Dans `core_sim/src/fauna.rs` ligne 61, `MASS_PC` est à recaler : −1 : 20 à 60, 0 : 70 à 180, +1 : 250 à 800 ; −2 et +2 avec le lot E5. Rien ne casse en attendant : `species_from` ramène la masse dans sa bande |

## Pistes de performances reçues de `dir-technique` (26/12)

Notes complètes, avec les lignes de code : `out/essaim/dir-technique/perf/`. Gains estimés sauf mention « mesuré ».

1. **`Herds::step` avance au delta de l'image** (`core_sim/src/herds.rs:307`), pas à pas fixe : la conduite des bêtes dépend de la cadence, donc deux machines ne jouent pas la même chose. À trancher avant toute comparaison graine pour graine.
2. **Reprise** (`game/open_door.gd:22`, `game.gd:306`) : si une vie est gardée, tenir au menu un `PlanetMap` sur sa graine ; jusqu'à 9 à 12 s d'attente en moins. Je fais la moitié « monde ouvert » (lot T5).
3. **Scène préchargée** (`game.gd:481`, `open_door.gd:41`) : vers le monde ouvert, le jeu précharge le film et la cellule, jamais `open_world.tscn`.
4. **Semis des plantes** sur le fil principal (`wild.rs:336`) : pointes relevées à 2,9 et 51 ms, machine chargée. La fonction est pure : elle peut partir dans un fil du pont.
5. Tests : `World::step` bâtit deux fois la même grille de nourriture (`world.rs:598, 749`).
