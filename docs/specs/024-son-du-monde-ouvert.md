# 024 : le son du monde ouvert

Écrite le 25/12/2026 par `dir-son`, sur demande du producteur. Suit la [spec 017](017-monde-ouvert.md) (monde) et la [spec 022](022-arbres-sur-le-ruban.md) (arbres). Son existant : [docs/son](../son/README.md).

## But

Le monde ouvert (`--world=open`) est muet. On doit entendre où l'on est : une forêt, un maquis, une taïga, une côte et une montagne ne sonnent pas pareil, les yeux fermés.

## Règles

1. **La carte dit ce qu'on entend.** Une fonction pure de `core_sim`, `planet::heard::around(map, at)`, en entiers, rend pour un point :
   - `biomes` : la part de chacun des douze biomes à la ronde (somme 1 000), sur 200 m environ, sans marche quand on franchit un bord de case ;
   - `sea_mm`, `sea_way` : distance au rivage le plus proche et son sens ; rien au-delà de 900 m ;
   - `river_mm`, `river_way`, `river_flow` : distance au tracé du cours d'eau (segments d'une case à la suivante) le plus fort à l'oreille, son sens et son débit ; rien au-delà de 300 m ; un lac est muet ;
   - `altitude_mm` et `ridge` : hauteur, et exposition au vent (0 au fond d'une vallée, 1 000 sur une crête).
   Elle passe le bord est-ouest du monde. Coût visé : moins de 50 µs.
2. **Pont** : `WorldGround.heard(x_mm, y_mm) -> Dictionary`, vide tant que la carte n'est pas prête. Godot l'appelle deux fois par seconde au plus et lisse entre deux.
3. **Vent dans les arbres : les vrais arbres.** La densité vient des plantes posées autour du joueur (`OpenWoods`, 40 m), pas du biome : une clairière est plus calme que le bois. Trois matières : aiguilles (souffle lisse et sourd), feuilles larges (froissement), feuilles dures et sèches du maquis (crépitement bas). Sans arbre, le vent nu : herbe, ou roche en altitude.
4. **Eau.** Mer : des vagues une à une, jamais une boucle reconnaissable, plus un grondement lointain ; de près, le ressac se détaille ; elle vient de son côté. Rivière : filet, ruisseau ou rivière selon le débit. **Le ruban ne dessine pas encore les rivières** : leur son est prêt et mesuré, mais tu par un seul réglage (`RIVERS_SHOWN`) jusqu'à ce qu'on les voie. Un bruit d'eau sans eau serait un défaut.
5. **Vie de fond par milieu** : une table dit, pour chaque biome, quels animaux d'ambiance et quels petits sons sont possibles, et leur fréquence. Désert, glace et haute montagne : presque rien. Les voix de la vraie faune viennent au lot 2.
6. **Pas** : le sol sous chaque patte (`trail.matter_at`), la masse et la vitesse d'impact ; la litière des bois et les cailloux secs du maquis s'ajoutent s'ils manquent. **Glissade** (`footing().sliding`) : frottement tenu, selon la matière et la vitesse, avec des pierres qui roulent ; il s'éteint en moins de 0,4 s.
7. **Goût** : sobre, peu de couches (quatre au plus au même instant hors du corps), du silence. Aigus plafonnés comme sur la rive (reproche de Tom : « très aigus et saturés »). Aucun enregistrement : tout est calculé.
8. **Le nœud de la rive est réutilisé** (`world_ambience`), jamais recopié. La rive doit sonner exactement comme avant.
9. Passer d'un milieu à l'autre : fondu de 3 à 8 s, sans coupure. Un recentrage ou un voyage ne fait ni clic ni pas fantôme.

## Lot 2 : les voix des troupeaux (25/12/2026)

Règles des bêtes : [troupeaux.md](../systemes/troupeaux.md). Synthèse : [voix-des-creatures.md](../son/voix-des-creatures.md), réutilisée, jamais recopiée.

10. **Une voix par espèce, tirée de la graine** : hauteur et résonance par la masse et la tête, source par le plan du corps, rudesse par le régime, accent et rythme par la graine de l'espèce, un petit écart par bête. Même graine, même voix.
11. **Quatre appels**, reconnaissables sans l'image et de la même espèce entre eux : contact (bref, doux, au calme, parfois une réponse), alerte, fuite (bref, haché, en course), menace (grave, tenue pendant l'annonce d'1,6 s). Une chasseuse qui chasse se tait jusqu'à la charge.
12. **Les postures décident**, rien d'autre : passage de la majorité du groupe à `Watch`, une alerte pour tout le groupe (au calme, une tête reste toujours levée : ce n'en est pas une) ; à `Flee`, une à trois bêtes ; à `Threaten` et `Charge`, celle qui menace, toujours entendue. Au calme, un contact par groupe toutes les 12 à 40 s, plus rare la nuit. Pas de cri au réveil d'un groupe.
13. **Rien de strident** (reproche de Tom) : fondamentale de l'alerte à 1 400 Hz au plus, moins de 5 % d'énergie au-dessus de 4 kHz pour tout appel, attaque de 8 ms au moins, crête sous -6 dBFS. L'urgence vient du rythme et de la rudesse, pas de l'aigu.
14. **Distance et côté** : plus faible, plus sourd et plus étalé au loin, inaudible vers 150 m (250 m pour la plus grosse) ; à gauche ou à droite selon la caméra. Quatre voix à la fois au plus, la menace d'abord.
15. La voix part de la bête, et la suit au recentrage. Un voyage fait taire tout le monde sans clic. Calcul sur un fil, jamais d'attente.
16. **Pas sur le sable** adoucis partout, rive comprise : moins de 8 % d'énergie au-dessus de 4 kHz (27 % avant), toujours distincts de l'herbe et de la terre.

