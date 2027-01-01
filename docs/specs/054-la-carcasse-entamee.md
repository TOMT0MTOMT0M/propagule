# 054. La carcasse entamée : la chair part là où la gueule touche

État : **proposée** par le producteur (1/01/2027) sur une demande de Tom du même jour. Rien d'écrit en code. Deux lectures l'appuient, sans essai : l'état du code (morsure, carcasse, maillage, pose) et une recherche en ligne des techniques. Trois relecteurs pour les règles (charte, règle 9).

## But

Tom : « morsure visible sur la carcasse, effet de ragdoll léger sur la carcasse ; si le joueur ou une créature sauvage mange un corps mort, on voit les morceaux qui s'enlèvent, tout procédural, au même endroit que la bouche touche, avec résistance des tissus. »

Manger une bête morte doit se voir et se sentir : la gueule prend, la peau résiste et s'étire, la carcasse bouge sous la traction, puis la chair cède et il manque un morceau, là et pas ailleurs. Une carcasse qu'on retrouve porte les bouchées de ceux qui y sont passés.

Jalon : lot commun des bêtes ([spec 045](045-allure-des-betes.md)). S'appuie sur la [spec 026](026-vivre-dans-le-monde-ouvert.md) (mordre, tuer, carcasse) et la [spec 034](034-corps-mort.md) (le corps couché), dont elle change trois points, listés plus bas.

## Ce qui est aujourd'hui

- **La règle existe, le jeu ne l'appelle pas.** Contact, plaie, mort, carcasse et grammes sont en Rust et testés (`core_sim/src/hunt.rs`, `tests/hunt.rs`, `tests/herds_bite.rs`). Le pont n'expose ni `bite` ni `eat` ; le monde ouvert n'a pas de touche pour mordre, n'affiche pas la posture morte et ne propose que plantes et eau.
- **Aucune règle ne sait où l'on mord.** Une bête est une capsule unique, une carcasse un nombre de grammes. `feeding_point` vise la capsule du tronc, jamais une patte ni le cou.
- **Aucune bête sauvage ne mord ni ne mange une carcasse.** Le régime charognard existe sans conduite.
- **Ni force de morsure, ni résistance des tissus.** Ce qui peut servir : la masse d'une bouchée (`Senses::bite_pm`), `Tissue` (rayon d'os, muscles, `armor_mm`), la couverture de l'espèce (poil, écailles).
- **Le geste existe** : `locomotion/feeding.gd`, sorte `&"chair"`, tire 0,9 s avec recul et secousse, et signale `bite` à la prise. La chair ne répond pas.
- **L'intérieur existe** : l'écorché (`build_muscle.gdshader`) et les os (`bone_view.gd`) de l'éditeur, jamais posés sous une carcasse du jeu.
- **Le corps mort est posé par calcul**, sans moteur physique, puis ne bouge plus (`rig/fallen.rs`, `carcass.gd`).
- **Un maillage est partagé par espèce** : on ne peut pas l'écrire pour une seule carcasse. Le refaire coûte 1,8 à 2,9 s. La peau du jeu n'a pas de `discard`, exprès.

## Ce que la nature dit

- La peau résiste bien plus que le muscle (derme de porc autour de 17 kJ/m², muscle sous 1 ; ordre de grandeur, mesures discutées).
- Un prédateur arrache en reculant et en secouant la tête ; la force dépend peu de sa masse (varan de Komodo).
- On mange d'abord les organes et les gros muscles ; la peau et les os restent en dernier (loups, ours, vautours).

## Règles : la bouchée (dans le serveur local)

