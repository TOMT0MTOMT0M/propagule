# Les espèces du monde : qui vit où, et comment elles réagissent

État au 26/12/2026, lu dans le code : la faune tirée **vit dans le monde ouvert**, par les troupeaux ([troupeaux.md](troupeaux.md)). Ses nombres ne changent jamais : `eco_sim` n'est relié à rien. Règle : [spec 018](../specs/018-especes-du-monde.md), sections 5 et 5 bis (le branchement). Corps et robes : [creatures-faune.md](creatures-faune.md).

## Ce qui tourne en jeu, et ce qui ne tourne pas

| Sujet | État | Où |
|---|---|---|
| Carte, climat, provinces | en jeu | `fauna/atlas.rs:33,38` ; `climate_at` lu dans `herds/sow.rs` |
| Tirage des espèces | en jeu, une fois par partie | `World::new` (`godot_bridge/src/herds.rs`), ouvert par `open` (`open_herds.gd`) |
| Corps d'une espèce | en jeu, tiré ou relu de la partie à la première approche, sur le fil principal | `World::body` (`godot_bridge/src/herds.rs`), puis `standing_species` (`fauna.rs`) |
| Nombre de bêtes par troupeau | en jeu, mais fixe : 3 à 8, 2 à 4 ou 1 à 3 selon le régime, fonction de la graine | `numbers`, `herds/sow.rs` |
| Réactions au joueur | en jeu | `herds/mind.rs` par `fauna::react` ; `may_press` dans `herds.rs` (`step`) |
| Coup d'une bête sur le joueur | en jeu | `_on_struck` (`open_life.gd`), `WildSim.strike` |
| Naissance protégée trois jours (règle 23) | en jeu : le jour est donné à l'ouverture et à chaque aube | `Herds::set_day`, appelé par `godot_bridge/src/herds.rs` |
| Niveaux qui dérivent (`gap_at`) | codé, figé : le cran du joueur vaut toujours 0 | `RUNG`, `godot_bridge/src/herds.rs` |
| Confiance (`trust_after`, `set_trust`) | codée, jamais appelée : elle reste à 0 | `fauna/react.rs`, `herds.rs` |
| Attaque du joueur sur une bête | codée côté réactions (`Player::struck`), jamais remplie ; mordre, blesser et tuer sont écrits en Rust, mais le pont ne les appelle pas | `herds.rs` (`bite`), `hunt.rs` |
| Naissances, morts | absentes en jeu : aucune bête n'y meurt (voir la ligne du dessus) | |
| Prédation entre espèces | codée dans `eco_sim`, pour des cellules dans l'eau ; absente en jeu | `eco_sim/src/step.rs`, `genome.rs` (`catchability`) |
| Mutations, espèces nouvelles | codées dans `eco_sim`, pour l'eau ; absentes en jeu | `eco_sim/src/evolution.rs` |
| Sauvegarde | la graine, le lieu, la vie du joueur et le corps des espèces déjà bâties ; ni nombre, ni confiance | `_write` (`open_world.gd`), `core_sim/src/wild/save.rs`, `creature_mesh/src/sheet.rs` |

Conséquence : une partie rechargée refait la même faune depuis sa graine, sauf le corps des espèces déjà bâties, qu'elle garde (ci-dessous). Si `SPECIES_VERSION` monte, celles-là ne changent pas ; les autres, que personne n'a vues, si. Si `FAUNA_VERSION` ou la planète monte, l'espèce d'un numéro peut devenir une autre : autre climat, autre écart ou autres traits, sa bête change alors (décision 152), jusqu'à l'étape E7-3b. Retoucher les tables de traits de `core_sim` (masse, régimes, lumière) redessine de même les espèces touchées ; changer la façon de bâtir les corps, non.

## Une partie garde ses espèces

Étape E7-1c (spec 018, règles 77 à 79 ; [spec 035](../specs/035-bestiaire.md), règles 19 à 25). Clé `species` (base64) dans la partie `world`, à côté de `country`, dans `partie-monde.sav` comme dans la vie d'une lignée. Elle a sa propre version : quand `SAVE_VERSION` monte, une lignée garde ses espèces.

