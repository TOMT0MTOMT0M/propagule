# Spec 040 : la couvée du monde ouvert

**Statut (27/12/2026) :** proposée par `dir-jeu`, rien de codé. Première vague de [gameplay-complet.md](../propositions/gameplay-complet.md), ligne 3. Remplace, ici, l'écran de portée de la rive (specs [008](008-creature-jouable.md) et [010](010-assemblage.md)). **[P]** : chiffre provisoire, à régler en jouant.

## But

On s'endort au gîte, on se réveille avec trois petits, on marche jusqu'à celui que l'on devient. Le corps du joueur change enfin après La Trame, dès la première nuit (vers 7 min), sans écran ni chiffre. **Jalon :** phase créature (5).

## Règles

**Ce qui prépare une portée**
1. **La première est assurée** : prête au premier crépuscule, elle le reste jusqu'à la première nuit dormie au gîte, quoi qu'on ait mangé, même après une mort.
2. **Les suivantes** : prêtes au crépuscule du lendemain d'une naissance, donc une tous les deux jours au plus. Dormir ailleurs ne perd rien.
3. Une portée prête naît à l'aube si l'on dort **au gîte** à cet instant et si, en se couchant, la faim est à 60 % au moins [P]. Sinon elle attend. Portée prête et faim sous 60 % : la jauge de faim reste affichée, le refus se lit avant de se coucher.
4. Ce qu'on a fait décide **ce que** portent les petits, jamais **s'il** y en a : course, nage, bonds et vol comptés depuis la dernière naissance, avec les poids de la rive, figés au crépuscule où la portée est prête.
5. Les petits sont ceux de `creature_mesh::brood::litter(corps, vécu, graine)`, appelée telle quelle (règle des formes : `dir-creatures`). Graine : la partie, le joueur, le numéro de la portée, jamais l'heure. Recharger rend les mêmes petits.

**Ce qu'on voit avant**
6. Le ventre s'arrondit selon l'avancement (0 à 1) donné par Rust ; rien avant la moitié, plein quand la portée est prête (`dir-creatures/portees/VENTRE.md`). Aucun malus. Tant qu'il n'existe pas, une phrase au crépuscule : « Ton ventre est lourd. Dors au gîte cette nuit. »

