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
