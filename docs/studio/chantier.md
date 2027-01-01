# Le chantier en cours

Un seul tableau pour tout le studio (charte : [README.md](README.md), décision 349). Une session coupée repart d'ici. Les anciens tableaux par direction (`dir-*.md`) sont fermés : ils gardent l'état du 1er janvier à 18 h et ne s'écrivent plus.

## Chantier 1 : la morsure

**Ouvert le** : 1/01/2027 à 19 h 25 (message de reprise aux cinq sessions, renommées).

**Intention** (mission de Tom, spec [054](../specs/054-la-carcasse-entamee.md)) : le joueur s'approche d'une bête, la mord, la tue, mange sa carcasse ; la chair part là où la gueule touche, et la taille de la bouchée suit la taille et la forme de la bouche. D'autres bêtes viennent manger. Tom doit pouvoir le jouer d'un bout à l'autre dans le monde ouvert.

**Ce que Tom essaiera** : chasser une bête d'un troupeau, la mordre jusqu'à la mort, manger, voir la plaie et la carcasse s'entamer, voir venir des mangeuses ; changer la tête de sa créature dans La Trame et voir la bouchée changer.

Presque tout est déjà écrit, à l'ancienne façon, et attend dans des copies. Le chantier commence donc par **faire entrer ce qui existe**, avec la règle nouvelle (trois contrôles, puis Tom joue), et ne lance un vrai jet que pour ce qui manque.

### Les sessions et leurs jets

| Session (nom neuf) | Avant | Jet | Fichiers | Ce qui existe | Étape |
|---|---|---|---|---|---|
| **Morsure · les bêtes** | `dir-monde` | Troupeaux corrigés (048), lac, mort affichée (D1), mangeuses (D2) | `godot/world/open_herds.gd`, `herd_stance.gd`, `core_sim/src/herds.rs`, `herds/**`, eau du lac | 048 corrigée **entrée** (`e8434241`) ; lac **entré** (`43384733`) ; D1 et repas à l'écran `jet/morsure-mort`, D2 `jet/morsure-mangeuses` | D1 et D2 écrits et essayés, attendent le pont B |
| **Morsure · règle, pont, geste du joueur** | `dir-jeu` | Règle de la bouchée (A), pont (B), puis **mordre et manger en jeu (C), seul vrai jet à écrire** | `core_sim/src/hunt.rs`, `wild.rs`, `vitals.rs`, `godot_bridge/src/herds.rs`, `wild.rs`, `open_life.gd`, `open_table.gd`, `open_jaws.gd` (neuf), `shore/controls.gd`, `ui/bindings.gd` | A `6a0b16db`, B **entrés** ; C écrit, `jet/morsure-mordre` | C en tours sur captures |
| **Morsure · gueule, plaies, carcasse** | `dir-creatures` | Tête de l'Éventail et onglet « Tête », plaies (F), geste qui mord, tire et avale (E5) | `creature_mesh/**`, `godot/locomotion/**`, `godot/creature/**`, shaders de peau, onglet de La Trame (`trame/fusion`) | tête `a9439ca7`, onglet `30dc3dbc`, plaies `f94af366`, E5 `567b1813` (jamais lancé) | à faire entrer ; E5 après B |
| **Morsure · sons et relecture des règles** | `dir-son` | Brancher les sons de la prise (G) sur le geste C ; **l'unique relecture** des jets de règles (048, lac, A, B, D2), une fois chacun, sans retenir l'entrée | `godot/audio/**` | sons déjà dans le jeu, rien ne les appelle | après C |
| **Morsure · essai et version jouable** | `dir-technique` | Pont du jeu, ordre des entrées sur `open_world.gd` et `open_herds.gd`, version jouable après chaque entrée, ronde de nuit | `scripts/**`, `godot_bridge` (construction), `out/jouable` | version jouable `565132aa` | à chaque entrée |
| **Producteur · carte et plongée** | producteur | Faire entrer les deux essais d'un seul jet | branches `essai/carte-one-shot`, `essai/plongee-one-shot` | carte `a905875e`, plongée `fa18b8ad` | après les entrées des bêtes |

