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

## Le jeu complet et la créature jouable (22/12/2026)

Prises au nom de Tom, à sa demande d'inventer librement. Toutes : **provisoire, à valider par Tom**. Sources : [le-jeu-complet.md](le-jeu-complet.md) et [spec 008](../specs/008-creature-jouable.md).

| # | Question | Décision | Statut |
|---|---|---|---|
| 40 | Quel arc pour le jeu entier ? | Cinq âges à nous : la Goutte, le Souffle, l'Écho, l'Empreinte, l'Autre. Ils remplaceraient tribu, civilisation et espace du plan d'origine. Seuls les deux premiers sont à faire maintenant. | provisoire, à valider par Tom |
| 41 | Quel est le but de l'âge créature ? | Planter trois souches (familles qui vivent sans nous) dans trois milieux différents, puis traverser la Disette, la mauvaise saison du site. | provisoire, à valider par Tom |
| 42 | Comment change-t-on de corps ? | Par la couvée : trois petits, on devient l'un d'eux. Les premières couvées se font sans partenaire. Voler, nager ou creuser arrive par le corps, jamais par un déblocage. | provisoire, à valider par Tom |
| 43 | Que coûte la mort d'une créature ? | Ce qui n'a pas été transmis à la dernière couvée ; on reprend un descendant. Sans descendant, un œuf dormant éclôt une saison plus tard : jamais de fin de partie sèche. | provisoire, à valider par Tom |
| 44 | Quelle dureté ? | Danger annoncé au moins 1,5 s avant ; au plus deux menaces pressantes à la fois en Calme et en Vive, règle affichée ; aucune limite en Rude. | provisoire, à valider par Tom |
| 45 | Que montre l'écran en permanence ? | Le souffle seul ; faim, soif et chaleur se lisent sur le corps, leur jauge n'apparaît que sous 40 %. | provisoire, à valider par Tom |
| 46 | Quel lien entre les humains et l'IA ? | Leur propre IA, le Legs, dort gravée dans des plaques de verre, les Lamelles, croisées dès la phase cellule. Gravée avant 2200, elle ignore ce qui s'est passé. | provisoire, à valider par Tom |
| 47 | Comment finit le jeu ? | L'espèce crée l'Autre : c'est la dernière division, et l'on choisit lequel des deux on devient. L'Autre peut ensuite tenir une lignée rivale, réglée sur notre façon de jouer, sans avantage. | provisoire, à valider par Tom |
| 48 | Comment sauvegarde-t-on ? | Automatique, trois lignées en cours, écrite par le serveur Rust, deux copies précédentes. Ancienne version : migrer, sinon garder la lignée et régénérer le paysage. | provisoire, à valider par Tom |
| 49 | Quel menu ? | Reprendre, Nouvelle lignée, La Strate, Options, Crédits, Quitter, sur le dernier gîte en fond ; à la première ouverture, on va droit au jeu. | provisoire, à valider par Tom |
| 50 | Quelle musique ? | Un motif de quatre notes qui évolue d'âge en âge ; le danger enlève de la musique au lieu d'en ajouter. | provisoire, à valider par Tom |
| 51 | Quelle première tranche de créature ? | La première nuit, en dix minutes : trouver un gîte, pondre, choisir son petit à l'aube. Règles planes en Rust, le relief ne sert qu'à l'affichage. | provisoire, à valider par Tom |
| 52 | Comment passe-t-on de la cellule à la créature d'ici la grappe ? | Un Étiage court au quatrième palier, puis la première inspiration ; la forme de la cellule règle le corps de départ. La grappe s'insérera plus tard. | provisoire, à valider par Tom |

## 53. Passage à Godot 4.8 (demande de Tom, nuit du 22/12/2026)