- **Le livre** (`creature_mesh/src/sheet/book.rs`, `Book`) : sa version, le **joueur de référence**, les fiches, une somme. Le joueur de référence est mesuré une fois, à la première ouverture, puis toujours relu : retoucher une statistique ne change plus la faune d'une partie commencée. La masse qui entre dans les traits vient de lui.
- **La fiche** (`creature_mesh/src/sheet.rs`, `Sheet`) : tout ce qui se voit et s'entend d'une espèce, recette comprise. Pattes, dimensions et danger se recalculent. 147 octets fixes et la recette : 687, 983 et 1 427 octets (la plus petite, la médiane, la plus grande de 500, 26/12/2026). La liste des octets est en tête du fichier.
- **Quand une espèce y entre** : quand son corps est pris pour vivre dans le monde (`_grow_kind`, `HerdSim.adopt`). `HerdSim.body`, que le menu de debug appelle pour toutes, montre la même bête sans la garder.
- **Quand une fiche sert** : si la graine **demandée**, le climat, le niveau, les **traits demandés** et le joueur de référence sont ceux du tirage de cette partie (`Sheet::answers`). La graine ne vient que de la partie et du numéro : sans les traits, une autre faune ferait porter la fiche à une autre espèce. Sinon on tire la bête neuve, et sa fiche prend la place ; le journal le dit, avec le numéro. La graine demandée n'est pas toujours celle du corps : quand un plan ne tient pas debout, `standing_species` passe à une graine suivante. La fiche garde les deux.
- **Un bâti fermé au tirage** reste dans les parties qui l'ont : rien ne se retire de la graine.
- **À l'ouverture** : les octets gardés entrent par `HerdSim.open`, avant tout jour et tout corps ; `recalled` dit ce qui a été lu, `origin` d'où vient chaque corps. La ligne `HERDS: species …` du journal le répète : `drawn`, `read again`, `replaced` ou `sheet unusable`.
- **La peau** suit la masse du joueur de référence, pas celle du joueur d'aujourd'hui : grain et duvet ne bougent pas quand il change de corps.
- **Bloc abîmé** : la partie s'ouvre, les bêtes se tirent de la graine, le fichier est copié en `.abimee` avant d'être récrit, le journal le dit. **Copie ratée** : rien ne s'écrit par-dessus, la copie se retente à chaque écriture, et le joueur lit que sa partie n'a pas pu être gardée. Une vie illisible suit la même règle (`spare_spoiled`, `open_world.gd`).
- **Une seule fiche abîmée** dans un bloc sain : même copie, le journal donne les numéros, la fiche sort du bloc ; les autres servent. Deux fiches au même numéro : tout le bloc est tenu pour abîmé.
- **Bloc d'un jeu plus récent** : la partie s'ouvre avec des bêtes tirées de la graine ; le bloc est récrit à l'octet près, et rien de cette séance n'y entre.
- **Fiche plus récente, ou au corps que ce code refuse**, dans un livre qu'on lit : elle reste, à l'octet près. La bête montrée, elle, est tirée de la graine : elle n'est gardée nulle part, et changera avec le tirage.
- **Sans troupeaux** (`--no-herds`, pont absent) : le bloc d'avant est récrit tel quel.
- **Ajouter une variante** (matière, tronc, avant…) : `sheet.rs` ne compile plus sans son code. **Ajouter un bâti ou une clé de fait** : `every_breed_has_a_code` et `every_fact_has_a_code` échouent ; prendre le code libre suivant. Un code ne se réutilise jamais, même celui d'un bâti retiré. **Ajouter un champ à `Species`** : `Sheet::of` ne compile plus ; l'écrire dans la queue numérotée, sans changer de version.
- **Preuves** : `cargo test --release -p creature_mesh --test sheet` ; `cargo test --release -p godot_bridge herds` ; `godot --headless --path godot --script res://world/species_kept_proof.gd` (`APPDATA` d'essai), `SPECIES KEPT: PASS` ; la même avec `-- --real --out=<dossier>` dans une petite fenêtre, pour le vrai monde quitté et rouvert. Une bête n'y passe pour relue que si elle porte une robe écrite à la main dans sa fiche ; avec `--unread` les fiches ne servent plus et la preuve doit rendre `FAIL`. **Pas faite** : la comparaison image contre image après un vrai changement du générateur.
- **Limites** : la fiche fige l'animal, pas son dessin : mieux faire les têtes ou les plis se voit aussi sur une bête connue. Une bête chargée d'un bloc abîmé a pu changer, si le tirage a changé depuis. Le joueur n'est prévenu à l'écran ni d'un bloc abîmé ni d'un bloc plus récent. Un jeu d'avant ce lot qui récrit une vie **sans lignée** perd le bloc : il ne recopie pas les clés qu'il ignore. `--site=` sur une partie gardée change la faune, donc les espèces : leurs fiches sont remplacées. Le bloc s'écrit sur le fil du jeu, avec la partie, 50 à 130 Ko de texte ; coût non mesuré ([a-auditer.md](../a-auditer.md)).

## Ce que ça fait

- `Fauna::draw(graine, 32 provinces, province de naissance)`, une fois par partie : jusqu'à 56 espèces, chacune sur une à quatre provinces voisines. Même graine, même faune ; autre graine, autre faune. Rien n'est écrit à la main pour un lieu.
- `fauna::provinces(&carte)` et `fauna::births(&carte)` : la seule porte entre la carte du monde et la faune (`fauna/atlas.rs`). La première rend les 32 provinces, la seconde la province de chacun des dix lieux de naissance.
- Le climat borne les traits (masse, graisse, fourrure, extrémités, rythme, heures) ; la graine tire à l'intérieur.
- `gap_at` : l'écart au joueur, de -2 à +2, à chaque cran de celui-ci.
- `react` : ce qu'une espèce fait selon son tempérament, l'écart, la confiance et la scène (ignore, approche, menace, charge, chasse, fuit). `may_press` limite les menaces simultanées, `trust_after` tient la confiance.
- Au lieu de naissance, à tout cran : une espèce plus faible, une plus forte et dangereuse, une sociable. Lesquelles, la graine le dit.

## Le nom d'une espèce

Chaque espèce a un nom, le même partout où on la rencontre. Décision provisoire, à inscrire par `dir-jeu`.

1. **Tiré de la graine, jamais dans une liste.** Les syllabes, la longueur (5 à 8 lettres, sans accent) et les suites interdites sont celles des rivales de la mare ([spec 021](../specs/021-mare-tiree.md), règle 10) : même module, `pond/names.rs`.
2. **Des finales à elles** (`-ande`, `-erne`, `-inthe`, `-ombe`…), toutes en « e » : on dit « une Dalminde » sans hésiter, et une espèce ne porte jamais le nom d'une rivale, dans aucun monde.
3. **Uniques dans leur monde.** Deux espèces d'un même monde ne commencent jamais par les trois mêmes lettres : on les distingue dès le début du mot. (Les rivales, elles, n'ont pas la même initiale ; à 56 espèces, c'est impossible.) D'un monde à l'autre, un nom peut revenir.
4. **Un tirage à part.** Il part de la graine des corps de ce monde et du numéro de l'espèce ; il ne prend aucun dé à un autre tirage. Le nom d'une espèce ne dépend que de celles qui la précèdent, jamais de leur nombre.
5. **Pas sauvegardé.** Il se recalcule, de la graine de la partie et du numéro : une espèce relue de sa fiche garde donc son nom. Changer une syllabe, une finale ou un mot interdit rebaptise les espèces des parties en cours : un test fige une liste.
6. **Originaux et faciles à dire.** Sont écartés : les mots, prénoms et lieux connus (`WORDS`, comparés à l'oreille : « Kazerne » vaut « caserne »), les suites gênantes (`BANNED`, `AVOID`), les noms lourds (une paire de lettres redite, plus de deux « r », deux fois « nd » ou « ld »).

Où on le lit : clé `name` de `HerdSim.body(espèce)` et de `adopt`, à côté de `habitat`, et le menu de debug. `FaunaSim.species`, un corps sans monde, n'en a pas.

Question ouverte (provisoire) : le joueur apprend-il le nom d'une espèce avant d'avoir été tué par elle ? Pour l'instant non : seule la phrase de mort le dit (`open_life.gd`, `_cause`), « Une Dalminde t'a eue : 4 pattes, 80 kg. »

## Voir le résultat

`cargo run --release -p core_sim --example fauna -- low_streets 1 2` écrit `out/qui-vit-ou.md` : deux parties au même lieu, qui vit là où l'on naît, chez deux voisines, puis une bête par paysage. Dans l'ordre : le lieu (`SITE_KEYS`), deux graines, et si l'on veut un autre fichier. Une carte se fait en 10 à 20 secondes.

Preuves :

- `cargo test -p core_sim --test fauna --lib` : les règles, sur 200 graines et des cartes d'essai.
- `cargo test --release -p core_sim --test fauna -- --ignored --nocapture` : le compte ci-dessous, une minute environ. Sans `--ignored`, en `--release`, deux graines seulement. Machine chargée : jusqu'à deux minutes.

## Les garanties, comptées sur la vraie carte

Trente graines, dix lieux de naissance, soit 300 tirages (25/12/2026, carte version 6 de `706facf`, vraies frontières de mer, tirage version 4). Le test garde les dix premières graines ; les vingt autres, sur lesquelles rien n'a été réglé, ont été comptées une fois.

| Garantie | Manquements |
|---|---|
| Tirage impossible, ou carte signalée `strained` | 0 |
| Plus de 56 espèces ; plus de 52, ce qui prendrait la place de notre espèce ou d'une rivale | 0 (de 41 à 52) |
| Aire de plus de quatre provinces, en morceaux, ou hors de ce que l'espèce supporte | 0 |
| Province sous son plancher, ou sans ses niveaux (deux dessous, une ou deux égales, une dessus) | 0 sur 8 920 |
| Voisines sans espèce commune, sans excuse | 0 sur 8 310 paires |
| Voisines à moins de deux espèces d'écart | 0 |
| Trois compagnes du lieu de naissance, du cran 0 au cran 30 | 0 |

Permis : 680 paires (8 %) ont des climats trop différents pour partager une espèce. 1 330 provinces (15 %) sont des îles, sans voisine à pied.

Caractères : 36 % de craintives, 25 % de territoriales, 21 % de chasseuses, 18 % de sociables. Trois provinces sur cinq en montrent au moins trois ; 8 % n'en montrent qu'un.

## Les seuils de climat

Calés sur les 287 provinces de terre des dix planètes de la carte version 5 (0 à 100 ; °C = 0,8 × valeur − 20). Le but : chaque adaptation existe dans presque chaque partie, sans être partout.

| Paysage | Provinces | Température | Eau | Altitude |
|---|---|---|---|---|
| Glace | 54 | 0 / 12 / 23 | 29 / 62 / 97 | 0 / 4 / 19 |
| Toundra | 33 | 12 / 21 / 29 | 31 / 65 / 93 | 0 / 3 / 16 |
| Taïga | 10 | 23 / 27 / 31 | 47 / 83 / 99 | 0 / 2 / 4 |
| Forêt tempérée | 34 | 30 / 42 / 50 | 37 / 61 / 99 | 0 / 5 / 20 |
| Forêt humide | 17 | 48 / 54 / 59 | 46 / 71 / 99 | 1 / 3 / 6 |
| Prairie | 12 | 22 / 40 / 48 | 28 / 43 / 49 | 3 / 10 / 23 |
| Maquis | 1 | 43 | 45 | 7 |
| Savane | 16 | 43 / 51 / 57 | 40 / 47 / 54 | 1 / 3 / 9 |
| Désert | 51 | 35 / 48 / 54 | 12 / 33 / 59 | 2 / 4 / 24 |
| Marais | 36 | 28 / 51 / 59 | 47 / 64 / 97 | 0 / 2 / 7 |
| Bord de mer | 19 | 13 / 31 / 50 | 9 / 94 / 100 | 0 / 0 / 2 |
| Terre volcanique | 4 | 32 / 39 / 56 | 61 / 88 / 99 | 0 / 0 / 2 |

Chaque case : minimum / médiane / maximum.

| Seuil | Avant | Choisi | Provinces | Espèces | Parties où il sert |
|---|---|---|---|---|---|
| Froid (`COLD_BELOW`) | 35 | 35 | 126 (44 %) | 41 % | 100 sur 100 |
| Chaud (`HOT_ABOVE`) | 55 | 50 | 57 (20 %) | 13 % | 99 |
| Sec (`DRY_BELOW`) | 30 | 37 | 48 (17 %) | 10 % | 99 |
| Humide (`WET_ABOVE`) | 70 | 70 | 81 (28 %) | 24 % | 100 |
| Altitude (`HIGH_ABOVE`) | 60 | 7 | 50 (17 %) | 12 % | 100 |
| Glace (`ICE_BELOW`) | 15 | 19 | 63 (22 %) | deux espèces suffisent | |
| Presque pas de terre (`LEAST_LAND`) | 1 | 5 | 40 (14 %) | deux espèces suffisent | |

Le froid prend près de la moitié des provinces : c'est la carte (deux rangées sur quatre sont polaires), pas le seuil. `BEARS_HEIGHT` (50) ne sert toujours jamais : l'écart le plus grand possible est de 24. Le baisser séparerait plus de voisines, donc demanderait plus d'espèces.

## La mer

`fauna::Province::by_land`, lu sur la carte, dit si l'on passe à pied chez la voisine de l'est, puis du sud (nage de 200 m au plus). Une aire ne traverse pas une frontière de mer, et deux provinces séparées par la mer n'ont rien à partager. Sur dix planètes, 26 à 32 frontières sur 56 sont ouvertes : il faut donc plus d'espèces.

| Plafond | Tirages en défaut sur 100, graines 1 à 10 | Une rivale sans place |
|---|---|---|
| 40 | 80 (compté par `dir-monde`) | |
| 48 | 21 | 59 |
| 52 | 10 | 21 |
| 56 | 10, tous sur la graine 6 | 0 |

Le défaut restant venait de la règle : une glace à deux espèces touchait trois voisines incompatibles entre elles, et devait en partager une avec chacune. Un tel **carrefour** a maintenant quatre espèces (`crossroads`, `fauna/spread.rs`). Avec 56, plus aucun défaut.

## Où régler

| Quoi | Où |
|---|---|
| Seuils du froid, du chaud, du sec, de l'humide ; ce qu'une espèce supporte | `crates/core_sim/src/fauna.rs`, en tête |
| Fourchettes de masse, dérive des niveaux, danger au loin | idem |
| Part des régimes et des tempéraments | `DIET_WEIGHTS`, `manners` |
| Distances de menace, de charge, de fuite ; paliers de confiance | `fauna/react.rs` |
| Répartition sur la carte | `fauna/spread.rs` |
| Noms : finales, mots écartés | `fauna/names.rs` ; syllabes et suites interdites communes aux rivales : `pond/names.rs` (y toucher change aussi les rivales) |

La porte vers la carte est dans `fauna/atlas.rs`. Tout changement de tirage ou de table augmente `FAUNA_VERSION` et refait l'empreinte figée du test.

## Le pays qui vit (`eco_sim::land`), pas encore branché

Étape E7-1a de la [spec 018](../specs/018-especes-du-monde.md), section 5 bis. Rien ne l'appelle en jeu : E7-1b le branchera.

L'appelant donne les provinces (`Ground` : terre, température, eau, lumière, voisines qu'une espèce atteint et supporte, plancher) et les espèces tirées (`Settler` : régime, six traits, provinces, provinces où elle a toujours refuge). Il lit, par espèce et par province, un indice en millièmes du nombre habituel.

| Appel | Effet |
|---|---|
| `Country::found(graine, provinces, espèces)` | fonde, équilibre, fait tourner jusqu'au régime stable, relève les normes ; `None` sans province, au-delà de 32 provinces ou de 64 espèces |
| `dawn(&[Toll])` | une aube : retire les morts (en millièmes de la norme), avance de 10 générations, fait partir ou revenir des espèces |
| `index`, `number`, `norm`, `lives_in`, `is_extinct`, `grass` | lire ; moins d'une bête entière compte pour zéro |
| `state_hash`, `total_matter`, `matter_balance`, `strayed` | prouver |

**Comment ça tient.** La matière tourne : sol, herbe, bêtes, restes, sol. Les traits règlent l'appétit, la dépense, la course et la défense, par le même génome que dans l'eau. Une différence : les espèces sont données, pas triées. À la fondation, on équilibre donc le réseau de chaque province autour d'elles, comme un modèle de bilan de masse (Polovina 1984 ; Christensen et Pauly 1992, cités de mémoire) : chacune reçoit l'adresse à se nourrir qui lui permet de vivre là où elle a été tirée. Ensuite l'adresse ne change plus : l'herbe monte et baisse, les nombres suivent. Chaque espèce se limite aussi elle-même (territoires, maladies). Sur les soixante faunes d'essai (joueur de 18 kg), en 100 jours sans chasse, 0 départ sur 6 383 populations ; une seule manque, partie dès l'ouverture (« Limites », espèces d'îlot).

**Ce qui reste tenu.**

- **Refuge** : une espèce que la province exige (`kept`) ne descend pas sous 50 millièmes de sa norme, ni sous une bête entière. Entre deux espèces pour un même besoin, celle dont la norme atteint une bête passe d'abord, puis celle qui se porte le mieux. Ce qui manque à toutes celles d'une province est pris en une fois au sol, aux restes et à l'herbe, au plus la moitié de chacun ; le reste vient de l'extérieur de la carte et se compte à part (`strayed`). Pays calme : 0. Après un massacre : moins d'un millième de la matière.
- **Trop peu pour exister** : là où l'ouverture donne à une espèce une norme de moins d'une bête entière, elle est partie dès le premier jour : sa matière va aux restes, son indice est 0, elle n'y revient jamais. Exception : la dernière que la province ait pour un besoin, ou une espèce `kept`, reste, avec une bête.
- **Départ** : une autre espèce quitte la province après trois aubes de suite sous 20, ou sous une bête entière.
- **Retour** : cinq aubes plus tard au plus tôt, d'une voisine où son indice est d'au moins 500, par une bande de 100 millièmes de sa norme ; jamais là où elle ne vivait pas au départ. Une espèce partie de toutes ses provinces est éteinte (`is_extinct`) et ne revient pas ; passer un jour sous une bête ne suffit pas.
- **Morts** : `dawn` ne retire pas plus de 200 millièmes de la norme par espèce, par province et par aube.

**Une génération n'est jamais plus lente que celle d'une faune de 18 kg.** Un corps vit d'autant plus lentement qu'il est lourd (masse puissance 1/4, Kleiber) : autour d'un gros joueur, les bêtes, réglées sur sa masse, ne changeraient presque plus sous ses yeux. `MEDIAN_SIZE` est la taille médiane d'une faune autour d'un joueur de 18 kg ; au-dessus, toute la faune vit au rythme de celle-là, les petites toujours plus vite que les grosses. En dessous, rien ne change. Le joueur qui compte est le corps d'entrée dans le monde ouvert, celui que rend La Trame : une héritière pèse 14 à 22 kg, un seul choix la mène de 5 à 53 kg, tous les choix extrêmes ensemble de 2,7 à 162 kg. Le départ direct par le menu prend un corps de 230 kg.

| Joueur | Provinces, planètes 1 à 10 | Lieux de naissance | Provinces, planètes 11 à 20 | Lieux | Espèces éteintes en 100 jours, vingt planètes |
|---|---|---|---|---|---|
| 2,7 kg | 761 / 870 | 27 / 30 | 773 / 891 | 30 / 30 | 2 |
| 18 kg | 686 / 870 | 27 / 30 | 711 / 891 | 30 / 30 | 1 |
| 50 kg | 685 / 870 (592 avant) | 26 / 30 (23) | 703 / 891 | 29 / 30 | 2 |
| 162 kg | 685 / 870 (431) | 26 / 30 (20) | 702 / 891 | 29 / 30 | 11 |
| 230 kg | 683 / 870 (379) | 26 / 30 (15) | 700 / 891 | 29 / 30 | 12 |

Une province compte si une espèce y change d'un tiers entre le premier et le sixième jour ; « avant » : sans ce plancher de rythme. Demandé : 70 % des provinces et 54 lieux sur 60. Rien n'a été réglé sur les planètes 11 à 20.

**Ce critère a changé après la mesure.** Il demandait d'abord 27 lieux sur les 30 des planètes 1 à 10. Le verdict s'y inverse pour un cran de `MEDIAN_SIZE` : à 19, premier essai, qui ralentissait aussi les faunes légères, les cinq masses donnaient, sur ces trente lieux :

| `MEDIAN_SIZE` | 2,7 kg | 18 kg | 50 kg | 162 kg | 230 kg |
|---|---|---|---|---|---|
| 19, lieux sur 30 | 25 | 26 | 27 | 27 | 27 |
| 19, provinces sur 870 | 684 | 689 | 693 | 694 | 695 |
| 20, lieux sur 30 | 27 | 27 | 26 | 26 | 26 |
| 20, provinces sur 870 | 761 | 686 | 685 | 685 | 683 |

20 est la taille médiane vraie autour d'un joueur de 18 kg ; c'est pour cela qu'il est gardé, pas pour ce compte. Trente lieux étaient trop peu pour juger à un lieu près : on en compte soixante, avec les dix planètes jamais réglées. L'essai à 19 n'a pas été fait sur celles-là. À 50 kg, première masse essayée après 18, et au-dessus, 55 lieux sur 60.

**La chasse** (règle 69, joueur de 18 kg, soixante lieux) : dix morts par jour pendant cinq jours, face au même pays sans chasse. 205 espèces sur 269 perdent au moins le quart ; 234 ont regagné la moitié de leur perte dix jours plus tard. Perte médiane : 430 millièmes, regain 346.

**L'ouverture n'est pas neutre.** 43 populations sur 6 383 (0,7 %) finissent l'équilibrage sous le quart de ce que le bilan de masse leur donnait : 19 de chasseuses, 15 d'omnivores, 7 de charognardes, 2 de brouteuses. Leur norme est donc basse, et leur indice de 1 000 ne le montre pas.

**Temps mesurés** (version optimisée, machine partagée) : ouverture 76 ms (médiane), mais 1,48 s et 1,24 s aux deux pires, machine chargée ; aube 0,6 ms, mais 509, 462 et 376 ms aux trois pires. Au pire cas de 208 populations : ouverture 122 ms, aube 1 ms.

**Régler**, en tête de `crates/eco_sim/src/land.rs` ; toute valeur changée monte `LAND_VERSION` et refait l'empreinte témoin de `tests/land.rs`.

| Constante | Si on la monte |
|---|---|
| `SWING`, `CYCLE` | bornes tirées à neuf à chaque tour, par province : les années grasses et maigres se voient plus ; sont plus lentes |
| `SETTLING_SWING` | force des tours, tous réguliers, pendant l'ouverture |
| `REFUGE`, `LEAN`, `BAND`, `MOST_TOLL` | refuge plus haut ; départs plus fréquents ; retour plus nombreux ; chasse plus lourde en un jour |
| `CROWDING` | pays plus calme et plus sûr ; en dessous de 3 %, des espèces lentes dérivent pendant des centaines de jours |
| `portion` d'un régime | ce régime est plus nombreux ; plus de chasseuses pèsent plus sur leurs proies |
| `GROWTH` | l'herbe se refait plus vite |
| `MEDIAN_SIZE` | les faunes lourdes vivent plus lentement |

**Regarder** : `cargo run --release -p eco_sim --example land -- 1` (faune 1 à 60, puis province, puis jours) ; `-- all` : une ligne par faune. **Prouver** : `cargo test --release -p eco_sim --lib land -- --nocapture`, puis `--test land`. Les soixante faunes d'essai sont de vrais tirages, sur vingt vraies cartes. La première ligne de leur fichier (`crates/eco_sim/tests/data/faunas.txt`) dit la version de la planète, celle de la faune et la masse du joueur ; si l'une a changé depuis, `cargo test -p core_sim --test land_faunas` échoue et donne la commande pour refaire le fichier. `LAND_FAUNAS=<fichier>` lit d'autres faunes, celles d'un autre joueur par exemple ; les échecs connus sont en tête de `tests/land.rs`.

## Limites

- Les nombres ne bougent pas : E7-1 à E7-5 de la spec 018 les relient à `eco_sim`. Le tirage reste la source des espèces de départ.
- Mode terre, espèces d'îlot : le tirage donne parfois pour seule province à une espèce une terre qui ne nourrit pas une bête entière (terre 1 à 5 sur 100). Avec une norme de moins d'une bête, elle est partie dès le premier jour : le joueur ne la verra jamais, alors que la partie la compte. Avec une norme juste au-dessus (1 à 1,5 bête), elle peut passer trois aubes de suite sous une bête, partir, et ne pas revenir, faute de voisine. Éteintes en cent jours, sur soixante faunes : une à 18 kg (planète 19, faune 19, espèce 15, une charognarde de 77 kg dans la province 31), 2 à 2,7 et à 50 kg, 11 à 162 kg, 12 à 230 kg. L'essai des cent jours (`tests/land.rs`) échoue donc à ces quatre autres masses, sur cette seule ligne ; planchers et bilan de matière y tiennent. Par moitié : sur les planètes 1 à 10, il échoue à 162 et 230 kg seulement ; sur 11 à 20, aux cinq masses sans l'exception nommée de 18 kg. À corriger dans le tirage (`fauna`) avant E7-1b.
- Mode terre, chasse : 64 espèces chassées sur 269 perdent moins que le quart, et 18 deviennent plus nombreuses qu'avant (de 4 à 182 millièmes). Ce sont des petites, surtout des proies ; sans doute parce que le pays bouge autrement autour d'elles, pas vérifié.
- Mode terre, espèce gardée par exception : une espèce dont la norme est sous une bête, mais que sa province exige, est tenue à une bête entière. Son indice dépasse donc 1 000 sans qu'elle prospère, jusqu'au plafond de 3 000. En E7-1b, le borner à 1 000, et ne pas compter cette espèce pour la règle 58.
- Mode terre, règle 70 : chasseuses tenues au refuge, l'herbe perd un dixième au moins après le jour où les proies montent, dans 1 006 provinces sur 1 112 à 18 kg (1 001 ou 1 002 à 50 kg et plus), mais dans 851 seulement à 2,7 kg, sous les 80 % demandés. L'essai y échoue. Face au même pays laissé en paix, l'herbe y baisse pourtant dans 1 100 provinces : ces petites faunes vont vite, et l'essentiel de la baisse tombe sans doute dès le premier jour (pas vérifié).
- Le mode terre d'`eco_sim` (section ci-dessus) n'est essayé que seul, sans le semis, la chasse ni une sauvegarde ; il attend E7-1b. L'eau garde ses propres règles, 40 espèces au plus.
- `species_from` ne garde pas toujours le même animal quand un trait bouge un peu : ne pas y brancher de mutation (règle 74).
- Noms : les mots écartés ont été relus à la main sur un bon millier de noms, sans dictionnaire. Un mot rare ou un nom de lieu peut passer : l'ajouter à `WORDS`.
- Les dix lieux de naissance vont encore changer de place : relancer alors le compte et la page.
- Deux lieux de naissance dans la même province ont la même faune à graine égale.
- La glace, le désert et le marais font la moitié des provinces ; le maquis n'en a qu'une sur 287. La page le montre : c'est la carte, pas la faune.
- Quatre caractères et cinq régimes seulement : d'une bête à l'autre, les mêmes phrases reviennent.
- Deux voisines au climat trop différent ne partagent aucune espèce.
- Masse tenue entre 0,6 et 2 457 kg : au-delà, le niveau ne se lit plus dans la masse. Les fourchettes suivent la règle 7 (décision 125) : 0,2 à 0,6 fois la nôtre un cran au-dessous, 2,5 à 8 fois un cran au-dessus. Aux deux bouts, valeurs provisoires : 0,05 à 0,2 et 8 à 16 (lot E5).
- La limite « une fois par jour » de la confiance et le gîte partagé sont à l'appelant (E7-6). La blessure de la charge est en jeu.
- « Coffre large » en altitude n'a pas de trait : laissé de côté avec `dir-creatures`.
- `traits(gap, player_g)` attend l'écart et la masse du joueur figés au dernier changement de corps de l'espèce (règle 22). Aujourd'hui, la masse est celle du joueur de référence, gardée avec la partie ; l'écart se refait à chaque ouverture (E7-3b).
- Rien ne vérifie en jeu que deux espèces d'un même biome ont des corps bien distincts : chaque corps se tire seul, sans la distance que `species::draw` impose aux planches.
