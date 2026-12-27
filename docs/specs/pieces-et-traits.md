# Pièces et traits : les 72 déblocages réécrits

**Statut (27/12/2026) :** proposé par `dir-jeu`, à relire par `dir-creatures`. Applique la décision 221 (« des pièces, jamais des pouvoirs »). Le tirage est dans la [spec 040](040-couvee-du-monde-ouvert.md). Source des 72 : [progression.md](../propositions/progression.md). **[P]** : provisoire.

**Réponse.** 19 existent, 36 sont à faire (24 ont déjà un dessin, une formule ou un son), 17 sont à jeter. Mais des 19, 8 sont les natures que toute portée offre déjà, 6 se choisissent librement dans La Trame, et 5 sont des organes hérités de la cellule. **Aucune pièce rare n'est prête à être révélée** : il faut les dix de la fin avant d'ouvrir le tirage.

## Lire le tableau

- **Existe** : le jeu sait déjà le poser sur le corps du joueur, et l'effet est calculé, ou c'est une simple apparence. **Existe °** : calculé, mais le monde ouvert ne s'en sert pas encore.
- **À faire +** : un morceau existe (dessin sur la faune, formule, son). **À faire** : rien.
- **Rareté** : C commune, R rare, X exceptionnelle, N nature de portée (hors tirage, toujours offerte).
- **Coût** : faim en plus [P], puis ce que le corps y perd. Peaux et voix : ni gain, ni prix.
- « Manger ou côtoyer » : les deux premières voies de la règle 22 de la spec 040.

Abréviations de preuve : `tissue`, `part`, `body`, `caps` = `crates/creature_core/src/{tissue,part,body,capabilities}.rs` ; `brood` = `crates/creature_mesh/src/brood.rs` (version de `dir-creatures`, non commitée) ; `fauna`, `heads`, `horn` = `crates/creature_mesh/src/` ; `herit` = `godot/creature/scripts/organs_heritage.gd` ; `robe` = `godot/editor/trame_robe.gd` ; `voix` = `godot/audio/voice/voice_body.gd`.

## Les 42 de la cellule

