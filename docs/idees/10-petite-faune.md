# Petite faune d'ambiance (phase créature)

Insectes, vers, petits nageurs et volants lointains. Rien de jouable, tout réagit à la créature.

- **Nuée de moucherons en colonne** — un nuage sombre de points qui oscille au-dessus d'un tronc ou d'une flaque, et se disperse en éventail quand la créature s'approche, puis se reforme en quelques secondes. Effet en jeu : fuite radiale avec inertie autour de la créature. Coût : faible. Phase : créature.
- **Collemboles sur le film d'eau** — petits points qui glissent à la surface des flaques, portés par la tension superficielle, et s'écartent des pas. Effet en jeu : décor seulement, ondes minuscules au passage. Coût : faible. Phase : les deux.
- **Vers annelés de la vase** — tortillons qui sortent de la vase en ondulant, puis s'enfoncent au moindre appui. Effet en jeu : la surface se déforme et se referme sous la créature. Coût : faible. Phase : créature.
- **Larves qui remontent respirer** — des points translucides montent en spirale vers la surface d'une mare puis replongent. Effet en jeu : décor seulement. Coût : faible. Phase : les deux.
- **Copépodes en bancs lumineux** — minuscules crustacés qui pulsent une lumière bleue-verte. Dans le noir, ils éclairent la créature de près. Effet en jeu : ils s'éteignent en vague à l'approche, puis se rallument derrière elle. Coût : moyen (particules émissives, un seul pool). Phase : les deux. Cohérent avec « la lumière vient du vivant ».
- **Libellules lointaines** — silhouettes en vol au-dessus des lacs, trajectoires en huit. Effet en jeu : décor seulement, certaines se posent sur une branche si la créature reste immobile. Coût : faible (sprites animés en billboard). Phase : créature.
- **Papillons de nuit attirés** — un petit groupe tourne autour de la lumière de la créature, sans se poser. Effet en jeu : la lumière du vivant attire les insectes, la créature gagne un halo vivant. Coût : faible. Phase : créature.
- **Fourmis de sel le long de la saumure** — lignes blanches de cristaux transportés, en file ininterrompue sur le bord des bassins. Effet en jeu : décor seulement. Coût : faible (texture de trajectoires). Phase : les deux.
- **Grillons de crevasse** — une stridulation régulière qui se tait par zones quand la créature passe, puis reprend. Effet en jeu : le silence local signale la présence de la créature. Coût : faible (son et déclencheurs de zone). Phase : créature.
- **Bousiers et boulettes de fibres** — des coléoptères roulent des boules de matière végétale sèche sur des pistes tracées dans la terre. Effet en jeu : décor seulement, les pistes restent visibles. Coût : faible. Phase : créature.
- **Coléoptères à élytres irisées** — carapaces dont la couleur change selon l'angle de vue, sans lumière directe. Effet en jeu : décor seulement. Coût : faible (un shader de film mince déjà utile pour l'eau). Phase : les deux.
- **Vers tubicoles des sables** — tubes de sable dressés au sol qui se rétractent avec un petit cliquetis au passage de la créature, puis ressortent. Effet en jeu : rétraction et son. Coût : faible. Phase : créature.
- **Ctenophores translucides** — petites méduses à reflets arc-en-ciel qui dérivent dans l'eau et se contractent en s'éloignant de la créature. Effet en jeu : fuite en impulsion. Coût : moyen (transparence et réfraction légère). Phase : les deux.
- **Ourses d'eau des flaques** — minuscules animaux à huit pattes, visibles seulement en gros plan sur les mousses humides. Effet en jeu : décor seulement, sprite de détail sans physique. Coût : faible. Phase : les deux. Inspiration réelle, forme générique.
- **Oiseaux de mer en vol lointain** — bandes de silhouettes sur la falaise ou sur la mer, en vol circulaire. Effet en jeu : décor seulement, la bande s'éparpille si la créature crie ou s'agite. Coût : moyen (flocking simple, LOD à distance). Phase : créature. Licence artistique : oiseaux survivant 4 000 ans, plausible avec un climat devenu sauvage.
- **Chauves-souris du crépuscule** — vol erratique près des arbres au coucher du soleil, émission d'un clic ultrasonore que la créature peut entendre en son. Effet en jeu : le clic indique une zone libre. Coût : moyen (son et trajectoires simples). Phase : créature.
- **Alevins en banc** — centaines de petits poissons argentés qui tournent comme un seul corps dans une mare peu profonde. Effet en jeu : le banc se scinde autour de la créature puis se reforme. Coût : moyen (boids en GPU ou en CPU à petit nombre). Phase : les deux.
- **Cloportes des ruines** — petits crustacés terrestres qui grimpent sur le béton et les vestiges de métal, et s'enroulent en boule au contact. Effet en jeu : s'enroulent et roulent loin de la créature. Coût : faible. Phase : créature.
- **Chenilles au fourreau de verre** — larves qui se bâtissent un étui avec des fragments de verre et de céramique, traînant sur les pierres. Effet en jeu : décor seulement. Coût : faible. Phase : les deux. Le verre dure 4 000 ans, l'idée est donc crédible.

## Mes 5 préférées

- **Nuée de moucherons en colonne** : un seul système de particules, une fuite radiale et deux paramètres, et le joueur voit tout de suite que la créature est là.
- **Vers annelés de la vase** : la déformation de normale suffit à donner de la vie au sol, sans nouvel objet à afficher.
- **Copépodes en bancs lumineux** : ils lient la faune à la règle « la lumière vient du vivant » et s'éteignent en vague, un effet très lisible pour un coût moyen.
- **Cloportes des ruines** : ils réagissent au contact, leur réaction est lisible et ils donnent un rôle aux vestiges sans les rendre macabres.
- **Chenilles au fourreau de verre** : décor pur, très peu coûteux, et le matériau (verre) est crédible à 4 000 ans.
