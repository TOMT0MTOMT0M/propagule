# Les espèces du monde : qui vit où, et comment elles réagissent

État au 26/12/2026, lu dans le code : la faune tirée **vit dans le monde ouvert**, par les troupeaux ([troupeaux.md](troupeaux.md)). Ses nombres ne changent jamais : `eco_sim` n'est relié à rien. Règle : [spec 018](../specs/018-especes-du-monde.md), sections 5 et 5 bis (le branchement). Corps et robes : [creatures-faune.md](creatures-faune.md).

## Ce qui tourne en jeu, et ce qui ne tourne pas

| Sujet | État | Où |
|---|---|---|
| Carte, climat, provinces | en jeu | `fauna/atlas.rs:33,38` ; `climate_at` lu dans `herds/sow.rs:176, 244, 257` |
| Tirage des espèces | en jeu, une fois par partie | `World::new` (`godot_bridge/src/herds.rs`), ouvert par `open` (`open_herds.gd`) |
| Corps d'une espèce | en jeu, tiré ou relu de la partie à la première approche, sur le fil principal | `World::body` (`godot_bridge/src/herds.rs`), puis `standing_species` (`fauna.rs`) |
| Nombre de bêtes par troupeau | en jeu, mais fixe : 3 à 8, 2 à 4 ou 1 à 3 selon le régime, fonction de la graine | `herds/sow.rs:56-73, 163` |
| Réactions au joueur | en jeu | `herds/mind.rs` par `fauna::react` ; `may_press` dans `herds.rs:322` |
| Coup d'une bête sur le joueur | en jeu | `open_life.gd:623`, `WildSim.strike` |
| Naissance protégée trois jours (règle 23) | en jeu : le jour est donné à l'ouverture et à chaque aube | `herds.rs:346`, `open_life.gd:462` |
| Niveaux qui dérivent (`gap_at`) | codé, figé : le cran du joueur vaut toujours 0 | `RUNG`, `godot_bridge/src/herds.rs:26` |
| Confiance (`trust_after`, `set_trust`) | codée, jamais appelée : elle reste à 0 | `fauna/react.rs`, `herds.rs:219` |
| Attaque du joueur sur une bête | codée côté réactions (`Player::struck`), jamais remplie | `herds.rs:77` |
| Naissances, morts | absentes ; aucune bête ne peut mourir | |
| Prédation entre espèces | codée dans `eco_sim`, pour des cellules dans l'eau ; absente en jeu | `eco_sim/src/step.rs`, `genome.rs:301` |
| Mutations, espèces nouvelles | codées dans `eco_sim`, pour l'eau ; absentes en jeu | `eco_sim/src/evolution.rs` |
| Sauvegarde | la graine, le lieu, la vie du joueur et le corps des espèces déjà bâties ; ni nombre, ni confiance | `_write` (`open_world.gd`), `core_sim/src/wild/save.rs`, `creature_mesh/src/sheet.rs` |

Conséquence : une partie rechargée refait la même faune depuis sa graine, sauf le corps des espèces déjà bâties, qu'elle garde (ci-dessous). Si `SPECIES_VERSION` monte, celles-là ne changent pas ; les autres, que personne n'a vues, si. Si `FAUNA_VERSION` ou la planète monte, l'espèce d'un numéro peut devenir une autre : autre climat, autre écart ou autres traits, sa bête change alors (décision 152), jusqu'à l'étape E7-3b. Retoucher les tables de traits de `core_sim` (masse, régimes, lumière) redessine de même les espèces touchées ; changer la façon de bâtir les corps, non.

## Une partie garde ses espèces

Étape E7-1c (spec 018, règles 77 à 79 ; [spec 035](../specs/035-bestiaire.md), règles 19 à 25). Clé `species` (base64) à côté de `life`, dans `partie-monde.sav` comme dans la vie d'une lignée. `SAVE_VERSION` ne bouge pas.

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

La porte vers la carte est dans `fauna/atlas.rs`. Tout changement de tirage ou de table augmente `FAUNA_VERSION` et refait l'empreinte figée du test.

## Limites

- Les nombres ne bougent pas : E7-1 à E7-5 de la spec 018 les relient à `eco_sim`. Le tirage reste la source des espèces de départ.
- `eco_sim` s'arrête à 40 espèces par défaut, et ses règles sont celles d'une eau : il lui faut un mode terre (E7-1a).
- `species_from` ne garde pas toujours le même animal quand un trait bouge un peu : ne pas y brancher de mutation (règle 74).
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