1. **Une bouchée a une place.** Elle s'écrit en entiers : l'os, la part le long de l'os (millièmes), le tour autour de l'os (millièmes de tour), l'orientation de la gueule sur la peau, la largeur, la longueur et le creux (millimètres), la forme de la bouche, la couche atteinte (peau, chair, os). Ce format est figé avant tout code : règle, pose et image en dépendent. Les champs, la table du corps et l'état d'une prise sont dans `out/essaim/dir-jeu/carcasse/format.md`, à copier en annexe ici le jour où la page est figée.
2. **La place vient de la gueule.** Au moment de la prise, le pont projette le bout du museau (spec 047, règles 13 et 14) sur la peau du corps couché, la ramène au repos par l'os, et la règle l'arrondit et la borne. Toute la carcasse se mord : tronc, cou, pattes, tête.
3. **Une carcasse garde ses bouchées** : 24 au plus. Au-delà, la nouvelle se fond dans la plus proche : la plus large des deux garde sa place, son orientation et sa forme, et s'agrandit. Une marque de dents (règle 11) ne prend jamais la place d'une vraie bouchée : liste pleine, elle n'est pas gardée, et une vraie bouchée remplace d'abord la plus ancienne marque. La liste appartient à la carcasse, donc au pays et non à la vie d'un joueur (spec 038). Rien n'est sauvegardé (spec 026, règle 37).
4. **Une bouchée a la taille et la forme de la bouche** (décision 334) : la largeur de la mâchoire, la longueur de gueule engagée, de la lèvre à la commissure, et elle est tournée comme la tête à la prise. Un museau long et étroit laisse un sillon, une mâchoire large un croissant, un bec une petite entaille ; la liste des formes vient des têtes qui existent. Le creux possible vient de l'ouverture de la gueule. Rien n'agrandit l'empreinte pour faire le compte des grammes. Les dents ne découpent que le bord, à l'image.
4 bis. **Les grammes suivent le volume de l'empreinte**, bornés entre la moitié et le double d'une bouchée de base : un vingt-quatrième de la masse du mangeur (2,5 kg pour 60 kg). **La faim rendue suit les grammes** : un repas pèse toujours un huitième du mangeur, en une bouchée et demie pour une gueule énorme, en six pour une bouche minuscule. Une grande gueule mange donc plus vite, et la même carcasse nourrit autant. Cela remplace, pour la chair, les deux à quatre bouchées par repas de la spec 026 (règle 28) ; les plantes ne changent pas.
4 ter. **Les grammes et la chair s'épuisent ensemble.** À la mort, les grammes de la carcasse sont répartis entre les os selon la chair que la table donne à chacun. Une bouchée prend sur l'os mordu, puis, s'il n'en a plus assez, sur les os voisins. Un os vidé ne se mord plus. Il ne reste donc jamais de grammes hors d'atteinte, ni de chair quand les grammes sont partis.
4 quater. **On voit moins que ce qui est pris, jamais plus.** Une vraie gueule arrache quelques centaines de grammes là où la règle en compte 2 500 : sans cela, un repas durerait huit bouchées et une carcasse ne finirait pas. Sur une petite proie ou une patte fine, l'empreinte se borne au corps, et les grammes baissent avec elle, jusqu'à la moitié d'une bouchée de base.
5. **Le creux ne dépasse jamais l'épaisseur du corps à cet endroit**, et s'arrête à l'os. L'empreinte est bornée aussi : en travers d'une patte fine, elle ne dépasse pas une part de l'épaisseur, que le banc E0 fixe. Mordre une place déjà creusée jusqu'à l'os fait glisser la prise au bord le plus proche où il reste de la chair, sur le même os, sinon sur l'os voisin le moins vidé. Un os qui a encore des grammes se laisse toujours mordre, même couvert de creux : le plus proche s'agrandit. `core_sim` ne connaît pas les corps : il lit une **table par espèce** (épaisseur de chair entre peau et os, rayon de l'os, peau épaisse ou non, par os ; largeur de mâchoire, longueur, ouverture et forme de la bouche), calculée une fois par `dir-creatures` et donnée par le pont.
6. **Manger vérifie enfin qui mange et d'où** : la distance, le régime, et le mangeur, que `eat` ignore aujourd'hui. La distance va du bout du museau (`Shape::front`) au bord du corps couché : `REACH` pour prendre, comme la morsure, cap à 50° au plus ; une fois et demie `REACH` pour garder la prise, sans regarder le cap, car on recule en tirant. Même mesure pour le joueur et pour une bête.

## Règles : la résistance des tissus

7. **La chair ne part pas d'un coup : la prise tient, puis cède.** La règle compte des à-coups ; le geste tire tant qu'elle n'a pas dit « cédé ». Une seule horloge, celle de la règle.
8. **Peau intacte : deux à-coups. Peau épaisse, écailles ou cuirasse (`armor_mm`) : trois. Chair déjà ouverte : un.** Un mangeur dont la bouchée pèse moins d'un deux-centième de la carcasse en met un de plus : pour 60 kg, seulement sur une carcasse de plus de 500 kg. « Déjà ouverte » : la prise tombe dans une vraie bouchée ; une marque de dents n'ouvre rien. Jamais plus de quatre.
9. **L'os ne cède pas.**
10. **Un à-coup dure 0,9 s pile, comptée par la règle** (le geste actuel tire 0,9 s à 10 % près : ce hasard disparaît pour la chair). Les bêtes mangent au même rythme : la bouchée toutes les 2 s de la spec 026 (règle 32) est remplacée. Ouvrir une carcasse intacte prend donc plus longtemps que manger une carcasse ouverte : qui arrive après un autre mange plus vite.
11. **Un mangeur dérangé lâche** : la prise qui n'a pas cédé ne retire rien et ne laisse qu'une marque de dents (une bouchée de creux nul).

## Règles : qui mange

12. **Le joueur et les bêtes passent par les mêmes verbes.** Une bête charognarde ou carnivore qui trouve une carcasse la mange avec les règles 1 à 11. Elle vient de 120 m au plus, la portée où une bête est éveillée (et non 60 m, spec 026 règle 32 : à 60 m, moins d'une carcasse sur dix verrait une mangeuse, calcul de `dir-monde`, à compter sur 24 mondes avant de fixer). Les corps se repoussent entre eux : la morte est traitée à part, pour que la mangeuse atteigne sa carcasse.
12 bis. **Dans ce lot, seul le joueur tue** : aucune bête n'en chasse une autre dans le monde ouvert. Toutes les carcasses viennent donc de lui. La chasse entre bêtes est un lot à part.
12 ter. **Plusieurs mangeurs à la fois**, une prise chacun. Si un autre prend la dernière chair, les prises en cours finissent par « plus rien », sans marque.
12 quater. **La place d'abord, la prise ensuite.** La bête décide de manger, l'écran pose sa gueule et donne la place, puis la prise part ; sans place au bout de 2 s, elle renonce. Une bête sans corps posé prend la place la plus charnue de son côté, sans tirage.
12 quinquies. **Lâcher sur ordre** : une bête qui fuit, menace ou meurt lâche (règle 11) ; la règle lâche aussi d'elle-même hors de portée.
12 sexies. **La carcasse sait depuis quand elle est morte**, en pas : les mangeuses attendent 20 s (spec 026, règle 32). La règle sait rendre la carcasse la plus proche où il reste de la chair.
13. **Préalables, de la spec 026** : le pont de la morsure et la touche (T2, T4), manger une carcasse (T5), la mort affichée dans les troupeaux (T6), les charognardes (T7).

## Règles : le corps qui bouge

14. **Un ressort amorti par-dessus la pose couchée, pas un moteur physique.** Sous la traction, l'os mordu et deux ou trois os voisins suivent la gueule, butent, respectent le sol, puis reviennent à la pose.
15. **L'ampleur suit le rapport des masses** : un petit mangeur fait à peine bouger une grosse bête ; un gros soulève une patte ou retourne une tête.
16. **La carcasse ne change pas de place**, et retrouvée plus tard elle a la même pose (spec 034, règle 9), avec ses bouchées.

## Règles : l'image

17. **Le creux se voit là où la règle l'a mis.** La peau s'enfonce (sommets déplacés dans le shader, d'après la position de repos), le fond est peint en chair humide, le bord est déchiré par un bruit, le poil autour est assombri. Pas de `discard` dans cette première marche.
18. **Sous la chair, les os** : ceux de `bone_view.gd`, calculés à la première bouchée, percent le fond quand le creux les atteint.
19. **Avant de céder, la peau monte vers la gueule** (déplacement en cloche, plafonné à la moitié de la largeur de l'empreinte), puis revient en ressort.
20. **Le morceau part avec la gueule** : un lambeau procédural, de la teinte de la chair, tenu jusqu'à la déglutition. Quelques fragments sombres et courts à la rupture, une tache au sol qui grandit peu. **Aucun jet** : le cœur ne bat plus.
21. **Tout ce qui couvre la peau suit la même liste** : duvet, voiles, organes, niveaux de détail. Aucun poil ne flotte sur une plaie.
21 bis. **Une carcasse vidée se lit vidée.** À la fin, 24 creux au plus, grossis jusqu'à leurs bornes et jusqu'à l'os, et entre eux des restes de peau : rongée, pas un squelette propre (la peau et les os restent en dernier). La règle donne aussi la part de chair qui reste, de 1000 à 0, pour que l'image creuse et ternisse le reste du corps si les 24 creux ne suffisent pas. À décider sur image avec `dir-creatures`.
22. **Seule une carcasse entamée porte cette variante de peau** ; une bête vivante ne paie rien.
23. **Coût** (texte de `dir-technique`) : ce que les bouchées ajoutent aux mêmes carcasses intactes, même vue, en « élevé » à 1080p, machine seule : au plus 1 ms avec quatre carcasses entre 5 et 15 m, 24 bouchées chacune ; au plus 1 ms avec une seule carcasse qui remplit l'écran, comme quand on la mange. Première bouchée de la partie, cache de shaders vide : aucune image plus longue de 8 ms que la plus longue des trois secondes d'avant (8 ms : provisoire).
24. **Trois consignes de coût.** Le shader ne parcourt que les bouchées présentes et sort tôt loin de toute plaie. Les os de la règle 18 se calculent dans un fil à part. Le changement de matière de la règle 22 compte toutes ses variantes (peau, duvet, ombre, niveaux de détail), et elles sont préchauffées dans `herd_warmth.gd` (lot `perf/chauffe`, qui entre donc avant le morceau F), pas dans `bake/warmup.gd`.

## Ce que cette spec change aux choix écrits

- **Décision 189** (« rien ne change : ni os, ni sang, ni mouches ») : remplacée par la décision 333. Les mouches restent écartées.
- **Spec 026, règle 26** (« pas de sang ») : devient « pas de jet ni de flaque ; chair humide et une tache ». « Carcasse entamée », hors périmètre des specs 026 et 034, y entre par celle-ci.
- **Spec 034, règle 7** (plus rien ne bouge) : devient « plus rien ne bouge, sauf si on tire dessus ».

## Hors périmètre

Trou traversant, cage ouverte, viscères, membre détaché, carcasse traînée ou emportée, peau qui pend en étoffe, remaillage, décomposition, mouches, sauvegarde des bouchées. Morsure visible sur une bête **vivante** : plus tard, avec la même liste.

**Seconde marche, si la première se lit bien** : ventre et flancs ouverts par `discard` avec l'écorché et une cavité dessous ; lambeau tenu par quelques points ; ordre de consommation (ventre, cuisses, épaules ; peau et os laissés).

## Fichiers et agents

Aucun fichier n'est écrit par deux agents.

| Morceau | Direction, agent | Fichiers |
|---|---|---|
| A. Règle : place, à-coups, liste, `eat` vérifié | `dir-jeu`, `sim-dev` | `core_sim/src/hunt.rs`, `wild.rs`, `vitals.rs`, tests |
| B. Pont de la morsure et de la vie | `dir-jeu`, après A | `godot_bridge/src/herds.rs`, `wild.rs` |
| C. Mordre et manger en jeu (joueur) | `dir-jeu`, `godot-dev` | `open_life.gd`, `open_table.gd`, `open_jaws.gd` (neuf), `shore/controls.gd`, `ui/bindings.gd` |
| D. La mort affichée et les charognardes | `dir-monde`, après la 048 et le lac | `core_sim/src/herds.rs`, `herds/mind.rs`, `herds/bodies.rs`, `godot/world/open_herds.gd`, `herd_stance.gd` |
| E. Point sur la peau, ressort, lambeau | `dir-creatures`, `procgen-dev` | `creature_mesh/src/rig/carcass.rs` et un module neuf, `godot_bridge/src/carcass.rs`, `locomotion/carcass.gd`, `creature.gd`, `feeding.gd` |
| F. Plaie visible | `dir-creatures`, `render-dev` | `skin_body.gdshaderinc`, `skin_pixel.gdshaderinc`, `down.gdshader`, `living_skin.gd` ; préchauffage dans `herd_warmth.gd`, avec `dir-technique` |
| G. Sons : prise, étirement, déchirure | `dir-son` | `bite_sound.gd`, `bite_voices.gd` |
| H. Coût, rondes | `dir-technique` | bancs et mesures |

Brouillons à reprendre, jamais compilés : `out/essaim/dir-jeu/betes/pont.md` (pont) et `out/essaim/dir-jeu/gueule/t2.patch` (geste de la gueule). `open_world.gd` ne se touche que par un correctif remis à `dir-technique`. `feeding.gd` sert aussi au broutage : E ne change que la sorte `&"chair"`.

## Ordre

1. **E0, avant tout le reste** : un banc d'une carcasse couchée (`lie_dead`) avec trois bouchées fixes, sur trois corps : gros flanc, patte fine, corps à poil. Image regardée et jugée. Si le creux se lit mal, le producteur tranche entre creuser plus fin et passer au `discard` avec l'écorché.
2. Le format de la bouchée et le signal « cédé » figés (A, E et F les lisent) : proposition de `dir-jeu` dans `out/essaim/dir-jeu/carcasse/format.md`, figée seulement après le verdict des trois relecteurs de `dir-son`.
3. De front : A puis B (règle et pont) ; E et F sur le banc ; G.
4. C et D, quand le pont existe.
5. La chaîne entière en jeu, puis la mesure.

## Preuves de fin

- Essais Rust : deux bouches différentes sur le même flanc laissent deux empreintes à leur taille, et un repas pèse un huitième du mangeur dans les deux cas ; grammes et chair s'épuisent ensemble, de la proie de 20 kg à la bête de 500 kg, sans prise refusée avant la fin ; une bouchée a une place bornée ; 24 au plus ; le creux ne dépasse ni l'épaisseur ni l'os ; les à-coups suivent la règle 8 ; un mangeur dérangé ne retire rien ; mêmes entrées, mêmes bouchées (déterminisme).
- Banc E0 : trois corps, trois bouchées, image jugée.
- En jeu, dans le monde ouvert (décision 291) : le joueur tue, mange, et le creux est sous sa gueule (écart mesuré, 3 cm au plus) ; une bête sauvage mange la même carcasse ; la carcasse bouge sous la traction et revient ; retrouvée après un tour, elle a ses bouchées.
- Film court, de côté et de près, envoyé à Tom ; le `juge` à côté.
- Coût mesuré contre la règle 23.
- Extraits des sons dans `out/studio/son/`.

## Choix provisoires, à valider par Tom en jeu

Le nombre d'à-coups (règle 8) et donc le temps pour ouvrir une carcasse ; une grande gueule qui mange plus vite, jusqu'à quatre fois plus qu'une petite (règle 4 bis) ; 24 bouchées ; pas de vrai trou dans la première marche ; la sobriété du sang (règle 20) ; le ressort plutôt qu'un moteur physique.
