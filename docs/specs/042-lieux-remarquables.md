# Spec 042 : lieux remarquables de la planète, ruines d'abord

**Statut (27/12/2026) :** proposée par `dir-monde`, rien de codé. Origine : ligne « Famille de huit pièces de vestiges » et les neuf lieux de [CHECKLIST.md](../CHECKLIST.md), § 4.5. Complète la [spec 017](017-monde-ouvert.md) (règles 10, 11 et 15). **[P]** : chiffre provisoire, à régler en jouant. **[C]** : calculé, pas mesuré.

## But

On court dans une prairie et l'on voit trois bosses trop bien alignées. On s'approche : un angle droit, du béton sous la mousse, un creux où dormir. La planète a été habitée, et cela sert à quelque chose.

La question tranchée ici : quels lieux façonnés de l'ancienne rive passent sur la planète, comment, et dans quel ordre. **Jalon :** phase créature (5).

**Principe.** Les dix lieux de naissance existent déjà sur la planète (`planet/births.rs`) : place, climat, sujet en vue. Cette spec ne les touche pas. Elle dit ce qu'on y **pose**. Un lieu « fondu » ou « laissé » reste un lieu de naissance ; il perd seulement son décor à lui.

## Ce que dit le réel

| Fait | Ce qu'on en tire |
|---|---|
| Le béton armé tient 50 à 100 ans : l'acier rouille, gonfle jusqu'à quatre fois et fait éclater le béton [1] | aucun mur armé debout ; des blocs, des dalles à terre, des vides droits là où était l'acier |
| À Silchester, ville romaine, un sol de béton est retrouvé à 0,9 m sous un champ plat ; la terre des vers fait 23 cm presque partout [2] | les planchers sont enfouis ; ce qui dépasse, ce sont les pieds de murs et les blocs |
| Au même endroit, une enceinte de maçonnerie, brisée, tient encore sur 4,5 à 5,5 m [2] | sans acier, un mur peut rester debout ; on se limite à 2,5 m, car nos ruines sont plus vieilles |
| Par temps sec, les murs enterrés se lisaient dans la couleur des cultures [2] ; près de Stonehenge, ces traces ont montré des structures de 6 000 ans [3] | des lignes droites plus pâles dans l'herbe, visibles sans aucun relief |
| Des chemins de l'âge du bronze, en Syrie, se lisent encore en creux légers ; d'autres chemins creux ont jusqu'à 5 m [4] | une rue est un creux droit : la forme survit à la matière |
| Une ville effondrée sur elle-même fait une butte basse, à flancs doux et dessus plat [5] | les grands bâtiments sont des buttes à dessus plat, pas des cônes |
| L'eau prend 9 % de volume en gelant et désagrège ce qui ne peut pas céder [6]* | pays froid : gravats petits et nombreux, peu de blocs entiers |
| Le lierre protège un mur du gel ; il l'abîme quand ses tiges entrent dans une fissure déjà là [7]*. À Angkor, des racines ont délogé des pierres [8]* | un arbre sur un mur l'ouvre et le tient à la fois : racines dans les joints, blocs écartés autour |
| À Baïes, une ville noyée par 4 à 6 m d'eau garde ses rues, ses murs de brique et ses sols [9]* | sous l'eau calme, le plan se lit mieux qu'à terre |

\* Vu dans le résumé d'un moteur de recherche, page non ouverte. Sources en fin de page.

## Le tri

### Les neuf lieux

| Lieu | Sort | Raison |
|---|---|---|
| Les Rues-Basses | **garder, en premier** | c'est le lieu des ruines ; ses pièces existent (`remains.gd`, `features.gd::_city`) |
| Le Lagon Blanc | **garder, 2e** | croûtes et arêtes de sel ; ne dépend ni des rivières ni d'une grotte ; matière à refaire (refusée par le `juge`, 4 sur 10) |
| Les Cheminées | **garder, 3e** | orgues de basalte et vapeur sur les volcans de la planète 3a ; le tube de lave attend l'ADR 0006 |
| La Mare de Fonte | **garder, 4e** | le front de glace existe (`_ice_front`), à poser au bord des vrais glaciers ; matière de glace à refaire (4,5 sur 10) |
| Le Marais Affaissé | **garder, 5e** | arbres morts debout dans l'eau ; il lui faut les bras du delta, donc les rivières |
| La Fosse Rouge | **garder, 6e** | une carrière en gradins : le terrassement est ce qui dure le plus. Il faut creuser le sol, donc une version. Voies, mâts et ferrailles disparaissent |
| La Saumure | **fondre dans le Lagon Blanc** | même sel, en pays gelé : un seul outil, deux climats. Son gîte est une coque d'acier, qui n'existerait plus |
| La Nappe Irisée | **fondre dans les Rues-Basses** | tuyaux et citerne sont en acier : ils tombent. Restent des socles ronds de béton, une forme de plus pour les ruines. L'eau irisée devient un suintement naturel, plus tard, avec l'eau |
| Le Lac à Deux Eaux | **laisser tomber comme lieu façonné** | le lac est déjà creusé et la forêt déjà semée ; seules les lianes lui étaient propres, elles vont au lot des arbres |

