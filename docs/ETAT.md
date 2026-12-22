# État de PROPAGULE au matin du 22 décembre 2026

Relevé au commit `b0e3079`, en lisant le code. Rien n'a été lancé pour l'écrire. Détail ligne par ligne : [CHECKLIST.md](CHECKLIST.md) ; jalons : [ROADMAP.md](ROADMAP.md).

## Le jeu aujourd'hui

1. Un seul jeu : menu, choix du lieu sur la Terre de 6200, ouverture de l'orbite à la goutte.
2. Âge de la cellule, vue de dessus : manger, grandir, se diviser, choisir des organites nés du vécu, contre trois lignées de bots. Au quatrième palier, un bilan.
3. Sortie de l'eau : la forme de la cellule donne l'un de quatre plans de corps à la créature.
4. Première nuit sur la rive : boire, manger, froid, rivière et courant, une chasseuse, un gîte, l'aube ou la mort ; puis des jours de plus, plus froids. La créature court, saute, nage, plonge et, selon son corps, vole.
5. Sauvegarde automatique d'une partie, Strate (neuf dépôts), guide, sons procéduraux. Pas de ponte, pas de descendance à terre, pas de troisième âge.

Un travail sur le vol (la chasseuse guette l'eau et le gîte quand on vole) était en cours et non commité à l'heure du relevé.

## Lancer

Une première fois, et après toute modification du Rust (Git Bash, Godot fermé) :

```bash
bash scripts/smoke.sh
```

Puis, en PowerShell :

```powershell
& "T:\tools\godot\4.8\Godot_v4.8-stable_win64_console.exe" --path T:\propagule\godot
```

Le jeu s'ouvre sur le menu. Pour sauter à un âge : ajouter `-- --start=play` (cellule) ou `-- --start=creature` (rive). Autres arguments : [spec 010](specs/010-assemblage.md).

| Cellule | Clavier et souris | Manette |
|---|---|---|
| Nager | ZQSD, flèches, ou clic gauche maintenu | stick gauche |
| Effort | Espace ou clic droit | A ou gâchette droite |
| Se diviser | F | Y |
| Choisir une ébauche | 1, 2, 3 | croix gauche, haut, droite |

| Rive | Clavier et souris | Manette |
|---|---|---|
| Se déplacer, regarder | ZQSD ou flèches ; souris, molette | stick gauche, stick droit |
| Courir | Maj | gâchette droite |
| Bondir ; **tenir** : voler, remonter | Espace | A |
| Se baisser, piquer, plonger | Ctrl | gâchette gauche |
| Manger, boire, dormir (maintenir) | E ou clic gauche | X |
| Crier | V | Y |

Pause : Échap ou Start. Le guide de la rive ne dit pas encore qu'on peut voler ni plonger.

## Taux de complétion

**Ce sont des comptages de lignes de la checklist, pas une mesure de qualité** : (✅ + moitié des 🟧) sur le nombre de lignes, annulées (❌) et optimisation reportée exclues. Une ligne vaut une autre, qu'il s'agisse d'un grain de pollen ou d'un âge entier, et ✅ veut dire « code présent et branché », pas « essayé ».

| Phase ou système | ✅ | 🟧 | ⬜ | Lignes | Taux |
|---|---|---|---|---|---|
| Ouverture | 4 | 0 | 1 | 5 | 80 % |
| Cellule | 40 | 22 | 17 | 79 | 65 % |
| Passage cellule vers créature | 1 | 2 | 1 | 4 | 50 % |
| Créature : corps | 10 | 8 | 9 | 27 | 52 % |
| Créature : marche | 6 | 1 | 0 | 7 | 93 % |
| Créature : vol | 2 | 1 | 0 | 3 | 83 % |
| Créature : nage | 1 | 2 | 0 | 3 | 67 % |
| Créature : creuser | 0 | 2 | 0 | 2 | 50 % |
| Monde : paysage | 35 | 65 | 20 | 120 | 56 % |
| Monde : météo et événements rares | 5 | 2 | 1 | 8 | 75 % |
| Monde : sites et écosystème | 4 | 13 | 5 | 22 | 48 % |
| Dangers et but | 1 | 10 | 4 | 15 | 40 % |
| Progression et déblocages | 9 | 9 | 9 | 27 | 50 % |
| Interface et menus | 9 | 7 | 0 | 16 | 78 % |
| Sauvegarde | 0 | 1 | 0 | 1 | 50 % |
| Son et voix | 9 | 7 | 0 | 16 | 78 % |
| Multijoueur (mis de côté) | 0 | 2 | 0 | 2 | 50 % |
| Âges suivants (Écho, Empreinte, Autre) | 0 | 0 | 4 | 4 | 0 % |
| Moteur, licences, outils | 3 | 2 | 0 | 5 | 80 % |
| **Ensemble** | **139** | **156** | **71** | **366** | **59 %** |

Les petites sections sont peu fiables : « multijoueur 50 % » ne compte que 2 lignes, alors que rien n'est jouable à plusieurs.

Ce comptage porte sur la checklist nettoyée le 22 décembre : 99 doublons retirés ; 45 lignes annulées et 6 lignes d'optimisation reportée sont hors du calcul. La répartition par phase a été refaite à cette occasion : les taux ne se comparent pas ligne à ligne aux précédents.

## Jamais essayé par un humain

- **Le jeu à la main**, du menu à l'aube : seuls des pilotes automatiques et des captures.
- **La manette**, dans aucun écran.
- **Le son à l'oreille** : ambiances, ouverture, voix.
- **La durée réelle** d'une phase cellule et d'une journée (dix minutes sur le papier).
- **La performance** : aucune mesure à jour (reportée à l'optimisation d'ensemble).
- **Le plaisir et la difficulté** : toutes les valeurs de jeu sont provisoires.

## Décisions provisoires qui attendent Tom

Voir [decisions.md](propositions/decisions.md).

- **40 à 52** : arc en cinq âges, trois souches, couvée, mort, dureté, écran, Legs, fin, sauvegarde, menu, musique, première nuit, Étiage.
- **54 à 57** : créature d'environ 19 kg (la [spec 008](specs/008-creature-jouable.md) disait 3 à 6 kg), reprise sur la même rive avec le même corps, jours de plus 15 % plus froids, journée de dix minutes.
- **Spec 009** (règles de cellule : fenêtre des bouches, contact, surcroît, tempéraments, ébauches, fin, sites) et **spec 010** (assemblage) : toutes les valeurs.
- **45** : appliquée telle qu'écrite (souffle seul, anneaux sous 40 %) ; à valider en jouant.
- **Noyade** (marge de 15 s) : valeurs provisoires dans la spec 010.
- Les décisions 1 à 39 restent révisables ; la 8 (Godot 4.7.2) est remplacée par l'[ADR 0004](adr/0004-passage-a-godot-4.8.md) (décision 53).

## Les cinq prochaines choses

1. **Jouer vingt minutes**, clavier puis manette, son allumé, et noter ce qui gêne. Tout le reste se règle là-dessus.
2. **Faire essayer le vol et la plongée** : conseils et bulles d'air sont là, jamais joués à la main.
3. **Relier les organes visibles aux capacités** : ils suivent l'héritage de la cellule, sans effet propre.
4. **La ponte et le choix du petit à l'aube** : c'est ce qui manque pour que la lignée continue à terre.
5. **Que le lieu change la rive** : plantes, eau, danger, et non le seul climat.
