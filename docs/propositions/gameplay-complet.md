# Rendre le jeu plus complet

Proposition du 27/12/2026, demandée par Tom. Neuf agents ont chacun étudié un sujet, un dixième a cherché ce qui cloche, `dir-jeu` a tranché. **Rien ici n'est une règle ni une décision tant que Tom n'a pas répondu.** Rien n'a été joué ni compilé pour l'écrire : les faits viennent du code, les durées et les nombres de lots sont des estimations.

Les notes complètes, avec leurs sources, sont dans `out/essaim/dir-jeu/gameplay/` (1 à 10).

## Dix choix pour Tom

Réponds par le numéro et « oui » ou « non » : « oui » suit ma recommandation.

| N° | La question | Ma recommandation |
|---|---|---|
| 1 | Mourir doit-il coûter quelque chose ? | Oui : la journée et les petits à naître. Jamais ton corps |
| 2 | De nouveaux petits toutes les vingt minutes environ ? | Oui, pour que chaque partie, même courte, change ta créature |
| 3 | Faut-il gagner le vol, au lieu de voler dès la naissance ? | Oui : on naît planeur, le vrai vol se gagne. On perd un plaisir immédiat |
| 4 | Se spécialiser ferme-t-il des portes pour de bon ? | Oui, deux fois par lignée. Sinon tout le monde finit avec la même bête |
| 5 | Une espèce que tu as trop chassée finit-elle par oublier ? | Oui, en une dizaine de jours de jeu |
| 6 | Une espèce peut-elle disparaître pour toujours de ton monde ? | Oui, rarement, avec des signes avant, et tu peux l'éviter |
| 7 | Quand tu arrêtes une lignée, le jeu peut-il montrer qu'elle s'éteint ? | Oui, sans jamais écrire « perdu » |
| 8 | Ton ancienne créature peut-elle vivre, sauvage, dans ta partie suivante ? | Oui, une seule, si tu la choisis. C'est une exception à ta règle « chaque partie a ses créatures » |
| 9 | « Aux étoiles » peut-il être un départ vers un monde neuf, sans villes ni vaisseaux à piloter ? | Oui, et on met la tribu de côté jusque-là. Cela change ta promesse de départ |
| 10 | Supprime-t-on l'ancienne rive quand ce qui n'existe que là sera passé dans le monde ouvert ? | Oui |

**Seul le choix 1 change quelque chose à la première vague.** Les autres peuvent attendre que tu aies joué.

## Ce qui manque vraiment

1. **Tu dessines ta créature une fois, puis plus rien ne change** : ni ton corps, ni ce que les bêtes pensent de toi, ni ce que tu risques.
2. **Il y a des bêtes, mais presque aucun geste envers elles.** On ne peut ni mordre, ni intimider, ni se cacher d'une chasseuse. La touche « Crier » ne fait rien.
3. **Survivre prend environ 18 secondes de gestes par journée de 6 min 30**, et mourir te soigne. Après une demi-heure, rien n'est en jeu.
4. **Beaucoup de bonnes règles existent déjà, mais ne sont pas branchées.** Il faut surtout relier, pas inventer.
5. **Le danger est d'ajouter des calculs que personne ne verra.** Les notes proposent 59 idées ; j'en garde quinze.

## Première vague : mon corps change et j'ai des gestes

Elle part après ce qui est déjà ouvert : sauvegarde des espèces (E7-1c), boire, écosystème à terre (E7-1a), messages et repères (lot O). Rien ne passe devant.

| Ordre | Ce que tu verras | Ce qu'on fait | Taille |
|---|---|---|---|
| 1 | Tapi dans le noir, la chasseuse te perd. Dans un lac, les bêtes savent que tu es dans l'eau. Calme, Vive et Rude se sentent | brancher ce que les bêtes savent de toi (`Wild::prey`, `react.rs`) | petit, 2 lots |
| 2 | La nuit te prend loin de chez toi : tu dors sous un arbre, en appuyant une fois. Mourir te ramène au gîte à l'aube suivante | spec 026, règles 12, 13 et 15 | petit à moyen, 3 lots |
| 3 | Vers sept minutes, après ta première nuit au gîte, trois petits **vraiment** différents t'attendent. Tu en deviens un | ramener la couvée dans le monde ouvert | moyen à gros, 5 lots |
| 4 | Tu mords, la bête se défend ou s'enfuit | chasse, T2 à T4 (T1 est écrit) | moyen |
| 5 | Une bête te barre l'eau : tu te dresses et tu cries. Selon sa force, elle cède, hésite ou vient | « Crier » devient « se montrer » ; de travers elle doute, de face elle charge | moyen, 4 lots, beaucoup de réglages |
| 6 | Tu tues et tu manges ; choisir un corps qui mange de tout devient utile | chasse, T5 et T6, quand la pose de mort est livrée | moyen |
| 7 | Au menu, « Laisser vivre sans toi » remplace « Effacer et recommencer ? », avec une page : ton premier corps, le dernier, tes jours | petit écran, n'attend rien | petit |
| 8 | Une bête que tu as vue entre dans ton bestiaire, avec sa fiche | premier lot du bestiaire (spec 035), demandé par Tom (172) ; lit les fiches gardées par E7-1c | petit |

