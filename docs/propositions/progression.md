# Progression : la Lignée et la Strate

**Statut : proposition, décisions par défaut, révisables par Tom.** 22/12/2026.

Prolonge `boucle-de-jeu.md`, `phase-cellule.md`, `monde.md` et la décision 33. Tous les chiffres et les noms sont des points de départ : les seuils se règlent en jouant, les noms sont à vérifier avant publication.

**Le principe en une phrase : on devient ce qu'on fait.** Manger du plastique finit par proposer l'estomac à plastique ; échapper aux chasseuses finit par donner de quoi leur échapper autrement. Rien ne s'achète, rien ne se tire au sort, et chaque déblocage se rattache à un geste que le joueur se souvient d'avoir fait.

> **Amendé le 27/12 (décisions 221 et 227 à 234)** : une exception, la couvée. Ce qu'on a fait décide quelles pièces la lignée peut transmettre ; le petit qui la porte, lui, est tiré au sort. Rien ne s'achète. Voir la [spec 040](../specs/040-couvee-du-monde-ouvert.md) et les [pièces et traits](../specs/pieces-et-traits.md).

## 1. Les deux étages

### La Lignée : ce qui vit dans la partie

La Lignée, c'est la partie en cours : matière, palier, organites, ébauches, pistes. Elle s'arrête avec la partie.

Une **piste** est un geste que le jeu a remarqué et compte : « trois poursuites », « deux nuits au creux ». Elle avance par crans. Quand elle est pleine, elle devient une **ébauche**, proposée à la prochaine division. C'est la règle déjà décidée (décision 5) : ni achat ni pièce ramassée.

La division est le moment où l'on met à l'abri, ici comme pour le reste :

| Élément | Avant la division | Après la division | À la mort |
|---|---|---|---|
| Matière et surcroît | Exposés | Palier inscrit | Perdus |
| Crans d'une piste | Fragiles (contour en pointillé) | Inscrits (contour plein) | Seuls les crans fragiles sont perdus |
| Piste pleine | Ébauche en attente | Ébauche proposée, une gardée | Perdue si jamais proposée |
| Organite gardé | | Dans le corps et la recette | Gardé (décision 20) |
| Faculté choisie au départ | Active | Active | Gardée |

### La Strate : ce qui reste au joueur

La Strate est le carnet prévu par `boucle-de-jeu.md`, sous un nom propre au jeu : une coupe de sédiment vue de côté, où chaque découverte dépose un **dépôt** dans une couche. Elle se lit comme un vestige de ses propres parties. Elle est à la personne, pas à la créature.

Elle contient tout ce que liste la section 5, plus les formes sauvegardées et les arbres des anciennes lignées.

**Un dépôt s'écrit dès qu'il est gagné.** La mort ne l'efface jamais, ni un abandon, ni un plantage. Les compteurs cumulés de la Strate ne redescendent pas.

### Pourquoi cette séparation

- **La Lignée porte la puissance** : chaque partie commence à égalité.
- **La Strate porte les choix et l'identité** : un vétéran a plus de façons de jouer, pas un corps plus fort, à la cellule comme à la créature.
- **Les seize organites de base ne sont jamais enfermés dans la Strate** : un débutant peut tous les obtenir par son vécu.
- Une variante débloquée apparaît **sur la même carte que l'organite de base**, et l'on bascule de l'une à l'autre : débloquer ne dilue jamais les propositions.

## 2. Les sources de déblocage

Chaque source est un geste que les règles Rust voient passer.

| Source | Ce que le joueur fait | Ce que les règles comptent | Ce que ça ouvre de préférence |
|---|---|---|---|
| **Manger une sorte** | Miette, fibre, goutte, perle, algue, éclat de polymère | Bouchées par sorte | Teintes, variantes de digestion |
| **Digérer une proie** | Avaler et garder jusqu'au bout | Espèce digérée | Membranes, motifs, sons pris à la proie |
| **Frôler** | S'échapper de justesse | Frôlements, par espèce | Motifs, facultés de fuite |
| **Enchaîner** | Tenir une série | Plus longue série | Sons, lueurs |
| **Endurer** | Rester dans le froid, l'acide, le noir | Secondes en zone hostile, sans mourir | Membranes |
| **Découvrir** | Approcher un lieu ou un vestige assez près et assez longtemps | Vestige ou lieu inscrit | Berceaux, lueurs |
| **Contraindre** | Atteindre un palier avec une règle tenue | Palier + condition | Facultés, variantes rares |
| **Rencontrer** | Voir une espèce faire quelque chose | Espèce observée, comportement vu | Fiches, sons |
| **Mourir** | Finir d'une façon particulière | Cause de la mort | Un souvenir purement cosmétique |
| **Coexister** | Recroiser une sœur, la laisser prospérer | Sœur retrouvée, descendance | Motifs de famille |

