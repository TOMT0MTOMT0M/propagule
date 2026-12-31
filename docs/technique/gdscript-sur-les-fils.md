# GDScript sur les fils de travail : aucun calcul sans type

**Règle** : dans du GDScript qui tourne sur un fil de travail (`WorkerThreadPool`, `Thread`), toute valeur a un type connu avant d'entrer dans un calcul ou une comparaison. Sans cela, le jeu peut se fermer d'un coup, sans message.

```gdscript
# Interdit sur un fil : `r` est un dictionnaire, `r.card` n'a pas de type.
var at: Vector3 = on + v * r.card * 0.35

# Juste : la valeur prend son type d'abord, le calcul ensuite.
var card: float = r.card
var at: Vector3 = on + v * card * 0.35
```

Donner un type au résultat ne suffit pas : c'est ce qui entre dans le calcul qui compte.

**Sans type, donc à typer d'abord** : ce qui sort d'un `Dictionary` ou d'un `Array` simple (`r.card`, `r.get("limb", 0.42)`, `liste[0]`, `maillage[Mesh.ARRAY_VERTEX].size()`), un paramètre ou un retour de fonction sans type, une variable `Variant`, une variable de boucle sur un tableau simple, ce qui sort de `call()` ou de `get()`. Sont visés `+ - *`, les comparaisons, `not` et `in`. `/` et `%` (dont le texte à trous) échappent au défaut dans Godot de développement, celui que nous lançons, mais pas dans un jeu exporté : même règle pour eux.

## Le défaut

Il est dans Godot 4.8, dans l'interpréteur (`modules/gdscript/gdscript_vm.cpp`, `OPCODE_OPERATOR`). Pour un calcul sans type, le moteur retient au premier passage quelle fonction employer. Il écrit d'abord « prêt » (ligne 769), ensuite l'adresse de la fonction (ligne 772). Le contrôle (ligne 736) se fait sans verrou. Un second fil qui passe entre les deux saute à l'adresse zéro.

Quand les types sont connus, le moteur choisit la fonction à la compilation et ne passe pas par là.

- **Quand** : une seule fois par calcul et par lancement, au premier passage. Les tâches de groupe sont les plus exposées, le même calcul démarrant sur plusieurs fils au même instant.
- **Connu de Godot, pas corrigé** au 01/01/2027 : [ticket 124010](https://github.com/godotengine/godot/issues/124010), [correctif proposé 124887](https://github.com/godotengine/godot/pull/124887). À relire à chaque changement de version, que seul Tom décide.

## Ce qui l'a prouvé

Chargement des arbres en boucle, sans affichage, le 01/01/2027 :

| Cœurs | Chargements | Arrêts nets |
|---|---|---|
| Deux | 302 | 0 |
| Tous | 265 | 3 |

Les trois rapports de plantage donnent « exécution de l'adresse 0 », appelée depuis `Godot_v4.8-stable_win64.exe+0x660538`. Les lignes de script lues dans les deux premiers sont deux calculs sans type de `tree_forms.gd`.

**Pas prouvé** : que les arrêts nets vus en jeu le 31/12/2026 aient la même cause ; ils n'ont pas laissé de rapport.

## Reconnaître cet arrêt

Code de sortie 139, puis `python scripts/lit-rapport.py` : `execution of 0x0`, et `+0x660538` dans la pile.
