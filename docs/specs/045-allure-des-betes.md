# Spec 045 : des bêtes justes, avec un seul écart

**Statut (01/01/2027) :** écrite par `dir-creatures`. Bâtis, têtes et robes (L1, L4a, L6) entrés dans le jeu ; le `juge` les dit livrables, à reprendre : poitrails, oreilles, poil du crâne, yeux, têtes trop longues. Décisions 293, 294 et 296 (Tom), 298 à 300 (provisoires). Complète la [spec 023](023-corps-credibles-et-catalogue.md), dont elle reprend les règles 13 à 16 et les lots R3, R8 et C4. **[P]** : chiffre provisoire, à régler sur planche.

## But

Chaque bête se lit d'abord comme un animal qui existe, puis un seul détail trouble. Deux espèces du même pays ne se confondent plus, et quelques-unes portent la forme d'une créature des mythes. **Jalon :** phase créature (5). Toutes les bêtes sont concernées : la faune, le corps du joueur, la bête du film.

## Ce qui est mesuré

Relevé du 31/12 par le chemin du jeu : 40 mondes, 2 033 espèces, joueur de 15,1 kg.

| Défaut | Mesure |
|---|---|
| Corps resté à un tiers près des proportions de son propre bâti (patte, tronc, cuisse, patte sur tronc entre 0,75 et 1,33) | **39 %** ; échassiers `wader` et `stilt` : 0 sur 71, pattes à 0,52 et 0,73 de leur longueur |
| Patte à sabot : pied (tarse et métatarse) sur fémur | 1,65 sur presque tous les plans à sabots ; réel de 0,75 à 1,35 environ, tarse compris [calcul]. **Une seule table** (`HOOF_HIND`) en est la cause |
| Chasseurs et charognards sur un plan à sabots | 22,9 % |
| Brouteurs sur un plan de carnassier | 18,0 % |
| Masses | trois paquets seulement : 3 à 9 kg, 14 à 27, 48 à 119 |
| Doublon de bâti parmi huit espèces d'un monde | 64 % ; dans une province de cinq espèces, 31 % |
| Graines sautées aujourd'hui | 0,02 par espèce : presque rien n'est jamais refusé |

Lecture : la hauteur imposée par le niveau (`Stature::height`) raccourcit ou étire les pattes. **Refuser sans libérer la hauteur tournerait en rond** : les règles 1 à 8 forment un seul lot.

## Règles

**A. Le bâti et la taille**
1. **Les gabarits de patte à sabot sont justes.** Pied sur fémur, tarse compris comme dans notre squelette : 1,1 à 1,35 pour un sabot léger, 0,75 à 1 pour un sabot lourd, 0,47 à 0,55 pour un tapir ou un sanglier (`rooter`) [P]. C'est le métatarse seul mesuré (0,93 à 1,14, 0,57 à 0,81 et 0,31, [bornes-des-vertebres](../references/bornes-des-vertebres.md)) plus 0,2 pour le tarse, écart lu chez les félins. Les pattes à griffes ne changent pas : 0,61 chez nous, 0,61 à 0,64 chez le guépard et le chat (`anatomie-mammiferes`, § 1.1). Debout, le genou d'un sabot léger est ouvert à 115° (décision 326).
2. **Chaque bâti déclare** ses régimes, ses milieux, son allure et sa plage de masse, lus sur ses animaux. Un test refuse un bâti sans ces quatre lignes.
3. **Le tirage est pondéré par la niche** : poids 0, impossible ; poids faible, inattendu ; poids fort, ordinaire. Un chasseur sur sabots ou un brouteur sur un plan de chasseur reste possible, à 3 % au plus [P] : c'est alors l'écart de la bête (règle 9).
4. **La masse dit le danger, la hauteur ne le dit plus** (décision 298). Les bandes de masse par niveau ne changent pas. La hauteur découle du bâti et de la masse : un échassier de 4 kg peut dépasser le joueur.
5. **Un niveau n'offre que les bâtis dont la plage de masse le touche.** Moins de six bâtis possibles : on prend les plus proches, et le relevé le compte. Un volant pèse 20 kg au plus, un bipède 160 kg au plus [P], sauf `strider`, 400 kg : sa queue raide fait balancier ; au-delà, ses os demandent des cuisses hors de son bâti. Le `glider`, à six membres, sort du tirage (301).

