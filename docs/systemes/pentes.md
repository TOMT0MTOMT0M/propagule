# Pentes : ce qu'une créature peut gravir

Décisions 117 et 118. La même règle vaut pour notre créature et pour la faune. Code : `crates/core_sim/src/slope/` (`mod.rs` la barrière, `pace.rs` l'élan, `path.rs` les chemins).

**État : branchée dans le ruban** (`--world=open`), pour notre créature, par `CreatureBody.walk_on`. Elle ne l'est ni sur la rive, ni pour les corps de la faune. Les troupeaux du monde ouvert lisent seulement ses seuils pour choisir leur chemin : ils évitent un versant trop raide (`core_sim/src/herds/way.rs`), sans être arrêtés ni glisser.

## La règle

| Pente du terrain | À la montée | À la descente |
|---|---|---|
| jusqu'à 30° | aucune barrière ; l'élan baisse peu à peu (voir plus bas) | on prend de la vitesse |
| de 30 à 40° | de plus en plus lente, et coûte beaucoup de souffle | trop vite, on trébuche |
| plus de 40° | impossible ; le corps glisse vers le bas | possible, mais la glissade emporte et le choc en bas peut blesser |

- La pente est celle du terrain, mesurée à l'échelle du corps, et non celle du trajet : monter en biais ou en zigzag ne contourne rien.
- **Sur un versant trop raide, on ne tient que sur un vrai replat** : un carré d'une patte et demie de côté, sous le corps. Il porte tout à fait jusqu'à 30°, plus du tout à 35°. Un ressaut plus petit, ou plus penché, ne retient pas le corps : il glisse avec le versant, lu à trois pattes de distance.
- On tient toujours au pied d'une paroi, au bord d'un aplomb, au fond d'un sillon et sur un rebord assez large.
- Un saut ne donne pas d'appui sur une paroi. Sauter sur un rebord où l'on tient debout reste possible.
- La nage et le vol ne sont pas concernés ; une berge raide ne se monte pas depuis l'eau.
- Les seuils sont provisoires, dans une seule table, `TUNING`, en tête de `mod.rs`. La recherche [reliefs-raides.md](../references/reliefs-raides.md) confirme 30 et 40°.

## L'élan

Il suit la pente dans le sens du déplacement : longer un versant à flanc coûte comme le plat. Mesuré sur un corps d'essai (80 kg, 3 kW, 10 m/s de pointe), l'élan seul :

| Pente | Vitesse / plat | 90 % de la vitesse (s) | Arrêt lâché (m) | Arrêt freiné (m) | Surcroît d'effort | Chute à fond |
|---|---|---|---|---|---|---|
| −35° | 1,30 | 1,2 | 61,9 | 23,6 | 0 | après 3,3 s |
| −25° | 1,30 | 1,3 | 44,9 | 19,3 | 0 | non |
| −15° | 1,25 | 1,4 | 32,5 | 15,1 | 0 | non |
| 0° | 1,00 | 1,5 | 14,9 | 7,8 | 0 | non |
| 15° | 0,73 | 1,4 | 4,4 | 3,0 | 0,92 | non |
| 25° | 0,52 | 1,4 | 1,7 | 1,3 | 1,98 | non |
| 30° | 0,40 | 1,4 | 0,9 | 0,7 | 2,60 | non |
| 35° | 0,25 | 1,4 | 0,3 | 0,3 | 3,27 | non |
| 40° | 0 | – | 0 | 0 | 4,00 | non |

Les arrêts partent de la vitesse tenue sur cette pente. Le surcroît d'effort multiplie le coût de course par 1 + effort, sur la jauge de souffle qui existe déjà.

- La barrière s'y ajoute. Elle garde 1 jusqu'à 30°, 0,97 à 33°, 0,87 à 35°, 0,49 à 38° et 0 à 40° : à 35°, on tient donc environ 0,22 fois la vitesse du plat.
- Au-delà de 40°, la glissade atteint en deux secondes 1,6 m/s à 45°, 2,9 à 50° et 4,4 à 60°.
- La masse compte au démarrage et au freinage : à puissance égale, un corps deux fois plus lourd met plus de temps à atteindre sa vitesse et s'arrête plus loin.
- Commande lâchée, le corps garde son élan et finit toujours par s'arrêter. Freiner exprès est environ deux fois plus court.
- Chute, sans hasard : trop vite dans une descente raide, l'instabilité monte ; pleine, le corps trébuche. Ralentir la fait redescendre.

## Les épreuves

Corps d'essai dans `crates/core_sim/tests/slope.rs`, patte de 0,5 m, à 60, 30 et 10 pas par seconde. « Avant » est la règle du commit `538816a`.

| Épreuve | Avant | Après |
|---|---|---|
| Immobile sur 44° bosselé (6 s) | tient par endroits | glisse partout de plus de 1 m |
| Marche dans un versant de 55° | – | 0,5 patte : glisse ; 3 pattes : tient |
| Versant bosselé de 43 à 55°, à pied (25 s) | 2 pattes au plus | pareil |
| Le même, en sautant, 43 et 45° | jusqu'à 80 pattes de haut | 4 pattes, et 7 sur de grosses bosses à contre-pente |
| Le même, en sautant, 50 et 55° | jusqu'à 6,5 pattes | 2,5 pattes |
| Élan à fond dans 45, 50 et 60° | moins d'une patte, puis redescend | pareil |
| Saut contre une paroi, de face, en biais, en boucle | aucun gain | pareil |
| Descente de 36 et 39° | à fond il trébuche, à 2,5 m/s il passe | pareil |
| Descente de 45 et 55° | glisse, choc en bas, s'arrête sur le plat | pareil |
| Entrée dans l'eau, sortie sur berge de 20, 50 et 70° | sort à 20°, pas au-delà | pareil |
| Quai vertical, à la nage | porté d'un coup en haut (+3 m) | arrêté (le pont dit `Medium::Afloat`) |

Les hauteurs du versant bosselé sont les plus grandes mesurées à 60 et 30 pas par seconde. À 10, elles vont jusqu'à 10 pattes, mais le pont découpe ses pas à 1/30 s.

**De vraies terrasses restent un chemin.** Avec des contremarches de 2 à 3 pattes qui se sautent, il faut des replats de 2,5 pattes de large. À 2 pattes on ne passe plus ; avant, 1,5 patte suffisait.

Mesures : `cargo test --release -p core_sim --test slope sweep -- --ignored --nocapture` (15 s), et `terraces` de même.

## Ce que la pose en montre

- Glissade : le corps dérape, couché sur le versant, pattes étalées ([creatures-pose-rust.md](creatures-pose-rust.md), « Glissade »).
- Trébuchement (`wobble`) : rien ne le montre encore.

## La faune

`Field::clear` dit si la ligne droite est libre, `Field::route` cherche un chemin sur une grille de 64 × 64 cases au plus. Aucun pas ne dépasse 40°, à la montée comme à la descente, et un but hors d'atteinte donne la case atteignable la plus proche. `first_block` contrôle un chemin sans corps, avec une mesure sur 1,5 m : c'est la fonction de `dir-monde` pour ses liaisons garanties.

Les chemins suivent la règle du replat, un peu plus prudents que le corps. Sur 138 lignes acceptées en terrain bosselé, le corps n'est jamais emporté (10 fois avant) ; il s'arrête 8 fois, en biais sur des bosses proches de 40°.

## Limites connues

- Essayée dans le ruban par `dir-technique` (`--ribbon=walk`, `02b0b5d`, quatre épreuves PASS) : arrêt au pied d'un versant de 52°, glissade de 6,3 m en 3 s sur 54°, plat inchangé ; 13 µs par pas au lieu de 10. Ressaut rejoué le 25/12 sur la planète générée (cinquième épreuve, `bump`) : posé à 40° au milieu d'un versant plus raide, le corps glisse de 8,8 m en 5,1 s et s'arrête sur 31°, sans remonter. Le ressaut exact à 43,7° de l'ancienne carte n'existe plus.
- L'arrêt lâché en descente est long : `coast` et `coast_loss` sont à régler manette en main.
- Collé à une paroi, on n'a plus d'élan : sauter sur un rebord demande une course.
- Sur un versant à peine trop raide (43°), de grosses bosses se gagnent encore en sautant, jusqu'à 7 pattes de haut : ce sont presque des terrasses.
- Une rampe de 35 à 40° au milieu d'une falaise ne porte plus le corps, même longue de quelques pattes : il glisse.
- Le quai vertical arrête le nageur dans les tests du pont (`Medium::Afloat`, sur `Walker` lui-même) ; pas essayé en jeu.
- Une marche verticale passe jusqu'à 0,63 patte. `first_block` compte une patte de 1 m : une petite espèce peut être arrêtée par un ressaut qu'il accepte.
- À 10 images/s, un mur très fin peut échapper à la mesure : découper les pas de plus de 1/30 s.

## L'inertie avant ce lot (question de Tom, 23/12)

Oui, en partie. La vitesse monte peu à peu, selon la puissance et la masse du corps, et retombe peu à peu. Mais le freinage est le même pour toutes les bêtes (0,7 g), lâcher la commande freine à fond, et la pente ne compte pas. La jauge de souffle existe et sert déjà à la course.

## Où se décide la marche aujourd'hui

| Corps | En Rust | Resté en GDScript |
|---|---|---|
| Notre créature, sur la rive | vitesse, cap, saut, souffle : `Walker::advance` (`crates/godot_bridge/src/walker.rs`), dans le pont et non dans `core_sim` | hauteur du sol sous le corps (`Creature.advance`, `locomotion/creature.gd`) ; allure et direction voulues (`shore_stage.gd`) ; solides du décor (`shore/obstacle_walk.gd`) |
| Notre créature, dans le ruban (`--world=open`) | le même `Walker` ; le relief aussi est en Rust (`planet::height`) | direction voulue (`world/open_world.gd`, `_drive`) ; solides : troncs (`world/open_trunks.gd`) et bêtes (`world/open_bodies.gd`) |
| Pilote de mesure du ruban | rien | `world/ribbon_pilot.gd` pousse la place du corps lui-même : il passera outre la règle |
| La Coureuse | le but (`Shore::hunter_goal`), puis le même `Walker` | la direction : tout droit vers le but, en évitant seulement l'eau profonde (`_drive_hunter`, `_dry_way`) |
| L'Affût, l'Aplomb | la place elle-même, sur un sol supposé plat (`shore/beasts.rs`) | la hauteur ; l'Affût contourne les solides (`shore_cast.gd`) |
| Le corps qui se place pour manger | rien | petits pas de `_feed_walk` (`creature.gd`), refusés au-delà d'une marche de 0,3 hanche |

Avant ce lot, rien ne lisait la pente. Au sol, le corps était posé à la hauteur du terrain quelle qu'elle soit ; en saut, un sol qui montait plus vite que lui le portait.
