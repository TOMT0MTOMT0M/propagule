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

1. **Une bouchée a une place.** Elle s'écrit en entiers : le point touché sur la peau au repos, l'os, la part le long de l'os (millièmes), le tour autour de l'os (millièmes de tour), la direction de la gueule sur la peau, la largeur, la longueur et le creux (millimètres), la forme de la bouche, la couche atteinte (peau, chair, os). Toute distance entre deux places se lit sur la peau au repos. Ce format est figé : règle, pose et image en dépendent. Les champs, la table du corps et l'état d'une prise sont dans [l'annexe](054-annexe-format.md).
2. **La place vient de la gueule.** Au moment de la prise, le pont projette la bouche, le milieu des lèvres et non le bout du nez (spec 047, règles 13 et 14), sur la peau du corps couché, et rend la position de repos du point touché, mêlée des trois sommets du triangle, jamais par l'inverse d'un seul os. La règle l'arrondit et la borne. Toute la carcasse se mord : tronc, cou, pattes, tête.
3. **Une carcasse garde ses bouchées** : 24 au plus. Mordre dans un creux l'agrandit, sans prendre de place : la prise y ajoute son volume, comme à la règle 4 quater. Ailleurs, une nouvelle bouchée s'ajoute. Liste pleine, elle remplace la plus ancienne marque de dents ; sans marque, les deux vraies bouchées les plus proches entre elles, sur le même os et à moins d'un quart de tour, se fondent (à défaut, les deux plus proches), et la nouvelle prend la place libérée. Le creux est donc toujours sous la gueule. Une marque de dents (règle 11) ne prend jamais la place d'une vraie bouchée : liste pleine, elle n'est pas gardée. La liste appartient à la carcasse, donc au pays et non à la vie d'un joueur (spec 038). Rien n'est sauvegardé (spec 026, règle 37).
4. **Une bouchée a la taille et la forme de la bouche** (décision 334) : la largeur de la mâchoire, la longueur de gueule engagée, de la lèvre à la commissure, et elle est tournée comme la tête à la prise. Un museau long et étroit laisse un sillon, une mâchoire large un croissant, un bec une petite entaille ; la liste des formes vient des têtes qui existent. Le creux possible vient de l'ouverture de la gueule. La lanière (règle 4 quater) part de cette empreinte et ne la déforme pas. Les dents ne découpent que le bord, à l'image.
4 bis. **Les grammes suivent le volume de l'empreinte**, sans la lanière, bornée par le corps intact à cette place, sans compter les creux déjà faits, adouci par une racine cubique. Ils sont bornés entre la moitié et le double d'une bouchée de base : un vingt-quatrième de la masse du mangeur (2,5 kg pour 60 kg). **La faim rendue suit les grammes** : un repas pèse toujours un huitième du mangeur, en une bouchée et demie pour une gueule énorme, en six pour une bouche minuscule. Une grande gueule mange donc plus vite, et la même carcasse nourrit autant. Cela remplace, pour la chair, les deux à quatre bouchées par repas de la spec 026 (règle 28) ; les plantes ne changent pas.
4 ter. **Les grammes et la chair s'épuisent ensemble.** À la mort, les grammes de la carcasse sont répartis entre les os selon la chair que la table donne à chacun (un volume par os). Une bouchée prend sur l'os mordu, puis, s'il n'en a plus assez, sur les os voisins. Un os vidé ne se mord plus. Il ne reste donc jamais de grammes hors d'atteinte, ni de chair quand les grammes sont partis.
4 quater. **Ce qui part se voit.** Une vraie gueule contient quelques centaines de grammes là où la règle en retire 2 500 : un prédateur n'emporte pas le volume de sa gueule, il **arrache une lanière**. Partie de l'empreinte, à la largeur de la mâchoire, elle s'allonge dans le sens de la traction, vers le mangeur, jusqu'à deux fois la longueur de la bouche, et jamais plus de cinq fois la largeur du creux [P, vu sur image le 1/01 ; bornes par forme de bouche dans l'annexe, § 2] ; puis le creux descend jusqu'au bout de la chair ; puis il s'élargit, dans ses bornes. Remordu, il descend d'abord, pour que le changement soit sous les dents. Un gramme vaut la chair de la table divisée par les grammes au départ : ceux-ci comptent aussi os et viscères. **Ce qui reste amaigrit l'os mordu** : la peau s'y rabat vers l'os. Creux et maigreur font ensemble, toujours, les grammes partis. Une carcasse vide ne paraît donc jamais pleine.
5. **Le creux ne dépasse jamais l'épaisseur du corps à cet endroit**, et s'arrête à l'os ; au flanc, aux côtes, car aucune cavité ne s'ouvre. L'empreinte est bornée aussi : en travers d'une patte fine, elle ne dépasse pas 800 pour mille de l'épaisseur [P]. Une place vidée fait glisser la prise vers le point le plus proche où il reste de la chair. La place se corrige avant que la tête descende, et jamais vers la face posée au sol. Un os qui a encore des grammes se laisse toujours mordre, même couvert de creux. `core_sim` ne connaît pas les corps : il lit une **table par espèce** (épaisseur de chair entre peau et os, rayon de l'os, peau épaisse ou non, par os ; largeur de mâchoire, longueur, ouverture et forme de la bouche), calculée une fois par `dir-creatures` et donnée par le pont. Le contenu exact est dans l'annexe.
6. **Manger vérifie enfin qui mange et d'où** : la distance, le régime, et le mangeur, que `eat` ignore aujourd'hui. La distance va du bout du museau (`Shape::front`) au bord du corps couché, pattes et queue comprises : `REACH` pour prendre, comme la morsure, plus 0,6 hauteur de hanche, car le cou se tend, cap à 50° au plus ; une fois et demie cette portée pour garder la prise, sans regarder le cap, car on recule en tirant. Même mesure pour le joueur et pour une bête.

## Règles : la résistance des tissus

7. **La chair ne part pas d'un coup : la prise tient, puis cède.** La règle compte des à-coups ; le geste tire tant qu'elle n'a pas dit « cédé ». Une seule horloge, celle de la règle. Toute prise finit par « cédé » ou « lâché », une seule fois. Un refus, une carcasse vidée ou disparue, la touche relâchée, un coup reçu et la mort sont des « lâché ». « Lâché » ramène la tête, sans mâcher ni avaler. Une prise commence quand les dents touchent, jamais à l'appui.
8. **Peau intacte : deux à-coups. Écailles, ou cuirasse de 3 mm ou plus à l'os mordu (`armor_mm`) : trois. Chair déjà ouverte : un.** Un mangeur dont la bouchée pèse moins d'un deux-centième de la carcasse en met un de plus : pour 60 kg, seulement sur une carcasse de plus de 500 kg (de 250 à 1 000 selon la bouche). « Déjà ouverte » : le centre de la prise tombe dans une vraie bouchée, lanière comprise ; une marque de dents n'ouvre rien. Jamais plus de quatre. Ce cas est rare sur un corps frais : une prise ordinaire remplit son creux d'un coup, et la suivante se pose à côté, sur de la peau. Il joue surtout sur une carcasse presque finie, ou pour une petite gueule dans le creux d'une grande. Arriver après un autre ne fait donc pas manger plus vite.
9. **L'os reste.** Une prise sur l'os (`layer` 2) racle la chair autour et cède comme les autres, tant que cet os a des grammes.
10. **Un à-coup dure 0,9 s pile, comptée par la règle** (le geste actuel tire 0,9 s à 10 % près : ce hasard disparaît pour la chair), depuis le début de la prise ; le reste passe à l'à-coup suivant. Entre la fin d'une prise et la suivante du même mangeur, 3 s au moins, affiché ou non [P] : sur la chair, le geste mâche et avale dans ce temps, sans regarder autour à chaque fois. Seul « cédé » nourrit : `Vitals::chew` ne compte plus la chair. Visé, pour une bouche ordinaire : du creux (40 %) au ventre plein en 20 s environ (décision 335). Les bêtes mangent au même rythme : la bouchée toutes les 2 s de la spec 026 (règle 32) est remplacée. Une place déjà ouverte cède plus vite, mais cela joue rarement : 93 % des creux sont pleins dès la première prise (mesuré sur 21 mangeurs), et la suivante se pose sur de la peau.
11. **Un mangeur dérangé lâche** : la prise qui n'a pas cédé ne retire rien et ne laisse qu'une marque de dents (une bouchée de creux nul).

## Règles : qui mange

12. **Le joueur et les bêtes passent par les mêmes verbes.** Une bête éveillée, charognarde, chasseuse ou omnivore, vient de 120 m au plus de la carcasse [P, à compter sur 24 mondes : à 60 m, moins d'une carcasse sur dix verrait une mangeuse, calcul de `dir-monde`] et la mange avec les règles 1 à 11. Le retour au lieu de son groupe attend la fin du repas ; elle repart après deux repas [P]. C'est le groupe entier qui vient et qui repart, jamais une bête seule : une bête écartée des siennes est rappelée. « Deux repas » se compte par bête ; le groupe repart quand toutes ont eu les leurs, ou que la carcasse est vide. Le retour se fait d'une traite (`go_home`), et non de coin en coin. La morte est un corps fixe : elle arrête toujours les autres, et la prise se mesure jusqu'au bord de son corps couché.
12 bis. **Dans ce lot, seul le joueur tue** : aucune bête n'en tue une autre dans le monde ouvert (elles peuvent tuer le joueur). Toutes les carcasses viennent donc de lui. La chasse entre bêtes est un lot à part.
12 ter. **Plusieurs mangeurs à la fois**, une prise chacun. Si un autre prend la dernière chair, les autres prises finissent par « lâché », sans marque.
12 quater. **La place d'abord, la prise ensuite.** La bête décide de manger, l'écran pose sa gueule et donne la place, puis la prise part ; elle renonce quand son geste signale un raté, ou après 12 s sans place, mâcher et avaler non comptés [P]. Une bête sans corps posé prend la place la plus charnue de son côté, sans tirage ; de même pour le joueur si sa gueule renonce à portée, avec les mêmes à-coups.
12 quinquies. **Lâcher sur ordre** : une bête qui fuit, menace ou meurt lâche (règle 11) ; la règle lâche aussi d'elle-même hors de portée.
12 sexies. **La carcasse sait depuis quand elle est morte**, en pas : les mangeuses attendent 20 s (spec 026, règle 32). La règle sait rendre la carcasse la plus proche où il reste de la chair.
12 septies. **Un groupe devant un joueur à sa carcasse** (décision 339, écrite par `dir-monde`, morceau D2 ; distances et durées provisoires, en constantes réglables ; règle jamais simulée avant D2, qui doit la jouer entière dans un essai sans fenêtre).
    - **Trêve.** Un groupe venu pour une carcasse, du départ au retour, ne chasse, ne menace ni ne charge le joueur, hors des cas écrits ici. Une morsure du joueur qui touche l'une de ses bêtes fait tomber la trêve : les règles 21 à 25 de la 026 s'appliquent, puis le groupe rentre et sa sortie est finie.
    - **À qui est la carcasse.** Elle est au joueur dès qu'il est à moins de 6 m, et le reste tant qu'il n'est pas à plus de 15 m. À l'arrivée du groupe, elle est à lui s'il est à moins de 15 m. Un joueur à moins de 6 m d'une mangeuse est traité comme un joueur à moins de 6 m de la carcasse. Un joueur au gîte, en répit, mort, qui nage ou dans plus de 0,55 m d'eau ne la tient pas. À plusieurs joueurs, compte celui qui est le plus près du bord, puis le plus petit numéro.
    - **Les mesures.** Les 6 et 15 m à la carcasse se comptent du bord du corps couché ; entre une bête et le joueur, tout se compte de milieu à milieu.
    - **Tant qu'il la tient**, le groupe s'arrête à 12 m du joueur, ou à sa distance d'écart si elle est plus grande. Une bête arrêtée ne se rapproche que si le joueur est à plus de 15 m d'elle. Plus fort que lui, ou de même force et à deux bêtes au moins, le groupe menace, deux bêtes à la fois au plus (sans limite en Rude, 026, règle 10) ; sinon il attend, tête levée. Les craintives, les sociables et les espèces qui nous tolèrent attendent toujours, même plus fortes. Un groupe qui fuit rentre, et sa sortie est finie.
    - **La charge.** Une bête qui menace charge si le joueur s'approche à moins de 6 m d'elle. À partir du quatrième jour de la vie du joueur, un groupe plus fort charge aussi quand le joueur est resté 20 s à moins de 6 m de la carcasse depuis le début de la menace ; entre 6 et 15 m, ce compte s'arrête sans repartir de zéro. Une seule bête part alors, la plus proche du joueur, puis le plus petit numéro. Toujours avec l'annonce entière : pour la charge des 20 s, la bête quitte un instant sa menace, la reprend à neuf et charge après l'annonce.
    - **Reculer l'annule.** Pendant cette annonce, être 2 m plus loin de la carcasse qu'à son début annule la charge, une seule fois par sortie ; ensuite, il faut être à plus de 6 m de la carcasse. Après une annulation, le compte reprend à 10 s.
    - **Après une charge.** Elle finit au plus tard quand le joueur est à plus de 15 m de la carcasse, et n'ouvre aucune poursuite. Une bête de même force qui a chargé ne recharge pas, même si le joueur reste à moins de 6 m d'elle. Après elle, ou quand le joueur a passé les 15 m, le compte repart de zéro.
    - **Le retour.** Un groupe arrivé rentre d'une traite quand aucune de ses bêtes n'a pris de bouchée depuis 45 s, où que soit le joueur ; mâcher ne compte pas. Dès que la carcasse n'est plus au joueur, le groupe vient manger et ne s'occupe plus de lui. S'il revient, il s'arrête, menace ou charge de nouveau.
    - **La sortie.** Le groupe vient au trot. La carcasse est choisie au départ et ne change pas ; vidée ou disparue, il rentre. Un seul groupe à la fois par carcasse : entre deux, le plus proche, puis le plus petit numéro. Une seule sortie par groupe et par jour, comptée au départ et gardée même si le groupe s'endort. Un groupe dont le joueur a fait couler le sang ce jour-là ne sort pas (026, règle 24). Le groupe ne mange ni les siennes, ni une morte de sa propre espèce. La protection des trois premiers jours est un réglage que Tom peut retirer.
    - **Trois durées à garder accordées** : le repas visé (règle 10, 20 s), la menace (20 s), l'attente (45 s). Si le repas s'allonge, la menace s'allonge d'autant : sinon le joueur ne finit plus son repas devant un groupe plus fort. Qui change l'une prévient l'autre (`dir-jeu` le repas, `dir-monde` les deux autres). **Limite connue** : 20 s vaut pour une bouche ordinaire ; une bouche minuscule met 39 s et se fait charger avant la fin.
13. **Préalables, de la spec 026** : le geste de la gueule (T2), le pont de la morsure et la touche (T4, qui attend aussi P9), manger une carcasse (T5), la mort affichée dans les troupeaux (T6), les charognardes (T7).

## Règles : le corps qui bouge

14. **Un ressort amorti par-dessus la pose couchée, pas un moteur physique.** Sous la traction, l'os mordu et deux ou trois os voisins suivent la gueule, butent, respectent le sol, puis reviennent à la pose.
15. **L'ampleur suit le rapport des masses** : un petit mangeur fait à peine bouger une grosse bête ; un gros soulève une patte ou retourne une tête.
16. **La carcasse ne change pas de place**, et retrouvée plus tard elle a la même pose (spec 034, règle 9), avec ses bouchées.

## Règles : l'image

17. **Le creux se voit là où la règle l'a mis.** La peau s'enfonce (sommets déplacés dans le shader, d'après la position de repos), le fond est peint en chair humide, le bord est déchiré par un bruit, le poil autour est assombri. Pas de `discard` dans cette première marche. Couleur et normale du creux se calculent au pixel, depuis `CUSTOM0` brut ; les sommets ne font que la silhouette.
18. **Sous la chair, les os** : ceux de `bone_view.gd`, calculés à la première bouchée, percent le fond quand le creux les atteint.
19. **Avant de céder, la peau monte vers la gueule** (déplacement en cloche, plafonné à la moyenne de la demi-largeur et de la demi-longueur de l'empreinte ; à la demi-largeur seule, la bosse ne se voyait pas à 2 m), dans le sens où la lanière va partir, puis revient en ressort.
20. **Le morceau part avec la gueule** : un lambeau procédural, de la teinte de la chair et de la longueur de la lanière, tenu jusqu'à la déglutition. Quelques fragments sombres et courts à la rupture, une tache au sol qui grandit peu. **Aucun jet** : le cœur ne bat plus.
21. **Tout ce qui couvre la peau suit la même liste** : duvet, organes, niveaux de détail. Aucun poil ne flotte sur une plaie. Organes et crins : le script cache ceux dont la racine tombe dans un creux. Les voiles ne sont pas entamées.
21 bis. **Une carcasse vidée se lit vidée.** À la fin, 24 creux au plus, fondus et grossis jusqu'à leurs bornes et jusqu'à l'os, et entre eux des restes de peau : rongée, pas un squelette propre (la peau et les os restent en dernier). Entre les creux, la peau colle aux os, d'après la maigreur de chaque os (règle 4 quater). La règle donne aussi la part de chair qui reste, de 1000 à 0, pour ternir l'ensemble. À décider sur image avec `dir-creatures`.
22. **Seule une carcasse entamée porte cette variante de peau** ; une bête vivante ne paie rien.
23. **Coût** (texte de `dir-technique`) : ce que les bouchées ajoutent aux mêmes carcasses intactes, même vue, en « élevé » à 1080p, machine seule : au plus 1 ms avec quatre carcasses entre 5 et 15 m, 24 bouchées chacune ; au plus 1 ms avec une seule carcasse qui remplit l'écran, comme quand on la mange. Première bouchée de la partie, cache de shaders vide : aucune image plus longue de 8 ms que la plus longue des trois secondes d'avant (8 ms : provisoire).
24. **Trois consignes de coût.** Le shader ne parcourt que les bouchées présentes et sort tôt loin de toute plaie. Les os de la règle 18 se calculent dans un fil à part. Le changement de matière de la règle 22 compte toutes ses variantes (peau, duvet, ombre, niveaux de détail), et elles sont préchauffées dans `herd_warmth.gd` (lot `perf/chauffe`, qui entre donc avant le morceau F), pas dans `bake/warmup.gd`.

## Ce que cette spec change aux choix écrits

- **Décision 189** (« rien ne change : ni os, ni sang, ni mouches ») : remplacée par la décision 333. Les mouches restent écartées.
- **Spec 026, règle 26** (« pas de sang ») : devient « pas de jet ni de flaque ; chair humide et une tache ». « Carcasse entamée », hors périmètre des specs 026 et 034, y entre par celle-ci.
- **Spec 034, règle 7** (plus rien ne bouge) : devient « plus rien ne bouge, sauf si on tire dessus ». **Règle 10** : le point où manger peut être sur tout le corps.
- **Spec 026, règles 28, 32 et 33** : rythme des règles 7 à 10 pour tous, portée de la règle 12, faim rendue selon les grammes (règle 4 bis), donc une dernière bouchée plus petite nourrit moins ; les 20 s d'attente restent.
- **Sélection des idées, « Macabres »** : levée pour la chair entamée, pas pour les mouches.
- **`docs/son/morsure.md`** : déchirure admise sur une carcasse, jamais sur une bête vivante.

## Hors périmètre

Trou traversant, cage ouverte, viscères, membre détaché, carcasse traînée ou emportée, peau qui pend en étoffe, remaillage, décomposition, mouches, sauvegarde des bouchées. Morsure visible sur une bête **vivante** : plus tard, avec la même liste.

**Seconde marche, si la première se lit bien** : ventre et flancs ouverts par `discard` avec l'écorché et une cavité dessous ; lambeau tenu par quelques points ; ordre de consommation (ventre, cuisses, épaules ; peau et os laissés).

## Fichiers et agents

Aucun fichier n'est écrit par deux agents.

| Morceau | Direction, agent | Fichiers |
|---|---|---|
| E0. Banc d'image | `dir-creatures`, `render-dev` | banc isolé, hors du jeu |
| A. Règle : place, à-coups, liste, faim selon les grammes, `eat` vérifié | `dir-jeu`, `sim-dev`, après l'entrée de la 050 | `core_sim/src/hunt.rs`, `wild.rs`, `vitals.rs`, tests. `Hunt` garde à côté de `Carcass`, sans changer ce type : âge, grammes au départ, bouchées. La table entre par `Hunt`, pas par `Build` |
| B. Pont de la morsure et de la vie | `dir-jeu`, après A et la table de E | `godot_bridge/src/herds.rs`, `wild.rs` |
| C. Mordre et manger en jeu (joueur) | `dir-jeu`, `godot-dev`, après D1 | `open_life.gd`, `open_table.gd`, `open_jaws.gd` (neuf), `shore/controls.gd`, `ui/bindings.gd` |
| D1. La mort affichée, et ce que C demande (`bite()`, `bitten`, `nearest_ahead`, `carcass(id)`) | `dir-monde`, après B, la 048 et le lac | `godot/world/open_herds.gd`, `herd_stance.gd` |
| D2. Les mangeuses | `dir-monde`, après A | `core_sim/src/herds.rs`, `herds/mind.rs`, `herds/bodies.rs` |
| E. Table des corps et des bouches, point sur la peau, pose des os, ressort, lambeau | `dir-creatures`, `procgen-dev` | `creature_mesh/src/rig/carcass.rs` et un module neuf, `godot_bridge/src/carcass.rs`, `locomotion/carcass.gd`, `creature.gd`, `feeding.gd` |
| F. Plaie visible | `dir-creatures`, `render-dev` | `skin_body.gdshaderinc`, `skin_pixel.gdshaderinc`, `down.gdshader`, `living_skin.gd`, `organs.gd`, `organs_heritage.gd`, le shader de la variante, la tache au sol ; préchauffage dans `herd_warmth.gd`, avec `dir-technique` |
| G. Sons : prise, étirement, déchirure | `dir-son` | `bite_sound.gd`, `bite_voices.gd` |
| H. Coût, rondes | `dir-technique` | bancs et mesures |

Brouillons à reprendre, jamais compilés : `out/essaim/dir-jeu/betes/pont.md` (pont) et `out/essaim/dir-jeu/gueule/t2.patch` (geste de la gueule). `open_world.gd` ne se touche que par un correctif remis à `dir-technique`. `feeding.gd` sert aussi au broutage : E ne change que la sorte `&"chair"`.

## Ordre

1. **E0, avant tout le reste** : un banc d'une carcasse couchée (`lie_dead`) avec trois bouchées fixes, sur trois corps : gros flanc, patte fine, corps à poil ; deux ou trois bouches différentes sur le même flanc ; un petit mangeur sur un très gros corps. Image regardée et jugée. Si le creux se lit mal, le producteur tranche entre creuser plus fin et passer au `discard` avec l'écorché.
2. Le format de la bouchée et le signal « cédé » figés (A, E et F les lisent) : [l'annexe](054-annexe-format.md), figée le 1/01/2027.
3. De front : A puis B (règle et pont) ; E et F sur le banc ; G.
4. D1, puis C ; D2 quand A est entré.
5. La chaîne entière en jeu, puis la mesure.

## Preuves de fin

- Essais Rust : deux bouches différentes sur le même flanc laissent deux empreintes à leur taille, et un repas pèse un huitième du mangeur dans les deux cas ; grammes et chair s'épuisent ensemble, de la proie de 20 kg à la bête de 500 kg, sans prise refusée avant la fin ; une bouchée a une place bornée ; 24 au plus ; le creux ne dépasse ni l'épaisseur ni l'os ; à chaque bouchée, creux et maigreur font les grammes partis, à l'arrondi près, et tout os vidé est creusé ou amaigri jusqu'au bout ; aucune lanière ne sort du corps ; une carcasse vidée par plusieurs bouches, avec fusions, finit tous ses os à 1000, et aucune maigreur ne redescend en route ; les à-coups suivent la règle 8 ; un mangeur dérangé ne retire rien ; mêmes entrées, mêmes bouchées (déterminisme) ; `eat` refuse trop loin et mauvais régime ; 0,9 s à toute cadence d'images ; bouchées répétées au même endroit, qui creusent jusqu'à l'os ; le facteur de bouche a sa médiane entre 0,8 et 1,25, et un quart des bêtes au plus touchent une borne ; fusion à 24 ; la faim n'est pas comptée deux fois ; toute prise finit une seule fois.
- Banc E0 : trois corps, trois bouchées, image jugée (1/01 : méthode gardée par le producteur ; un creux rond se lit comme un emporte-pièce, d'où l'empreinte et la lanière) ; une carcasse vidée à côté de la même intacte, qui se lit vidée sans aide.
- En jeu, dans le monde ouvert (décision 291) : le joueur tue, mange, et le creux est sous sa gueule (écart mesuré, 3 cm ou 2 % de la hauteur de hanche au plus) ; une bête sauvage mange la même carcasse ; la carcasse bouge sous la traction et revient ; retrouvée après un tour, elle a ses bouchées.
- Film court, de côté et de près, envoyé à Tom ; le `juge` à côté.
- Coût mesuré contre la règle 23 ; celui d'une bête vivante n'a pas changé.
- Extraits des sons dans `out/studio/son/`.

## Choix provisoires, à valider par Tom en jeu

Le nombre d'à-coups (règle 8) et la durée d'un repas (règle 10) ; une grande gueule qui mange plus vite, jusqu'à quatre fois plus qu'une petite (règle 4 bis) ; 24 bouchées ; pas de vrai trou dans la première marche ; la sobriété du sang (règle 20) ; le ressort plutôt qu'un moteur physique.
