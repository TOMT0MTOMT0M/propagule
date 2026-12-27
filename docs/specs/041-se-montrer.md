# Spec 041 : se montrer

**Statut (27/12/2026) :** proposée par `dir-jeu`, rien de codé. Première vague de [gameplay-complet.md](../propositions/gameplay-complet.md), ligne 5. S'appuie sur la [spec 018](018-especes-du-monde.md) (écart et tempéraments, règles 24 à 29) et la [spec 026](026-vivre-dans-le-monde-ouvert.md). **[P]** : chiffre provisoire, à régler en jouant.

## But

Une bête barre l'eau. On appuie une fois : le corps se dresse et crie. Plus faible, elle cède ; égale, elle hésite ; plus forte, elle vient. Un geste envers les bêtes qui n'est ni fuir ni mordre. **Jalon :** phase créature (5).

La touche « Crier » (V, Y), proposée dans les réglages et sans effet ici, devient **« Se montrer »**. Depuis le 27/12, les menus ne la proposent plus (`Bindings.UNOFFERED`, `godot/ui/bindings.gd`) : le lot S6 vide cette liste. L'action garde son nom (`creature_call`) et sa touche.

## Règles

**Le geste**
1. **Un appui, un geste** ; tenir la touche n'en donne pas d'autre. Le corps se plante, se dresse en 0,25 s, crie, se repose : 1,2 s en tout [P].
2. **Un verbe** : `show(qui)`, envoyé une fois. Rust accepte ou refuse, et nomme dans chaque réponse celui qui s'est montré. Joueur, ami, bot ou bête : même fonction, avec son numéro.
3. **Refusé** : mort, endormi, en l'air, à la nage, dans plus de 0,55 m d'eau, gueule déjà ouverte, ou moins de 4 s après le précédent [P]. Tapi, on se relève d'abord.
4. **Le verdict tombe à 0,6 s** [P]. Courir ou bondir avant l'annule : aucun effet, mais le cri est parti (règle 10). Après, on peut partir.

**Qui répond, et comment**
5. Répondent les groupes éveillés dont une bête est à 20 m au plus [P]. Un groupe répond d'une seule façon, d'après sa bête la plus proche. Au-delà, on n'est qu'entendu.
6. **La force** se compte en crans, sans tirage : l'écart (−2 à +2) entre la bête et celui qui se montre ; −1 si elle est blessée ; +1 si nous le sommes ; +1 si notre voix a déjà deux crans d'usure (règle 9) ; +1 par fois où ce groupe nous a déjà vu faire depuis l'aube.

| Force | Territoriale | Chasseuse |
|---|---|---|
| −1 ou moins | **cède** : s'écarte de 20 m au pas, ne menace plus pendant 30 s | **cède** : abandonne, s'écarte de 20 m |
| 0 | **hésite** (règle 7) | **hésite** ; de nuit, repart en chasse après 3 s quoi qu'on fasse |
| +1 ou plus | **vient** : charge, même au-delà de 6 m | **vient** : chasse ; surprise dans son annonce, elle ne poursuit que 8 s au lieu de 13 |

   **Craintive** : fuit, à l'opposé de nous ; on choisit donc de quel côté. **Sociable** : s'écarte de 12 m et ne vient plus nous voir de la journée. Une bête d'écart −1 ou moins ne vient jamais : à +1 de force elle ne réagit plus, et si l'on avance quand elle hésite, elle cède.
7. **Hésiter dure 4 s** [P], de travers, face à nous. Rester sur place (à 2 m près) : elle cède de 10 m. Reculer de 2 m : elle se calme et garde sa place. Avancer de 2 m : elle vient.
8. Les garanties tiennent : 1,6 s d'annonce entière avant tout coup ; deux menaces pressantes au plus hors Rude, hésitante comprise (la bête de trop menace sans venir) ; au gîte et dans l'eau, la règle 11 de la spec 026.

**Ce que cela coûte**
9. **La voix s'use** : un cran par geste, trois au plus ; un cran revient toutes les 20 s [P]. À deux crans déjà pris, on impose moins (règle 6) ; à trois, le geste part, cassé, et personne ne répond.
10. **On s'entend à 60 m** pendant 1 s [P] : les craintives s'enfuient, une chasseuse qui ose et ne nous avait pas vus arrive. Aucune règle nouvelle : c'est le rayon de bruit que `react` lit déjà.
11. On est immobile jusqu'au verdict, et se montrer met fin aux 30 s de répit, comme mordre.

**Ce qu'on ne peut pas en tirer**
12. Ni plaie, ni mort, ni nourriture, ni confiance. Une bête intacte d'écart +1 ou +2 ne cède et n'hésite **jamais**. On ne vide pas un point d'eau à coups de cri : l'égale charge dès le deuxième geste du jour, le groupe d'écart −1 ne bouge plus au troisième.
13. **But à mesurer** : sur 200 graines, un bot qui se montre à toute bête à 20 m meurt plus souvent qu'un bot qui contourne ; un bot qui ne se montre qu'aux bêtes d'écart −1 ou moins passe plus vite que les deux. Sinon on règle la distance et l'usure.