L'Anneau Muet, dixième lieu, est caché : il attend que Tom joue. Hors de cette spec.

### Les huit pièces

| Pièce | Sort | Raison |
|---|---|---|
| Dalle | **garder** | existe ; bords cassés à refaire, ils font papier déchiré |
| Bloc creux | **garder** | le socle et le pan de mur existants, avec leurs trous droits |
| Conduit | **garder, en béton ou en terre cuite** | un anneau couché, posé sur le sol : un abri sans percer le terrain |
| Talus | **garder** | la butte à dessus plat ; seule pièce qui change le sol, donc une version |
| Moulage | **fondre dans dalle et bloc** | c'est le vide laissé par l'acier, déjà dans la matière (`imprint`) |
| Tesson | **fondre dans les petits objets** | brique et verre poli existent (`props/_sow_table.gd`) ; semés au pied des pièces |
| Strate | **laisser pour plus tard** | une bande dans une falaise : va au lot des falaises littorales |
| Fil | **laisser tomber** | l'acier a disparu, le cuivre est trop rare et trop fin pour être vu |

**Matière.** Béton, brique, mortier, terre cuite. **Aucun acier à l'air libre**, donc aucun usage de `rust.gdshader` ici : au plus une tache brune dans un trou.

## Règles

**Ce qu'on pose**
1. Trois tailles de ruines :

| Taille | Emprise | Pièces | Combien |
|---|---|---|---|
| **Quartier** | 240 × 160 m [P] | 25 à 40 | un seul par planète, aux Rues-Basses |
| **Îlot** | 60 × 60 m [P] | 6 à 12 | 35 à 90 par planète [P] (75 à 98 cases de terre, dont une partie refusée) |
| **Reste** | 8 m | 1 ou 2 | un par km² de terre admise, en moyenne [P] |

2. **La place est une fonction pure** de la graine et du lieu, en entiers, dans `core_sim`. Elle ne lit ni la partie, ni le joueur, ni l'heure. Même réponse dans tous les ordres de lecture, en debug et en release, et des deux côtés de la couture est-ouest.
3. **Une case décide seule.** Îlots : grille mondiale de 2 688 m (24 × 12 cases), un tirage par case, place dans le carré central de 1 344 m. Restes : grille de 768 m, même méthode. Deux îlots sont donc à 1 344 m au moins, sans qu'une case lise sa voisine. Un reste qui tombe dans l'emprise d'un îlot ou du quartier s'efface. Si la place tirée ne va pas, on en essaie sept autres, puis la case reste vide.
4. **Le plan est droit.** Un îlot a un cap et deux axes d'équerre. Les pièces **en place** (socles, pieds de murs) s'écartent de l'axe de 3° et de 0,5 m au plus : des fondations ne bougent pas. Les pièces **tombées** (dalles, pans) sont libres, mais à 4 m au plus d'une pièce en place.
5. **L'état suit le climat du point**, en trois degrés : nu (sec), encroûté (froid ou bord de mer), envahi (doux et humide). Pays où il gèle : moins de blocs, plus de gravats.