**Ordre des entrées sur les fichiers partagés** (`open_world.gd`, `open_herds.gd`, pont) : 048 corrigée, lac, A, B, D1, D2, plaies, tête et onglet, E5, C, sons, puis carte et plongée. Une entrée à la fois, annoncée à « Morsure · essai ».

### Ce qui change pour ces lots, écrits sous l'ancienne règle

- **La 048 corrigée entre sans mesure de coût** (décision 119 : pas de mesure avant la fin). Son coût connu, environ 1 ms sur une machine occupée, s'écrit dans sa page. C'est la première entrée : la branche de travail porte encore la version où une bête cachée peut mordre.
- Un lot qui a déjà un oui de relecture entre. Un lot de règles jamais relu entre aussi, et « Morsure · sons et relecture » le relit une fois, pendant que Tom joue.
- Plus de `juge`, plus de seconde relecture, plus de suite Rust complète avant l'entrée : les tests de la crate touchée, Godot lit tout, le monde s'ouvre, une capture.
- La carcasse vidée (F2) reste éteinte ; le choix « flanc ouvert » sera montré à Tom en jeu.

### Les lots ouverts hors du chantier

Chaque session donne, dans l'heure qui suit l'ouverture, un verdict par lot ouvert qui n'est pas dans le tableau ci-dessus : **« entre tel quel »** (les trois contrôles passent aujourd'hui) ou **« rangé »** (une ligne dans [reste-a-faire.md](reste-a-faire.md) avec la branche et ce qui manque). Rien ne se supprime. Concernés : marche et genoux (`dbe6ce8f`, `7a735e90`, pied avant à 12 cm choisi par Tom), oreilles `64c1823c`, ours `b880e924`, poitrail `c9b41d78`, petits corps ronds couchés, herbe, nuit de la carte.

### À essayer par Tom

Une ligne par entrée posée dans la version jouable : ce qui est neuf, comment y aller, ce qu'on n'a pas pu regarder. Ses retours s'écrivent dessous, dans ses mots, datés ; on coche quand la retouche est entrée.

| Dans la version | Ce qui est neuf | Comment l'essayer | Pas regardé par nous | Retour de Tom |
|---|---|---|---|---|
| à poser (`3a479595`) | La règle de la bouchée est branchée sous le jeu : carcasse, prise, à-coups. Un seul effet visible avant la touche « Mordre » : une bête qui charge ne touche plus un joueur nettement plus haut qu'elle | `JOUER.cmd`, monde ouvert ; se faire charger, monter sur un rocher | La charge contre un rocher, en vrai | |
| `43384733`, 21 h 06 | Les lacs et les vasques comptent comme la mer : une bête qui te chasse renonce dès que tu nages ou que tu as plus de 55 cm d'eau ; un pied mouillé ne suffit plus, même en mer ; une bête à l'eau nage au lieu de marcher sur le fond | `JOUER.cmd`, monde ouvert ; se faire chasser la nuit au bord d'un lac, entrer jusqu'à nager, puis ressortir | Une vraie poursuite : dans notre essai en fenêtre, aucune chasseuse n'est partie ; la nuit ; une vasque | |
| `844c8f02`, 20 h 59 | L'onglet « Tête » de l'éditeur : dix têtes de mangeurs de plantes, huit de mangeurs de viande, et chacune borne la taille de la bouche | `JOUER.cmd`, éditeur (La Trame), « 3 · Visage », onglet « Tête », molette ou flèches. Image : `out/essaim/morsure/images/tetes-planche.jpg` | La tête choisie une fois dans le monde ouvert ; la gueule grande ouverte sur chaque tête ; l'écran en 1280 × 720, où les panneaux se recouvrent | |
| `3b37cd66`, 20 h 38 | Les plaies d'une carcasse mordue et la table de chair de chaque corps | Rien à essayer encore : c'est le geste (E5, C) qui les ouvrira. En attendant, l'image au banc : `out/essaim/morsure/images/plaies-S31-8-entier.jpg` | En jeu, dans l'herbe, à l'ombre, la nuit ; les côtes font un peu « brindilles » | |
| `d04b87da`, 20 h 32 | L'herbe proche reste courbe plus loin en « bas », « moyen » et « élevé » : moins de carrés au sol | `JOUER.cmd`, monde ouvert ; marcher dans une prairie, par vent ordinaire puis fort | La neige, les joncs, les roseaux | |
| `0fe14a08`, 20 h 15 | Les bêtes contournent les troncs et les bois couchés (048 corrigée) : plus de coup d'une bête qu'on ne voit pas, et une bête arrêtée contre un tronc te fait face | `JOUER.cmd`, monde ouvert ; s'approcher d'un troupeau près d'un bois serré et se faire charger | Image : `out/essaim/dir-monde/ultra/029-plaques/entree/im/planche-048.jpg` (l'arrêt reste sec, les pattes avant touchent encore le tronc). La règle de la bouchée est dedans, rien ne l'appelle encore | |

