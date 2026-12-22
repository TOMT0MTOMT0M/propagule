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

**Ce sont des comptages de lignes de la checklist, pas une mesure de qualité** : (✅ + moitié des 🟧) sur le nombre de lignes, écartées (❌) exclues. Une ligne vaut une autre, qu'il s'agisse d'un grain de pollen ou d'un âge entier, et ✅ veut dire « code présent et branché », pas « essayé ».

| Phase ou système | ✅ | 🟧 | ⬜ | Lignes | Taux |
|---|---|---|---|---|---|
| Ouverture | 3 | 2 | 2 | 7 | 57 % |
| Cellule | 57 | 35 | 28 | 120 | 62 % |
| Passage cellule vers créature | 3 | 2 | 2 | 7 | 57 % |
| Créature : corps | 13 | 23 | 16 | 52 | 47 % |
| Créature : marche | 12 | 1 | 0 | 13 | 96 % |
| Créature : vol | 6 | 2 | 0 | 8 | 88 % |
| Créature : nage | 5 | 2 | 0 | 7 | 86 % |
| Créature : creuser | 0 | 3 | 3 | 6 | 25 % |
| Monde : paysage | 34 | 51 | 40 | 125 | 48 % |
| Monde : météo et événements rares | 4 | 9 | 1 | 14 | 61 % |
| Monde : sites et écosystème | 7 | 17 | 5 | 29 | 53 % |
| Dangers et but | 2 | 13 | 7 | 22 | 39 % |
| Progression et déblocages | 11 | 13 | 10 | 34 | 51 % |
| Interface et menus | 11 | 14 | 0 | 25 | 72 % |
| Sauvegarde | 0 | 3 | 0 | 3 | 50 % |
| Son et voix | 8 | 7 | 2 | 17 | 68 % |
| Multijoueur (mis de côté) | 1 | 2 | 0 | 3 | 67 % |
| Âges suivants (Écho, Empreinte, Autre) | 0 | 1 | 5 | 6 | 8 % |
| Moteur, licences, outils | 3 | 2 | 1 | 6 | 67 % |
| **Ensemble** | **180** | **202** | **122** | **504** | **56 %** (45 % hier) |

Les petites sections sont peu fiables : « multijoueur 67 % » compte trois lignes dont une « mis de côté » respectée, alors que rien n'est jouable à plusieurs.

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
- **Écart à trancher, 45** : « le souffle seul à l'écran, les jauges sous 40 % » ; la rive affiche ventre, eau et chaleur en permanence.
- Les décisions 1 à 39 restent révisables ; la 8 (Godot 4.7.2) est remplacée par l'[ADR 0004](adr/0004-passage-a-godot-4.8.md) (décision 53).

## Les cinq prochaines choses

1. **Jouer vingt minutes**, clavier puis manette, son allumé, et noter ce qui gêne. Tout le reste se règle là-dessus.
2. **Dire au joueur qu'il peut voler et plonger** : conseils à l'écran, jauge d'air, caméra qui suit sous l'eau et en vol (reste de la [spec 005](specs/005-corps-et-capacites.md)).
3. **Donner à la créature jouée les organes de l'an 6200** : voiles d'échine, antennes, leurre et branchies existent, mais seulement dans la scène de démonstration.
4. **La ponte et le choix du petit à l'aube** : c'est ce qui manque pour que la lignée continue à terre.
5. **Que le lieu change la rive** : plantes, eau, danger, et non le seul climat.