| N° | Ancien | Pièce ou trait (animal) | Rar. | Dans le corps, et son coût | Acte | État et preuve |
|---|---|---|---|---|---|---|
| 1 | Goûteur | Truffe humide (chien) | C | museau à narines ouvertes, sent l'eau et la charogne ; faim 2 % | trouver 3 charognes | **À faire** : `part` `Nostril` réservé, sans effet |
| 2 | Frange | Barbillons (poisson-chat) | C | brins au menton et au front ; apparence | manger ou côtoyer | **Existe** : `herit` `_antennae` |
| 3 | Nasse | Grande gueule (engoulevent) | C | bouche jusqu'à 160 %, plus grosses bouchées ; faim 3 % | manger 3 nids | **Existe** : La Trame ; `part` `Mouth`, `bite_pm` |
| 4 | Crampon | Pelotes adhésives (gecko) | R | coussinets sous les doigts, grimpe ; faim 6 %, sprint moindre | vivre 10 min en falaise | **À faire +** : `tissue` `Pads`, formule dans `caps` ; ni dessin, ni grimpe jouée |
| 5 | Voile | Voile dorsale (basilic vert) | R | membrane dressée sur l'échine (forme du basilic, usage du Dimetrodon) : réchauffe et sèche vite ; faim 8 %, coup de chaleur plus tôt ; dos | 10 min en plein soleil | **À faire +** : dessinée sur la faune (`fauna` `Quirk::Sail`) ; chaleur dans `vitals.rs` |
| 6 | Écharde | Piquants (porc-épic) | R | tubes dressés sur le dos, blessent qui mord ; faim 8 %, plus lourd | être mordu et vivre | **À faire +** : épines de la faune (`fauna` `is_spike`) ; aucun effet |
| 7 | Bardeau | Cuirasse (tatou) | R | plaques d'os sur le dos et les flancs, amortit les coups ; faim 6 %, plus lourde, craint le froid ; dos | manger ou côtoyer une cuirassée | **À faire +** : `armor_mm` pèse, ne se voit pas, ne protège de rien ; anneaux de la faune (`Quirk::Rings`) |
| 8 | Suint | Glandes à musc (mouffette) | R | deux bourrelets sous la queue, l'odeur fait lâcher prise une fois ; faim 8 % | semer une chasseuse | **À faire** |
| 9 | Lest | - | - | os lourds : rien ne se verrait | - | **À jeter** : invisible |
| 10 | Fanal | Leurre lumineux (baudroie) | C | perle au bout d'une tige, luit la nuit ; apparence | passer une nuit dehors | **Existe** : `herit` `_lure` ; l'organe `Lantern` ne fait que peser |
| 11 | Battant torsadé | Queue en lame (triton) | N | queue haute, nage mieux ; court moins bien | nager | **Existe** : `brood` `Blade` |
| 12 | Grenier perlé | Queue grasse (gecko léopard) | R | queue courte et ronde, tient plus longtemps sans manger ; faim 6 %, plus lourde, plus lente ; queue | finir 3 jours rassasié | **À faire +** : dessinée sur la faune (`Quirk::Ballast`) ; pas de réserve dans `vitals.rs` |
| 13 | Braise sourde | Coffre profond (lévrier) | N | poitrail haut, plus de souffle ; plus lourd | courir | **Existe** : `brood` `Chest` |
| 14 | Cornue à polymères | - | - | même organe que 43 | - | **À jeter** : doublon |
| 15 | Écharde à ressort | Cornes (mouflon) | R | deux tubes courbes au front, en imposent et heurtent ; faim 8 %, tête lourde | faire reculer une bête (spec 041) | **À faire +** : `horn` fait griffes et sabots, les cornes sont prévues |
| 16 | Frange aspirante | Trompe (tapir) | R | museau mobile, atteint plus loin ; faim 6 %, plus petites bouchées | manger 5 sortes de plantes | **À faire +** : museaux de la faune (`fronts.rs`) ; `mouth_reach_mm` déjà lu |
| 17 | Fanal syncopé | - | - | même organe que 10, aucun effet propre | - | **À jeter** : doublon |
| 18 | Gangue de givre | Fourrure épaisse (bœuf musqué) | C | poil long, protège du froid ; faim 3 %, souffre du soleil | 10 min dans la neige | **À faire +** : duvet long dans `robe` ; le froid ne coûte rien aujourd'hui |
| 19 | Paroi vineuse | Cou nu (vautour fauve) | R | tête et cou sans poil, vieille charogne sans maladie ; faim 6 %, coup de soleil | manger 5 charognes | **À faire** : `CARRION` dans `vitals.rs`, pas de peau par région |
| 20 | Peau de verre | Peau translucide (grenouille de verre) | R | ventre et voiles laissent passer la lumière ; peau | manger ou côtoyer | **À faire +** : la peau sait déjà transmettre la lumière |
| 21 | Ourlet plissé | Peau à grands plis (rhinocéros indien) | C | plis aux épaules et aux hanches ; peau | manger ou côtoyer | **À faire +** : réglages `fold_*` de `skin.gdshader` |
| 22 | Pourpre de fond | Robe pourpre (talève sultane) | C | teinte ; peau | manger une plante pourpre | **À faire +** : une ligne de plus dans `robe` `TINTS` |
| 23 | Stries de rescapée | Rayures (zèbre) | C | motif ; peau | frôler 3 charges | **Existe** : `robe`, au choix dans La Trame |
| 24 | Anneaux de veille | Queue annelée (maki catta) | C | bandes sur la queue seule ; peau | une nuit sans être touché | **À faire** : pas de motif par région |
| 25 | Mouchetures de suie | Mouchetures (lynx) | C | points serrés ; peau | manger ou côtoyer | **Existe** : `robe`, au choix |
| 26 | Liseré des sœurs | Taches cernées (ocelot) | C | taches à bord sombre ; peau | manger ou côtoyer | **Existe** : `robe`, motif « Taches » (`edge_amount`) |
| 27 | Braise d'eau | Bulbes luisants (poisson porte-lumière) | C | grains sur le dos, pâlissent avec la faim ; apparence | nager la nuit | **Existe** : `herit` `_bulbs`, `vigor` |
| 28 | Voile cyan | Anneaux bleus (pieuvre à anneaux bleus) | X | anneaux qui s'allument à l'alarme ; peau | voir fuir 5 espèces devant soi | **À faire** |
| 29 | Orient pâle | Robe pâle (lion blanc) | C | teinte ; peau | 10 min dans la neige | **Existe** : `robe`, « Givre », au choix |
| 30 | Goutte grave | - | - | un son de bouchée n'est pas une partie du corps | - | **À jeter** |
| 31 | Cliquetis de silice | Voix frottée (porc-épic à crête, qui fait crisser ses piquants) | R | crisse au lieu de crier ; voix | 10 min dans l'herbe sèche | **À faire +** : `voix` `STRIDULATION`, jamais donnée au joueur |
| 32 | Soupir d'étranglement | - | - | son de la division, propre à la cellule | - | **À jeter** |
| 33 | Écho de l'ancienne | - | - | se fond dans 66 | - | **À jeter** : doublon |
| 34 à 37 | Quatre berceaux | - | - | des lieux, pas des pièces ; les dix lieux de naissance restent | - | **À jeter** (4) |
| 38 | Sang-froid | Grandes oreilles (fennec) | R | grands pavillons mobiles : on chauffe moins au soleil ; faim 6 %, souffrent du froid ; l'écoute du danger viendra quand le joueur aura une ouïe dans les règles ; tête | survivre à 3 charges | **À faire** : `part` `Ear` réservé, sans effet |
| 39 | Jeûne long | Corps fin (oryx) | N | taille creusée, mange moins ; plus léger, moins de souffle | avoir eu faim | **Existe** : `brood` `Slim` |
| 40 | Flair de sillage | - | - | même organe que 1 | - | **À jeter** : doublon |
| 41 | Dormance | - | - | un état, sans organe visible | - | **À jeter** |
| 42 | Jumelles | - | - | le nombre de petits ne se débloque pas | - | **À jeter** |