Tom demande de passer à la dernière version de Godot pour le rendu (ombres de contact, occlusion ambiante à rebonds multiples, chargement progressif des textures). Godot 4.8 stable est sorti le 10/12/2026 (vérifié : l'archive existe sur le dépôt officiel `godotengine/godot`, 70 Mo). Le pont est compilé pour l'API 4.7, qui tourne dans 4.8 sans changement selon la règle de compatibilité de godot-rust.

Méthode : après la vague en cours (les agents utilisent 4.7.2), essai sur une branche à part `essai/godot-4.8`, 4.8 installé à côté de 4.7.2 dans `T:\tools\godot\`. Mêmes captures avant/après, journaux lus. Si tout se lance et que le rendu n'est pas moins bon : on bascule (CLAUDE.md, scripts, essaim.md). Sinon on reste en 4.7.2 et on note pourquoi. Ça ne remplace pas l'assemblage : les deux se font.

## Assemblage du jeu (22/12/2026)

Choix faits pendant l'assemblage, voir la [spec 010](../specs/010-assemblage.md). Toutes : **provisoire, à valider par Tom**.

| # | Question | Décision | Statut |
|---|---|---|---|
| 54 | Quelle taille pour la première créature ? | Environ 19 kg, patte de 50 cm, robe ambre comme la cellule ; la chasseuse pèse environ 50 kg. | provisoire, à valider par Tom |
| 55 | Que se passe-t-il à la mort, sans couvée ? | On repart de la rive de départ avec le même corps, et 30 s sans chasseuse. | provisoire, à valider par Tom |
| 56 | Que se passe-t-il après l'aube ? | Un jour de plus, 15 % plus froid à chaque fois, tant que la suite de l'âge n'existe pas. | provisoire, à valider par Tom |
| 57 | Combien dure la première journée ? | Dix minutes, dont la nuit ; dormir au gîte la fait passer en vingt secondes. | provisoire, à valider par Tom |

## Vol et plongée (22/12/2026)

| # | Question | Décision | Statut |
|---|---|---|---|
| 58 | Comment empêcher le vol d'annuler la chasseuse ? | Elle ne suit pas un corps en vol : elle guette à la berge la plus proche puis devant le gîte, 25 s chacun. Pluie forte et vent renchérissent le battement. Voir la spec 010. | provisoire, à valider par Tom |

## Kyste et lignées (22/12/2026)

| # | Question | Décision | Statut |
|---|---|---|---|
| 59 | Quand s'ouvre le Kyste ? | À l'abri (rien à transmettre, aucune ébauche en attente), une fois par palier ; on déplace et range, on n'achète rien. | provisoire, à valider par Tom |
| 60 | Comment garder trois lignées ? | Une partie enregistrée par lignée de départ. | provisoire, à valider par Tom |

## Portée et dangers de la rive (22/12/2026)

| # | Question | Décision | Statut |
|---|---|---|---|
| 61 | Que choisit-on à l'aube ? | Un petit sur trois : une différence chacun, un gain et un prix, en pour cent ; le premier répond à la façon de jouer. | provisoire, à valider par Tom |
| 62 | Comment offrir la première mort ? | On se relève sur place, une fois par partie, réserves à moitié, la cause dite. | provisoire, à valider par Tom |
| 63 | Dans quel ordre viennent les dangers ? | Jour 1 la Coureuse, jour 2 la maladie et l'Affût, jour 3 la chaleur et l'Aplomb. Les deux nouveaux chasseurs restent endormis tant qu'ils ne sont pas dessinés. | provisoire, à valider par Tom |

## Image et chargements (22/12/2026, direction technique)

| # | Question | Décision | Statut |
|---|---|---|---|
| 64 | Quelle netteté par défaut sur la rive ? | Rendu natif (100 %) avec le détail « élevé », au lieu de 67 % agrandi ; repli à 77 % si la mesure ne tient pas 60 images/s. Menu « Image » : netteté et détail séparés. | provisoire, à valider par Tom |
| 65 | Où vit le précalcul ? | Dans `godot/bake/` (cache disque à clés, étapes de chargement, chauffe des shaders) ; l'habillage de l'écran reste à l'interface. | provisoire, à valider par Tom |

## Demandes de Tom du 22 décembre : éditeur de créature, parties différentes

Les lignes 66 et 70 sont des demandes de Tom ; les autres sont les choix faits pour y répondre. Voir les specs [011](../specs/011-la-trame-editeur-de-creature.md) et [012](../specs/012-la-donne-tirage-par-partie.md).

| # | Question | Décision | Statut |
|---|---|---|---|
| 66 | La première créature est-elle imposée par la cellule ? | Non : la cellule pèse (régime, par exemple), mais un vrai éditeur s'ouvre à la sortie de l'eau. On choisit herbivore ou omnivore, où poser la bouche, où poser les yeux, et chaque choix change une règle. L'éditeur fabrique squelette et muscles, avec une animation calculée du corps qui se construit. | demande de Tom |
| 67 | Quelle forme prend cet éditeur ? | « La Trame », entre l'Étiage et la première inspiration. Pas de catalogue de pièces : on déplace des points de sens sur un corps entier, les chiffres se mesurent sur la géométrie. Monnaie : l'étoffe de la cellule. Placer est gratuit ; grossir, ajouter et contredire la cellule se paient. | provisoire, à valider par Tom |
| 68 | Que donne la cellule ? | Un budget d'étoffe et des penchants : la charpente héritée, un régime et certains choix sont offerts ; aller contre reste permis, plus cher. On peut garder le corps hérité d'un bouton. | provisoire, à valider par Tom |
| 69 | Quels régimes au départ ? | Brouteur et mêle-tout. Le régime de chasse attend des proies à poursuivre. | provisoire, à valider par Tom |
| 70 | Deux parties se ressemblent-elles ? | Non : le monde peut rester le même, mais ni les créatures ni les événements. Beaucoup de calculé et d'aléatoire, toujours depuis la graine de la partie. | demande de Tom |
| 71 | Que tire-t-on, que garde-t-on ? | « La Donne » tire par partie : espèces du site, chasseurs et leurs corps, année et événement de chaque jour, places de la nourriture et des abris. Restent fixes : la Terre, les sites et leur relief, les règles, l'ordre des leçons (jours 1 à 3), une première partie douce. | provisoire, à valider par Tom |

## Chargements et options (22/12/2026, direction jeu)

| # | Question | Décision | Statut |
|---|---|---|---|
| 72 | Que voit-on pendant un chargement ? | Un rideau sombre « Membrane » : une goutte qui respire, le nom de l'étape, une barre, un conseil. Après l'Étiage, la phrase sur fond blanc passe à ce rideau, qui s'ouvre sur la rive ; le retrait progressif du blanc n'est plus joué. | provisoire, à valider par Tom |
| 73 | Que fait « Vider le cache » ? | Il efface le cache disque et les durées relevées par le chargeur (elles se refont au chargement suivant), après confirmation. | provisoire, à valider par Tom |
| 74 | La vue penche-t-elle en vol ? | Non : horizon toujours droit. L'option « pousser en avant fait piquer » confie la hauteur au stick en vol. | provisoire, à valider par Tom |
| 75 | Que fait la musique sous une forte pluie de nuit ? | Elle se laisse couvrir : la pluie forte fait taire la musique, seul le cri des créatures passe au-dessus. Pas d'effacement de la pluie pour l'instant. | provisoire (direction son), à valider par Tom à l'écoute |
| 76 | Quel son pour une étoile filante et une aurore ? | Étoile filante : une seule note de verre lointaine, très douce. Aurore : un souffle très haut, presque rien. Les deux peuvent être retirées si elles sonnent artificielles. | provisoire (direction son), à valider par Tom à l'écoute |
| 77 | La nuit, ajoute-t-on des sons ? | Non : la nuit baisse et assombrit le fond (vent, feuilles, rivière), espace la faune, laisse entendre le souffle de la créature. Seules deux espèces appellent la nuit. | provisoire (direction son), à valider par Tom à l'écoute |
| 78 | Comment sonne la construction du corps dans la Trame ? | Sans bruit de magie : petits chocs d'os accordés sur le motif (os long = grave), frottement sourd des muscles lié à la vitesse, peau qui s'assombrit, silence, puis la première inspiration. Le son se replie si le joueur relâche. | provisoire (direction son), à valider par Tom à l'écoute |
| 79 | Niveaux d'ensemble du son ? | Musique vers −24 LUFS (globe −27), rive calme −26, averse −20, cris au-dessus de tout ; la musique baisse de 5 dB sous un cri ; rien sous 32 Hz dans la cellule. | provisoire (direction son), mesuré, jamais écouté |
| 80 | La netteté à 100 % tient-elle ? | On la garde par défaut : mesurée le 22/12, l'échelle pèse peu (4,6 ms entre 67 % et 100 %), le coût est dans les 17,5 millions de triangles par image. Aucune échelle ne tenait 60 images/s pendant la mesure (machine chargée) : à refaire au calme, et alléger la géométrie. Détail : `docs/optimisation/mesures.md`. | provisoire, à valider par Tom |
| 81 | La Trame et le mini-jeu d'inspiration de l'Étiage font-ils double emploi ? | Oui : dans le jeu, l'Étiage s'arrête à la berge et l'inspiration tenue de la Trame est la première inspiration (spec 011). Le mini-jeu reste dans `ebb.gd`, joué seulement sans la Trame. | provisoire, à valider par Tom |
| 82 | Un œil unique médian (ligne du dos) est-il un choix de joueur dans la Trame ? | Oui : le cyclope est gardé. Champ étroit et aucun relief, c'est un vrai compromis et il va dans le sens de l'étrange voulu par Tom. L'écran le dit (« un seul œil »). | provisoire (direction créatures), à valider |

## Interface : écrans (22/12/2026, direction jeu)

| # | Question | Décision | Statut |
|---|---|---|---|
| 83 | Pourcentages ou nombres à l'écran ? | Pourcentages pour les traits et les comparaisons, nombres pour les décomptes d'actes (grains, proies, divisions, frôlements). Le classement du bilan montre chaque lignée en part de la meilleure (100 %). | demande de Tom (pourcentages), répartition provisoire à valider |
| 84 | Que se passe-t-il à la première ouverture ? | Le jeu choisit seul La Filante, l'allure Vive et les Basses rues ; le menu vient ensuite. | provisoire, à valider par Tom |
| 85 | Quelle cible d'images par seconde ? | Décision de Tom, 22/12 à 18 h 30 : le rendu photoréaliste passe d'abord. Plancher : 30 images/s (33,3 ms) en 1080p sur RTX 3060 Ti ; on optimise ensuite. L'ancienne cible de 60 images/s n'est plus un critère de refus d'un lot. Priorité image : réalisme du terrain et des textures. | décidé par Tom |
| 86 | Le réel ou le plaisir de jeu ? | Consigne de Tom, 22/12 : faire la part des choses. La science sert à trois choses : donner le sens d'un compromis (yeux devant = distance bien jugée, arrière aveugle), donner des rapports plausibles entre les valeurs, et donner des idées. Elle ne fixe jamais une valeur de jeu : vitesses, faim, durées, dégâts et fréquence des dangers se règlent à l'essai. Quand le réel rend le jeu lent, frustrant ou illisible, le plaisir de jeu gagne, et la fiche note l'écart. | décidé par Tom |
| 87 | Comment la Coureuse repère-t-elle le joueur, et comment lui échapper ? | Elle voit, en plus d'entendre : 16 m de jour, 7 m en pleine nuit, moitié moins si le corps est baissé, moins dans la brume et les premiers jours. Elle ne voit rien sous un couvert (houppier, dalle), sous l'eau, ni un corps baissé dans l'herbe d'au moins 30 cm ; le gîte et l'eau profonde l'écartent comme avant. Cachée, la proie ne se trouve qu'à portée d'oreille (4 m immobile, 2 m baissée) ; une piste perdue finit par un repli, pas par une nouvelle traque. Mesuré sur 360 journées simulées : + 5 % d'avertissements pour un marcheur à découvert, les deux autres chasseurs inchangés. En jeu seulement après reconstruction de la DLL. Sur l'écran : repère du gîte toujours visible dès la fin du jour, la distance n'est dite que d'aussi loin que les yeux portent (toujours au crépuscule). | provisoire, à valider par Tom |
| 88 | Comment gagner des images par seconde ? | Consigne de Tom, 22/12 à 20 h : toutes les directions passent en chantier d'optimisation. Règle absolue : ne JAMAIS réduire la qualité du jeu (image, son, règles, contenu) ; un gain n'est accepté que si la paire avant/après est identique ou meilleure à l'œil. Monter la qualité en même temps est encouragé. Moyens : faire le même travail moins cher (précalcul, cache, mise en lot, déport vers Rust ou vers la carte graphique, calcul seulement de ce qui se voit), recherche sur le web libre. Baisser une distance, une résolution, une densité ou couper un effet n'est pas une optimisation. `dir-technique` co-orchestre : elle seule mesure, tient le classement des coûts dans `docs/studio/perf.md` et valide chaque gain. | décidé par Tom |
| 89 | Comment travaille-t-on la nuit du 22 au 23 ? | Consignes de Tom : (0 h 20) le verrou de mesure est aboli, autant de fenêtres Godot que nécessaire, une seule mesure au calme à la fin ; (0 h 45) retour au workflow écrit. Donc, sans exception : une spec avant tout chantier nouveau (`/spec`), page système et décision avant toute règle, `/boucle-qualite` avec le `juge` pour ce qui se voit, `reviewer` contre la spec pour les règles et le Rust, `/verify` puis parcours avant commit, documentation dans le même commit (`/fin-de-lot`). Modèles : Opus 5.6 pour le code difficile (Rust, shaders de l'herbe et du sol, collisions, caméra, architecture de l'éditeur, `juge`, `reviewer`, débogage sur plusieurs fichiers) ; Sonnet pour documents, recherches, réglages et interface courante ; Haiku pour les recherches simples. | consigne de Tom ; remplace la règle « une fenêtre à la fois » de la charte pour cette passe |

## Éditeur de créature : squelette d'abord (23/12/2026, direction jeu)

| # | Question | Décision | Statut |
|---|---|---|---|
| 90 | Comment refaire la Trame après le retour de Tom du 22 au soir ? | Un seul écran en quatre temps guidés : Squelette, Chair et peau, Yeux et bouche, Robe. Des choix en boutons, pas de curseurs ; Échap et B reviennent d'un temps au lieu de quitter. La queue se choisit par sa longueur et son port. Bouche et yeux se visent sur la peau, dans des zones données par la règle. D'abord ce qui ne demande ni Rust ni DLL (les quatre temps, rien à travers le corps, la robe), puis le squelette, puis la pose libre. Remplace les « quatre gestes dans l'ordre qu'on veut » de la spec 011. Plan : [trame-squelette-dabord](../systemes/trame-squelette-dabord.md). | provisoire, à valider par Tom |
| 98 | Que fait la robe choisie au temps 4 ? | Elle ne change ni les sens, ni la faim, ni le prix. Elle suit la lignée, même si le joueur prend « Garder le corps hérité ». Pas de duvet sur les familles Dalle et Chapelet. Codé sur la branche locale `dir-jeu/robe-temps-4`, pas encore dans le jeu. | Provisoire, à valider par Tom |

## Collisions du décor (23/12/2026, direction monde)

| # | Question | Décision | Statut |
|---|---|---|---|
| 91 | Comment le décor arrête-t-il, ou non, une créature ? | Une seule règle procédurale, sans liste d'objets : chaque solide a une emprise ovale et une hauteur ; selon le rapport entre cette hauteur et la hauteur de hanche, il est ignoré (< 0,15), enjambé (< 0,6), monté (< 1,5, dessus assez plat) ou il arrête et l'on glisse le long (au-delà). Saut et capacités (grimpe, vol, nage) déplacent les seuils ; la faune suit la même règle. Détail : `docs/systemes/collisions-du-decor.md` | provisoire, à valider par Tom |

## Rive vivante (23/12/2026, direction jeu)

| # | Question | Décision | Statut |
|---|---|---|---|
| 92 | Comment répondre à « monde trop vide, peu de choses à faire » sur la rive ? | En deux tranches. D'abord sans règle Rust ni DLL : petites bêtes qui fuient au rayon de bruit du joueur (les allures se voient), tubercules à creuser, carcasse visible chaque jour avec ses charognards, nids, troupeau visible, ciel et eau habités. Ce décor n'est jamais une règle et ne crée aucun corps à squelette. Ensuite des règles, par une spec : proies à chasser, happer en vol, découvertes, rivaux, congénère. Plan : [rive-monde-vivant](../systemes/rive-monde-vivant.md). | provisoire, à valider par Tom |
| 93 | Avec quelle force creuse-t-on une motte de tubercule ? | Avec la force en sol meuble (`dig_soft`, calculée par la règle Rust, environ 3 à 4 s par motte pour le corps de départ) et non la force en sol normal (`dig`), qui vaut 0 pour le corps de départ de 15 kg et pour ses petits : personne n'aurait pu creuser. Une motte est de la terre soulevée, donc meuble. Aucune règle Rust changée. | Provisoire, à valider par Tom |
| 94 | Une chute comptée alors que le corps est passé sous le relief blesse-t-elle ? | Non : c'est un défaut du sol (rayon du sol parti sous la colline), pas un saut. Garde-fou dans `shore_stage._senses` en attendant la correction de la cause chez `dir-creatures`. | Provisoire, à valider par Tom |
| 98 | Où se met la caméra quand la créature s'arrête au gîte ? | Après 0,6 s d'immobilité sans toucher au regard, elle prend le cadrage du sommeil : de face, depuis l'entrée, gîte entier. Un pas ou un regard rend la main au joueur. En marche, l'œil ne passe jamais à moins d'une demi-longueur de corps plus 0,3 m. | Provisoire, à valider par Tom |

## Vitesse des corps (23/12/2026, direction créatures)

| # | Question | Décision | Statut |
|---|---|---|---|
| 95 | À quelle vitesse sprinte un corps de 18 kg ? | Entre 9 et 9,5 m/s (33 km/h) au lieu de 13,8, soit 2,8 fois sa croisière. Le nombre de Froude au sprint est plafonné en douceur à 18 : les corps rapides ralentissent beaucoup, les lents peu, à longueur de patte égale l'ordre entre les corps reste. Marche, croisière et bond sur place inchangés. La biologie admettait 13,8 m/s (moyenne d'un animal de cette masse : environ 14,8) : c'est un choix de plaisir de jeu, au titre de la décision 86. La Coureuse tirée descend jusqu'à 5 m/s pour ne pas dépasser 108 % de la pointe du joueur (vérifié pour un joueur d'au moins 5,5 m/s). Détail : [Vitesse de pointe](../systemes/creatures-pose-et-allures.md). | provisoire, à valider par Tom |
| 96 | De combien les choix de squelette et de chair changent-ils le corps hérité (éditeur, D1) ? | En proportion de l'hérité, le cran du milieu ne change rien : taille 70 / 135 %, hauteur des pattes 65 / 140 %, muscles 70 / 140 %, tronc 75 / 135 %, cuir 0 / 2 / 4 mm. Des pattes courtes gardent une garde au sol d'un sixième de la hauteur. Détail : [recette](../systemes/creatures-recette.md). | provisoire, à valider par Tom |

## Remise à plat du studio (23/12/2026, producteur, demande de Tom)

| # | Question | Décision | Statut |
|---|---|---|---|
| 99 | Comment repartir après la nuit du 22 au 23 ? | Toutes les sessions vidées, règles réécrites d'un bloc (`CLAUDE.md`, charte `docs/studio/README.md`, `.claude/essaim.md`, skills), leçons dans `docs/studio/lecons-2312.md`, check-list remise à jour et plan dans `docs/studio/session.md`. Directions en Opus 5.6 à l'effort élevé, producteur en Fable 5.2 à l'effort élevé ; une direction dirige et ne code pas. « Fini » veut dire branché dans le jeu. Une seule ronde continue vérifie HEAD ; les lots se prouvent par le barreau le moins cher. `cover.gd` revient à `dir-monde`, `godot/props/` aussi, `godot/tools/` à `dir-technique`. | Décidé par Tom pour le principe ; détail du producteur, réversible |

## Effets d'objectif (23/12/2026, direction monde)

| # | Question | Décision | Statut |
|---|---|---|---|
| 100 | Quelle force donner aux effets d'objectif ? | Flou de bougé à 90° d'obturateur et 1,8 % de la hauteur d'image au plus, au lieu des 180° de la spec 016 : au-delà, le terrain ne se lit plus en course de côté. Fond flou dès 10 m (au lieu de 60 m). La zone nette s'étend jusqu'à une chasseuse visible à moins de 45 m : l'image ne cache jamais un danger. Franges de 2 px au plus au coin, donc visibles seulement en agrandissant. Chaque effet a sa ligne dans les options vidéo. Détail : `docs/monde/effets-d-objectif.md` | Provisoire, à valider par Tom |

## Pose libre des pièces (23/12/2026, direction créatures)

| # | Question | Décision | Statut |
|---|---|---|---|
| 101 | Où le joueur peut-il poser les yeux et la bouche ? | Partout dans une zone, et plus seulement sur des lignes. Yeux : tête, cou et avant du tronc, sauf le ventre ; tout près du dessus, la paire devient un œil unique. Bouche : le milieu du dessous, de l'avant du tronc au bout du museau. Un œil posé sur le cou ou le tronc regarde de côté et la chair devant lui barre la vue : c'est le prix d'une pose loin de la tête. Même règle pour les corps hérités, donc la Dalle passe de 267 à 303° de champ, et l'Affût de 225 à 309° mais de 81 à 33° vus des deux yeux. Détail : `docs/systemes/creatures-recette.md`, « Zones de pose libre ». | provisoire |
| 102 | Quelle queue le joueur peut-il choisir ? | Aucune, courte (30 % du tronc, ou juste assez pour dépasser les ailes) ou longue (110 % du tronc, ou 135 % de l'héritée si c'est plus) ; port bas, droit ou dressé. Elle part toujours du bassin, avec la chair et les nageoires de l'héritée. Aucun bonus écrit : masse, équilibre et nage viennent du corps ; sans queue, l'éventail et la dalle perdent leur nageoire. Prix proposé à `dir-jeu` : longue 4, le reste 0. Détail : `docs/systemes/creatures-recette.md`, « Choisir la queue ». | provisoire |
| 103 | Sur combien de pattes la créature marche-t-elle ? | Deux ou quatre, pour les quatre familles. À deux pattes, les hanches avancent sous le poids, comme chez l'oiseau, et la paire de devant devient deux petits bras ; un corps ailé garde ses ailes et n'a pas de bras. Des pattes trop hautes pour un corps court sont raccourcies, sinon la bouche n'atteint plus le sol. Aucun bonus écrit. Prix proposé à `dir-jeu` : 12 si le choix change le corps. Détail : `docs/systemes/creatures-recette.md`, « Choisir les appuis ». | provisoire |
| 104 | Où l'œil et la bouche apparaissent-ils sur la peau ? | L'œil sort à la place montrée au joueur, à 5 mm près, et sur le cou et le tronc il regarde comme le disent ses sens. Des yeux hérités bougent un peu : de 3 à 9 mm en général, et ceux du tronc se tournent (Dalle, Affût). Sur la tête, la bouche garde son écart d'aujourd'hui (32 mm en médiane, 124 au pire) : la corriger déplacerait celle de tous les corps existants, et le shader peint la fente jusqu'au museau. À reprendre avec ce shader si la visée de la bouche paraît fausse en jeu. | provisoire |

## Prix du squelette et de la chair (23/12/2026, direction jeu)

| # | Question | Décision | Statut |
|---|---|---|---|
| 105 | Que coûtent les choix de squelette et de chair (éditeur) ? | Étoffe : grand corps 18, pattes longues 16, muscles forts 16, corps rond 6, tout le reste 0. Faim : grand + 8 %, long + 2 %, fort + 3 %, sec + 3 % ; petit − 4 %, court − 1 %, fin − 1 %, rond − 3 %, sans jamais passer sous la faim du corps hérité. 100 d'étoffe paie deux choix forts, 130 en paie quatre. Le cuir est gratuit parce qu'il ne protège encore de rien. Détail : [la Trame](../systemes/la-trame.md). | provisoire, à valider par Tom |

## Monde ouvert (23/12/2026, direction monde)

| # | Question | Décision | Statut |
|---|---|---|---|
| 106 | Quelle taille pour le monde d'un tenant ? | Toute la Terre de l'an 6200, celle du globe, condensée à 64 × 32 km : tour du monde en 2 h 40 de course, un biome en 5 à 15 min. L'échelle 1 demanderait 70 jours ; une région vraie n'aurait qu'un ou deux biomes. Les dix lieux deviennent des régions à leur vraie place. Planchers d'arbres, de recoins et d'abris par biome. Détail : [spec 017](../specs/017-monde-ouvert.md). | Validé le 23/12 : Tom laisse le producteur juger ; jugé suffisant (voir note sous le tableau) |
| 111 | Le monde est-il un vrai globe ou une carte plane ? | Carte plane qui boucle d'est en ouest, pôles fermés par la banquise ; la sphère n'est que la vue de l'espace (globe, outil satellite). Un vrai globe de 64 km de tour mettrait l'horizon à 100 m pour un œil à 55 cm et obligerait à réécrire relief, herbe, collisions, marche et règles, qui supposent un sol plat. Courbure de l'horizon à l'affichage : essai possible plus tard. | Validé par Tom le 23/12 |

**Note sur la décision 106 (producteur, 23/12).** 64 × 32 km font 2 048 km², dont environ 500 à 600 km² de terres (la Terre est émergée à 29 %, un peu moins avec la mer de l'an 6200), soit une cinquantaine de km² par lieu de naissance, un carré de 7 km de côté. C'est suffisant ; le risque est l'inverse, trop de terres à remplir avec la densité demandée. Les océans aident : ils n'ont rien à remplir. Tom autorise d'ajouter de la mer et des lacs si besoin : à utiliser pour réduire les terres à remplir, pas pour gagner de la place. Conséquence pour les lots : remplir d'abord une région autour de deux lieux voisins, juger la densité, puis étendre.

## Espèces du monde (23/12/2026, direction créatures)

| # | Question | Décision | Statut |
|---|---|---|---|
| 107 | Combien d'espèces, et comment lit-on leur danger ? | 40 espèces au plus sur la planète, 8 chargées à la fois, tirées du même système que la créature jouée. Cinq niveaux, de −2 à +2 autour du joueur, lisibles dans le corps (taille, armes, organes, posture) et jamais affichés en chiffre. Une espèce dont la peau n'est pas prête n'apparaît pas. Spec 018. | provisoire ; nombres à mesurer (lot E1) |

## Espèces du monde, les règles (23/12/2026, direction jeu)

| # | Question | Décision | Statut |
|---|---|---|---|
| 108 | Comment les espèces vivent-elles et évoluent-elles autour du joueur ? | Une seule histoire `eco_sim` pour la planète, 8 × 4 provinces, quatre espèces au moins par province de terre. Un cran toutes les trois couvées du joueur ; chaque espèce suit à son pas, à deux crans d'écart au plus ; le danger grandit en s'éloignant du lieu de naissance. Spec 018, section 5. | provisoire, à valider par Tom |
| 109 | Que fait-on avec une espèce amicale ? | On gagne sa confiance par des actes (calme, nourriture laissée, protection), sans dialogue ni dressage. Elle montre l'eau et les plantes, puis accompagne et donne l'alerte, puis prête son gîte. | provisoire, à valider par Tom |
| 110 | Que deviennent lieu de départ, rivales, jour tiré et bilan dans un monde d'un tenant ? | Le globe choisit où naître, puis montre ce qu'on a parcouru. Les trois rivales deviennent des espèces. L'événement du jour vaut pour la province du réveil. Le bilan n'arrête plus la partie après la cellule : une page courte à chaque couvée. | provisoire, à valider par Tom |
| 112 | Que change le climat pour une espèce, et pour le joueur ? | Il borne le corps des espèces (masse, graisse, fourrure, extrémités) sans le fixer. Une bête ne quitte pas son climat : un compagnon s'arrête à la frontière de son aire. Le joueur passe partout : sa chaleur varie deux fois plus vite au plus, son corps y change 30 %, aucun biome n'est fermé. Spec 018, règles 37 à 39. | demande de Tom (climat) ; chiffres provisoires, à valider |
| 113 | Où vivent les espèces de l'eau, et que risque-t-on à boire ou à nager ? | Eau douce, côte, mer proche ; 12 espèces au plus, en plus des 40 de terre ; certaines sortent sur la berge ou sont amphibies. Boire est sûr dix secondes, puis une chasseuse d'eau peut s'annoncer. Plus de 30 m en eau profonde est un risque annoncé. Lot à part, après la faune terrestre. Spec 018, règles 40 à 46. | demande de Tom (espèces de l'eau) ; règles provisoires, à valider |
| 114 | Que faire quand les règles du tirage se contredisent ? | Le climat l'emporte sur le partage entre voisines : deux provinces trop différentes n'ont aucune espèce commune. Une petite proie reste toujours plus faible que nous. La plus forte du lieu de naissance est chasseuse ou territoriale. Un abri arrête même la bête la plus forte, l'eau non. Spec 018, règles 18, 21 et 24. | provisoire, à valider |
| 115 | La phase cellule est-elle tirée elle aussi ? | Oui : corps, matière, nuance et caractère des cellules sauvages, corps, couleur et nom des rivales sortent de la graine. Les rôles (proie, concurrente, menace) restent garantis à chaque palier. La mare fixe ne sert plus que de preuve. Spec 021. | règle de Tom, étendue par le producteur ; chiffres provisoires |
| 116 | Quelle part des terres doit rester praticable, si le relief devient plus franc ? | 70 % des terres sous 20° de pente, au lieu de 80 %, pour laisser place à de vraies crêtes et vallées. En échange : entre deux lieux de naissance voisins, il existe toujours un chemin sous 20° ; aucun passage obligé ne dépasse 30°. Spec 017, retouches du lot 1. | proposé par `dir-monde`, tranché par le producteur le 23/12 ; provisoire, à valider par Tom sur l'image de la région pilote |
| 117 | Peut-on tout escalader ? | Non. Le monde a aussi des reliefs raides qu'on ne franchit pas à pied : falaises, canyons, gorges, escarpements, parois. Ils servent de barrières et de repères, comme dans le réel. Règle de marche, pour notre créature comme pour la faune : jusqu'à 30° on marche ; de 30 à 40° on monte lentement et ça coûte ; au-delà de 40° on ne monte plus, et on glisse si on s'y engage. Ces seuils sont provisoires, à caler sur la recherche `docs/references/reliefs-raides.md`. La décision 116 tient : un chemin doux relie toujours deux lieux de naissance voisins. Piste notée, non décidée : grimper comme capacité qu'on gagne par l'évolution (griffes, ventouses). | demande de Tom du 23/12 (« il y a des endroits très raides qu'on ne peut pas escalader, et c'est normal ») ; seuils choisis par le producteur, provisoires |
| 118 | La pente change-t-elle l'élan ? | Oui, en continu, dans le sens du déplacement. En montée : moins vite, moins d'accélération, plus de souffle dépensé. En descente : jusqu'à 1,3 fois la vitesse du plat. L'élan reste quand on lâche la commande, et la masse compte au démarrage et au freinage. Descendre trop vite une pente raide fait trébucher, sans hasard, et ralentir l'évite. Réglages dans une seule table, provisoires : `core_sim::slope::TUNING`. | demande de Tom du 23/12 (inertie et effort selon la pente) ; chiffres choisis par `dir-jeu`, provisoires |
| 119 | Quand optimise-t-on ? | À la toute fin, pas avant. Plus aucun lot d'optimisation ni de mesure de coût d'ici là : on produit le jeu. Seule exception : ce qui casse (plantage, jeu injouable). En échange, tout l'aspect graphique est documenté au fil de l'eau : chaque shader, chaque matière, chaque réglage d'image a sa page à jour (ce qu'il fait, ses paramètres, ses fichiers, ses images de référence, et ce qu'on sait déjà de son coût), pour que l'optimisation finale parte de documents et non de fouilles. Remplace les budgets par lot (0,3 ms) et le lot « recentrage ». | ordre de Tom du 23/12 (« laisse tomber toutes les optimisations, on verra à la toute fin ; il faut toujours bien documenter l'aspect graphique, les shaders ») |
| 120 | Le monde est-il la vraie Terre, ou une planète générée en entier ? | Une planète générée en entier à chaque partie, continents et grandes chaînes compris : plus rien n'est fixe d'une graine à l'autre. Ce n'est plus notre Terre de l'an 6200 mais une planète de type terrestre, après la disparition de ceux qui l'ont bâtie : ruines, rues noyées et ambiance restent, la géographie devient libre. Pas de graine spéciale « vraie Terre ». La science reste la référence : continents plausibles, climat selon la latitude et le relief, rivières vers la mer. Les dix lieux deviennent des types de lieux posés par règle (une mare de fonte en pays froid, une fosse rouge en pays sec, etc.), toujours reliés à pied. Seule la première étape de la carte est à refaire (forme des continents, grand relief) ; côtes, relief franc, parois, chemins garantis, climats, règle de pente et ruban se gardent. Amende la décision 13 et la partie « fixe » de la spec 017. | proposé par Tom le 23/12 (« on peut pas faire une nouvelle map entière, on aurait plus de liberté »), recommandé par le producteur, confirmé par Tom (« on suit tes recommandations ») |
| 121 | Quelle densité pour le maquis, et comment les arbres se posent-ils sur le monde ouvert ? | Provisoire. Maquis : 40 arbres et 1 200 arbustes à l'hectare au lieu de 8 et 60, en fourrés presque fermés troués de couloirs ; la savane garde 8 et 60. Le semis est une règle en Rust, tirée de la carte (biome, température, eau, pente) : rien sur les parois ni dans l'eau, clairières, limite d'altitude qui suit la température. Les biomes sans essence à eux empruntent celles d'un voisin en attendant. Spec 022. | `dir-son` (végétation), le 25/12, après l'avis du producteur (« le maquis paraît vide ») ; à corriger par Tom en voyant |
| 122 | La mare tirée tient-elle ses promesses pendant toute la partie, et à la reprise ? | Provisoire. Oui, par deux règles. Un quart des cellules de chaque espèce de palier 2 à 6 est au palier gagné dès le départ, et au plus : sans cela, la concurrente promise manquait jusqu'à trois minutes et demie. Une partie reprise retrouve la même mare, tirée d'après le corps de naissance de la lignée et non d'après ce qu'elle est devenue. Spec 021. | choisi par `dir-jeu` le 25/12 ; mesuré avec des robots, pas encore avec un joueur |
| 123 | Un petit ressaut retient-il un corps au milieu d'un versant trop raide ? | Provisoire. Non. Au-delà de 40°, on ne tient que sur un vrai replat : un carré d'une patte et demie de côté, qui porte jusqu'à 30° et plus du tout à 35°. Sinon on glisse avec le versant. On tient toujours au pied d'une paroi, au bord d'un aplomb et sur un rebord assez large ; de vraies terrasses se montent si leurs replats font deux pattes et demie. Sauter de bosse en bosse ne fait presque plus rien gagner, et une berge raide ne se monte pas depuis l'eau. Réglages : `core_sim::slope::TUNING` ; page `docs/systemes/pentes.md`. | tranché par `dir-jeu` le 25/12, d'après un cas vu en jeu (43,7°) ; pas encore essayé en jeu |
| 124 | Faut-il une aide extérieure par direction, qui ne code pas le jeu ? | Oui, sur demande et non en permanence. Chaque direction peut envoyer un éclaireur (agent Sonnet, `.claude/agents/eclaireur.md`, skill `/eclaireur`), en plus de ses deux agents qui produisent : une question à la fois, recherche web, lecture, mini-essai jetable, choix entre deux pistes. Il n'écrit que dans `out/essaim/<direction>/eclaireur/`, ne juge pas, ne commite pas, n'installe rien. On l'envoie avant une technique inconnue, après deux tentatives ratées, ou pour trancher. Le nom « superviseur » est écarté : superviser reste le rôle du producteur et du juge. | Tom, 25/12 (« un agent en plus qui sert d'aide extérieure ») ; forme proposée par le producteur |
| 125 | Comment voit-on qu'une espèce est plus forte que nous ? | Provisoire. À sa taille apparente, pas à sa masse. Une espèce un cran au-dessus a 1,8 fois au moins notre carrure de profil et 1,25 fois notre hauteur (ou notre hauteur, si elle est 2,4 fois plus massive) ; un cran au-dessous, 0,6 fois au plus. La masse suit : jusqu'à 8 fois la nôtre au-dessus, au lieu de 2. Spec 018, règle 7. | demande de Tom du 23/12 (des espèces plus avancées, « donc plus dangereuses ») ; chiffres choisis par `dir-creatures` |
| 126 | Que dit l'écran « Où naître ? » maintenant que la planète est tirée de la graine ? | Provisoire (`dir-monde`). Sous-titre : « Une planète, longtemps après ses bâtisseurs » ; pas de nom de planète. Le lieu réel de chaque fiche (Côte de Chine orientale, Golfe du Mexique…) devient un type de lieu, vrai pour toute graine : « Côte basse, ville noyée », « Bord d'une calotte », « Delta chaud »… Les places viennent de la carte (`birthplaces()`) ; le lieu caché reste tu. | suite de la décision 120 : plus aucun lieu réel n'existe sur la carte |
| 127 | La mer sépare-t-elle les espèces, et combien en faut-il alors ? | Provisoire. Oui : une espèce de terre ne vit pas des deux côtés d'une mer, sauf si l'on passe d'une rive à l'autre par une nage de 200 m au plus. Il faut donc plus d'espèces : 56 au plus sur la planète au lieu de 40 (décision 107), toujours 8 chargées à la fois. Une île seule, une glace ou une province presque sans terre se contentent de deux espèces, dont une à chasser. Une glace entre trois voisines trop différentes entre elles en a quatre. Spec 018, règles 17 et 18. | choisi par `dir-jeu` le 25/12, puis recompté le même jour sur les vraies frontières (`706facf`) : à 48, 21 tirages sur 100 en défaut ; à 56, aucun sur 300 |
| 128 | Comment les petites espèces de la mare changent-elles d'une partie à l'autre ? | Provisoire. Trois tirages de plus. La forme : un plan de corps parmi huit (disque, bâtonnet, fuseau, goutte, croissant, haltère, trèfle, étoile), jamais deux fois dans une mare. La tenue : dispersées, par paires, en file de cinq ou en paquet de sept. La taille : l'essaim est fin et nombreux, ou plus gros et moins nombreux. Trois règles suivent : deux cellules d'une même petite espèce ne se mangent plus, les premières proies autour du joueur viennent en groupe, et la dernière aînée d'une espèce est remplacée par une aînée. Spec 021, règles 1 à 7. | choisi par `dir-jeu` le 25/12, après l'avis du producteur (« de près, seul le fond change ») ; équilibre mesuré avec des robots, un peu plus de morts par les rivales (15 sur 80 parties, 10 dans la mare fixe) |
| 129 | Comment éviter que les espèces se ressemblent toutes ? | Provisoire. Chaque espèce tire d'abord un plan de corps parmi treize (haute, massive, bipède, cuirassée, bossue, dressée, longue, ailée, etc.), puis ses détails. Dans une faune de vingt : huit plans au moins, deux hautes, deux massives et deux bipèdes au moins, quatre bêtes à pattes écartées au plus, trois à huit pattes ou plus au plus. Un trait étrange par espèce, pour ne copier aucun animal connu ; ces traits sont à refaire (anse et boule sonnent faux). Spec 018, règle 3 bis. | demande du producteur du 25/12 ; quotas choisis par `dir-creatures` |
| 130 | Comment rendre les créatures crédibles, et plus diverses ? | Provisoire, sur retour de Tom (25/12). L'anatomie réelle d'abord : on refait la chair des membres, l'épaule, la croupe, l'encolure, les pieds et les têtes avant d'ajouter des pièces. Ensuite un seul catalogue (cornes, oreilles, pelages, peaux, yeux, pieds, nageoires, formes de tronc et de tête), où les espèces tirent et où le joueur choisit. La plupart des espèces ont une vraie tête, et plus seulement un avant sans museau. Aucun bonus écrit à la main : l'effet d'une pièce vient du corps ([spec 023](../specs/023-corps-credibles-et-catalogue.md)) | retour de Tom du 25/12 ; ordre des lots choisi par `dir-creatures` |
| 131 | Que montre et que dit le film d'ouverture, maintenant que la planète est tirée de la graine ? | Provisoire (`dir-monde`). Il montre la planète de la partie, de l'orbite au lieu choisi, et non plus la vraie Terre. La phrase « La Terre, longtemps après 2200. » devient « Une planète, longtemps après ses bâtisseurs. », comme sur l'écran « Où naître ? » : ni date, ni nom de la Terre. | suite des décisions 120 et 126 ; demande du producteur du 25/12, film refait par `dir-technique` |
| 132 | Où vivent les groupes de bêtes du monde ouvert, et que font-ils quand on approche ? | Provisoire (`dir-jeu`). Un groupe au plus par carré de 128 m, un carré sur deux au désert et sur la glace ; brouteuses par 3 à 8, chasseuses par 1 à 3 ; 24 bêtes et 8 espèces éveillées au plus autour du joueur. Une paisible lève la tête d'abord, s'écarte au pas ensuite, et ne fuit que si elle nous entend de près : on peut suivre un troupeau en douceur. Aucune bête n'entre dans une eau profonde ni sur une pente de plus de 35°. Distances à régler en jeu : [troupeaux.md](../systemes/troupeaux.md) | spec 018, règles 19 et 24 à 27 ; premier pas du monde ouvert, lot E4r |
| 133 | Comment vit-on dans le monde ouvert : besoins, danger, mort ? | Provisoire (`dir-jeu`). Les besoins de la rive, mêmes valeurs, sortis dans une pièce commune : jamais deux copies. Le jour recommence tout seul, sans écran à l'aube. Une bête plus forte blesse, puis tue ; on se relève au dernier gîte où l'on a dormi, et le monde ne recule pas. La mer se boit mais donne soif. Un seul gîte au départ, au lieu de naissance | [spec 026](../specs/026-vivre-dans-le-monde-ouvert.md) ; demande de Tom du 25/12 : passer au monde ouvert |