**Trois règles sur ces sources.**

1. **Le geste et la récompense se ressemblent.** Le joueur doit pouvoir deviner : ce qui vient du froid aide contre le froid, ce qui vient d'une proie lui emprunte quelque chose.
2. **Une mort ne donne jamais d'avantage** et ne compte qu'une fois. Se laisser manger exprès ne rapporte rien d'utile.
3. **Répéter à vide ne sert à rien.** Une même chasseuse ne compte qu'un frôlement par minute (règle existante), une sœur ne compte pas comme proie, et aucun seuil ne dépasse trois parties normales.

### « On devient ce qu'on fait », en chaîne

Premier éclat de polymère avalé : il ne nourrit pas, une fiche s'ouvre. Au cinquième, la panse s'irise et la piste apparaît (« encore 7 »). Au douzième dans la même Lignée, la **Cornue à polymères** est proposée à la division. Gardée, elle digère les éclats, mais moins bien les algues, et entre dans la Strate. Aux parties suivantes, la piste s'affiche plus tôt, mais le seuil reste douze : la Strate fait connaître les chemins, elle ne les raccourcit pas.

## 3. Le catalogue de départ

**Étage :** L = Lignée (à regagner à chaque partie), S = Strate (gardé). Les tableaux sans colonne « Compromis » sont purement cosmétiques. Les seuils « en une partie » sont notés (1 p.) ; les autres se cumulent.

### 3.1 Phase cellule : 42 déblocages

**Organites de base (10).** Ils existent déjà dans la conception ; chacun laisse aussi une fiche dans la Strate la première fois.

| # | Nom | Condition | Compromis | Type | Étage |
|---|---|---|---|---|---|
| 1 | Goûteur | Remonter une odeur jusqu'à sa source (3 fois) | Saturé près des toxiques | Organite | L |
| 2 | Frange | Contourner 15 obstacles sans les toucher | Lente en ligne droite | Organite | L |
| 3 | Nasse | Absorber lentement 2 proies presque trop grosses | Point faible dans la membrane | Organite | L |
| 4 | Crampon | Tenir 30 s dans un courant | Ancrée, on ne nage plus | Organite | L |
| 5 | Voile | Rester 90 s en pleine lumière | S'abîme à midi | Organite | L |
| 6 | Écharde | Survivre à un contact de prédateur | Un coup, puis longue repousse | Organite | L |
| 7 | Bardeau | Transporter 8 grains minéraux | Lourd, absorbe moins | Organite | L |
| 8 | Suint | Semer une chasseuse en zone trouble | Freine aussi l'auteur | Organite | L |
| 9 | Lest | Passer une nuit au creux | Remonter coûte plus | Organite | L |
| 10 | Fanal | Manger 6 proies lumineuses | Visible de loin, coûte de l'énergie | Organite | L |

**Variantes d'organites (7).**

| # | Nom | Condition | Compromis | Type | Étage |
|---|---|---|---|---|---|
| 11 | Battant torsadé | 20 virages serrés à pleine poussée | Vire mieux, file moins | Variante | S |
| 12 | Grenier perlé | Digérer 30 perles | Réserve plus grande, centre de masse plus lourd | Variante | S |
| 13 | Braise sourde | Réussir 10 efforts sans perdre toute son énergie (1 p.) | Effort plus long, poussée plus faible | Variante | S |
| 14 | Cornue à polymères | Manger 12 éclats de polymère (1 p.) | Algues digérées plus lentement | Variante | S |
| 15 | Écharde à ressort | Repousser 5 chasseuses | Plus de recul, portée plus courte | Variante | S |
| 16 | Frange aspirante | Manger 100 miettes en eau immobile | Attire mieux, pivote moins vite | Variante | S |
| 17 | Fanal syncopé | Obtenir 3 réponses lumineuses d'autres êtres | Trois rythmes de signal, portée d'éclairage réduite | Variante | S |

**Membranes (4).**

