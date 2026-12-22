# Boucle de jeu : rendre la phase cellule amusante

**Statut : proposition, décisions par défaut, révisables par Tom.** 22/12/2026.

Prolonge `phase-cellule.md` et `monde.md`. Tous les chiffres sont des points de départ à régler en jouant.

**Le constat.** On sait nager, manger au contact, grandir et mourir. Il manque trois choses : un geste qui demande de l'adresse, une décision qui engage, et un retour visible à chaque gain.

**Paliers.** Le code compte huit tailles, de 0 à 7. Pour la preuve : palier I = taille 3 (départ actuel), II = 4, III = 5, IV = 6. La taille 7 reste aux géantes.

## 1. La boucle

| Échelle | Ce que je fais | Ce que je gagne | Pourquoi je continue |
|---|---|---|---|
| **3 secondes** | Je vise une bouchée, j'ajuste mon cap, j'avale | Un éclat, une note, un corps qui se tend | La bouchée suivante est déjà dans la vue |
| **30 secondes** | Je vide un amas, je traque une proie, j'échappe à une chasseuse | Une série, une grosse prise, un frisson | L'eau me montre mieux, un peu plus loin et un peu plus risqué |
| **3 à 8 minutes** | J'arrive à pleine taille, je me divise, je choisis une ébauche | Mes progrès à l'abri, un corps nouveau, une vue plus large | Je veux essayer ce corps |
| **20 minutes** | Je mange l'espèce qui me chassait | La preuve que j'ai changé | Une ombre plus grande vient de passer |
| **Une session** | Je mène ma lignée jusqu'au bout d'un palier ou de la phase | Un arbre de lignée, des teintes, des formes gardées | D'autres sites, d'autres corps |

**Le moteur : trois envies qui se relaient.** À tout instant, le joueur doit avoir un but à trois distances : une bouchée visible, une division proche, une menace qu'il pourra un jour manger.

**La respiration.** Une bonne minute alterne environ 40 secondes de récolte, 15 secondes de danger, 5 secondes de triomphe ou de soulagement.

**Le geste à maîtriser : l'effort.** Aujourd'hui, on ne commande qu'une direction. Un appui maintenu donne une poussée brève : environ une fois et demie la vitesse, deux secondes au plus, payées en énergie. Bien placé, il attrape une proie ou sauve la vie. Mal placé, il laisse affamé devant le danger.

## 2. Les récompenses

### Rythme et retours

| Récompense | Fréquence visée | À l'image | Au son |
|---|---|---|---|
| **Bouchée** (petite) | Toutes les 2 à 4 s en récolte | Le grain glisse sous la membrane, luit dans la Cornue, se dissout ; la membrane ondule au point de contact | Note courte, accordée à la musique |
| **Série** (petite) | 2 ou 3 par minute | Le corps s'éclaire un peu plus à chaque prise enchaînée | La note monte dans l'accord ; retombe après une pause |
| **Proie vivante** (moyenne) | Une par minute | La vue se resserre à peine, l'eau tourbillonne, la proie reste visible dans le corps | Un choc sourd, puis une résonance |
| **Frôlement** (moyenne) | Selon l'audace | Un frisson parcourt la membrane du côté du danger | Le son se feutre, puis se rouvre d'un coup |
| **Mûre** (moyenne) | À chaque pleine taille | Le corps s'étrangle légèrement, prêt à se diviser | La basse se pose, l'accord reste en suspens |
| **Division** (rare) | Toutes les 3 à 8 min | Étranglement, séparation, la sœur part de son côté, la vue recule | L'accord se résout, la tonique change |
| **Découverte** (rare) | 2 à 4 en 20 min | Une espèce, un vestige, une lueur : la mise au point se fait seule dessus | Le silence d'abord, puis un timbre jamais entendu |
| **Renversement** (très rare) | Une fois par palier | L'ancienne chasseuse fuit à notre approche | Son motif de menace revient, plus aigu et fragile |

**Règle d'intensité.** Le retour est proportionnel à l'événement.

**La nourriture doit donner envie.** C'est l'objet le plus regardé du jeu. Trois familles, reconnaissables à la forme avant la couleur :
- **miettes** : flocons translucides, en amas, sans risque ;
- **perles** : gouttes nacrées et rares, trois à cinq fois plus riches, posées près d'un danger ;
- **proies** : elles bougent, sentent venir et fuient.

