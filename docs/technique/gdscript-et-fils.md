# GDScript sur plusieurs fils : le premier passage peut fermer le jeu

Trouvé dans la nuit du 31/12/2026 au 01/01/2027. **Défaut de Godot 4.8**, pas du jeu : godotengine/godot#124010, ouvert ; correction en brouillon (#124887), dans aucune version publiée.

## Ce qui se passe

Un calcul dont les deux termes n'ont **pas de type connu à l'écriture** (`form.high * wide`, où `form` est un dictionnaire) choisit sa fonction à sa première exécution et la range pour les suivantes. Godot range d'abord « c'est prêt », puis l'adresse de la fonction. Un second fil qui passe entre les deux appelle l'adresse vide : le jeu se ferme net, sans une ligne au journal (code 139, `0xC0000005`, exécution de `0x0`).

Il faut donc trois choses ensemble : un calcul sans type, plusieurs fils dans la même fonction, et la première fois. C'est rare et au hasard.

## Preuves

| Essai | Arrêts nets |
|---|---|
| Petit programme, calculs sans type, 8 fils | 4 sur 4 |
| Le même, types déclarés | 0 sur 4 |
| Le même, un premier passage seul avant les fils | 0 sur 4 |
| Nos arbres (`tree_forms.gd`), copie neuve à chaque tour, tous les cœurs | 2 sur 3 lancements de 250 tours |
| Chargement réel des arbres, tous les cœurs (`dir-monde`) | 3 sur 270 (2 sur 150 avec l'ombre du feuillage, 1 sur 120 sans) |
| Le même, arbres typés (`6f3c5ee8`) | 0 sur 300. Au rythme d'avant, 300 chargements sans arrêt avaient encore environ 4 chances sur 100 d'arriver par hasard : la preuve forte est l'outil qui force la panne, 1 550 tours sans arrêt |
| Avant correction, sur deux cœurs seulement | 0 sur 302 |

Les six premiers rapports de Windows, dont ceux des deux arrêts réels, donnent la même instruction : `Godot_v4.8-stable_win64.exe+0x660538`. Les arrêts du 31/12 à 20:01, 20:28, 22:11 et 23:40 n'ont pas de rapport : même allure, cause **probable**, pas prouvée.

## La règle

Dans toute fonction qui peut tourner sur un fil, et dans celles qu'elle appelle :

1. **Typer les termes avant de calculer** : `var high: float = form.high`, puis `low / (thick * high)`. Cela vaut pour `+ - * / %`, les comparaisons, `==`, `not` et les textes collés. Une valeur lue dans un dictionnaire, un tableau sans type, un `Callable` ou un appel dynamique n'a pas de type.
2. **Ne jamais comparer ni nier un objet, même typé** : `noeud == null`, `noeud != null` et `not noeud` passent par le même chemin fautif (essayé : le jeu se ferme). Écrire `is_instance_valid(noeud)`, ou `if noeud:`. `match` sur une valeur sans type est dans le même cas ; `and`, `or` et `if x:` ne le sont pas.
3. À défaut, **faire le premier appel seul** et attendre sa fin avant de lancer les autres. Cela ne protège que les branches et les types rencontrés ce jour-là : un pis-aller.
4. Le Rust du pont n'est pas concerné.

Les tâches de groupe (`add_group_task`) d'abord : tous leurs fils entrent dans la même fonction au même instant. Puis les tâches simples lancées à plusieurs, et les fonctions partagées avec le fil principal.

## Le contrôle automatique

`bash scripts/verif-fils.sh` rend `FILS: PASS` ou `FILS: FAIL` avec chaque calcul fautif, sans fenêtre, en 45 secondes plus l'attente d'une place. Godot dit lui-même quels termes n'ont pas de type. Les fonctions lancées sur un fil sont listées dans `scripts/fils.txt` : **un lancement neuf qui n'y est pas fait échouer le contrôle**. Une ligne « un seul fil : raison » signale sans faire échouer.

- `bash scripts/verif-fils.sh godot/x/y.gd` : un seul script. `--notes` : les appels qu'il n'a pas pu suivre. `--essai` : l'outil contre ses 55 cas connus.
- **À chaque vérification de commit** (`verify.sh`, lancé par `verify-commit.sh`), il est strict : un seul calcul sans type, ou un lancement absent de la liste, fait échouer la vérification. Le jeu est à zéro depuis le 01/01/2027 (415 calculs corrigés, son, monde et technique).
- **Il ne voit pas** où mène un appel sur une variable sans type déclaré, ni certains `Callable` ; `--notes` les nomme (55 au 01/01/2027, relus : presque tous rappellent une petite fonction du son que l'outil lit par ailleurs). De vrais défauts se cachaient derrière l'un d'eux, `ground.gd` : typer la variable, ou ajouter la fonction appelée à `scripts/fils.txt`. Il ne sait pas non plus si une mention « un seul fil » est vraie.
- **À surveiller avant l'export** : une division de deux entiers, même typés, passe par le chemin fautif dans un jeu exporté (lu dans le code de Godot, pas essayé). 184 endroits, listés par `--notes`.

## Prouver une correction

```
LEGER_COEURS=FFFF python scripts/leger-lance.py 150 <journal> <godot> --headless --path godot --script T:/propagule/scripts/sonde/premier-fils.gd -- --cas=arbres --tours=250
```

Après `leger_token_take`, et en remettant `LEGER_COEURS=FFFF` **après** la prise. Une minute environ par lancement. Avant correction, 2 sur 3 cassent : il en faut **six réussis de suite** (moins d'une chance sur cent de se tromper, si ce taux est juste). Sur deux cœurs, la panne ne sort presque jamais : ne prouve rien. Un cas de plus : une ligne dans `FILES`, une branche dans `_calls`.

Un seul cas fait preuve : `arbres`. Le cas `sous-bois` (jeunes arbres, troncs couchés) est écrit, mais la panne n'en est pas encore sortie sur l'ancien code : l'essai s'est arrêté au délai. Il ne prouve donc rien pour l'instant. `--source=<dossier godot>` lit les scripts d'une version d'avant, pour vérifier qu'un cas sait casser. Essayés et retirés, sans panne sur l'ancien code : l'ombre du feuillage et les grands morceaux de bois ; les semis, arrêtés au délai. Là, c'est le contrôle automatique qui fait foi. Machine chargée : compter les tours (1 500 au total, par passages de 120), pas les lancements.

## Corrigé dans le décor

- 01/01/2027, premier morceau : tout `landscape/trees/` (arbres, ombre du feuillage, sous-bois, semis), `shapes`, `bake_cache`, `gpu_bake`. Maillages et semis identiques à l'octet, 512 empreintes avant et après.
- 01/01/2027, second morceau : `obstacles`, `cover`, `footprints`, `world/open_ground` (hauteur du sol, lue par les fils), `props/_sow_bake`, `satellite/planet_data`, `planet_view`, `world/soil_maps`. Sol, obstacles, tapis, traces de pas et petits objets identiques à l'octet avant et après, sur un sol et des formes d'essai ; les trois derniers fichiers n'ont changé que le test « le fichier est ouvert » ou « la carte graphique répond ». Le contrôle ne trouve plus aucun défaut.
- Le contrôle ne suit pas `_ground.height(...)` (sol sans type déclaré) : `world/open_ground` et `landscape/ground` sont donc écrits à la main dans `scripts/fils.txt`.

## Quand un jeu se ferme net

Les lanceurs communs (`headless-check`, `world-check`, `tour`, `vue`, `vue-monde`, `leger-lance.py`, `perf-open`) laissent Windows écrire son rapport et ajoutent une ligne à `out/studio/arrets.log`. `python scripts/lit-rapport.py` lit le dernier et reconnaît ce défaut-ci.

## Quand un jeu ne se ferme pas

Godot 4.8 peut rester endormi à la sortie, sans rien calculer, s'il reste des tâches de basse priorité dans sa réserve de fils : surtout des pipelines de rendu à préparer, donc avec une réserve de shaders neuve (premier lancement, nouveau pilote). Défaut connu : [godot#126038](https://github.com/godotengine/godot/issues/126038), correctif [#126674](https://github.com/godotengine/godot/pull/126674) pas encore fusionné au 01/01/2027.

`godot/game/exit_drain.gd`, chargé au démarrage, attend que cette file soit servie avant de laisser le moteur partir (63 ms mesurées une fois). À retirer quand la version figée de Godot contiendra le correctif. Essayé : le banc de la Trame en fenêtre, réserve neuve. Pas essayé : quitter le monde ouvert avec une réserve neuve.

## Écarté en chemin

`setlocale` dans la compilation des shaders (33 920 compilations à 16 fils), lecture d'une même table constante par plusieurs fils (24 essais), dossier partagé entre deux jeux, erreurs matérielles au journal de Windows.