| # | Nom | Condition | Compromis | Type | Étage |
|---|---|---|---|---|---|
| 18 | Gangue de givre | Tenir 4 min dans la Mare de Fonte sans mourir | Résiste au gel, capte moins les odeurs | Membrane | S |
| 19 | Paroi vineuse | Manger 25 fois dans la Fosse Rouge | Résiste à l'acide, absorbe moins | Membrane | S |
| 20 | Peau de verre | Se glisser sous 10 éclats de verre roulé | Plus rigide : résiste au pincement, vire moins | Membrane | S |
| 21 | Ourlet plissé | Grandir jusqu'au palier III en absorbant surtout des sucs (1 p.) | Absorbe mieux, freine | Membrane | S |

**Pigments et motifs (5).**

| # | Nom | Condition | Type | Étage |
|---|---|---|---|---|
| 22 | Pourpre de fond | Manger 20 algues pourpres | Pigment | S |
| 23 | Stries de rescapée | 3 frôlements (1 p.) | Motif | S |
| 24 | Anneaux de veille | Passer une nuit entière sans être touchée | Motif | S |
| 25 | Mouchetures de suie | Mourir de faim, une fois | Motif | S |
| 26 | Liseré des sœurs | Recroiser une sœur encore vivante | Motif | S |

**Lueurs (3).** Reflets du corps sans effet sur la visibilité : la lumière qui compte dans les règles reste le Fanal.

| # | Nom | Condition | Type | Étage |
|---|---|---|---|---|
| 27 | Braise d'eau | Tenir une série de 12 (1 p.) | Lueur | S |
| 28 | Voile cyan | Nager 60 s dans un nuage d'êtres lumineux | Lueur | S |
| 29 | Orient pâle | Manger 10 perles posées près d'un danger | Lueur | S |

**Sons (4).** Voix de la membrane, au choix.

| # | Nom | Condition | Type | Étage |
|---|---|---|---|---|
| 30 | Goutte grave | Digérer une proie de chaque taille permise (1 p.) | Son de bouchée | S |
| 31 | Cliquetis de silice | Manger 40 coques à motifs | Son de nage | S |
| 32 | Soupir d'étranglement | Se diviser 10 fois | Son de division | S |
| 33 | Écho de l'ancienne | Faire fuir l'espèce qui vous chassait | Cri | S |

**Berceaux (4).** Les neuf sites visibles restent ouverts d'emblée (décision 14). On débloque des points de naissance à l'intérieur.

| # | Nom | Condition | Compromis | Type | Étage |
|---|---|---|---|---|---|
| 34 | Sous la dalle | Trouver le conduit noyé des Rues-Basses | Riche et sombre, chasseuses en embuscade | Berceau | S |
| 35 | La Bouche tiède | Rester 2 min près d'une cheminée sans brûlure | Nourri par la chimie, courants violents | Berceau | S |
| 36 | La Ligne rose | Toucher la limite des deux eaux | Abondance, étouffement proche | Berceau | S |
| 37 | L'Anneau Muet | L'enquête des trois perles fondues, ou le lac rond repéré sur le globe | Site caché : fortes doses, croissance lente | Site | S |

**Facultés (5).** Une seule à la fois, choisie à la naissance, facultative.

| # | Nom | Condition | Compromis | Type | Étage |
|---|---|---|---|---|---|
| 38 | Sang-froid | 15 frôlements cumulés | Voit la charge venir plus tôt ; frôlement moins payé | Faculté | S |
| 39 | Jeûne long | Atteindre le palier II sans effort (1 p.) | Dépense moins au repos ; effort plus court | Faculté | S |
| 40 | Flair de sillage | Rattraper 8 proies échappées | Sillages visibles plus longtemps ; les vôtres aussi | Faculté | S |
| 41 | Dormance | Survivre à un soir de manque d'air au Marais | Coque d'urgence une fois par palier ; on perd le surcroît | Faculté | S |
| 42 | Jumelles | Palier III avec deux sœurs vivantes | Division en trois corps ; chacun part avec moins | Faculté | S |

### 3.2 Phase créature : 30 déblocages

Phase pas encore construite : la liste sert à prévoir recette et compteurs. Les statistiques découlent de la morphologie, jamais du nom. Une pièce débloquée entre dans l'éditeur et se paie toujours en matière et en entretien.

**Parties du corps (10).**