### Séries, surprises, quasi-réussites

- **La série.** Cinq prises espacées de moins de 1,6 seconde (le délai déjà réglé dans le son) mettent la cellule **en appétit** : elle digère un quart plus vite tant que la série tient. L'effet se voit et ne s'accumule pas.
- **Les surprises viennent du monde, jamais d'un tirage de lots.** Une géante passe et laisse des miettes. Une sœur revient avec une descendance. Une même prise donne toujours le même gain.
- **Les quasi-réussites sont vraies.** Une proie échappée laisse un sillage encore visible une seconde : on peut la reprendre. Une chasseuse évitée de peu rend un dixième de l'énergie, une seule fois par minute pour une même chasseuse. Le jeu ne fabrique jamais un faux « presque ».

### Ce que l'on s'interdit

Pas de coffre, de gain aléatoire caché, de monnaie achetable, de récompense de connexion quotidienne, ni de perte pour absence. Après chaque division, le jeu offre un vrai point d'arrêt, la lignée à l'abri.

## 3. La difficulté : dure mais juste

### Quatre règles de justice

1. **Tout danger s'annonce** : par une ombre, un son ou un courant, au moins 1,5 seconde avant le contact.
2. **Toute mort a une réponse** que le joueur aurait pu trouver : effort, abri, demi-tour, division plus tôt.
3. **Les autres suivent les mêmes lois.** Une chasseuse s'essouffle, a faim et peut être mangée.
4. **Naître est sans danger.** Les huit secondes de répit actuelles restent.

### Ce que coûte la mort

| Perdu | Gardé |
|---|---|
| La matière amassée depuis la dernière division | Le palier de la lignée |
| Le surcroît (section 4) et la position | Les ébauches acquises, les teintes, les formes |
| La sœur dont on prend la place | Les autres sœurs, vivantes dans le monde |

**Changement par rapport au code :** on y perd aujourd'hui un palier entier, sans avoir pu se protéger. Avec la division, la perte devient sa responsabilité (décision 3 de `decisions.md`).

**Trois secondes, pas plus**, entre la mort et la reprise :
1. L'image ralentit un instant, la cause est désignée : « bouche plus large que toi ».
2. Le corps se défait en miettes que d'autres mangent.
3. La vue glisse vers une sœur.

**Première mort offerte.** Avant la première division, on reprend au même palier avec la moitié de la matière.

### Courbe des vingt premières minutes

| Minutes | Palier | Ce que l'on apprend | Pression | Morts attendues |
|---|---|---|---|---|
| 0 à 3 | I | Nager, manger, enchaîner ; première division | Une chasseuse lente, visible de loin | 0 |
| 3 à 9 | II | L'effort, la forme, première ébauche | Chasseuses qui poursuivent, zone sombre facultative | 0 à 1 |
| 9 à 18 | III | Tendre des pièges, choisir sa zone, pousser sa chance | Rivales de même taille, groupes, soir qui tombe | 1 à 2 |
| 18 à 20 | IV | Le renversement | L'ancienne menace fuit ; une géante approche | 0 à 1 |

Chaque palier commence par **trente secondes de puissance** : proies abondantes, menaces encore loin.

**Pas d'aide cachée.** Après trois morts de suite, on propose ouvertement une sœur dans une zone plus calme.

### Réglages d'accessibilité

- **Trois allures :** Calme (chasseuses moins nombreuses, mort sans perte), Vive (par défaut), Rude (perceptions adverses plus fines, une seule sœur).
- Vitesse du monde de 70 à 100 % en solo ; effort et division en maintien ou en bascule.
- Contour des dangers et des proies renforcé, par la forme et le trait, jamais la couleur seule.
- Éclairs, tremblements et ralentis réductibles ; signes visuels pour chaque alerte sonore.

Aucune option ne ferme une récompense.

## 4. Huit choix qui s'excluent

Un choix compte si sa conséquence se voit et si un joueur sensé pourrait prendre l'autre voie.