**B. Le refus**
6. **Un corps mal proportionné n'entre pas en jeu.** Contrôle à la fin de la mise à la taille, en entiers :
   - contre son bâti : patte, tronc, cuisse, patte sur tronc et avant-bras sur humérus entre 0,75 et 1,33 [P] ;
   - contre le vivant : les interdits de [bornes-des-vertebres](../references/bornes-des-vertebres.md), avec les bornes ajustées du relevé (patte, avant-bras de 0,55 à 1,35 humérus, tête trop lourde pour le cou, envergure, charge et allongement d'aile, fouisseur trop gros, écartée trop haute).
7. **Un refus rapproche avant de rejeter** : le trait poussé se retire et les proportions reviennent au bâti, ensemble, de moitié puis en entier (`CALMER`) ; ensuite seulement, la graine suivante. Jamais de repli sur le chapelet.
8. **Aucune espèce ne se perd**, et le tirage reste court : trois graines de plus en moyenne au plus, 32 au pire.

**C. Un seul écart**
9. **Chaque espèce a un écart et un seul**, tiré une fois (décision 299). Les tirages séparés d'aujourd'hui (avant rare 24 %, trait franc une fois sur cinq) disparaissent.

| Écart | Part [P] | Ce que c'est |
|---|---|---|
| Proportion poussée | 68 % | l'axe déjà le plus écarté du bâti est poussé de 1,3 à 2 fois, un axe lié suit d'un tiers, le reste revient vers le bâti |
| Forme de mythe | 12 % | règles 12 à 15 |
| Avant rare | 10 % | trompe, étoile, bouclier |
| Trait franc | 10 % | voile de dos, queue grasse, anneaux |

10. **L'axe poussé** est l'un de ceux-ci : pattes, cou, tête, queue, avant contre arrière, profondeur du tronc, oreilles ou cornes. Il échappe à la règle 6 sur ce seul axe, jamais aux interdits du vivant. L'œil n'est jamais poussé.
11. **Une place est gardée** pour des écarts futurs, dont le côté radioactif : la liste des écarts s'allonge sans changer les autres tirages. Rien d'autre maintenant.

**D. Les formes de mythe** (décision 300)
12. **Un animal donne le squelette**, la posture et les membres ; **un second donne une région entière** : tête et cou, avant-train, ou queue. Jamais trois. Un arthropode ne se mêle pas à un vertébré.
13. **Une couture, à une ceinture** : base du cou, épaule ou hanche. Écart de calibre de 15 % au plus, fondu sur 0,5 à 1 diamètre. La couverture change en langues irrégulières, là où la peau plisse.
14. **Une espèce sur huit, une au plus par province.** La part se règle en un seul endroit, à côté des poids de la règle 9. Une province sans forme de mythe est normale.
15. **Le dragon vient en dernier**, comme bâti : quatre membres, l'aile est la patte avant, avant massif, 250 kg au plus en vol ([fiche](../references/grands-voiliers-et-dragons.md)). Il entre fermé au tirage (décision 209).

**E. La tête**
16. **Toute tête de vertébré est construite, et chaque type a ses propres reliefs**, pris dans la [fiche](../references/arcades-et-joues.md) (§ 1 à 3) : jamais la même arcade ni la même pommette pour tous.
    - **Largeur aux pommettes sur longueur** : à 0,05 près de la fiche, mesurée sur le maillage. C'est ce qui sépare le mieux deux têtes de face.
    - **Arcade** : visible sur neuf types ; un simple bord d'orbite chez cheval, gazelle, ours, hyène, gerbille ; rien chez blaireau, castor, tatou, échidné, marabout, oie.
    - **Pommette**, d'après la même fiche (§ 1, colonne « Joue ») : **joue plate**, jamais en creux sous la tempe, chez cheval, bélier, élan, gazelle, bœuf ; **aucune** chez fourmilier, tatou, échidné, varan et oiseaux ; **saillante**, au moins 0,012 de la tête au-delà de la tempe, chez tous les autres. L'essai exigeait d'abord la saillie partout : pour le contenter, des têtes portaient une épine derrière l'œil (1/01). **Coin de la bouche** : par type, derrière l'œil chez le varan.
    - Angle de mâchoire derrière l'œil chez les mammifères, de 0,1 tête (cheval) à 0,57 (castor) ; chanfrein d'une courbe, une cassure au plus ; nuque ; oreille derrière l'articulation de la mâchoire.
    - L'œil suit la masse (14,7·M^0,16 mm) chez les mammifères ordinaires, plus petit chez blaireau, ours, castor, tatou, échidné. Fanon au-dessus de 400 kg seulement.
    - **Arcade, au moins** : elle surplombe le fond de l'orbite de 0,6 rayon d'œil chez un rapace ou un chasseur à dents, 0,45 chez les autres mammifères, 0,35 sur un bec qui n'est pas celui d'un rapace. Ce sont des choix d'image, pas des mesures publiées ; une tête qui passe dessous se corrige dans sa forme.
    - **Tolérance** : sur mille têtes tirées, **moins de 1 %** manque un repère (neuf au plus), **aucune de plus de 15 %** de sa limite, et pas plus de deux têtes d'un même type. Une joue ne fait jamais de pointe : plus de 0,032 de la tête entre deux points distants d'un dixième de tête, c'est une épine derrière l'œil. Pour la joue plate, dont la limite est zéro, ces 15 % se comptent sur la saillie des autres (0,012). Pour un compte entier (les changements de sens du profil), un de trop entre dans ce 1 %, deux sont refusés. La faune est tirée au hasard, zéro faute n'est pas un but ; mais une tête en faute reste une tête (yeux, narines et bouche visibles, rien de percé ni de retourné), vérifié sur l'image des pires à chaque retouche. C'est un choix de la direction, pas une mesure.
17. **La famille de tête vient du régime et du bâti**, jamais du seul pied : un chasseur n'a plus une tête d'antilope.
18. **Oreilles chez les plans de mammifères**, longueur, largeur, attache et forme prises par type de tête dans la colonne « Retenu » de la [fiche](../references/oreilles.md) (§ 1) : de 0,15 de la tête (castor) à 0,55 (gazelle). Racine en arrière de l'œil, **du recul de son type** (même tableau : de 0,16 tête chez le fourmilier à 0,46 chez le puma), à son niveau ou un peu plus bas le long de l'axe nez-nuque ; au sommet chez le seul tatou. Aucun pavillon chez une bête qui vit sous terre, l'échidné, le varan (un trou visible) et les oiseaux (une fente chez le marabout). Poses de repos et effet du climat : à régler sur image. Cornes chez les seuls plans qui en portent. L'avant s'écrit dans la recette (ADR à faire).
    - **Crêtes et crinières** ([fiche](../references/cretes.md), § 1) : portées d'office par quatre types seulement, sans compter comme leur écart (règle 9). Cheval : brosse droite, arrêtée avant le garrot. Hyène : crinière des oreilles à la queue, couchée au calme, dressée quand elle menace. Élan : poils couchés et cloche sous la gorge. Oiseau-terreur : touffe à la base du bec. **Les seize autres n'ont rien de dressé** ; une crête chez l'un d'eux est son trait franc, donc rare.
    - Une crête n'est jamais une rangée de pointes égales : un maximum, un creux possible à l'épaule, des pointes nombreuses, du jour entre elles. Voile de dos fermé aux bêtes à poils et à plumes.

**F. Le corps du joueur**
19. **Ses corps de départ ont un crâne** et des attaches nettes, par les mêmes règles.
20. **Le chapelet est redessiné** : trois paires de pattes au plus, sur la première moitié du corps ; pincement du tronc de 8 % au plus.
21. **Un corps déjà enregistré ne change pas** : seule une recette qui porte le nouvel avant reçoit la nouvelle tête.

**G. Entre voisines**
22. **Pas deux fois le même bâti dans une province**, tant qu'un autre convient. La répartition vient de la graine seule, sur toute la faune, jamais de l'ordre du voyage.
23. **Deux voisines diffèrent de 25 % sur trois mesures** au moins [P], et leur silhouette noire ne se confond pas. Deux bâtis différents non plus : sur la planche « avant », le coureur, le chien et le brouteur de pente sont la même bête à trois tailles.
24. **La robe est d'un seul dessin** : motif, iris et seconde teinte découlent du fond (spec 023, règles 13 et 14). Vu sur la planche « avant » : vert vif à pois menthe, taches vert fluo. Un poil n'est jamais vert, bleu ni rose vif : ses teintes vont du noir au blanc par le brun, le roux et le fauve [P]. Une couleur vive reste la touche rare d'une peau nue, d'une plume ou d'écailles. Un motif suit le corps (dos, flancs, pattes), il n'est pas semé en pois égaux.
    Un motif se voit **de flanc** : il couvre de 18 à 54 % du corps vu de côté ; en dehors, ses marques s'élargissent ou se resserrent, l'espèce n'en change pas. Au moins une espèce à poil sur deux porte un motif net à cinquante mètres, tiré de la niche et du pays (la contre-ombre seule ne compte pas) ; une sur cinq environ porte un trait voyant, un seul. La teinte vient du milieu : blanc sur la neige seulement. Dans un groupe de huit espèces d'un même pays, deux robes ne se confondent pas à cinquante mètres.
25. **L'iris est brun, ambre, jaune ou noir**, la pupille assez grande pour que le blanc ne se voie pas. Une teinte vive est l'écart rare d'une bête sans poil. Une paupière fermée est un pli de peau, pas une fente de vis.
26. **La cuisse sort du corps et s'amincit sans marche** jusqu'au genou ; aucun sillon entre tronc et croupe. **Un pied d'oiseau a des doigts.**
27. **Un corps du joueur porte un organe voyant au plus** en grand ; les autres se réduisent ou se rangent là où un animal réel les porte. Ce que la cellule a donné reste, et reste choisi dans La Trame.
28. **Le poitrail tient au tronc et à la patte.** Vu en marche le 1/01 : il pendait en coussin devant le corps, et l'épaule s'étirait quand la patte partait. Mesuré le même jour sur la bête haute : la boule est faite par le bout avant de l'omoplate et la base du cou, avec un vide dessous ; le tronc n'y est pour rien, et le muscle du poitrail pour peu.
    - **Forme** : il part du sternum, jamais de l'encolure, et rejoint le devant du bras ; creux au milieu, sans lèvre dessous. Il dépasse l'avant du tronc de 3 % de la profondeur de poitrine au plus [P] : c'est un choix, pas une mesure (le `courser` d'avant dépassait déjà).
    - **Mouvement** : patte levée, au pas comme en course, la peau ne fait ni pli par-dessus la patte, ni lanière de l'épaule au coude. La pointe de l'épaule peut rester l'endroit le plus en avant, mais elle se fond dans le bras, sans vide dessous.
    - **Joueur** : ses corps suivent la même règle ; sa nage ne change pas sans accord.