| # | Nom | Condition | Compromis | Type | Étage |
|---|---|---|---|---|---|
| 43 | Gésier à polymères | Manger 15 restes synthétiques | S'atrophie sans ration ; panse ordinaire réduite | Organe | S |
| 44 | Couronne d'ocelles | Être surpris par-derrière 5 fois et survivre | Voit tout autour, perd le détail fin | Tête | S |
| 45 | Crête à vent | Courir 2 km cumulés face aux rafales | Glisse sur l'eau, accroche les branches | Dos | S |
| 46 | Outre ventrale | Traverser 3 étendues d'eau | Flotte, plonge mal | Tronc | S |
| 47 | Feuillets crépitants | Toucher 6 proies lumineuses la nuit | Étourdit, se recharge lentement, craint le froid | Flanc | S |
| 48 | Voiles-rames | Sauter 40 fois d'une hauteur | Plane et plonge, pattes avant moins sûres | Membre | S |
| 49 | Doigts-pelles | Déterrer 20 nourritures | Creuse vite, court mal | Membre | S |
| 50 | Pores à saumure | Vivre une saison en eau salée | Boit la mer, se dessèche à terre | Peau | S |
| 51 | Troisième paire | Franchir un col escarpé | Grimpe, dépense plus à chaque pas | Membre | S |
| 52 | Suie vive | Naître d'une Lignée de l'Anneau Muet | Tire un peu d'énergie des zones irradiées, lente ailleurs | Peau | S |

**Compétences (8).** Elles s'affinent avec l'usage ; seule leur fiche reste d'une partie à l'autre.

| # | Nom | Condition | Compromis | Type | Étage |
|---|---|---|---|---|---|
| 53 | Fouissage | Gratter 10 fois le même sol (avec griffes) | Immobile et exposé pendant la fouille | Compétence | L |
| 54 | Détente | 25 bonds réussis (pattes arrière fortes) | Gros coût d'énergie | Compétence | L |
| 55 | Portance | Planer 30 s cumulées (membrane) | Fragile à l'atterrissage | Compétence | L |
| 56 | Grand fond | Allonger ses plongées 8 fois | Essoufflement au retour | Compétence | L |
| 57 | Onde de flanc | Nager 500 longueurs de corps | Pattes moins efficaces à terre | Compétence | L |
| 58 | Prise ferme | Tenir 5 proies qui se débattent | Gueule occupée, on ne crie plus | Compétence | L |
| 59 | Robe changeante | Rester immobile 3 fois sous le nez d'un prédateur | Ne marche pas en courant | Compétence | L |
| 60 | Écho de paroi | Se déplacer 2 min dans le noir complet | Trahit sa position | Compétence | L |

**Cris (6).** Signaux au choix ; leur effet dépend de la taille et de la gorge, jamais du timbre.

| # | Nom | Condition | Type | Étage |
|---|---|---|---|---|
| 61 | Râle creux | Intimider un rival sans combattre | Cri | S |
| 62 | Trille d'alerte | Prévenir son groupe avant une attaque | Cri | S |
| 63 | Claquement de vase | Pêcher 10 proies dans la boue | Cri | S |
| 64 | Sifflet de crête | Planer d'une rive à l'autre | Cri | S |
| 65 | Bourdon de fosse | Revenir vivant d'une grotte profonde | Cri | S |
| 66 | Voix empruntée | Entendre 8 espèces différentes, puis digérer l'une d'elles | Cri | S |

**Peaux (6).**

| # | Nom | Condition | Type | Étage |
|---|---|---|---|---|
| 67 | Vase craquelée | Dormir 5 fois dans la boue | Peau | S |
| 68 | Lichen dorsal | Rester longtemps à l'affût sur la roche | Peau | S |
| 69 | Irisation de tesson | Trouver 6 fragments de verre ancien | Peau | S |
| 70 | Balafres claires | Survivre à 3 morsures (1 p.) | Peau | S |
| 71 | Damier profond | Atteindre l'âge adulte sans jamais tuer (1 p.) | Peau | S |
| 72 | Lanternes de joue | Observer une parade jusqu'au bout | Lueur | S |

## 4. Le rythme des récompenses

### Trois tailles

| Taille | Fréquence visée | Contenu | Annonce |
|---|---|---|---|
| **Petite** | Toutes les 30 à 60 s | Cran de piste, ligne ajoutée à une fiche (espèce, comportement), nouveau record de série | Goutte au bord de l'écran, note courte, aucun texte |
| **Moyenne** | Toutes les 5 min environ | Ébauche, motif, son, fiche complète, vestige | Vésicule nommée 3 s, accord, le corps montre la nouveauté |
| **Grande** | Au moins une par partie | Variante, faculté, berceau, renversement | Au moment calme : la Strate s'ouvre et le dépôt tombe dans sa couche |