| # | Choix | Une voie | L'autre voie | Conséquence visible |
|---|---|---|---|---|
| 1 | **Transmettre ou pousser** | Se diviser dès la pleine taille : progrès sauvés | Continuer à manger : le **surcroît**, jusqu'à une moitié en plus, ajoute une quatrième ébauche au choix | Le corps gonflé luit, traîne et attire les chasseuses ; tout est perdu si l'on meurt |
| 2 | **Régime** | Chasseuse : peu de repas, très riches | Brouteuse ou solaire : revenu régulier, corps lent | Contenu du corps, allure, espèces qui fuient ou approchent |
| 3 | **Forme** | Fuselée : rapide, vire large | Ronde ou plissée : endurante, digère ou absorbe mieux | Trajectoire, sillage, silhouette |
| 4 | **Ébauche** | Celle qui corrige un défaut | Celle qui pousse une force | L'organite bourgeonne sous les yeux ; les deux autres se résorbent |
| 5 | **Place d'un organite** | Au centre : stable, protégé | Au bord : puissant, exposé, déséquilibrant | La cellule vire, penche, saigne au bon ou au mauvais endroit |
| 6 | **Zone** | Lumière : sûre, pauvre | Creux sombre : riche, dangereux | Densité de perles, ombres, son qui se feutre |
| 7 | **Sœur** | Celle qui est au calme | Celle qui est près du festin | La sœur laissée continue seule ; on peut la recroiser, prospère ou décimée |
| 8 | **Site de départ** | Rues-Basses : généreux, disputé | Mare de Fonte : vide, limpide, avare | Eau, espèces, ébauches fréquentes, héritage de la créature |

**Le régime n'est jamais demandé dans un menu.** Il découle de la bouche, de la forme et des repas.

**Garde-fous**
- Trois ébauches au plus à l'écran, chacune décrite par **un gain, un coût, une image en mouvement**.
- Une ébauche écartée revient plus tard. La raison de chacune est affichée : « née de tes trois poursuites ».

**À soigner d'abord : le choix 1.** Il revient à chaque palier, sans organite nouveau.

## 5. La personnalisation

### Fonctionnelle : la forme agit

Le calcul existe déjà : nage, masse, digestion et réserve découlent de la recette. Il manque de quoi la modifier.

1. **Étape simple :** à la division, trois ébauches bâties avec les quatre organites actuels. Exemples : deux Battants de plus, un Grenier plus gros, un contour plus étroit.
2. **Étape complète :** le Kyste, où l'on tire le contour et place chaque organite.

L'essai suit le choix en moins de cinq secondes, avec une proie à portée.

### Esthétique : l'identité

| Couche | Exemples | Comment on la débloque |
|---|---|---|
| **Pigment** | Ambre, vert d'algue, pourpre, brun de suie | Manger plusieurs fois une espèce qui le porte, vivre dans une eau |
| **Motif** | Mouchetures, stries, anneaux, dégradé de bord | Traverser une épreuve : trois frôlements, une nuit au creux, une longue série |
| **Reflet** | Reflet doux des organites, visible de près | Découvrir une zone sombre et y survivre |

**Règles**
- Le déblocage est **certain et annoncé** : « encore deux algues pourpres ». Aucun tirage.
- Ces choix ne donnent **aucun avantage**. La vraie lumière, celle du Fanal, est un organite avec un coût.
- Tout se change gratuitement à chaque division ; le danger se lit à la silhouette, jamais à la teinte.
- Les sœurs portent la livrée de leur époque.

## 6. Objectifs et progression

| Terme | Objectif | Comment il apparaît |
|---|---|---|
| **Court** (secondes) | Finir l'amas, attraper cette proie, atteindre l'abri | Dans l'eau, sans texte |
| **Moyen** (minutes) | Se diviser, obtenir une ébauche, passer une nuit au creux | Couronne de la lentille de palier ; au plus **un** souhait facultatif, tiré du vécu |
| **Long** (partie) | Atteindre le palier IV, renverser une chasseuse, peupler trois zones | Arbre de lignée, montré à chaque division |
| **D'une partie à l'autre** | Autres sites, espèces observées, livrées, lieu caché | Le **carnet**, tenu par le jeu |

### Ce qui se garde

- **Gardé :** carnet des espèces, livrées, formes sauvegardées, fiches des sites, arbres des anciennes lignées.
- **Jamais gardé :** vitesse, taille, énergie. Une nouvelle partie commence à égalité.

### À douze

- **Même lignée (par défaut).** Les paliers et les ébauches sont communs. Une division près d'une alliée partage un peu de matière. Trois signaux suffisent : ici, danger, à table.
- **Lignées rivales.** On se dispute lumière, perles et abris. Manger un joueur rapporte autant que manger une cellule de sa taille, sans prime ; le même joueur ne rapporte plus rien pendant trois minutes.
- **Personne ne décroche.** La fenêtre des bouches protège les petits, et une lignée en retard apprend plus vite au contact des autres, sans gain de force.