- **Deux files de front, pas plus** : les bêtes (1, 4, 5) et la vie (2, 3, 6). Le 7 et le 8 se glissent à côté, dès que possible. Le reste du bestiaire vient en deuxième vague.
- **Premier essai avant d'écrire la scène des petits** : une planche de portées des quatre familles. Fait le 27/12 : 25 % visés, 10 % au moins, 5 % ou moins au dernier tour ; les trois se distinguent à l'œil sur planche ([portees.md](../systemes/portees.md)). Si la planche est ratée, on corrige les corps d'abord.
- **Avec le lot 1** : le départ direct du menu donne un corps d'essai de 230 kg, alors qu'une vraie lignée en pèse 15 à 20. Il recevra un corps normal, pour que Tom juge le vrai jeu.

**À la fin de cette vague**, deux demi-heures ne se ressemblent plus. On s'arrête là, Tom joue, et la suite se décide après.

## Deuxième vague : le pays vit et se souvient

| Ce que tu verras | Dépend de |
|---|---|
| Les groupes grossissent, diminuent, changent de place d'une aube à l'autre | E7-1b, E7-3b |
| Une espèce trop chassée part dès qu'elle te voit ; une espèce respectée te laisse approcher. Elles oublient | la chasse et la sauvegarde du pays |
| Une chasseuse suit un troupeau, bondit, manque ou mange, sans que tu y sois pour rien | E7-1b, la chasse ; 5 lots, pas 3 |
| Les têtes se tournent en vague vers le danger, d'un troupeau à l'autre | la ligne précédente |
| Une carcasse attire du monde ; la plus forte mange d'abord | les deux lignes précédentes |
| Un troupeau part en file à l'aube. Tu le suis jusqu'à un pré plein de bêtes et de plantes | E7-1b ; la couleur du sol à `dir-monde` |
| Ton ventre s'arrondit quand une portée se prépare | la couvée ; `dir-creatures` |
| Des abris loin de chez toi, où l'on peut aussi avoir ses petits | spec 017, règle 11 |

C'est la vague la plus longue : presque tout passe par les mêmes fichiers, donc une seule file. **Chaque lot du pays doit se prouver par une scène qu'on voit en dix minutes, sinon il ne part pas.**

## Troisième vague : les formes divergent, et ça finit

| Ce que tu verras | Dépend de |
|---|---|
| Grandir compte : les bêtes qui te chassaient hésitent, et tu manges selon ton poids | la couvée |
| Deux fois par lignée, un petit très différent ouvre un lieu et en ferme un autre : des pelles pour creuser son gîte, des palmes, puis un corps de chasseur qui ne mange plus de plantes | la ligne précédente, la chasse, un ADR pour le régime |
| Une bête connue change : un groupe sur six a les pattes plus longues, puis la moitié, puis tous | parenté (`species_kin`), mutations ; une planche d'abord |
| Une espèce nouvelle garde un air de famille avec sa mère | la même planche |
| À une naissance, tu peux ne devenir aucun de tes petits et les laisser partir. Le jeu montre ce que ta lignée devient mille générations plus tard | pays complet, avec mutations |
| Dans ta partie suivante, tu croises ton ancienne créature, sauvage | la fiche d'espèce (E7-1c) |

**Point d'arrêt honnête** : après chaque vague, le jeu tient debout. Si le temps manque, les deux premières et la page de lignée suffisent à faire un jeu complet.

## À changer, à annuler

Aucune de ces lignes n'est appliquée. Les premières attendent les réponses de Tom ; pour les provisoires, `dir-jeu` changera la règle au moment du lot, et l'écrira.