Les petites récompenses sont des crans et des observations, pas des lignes du catalogue. À deux à quatre dépôts par partie, celui-ci occupe vingt à trente parties.

**La grande n'est jamais tirée au sort.** Les seuils sont réglés pour qu'une partie en donne une ; sinon, la fin de partie montre la plus avancée.

### Annoncer sans casser le jeu

- **Image.** Une goutte de verre « Membrane » se détache du bord et grossit, hors des 60 % centraux de l'écran (règle de la spec 003). Le dessin de la chose gagnée est à l'intérieur, et un col la relie à la lentille de palier.
- **Son.** Une note accordée à la musique du palier. Les grandes récompenses ont d'abord une demi-seconde de silence.
- **Jamais pendant le danger.** Si une chasseuse poursuit ou pendant un effort, l'annonce attend le calme. Au plus une annonce moyenne toutes les 90 s ; le reste fait la queue, puis se regroupe à la division.
- **Aucune pause forcée, aucune fenêtre à fermer.** Rien ne demande un clic.
- **Le moment naturel est la division** : la Lignée est à l'abri, la vue recule, on lit ses dépôts.
- **Accessibilité.** Forme en plus de la couleur ; annonces discrètes en option.

### Les quasi-réussites

- **Toujours vraies.** « Encore 2 » correspond à un compteur réel.
- **Une seule piste affichée** près de la lentille de palier : la plus proche du but, ou celle que le joueur a épinglée. Elle n'apparaît que lorsqu'elle avance, puis s'efface.
- **À la mort**, sous la cause, une seule ligne : « Stries de rescapée : 2 frôlements sur 3. » Si les crans fragiles sont perdus, on le dit simplement, et la division suivante rappelle comment les inscrire.
- **En fin de partie**, les trois dépôts les plus proches et le geste à faire.

## 5. La complétion

### L'écran de la Strate

Une coupe de sédiment que l'on fait défiler à la souris ou au stick. Cinq couches, de bas en haut :

| Couche | Ce qu'elle contient | Une case montre |
|---|---|---|
| **Vivant** | Espèces rencontrées | Silhouette, puis image animée, puis comportements vus |
| **Vestiges** | Restes trouvés, par site | Contour, puis objet sous la lentille, avec deux lignes sobres |
| **Organes** | Organites et parties portés au moins une fois | Le dessin du corps, le gain et le coût |
| **Parures** | Pigments, motifs, lueurs, peaux, sons, cris | Aperçu sur sa propre cellule, écoute au survol |
| **Lieux** | Sites et berceaux | Le globe, avec les points gagnés |

**Ce que montre une case vide :** un contour et un indice en une phrase (« quelque chose qui se mange dans le noir »). Une fois le geste entamé, l'indice devient la condition exacte et le compteur.

**Le secret reste secret** (`monde.md` §6) : ni case, ni indice, ni part du pourcentage pour l'Anneau Muet (37, 52). Trouvé, il dépose une couche noire qui n'existait pas, et le total peut alors dépasser 100 %.

### Le pourcentage

Un pourcentage global et un par couche, chaque case visible comptant pour une. Seul le contenu jouable dans la version installée entre dans le calcul : pas de cases de créature tant que la phase n'existe pas. Il n'apparaît pas sur le HUD.

### Défis par site

Chaque site visible porte **trois marques**, facultatives, sans limite de temps :

1. **Connaître :** observer toutes ses espèces.
2. **Fouiller :** trouver ses vestiges.
3. **S'imposer :** une contrainte propre au lieu (Mare de Fonte : palier III sans Voile ; Fosse Rouge : sans Bardeau ; Saumure : sans mourir).

Les trois marques donnent au site sa fiche complète et une teinte du lieu pour le globe. Aucun pouvoir.

### Ce qui donne envie de relancer

- **Un but en vue** au choix du site : « ici : 2 vestiges et 1 pigment inconnus ».
- **Une autre façon de jouer** : la variante ou la faculté qu'on vient de gagner.
- **Une question ouverte** : un indice, un comportement vu sans comprendre.
- **Sa propre histoire** : les arbres des anciennes lignées.

## 6. Les garde-fous

**Argent et hasard**
- Aucun achat en jeu, aucune monnaie, ni payante ni gagnée, aucun coffre, aucun tirage au sort, payant ou non, pour obtenir un déblocage.
- La graine change le monde (place des proies, des vestiges), jamais la condition ni le lot.

