# Décisions de design

Tom a délégué ces choix le 22/12/2026 : « les agents choisissent ce qui est le plus logique et le mieux ». Chaque décision ci-dessous suit la recommandation de l'agent qui a étudié la question. Toutes restent révisables par Tom.

| # | Question | Décision | Source |
|---|---|---|---|
| 1 | Par quelle phase commencer ? | La phase cellule (décision de Tom lui-même). | Tom |
| 2 | À plusieurs, quel mode par défaut ? | Une même lignée, un corps par joueur. Les lignées rivales sont une option de session. | `phase-cellule.md` §9 |
| 3 | Que perd-on à la mort ? | Ce qui n'a pas été transmis par division. On reprend une cellule sœur. | `phase-cellule.md` §7 |
| 4 | Où s'arrête le jalon 1 ? | Au quatrième palier. La grappe pluricellulaire et le final commun se prototypent à part. | `phase-cellule.md` §6 |
| 5 | Comment obtient-on un organite ? | Par le vécu : une épreuve ouvre des ébauches, on en garde une à chaque division. Ni achat ni pièce ramassée. | `phase-cellule.md` §4 |
| 6 | Qui peut manger qui ? | La fenêtre des bouches : ni trop gros ni trop petit. Elle protège les arrivants et laisse une place aux petits. | `phase-cellule.md` §4 et §9 |
| 7 | Comment pilote-t-on la cellule ? | Par direction voulue : la cellule active ses propulseurs pour s'orienter. Une cellule mal équilibrée dérive. | spec 001 |
| 8 | Version de Godot | 4.7.2, gdext 0.5.6. | ADR 0001 |
| 9 | Code de Thrive | Aucun portage ni copie tant que la question Steam n'est pas réglée. | ADR 0003 |
| 10 | Steam et GPL | Aucune crate du jeu ne dépend de Steamworks ; un petit programme séparé parlera à Steam. | ADR 0003 |
| 11 | Cible de rendu | Photoréaliste et jouable : 60 images/s en 1080p sur une RTX 3060 Ti (décision de Tom lui-même). | Tom |
| 12 | Où vivent les documents de design ? | Dans `docs/propositions/`. | orchestrateur |
| 13 | Où se passe le jeu ? | Sur la vraie Terre, après les humains : côtes et reliefs remodelés, retour du froid par endroits. Un monde plausible, fondé sur la science (décision de Tom lui-même). | Tom, `monde.md` |
| 14 | Le lieu de départ compte-t-il ? | Oui. On choisit où naître sur la Terre, et l'eau, la nourriture et les dangers ne sont pas les mêmes d'un site à l'autre (décision de Tom lui-même). | Tom, `monde.md` |
| 16 | Qu'est-il arrivé à la Terre ? | En 2200, une énorme explosion nucléaire. La nature a repris le dessus : il reste des vestiges, pas des villes (décision de Tom lui-même). | Tom, `monde.md` |
| 17 | Y a-t-il un lieu caché ? | Oui : le site de l'explosion, où vit une vie étrange, adaptée aux radiations. Lieu inventé, à découvrir (décision de Tom lui-même). | Tom, `monde.md` |
| 18 | Quelle vue ? | Phase cellule : vue de dessus, comme sous un microscope. À partir de la phase créature : troisième personne, derrière la créature (décision de Tom lui-même). | Tom |
| 19 | Que voit-on dans les zones sombres ? | De la bioluminescence, comme dans les abysses réels : organismes qui émettent leur propre lumière, bactéries pigmentées, lueurs colorées. C'est la source de lumière et de couleur des milieux sans soleil (décision de Tom lui-même). | Tom, `monde.md` |
| 20 | Que coûte la mort ? | Seulement ce qui n'a pas été mis à l'abri par une division, et non un palier entier. | `boucle-de-jeu.md` |
| 21 | Continuer à manger après le palier ? | Oui, c'est un risque volontaire qui donne un choix d'organite en plus. | `boucle-de-jeu.md` |
| 22 | L'effort (poussée brève) | Disponible dès le début. | `boucle-de-jeu.md` |
| 23 | Classement de fin de phase | Entre lignées rivales seulement. | `boucle-de-jeu.md` |
| 24 | Prédateurs et espèces par site | Régler le modèle pour qu'il y ait des chasseurs partout et un minimum d'espèces garanti ; le texte du monde fait foi. | orchestrateur |
| 25 | Abysses | Noir profond avec lueurs au fond comme sur la capture de la traînée ; éclair d'alarme adouci pour qu'on voie la silhouette ; tapis colorés à la saturation actuelle. | orchestrateur |
| 26 | Son | Direction validée par Tom ; rendu à refaire pour qu'il paraisse enregistré et non générique ; passage de palier raccourci ; changement de tonalité à chaque palier gardé. | Tom |
| 39 | Météo et événements rares | Météo selon les régions (pluie, tempête, orage, neige réaliste, brouillard) avec des conséquences de jeu (flaques où boire, froid, traces dans la neige) et des événements rares (aurore, étoiles filantes, météorite). L'état du temps est quelques nombres, séparés du rendu, lus par les autres systèmes (décision de Tom lui-même). | Tom |
| 38 | Polices | Polices libres et récentes : deux ou trois de titre, une de texte lisible et un peu originale. La licence SIL OFL 1.1 est admise pour les polices (en plus des licences déjà admises), vérifiée à la source et notée dans `THIRD_PARTY.md`. | Tom / orchestrateur |
| 36 | Le guide | Le bandeau de conseils devient un guide présent tout le jeu : il dit quoi faire au bon moment et commente ce qui se passe, d'après les vrais événements ; il s'espace quand le joueur sait déjà, et peut se couper (décision de Tom lui-même). | Tom |
| 37 | Voix des créatures | Voix générée de façon procédurale d'après le corps, le régime, l'état et un peu de hasard. Piste retenue par défaut : modèle physique source-filtre, léger et temps réel, plutôt qu'un modèle appris (données, poids, pilotage) ; à confirmer par l'étude. | Tom / orchestrateur |
| 34 | Capacités déduites du corps | La recette contient des os, des muscles, des voiles, des griffes et des organes, jamais « peut voler » : les capacités se calculent par bilans en entiers ; l'animation est une cinématique inverse réglée par les muscles. Le vol se décide par puissance disponible contre puissance requise, avec une générosité de 1,2. | orchestrateur |
| 35 | Justification des corps étranges | 4 000 ans ne suffisent pas : on l'assume. La lignée repart de la cellule du joueur, sous une pression extrême, et le site irradié permet des transferts de gènes (licence artistique assumée). | orchestrateur |
| 33 | Déblocages et complétion | Système de déblocage à deux étages : pendant la partie, et gardé pour les parties suivantes. On débloque en mangeant, en chassant, en explorant, par exploits : parties du corps, cosmétiques, sons et cris, facultés. Un écran de collection montre la complétion. Aucun achat ; les déblocages permanents élargissent les choix, pas la puissance (demande de Tom, garde-fous de l'orchestrateur). | Tom |
| 32 | Étrangeté de l'an 6200 | La science sert de socle, mais la faune doit être dystopique et étrange : formes et mutations qu'on ne voit pas aujourd'hui, plaisantes à incarner. On assume l'exagération (4 000 ans, c'est court) et on la justifie par le monde (décision de Tom lui-même). | Tom |
| 31 | Corps des créatures | Vrai système d'os et de muscles, fondé sur la biomécanique réelle ; la marche et les animations en découlent ; chaque créature développe des compétences selon son corps (creuser, sauter, nager, voler ; le vol et la nage en priorité) (décision de Tom lui-même). | Tom |
| 30 | Multijoueur mis de côté | On peaufine le solo d'abord. Le multijoueur viendra après : il remplace les bots de la partie solo par de vrais joueurs, sans changer le gameplay. Aucun travail réseau d'ici là ; on garde seulement l'architecture (règles dans le serveur local, déterminisme) pour que l'ajout reste simple (décision de Tom lui-même). | Tom |
| 27 | Détail selon la taille | Ce qu'on affiche dépend de la taille de la créature : petite, on voit le pollen, les grains, les insectes ; grande, on ne les génère plus et on charge le lointain à la place (décision de Tom lui-même). | Tom |
| 28 | Recette des créatures | Yeux, bouche, narines, doigts, muscles et crêtes entrent dans la recette génétique (format 2 de `creature_core`) ; les motifs de peau par réaction-diffusion deviennent la méthode officielle. | orchestrateur |
| 29 | Ouverture | Montrée en entier à la première partie, puis seulement les dix dernières secondes ; la vue de l'espace suit le site choisi. | orchestrateur |
| 15 | Style de l'interface | « Membrane » : verre épais, arrondi et organique, qui rappelle les cellules. Rien qui évoque la glace (décision de Tom lui-même). | Tom, `hud-dev.md` |

## Reste à Tom, parce que personne d'autre ne peut le faire

- Écrire lui-même à l'équipe de Thrive s'il veut un jour reprendre leur code : leur projet refuse les messages rédigés par une IA.
- Faire relire la question GPL et Steam par un juriste avant toute sortie commerciale.
- Vérifier que les noms d'organites ne sont pas déjà pris par un autre jeu avant de les figer.
