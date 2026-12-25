# 021 — La mare tirée : cellules sauvages et lignées rivales de chaque partie

**Statut :** écrite le 23/12/2026 (`dir-jeu`). Tirage et pont codés, testés, équilibre mesuré avec des robots, affichage fait (25/12) ; ronde à passer. Chiffres provisoires, à régler en jouant. Page : [mare-tiree.md](../systemes/mare-tiree.md).
**Source :** Tom, 23/12 : tout est procédural et tiré à chaque partie, rien n'est décidé à l'avance ; le producteur l'étend à la phase cellule. Règles de base : [spec 001](001-preuve-phase-cellule.md), [spec 009](009-regles-cellule-complements.md). Image : [cellule-image.md](../systemes/cellule-image.md).

## But

Deux parties ne donnent pas la même mare : ni les mêmes corps, ni les mêmes couleurs, ni les mêmes caractères, ni les mêmes rivales. Même graine et même lieu : même mare. L'équilibre de la phase ne bouge pas.

## Règles

Le tirage est en Rust, en entiers (`core_sim::pond`, `POND_VERSION`), à part de celui du monde. Godot affiche.

**Espèces sauvages**
1. Quatre ou cinq espèces par mare. Leurs paliers de naissance sont tirés, sous condition : une espèce au palier 1 (l'essaim, toujours prenable du début à la fin), une au palier 7 (la géante), et deux ou trois entre 2 et 6. À quatre espèces, seuls les paliers 1, 3, 5 et 7 tiennent la règle 2 : le tirage en prend donc cinq dans 70 % des cas.
2. **Rôles garantis à chaque palier du joueur, de 3 à 6 :** au moins une proie qu'il peut avaler, une menace qui peut l'avaler, une concurrente de son palier (à la naissance, ou un palier gagné). Seuls les porteurs changent. Proie et menace se jugent avec la fenêtre des bouches. Un quart des cellules de chaque espèce de palier 2 à 6 sont des aînées, au palier gagné, dès le départ et au plus : la concurrente promise existe tout au long de la partie. Si la dernière aînée d'une espèce meurt, sa remplaçante naît aînée.
3. L'effectif dépend du palier, à 20 % près selon la graine. **L'essaim est fin ou étoffé** (six chances sur dix quand c'est permis, quatre mares sur dix en tout) : fin, 360 cellules qui restent au palier 1 ; étoffé, 220 cellules au palier 2, près de deux fois plus grandes en surface (jamais si une autre espèce naît au palier 2 : une taille, une espèce). Le rayon d'un palier ne varie pas : les rôles s'y jugent, et l'essaim ne pourrait changer que de - 11 à + 6 %. La matière totale des cellules sauvages reste à 20 % près celle de la mare d'aujourd'hui.
4. **Corps :** contour et organites tirés, toujours symétriques, viables, capables de se retourner. On tire d'abord un **plan de corps** parmi huit (disque, bâtonnet, fuseau, goutte à queue, croissant, haltère, trèfle à trois lobes, étoile à cinq ou six), jamais deux fois dans la même mare ; on varie ensuite dedans : creux de 85 à 110 %, largeur et effilement à 10 % près. Dans une mare, deux espèces ont des contours nettement différents, écart mesuré et borné par un test.
5. **Matière :** une des cinq de la passe textures, jamais deux fois dans la même mare ; l'essaim n'est jamais en billes vertes (il se confondrait avec la nourriture) ni brun (avec les miettes). Chaque espèce a aussi sa nuance, tirée dans les bornes de sa matière : ses individus varient autour d'elle, plus sur toute la plage.
6. **Caractère :** un des quatre de la spec 009, plus trois réglages tirés autour de l'ordinaire : vigilance, portée de chasse, allure (85 à 115 %). Une proie poursuivie reste rattrapable (75 % de la vitesse du joueur au départ, au plus), un chasseur reste distançable (90 % au plus).
6 bis. **Groupement :** les petites espèces, de naissance aux paliers 1 à 3, ont une façon de se tenir, tirée, jamais deux fois dans la même mare : **dispersées** ; **par paires**, flanc à flanc ; **en file** de cinq, l'une derrière l'autre ; **en paquet** serré de sept autour d'une meneuse. Chaque cellule a une place dans un groupe et la garde ; la première vivante mène et nage un peu moins vite, les autres tiennent leur poste. Fuir, chasser et manger ce qui est tout près passent avant. Une grégaire n'est jamais dispersée. Un groupe fuit d'un même côté ; qui a faim s'écarte pour manger. Une remplaçante naît dans un groupe incomplet, hors de la vue des joueurs et à 80 µm au moins d'un chasseur. Les premières proies posées autour du joueur viennent en groupes. Deux cellules d'une même petite espèce ne se mangent pas. Les espèces plus grandes n'ont pas de groupe.
7. **Ce que le lieu autorise :** très lumineux (130 et plus), pas d'embusquée ; très sombre (60 et moins), pas de grégaire ; pauvre (richesse 60 et moins), pas de grégaire. Là où il n'y a pas de grégaire, pas de paquet non plus. Au moins deux caractères différents par mare. Le fond n'est qu'une image : les « zones » de la règle sont les réglages du lieu (`SiteModifiers`).

**Lignées rivales**
8. Chaque rivale a son corps, tiré, et non plus celui du joueur. Elle le garde en renaissant. Vitesse, digestion et réserve restent à 15 % près de celles du joueur au départ : une rivale n'est ni une victime ni un mur.
9. **Couleur :** une teinte tirée, hors des couleurs à sens (ambre et jaune, rouge et orangé, vert de la nourriture). Deux rivales d'une partie sont écartées d'autant que leur nombre le permet, 40° au moins à trois. Une rivale n'a pas non plus la teinte d'une espèce bleu-vert ou rose-violet de sa mare : 25° d'écart quand c'est possible, 15° au moins (vérifié sur 200 graines à trois rivales).
10. **Nom :** composé de syllabes par une règle, 5 à 8 lettres (plus court, on retombe sur des prénoms), facile à lire en français, jamais pris dans une liste. Deux rivales d'une partie n'ont pas la même initiale. Une courte liste d'exclusion écarte les mots grossiers ou gênants.

**Ce qui ne bouge pas**
11. Liseré de menace, ambre du joueur, couleur de ses sœurs, vert de la nourriture, anneau pointillé et nom au-dessus d'une rivale.
12. La mare fixe d'aujourd'hui (`WorldConfig::default`) reste pour les tests et comme preuve, demandée par un argument (`--pond=fixed`). Le jeu n'y tombe jamais tout seul.

## Ce que le pont donne

- `start_game(options)` : clé facultative `pond` ; `"fixed"` rend la mare fixe. Clé facultative `born`, à donner quand on reprend une lignée : la recette de son corps de naissance (vide : le corps commun). Elle seule sert de repère au tirage, et la mare reprise est la même qu'au premier jour.
- `pond() -> Dictionary` : `version` ; `species`, un par espèce sauvage : `species` (numéro lu dans `cells()`), `matter` (1 à 5), `shade` (0 à 1000 dans les bornes de la matière), `tier` ; `rivals`, une par rivale : `owner`, `name`, `hue` (degrés), `depth` (0 à 1000). Mare fixe : `version` 0, les matières d'avant, `rivals` vide.
- Une cellule sœur d'une rivale a `owner` 0 et un numéro d'espèce absent de `species` : c'est une lignée, pas une sauvage. `cells()` dit laquelle dans `kin` ; elle en porte la couleur, ternie, et l'anneau en points, sans nom.

## Hors périmètre

Le corps du joueur et ses familles de départ (il les façonne) ; la nourriture ; le fond ; nommer les espèces sauvages ; des matières nouvelles.

## Fini quand

- `cargo test -p core_sim` : règles 1 à 10 vérifiées sur 200 graines au moins et les neuf lieux ; empreinte figée ; anciens tests inchangés.
- Équilibre : la même partie de robots, mare fixe contre mares tirées, sur 20 graines : repas, morts et durée de phase restent du même ordre, et les graines les pires sont dites.
- Sur 200 graines : l'essaim de deux mares a un plan ou un groupement différent dans 95 % des cas au moins ; en partie, les groupes se tiennent.
- Deux planches de la même phase, deux graines : on ne confond pas les deux mares ; le `juge` les a vues.
- La ronde passe avec la mare tirée.
