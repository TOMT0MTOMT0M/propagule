# État de PROPAGULE au 22 décembre 2026, après-midi

Relevé au commit `d8b3b2f`, d'après l'historique, les tableaux du studio et les specs. Rien n'a été lancé pour l'écrire. Des sessions écrivaient encore dans le code (changements non commités) : revérifier avant de se fier à une ligne. Détail ligne par ligne : [CHECKLIST.md](CHECKLIST.md) ; jalons : [ROADMAP.md](ROADMAP.md).

Tom a joué à la main à midi. Son verdict : « bonne ébauche ».

Vérification de référence (`bash scripts/verify-commit.sh`, sur l'état commité) : `VERIFY: PASS` au commit `29a8b68`, puis parcours automatique `TOUR: PASS` (menu à l'aube) vers 14 h. Les commits faits depuis n'ont pas été revérifiés pour ce relevé. Détail : [technique/verifier-et-lancer.md](technique/verifier-et-lancer.md).

## Le jeu aujourd'hui

1. Un seul jeu : menu, choix d'une des trois lignées de départ (une partie enregistrée par lignée), choix du lieu sur la Terre de 6200, ouverture de l'orbite à la goutte.
2. Âge de la cellule, vue de dessus : manger, grandir, se diviser, choisir des organites nés du vécu, ranger ses organites dans le Kyste (à l'abri, une fois par palier, rien ne s'y achète), contre trois lignées de bots. Au quatrième palier, un bilan.
3. Sortie de l'eau jouée : l'eau se retire, première inspiration. La forme de la cellule donne le corps de la créature.
4. Sur la rive : boire, manger, froid, chaleur, chutes, maladie, noyade, rivière à courant, une chasseuse, un gîte. La première mort de la partie est rattrapée. La créature court, saute, nage, plonge et, selon son corps, vole.
5. À l'aube : portée de trois petits, chacun avec une différence de corps, un gain et un prix en pourcentages ; on en garde un et l'on vit des jours de plus en plus durs.
6. Dix sites, dont un caché, avec chacun sa rive, son relief, son abri, sa nourriture et son arrivée. Neige en relief que les corps creusent. Ailes en tissu et peau souple (partiel : voir [les créatures](systemes/creatures.md)).
7. Autour : Strate à cinq couches, guide, réglage des touches, options de confort, panneaux Commandes (sensibilité, inversions, zones mortes) et Image (préréglages), musique adaptative sur un motif de quatre notes, sons et voix procéduraux.

Pas encore là : écran de l'éditeur de créature ([spec 011](specs/011-la-trame-editeur-de-creature.md) ; [règles](systemes/la-trame.md) écrites, écran en cours), parties différentes visibles en jeu ([spec 012](specs/012-la-donne-tirage-par-partie.md) ; [règles](systemes/la-donne.md) écrites, branchement en cours), creuser et grimper, pistes de Lignée, crédits, multijoueur (mis de côté), âges suivants. L'Affût et l'Aplomb (deux autres chasseurs) sont écrits dans les règles ; leur dessin sur la rive est en cours. La faune tirée par graine existe en Rust mais n'est pas branchée : la chasseuse de la rive a toujours le même corps ([faune](systemes/creatures-faune.md)).

## Lancer

**Version jouable figée (à part du travail en cours)** : rafraîchie par la ronde de `dir-technique` (`bash scripts/ronde.sh`, environ toutes les heures la nuit du 22 au 23/12) sur chaque état dont la vérification, le contrôle de rive et le parcours automatique du menu à l'aube passent sans ligne d'erreur. Commit figé et heure : `out\jouable\JOUABLE.txt` ; historique des rondes : `out\studio\rondes.log`. Dernier relevé écrit ici : **`0ad166c`, 23/12/2026, 8 h 32** (25 captures dans `out/studio/tour-0ad166c/`, chasseuse non vue). Pour jouer, double-clic sur `T:\propagule\JOUER.cmd`, ou :

```powershell
T:\propagule\JOUER.cmd
```

