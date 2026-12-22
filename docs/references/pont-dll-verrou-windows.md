# Pont gdext : verrou de la DLL sous Windows

État au 22/12/2026. Recherche en ligne seulement : rien n'a été installé, lancé ni modifié dans le dépôt.

## Recommandation

1. Ne pas compter sur `reloadable = true` pour un jeu lancé avec `godot --path` : rien trouvé qui le garantisse hors éditeur.
2. Piste la plus sûre à tester : copier la DLL sous un nom unique à chaque reconstruction (`godot_bridge-<sha>.dll`) et écrire un `.gdextension` qui pointe dessus. Le verrou ne touche que l'ancienne copie.
3. Piste à essayer en second : renommer la DLL verrouillée (`MoveFileEx`), copier la neuve à sa place, supprimer l'ancienne au lancement suivant. À tester sur T:\ fenêtre Godot ouverte avant d'adopter.

## Constat

- **Confirmé (source) :** depuis Godot 4.2, l'éditeur Windows copie la DLL d'une extension avant de la charger, pour ne pas la verrouiller. La copie est faite « seulement dans l'éditeur et seulement sous Windows ». Elle se nomme `~<nom original>` dans le même dossier, est cachée et supprimée au déchargement. Les jeux exportés et lancés chargent directement l'original. (PR #80188, fusionnée le 16/08/2023, jalon 4.2.)
- **Confirmé (source) :** le ticket #66231 décrit le verrou : l'éditeur garde la DLL jusqu'à sa fermeture. Bromeon y propose de charger une copie au nom unique plutôt que l'original. Le ticket est fermé, jalon 4.2.
- **Confirmé (source) :** la doc Godot 4.6 décrit `reloadable` comme « recharge l'extension après recompilation », pris en charge pour godot-cpp à partir de 4.2, « peut-être » pour les autres liaisons, et réservé au développement ou au débogage. Elle ne dit rien sur l'éditeur seul ni sur Windows.
- **Supposition :** `godot --path` sans éditeur ne passe pas par la copie de l'éditeur. Le verrou sur `godot_bridge.dll` reste donc probable pour les fenêtres lancées en ligne de commande. À vérifier sur la machine.
- **Non vérifié :** le comportement de `reloadable` avec gdext. La page du livre godot-rust sur le rechargement n'a pas pu être lue (404).

## Pistes classées par simplicité

| # | Piste | Source | Risque |
|---|---|---|---|
| 1 | Copie au nom unique + `.gdextension` qui pointe dessus (script de reconstruction) | Idée de Bromeon dans #66231 (confirmée comme proposition) | Faible. Les anciennes copies verrouillées restent sur disque jusqu'à fermeture : nettoyer au lancement suivant. |
| 2 | Renommer la DLL verrouillée puis copier la neuve | Microsoft : renommer une DLL chargée est permis, l'écraser ou la supprimer non ; Raymond Chen : même technique | Moyen. Processus déjà ouvert garde l'ancien code ; mélange possible si on ne redémarre pas. Non testé avec Godot. |
| 3 | `reloadable = true` | Doc Godot 4.6 | Inconnu hors éditeur ; prévu pour le dev, liaison gdext non garantie. |
| 4 | Chemin de DLL par variable d'environnement ou `.gdextension` par lancement | Non trouvé comme procédure officielle | Supposition : possible, mais pas documenté. |
| 5 | Libérer le verrou au focus perdu | Proposition dans #66231 | Non implémenté dans Godot : écarté. |

## Sources

- Confirmé (fetch) : https://github.com/godotengine/godot/pull/80188
- Confirmé (fetch) : https://github.com/godotengine/godot/issues/66231
- Confirmé (fetch) : https://docs.godotengine.org/en/4.6/tutorials/scripting/gdextension/gdextension_file.html
- Confirmé (extrait de recherche) : https://learn.microsoft.com/en-us/windows/win32/Dlls/dynamic-link-library-updates
- Confirmé (extrait de recherche) : https://devblogs.microsoft.com/oldnewthing/20211022-00/?p=105822/
- Extrait de recherche, non lu en entier : https://github.com/godot-rust/gdext/issues/1 (mentionne un exemple de rechargement à chaud dans l'éditeur)
- Non accessible : https://docs.godotengine.org/en/stable/tutorials/scripting/gdextension/gdextension_file.html (404 au fetch), https://godot-rust.github.io/book/advanced/hot-reload.html (404)

Licences : aucun code recopié.