**La fin de phase.** Le bilan dure trente secondes : l'arbre pousse, les branches mortes pâlissent, les survivantes luisent.

| Mode | Ce qu'on montre |
|---|---|
| Même lignée | Pas de rang. Un fait marquant par joueur : « a semé onze chasseuses », « a peuplé le creux » |
| Lignées rivales | Un classement : descendance vivante (40 %), zones habitées (30 %), diversité des formes (30 %) |

Le classement ne compte ni les morts infligées ni la rapidité et n'accorde aucun bonus pour la suite.

## 7. Dix moments à produire en vingt minutes

1. **La séparation (0:05).** On naît collée à sa sœur ; le premier geste les décolle.
2. **Le premier repas (0:15).** Le grain se dissout sous la membrane, une note naît.
3. **La première série (1:00).** Cinq prises, un accord complet, le corps qui s'éclaire.
4. **L'ombre (2:00).** Quelque chose d'immense passe dessous, flou ; toutes les petites se figent.
5. **La première division (3:00).** Deux corps, un choix, la vue qui recule.
6. **L'évasion (5:00).** L'effort lâché au dernier moment ; la bouche se referme sur de l'eau.
7. **Le corps nouveau (6:00).** La première ébauche change la nage dès le premier virage.
8. **La descente (10:00).** Le jour s'éteint, le creux s'allume : les premières lueurs sont des êtres.
9. **La sœur retrouvée (14:00).** On croise son ancienne forme, sa vieille livrée, ses filles.
10. **Le renversement (18:00).** La chasseuse du début fait demi-tour et fuit.

Les moments 1, 2, 4 et 5 se préparent ; les autres doivent naître des règles. Le 8 attend la ligne 12 du tableau suivant.

## 8. Ce qu'il faut ajouter aux règles

**Effort.** Petit : du branchement ou une règle locale. Moyen : règle, protocole, pont et affichage. Gros : un nouveau système, avec sa spec. ★ = les cinq meilleurs rapports plaisir sur effort.

| Ordre | Ajout | Fichiers | Effort |
|---|---|---|---|
| 1 ★ | **Brancher les retours.** `growth`, `gut` et les événements jusqu'à Godot, qui ne les reçoit pas | `protocol/src/messages.rs`, `server/src/server.rs`, `godot_bridge/src/{solo,presenter,lib}.rs` | Petit |
| 2 ★ | **Bouchée et série.** Grain absorbé, onde sur la membrane, note montante (déjà écrite), HUD et son reliés | `godot/scripts/cell_proof.gd`, `godot/shaders/{cell,food}.gdshader`, `godot/audio/sound_director.gd`, `godot/ui/cell_hud.gd` | Petit |
| 3 | **Fenêtre des bouches.** Une proie doit mesurer entre un tiers et quatre cinquièmes du rayon ; vérifier qu'il reste assez de proies au palier IV | `core_sim/src/rules.rs` (`can_eat`), `core_sim/src/world.rs` | Petit |
| 4 ★ | **Effort et frôlement.** Commande maintenue, coût, essoufflement ; énergie rendue après une évasion | `core_sim/src/{world,motion,rules}.rs`, `protocol/src/messages.rs`, `server/src/server.rs`, pont, `cell_proof.gd` | Moyen |
| 5 | **Mort lisible.** Cause et position du mangeur dans `Died`, court ralenti d'image en solo | `core_sim/src/world.rs`, `protocol/src/messages.rs`, `cell_proof.gd` | Petit |
| 6 ★ | **Division et transmission.** État « mûre », surcroît, sœur laissée au monde, reprise d'une sœur, palier gardé | Mêmes fichiers que la ligne 4, plus le HUD | Moyen |
| 7 ★ | **Ébauches, version simple.** Trois variantes de la recette avec les quatre organites actuels, choisies à la division | `creature_core/src/cell/` (nouveau module), `core_sim/src/world.rs`, `protocol/src/messages.rs`, `godot/ui/` | Moyen |
| 8 | **Perles.** Une seconde sorte de nourriture, riche, placée près des dangers | `core_sim/src/{forage,rules,world}.rs`, `protocol/src/view.rs`, `food.gdshader` | Moyen |
| 9 | **Caractères d'espèces.** Embuscade, poursuite, groupe : trois conduites au lieu d'une ; essoufflement des chasseuses | `core_sim/src/{behavior,world}.rs` | Moyen |
| 10 | **Livrée.** Pigment et motif dans la recette, version 2 du format, déblocages certains | `creature_core/src/cell/{mod,codec}.rs`, `core_sim/src/world.rs`, `cell.gdshader` | Moyen |
| 11 | **Allures et accessibilité.** Trois réglages du monde, options d'image et de contrôle | `core_sim/src/world.rs` (`WorldConfig`), `godot/ui/options_menu.gd` | Moyen |
| 12 | **Zones, creux sombre et soir** | `core_sim/` (nouveau module de champs), `forage.rs`, `behavior.rs`, `backdrop.gdshader` | Gros |
| 13 | **Épreuves et vrais organites.** Suivi du vécu, puis Nasse, Voile, Frange, Goûteur | `creature_core/src/cell/{mod,stats}.rs`, `core_sim/` | Gros |
| 14 | **Kyste jouable** | `godot/kyste/`, `godot/ui/cyst_panel.gd`, `protocol/`, `server/` | Gros |
| 15 | **Carnet, arbre de lignée, bilan, sauvegarde** | `server/`, `protocol/`, `godot/ui/` | Gros |
| 16 | **Rivalité et coopération à douze** | `core_sim/src/world.rs`, `server/`, `protocol/` | Gros |

