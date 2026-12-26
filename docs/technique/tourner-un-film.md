# Filmer un bout du jeu pour le juger

Pour voir une bête marcher, une caméra suivre, une lumière tourner : une prise de quelques secondes, en pleine qualité, regardée sur une planche. Outils : `scripts/film/`, caméras : `godot/tools/film/`. Ils viennent du film du 26/12/2026 (spec [031](../specs/031-outils-de-tournage.md)).

Une prise se rend image par image : elle montre l'image et le mouvement justes, **jamais la fluidité**. Pour des images par seconde : `scripts/perf-bench.sh`.

## En trois commandes

```bash
# Depuis sa copie de travail, code pas encore commité : --version= désigne le jeu à filmer
bash scripts/film/deposer.sh --projet=allures --version=godot --essai 1-foret -- --script res://tools/film/monde.gd -- \
  --world=open --seed=1 --no-herds --no-music --at=23469.5,25639.9 --hour=0.38 --secondes=3 --cles="0:0,0,1.5,166,2,55;3:-6.92,1.98,1.5,166,2,55"
bash scripts/film/file.sh --projet=allures                   # en tâche de fond
python scripts/film/planche.py --projet=allures /t/propagule/out/film/allures/planche.jpg essai-1-foret --images=12
```

**Arrêter la file** : `touch /t/propagule/out/film/allures/plans/file/STOP` ; elle finit sa prise d'abord. **Avant de la relancer, ôter `STOP`**, sinon elle s'arrête aussitôt. Toujours le chemin complet : `out/film/…` écrit depuis une copie de travail désigne le `out/` de la copie, pas celui du projet.

**Quel jeu est filmé**, au choix, plan par plan :

- `--version=<dossier godot>` : un arbre de travail, tel qu'il est **au moment de la prise**, pas du dépôt. Il doit avoir sa DLL (`install-bridge.sh`) et être importé. `film/` et `override.cfg` y sont posés le temps d'une prise ou d'un dépôt, puis retirés ; s'il en a déjà à lui, l'outil refuse. `out/jouable` est refusé.
- Sans `--version=` : la version figée du projet, à faire une fois par `figer.sh`. Pour une série qui doit rester comparable.

`--projet=` : un nom, rangé dans `out/film/<nom>/`, ou un dossier entier. Un chemin relatif part de l'arbre principal, même lancé d'une copie de travail.

| Outil | Rend |
|---|---|
| `figer.sh --projet=<p> [commit]` : copie `out/jouable` et la compare au commit, scripts et shaders compris | `FIGER: PASS` ou `FAIL` |
| `figer-fichier.sh --projet=<p> <commit> <fichier>` : la version en cours plus un seul fichier, pour comparer avant et après | idem |
| `deposer.sh --projet=<p> [--version=<godot>] [--essai] [--garde=240] [--rang=50] <nom> -- <arguments de Godot>` : vérifie sans fenêtre que le script se charge, puis met en file | `FILE: PASS` ou `FAIL` |
| `file.sh --projet=<p>` : tourne les plans l'un après l'autre ; un échec n'arrête pas la file | une ligne par prise dans `plans/FILE.md` |
| `tourner.sh` : une prise ; appelé par la file | `FILM: PASS <mp4> <durée>` ou `FILM: FAIL <raison>` |
| `planche.py --projet=<p> <sortie.jpg> <plan>[@seconde] …` ou `<plan> --images=12 [--de= --duree=]` | `PLANCHE: PASS` ou `FAIL` |
| `son/controle.py <prise.mp4> [--planche=<png>]` : niveau, crête, saturation, silences, mono, musique restée | `SON: PASS` ou `FAIL` |