### Journal du chantier

Une ligne par étape franchie, la plus récente en haut : `heure · session · jet · étape · commit · ce que Tom peut essayer · ce qui n'est pas essayé`.

- 21 h 17 · règle, pont, geste · **pont de la carcasse (B) entré** `3a479595` (Rust changé), avec l'empreinte de la gueule dite pendant la prise et la lanière qui suit le corps · `core_sim` 534 et pont 130 essais verts, lecture, fils, `CARCASS: PASS`, monde 20 s · rien à voir seul · **geste du joueur (C) écrit** (`jet/morsure-mordre`) : premier passage de lecture sans faute dans le code du jeu, 2 dans ses scripts de contrôle ; en jeu l'invite, la morsure, la mort et la chute marchent, **le repas pas encore** : la tête ne descend pas
- 21 h 16 · gueule, plaies, carcasse · **le jeu ne reste plus figé en se fermant** `e5f059d6` (Rust changé : non) : défaut de Godot 4.8 (godot#126038), qui touche un premier lancement ; banc de l'éditeur fermé 3 fois sur 3 avec des shaders neufs, figé à chaque fois avant · rien à essayer · pas essayé : quitter le monde ouvert avec des shaders neufs
- 21 h 06 · essai · **version jouable posée** · `43384733` · le lac : joueur hors d'atteinte à la nage ou dans plus de 55 cm d'eau, bêtes qui nagent · pas joués : une poursuite jusqu'à l'eau dans la version posée, règles Rust, sauvegardes, parcours, nuit · **pont du jour** : `T:/propagule/out/ronde/dll-43384733.dll` (`702ba7f5248b`)
- 21 h 04 · les bêtes · **lac entré** · `43384733`, **Rust changé** (pont et scripts ensemble) · voir « À essayer » · tests de `core_sim`, preuves de l'eau au lac et en mer, lecture, fils et monde passent ; la poursuite jusqu'à l'eau échoue dans son essai (aucune chasseuse ne part), cause à trouver ; cinq points de la relecture à reprendre, aucun bloquant · mort affichée : ses onze parties passent sans fenêtre, images prises ; mangeuses : tous les essais de `core_sim` passent avec la prise provisoire ; les deux attendent B
- 21 h 02 · essai · **version jouable posée** (20 h 59) · `844c8f02` · têtes et onglet « Tête » · le vrai jeu, fermé par sa fenêtre depuis l'éditeur à 25 et 45 s : parti en 3 s au plus, mais **avec des shaders déjà préparés** (à 12 s l'éditeur n'était pas encore ouvert, cet essai ne compte pas) ; le gel vu au banc vient d'une réserve de shaders neuve (godot#126038), repris à 21 h 10 sur `43384733`, réserve de Godot vide à chaque lancement (celle du pilote reste) : éditeur fermé en 1 s (à 20 et 35 s), monde ouvert en 12,7 s (à 45 s) et 3,7 s (à 75 s), aucun gel sur quatre ; à refaire après le remède `jet/fermeture-figee` · pas joués : changer de tête puis quitter, relire une partie d'avant, parcours, nuit · **pont du jour** : `T:/propagule/out/ronde/dll-844c8f02.dll` (`670b6aa2fc7e`)
- 20 h 54 · gueule, plaies, carcasse · **têtes et onglet « Tête » entrés** `844c8f02` (Rust changé, recette sauvegardée touchée) : essais de `creature_core` et `creature_mesh`, Godot, fils, monde, parcours sans affichage, captures en 1080p · limite : le banc de l'éditeur en fenêtre reste figé à la sortie, cause cherchée à part
- 20 h 38 · essai · **version jouable posée** · `3b37cd66` · plaies et table de chair, après les carrés d'herbe (`d04b87da`, 20 h 32) · pas joués : règles Rust, sauvegardes, parcours, nuit · **pont du jour** : `T:/propagule/out/ronde/dll-3b37cd66.dll` (`403d4ebd84fa`)
- 20 h 32 · gueule, plaies, carcasse · **plaies et table de chair entrées** `98ac4bec` (Rust changé) : essais de `creature_core` et `creature_mesh`, Godot, fils, monde, capture au banc · rien à essayer seul · pas vues en jeu ; tête et onglet, marche et geste en contrôle
- 20 h 16 · essai · **version jouable posée** · `0fe14a08` (avant : `565132aa`) · 048 corrigée, règle de la bouchée · pose en 6 min 24 : pont reconstruit, Godot lit tout, `FILS: PASS`, monde 20 s ; pas joués : règles Rust, sauvegardes, parcours, nuit (ronde de ce soir) · **pont du jour** : `T:/propagule/out/ronde/dll-0fe14a08.dll` (`38d9403bbc87`), à copier dans sa copie sous `godot/addons/propagule/bin/godot_bridge.dll`
- 20 h 20 · producteur · **ordre des entrées changé** : la table de chair de « gueule, plaies, carcasse » (`1fcee977`) passe avant le pont B, qui l'appelle · ordre : pose seule, lac, table de chair (avec les plaies si prêtes), B, D1, D2, tête et onglet, E5, C, sons, carte et plongée · relectures rendues : A sans défaut ; lac sans bloquant, 5 points ; B un bloquant (`open_bodies.gd:195`, avant C)
- 20 h 08 · producteur · **reprise sur ordre de Tom**, charte complétée après contre-lecture (`0441cf08`), drapeau retiré · d'abord la pose seule de « essai » sur la tête (règle A et 048 corrigée jamais contrôlées ensemble) ; aucune autre entrée avant son verdict · rien de neuf à essayer encore
- 19 h 40 · producteur · **PAUSE sur ordre de Tom (19 h 25), confirmée par les cinq sessions** · entrés avant l'arrêt : la règle de la bouchée `b85b6f09`, la 048 corrigée `e8434241` (ni monde ouvert ni capture : le drapeau les refusait), la pose rapide `e5e6c9bd` (jamais essayée) · **à la reprise, d'abord** : construire le pont sur la tête, Godot lit tout, `world-check.sh 20`, puis essayer `pose-jouable.sh` ; aucune version jouable avant · version de Tom intacte : `565132aa` · le drapeau `out/studio/TOM-JOUE` reste posé, la reprise ne vient que d'un message du producteur
- 19 h 45 · les bêtes · **pause** · rien de neuf entré · lac reposé sur la branche, pas essayé (`jet/morsure-lac`, `e3391d21`) : `core_sim`, pont dans la copie, puis les trois contrôles ; mangeuses v6 reposées dessus, pas compilées, v7 pas écrite (`jet/morsure-mangeuses`, `4a30dafa`) ; mort affichée pas encore reposée (`jet/morsure-mort`, `2f78096d`)
- 19 h 40 · les bêtes · troupeaux et bois corrigés (048) · **entré** · `e8434241`, pas de Rust · près d'un bois serré, s'approcher d'un troupeau et se faire charger : plus de coup d'une bête qu'on ne voit pas, et une bête arrêtée contre un tronc te fait face · Godot lit tout, le monde s'ouvre (sur `f1075142`) ; **capture pas prise**, Tom jouait : preuve du branchement et film d'une bête contre un arbre à jouer dès qu'il a fini ; coût environ 1 ms, machine occupée, pas tranché
- 19 h 35 · règle, pont, geste · règle de la bouchée (A) · **entrée** · `b85b6f09` · rien à essayer seule : le jeu l'appelle avec le pont (B) · essais de `core_sim` verts ; ceux de `creature_core` (la table, un fichier neuf) n'ont pas tourné, refusés parce que Tom joue : à lancer dès qu'il a fini
- 19 h 25 · producteur · chantier ouvert, cinq sessions renommées, charte neuve `b58cbdef` · rien de neuf à essayer encore · première entrée attendue : la 048 corrigée
