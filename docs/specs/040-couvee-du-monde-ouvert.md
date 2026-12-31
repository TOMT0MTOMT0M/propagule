# Spec 040 : la couvée du monde ouvert

**Statut (27/12/2026) :** proposée par `dir-jeu`, rien de codé. Première vague de [gameplay-complet.md](../propositions/gameplay-complet.md), ligne 3. Remplace, ici, l'écran de portée de la rive (specs [008](008-creature-jouable.md) et [010](010-assemblage.md)). **[P]** : chiffre provisoire, à régler en jouant. Règles 20 à 44 : le tirage de la décision 221 ; les pièces sont dans [pieces-et-traits.md](pieces-et-traits.md).

## But

On s'endort au gîte, on se réveille avec trois petits, on marche jusqu'à celui que l'on devient. Le corps du joueur change enfin après La Trame, dès la première nuit (vers 7 min), sans écran ni chiffre. Parfois, l'un des petits porte ce qu'aucun n'avait porté. **Jalon :** phase créature (5).

## Règles

**Ce qui prépare une portée**
1. **La première est assurée** : prête au premier crépuscule, elle le reste jusqu'à la première nuit dormie au gîte, quoi qu'on ait mangé, même après une mort.
2. **Les suivantes** : prêtes au crépuscule du lendemain d'une naissance, donc une tous les deux jours au plus. Dormir ailleurs ne perd rien.
3. Une portée prête naît à l'aube si l'on dort **au gîte** à cet instant et si, en se couchant, la faim est à 60 % au moins [P]. Sinon elle attend. Portée prête et faim sous 60 % : la jauge de faim reste affichée, le refus se lit avant de se coucher.
4. Ce qu'on a fait décide **ce que** portent les petits, jamais **s'il** y en a : course, nage, bonds et vol comptés depuis la dernière naissance, avec les poids de la rive, figés au crépuscule où la portée est prête.
5. Les petits viennent de la règle des formes de `dir-creatures` : `litter(corps, vécu, graine)` tant qu'il n'y a pas de pièces, puis son appel à pièces (« Interface »). Graine : la partie, le joueur, le numéro de la portée, jamais l'heure. Recharger rend les mêmes petits.

**Ce qu'on voit avant**
6. Le ventre s'arrondit selon l'avancement (0 à 1) donné par Rust ; rien avant la moitié, plein quand la portée est prête (`dir-creatures/portees/VENTRE.md`). Aucun malus. Tant qu'il n'existe pas, une phrase au crépuscule : « Ton ventre est lourd. Dors au gîte cette nuit. »