**Où**
6. Biomes admis pour les îlots : littoral, forêt tempérée, maquis, prairie, savane, forêt humide, désert, taïga ; toundra, moitié moins. Jamais sur la glace, la terre volcanique ni le marais : recouverts ou engloutis. Un reste isolé est admis au marais.
7. Pente sur toute l'emprise : 6° au plus pour le quartier, 8° pour un îlot, 20° pour un reste.
8. **Eau.** Aucune pièce dans un lac, une rivière ou une vasque, ni à moins de 3 m de leur bord. Exception : le quartier descend dans la mer jusqu'à 2 m de fond.
9. **Relief.** À 30 m au moins d'une paroi.
10. **Chemins garantis.** Couloir de 8 m toujours libre ; le chemin reste passable, vérifié avec la règle de marche. Une case qu'un chemin traverse préfère une place à 30 à 250 m de lui : c'est là qu'on passe.
11. **Naissance.** Aucune pièce à moins de 40 m d'un lieu de naissance. Aucun îlot à moins de 400 m, sauf le quartier.
12. **Le quartier** est à 60 m au moins et 300 m au plus de la naissance des Rues-Basses, un axe le long de la côte. Il existe toujours : si le sol manque, il rétrécit jusqu'à la taille d'un îlot, sans jamais sortir des règles 7 à 11.

**Ce que le joueur y gagne**
13. **Chaque îlot a une raison d'y aller**, connue de la règle : un creux où dormir, ou un point de vue à 2 m au moins au-dessus du sol voisin. Deux îlots sur trois au moins ont le creux [P].
14. **Le creux est un gîte.** On y dort comme au gîte de naissance ([spec 026](026-vivre-dans-le-monde-ouvert.md), règles 11 à 13) : les bêtes s'arrêtent dehors, on s'y relève après une mort. Il a une entrée, et une hauteur sous toit donnée par la règle. Un corps trop grand n'y entre pas : il dort à son pied, sur une couche de terre tassée ([spec 043](043-le-gite-grandit.md), règles 2, 11 et 13). Un creux ne sert donc de gîte que si la règle trouve, à moins de 25 m, un rond libre : au sec, sans arbre ni pièce, 19° de pente au plus, 4,5 m de rayon (corps de 4 t). Sinon, la place est refusée, ou l'îlot garde un point de vue pour raison d'y aller.
15. **Le danger vient des bêtes, pas des pierres.** Rien ne s'écroule, rien ne blesse. Un îlot sur quatre a une territoriale ou une chasseuse installée à moins de 60 m [P], dans les limites de la spec 018. Jamais au quartier de naissance.
16. **On ne traverse pas une pièce.** Corps, bêtes et caméra s'arrêtent dessus comme sur un tronc. Un corps assez grand enjambe ce qui est bas.
17. **Rien n'est dit.** Ni nom de ville, ni texte à lire, ni corps, ni objet d'enfant. Aucune icône sur la carte. Le repère vient du paysage.
18. **Arbres, plantes et troupeaux s'écartent** des pièces : aucun tronc dans une dalle. Un arbre peut pousser contre un mur si la règle des ruines l'a prévu.

**L'affichage**
19. Godot reçoit une liste (forme, place, cap, inclinaison, taille, état) et l'affiche. Il ne tire aucune place. Gravats et tessons sont du décor sans arrêt, tirés de la graine de la pièce.
20. Chaque couche de détail n'existe que dans sa plage (tableau suivant). Hors plage, elle n'est pas créée.
21. Un recentrage, un voyage ou une reprise rendent les mêmes pièces aux mêmes places.

Rencontre, au hasard et sans rien suivre, à 6,6 m/s : un reste toutes les 12 min environ s'il se voit à 100 m, un îlot toutes les 40 min environ s'il se voit à 300 m **[C]**. Les chemins garantis raccourcissent ce délai ; de combien, c'est à relever.

## Ce qui se voit

| Distance | Quartier et îlots | Existe à partir du lot |
|---|---|---|
| **1 km** | Une ligne d'arbres trop droite, une ou deux buttes à dessus plat au-dessus de la plaine. Un reste isolé ne se voit pas | R6, R7 |
| **100 m** | Des pièces alignées, des angles droits, des creux de rues, des traits d'herbe plus pâle. On sait que ce n'est pas de la roche | R3 (pièces), R6 (creux), R7 (herbe) |
| **5 m** | Faces planes, cassures en marches avec leur gravier, vides droits de l'acier, coulures sous les arêtes, mousse épaisse, lierre, racines dans les joints | R1, R3 |
| **20 cm** | Grain du béton, cailloux à nu, lichen en rosettes, brique et verre poli dans la terre | R1, puis petits objets |

Plages [P] : pièce dès 400 m, en maillage simplifié ; lierre dès 60 m ; gravats dès 26 m ; tessons dès 12 m.

## Ce qui demande une version