La console du jeu est écrite dans `out\console\jeu-<date>.log` (copie du dernier essai : `out\console\dernier.log`). `JOUER.cmd travail` lance l'arbre de travail à la place. Sans le lanceur : `& "T:\tools\godot\4.8\Godot_v4.8-stable_win64.exe" --path T:\propagule\out\jouable\godot`. Le réglage vidéo enregistré de Tom est « ultra », plein écran : les mesures et la cible de 60 images/s portent sur « élevé » ([perf.md](studio/perf.md)).

Arbre de travail :

Une première fois, et après toute modification du Rust (Git Bash, fenêtres Godot fermées) :

```bash
bash scripts/smoke.sh
```

Le script compile et copie le pont en release, depuis l'arbre en cours. Dans le studio, seule `dir-technique` reconstruit le pont du jeu : elle prend la DLL dans `out/verif/tree` après un `bash scripts/verify-commit.sh` au vert ([procédure](technique/verifier-et-lancer.md), [charte](studio/README.md)).

Puis, en PowerShell :

```powershell
& "T:\tools\godot\4.8\Godot_v4.8-stable_win64_console.exe" --path T:\propagule\godot
```

Le jeu s'ouvre sur le menu. Pour sauter à un âge : ajouter `-- --start=play` (cellule) ou `-- --start=creature` (rive). Autres arguments : [spec 010](specs/010-assemblage.md).

Touches par défaut (réassignables dans les options ; sur la rive, [le guide affiche les touches réellement assignées](systemes/rive-guide-touches-sons.md)) :

