# Spec 010 : assemblage, un seul jeu

But : lancer `scenes/game.tscn` et jouer d'un bout à l'autre, avec une seule partie qui passe d'un âge
au suivant.

## Parcours

Menu, choix du lieu, ouverture, âge de la cellule, bilan, sortie de l'eau, première nuit de la
créature, aube ou mort, puis un jour de plus.

## Lancer

- Jouer : `godot --path godot` (scène principale).
- Démonstration : `-- --autoplay --haste --shots=<dossier absolu>` joue tout seul en abrégeant les âges.
- Sauter à un âge : `--start=menu|globe|opening|play|creature`, avec `--site=<id>` et `--seed=N`.
- `--save=<fichier>` choisit la sauvegarde ; une démonstration écrit toujours dans un fichier d'essai.

## Qui fait quoi

- `godot/game/game.gd` enchaîne les écrans et sauvegarde ; aucune règle.
- `godot/game/save_file.gd` : une partie, texte JSON avec empreinte, écriture par renommage, copie
  `.bak`. Un fichier abîmé est mis de côté (`.illisible`), la copie prend le relais.
- `PropaguleBridge.start_game` : la partie du jeu, règles de la spec 009 allumées (`Complements::ALL`,
  modificateurs du site). `start_solo*` ne changent pas : les essais s'appuient dessus.
- Le bilan, le surcroît, le classement et les caractères sont lus dans le monde local
  (`Solo::insight`). En ligne, il faudra les faire passer par le protocole.
- Reprise de la cellule : graine, lieu, forme et palier de la lignée, bilan cumulé. La place exacte et
  les autres cellules ne sont pas gardées.

## La première nuit

- Règles : `crates/core_sim/src/shore.rs` (entiers, pas fixe, graine), exposées par `ShoreSim`. Faim,
  soif, froid, noyade, chasseuse, gîte, aube. `godot/shore/shore_stage.gd` dessine et transmet.
- Corps : `CreatureBody.heir(cellule)`, la forme de la cellule règle la créature. Marche, course, saut
  et nage en surface viennent de `walker.rs`.
- Journée : crépuscule à 6 min 30, nuit à 7 min 30, aube à 10 min. Au gîte, la nuit passe en 20 s.
- Chasseuse : rien pendant 90 s, puis elle s'annonce avant de charger. Première morsure : blessée ;
  la seconde tue. L'eau profonde et le gîte l'arrêtent.
- Mort : retour à la rive de départ. Aube : « un jour de plus », plus froid.
- Sauvegarde : au départ, puis aux moments sûrs, en pause et en quittant.
- Trois dépôts de Strate : Anneaux de veille, Boue de fuyarde, Limon d'en face.
- Essais : `--sky=clear|rain|snow|thunder`, `--hour=N` (1 crépuscule, 2 nuit), `--prowl` (chasseuse
  tout près), `--resume`.

## Reste à faire

- Toutes les valeurs sont provisoires : personne n'a encore joué à la main.
- Le relief est le même pour tous les lieux ; seuls le climat et le ciel changent.
- `experience` et `touch_loss` sont lus par le pont mais pas affichés.
- La lignée ne pond pas encore (spec 008) : une mort ramène la même créature.
- Le vol reste à part : il faut l'état de vol dans `walker.rs`, le voile dans la peau et la pose
  d'aile (spec 005, « Pour brancher le reste »).
- En ligne : le bilan et la rive ne passent pas par le protocole.