Preuves : trois espèces réelles d'une même partie, de tailles très différentes (la plus petite, une moyenne, la plus grosse), quatre appels chacune, avec spectre et mesures ; une scène de 60 s d'un troupeau approché puis en fuite ; même graine, mêmes échantillons ; le jeu tourne avec les voix, sans erreur, quand `dir-jeu` a posé ses bêtes.

## Lot 3 : les pas des troupeaux (26/12/2026)

Les bêtes marchent et fuient en silence. Chaque squelette émet déjà ses vrais contacts (`rig.footfall`) ; personne ne les écoute pour le son. Aucune règle de jeu ne change.

17. **Un son par vrai contact**, jamais une boucle ni un rythme inventé : l'allure s'entend parce que les pattes se posent. Une bête cachée, en vol, à la nage, tout juste posée ou recalée par un voyage ne fait aucun pas ; une patte qui tressaute sur place non plus.
18. **La masse** : plus lourd, plus grave et plus fort, avec le coup sourd (`thud`) des gros corps, mêmes sons que le joueur. À distance et masse égales, une bête n'est jamais plus forte que lui.
19. **Le sol sous la patte** : `trail.matter_at` à l'endroit du contact, puis la même précision par le lieu que pour le joueur.
20. **L'allure** : un pas de marche est doux, un galop frappe plus fort, selon la vitesse du corps rapportée à sa vitesse de pointe.
21. **Distance et côté** : plus faible et plus sourd au loin, le grave porte plus loin que le frottement ; inaudible vers 50 m pour 30 kg, 120 m pour les plus grosses ; à gauche ou à droite selon la caméra. La place est celle du contact.
22. **Un grand troupeau ne couvre rien.** Nombre de voix borné, à part de celles du joueur : ses propres pas ne sautent jamais à cause des bêtes. Les contacts proches et lourds d'abord ; les autres se fondent en un roulement bref tiré de l'énergie réelle des contacts, éteint avec eux. Vingt bêtes au galop : au plus 6 dB de plus que quatre à la même distance, et les cris d'alerte et de fuite restent audibles, 6 dB au moins au-dessus des pas entre 300 et 3 000 Hz.
23. **Jamais mécanique** : pas deux fois de suite la même variante, hauteur et niveau tirés un peu différents à chaque pas.
24. **Goût** : mêmes plafonds d'aigus que les pas du joueur ; rien ne sature ; un troupeau au pas à 30 m se devine plus qu'il ne s'entend.
25. **Coût** : aucun nouveau calcul de son au chargement si les sons de pas existants suffisent ; pas de recherche dans toutes les bêtes à chaque contact ; aucun nœud créé par pas (lecteurs réutilisés).

Hors périmètre : la rive, la voix, l'eau (éclaboussures), le film de présentation (décision du producteur : la fuite y reste sans pas), toute mesure d'images par seconde.

Preuves : mesures hors ligne de chaque règle chiffrée (18, 21, 22, 24) ; une minute de vrai troupeau sans affichage, contacts émis et pas joués comptés, aucun pas fantôme au voyage ni au recentrage ; `headless-check` PASS ; un extrait pour Tom (`out/studio/son/`) : une grosse bête seule, un troupeau au pas, une fuite qui passe de gauche à droite, sur l'herbe puis dans la litière. **Personne n'écoute avant Tom.**

## Partage

- `dir-son` : `core_sim::planet::heard`, `godot/audio/**`, la densité dans `open_woods.gd`.
- `dir-technique` relit et commite : le pont et le branchement (`open_world.gd`), remis en patchs. Le branchement tient en quelques lignes : créer le nœud, l'appeler une fois par image, lui dire recentrage et voyage.

## Hors périmètre

Musique. Sons d'effort et de repas. Dessin des rivières. Mesure du coût en images par seconde (décision 119) ; on évite seulement ce qui serait lourd par construction.

## Preuves de fin

- Tests de `heard` : même graine, mêmes nombres ; somme des parts ; bord du monde ; distance juste à la côte et à une rivière connues ; aucune marche en avançant de 1 m.
- Un extrait par milieu (forêt tempérée, taïga, maquis, côte, montagne, plus prairie et désert), rendu hors ligne à une vraie place de la graine 1, avec niveau mesuré (LUFS, crête), part d'aigus et spectrogramme. Deux milieux quelconques se distinguent par leur spectre : écart mesuré et écrit.
- Un extrait de marche qui traverse une lisière, un de pas sur chaque sol, un de glissade.
- Vingt minutes simulées sans clic, sans saturation, sans son bloqué.
- Le jeu tourne : `--ribbon=walk` PASS avec le son, aucune erreur ; `shore-check.sh` PASS.
- **Personne n'écoute** : ces preuves disent que le son est propre et distinct, pas qu'il est beau. Tom tranche à l'oreille.