| Quoi | Où | De qui | Avis |
|---|---|---|---|
| Villes, unités, économie, diplomatie, galaxie, éditeurs de bâtiments et de vaisseaux | `MASTER_PROMPT.md`, première ligne de `CLAUDE.md` | **Tom** | annuler ; geler la tribu (choix 9) |
| « Rien ne revient d'une partie à l'autre » | 172 ; spec 018, règle 1 | **Tom** | une exception (choix 8) |
| « On débloque des parties du corps, des facultés » | 33, contre 42 | **Tom** | garder les déblocages d'apparence et de sons, jamais de capacité |
| « Chaque choix de l'éditeur change une règle » | 66 | **Tom** | c'est la bonne règle, mais elle n'est pas tenue : dans le monde ouvert, les yeux ne servent à rien |
| « Jusqu'à 12 joueurs dès la tranche verticale » | `MASTER_PROMPT.md` | **Tom** | réglé : remplacé par les parties entre amis (211) |
| Cinq âges, le Legs, les Lamelles, l'Autre | 40, 46, 47 | provisoires | geler ; l'Autre n'est plus la fin du jeu |
| La couvée passe en dernier | 42, 150, 173 ; spec 026 | provisoires | changer : première vague |
| Les bêtes montent d'un niveau quand nous avons des petits | 108 ; spec 018, règles 21 et 22 | provisoire | annuler : une bête connue changerait de carrure sans raison visible |
| Une bête tuée brouille toute l'espèce, sans oubli | 109 ; spec 018, règle 27 | provisoire | changer avant de brancher |
| « Rester calme une minute » pour être accepté | spec 018, règle 27 | provisoire | annuler, c'est une attente. Reculer quand la bête menace compte à la place |
| La mort guérit et ramène en arrière ; l'œuf dormant | 43, 55, 133 ; spec 026, règle 13 | provisoires | changer (choix 1) ; œuf annulé |
| Trois souches, puis la Disette | 41 | provisoire | annuler : aucun but obligatoire |
| Portée : 2,5 à 170 kg, 25 % de gain visés, 15 % de perte au plus hors creuser | `brood.rs` ; spec 008 | provisoire | poids et gain en première vague, la perte en troisième |
| Une chasseuse ne chasse qu'à 60 m | spec 018, règle 63 | provisoire | 130 m : les groupes naissent à 80 m les uns des autres au moins |
| « Le décor ne change pas » les bonnes et mauvaises années | spec 018, règle 56 | provisoire | changer : les plantes et les files d'abord, la couleur ensuite |
| Une à quatre espèces nouvelles par heure | 181 ; spec 018, règles 72 et 76 | provisoire | moins souvent, plus franc, plus près du joueur |
| « Jour 2. Les plantes ont repoussé. » | spec 018, règle 62 | provisoire | ne parler que si le pays a changé, et dire où regarder |
| La météo n'a « rien de neuf en jeu » | spec 028 | provisoire | une seule conséquence : la pluie couvre nos pas |
| Première nuit de dix minutes, froid de plus en plus dur, chasseuses posées à la main | 51, 55, 56, 63, 71, 92 | provisoires | tombent avec l'ancienne rive (choix 10) |
| Maîtrise de 0 à 100, 72 déblocages, grappe de cellules, muscle qui grossit à l'usage, quatre saisons | `corps-et-competences.md`, `progression.md`, `le-jeu-complet.md`, 4 | provisoires | annuler |

Le tri complet des 142 décisions de jeu, 26 contradictions entre documents et la liste des règles que rien n'appelle sont dans la note 9. Elle a repris une erreur de `dir-jeu` : ses lignes sur un corps de naissance de 230 kg sont fausses.

## Contradictions tranchées

1. **Quand arrivent les premiers petits ?** La première nuit au gîte en donne toujours. Ensuite, il faut dormir au gîte le ventre plein, au plus tous les deux jours. Ce que tu as fait décide **ce que** portent les petits, jamais **s'il** y en a.
2. **Le temps peut-il sauter ?** Pas dans le monde qu'on joue. Seul l'épilogue file, sur une copie. Sinon on raterait justement ce que le pays raconte, et rien ne se partagerait à plusieurs.
3. **Que retiennent les bêtes ?** Deux choses, pas huit : ce qu'elles pensent de toi, et combien elles sont.
4. **Que fait « Crier » ?** Un seul geste, se montrer. Chaque bête répond selon sa nature et sa force.
5. **Combien de fins ?** Une seule : les laisser partir. La page, l'épilogue, le départ et la créature retrouvée sont les morceaux de cette fin.
6. **Notre espèce peut-elle s'éteindre ?** Jamais pendant qu'on joue. Seulement dans l'épilogue.
7. **Et le jeu à plusieurs ?** Tom a tranché depuis (décisions 211 et 212) : des parties entre amis, hébergées par un joueur, menées par le producteur. Dans nos lots, on tient ses six règles, dont la première : le pays a sa propre horloge, qui ne dépend d'aucun joueur.

## Écarté, et pourquoi

- **Trop proche d'un jeu existant** : dormir des siècles et se réveiller dans un descendant (*Ancestors*) ; mourir et devenir son frère (*Tokyo Jungle*).
- **Trop cher pour ce que ça donne** : la tribu qui nous imite, cinq métiers de membres, grimper aux parois.
- **Incompréhensible sans texte** : fausse alarme, petites bêtes qui nettoient notre peau, espèces dont le corps répond à notre façon de chasser.
- **En double** : crainte et confiance séparées, trois façons de gagner, aubaine du jour et mauvaise année en plus du pré vert.

À surveiller : « manger, rentrer, dormir, recommencer » est aussi le cœur de *Rain World*. Le nôtre reste différent si aucun compteur de nourriture ne s'affiche, si rien ne tue à heure fixe, et si la récompense est un corps.

## Les trois risques

1. **Tom est le seul à jouer.** Le code ira plus vite que les réglages. On n'ouvre pas la deuxième vague avant qu'il ait joué la première.
2. **Tout repose sur la beauté des corps.** Trois petits laids ou pareils, et le plan perd son moteur. D'où la planche d'abord.
3. **Un pays simulé que personne ne remarque.** D'où la preuve par une scène visible.