**Temps**
- Aucune récompense quotidienne, aucune série de connexions, aucun contenu à durée limitée, aucune perte pour absence.
- Aucune condition ne dépend de la date ou de l'heure réelle.

**Équité**
- Les parures ne donnent aucun avantage et ne masquent jamais le danger : la silhouette et le trait restent lisibles. Rouge-orangé reste au danger et jaune aux objectifs ; aucune parure ne les reprend.
- Tout avantage a un compromis inscrit dans le corps ou dans les règles, visible sur la même carte.
- Les statistiques découlent de la morphologie : deux pièces de même forme se valent.
- Les déblocages permanents élargissent les choix, pas la puissance. Aucun bonus cumulé de vitesse, taille, réserve ou dégâts.
- **Futur multijoueur :** les bots suivent les mêmes lois ; une session pourra ouvrir toutes les variantes à tous. Un profil local est modifiable par son propriétaire : sans conséquence tant qu'il ne donne que des choix et des parures, et il ne devra jamais être cru sur parole pour autre chose.

Aucune allure ni option d'accessibilité ne ferme un déblocage.

**Test pour toute nouvelle variante :** un joueur sensé pourrait-il préférer la base ? Sinon, elle est à refaire.

## 7. Ce que ça demande

### Règles Rust

- **Sortes de nourriture.** Il en existe quatre, plus la proie. Les algues pourpres, coques et éclats de polymère (14, 22, 31) sont à ajouter.
- **Événements existants à compter :** `Ate` (sorte, série), `Grazed`, `Divided`, `TierUp`, `Died` (mangeur), `Spawned` (reprise d'une sœur). La plupart des premiers déblocages n'exigent rien de plus.
- **Événements nouveaux :** `Trace { piste, cran, seuil }` et `Unlocked { id }`. Puis, avec les zones et les vestiges : `Discovered`, `Observed`, temps passé en zone.
- **Compteurs :** un module pur dans `core_sim`, en entiers, à deux portées (Lignée avec crans inscrits et fragiles, Strate cumulée). Il n'utilise aucun hasard et entre dans `state_hash` pour sa partie Lignée.
- **Catalogue :** une table de données (identifiant stable, condition, portée, type). Un identifiant n'est jamais réutilisé.
- **Profil :** lu et écrit par le serveur local, jamais par Godot. Le client reçoit les événements et une vue de la Strate, et envoie seulement des `Command` (épingler une piste, choisir une parure ou une faculté).
- **Protocole :** tout nouveau message augmente `PROTOCOL_VERSION`.

### Sauvegarde du profil

Un fichier texte UTF-8 dans le dossier utilisateur, une entrée par ligne, sans nouvelle dépendance :

```
strate 1
count ate.fibre 143
count grazed 7
unlocked 23
seen species.4
pref livery 23
```

Écriture dans un fichier temporaire puis renommage, copie précédente conservée, lignes inconnues préservées, fichier illisible mis de côté et signalé plutôt qu'écrasé. Écriture à chaque dépôt, à chaque division et à la sortie.

### Étapes

1. **Premiers dépôts (un lot, visible dans la cellule).** Module de compteurs sur les événements existants, profil local, événements `Trace` et `Unlocked`, six déblocages sans nouvelle mécanique : Stries de rescapée (23), Braise d'eau (27), Orient pâle (29, simplifié à 10 perles), Soupir d'étranglement (32), Liseré des sœurs (26), Mouchetures de suie (25, simplifié à « être mangée une fois »). Goutte d'annonce, « encore N », liste minimale des six dans le menu de pause, parure appliquée à sa propre cellule. Preuve : test des compteurs et du profil, `SMOKE: PASS`, une capture de l'annonce et une de la cellule parée.
2. **Pistes d'ébauches.** Les ébauches tirées au hasard parmi quatre deviennent liées au vécu ; crans inscrits à la division ; une carte dit pourquoi elle est proposée.
3. **Écran de la Strate**, avec couches Vivant, Organes, Parures, et pourcentage.
4. **Parures dans la recette** (format 2), portées par les sœurs.
5. **Variantes et facultés**, avec leurs compromis, à mesure que les organites arrivent.
6. **Vestiges, zones, berceaux, marques de site**, avec les nouvelles sortes de nourriture.
7. **Phase créature**, quand le corps à os et muscles existe.

Les noms d'organites et de déblocages restent à vérifier avant d'être figés.