**Notes pour les agents**
- **L'ordre compte :** 1 débloque 2 ; 6 débloque 7. Les lignes 4, 6 et 7 touchent les mêmes fichiers : une seule à la fois.
- Tout changement de message augmente `PROTOCOL_VERSION`. Tout nouvel état entre dans `state_hash`.
- **Pièges de la division.** Une sœur est une cellule sans propriétaire, de l'espèce 0. `clear_threats` retranche 1 au numéro d'espèce et échouerait sur elle. De même, une recette ajoutée en cours de partie prend un numéro d'espèce absent de `config.wild`, que `digest_and_grow` lit sans vérifier.
- Le numéro d'espèce tient sur un octet : réutiliser les anciens, et plafonner à six sœurs par joueur.
- Les touches se déclarent dans `project.godot` : à confier à l'orchestrateur.
- `phase-cellule.md` lie l'effort à la Braise du palier III, mais le code impose déjà une Braise à toutes. Par défaut ici : effort pour toutes, et la Braise en règle la durée.

**Premier lot jouable : les lignes 1 à 7.** Ne pas commencer un « gros » avant de l'avoir joué.

## 9. Vérifier que c'est amusant

Tom joue dix minutes, sans explication ni commentaire. Puis cinq questions, dans cet ordre :

| Question | Ce qu'elle teste | Bon signe | Sinon, revoir |
|---|---|---|---|
| 1. **« Raconte-moi un moment. »** | Les souvenirs | Une histoire précise, avec un rebondissement | Lignes 4 et 9 |
| 2. **« Pourquoi es-tu mort la dernière fois, et que ferais-tu autrement ? »** | La justice | La vraie cause et une autre tactique | Ligne 5, annonce des dangers |
| 3. **« As-tu hésité à un moment ? Entre quoi et quoi ? »** | Les choix | Il cite un dilemme, surtout se diviser ou continuer | Lignes 6 et 7 |
| 4. **« Quel geste referais-tu pour le plaisir ? »** | La sensation | Manger, l'effort, la division | Ligne 2, réglage de la nage |
| 5. **« Je coupe maintenant. Que voulais-tu faire juste après ? »** | L'élan | Un but immédiat, sans réfléchir | Objectifs, rythme des paliers |

**Lecture.** Quatre bons signes : on avance. Trois : on règle les valeurs. Deux ou moins : on ne rajoute rien, on reprend la boucle des trente secondes.

**Le meilleur signe** reste muet : il relance une partie sans qu'on le lui demande.

## Questions pour Tom

1. **La mort coûte seulement ce qui n'est pas transmis, et non plus un palier entier ?** Recommandé : oui, c'est plus juste.
2. **Le surcroît, risque volontaire contre un choix de plus ?** Recommandé : oui, c'est le cœur de la tension.
3. **L'effort dès le départ, pour toutes ?** Recommandé : oui.
4. **Un classement seulement entre lignées rivales ?** Recommandé : oui.