Tout est en entiers, sur le PRNG figé. `SPECIES_VERSION` monte à chaque lot qui change un corps. Une partie commencée garde ses espèces (184, 198) ; aucune migration.

## Hors périmètre

Mains, queues et dents qui attrapent (297). Variantes radioactives. Arthropodes fermés (202). Nouveaux bâtis autres que le dragon. Aucune image en moins par seconde : os et triangles restent dans les plafonds actuels.

## Lots

| Lot | Règles | Fichiers | Agent | Quand |
|---|---|---|---|---|
| L1 bâti, masse, refus | 1 à 8 | `creature_mesh` : `fauna.rs`, `fauna/breeds.rs`, `fauna/frame.rs`, `species.rs`, un fichier neuf pour le contrôle | `procgen-dev` | maintenant |
| L1b cuisses, croupe, pieds d'oiseau | 26 | `fauna/frame.rs`, `feet.rs`, chair de la patte | `procgen-dev` | après L1 |
| L1c poitrail, épaule, cuisse en mouvement | 26, 28 | `masses.rs`, `anatomy.rs`, `skin.rs`, `rig/tests/posed.rs` | l'agent de L6 | écrit, mesuré le 1/01 : le vide se comble, la boule reste ; trois essais rouges, omoplate à reprendre |
| L2 un seul écart | 9 à 11 | les mêmes | `procgen-dev` | après L1b |
| L3 corps du joueur | 19 à 21, 27 | `families.rs`, `heads.rs`, `trame.rs` | `procgen-dev` | avec L4 |
| L4a forme des têtes | 16 | `heads.rs` | `procgen-dev` | maintenant, à côté de L1 |
| L4c reliefs propres à chaque type : largeur, arcade, pommette, coin de bouche | 16 | `heads/measures.rs`, `heads.rs` | `procgen-dev` | après l'entrée de L4a |
| L4b avant dans la recette, oreilles, cornes | 17, 18 | `creature_core` (format), `fauna.rs`, `species.rs` | `procgen-dev` | après L1 ; repart de `oreilles/en-cours.patch` |
| L5 voisines et formes de mythe | 12 à 14, 22, 23 | `fauna/`, `species.rs`, puis `godot_bridge/src/herds.rs` | `procgen-dev` | tirage après L4 ; branchement après « paquet 1 réuni » |
| L6 robe et œil | 24, 25 | `habitat.rs`, peau et œil dans `godot/creature` ; `species.rs` après L1 | `render-dev` | maintenant : c'est ce qui rapporte le plus selon le `juge` |
| L7 dragon | 15 | `fauna/breeds.rs`, pose de l'aile | `procgen-dev` | en dernier, après « paquet 1 réuni » |