**Comprendre sans texte**
14. Trois signes, sur toute bête : **de dos**, tête basse, elle cède ; **de travers**, haussée, elle hésite ; **de face**, ramassée, elle vient. Aujourd'hui une territoriale qui menace se met déjà de face : elle menacera de travers.
15. Notre corps dit notre force : dressé et ample à neuf, plus bas et plus court usé. La voix suit l'usure et l'écart, et sa fin suit la réponse. Ni chiffre, ni barre, ni phrase.
16. L'invite « V Y Se montrer » paraît quand une bête nous menace à 20 m au plus, jusqu'au troisième geste qui a obtenu une réponse, puis plus jamais.
17. **Rien n'est sauvegardé** du pays ni des bêtes. Le compte de l'invite va dans la vie du joueur.

## Hors périmètre

Fausse alarme et cri bref ; appel aux nôtres ; bêtes qui se montrent entre elles ; effet sur la confiance (E7-6) ; crêtes, voiles et masse dans la force ; voix selon ailes et pattes (`dir-creatures`, `dir-son`) ; tout réseau.

## Lots d'une heure

`dir-jeu` pose la ligne de `lib.rs`. Attendent : T3 et T4 de la chasse commités. S2 ne part pas en même temps qu'E7-1b, E7-2 ni T7 (même `mind.rs`) ; S3 pas en même temps que C2 et C3 de la spec 040, ni S6 que C5.

| Lot | Contenu | Fichiers | Agent |
|---|---|---|---|
| S1 | La règle seule : force, réponse, usure, mémoire du jour (4 à 7, 9, 12) | `core_sim/src/show.rs`, `core_sim/tests/show.rs` (neufs) | `sim-dev`, tout de suite |
| S2 | Les bêtes répondent : céder, hésiter, venir (5 à 8, 10) ; posture `Waver` = 8 | `core_sim/src/herds.rs`, `herds/mind.rs`, `tests/herds_show.rs` (neuf) | `sim-dev`, après S1 |
| S3 | Qui a le droit, fin du répit, pont : `show`, `shows` (2, 3, 11, 17) | `core_sim/src/wild.rs`, `wild/save.rs`, `godot_bridge/src/wild.rs`, `herds.rs` | `sim-dev`, après S2 |
| S4 | Le geste du joueur (1, 15) | `godot/world/open_show.gd`, `open_show_proof.gd` (neufs), modèle `open_jaws.gd` | `godot-dev`, tout de suite |
| S5 | Les trois signes des bêtes (14) | `godot/world/herd_stance.gd`, `herd_stance_proof.gd` (neuf) | `godot-dev`, après S2 |
| S6 | Branchement, invite, libellé, sons ; page `troupeaux.md` | `open_herds.gd`, `open_life.gd`, `shore/shore_hud.gd`, `ui/bindings.gd` ; `open_world.gd` par correctif à `dir-technique` | `godot-dev`, après S3 à S5 |
| S7 | Les trois bots (13) | `core_sim/tests/show_bots.rs` (neuf) | `sim-dev`, après S2 |

Sons prêts, jamais écoutés : `dir-son/montrer` (nous) et `dir-son/repondre` (elles). Leurs mots diffèrent : `yields`, `hesitates`, `comes` chez l'un, `yield`, `waver`, `charge` chez l'autre.

## Preuves de fin

- **Barreau 0** : la table de la règle 6 en entier (4 tempéraments, 5 écarts, usure, blessures, jour et nuit) ; les trois issues de la règle 7 ; aucun coup avant 1,6 s ; deux joueurs, chacun sa réponse ; les bots.
- **Barreau 2** : `SHOW: PASS` sans fenêtre. Une bête cède, une hésite puis cède, une charge ; un appui tenu ne donne qu'un geste ; refus en vol et dans l'eau.
- **Barreau 5** : le geste sur les quatre familles, neuf et usé ; les trois signes à 15 m, sur six espèces, dont deux sans cou. Au `juge`, sans texte : « cède, hésite ou vient ? », cinq bonnes réponses sur six au moins.
- **À la main** : quelqu'un qui n'a pas lu la règle prend l'eau à une territoriale plus faible. Trois `reviewer` (règle de jeu).

## Ce qui dépend de Tom

Aucun de ses dix choix ne porte sur ce geste ; il n'a pas encore validé la première vague.

| Question | Pris en attendant |
|---|---|
| Se montrer, ou seulement crier ? | se montrer ; S1, S4 et S7 ne touchent rien d'existant et se retirent d'un bloc |
| Une plus forte vient toujours ? | oui, sinon le geste gagne toujours |
| Est-ce mal vu par l'espèce ? | non tant que la confiance n'est pas branchée (E7-6) |