- **D'abord `--essai`** : 960×540, qualité moyenne, fichier `essai-<nom>`. Puis la prise : 1920×1080, ultra, 60 images/s.
- Une prise donne `plans/<nom>.mp4`, sa piste `.wav` et trois images. **La juger sur six à douze images**, pas sur trois : trois cachaient les défauts de cadrage.
- **Rang** : le plus petit passe d'abord. **Garde** : secondes de fenêtre, de 1 à 240, 240 par défaut ; donner la plus courte qui suffit, tout le monde attend derrière.
- Refaire une prise : la déposer sous le même nom. Elle ne remplace la précédente que si elle est bonne ; ratée, elle reste dans `prise/<nom>/`, à regarder.
- **Une file par projet, plusieurs files à la fois** : chaque prise prend la fenêtre par le jeton, à son tour, puis la rend. Deux projets qui filment le même arbre : donner des noms différents à leurs scripts de caméra. Si Tom joue, le plan reprend sa place dans la file.
- Réglages et parties à part, dans `<projet>/appdata` : rien de Tom n'est touché. Ce dossier garde des parties enregistrées, ce n'est pas qu'un cache.

## Quelle caméra

Le mode d'emploi de chacune est en tête de son fichier, avec un exemple.

| `res://tools/film/…` | Pour juger |
|---|---|
| `monde.gd` | un lieu, un trajet libre dans le monde ouvert |
| `crepuscule.gd` | la lumière, quand l'heure avance pendant le plan |
| `monde_maillage.gd` | le relief et son maillage |
| `faune_allures.gd` | les allures d'une espèce |
| `corps_transparence.gd` | un corps en coupe, en marche |
| `jeu_pas.gd` | le joueur suivi de près, avec ses vraies commandes |

Le jeu filmé doit contenir ces fichiers : une version figée ou un arbre plus vieux qu'eux ne les a pas, et le dépôt répond « script absent ».

## Écrire sa caméra

La poser dans `<projet>/plans/`, sous-dossiers admis, noms tous différents ; elle s'appelle alors `res://film/<nom>.gd`. Aucun fichier du jeu n'est modifié.

- `extends SceneTree` ; charger la scène, attendre qu'elle soit prête, puis `print("FILM: DEBUT %d" % Engine.get_process_frames())` ; à la fin `print("FILM: FIN %d" % Engine.get_process_frames())` et `quit()`.
- Sans ces deux lignes, le chargement reste dans la prise ; une seule des deux, et la prise est ratée. Sans `quit()`, la garde coupe et la prise est perdue.
- Compter en images (60 = 1 s) ou en `delta`, jamais avec `Time.get_ticks_msec()`.
- Pas de souris, de menu ni de changement de taille : appeler la fonction, ou envoyer une action.

## Pièges connus

- `--write-movie` ignore `--resolution` : la taille vient de `override.cfg`, écrit dans la version filmée. Sans bordure, sinon la barre des tâches rogne l'image à 1061 pixels.
- Le film brut s'arrête à 4 Go : une à deux minutes, chargement compris. L'outil coupe avant, et la prise est ratée.
- Une erreur de script ne ferme pas Godot : l'outil l'arrête lui-même.
- Windows peut tenir un dossier de version ouvert : `figer.sh` en fait un neuf et change `version/ICI`.
- Les sons du jeu se calculent en fond au premier lancement : un son pas prêt est muet. Refaire la prise.
- `file.sh` tué brutalement laisse `plans/file/verrou` : le message donne la commande pour l'ôter. Relancée, la file arrête la prise restée seule et remet son plan en attente (`plans/file/en-cours/`).
- Machine coupée ou outil tué de force pendant une prise : `film/` et `override.cfg` restent dans l'arbre filmé, **à ne pas commiter**. Relancer la file du projet, ou refaire un dépôt sur cet arbre, les retire.
- Un projet pèse vite plusieurs gigaoctets : le supprimer une fois le jugement rendu.

## Limites

Le contrôle du son mesure, il n'écoute pas. Une prise muette par choix (planète, vue satellite) y rend `FAIL`. « Musique restée » est un soupçon, calé sur la musique du jeu.
