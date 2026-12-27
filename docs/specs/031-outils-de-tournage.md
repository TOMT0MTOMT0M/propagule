# Spec 031 : les outils de tournage dans le dépôt

Origine : décision 166, [bilan du film](../studio/bilan-film-2026-12-26.md). Direction : `dir-technique`. Jalon : outillage, hors jeu.

**Le 27/12, Tom a fait supprimer `out/studio/film`** : les chemins cités plus bas sont l'historique, les outils gardés sont dans `scripts/film/`.

**Réduite le 26/12 à 21 h**, demande de Tom : « On à fini de travailler sur le film si jamais on est seulement sur le jeu ». N'entre que ce qui sert à prouver et à regarder le jeu ; le montage reste dans `out/studio/film`, sans lot.

## But

N'importe quelle direction peut filmer ou regarder de près un bout du jeu en une commande, sans refaire les outils du 26/12 ni tenir la fenêtre à la main. Rien de tout cela ne change le jeu.

## Règle de tri

Entre dans le dépôt ce qui **resservira tel quel sur un autre sujet**. Un script qui ne sait rejouer qu'un seul plan du film reste dans `out/studio/film/plans/` et peut disparaître avec lui.

| Entre | Vient de | Va dans |
|---|---|---|
| File de tournage, une prise, version figée | `out/studio/film/{deposer,file,tourner,figer,figer-fichier}.sh` | `scripts/film/` |
| Planche d'une prise (une seule, au lieu de trois) | `planche.py`, `planche.sh` de `dir-jeu` et `dir-monde` | `scripts/film/` |
| Contrôle du son d'un enregistrement | `out/studio/film/son/controle/` | `scripts/film/son/` |
| Caméra libre, ciel sans à-coups, maillage dévoilé | `outils/monde.gd`, `crepuscule.gd`, `monde_maillage.gd` | `godot/tools/film/` |
| Bancs de bêtes : allures, coupe en marche, studio, outils de faune | `faune_allures.gd`, `faune_outils.gd`, `corps_transparence.gd`, `studio_creature.gd` | `godot/tools/film/` |
| Le joueur suivi de près, avec ses vraies commandes, et son corps d'essai | `jeu_pas.gd`, `corps_film.gd` | `godot/tools/film/` |
| Sonde du relief, des lacs et des arbres sans ouvrir le jeu ; contrôle d'un trajet | `out/essaim/dir-monde/film/{sonde.sh,sonde/,verif-plans.gd,lieux4.gd}` | `scripts/sonde/` |
| Relevé des espèces, dont dépend le banc de coupe | `out/essaim/dir-creatures/film/choix/lister.gd` | `scripts/sonde/faune.gd` |

**N'entrent pas** : le montage, les cartons, les effets et le mixage ; `jeu_cellule`, `jeu_goutte`, `jeu_planete`, `jeu_sortie`, `jeu_vol`, `corps_construction`, `faune_troupeau`, les `f10_*` et `f11_*` (un seul plan chacun, ou un essai abandonné) ; `lieux.gd` à `lieux3.gd` (`lieux4.gd` les remplace) ; la musique hors jeu et la partition.

## Règles

1. **Un projet = un dossier** sous `out/film/<nom>/` (plans, version figée, caches). Chaque outil le prend par `--projet=<dossier>` ; aucun chemin du film de décembre ni de `/t/propagule` en dur. `out/studio/film` marche comme projet, sans y rien déplacer.
2. **La fenêtre passe toujours par le jeton** (`scripts/window-token.sh`) : une prise à la fois, `TOM-JOUE` respecté, jeton rendu même après un échec.
3. **Rien de Tom n'est touché** : réglages, parties et caches à part, dans le projet.
4. Une prise rend une ligne : `FILM: PASS <mp4> <durée>` ou `FILM: FAIL <raison>`. Un script qui casse, une option fausse, une fin manquante, une garde dépassée, une mauvaise taille ou un film sans son sont des échecs, et la file passe au plan suivant.
5. Une prise refusée ou ratée ne remplace jamais une prise bonne.
6. La version filmée est prouvée contre son commit, scripts et shaders compris, comme `figer.sh` le fait aujourd'hui. Exception : `--version=<dossier godot>`, donné au dépôt, filme l'arbre de travail d'une direction tel qu'il est au moment de la prise ; l'outil n'y laisse rien et ne touche pas à un `film/` ou à un `override.cfg` qui n'est pas à lui.
7. Les scripts de `godot/tools/film/` n'écrivent aucune règle : ils posent une caméra, un corps, une heure. Aucun fichier du jeu ne les charge.
8. Chaque script GDScript garde son mode d'emploi en tête, avec un exemple de commande qui marche.

## Hors périmètre

Aucune option nouvelle, sauf `--version=` (toutes les directions en ont besoin pour juger un travail pas encore commité, décision 170) et `--seed=` de la sonde ; aucun changement du jeu, des shaders ou des règles. Pas de réécriture de ce qui marche : on déplace, on enlève les chemins en dur, on enlève ce qui est propre au film.

## Preuves de fin

- `bash -n` et `python -m py_compile` sur tout ; aucun chemin en dur (recherche dans les fichiers).
- Sans fenêtre : chaque `.gd` se charge ; la sonde rend une hauteur et un lac connus ; dépôt refusé pour un script faux.
- En fenêtre, dans un projet neuf : un essai de 3 s par caméra (libre, maillage, allures, coupe, joueur suivi), planche regardée ; une prise cassée exprès, suivie d'une prise qui passe.
- `reviewer`, contre cette spec.
- Page `docs/technique/tourner-un-film.md`, ligne dans le tableau des commandes de `verifier-et-lancer.md`.

## Choix provisoires

Le tri ci-dessus ; `jeu_vol.gd` reste dehors (949 lignes pour trois plans), à reprendre si `dir-jeu` en a besoin pour juger la caméra du vol.