| Changement | Version touchée | Quand |
|---|---|---|
| Places et plans des ruines | la sienne, `REMAINS_VERSION`, neuve | libre : la planète ne bouge pas |
| Arbres qui s'écartent | `WOODS_VERSION` | avec les rivières, qui la changent déjà |
| Bêtes qui s'écartent, ou installées | `HERDS_VERSION` | avec les rivières, accord de `dir-jeu` |
| Buttes, creux de rues, carrière en gradins | `PLANET_VERSION` et `HEIGHT_VERSION` | **un seul changement**, avec les rivières si R6 est prêt, sinon avec les ravines qui les suivent |

La place d'une ruine se décide sur le sol **sans** ses buttes : sinon la règle se lirait elle-même. La base des pièces se lit ensuite sur le sol fini. Aucune migration : une partie d'avant laisse place à une vie neuve (décision 214).

## Lots

Une à deux heures chacun. Consigne du producteur : **le code attend les rivières.** La dernière colonne dit ce qui en dépend vraiment.

| Lot | Contenu | Fichiers | Agent | Dépend des rivières |
|---|---|---|---|---|
| **R1. Les pièces** | dalle, pan de mur, socle, socle rond, anneau : cassures épaisses, trois états. **Premier lot montrable à Tom** : une planche au banc, à 5 m et à 20 cm, à côté de photos réelles | `landscape/glsl_solids.gd`, `landscape/remains.gd` | `render-dev` | non |
| **R2. La règle** | règles 1 à 13 ; accès ci-dessous ; une image vue de haut de trois planètes | `core_sim/src/remains.rs`, `core_sim/tests/remains.rs` (neufs) | `sim-dev` | non pour l'écrire ; empreintes figées après elles |
| **R3. Dans le monde** | pont, pose, arrêt du corps et de la caméra, recentrage ; un îlot vu et touché | `godot_bridge/src/world_ground.rs`, `godot/world/open_remains.gd` (neuf) ; `open_world.gd` par correctif à `dir-technique` | `godot-dev`, après R1 et R2 | non |
| **R4. Les Rues-Basses** | le quartier, ses rues, sa part noyée | `core_sim/src/remains.rs`, `open_remains.gd` | `procgen-dev`, après R3 | **oui** : embouchure et rives |
| **R5. Dormir et s'écarter** | gîte dans le creux, arbres, plantes, bêtes (règles 14, 15, 18) | `core_sim/src/wild.rs`, `woods/site.rs`, `forage.rs`, `herds/sow.rs` ; `open_den.gd` | `sim-dev`, avec `dir-jeu` | **oui** : mêmes versions |
| **R6. Les buttes et les rues** | relief des îlots et du quartier | `core_sim/src/planet/height.rs`, `planet/height/` | `sim-dev`, après R4 | **oui** : mêmes fichiers, même version |
| **R7. De loin** | alignement d'arbres, traits d'herbe pâle | `woods.rs`, `soil_maps.gd`, `open_cover.gd` | `render-dev`, après R5 et R6 | non |

Puis un lieu à la fois, une courte consigne chacun, jamais deux de front :

| Lot | Lieu | Attend |
|---|---|---|
| S | Sel : Lagon Blanc, puis La Saumure par le même outil | matière de sel acceptée par le `juge` |
| C | Les Cheminées : orgues, vapeur | planète 3a ; pour le tube, l'ADR 0006 |
| G | La Mare de Fonte : front de glace | matière de glace acceptée |
| M | Le Marais Affaissé : arbres noyés | **rivières** |
| F | La Fosse Rouge : gradins, eau acide | une version de planète ; pour la galerie, l'ADR 0006 |

Accès public proposé, sur le modèle des vasques :

```rust
pub const REMAINS_VERSION: u32 = 1;
pub enum Size { Quarter, Block, Lone }
pub enum State { Bare, Crusted, Grown }
pub enum Form { Slab, Wall, Footing, Round, Ring }
pub struct Piece { pub form: Form, pub at: Vec2, pub base_mm: i32, pub turn: u16, pub tilt: [i16; 2], pub size_pm: i32 }
pub struct Hollow { pub at: Vec2, pub mouth: u16, pub roof_mm: i32 }
pub struct Remains { pub at: Vec2, pub size: Size, pub state: State, pub turn: u16, pub hollow: Option<Hollow>, pub pieces: Vec<Piece> }
/// Les ruines à `limit` mm au plus, de la plus proche à la plus lointaine.
pub fn remains_near(ground: &Ground<WorldMap>, at: Vec2, limit: i32) -> Vec<Remains>
```

