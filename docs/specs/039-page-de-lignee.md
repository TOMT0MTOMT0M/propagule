# 039 : la page de lignée

**Statut (27/12/2026) :** écrite et codée pour `dir-jeu`, lot « page de lignée » de la première vague (`docs/propositions/gameplay-complet.md`, ligne 7). Choix provisoires. Geste, textes, cadre et contraste acceptés par `dir-jeu` ; relue, aucun défaut bloquant ; troisième reprise après le `juge`, images à reprendre.

## But

Prendre la place d'une lignée en cours ne s'annonce plus par « Effacer et recommencer ? ». Le joueur voit d'abord qui il laisse : son premier corps, le dernier, ses jours, son lieu.

## Ce que voit et fait le joueur

« Nouvelle lignée », « Recommencer » sous une lignée en cours : les trois cartes laissent la place à une page. En haut le nom de la lignée, au milieu ses corps, vivants, puis ses jours et son lieu. En bas, « Retour » et « Laisser vivre sans toi ». Ce dernier mène au choix de l'allure, comme avant.

## Règles

1. **Rien que la partie.** La page lit `born`, `body`, `day`, `site`, `tier`, `recipe`, la robe et la cellule. Ce qui manque, ne se lit plus ou n'a pas de sens n'est pas montré, et rien n'est inventé à la place : pas de « jour 1 » par défaut.
2. **Deux corps s'ils diffèrent**, à la même échelle : « Ton premier corps », « Ton dernier corps ». Les mêmes à l'octet : un seul, « Ton corps n'a pas changé ». Les pieds sur le même sol, le plus grand fixe le cadre. Une rive ne garde que le dernier ; une partie de cellule montre sa cellule et son palier.
2 bis. **Le corps est le sujet** : ailes repliées comme au repos dans le jeu, de trois quarts avant, tête vers nous. L'angle est celui, entre 0,4 et 1,3 radian de l'avant, où la tête et le plus de ses yeux se voient sans rien devant ; le même pour les deux corps. Tronc, tête et pattes prennent de 58 à 70 % de la carte dans leur plus grand sens (moins quand il faut la place de l'ombre) ; ni les ailes ni les nageoires ne sortent de l'image ; les pieds restent au-dessus du mot, chacun sur son ombre, et aucune ombre n'est coupée par le bord. La cellule remplit sa carte comme un corps, cils compris, sur un fond éclairé.
2 ter. **Rien ne passe derrière le corps.** Tant que la page est ouverte, les cellules du menu, leurs noms, leurs anneaux et la nourriture s'effacent en 0,25 s. L'eau, ses grains, les diatomées et les bâtonnets du fond restent, pâles sous le verre. Tout revient quand on quitte la page, par tous les chemins.
3. **On peut toujours prendre la place.** Partie abîmée, ou vie du monde ouvert d'une autre version, même plus récente : la page est réduite, « Laisser vivre sans toi » reste. Un corps qui ne se bâtit pas (peau refusée, ou rien au bout de 30 s) le dit dans sa carte, et l'autre se montre. Non tenu : une partie dont l'âge est inconnu de ce jeu ([à auditer](../a-auditer.md), « Page de lignée »).
4. **Revenir** : « Retour », Échap ou B, à chaque pas (allure, page, cartes, menu). Le focus de la page part sur « Retour ».
5. **Un double appui ne confirme rien** : à l'ouverture des cartes et après un changement d'écran, les boutons restent muets 0,45 s, comptées en images jouées et non à l'horloge. De retour au menu, un second appui n'y presse rien pendant le même temps.
6. **Les fichiers ne bougent pas** avant la première écriture de la vie neuve. L'ancienne partie et sa vie sont alors copiées `.ancienne`, à l'octet, par `OpenDoor.start_over`, inchangé.
7. **Le menu ne gèle pas** : la page paraît d'abord, les corps poussent dans un fil et se montent un morceau par image. Quitter la page plus tôt n'attend pas le calcul. La durée des images est mesurée, pas prouvée.
8. **Mots** : ni « perdu », ni « effacer », ni promesse de ce que la lignée devient. Le bouton dit lui-même la seule conséquence vraie : « Une autre lignée va naître. Tu ne pourras plus reprendre celle-ci. » Elle reste dite quand un autre programme tient la partie.

## Hors périmètre

Épilogue calculé, extinction, créature retrouvée dans une autre partie, reprise d'une partie `.ancienne` depuis le menu.

## Preuves de fin

- `godot/game/lineage_page_proof.gd`, sans affichage, `LINEAGE: PASS` : règles 1 à 6, 2 bis et 2 ter comprises (cadre mesuré sur les os, tête et yeux visibles jugés sur la vraie peau, les quatre familles et un couple petit et grand), par le vrai menu, de vraies touches et de vrais fichiers.
- `godot/game/save_safety_proof.gd`, `SAVE SAFETY: PASS` : la mise de côté.
- Le même script en fenêtre, `--only=images --out=<dossier>` : seize images (deux corps, petit et grand, cellule, partie abîmée, sur l'eau du menu, fond clair et fond noir ; un corps des quatre familles sur l'eau), contraste de 4,5 au moins mesuré sur chaque ligne. Contraste passé le 27/12 (`dir-jeu`) ; **images à reprendre** depuis la troisième reprise.

## Ce que la sauvegarde ne contient pas

Le premier corps d'une partie de cellule et d'une partie de rive. Pour la cellule, une ligne dans `_store` de `game.gd` : `"born": SaveFile.pack(_born()),`. La page ne la lirait pas sans un ajout de deux lignes. La rive s'en va (décision proposée 10) : rien à y ajouter.
