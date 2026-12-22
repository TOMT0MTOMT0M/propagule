# 23 : Comportements vivants (quand il ne se passe rien)

- **Rétraction à l'ombre** — une ombre passe au-dessus du champ, les cellules se resserrent en boule en une demi-seconde, puis s'étalent doucement. Effet en jeu : signal de présence lisible, sans UI. Coût : faible. Phase : cellule.
- **Sonde du flagelle** — une cellule tourne lentement vers une particule proche, son flagelle se tend, puis elle reprend sa route après un délai irrégulier. Effet en jeu : décor seulement. Coût : faible. Phase : cellule.
- **Pseudopode hésitant** — une cellule étire un fin prolongement vers une particule, le rétracte si rien ne vient, puis retente. Effet en jeu : décor seulement. Coût : faible. Phase : cellule.
- **Hésitation de membrane** — après un choc, la cellule marque une pause de quelques dixièmes de seconde avant de repartir. Effet en jeu : retard de déplacement après collision, sans changer la physique. Coût : faible. Phase : cellule.
- **Sommeil lumineux** — la cellule au repos ralentit, sa lueur baisse d'un cran, sa forme se détend. Elle se réveille quand une cellule voisine s'agite. Effet en jeu : vitesse réduite au repos, lueur utilisable comme repère. Coût : faible. Phase : cellule.
- **Valse de paire** — deux cellules tournent l'une autour de l'autre, se séparent, reviennent, sans jamais se toucher vraiment. Effet en jeu : décor seulement. Coût : faible. Phase : cellule.
- **Essai répété contre un débris** — une cellule coincée contre un grain pousse, recule, pousse encore, avant de contourner. Effet en jeu : décor seulement, mais la cellule évite visuellement les obstacles. Coût : moyen. Phase : cellule.
- **Battement de colonie** — une chaîne de cellules se contracte à intervalles irréguliers, comme si elle respirait. Effet en jeu : décor seulement. Coût : faible. Phase : cellule.
- **Rejet de grain** — la membrane se soulève localement et expulse une particule de détritus, en un petit geste. Effet en jeu : décor seulement. Coût : faible. Phase : cellule.
- **Orbite autour d'une lueur** — des cellules dérivent en cercle autour d'un point bioluminescent, comme attirées sans l'être. Effet en jeu : décor seulement ; attraction visuelle légère de la lumière (licence artistique). Coût : faible. Phase : cellule.
- **Tête qui se tourne** — une créature tourne la tête vers un bruit ou un mouvement lointain, reste figée une seconde, puis reprend son activité. Effet en jeu : oriente le regard vers le joueur ou la cible la plus proche. Coût : faible. Phase : créature.
- **Hésitation au bord** — devant une pente trop raide ou une flaque profonde, la créature s'arrête, un pied en l'air, puis choisit de contourner ou de passer. Effet en jeu : pause de 0,5 à 1,5 s avant un franchissement difficile. Coût : faible. Phase : créature.
- **Toilettage** — la créature passe une patte sur le museau, frotte une tache de boue, qui s'estompe peu à peu sur le pelage. Effet en jeu : décor seulement. Coût : moyen (shader de salissure à faire réagir au geste). Phase : créature.
- **Jeu avec un galet** — la créature pousse un galet ou une coquille du bout de la patte, le rattrape, le relâche. Effet en jeu : objet physique réutilisable pour d'autres usages. Coût : moyen. Phase : créature.
- **Sommeil en boule** — la créature s'allonge, la queue repliée, son ventre monte et descend lentement. Elle ne réagit qu'aux bruits forts. Effet en jeu : détection réduite pendant le sommeil. Coût : faible. Phase : créature.
- **Banc qui se resserre** — un petit groupe de créatures se rapproche d'un point, puis se redistribue. Chaque individu suit ses voisins, sans chef. Effet en jeu : décor seulement. Coût : moyen. Phase : créature.
- **Fuite en panique** — à une secousse, le groupe part dans toutes les directions par à-coups, puis se regroupe à distance. Effet en jeu : réaction lisible au joueur ou à un prédateur. Coût : moyen. Phase : créature.
- **Parade** — un individu étale ses filaments, tourne sur lui-même devant un autre, puis se range. Effet en jeu : décor seulement ; geste répété et sobre (licence artistique sur le sens du geste). Coût : moyen. Phase : créature.
- **Regard en vague** — dans un groupe, les têtes se tournent vers le même point les unes après les autres, comme une onde. Effet en jeu : décor seulement, signal d'alerte visible. Coût : faible. Phase : créature.
- **Reniflage avant de manger** — avant d'ingérer un objet, la créature baisse la tête, renifle, puis mange ou recule. Effet en jeu : petit délai avant l'ingestion, qui laisse le temps de voir l'objet. Coût : faible. Phase : créature.

## Mes 5 préférées

- **Rétraction à l'ombre** : une seule ligne de shader et un signal de présence qui se lit sans UI.
- **Sommeil lumineux** : coût faible, et la lueur qui baisse donne un repère visuel utile dans le noir.
- **Toilettage** : la boue qui s'efface au geste est un effet très visible pour un coût maîtrisé.
- **Sommeil en boule** : détection réduite gratuite pour le gameplay, et la respiration rend la créature crédible.
- **Fuite en panique** : le groupe qui se disperse puis se regroupe donne un signal de danger lisible pour le joueur.