## ADR 0006 (grottes) : recommandation

1. Ne pas le trancher maintenant : aucune ruine n'en a besoin. Creux, dalles en appui et anneaux sont des objets **posés sur** le sol, comme le gîte de racines.
2. Le trancher avant le tube des Cheminées et la galerie de la Fosse Rouge, après son propre essai de la boîte (§ 7).
3. S'il échoue, ces deux lieux gardent une faille ouverte en haut, comme il le prévoit déjà.

## Hors périmètre

Grottes et merveilles (spec 017, lot 7 bis). L'Anneau Muet et l'irradiation. Fouiller, ramasser, casser, bâtir. Effondrements. Intérieurs, mobilier, textes. Eau irisée. Strates de falaise. Semis des petits objets hors des ruines. Sons propres aux ruines. L'ancienne rive, qui garde ses ruines telles quelles. Toute optimisation et toute mesure (décision 119). Tribu et civilisation.

## Preuves de fin

- **Barreau 0, dix graines** (R2, R4) : règles 2 à 4 et 6 à 13, une par test ; nombre d'îlots entre les bornes ; un quartier par planète ; mêmes octets en debug et en release ; couture est-ouest. Chemins garantis relus avec `slope::path::first_block`. Un robot qui suit les neuf chemins garantis note le temps entre deux ruines vues à 300 m.
- **R6** : sol identique au bit près hors des emprises ; tests de la planète, des parois et des chemins toujours verts.
- **Sans fenêtre** (R3, R5) : `REMAINS: PASS`. Marcher contre chaque forme, dormir dans un creux, mourir et s'y relever, un corps trop grand qui dort au pied du creux, recentrage, quitter et revenir.
- **Images** : R1, planche au banc. R3, un îlot en prairie, en forêt tempérée et au désert, à 100 m, 5 m et 20 cm. R4, le quartier depuis la naissance, puis sous l'eau. R7, la même vue à 1 km avant et après. Réglage « élevé » noté.
- **`juge`**, sans texte : « Qu'est-ce que c'est ? » à 100 m et à 5 m. Il doit répondre « une ruine », sans hésiter avec un rocher. 7,5 sur 10 au moins.
- **Branchement** : `open_world.gd` crée `open_remains` au chargement, dans toute partie, sans argument de lancement.
- **Relecture** : trois `reviewer` pour R2, R5 et R6 (générateur, règles).
- **Documentation** : page neuve `docs/systemes/ruines-du-monde.md` dès R2 ; `matieres-des-ruines-et-gites.md` à R1 ; `carte-du-monde.md` à R6.

## Décisions

Provisoires, 222 à 226 dans [decisions.md](../propositions/decisions.md) : quels lieux et dans quel ordre, combien de ruines, de quoi elles sont faites, à quoi elles servent, quand le sol change.

## Sources

Consultées le 27/12/2026. Page ouverte : [1] [UNSW, le béton armé](https://unsw.edu.au/newsroom/news/2016/06/the-problem-with-reinforced-concrete0). [2] [Darwin, 1881, chapitres sur l'enfouissement des ruines](https://www.gutenberg.org/cache/epub/2355/pg2355.txt), domaine public. [3] [Cropmark](https://en.wikipedia.org/wiki/Cropmark). [4] [Sunken lane](https://en.wikipedia.org/wiki/Sunken_lane). [5] [Tell](https://en.wikipedia.org/wiki/Tell_(archaeology)), des villages de brique crue : la forme est transposée au béton, c'est notre choix.

Résumé de recherche seulement, à ouvrir avant de s'y fier : [6] [gel](https://www.designingbuildings.co.uk/wiki/Freeze-thaw). [7] [lierre et gel, Scientific Reports, 2018](https://www.nature.com/articles/s41598-018-28276-2). [8] [racines à Ta Prohm](https://www.theartnewspaper.com/2004/05/01/india-pledges-support-for-angkor-wat-restoration). [9] [Baïes](https://atlasobscura.com/places/the-sunken-city-of-baia).

Dans le dépôt : [monde.md](../propositions/monde.md) § 7, [00-selection.md](../idees/00-selection.md) § 6, [ruines-abri.md](../references/ruines-abri.md), [matieres-des-ruines-et-gites.md](../systemes/matieres-des-ruines-et-gites.md).

Aucune source trouvée sur l'aspect du béton armé après plusieurs millénaires : il n'en existe pas d'aussi vieux. Ce qu'on montre est une déduction.