**La scène de l'aube**
7. On entend les petits dans le noir, 5 à 8 s avant l'aube. À l'aube, on a la main tout de suite, dans le corps de la mère. Ils sortent un par un (0,8 à 1,5 s d'écart) et se tiennent à 4,2 m devant l'entrée, à la moitié de leur taille adulte, la robe de la mère sur le dos, sauf celui qui a tiré une robe. **Le petit fidèle** : quand la lignée n'a plus trois formes vraiment différentes à offrir, tard, le troisième garde la forme de sa mère, sans gain ni perte, dans une nuance voisine de sa robe. Ce n'est jamais une robe rare, et l'écran le dit d'un mot : « Comme toi ». Au bout de ses formes, un petit gagne 5 % au moins, au lieu de 10. Une perte se dit en trois mots au plus (« Saute moins haut »), sous 2,5 % l'écran se tait.
8. Ni carte, ni chiffre, ni nom avant le choix. Celui qu'on regarde à moins de 6 m [P] répond et se tourne vers nous. À 2,5 m au plus [P], l'invite « E X Devenir celui-ci » paraît : un appui, pas de maintien.
9. **Devenir est un verbe** : `become(qui, rang)`, envoyé une fois. Rust vérifie que la portée attend, que ce petit est prêt et que ce joueur est à portée ; il rend la recette, ou refuse.
10. On ferme les yeux 0,8 s [P], on les rouvre à la place du petit, dans son corps adulte. Une phrase dit alors la différence, une fois (« Longues pattes : tu cours plus vite. »).
11. La mère et les deux autres restent au gîte, assis, et répondent une dernière fois : les deux petits d'abord, plus loin et plus bas, puis la mère. Hors de vue et à plus de 60 m [P], ils s'en vont et ne reviennent pas. Ce sont des images : ni proies, ni gardés.

**Partir sans choisir**
12. À 20 m, les petits appellent. À 40 m [P], ou au crépuscule, ils partent. On garde son corps, sans blâme ; la suivante suit la règle 2.

**Ce que garde la vie**
13. **Gardés** : premier corps (`born`, jamais réécrit), jour et heure, place, gîte, confiance des espèces, allure choisie, résistance acquise, réserve et garantie, robe (celle du petit s'il en a tiré une). Faim et soif : celles de la mère, à moitié au moins. **Restent à la mère** : plaie, boiterie, maladie. Le nouveau corps a 30 s de répit.
14. Les espèces ne changent ni de taille ni d'écart : elles restent réglées sur le premier corps. Seule la carrure que les coups rencontrent suit le nouveau corps.

**Quand ça tourne mal**
15. **Une bête attaque.** Tant que la portée attend, 15 m autour du gîte [P] valent le gîte : une chasseuse renonce, une territoriale menace au plus, et l'on n'y mord pas. Les petits se tapissent et se taisent tant qu'elle menace. Ils ne sont jamais des cibles.
16. **On quitte au milieu.** La vie garde « portée en attente », sa graine et le vécu figé : au retour, mêmes petits, mêmes places, même heure. Le choix, le corps et la fin de la portée s'écrivent **dans la même écriture**, tout de suite : une coupure rend la scène d'avant ou le nouveau corps, jamais un mélange. Écriture refusée : le message existant paraît, on réessaie.
17. **Un corps ne se bâtit pas.** Les corps poussent dès le crépuscule, sur un fil. Un petit en retard sort quand il est prêt, 30 s après l'aube au plus [P] ; ensuite il manque, et les autres suffisent. Aucun prêt : pas de scène, la journée commence, la portée reste prête. On ne montre jamais une copie de la mère.
18. **Mourir** avant la naissance ou pendant l'attente perd la portée, sauf la première (règle 1) ; la suivante se compte depuis le réveil. La réserve et la garantie ne bougent pas.

**Sauvegarde**
19. Côté **vie**, jamais côté monde : corps, numéro de portée, jour de la dernière naissance, vécu, portée en attente, réserve et garantie (règle 41). L'heure et le jour se lisent dans le pays (E7-1h). La version monte ; une partie d'une version passée laisse place à une vie neuve, sans message (décision 214).

## La réserve

20. **Chaque lignée a la sienne** : la liste des pièces que ses petits peuvent tirer, en trois raretés. Les neuf natures de la règle 5 (longues pattes, palmures…) n'y sont pas : toujours disponibles, elles assurent qu'une portée ait des petits différents même réserve vide.
21. **Au départ** [P] : six communes et deux rares du pays de naissance, dont une rare de peau ou de voix, plus deux pièces de la Strate au plus (règle 42). Aucune exceptionnelle : elles se gagnent.
22. **Ce qui y fait entrer une pièce** [P] :

| Acte | Compte | Ce qui entre |
|---|---|---|
| Manger une espèce | 3 repas en 2 jours différents au moins ; une carcasse ou un nid ne compte qu'une fois | un trait visible de cette espèce |
| Vivre près d'elle (seule voie d'un mangeur de plantes) | 3 jours différents, à moins de 12 m pendant 3 s, sans la faire fuir | le même trait |
| Chasser | la première bête tuée d'une espèce (attend la chasse, 026) | son arme : cornes, crocs, piquants |
| Explorer | 10 min cumulées dans un milieu | la pièce de ce milieu |
| Exploit | l'acte écrit en face de la pièce, une fois | cette pièce |

23. Une pièce entre avec un poids de 1. Refaire l'acte ajoute 1, jusqu'à 4. Une phrase dit l'acte, jamais la pièce ni un compte (« Ta lignée gardera quelque chose des cornus. »). Ces comptes vivent dans la vie, pas dans le bestiaire, qui n'influence aucune règle (035, règle 18).
24. **Jamais à sec.** Il reste toujours une rare de peau ou de voix à découvrir, car elle tient sur tout corps : sinon le milieu où l'on dort en ajoute une. Quand le catalogue n'en a plus, la garantie ne vaut que si une rare de corps à découvrir tient sur ce corps ; quand tout est découvert, elle s'arrête.

## Le tirage

25. **Quand et comment.** Au crépuscule où la portée est prête, en Rust, en entiers, avec `SplitMix64` et la graine de la règle 5 mêlée à une constante propre au tirage. Réserve et poids sont figés avec le vécu. Recharger ne retire pas. Mourir non plus : le numéro de portée n'avance qu'à une naissance.
26. **Un petit porte une nature, et zéro ou une pièce.** Une seule : la différence se lit d'un coup d'œil. Sur 1 000 [P] : rien 450, commune 400, rare 120, exceptionnelle 30.

| Pour une portée de trois | |
|---|---|
| au moins une rare ou mieux | 39 % ; 42 % avec la garantie |
| deux | 6 % |
| une exceptionnelle | 9 %, soit une toutes les onze portées environ |
| attente moyenne d'une rare, garantie comprise | 2,4 portées, soit 33 à 47 min |

27. **Les actes disent laquelle, jamais combien.** Dans une rareté, la chance d'une pièce est son poids sur la somme des poids. Trois rares de poids 1, 1 et 4 : la troisième sort deux fois sur trois. Les chances des raretés ne bougent pas, donc répéter un acte ne rapporte pas plus de rares : rien à moudre.
28. **Seules concourent** les pièces que ce corps ne porte pas et peut porter, et dont l'effet joue (règle 35). Une rareté vide donne sa part à celle du dessous ; plus de commune : rien, le petit garde sa nature.
29. **Toujours un choix.** Jamais deux fois la même pièce dans une portée, deux rares ou mieux au plus : au moins un petit reste sans rare, donc moins cher à nourrir. Le tirage ne change jamais le nombre de petits.
30. **Une pièce par place** : tête, gorge, dos, flancs, pieds, queue, peau, voix. La nouvelle remplace l'ancienne ; c'est aussi la façon de s'en défaire. Les pièces d'un corps ajoutent 25 % de faim au plus [P] ; au-delà, seul un remplacement moins cher peut sortir.

## La garantie

31. La vie compte les portées nées sans rare ni mieux. À 4, la suivante en porte une à coup sûr, sur un petit désigné par le même tirage. Le compte part de 2 [P] : la première rare vient à la troisième portée au plus tard.
32. **Ce qui compte, c'est la portée née**, celle dont les petits sont sortis, qu'on ait choisi ou non.
    - *Quittée sans choisir* : elle compte. Sinon, garder son corps reculerait la prochaine rare, et partir deviendrait une faute (règle 12).
    - *Perdue à la mort, ou corps non bâtis* : rien ne bouge. On n'a rien vu, on ne perd ni ne gagne.
    - *Le petit rare n'a pas pu sortir* : le compte reste à 4, la promesse attend. Son corps est bâti le premier.
33. **Découverte veut dire vue à l'aube**, pas choisie. Une rare vue ne revient donc pas en rare tant qu'il en reste. Mais une rare laissée passe **parmi les communes de cette lignée**, poids 3 [P], sans révélation : une chance sur trois environ par portée. On ne regrette pas un choix, et la prochaine révélation est toujours une nouveauté.

## Le prix

34. En plus de ce que coûte sa masse, une pièce ajoute de la faim par `upkeep` [P] : commune 0 à 3 %, rare 6 à 12 %, exceptionnelle 12 à 18 %. **Une robe ou une voix ne coûte rien et ne donne rien** : elle est rare, c'est tout.
35. **Pas de prix sans effet.** Une pièce de corps dont l'effet ne joue pas dans le monde ouvert n'entre pas au tirage.
36. **Vérifié par des robots**, pour chaque pièce de corps [P] : 200 vies de 30 min, mêmes graines, avec et sans. Survie totale de 90 à 110 % de celle du corps nu ; au moins 5 % de mieux dans un milieu, au moins 5 % de moins dans un autre. Une pièce gagnante partout est trop forte, perdante partout est un piège : les deux sont refusées.
37. **Senti sans chiffre.** À l'aube, le petit coûteux tète ou broute pendant que les autres nous regardent. Après le choix, la phrase de la règle 10 dit les deux côtés (« Queue grasse : tu tiens plus longtemps sans manger. Tu cours moins vite. »). Ensuite la jauge parle.

## La révélation

38. **Le petit rare sort le dernier.** Les autres se taisent 0,6 s, il s'arrête au seuil et sa pièce se montre d'elle-même : la voile se dresse, les oreilles s'orientent, la gorge gonfle. Il crie avec sa voix. 2,5 s [P] ; exceptionnelle : 4 s, et c'est lui qui vient sentir sa mère, à une longueur de tête, sans la gêner. La mère, c'est nous : son corps ne bouge jamais tout seul, sa tête seule se tourne vers le petit si l'on ne touche à rien. Le joueur garde la main et la caméra.
39. **La rareté se voit et s'entend, une fois, au moment où il se révèle** (décision 221). Le premier rayon du jour passe sur le petit pendant son geste [P] : **rare**, un rai doré qui glisse de la tête à la queue en 0,8 s ; **exceptionnelle**, un rai rose et violet, plus large, en 1,6 s, et la poussière de l'air qui s'allume autour de lui. À chaque rareté son motif, court, le même à chaque portée : on apprend à le reconnaître les yeux fermés. Une commune n'a ni rai ni motif. C'est de la lumière sur un animal, posée par le soleil de l'aube ; s'il est caché (pluie, nuages), elle paraît quand même. La teinte se distingue aussi par sa durée et sa largeur, pour qui ne voit pas les couleurs, et respecte le réglage des éclairs. **Une fois par petit** : la portée en attente note que sa rareté a été montrée ; revenir du menu ne la rejoue pas.
    **Appel du son** (`dir-son`) : `reveal(i, place, rang, piece)`, 0,6 s **avant** le rai, quand les frères se taisent ; le son compte ce délai lui-même. `piece` dit le bruit du corps, et c'est le jeu qui le sait : `toile` (voile, grandes oreilles), `gorge`, `corne` (cornes, cuirasse), `chair` (branchies, queue grasse), vide pour une robe ou une voix.
39 bis. **Rien ne conseille.** Aucun texte, aucun nom, aucun chiffre, aucun mot sur la rareté, aucune flèche. Le rai et le motif ne reviennent pas quand on regarde ce petit ensuite, et l'invite est la même pour les trois. Rare veut dire surprenant, jamais meilleur (règle 36). Si l'on regarde ailleurs, le petit attend d'être vu à moins de 12 m, 20 s au plus [P], et appelle une fois.
40. **Le choix reste libre.** Les trois ont leur geste quand on les regarde (règle 8), une commune montre aussi sa pièce. Aucune place à part, aucune invite différente. Deux rares : l'une après l'autre, 1 s entre elles, l'exceptionnelle en second. Revenir après avoir quitté : le geste est rejoué, rien n'est recompté.

## Sauvegarde, Strate, jeu entre amis

41. **La vie** garde : pièces de la réserve (clé, poids, vue ou non), pièces portées, compte de garantie, repas et approches par espèce, tirage figé. Au plus 64 pièces. La sortie des petits (compte, pièces vues) s'écrit une fois, à l'aube, avant la première révélation.
42. **La Strate** garde une ligne `piece <clé>` par pièce vue, dans `user://strate.cfg`, écrite après la vie et refaite depuis elle si l'écriture a manqué. Au départ d'une autre partie, La Trame propose d'en mettre **deux au plus** [P] dans la réserve, jamais sur le corps, déjà connues donc parmi les communes : plus de choix, ni puissance ni avance. Rien d'autre ne passe.
43. **Entre amis** : chacun sa lignée, sa réserve, sa garantie, sa graine, sa Strate. On voit les petits d'un ami et leur révélation, lui seul peut les devenir. Une carcasse partagée compte pour chacun de ceux qui en mangent. Ni don ni échange. Une **visite** n'écrit rien (038, règle 22), donc ni pièce ni compte : à dire avant d'entrer.
44. **Garde-fous.** Jamais d'achat. Ni compte à rebours, ni horloge réelle, ni récompense du jour, ni rappel hors du jeu. Une portée prête attend sans limite. Chances et compte de garantie ne s'affichent pas en jeu ; ils sont écrits en clair dans la page publique du système.

## Interface demandée à `dir-creatures`

`litter_with(corps, vécu, graine, souhaits)` ; `souhaits` : pour chaque rang, une liste ordonnée de 0 à 4 clés de pièces [P], la voulue d'abord, puis des remplaçantes **de la même rareté**, puis une commune. `core_sim` tire les listes, le pont les passe.

- **Rend**, par petit : recette, nature, gain, perte, parts visibles (comme aujourd'hui), plus la pièce portée ou rien, sa place, et les pièces refusées avec leur raison.
- **Conditions déjà acceptées** : 65 à 115 % du poids de la mère, trois petits distincts, jamais trois plus légers. S'y ajoutent : la pièce compte dans le poids et la perte ; une pièce de corps se voit à 15 m [P] ; listes vides, résultat identique à `litter` au bit près.
- **Une pièce ne tient pas** : on essaie la suivante, puis la nature seule. La refusée n'est ni montrée, ni découverte, ni retirée. Si la garantie était due, `core_sim` a mis en dernier la rare de peau ou de voix de la règle 24 à la place de la commune.
- **Et** : `traits_of(espèce)`, les pièces qu'une espèce porte visiblement, trois au plus, la plus visible d'abord ; `fits(corps, pièce)`, réponse rapide pour la règle 28.

## Ce que la décision 221 abîme ou contredit

| Point | Problème | Proposition écrite ici |
|---|---|---|
| 6, le bestiaire montre la collection | 035 : il ne donne rien, ne compte rien, et n'est pas une couche de la Strate | la collection va dans la Strate (couches « Organes » et « Parures »), en silhouettes ; le bestiaire garde les espèces |
| 3, un moment pour la rare | il peut désigner le « bon » petit et vider le choix (décision 216) | tranché par le producteur (27/12) : la rareté a sa teinte et son motif, une fois ; rien ne conseille, et une rare laissée revient (33, 38 à 40) |
| 2, une rare est plus chère à nourrir | faux pour une robe ou un cri ; une cuirasse coûte déjà sans protéger | ni prix ni gain pour peau et voix ; pas de prix sans effet (34, 35) |
| 4, la garantie | impossible si la réserve n'a plus de rare, ou si aucune ne tient | une rare de peau ou de voix toujours là (24) |
| 3, manger une espèce | un mangeur de plantes n'en mange aucune | vivre près d'elle (22) |
| [progression.md](../propositions/progression.md) | « rien ne se tire au sort » y est encore écrit | à amender en citant 221 |

## Hors périmètre

La règle des formes et les natures invisibles ; la fabrication des pièces ; tout affichage de chances ; partenaire ; petits qui suivent ou vivent au pays ; retouche au choix ; « les laisser partir » comme fin (troisième vague) ; niveaux qui montent (018, règle 21) ; dormir dehors, gîtes multiples et règle de la mort (026, règles 12 à 15) ; tout réseau.

## Lots d'une heure

`dir-jeu` pose la ligne de `lib.rs`. Attendent : E7-1h, les formes corrigées de `dir-creatures`, puis la planche « après » acceptée.

| Lot | Contenu | Fichiers | Agent |
|---|---|---|---|
| C1 | La règle seule : 1 à 4, 9, 12, 15, 18 | `core_sim/src/brood.rs`, `core_sim/tests/brood.rs` (neufs) | `sim-dev` |
| C2 | Dans la vie : vécu compté, abri, mort, sauvegarde (13, 16, 19) | `core_sim/src/wild.rs`, `wild/save.rs`, `tests/wild.rs` | `sim-dev`, après C1 |
| C3 | Pont : portée, `become`, avancement ; carrure du joueur (5, 14) | `godot_bridge/src/wild.rs`, `herds.rs` | `sim-dev`, après C2 |
| C4 | La scène, sur une fausse règle (7, 8, 10, 11, 17) | `godot/world/open_brood.gd`, `open_brood_proof.gd` (neufs) | `godot-dev`, avec C1 |
| C5 | Branchement, son, invite, écriture ; page `docs/systemes/couvee.md` | `open_life.gd`, `open_herds.gd` ; `open_world.gd` par correctif à `dir-technique` | `godot-dev`, après C3 et C4 |
| C6 | Le ventre (6) | `skin.gdshader`, `living_skin.gd` | `dir-creatures`, à part |

**La couvée sort d'abord sans pièces** (C1 à C6), et Tom la joue. Le tirage vient ensuite, quand les dix premières pièces existent.

| Lot | Contenu | Fichiers | Agent |
|---|---|---|---|
| T1 | Catalogue (clé, rareté, place, faim, acte), réserve, tirage, garantie : 20, 21, 23 à 33 | `core_sim/src/pieces.rs`, `reserve.rs`, `tests/reserve.rs` (neufs) | `sim-dev`, dès maintenant possible |
| T2 | Les actes comptés, la faim des pièces, la sauvegarde (22, 34, 41) | `core_sim/src/wild.rs`, `wild/save.rs`, `tests/wild.rs` | `sim-dev`, après C2 et T1 |
| T3 | `litter_with`, `traits_of`, `fits`, puis une pièce par lot | `creature_mesh` | `dir-creatures` |
| T4 | Pont : listes, pièce de chaque petit | `godot_bridge/src/wild.rs`, `herds.rs` | `sim-dev`, après C3, T2, T3 |
| T5 | La révélation (37 à 40), sur une fausse règle | `open_brood.gd`, `open_brood_proof.gd` | `godot-dev`, après C4 |
| T6 | La Strate : pièces vues, silhouettes, deux pièces au départ (42) | `profile.gd`, `progress.gd`, `catalog.gd`, `godot/ui/strate/screen.gd`, un panneau de La Trame | `hud-dev` |
| T7 | Le banc des robots (36) | `core_sim/examples/piece_lives.rs` (neuf) | `sim-dev`, après T2 |

**Lu dans le code, à corriger en chemin** : `core_sim` ne dépend pas de `creature_mesh`, donc la portée se calcule dans le pont. `wear()` rouvre la vie sans `upkeep` : un changement de corps oublierait la faim de la lignée (l'allure choisie y est depuis le 01/01). `HerdSim` lit la carrure sur le corps de naissance. **Supposé** : un corps réduit de moitié sait marcher ; sinon les petits sont déjà à leur place quand le jour se lève.

## Preuves de fin

- **Barreau 0** : chaque règle de C1 et C2. Robot, 50 parties : première naissance avant 8 min s'il dort au gîte dès le crépuscule. Sauver et relire avant, pendant et après le choix. Écriture coupée : ancien état entier.
- **Barreau 2** : `BROOD: PASS` sans fenêtre. Dormir, trois petits, devenir le deuxième, quitter, revenir dans ce corps ; quitter pendant l'attente ; partir à 40 m ; un corps qui échoue, puis trois ; une territoriale à 10 m.
- **Barreau 5** : la portée des quatre familles à l'aube, depuis la caméra du joueur ; le petit regardé ; l'après-choix avec la mère ; le ventre au crépuscule. Au `juge`, sans texte : « lequel est différent, et en quoi ? » Une suite d'images du choix.
- **Tirage, barreau 0** : 100 000 portées aux chances de la règle 26, garantie coupée, à 0,5 point près ; jamais plus de quatre portées nées sans rare ; aucune rare révélée deux fois tant qu'il en reste ; jamais trois rares ni deux pièces égales ; réserve vide : trois petits quand même ; mourir ou recharger rend le même tirage à réserve égale ; aucune rareté plus fréquente après 100 repas. Banc des robots pour chaque pièce de corps.
- **Révélation, barreaux 2 et 5** : petit rare vu, non vu puis vu, deux rares, quitter en plein geste. Au `juge`, suite d'images sans texte : « lequel t'a surpris ? », puis « lequel prendrais-tu, et pourquoi ? » Si tous répondent le même aux deux, la révélation est trop forte.
- **Ronde**, puis trois `reviewer` (sauvegarde). Son : personne n'a encore écouté, extrait à Tom.

## Ce qui dépend de Tom

| Question | Pris en attendant |
|---|---|
| Choix 1 : mourir coûte-t-il les petits à naître ? | oui (règle 18) ; si non, elle se réduit à « mourir ne change rien à la portée » |
| Choix 2 : des petits toutes les vingt minutes ? | oui, 14 à 20 min selon qu'on dort au gîte (règle 2, un seul nombre) |
| Une rare vue et laissée : perdue, ou elle revient ? | elle revient, comme une commune (règle 33) |
| Combien de temps entre deux rares ? | 33 à 47 min en moyenne (règle 26, deux nombres) |
| Devenir le petit déjà adulte, les yeux fermés ? | oui ; le voir grandir viendra si Tom le demande |