Branchement : `standing_species`, que le monde ouvert appelle déjà. L1, L2 et L4 se voient donc dans le jeu dès leur réunion.

## Preuves de fin

| Règles | Preuve |
|---|---|
| 1 à 11 | `cargo test -p creature_mesh`, avec un essai par règle ; relevé `allure` refait sur les mêmes 40 mondes : 100 % des corps dans la règle 6, chasseurs sur sabots à 3 % au plus, règle 8 tenue, temps de tirage comparé |
| 12 à 15 | un essai par couture (calibre, ceinture, deux parents) ; planche de chaque combinaison |
| 16 à 21 | essais des repères du crâne ; ancienne recette relue à l'octet près ; `headless-check.sh --start=trame` |
| 26, 28 | relevé sur la peau posée, debout, au pas, au trot et en course, avant et après, **sans verdict** : aucune borne ne sépare la bête haute d'avant des corps sains ; la peau abîmée exprès (pli, lanière, coussin) doit s'y voir ; **c'est l'image qui tranche**, même prise avant et après dans le monde ouvert (`allure/temoins-avant/`), et une espèce claire à long cou ; `motor.draft` de l'Éventail et des Échasses |
| 22, 23 | essai : la même faune dans deux ordres de voyage ; relevé des doublons par province |
| Allure | **planche « après »** aux graines et au point de vue de la planche « avant » (monde ouvert, 1080p, « élevé »), jugée avec la grille de la note 1 § 5 : 14 sur 20 au moins, aucun zéro aux critères 1, 4, 5 et 7. Puis envoyée à Tom, avec un avis franc |
| Relecture | trois `reviewer` de front pour chaque lot du générateur |

## Choix provisoires faits à la place de Tom

- La hauteur ne dit plus le danger (298). Risque : une petite bête haute peut impressionner à tort ; à regarder en jeu.
- Un écart et un seul par espèce, avec les parts du tableau (299).
- Une forme de mythe sur huit espèces, une au plus par province (300).

Sources : `out/essaim/producteur/creatures-3112/` (cinq notes et synthèse), `out/essaim/dir-creatures/allure/releve/` (relevé).