| Cellule | Clavier et souris | Manette |
|---|---|---|
| Nager | ZQSD, flèches, ou clic gauche maintenu | stick gauche |
| Effort | Espace ou clic droit | A ou gâchette droite |
| Se diviser | F | Y |
| Choisir une ébauche | 1, 2, 3 | croix gauche, haut, droite |
| Former le Kyste (à l'abri) | E | X |

| Rive | Clavier et souris | Manette |
|---|---|---|
| Se déplacer, regarder | ZQSD ou flèches ; souris, molette | stick gauche, stick droit |
| Courir | Maj | gâchette droite |
| Bondir ; **tenir** : voler, remonter | Espace | A |
| Se baisser, piquer, plonger | Ctrl | gâchette gauche |
| Manger, boire, dormir (maintenir) | E ou clic gauche | X |
| Crier | V | Y |

Pause : Échap ou Start.

## Retours de l'essai de Tom

Chaque point est porté par une direction du studio ; l'avancement est dans son tableau, qui fait foi.

| Retour | Porté par | Au moment du relevé |
|---|---|---|
| Phase cellule trop rapide | [dir-jeu](studio/dir-jeu.md) | [règles adoucies](systemes/cellule-rythme-refus-souffle.md) (`54162d2`), non rejouées à la main |
| Ennemis trop rapides, qu'on ne sème jamais | [dir-jeu](studio/dir-jeu.md) | [essoufflement des poursuivants](systemes/cellule-rythme-refus-souffle.md) en cellule (`54162d2`), non rejoué à la main |
| Pas assez de nourriture | [dir-jeu](studio/dir-jeu.md) | plus de grains en cellule (`54162d2`), non rejoué à la main |
| Vers la troisième évolution, certaines cellules deviennent impossibles à manger et l'énergie ne remonte plus | [dir-jeu](studio/dir-jeu.md) | fenêtre des bouches élargie et [raison du refus affichée](systemes/cellule-rythme-refus-souffle.md) ; non rejoué à la main |
| Caméra de la créature bizarre, surtout en vol | [dir-jeu](studio/dir-jeu.md) ; pose de vol : [dir-creatures](studio/dir-creatures.md) | [caméra refaite](systemes/camera-de-la-rive.md) (`c36b280`), pilote automatique seulement |
| Options de sensibilité manquantes | [dir-jeu](studio/dir-jeu.md) | [panneau Commandes](systemes/options-commandes-image.md), réglages lus par le jeu ; non essayé à la main |
| Options vidéo manquantes (préréglages et réglages séparés) | [dir-jeu](studio/dir-jeu.md), [dir-technique](studio/dir-technique.md), [dir-monde](studio/dir-monde.md) | [panneau Image](systemes/options-commandes-image.md) appliqué à la rive ; non essayé à la main, coût non mesuré |
| Partie créature : une ébauche, manque de réalisme | [dir-creatures](studio/dir-creatures.md), [dir-monde](studio/dir-monde.md) | [peau et yeux](systemes/creatures-peau.md) refaits, vus sur planche, non essayés en jeu ; [ailes](systemes/creatures-ailes.md) et [allures](systemes/creatures-pose-et-allures.md) en chantier |
| Les modèles 3D (pierres, etc.) se traversent | [dir-monde](studio/dir-monde.md) | en cours (lot « modèles ») |
| Textures répétitives et sans relief | [dir-monde](studio/dir-monde.md) | en cours ([étude](references/textures.md)) |
| Effet « waouh » : reflets du ciel la nuit, nuages volumétriques optimisés, petits détails | [dir-monde](studio/dir-monde.md), avec [dir-son](studio/dir-son.md) | en cours ([étude](references/effet-waouh.md)) |
| HUD pas partout au style « Membrane », police pas appliquée partout | [dir-jeu](studio/dir-jeu.md) | [thème et police communs](systemes/ecran-style-membrane.md) (`25b8ea4`) ; pas joué à la main, juge pas lancé |
| Un éditeur de créature au début | [dir-jeu](studio/dir-jeu.md), [dir-creatures](studio/dir-creatures.md), [dir-technique](studio/dir-technique.md) | [spec 011](specs/011-la-trame-editeur-de-creature.md) ; [règles](systemes/la-trame.md) écrites, écran en cours |
| Des parties différentes à chaque fois | les cinq directions | [spec 012](specs/012-la-donne-tirage-par-partie.md) ; [règles](systemes/la-donne.md) écrites, branchement en cours |

## Jamais vérifié

- **Le son à l'oreille** : aucune session ne peut écouter ; les sons sont seulement analysés. Extraits dans `out/studio/son/`. Fonctionnement, branchements et limites du son : [son/](son/README.md). Pas encore relié au jeu : le son de la Trame, le frôlement d'herbe haute, le retrait du fond en danger sur la rive.
- **La performance dans le vrai jeu** : le banc de la rive est mesuré au calme (23/12, 6 h 29, `2811b3a`) : « moyen » 11,1 ms (90 images/s), « élevé » 15,1 ms (66), « ultra » 22,2 ms (45), soit un quart de moins que la veille ; le vrai jeu en « élevé » tourne à 55 images/s de jour et 44 à 50 la nuit, sur un seul passage, avec des à-coups de 100 à 340 ms ([perf.md](studio/perf.md)). Non mesurés : cellule, ouverture, globe.
- **La manette**, dans aucun écran.
- Ce que Tom n'a pas signalé n'est pas pour autant essayé : on ne sait pas jusqu'où son essai est allé (vol, plongée, nuit entière, portée).
- **La durée réelle** d'une phase cellule et d'une journée, et la difficulté : toutes les valeurs de jeu sont provisoires.

## Décisions provisoires qui attendent Tom

Les décisions 40 à 71 de [decisions.md](propositions/decisions.md) sont provisoires (arc du jeu, mort, sauvegarde, Kyste, dangers, netteté et précalcul, éditeur, tirage par partie), ainsi que toutes les valeurs des specs 009 à 012. Les décisions 1 à 39 restent révisables.

## Travail en cours

Le travail est organisé en studio : cinq directions et un producteur ([charte](studio/README.md)). Tableaux : [jeu et interface](studio/dir-jeu.md), [monde](studio/dir-monde.md), [créatures](studio/dir-creatures.md), [son](studio/dir-son.md), [technique](studio/dir-technique.md) ; demandes entre directions autour du pont Rust : [pont.md](studio/pont.md).

Les taux de complétion du relevé du matin (commit `b0e3079`) ne sont pas repris ici : ils datent d'avant les ajouts de la journée. Les comptages sont dans la synthèse de [CHECKLIST.md](CHECKLIST.md), qui n'inclut pas les derniers ajouts de Tom.