## Les 30 de la créature

| N° | Ancien | Pièce ou trait (animal) | Rar. | Dans le corps, et son coût | Acte | État et preuve |
|---|---|---|---|---|---|---|
| 43 | Gésier à polymères | Gésier à pierres (autruche) | R | ventre rond, tire plus des plantes dures ; faim 6 %, plus lourd | manger 5 plantes sèches | **À faire** : `PlasticGut` ne fait que peser |
| 44 | Couronne d'ocelles | Seconde paire d'yeux (araignée sauteuse) | R | voit presque tout autour ; faim comptée dans La Trame | être surpris par-derrière et vivre | **Existe °** : La Trame ; la vue n'est lue que sur la rive |
| 45 | Crête à vent | Crête érectile (cacatoès) | C | lame souple sur la nuque et le dos ; apparence | courir face au vent | **Existe** : `herit` `_crest` ; la voile à vent `WindSail` est jetée |
| 46 | Outre ventrale | Vessie de gaz (carpe) | N | ventre rond, plus léger ; plonge mal | voler | **Existe** : `brood` `Bladder` ; se voit mal |
| 47 | Feuillets crépitants | Flancs électriques (anguille électrique) | X | flancs lisses et gonflés, un choc au contact dans l'eau ; faim 18 %, lente à terre | toucher 3 bêtes luisantes la nuit | **À faire** : `ElectricFlank` ne fait que peser |
| 48 | Voiles-rames | Voiles amples (chauve-souris) | N | plus de toile, plane mieux ; prise au vent | voler | **Existe** : `brood` `Veils`, corps ailés seulement |
| 49 | Doigts-pelles | Mains de fouisseur (taupe) | N | griffes et avant-bras forts ; court moins vite | gratter le sol | **Existe °** : `brood` `Claws` ; fouille non trouvée dans le monde ouvert |
| 50 | Pores à saumure | Glandes à sel (iguane marin) | R | narines blanchies de sel, boit la mer ; faim 8 %, soif plus vite loin d'elle | 10 min sur le littoral | **À faire** |
| 51 | Troisième paire | - | - | ajouter deux pattes refait la marche et le poids : choix de naissance, pas de couvée | - | **À jeter** du tirage |
| 52 | Suie vive | Robe noire (panthère noire ; rainettes sombres de Tchernobyl) | X | noire, marques visibles à contre-jour ; peau, ne tire aucune énergie | trois nuits passées dehors (attend le lot « dormir dehors ») | **À faire +** : une ligne dans `robe`, la clarté des marques à régler |
| 53 | Fouissage | - | - | c'est 49 | - | **À jeter** : doublon |
| 54 | Détente | Longs jarrets (galago) | N | cuisses fortes, bond plus haut ; faim | bondir | **Existe** : `brood` `Springs` ; se voit mal |
| 55 | Portance | Peau de vol (écureuil volant) | X | toile du poignet à la cheville, plane d'une hauteur ; faim 14 %, course gênée | 5 sauts de plus de 4 m | **À faire +** : `VeilKind::Membrane`, formule et plané joués ; jamais posée sur un corps sans voile |
| 56 | Grand fond | Branchies (axolotl) | R | panaches au cou : on reste sous l'eau, sans tenir plus longtemps à la nage ; faim 8 %, soif plus vite à terre ; gorge | plonger 8 fois jusqu'au bout du souffle | **À faire +** : effet dans `caps` (`breath_hold_ms`), dessin dans `herit` `_gills`, non reliés |
| 57 | Onde de flanc | Doigts palmés (loutre) | N | palmures, nage mieux ; pied plus lourd | nager | **Existe** : `brood` `Webs` |
| 58 | Prise ferme | Crocs (hyène) | R | gueule courte, joues fortes, tient sa proie ; faim 10 %, broute mal | première bête tuée | **À faire +** : `heads` `Carnivore`, liée au régime ; attend la chasse |
| 59 | Robe changeante | Peau changeante (seiche) | X | prend la teinte du sol quand on se tient immobile ; faim 14 %, rien en marche | 3 fois immobile sous le nez d'une chasseuse | **À faire** : la discrétion n'existe pas encore |
| 60 | Écho de paroi | - | - | même organe que 38, et aucun lieu sans lumière | - | **À jeter** : doublon |
| 61 | Râle creux | Poche de gorge (frégate) | C | gonfle au cri ; apparence | faire reculer une bête | **Existe** : `herit` `_gills` ; `sac_litres` non relié à la voix |
| 62 | Trille d'alerte | Voix flûtée (grue) | C | voix | donner l'alarme à un troupeau | **À faire +** : `voix` `SYRINX` |
| 63 | Claquement de vase | Voix à claquements (cigogne) | C | voix | 10 min dans le marais | **À faire +** : `voix` `CLICKS` |
| 64 | Sifflet de crête | Voix sifflée (marmotte) | C | voix | 10 min en hauteur | **À faire +** : genre `sky` |
| 65 | Bourdon de fosse | Voix de fosse (butor étoilé) | R | très grave, longue ; voix | manger ou côtoyer un géant | **À faire +** : genre `ambush` |
| 66 | Voix empruntée | Voix empruntée (oiseau-lyre) | X | répond avec la voix de l'espèce qu'on regarde ; voix | entendre 8 espèces | **À faire +** : graine de voix par espèce |
| 67 | Vase craquelée | Peau craquelée (éléphant d'Afrique) | C | réseau de fentes ; peau | dormir 3 fois au bord de l'eau | **À faire +** : plaques et plis de `skin.gdshader` |
| 68 | Lichen dorsal | Dos moussu (paresseux) | R | frondes vertes sur le dos ; peau | 10 min en forêt humide | **À faire +** : `herit` `_grow_lichen`, jamais sur le joueur |
| 69 | Irisation de tesson | Écailles irisées (boa arc-en-ciel) | R | reflets selon l'angle ; peau | trouver une ruine (spec 042) | **À faire** : seulement sur la cellule (`sheen`) |
| 70 | Balafres claires | - | - | une cicatrice ne s'hérite pas ; elle peut marquer la vie, plus tard | - | **À jeter** du tirage |
| 71 | Damier profond | Damier (girafe) | R | grands carreaux sombres à filets clairs ; peau | 5 jours sans tuer | **À faire +** : un motif de plus dans `robe` `PATTERNS` |
| 72 | Lanternes de joue | Lampes de joue (poisson-lanterne) | R | deux taches qui luisent sous les yeux ; peau | rester près d'une parade jusqu'au bout | **À faire** |

## Le compte

| | Nombre | Dont |
|---|---|---|
| **Existent** | 19 | 8 natures de portée ; 6 au choix dans La Trame ; 5 organes hérités. Deux ne jouent pas dans le monde ouvert (44, 49) |
| **À faire** | 36 | 24 avec un morceau, 12 sans rien (1, 8, 19, 24, 28, 38, 43, 47, 50, 59, 69, 72) |
| **À jeter** | 17 | 6 doublons (14, 17, 33, 40, 53, 60) ; 4 lieux ; 7 qui ne sont pas des pièces (9, 30, 32, 41, 42, 51, 70) |

Au tirage, à terme : 47 pièces, soit 19 communes, 22 rares, 6 exceptionnelles. Aucune des 22 et des 6 n'est prête ; la plus proche est la seconde paire d'yeux, dont l'effet ne joue pas.

## Les dix à faire d'abord

Liste arrêtée le 27/12 par `dir-creatures` (recherche sur les animaux réels) et `dir-jeu`. Elle remplace les précédentes. Huit rares, deux exceptionnelles ; cinq de corps, trois de peau, deux de voix, donc trois rares de peau ou de voix pour la garantie. Aucune n'attend la chasse. Tout est lu dans le code, rien n'est essayé. Une vingtaine de portées pour les voir toutes, soit cinq à sept heures de jeu (tirage simulé).

| Rang | Pièce | Animal réel | Place | Prix [P] | Travail |
|---|---|---|---|---|---|
| 1 | Damier (71, R) | girafe réticulée | peau | rien | petit : « Marbrures », fond et marque échangés |
| 2 | Voix frottée (31, R) | porc-épic à crête | voix | rien | petit : la donner au corps du joueur |
| 3 | Dos moussu (68, R) | paresseux | peau | rien | petit : frondes sur le joueur |
| 4 | Voile dorsale (5, R) | basilic vert, Dimetrodon | dos | faim 8 %, coup de chaleur plus tôt | moyen ; vérifier la nage |
| 5 | Cuirasse (7, R) | tatou | dos et flancs | faim 6 %, poids, froid | moyen : la voir, et qu'elle protège |
| 6 | Queue grasse (12, R) | gecko léopard | queue | faim 6 %, poids | moyen ; équilibre sur bipède et petit corps |
| 7 | Branchies (56, R) | axolotl | gorge | faim 8 %, soif au sec | moyen ; les ôter d'abord du corps de départ, qui en porte toujours |
| 8 | Voix empruntée (66, X) | oiseau-lyre | voix | rien | moyen |
| 9 | Robe noire (52, X) | panthère noire | peau | rien | petit à moyen ; promise seulement après un essai d'image, un charbon a déjà été retiré, illisible à l'ombre |
| 10 | Grandes oreilles (38, R) | fennec | tête | faim 6 %, froid | gros |

- **Remplaçantes, dans l'ordre** : cornes (15, R), trompe (R), piquants (R). Les cornes repassent devant les oreilles dès que « se montrer » (041) joue et que leur lot compile. **Peau de vol (55) écartée** : son repli, sa course et ses attaches sont à écrire.
- **Voile et cuirasse prennent la même place** : jamais ensemble. **Voile et oreilles sont une paire inverse** : l'une réchauffe, l'autre rafraîchit.
- **Le poids tient toujours** : la portée fixe le poids visé, puis réduit le corps entier pour y arriver. Ce qui casse, ce sont la perte ailleurs (15 % au plus) et **l'équilibre entre les pieds** : `fits` regarde surtout ces deux-là.

**Non vérifié** : les animaux viennent de connaissances générales. Avant chaque pièce, une fiche de `docs/references/` ou `/reference`. « Fouille » et « grimpe non jouées » : cherchées dans `godot/world` et `core_sim/src/wild.rs`, pas essayées en jeu.

## Questions à `dir-creatures`

1. Antennes, branchies, bulbes et leurre sont sur tous les corps nés d'une cellule. Peut-on les poser et les retirer un par un, ou seulement en changer la force ?
2. `Quirk::Sail` et `Quirk::Ballast` se posent-ils sur une recette du joueur, ou seulement sur un bâti de la faune ?
3. Où ranger une pièce : dans la recette (format 3, codes inconnus refusés) ou à côté, avec la robe ? Oreilles et cornes demandent-elles un format 4 ?
4. *Répondu plus haut (27/12) :* le poids tient, l'équilibre casse en premier.
5. Une peau de vol sur un marcheur : possible en couvée, ou seulement à La Trame ?
6. `traits_of(espèce)` : peut-on dire en trois clés au plus ce qu'une espèce porte, depuis `Quirk`, `Front`, `Tail`, `Cover` et `Motif` ?
7. La cuirasse : la rendre visible par des anneaux, des plaques de peau, ou les deux ?
8. Vessie, jarrets et corps fin ne se distinguent pas de la mère sur la planche « avant ». La version en cours les rend-elle visibles à 4 m ?
9. *Répondu plus haut (27/12) :* la peau de vol sort, les cornes attendent ; la voix empruntée et le dos moussu entrent.