**La scène de l'aube**
7. On entend les petits dans le noir, 5 à 8 s avant l'aube. À l'aube, on a la main tout de suite, dans le corps de la mère. Ils sortent un par un (0,8 à 1,5 s d'écart) et se tiennent à 4,2 m devant l'entrée, à la moitié de leur taille adulte, la robe de la mère sur le dos.
8. Ni carte, ni chiffre, ni nom avant le choix. Celui qu'on regarde à moins de 6 m [P] répond et se tourne vers nous. À 2,5 m au plus [P], l'invite « E X Devenir celui-ci » paraît : un appui, pas de maintien.
9. **Devenir est un verbe** : `become(qui, rang)`, envoyé une fois. Rust vérifie que la portée attend, que ce petit est prêt et que ce joueur est à portée ; il rend la recette, ou refuse.
10. On ferme les yeux 0,8 s [P], on les rouvre à la place du petit, dans son corps adulte. Une phrase dit alors la différence, une fois (« Longues pattes : tu cours plus vite. »).
11. La mère et les deux autres restent au gîte, assis, et répondent une dernière fois. Hors de vue et à plus de 60 m [P], ils s'en vont et ne reviennent pas. Ce sont des images : ni proies, ni gardés.

**Partir sans choisir**
12. À 20 m, les petits appellent. À 40 m [P], ou au crépuscule, ils partent. On garde son corps, sans blâme ; la suivante suit la règle 2.

**Ce que garde la vie**
13. **Gardés** : premier corps (`born`, jamais réécrit), jour et heure, place, gîte, confiance des espèces, allure choisie, résistance acquise, robe. Faim et soif : celles de la mère, à moitié au moins. **Restent à la mère** : plaie, boiterie, maladie. Le nouveau corps a 30 s de répit.
14. Les espèces ne changent ni de taille ni d'écart : elles restent réglées sur le premier corps. Seule la carrure que les coups rencontrent suit le nouveau corps.

**Quand ça tourne mal**
15. **Une bête attaque.** Tant que la portée attend, 15 m autour du gîte [P] valent le gîte : une chasseuse renonce, une territoriale menace au plus, et l'on n'y mord pas. Les petits se tapissent et se taisent tant qu'elle menace. Ils ne sont jamais des cibles.
16. **On quitte au milieu.** La vie garde « portée en attente », sa graine et le vécu figé : au retour, mêmes petits, mêmes places, même heure. Le choix, le corps et la fin de la portée s'écrivent **dans la même écriture**, tout de suite : une coupure rend la scène d'avant ou le nouveau corps, jamais un mélange. Écriture refusée : le message existant paraît, on réessaie.
17. **Un corps ne se bâtit pas.** Les corps poussent dès le crépuscule, sur un fil. Un petit en retard sort quand il est prêt, 30 s après l'aube au plus [P] ; ensuite il manque, et les autres suffisent. Aucun prêt : pas de scène, la journée commence, la portée reste prête. On ne montre jamais une copie de la mère.
18. **Mourir** avant la naissance ou pendant l'attente perd la portée, sauf la première (règle 1) ; la suivante se compte depuis le réveil.

**Sauvegarde**
19. Côté **vie**, jamais côté monde : corps, numéro de portée, jour de la dernière naissance, vécu, portée en attente. L'heure et le jour se lisent dans le pays (E7-1h). La version monte ; une partie d'une version passée laisse place à une vie neuve, sans message (décision 214).

## Hors périmètre

La règle des formes et les natures invisibles ; partenaire ; petits qui suivent ou vivent au pays ; retouche au choix ; « les laisser partir » comme fin (troisième vague) ; niveaux qui montent (018, règle 21) ; dormir dehors, gîtes multiples et règle de la mort (026, règles 12 à 15) ; tout réseau.

## Lots d'une heure

`dir-jeu` pose la ligne de `lib.rs`. Attendent : E7-1h, les formes corrigées de `dir-creatures`, puis la planche « après » acceptée.

| Lot | Contenu | Fichiers | Agent |
|---|---|---|---|
| C1 | La règle seule : 1 à 4, 9, 12, 15, 18 | `core_sim/src/brood.rs`, `core_sim/tests/brood.rs` (neufs) | `sim-dev` |
| C2 | Dans la vie : vécu compté, abri, mort, sauvegarde (13, 16, 19) | `core_sim/src/wild.rs`, `wild/save.rs`, `tests/wild.rs` | `sim-dev`, après C1 |
| C3 | Pont : portée, `become`, avancement ; carrure du joueur (5, 14) | `godot_bridge/src/wild.rs`, `herds.rs` | `sim-dev`, après C2 |
| C4 | La scène, sur une fausse règle (7, 8, 10, 11, 17) | `godot/world/open_brood.gd`, `open_brood_proof.gd` (neufs) | `godot-dev`, avec C1 |
| C5 | Branchement, son, invite, écriture ; page `docs/systemes/couvee.md` | `open_life.gd`, `open_herds.gd` ; `open_world.gd` par correctif à `dir-technique` | `godot-dev`, après C3 et C4 |
| C6 | Le ventre (6) | `skin.gdshader`, `living_skin.gd` | `dir-creatures`, à part |

**Lu dans le code, à corriger en chemin** : `core_sim` ne dépend pas de `creature_mesh`, donc la portée se calcule dans le pont. `wear()` rouvre la vie sans `temper` ni `upkeep` : un changement de corps oublierait l'allure choisie et la faim de la lignée. `HerdSim` lit la carrure sur le corps de naissance. **Supposé** : un corps réduit de moitié sait marcher ; sinon les petits sont déjà à leur place quand le jour se lève.

## Preuves de fin

- **Barreau 0** : chaque règle de C1 et C2. Robot, 50 parties : première naissance avant 8 min s'il dort au gîte dès le crépuscule. Sauver et relire avant, pendant et après le choix. Écriture coupée : ancien état entier.
- **Barreau 2** : `BROOD: PASS` sans fenêtre. Dormir, trois petits, devenir le deuxième, quitter, revenir dans ce corps ; quitter pendant l'attente ; partir à 40 m ; un corps qui échoue, puis trois ; une territoriale à 10 m.
- **Barreau 5** : la portée des quatre familles à l'aube, depuis la caméra du joueur ; le petit regardé ; l'après-choix avec la mère ; le ventre au crépuscule. Au `juge`, sans texte : « lequel est différent, et en quoi ? » Une suite d'images du choix.
- **Ronde**, puis trois `reviewer` (sauvegarde). Son : personne n'a encore écouté, extrait à Tom.

## Ce qui dépend de Tom

| Question | Pris en attendant |
|---|---|
| Choix 1 : mourir coûte-t-il les petits à naître ? | oui (règle 18) ; si non, elle se réduit à « mourir ne change rien à la portée » |
| Choix 2 : des petits toutes les vingt minutes ? | oui, 14 à 20 min selon qu'on dort au gîte (règle 2, un seul nombre) |
| Devenir le petit déjà adulte, les yeux fermés ? | oui ; le voir grandir viendra si Tom le demande |
