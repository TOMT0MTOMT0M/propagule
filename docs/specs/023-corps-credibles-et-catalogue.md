# 023. Des corps crédibles, et un catalogue de pièces commun

Origine : retour de Tom, 25/12/2026. Les créatures font « très irréel », certaines seulement sont crédibles ; il faut plus de diversité, et bien plus de pattes, poils, cornes, peaux, yeux et formes, dans la faune comme dans l'éditeur.

État au 26/12 : C1, C1b, C2 et C3 commités, jamais jugés avec la peau ; D1 (première moitié de C3b) commité, vu au banc seulement ; R1 commité ; R4 (matières et cuticule) et R9 commités le 27/12 ; C5a (pelage) refusé sur image, en reprise ; R7 (pattes avant) en reprise ; les autres lots R à faire. Chiffres : [mammifères](../references/anatomie-mammiferes.md), [aquatiques](../references/anatomie-aquatique.md), [pièces de surface](../references/pieces-de-surface.md). Beaucoup y sont des estimations, marquées comme telles : chaque lot regarde de vraies photos avant de s'en servir.

## But

Une créature se lit d'abord comme un animal, puis comme un animal inconnu. Le joueur façonne la sienne avec les mêmes pièces que celles que portent les espèces du monde.

## Constat (25/12, lu dans le code et sur les planches)

| Ce qu'on voit | Cause |
|---|---|
| Troncs et pattes en boules empilées | `anatomy.rs` : une forme ronde par os, trois renflements aux mêmes fractions pour toutes les bêtes, une « rotule » qui gonfle chaque articulation |
| Pattes piquées dans le corps | aucune masse ne relie le membre au tronc : ni omoplate, ni pectoral, ni fessier ; le bassin (`Girdle`) reste un tube nu |
| Avant et arrière identiques | les mêmes règles habillent l'épaule et la cuisse |
| Même pied partout | trois doigts griffus pour tous ; le gène `Foot` (à plat, sur les doigts, sur la pointe) n'est pas lu par le maillage |
| Têtes en dôme | une tête courte (`is_stubby`) n'a ni mâchoire, ni arcade, ni narine, et tous les avants actuels sont courts |
| Peu de choix pour le joueur | bouche, yeux, cinq proportions, trois queues, deux ou quatre appuis, robe. Ni corne, ni oreille, ni poil au-delà du duvet, ni matière de peau, ni pied, ni forme de tête ou de tronc, ni nageoire |

## Comportement attendu

**La chair (vaut pour le joueur et la faune)**

1. Un membre est charnu en haut et sec en bas. Son épaisseur décroît sans chapelet : aucune articulation n'est plus grosse que la chair au-dessus d'elle, sauf genou et jarret d'un membre sec.
2. L'épaule et la cuisse se fondent dans le tronc par des masses à elles (omoplate et pectoral devant, fessier et flanc derrière), différentes devant et derrière.
3. Le tronc a une section qui varie : coffre, ventre, bassin. L'encolure s'attache large et s'affine vers la tête.
4. Le pied suit le gène `Foot` et le poids : plante, coussinets et doigts, sabot, colonne.
5. Une tête a un crâne et une mâchoire selon le régime. Les avants sans tête restent possibles, mais minoritaires.
6. Les proportions suivent des familles réelles et leurs corrélations. Un trait inventé est rare, et porté par une anatomie qui l'explique.

**Le catalogue (une seule source, en Rust)**

7. Familles : cornes et bois, défenses, crêtes et piquants ; oreilles ; nez et vibrisses ; pelage ; peaux ; yeux et pupilles ; pieds et mains ; queues ; nageoires et palmes ; formes de tronc, d'encolure et de tête.
8. Une pièce est une donnée entière de la recette (genre, place, taille, forme), jamais un maillage. Même recette, même corps.
9. L'espèce tire ses pièces dans ce catalogue selon son climat, son milieu et son régime. Le joueur choisit dans le même.
10. Aucun bonus écrit à la main : une corne pèse, un pelage tient chaud, un sabot court, parce que la masse, la surface et les leviers changent. Une pièce sans effet encore calculé le dit.
11. Une combinaison impossible est refusée par la règle Rust, avec sa raison. Le corps hérité et les sauvegardes d'avant se relisent octet pour octet.
12. Le terrestre peut devenir nageur par étapes : palmures, membres raccourcis, corps lissé, nageoires (spec 018, règles 40 à 52).

**Une bête, pas un assemblage (ajout du 26/12)**

Origine : Tom confirme que les bêtes se lisent comme des pièces posées ensemble, et demande que nos études d'anatomie servent. Fiche principale : [robes-et-raccords](../references/robes-et-raccords.md), « la fiche robes » ci-dessous. **[E]** estimé, **[C]** calculé par nous : un point de départ à régler sur image, jamais un seuil de test. Douze de ses quatorze photos ont été regardées le 26/12 (section « Vu sur les photos »).

13. **La robe se calcule sur la bête entière, et chaque pièce en hérite.** Peau, ailes, crête, antennes, branchies, poches, bulbes, duvet, cornes à venir : leurs couleurs se déduisent du fond, de sa version sombre et de sa version claire, jamais d'une valeur écrite dans la pièce. À sa base, une pièce a la teinte de la peau voisine (fiche robes, règle 5, [E]).
    - La marque a la teinte du fond, à 15° près, ou presque pas de couleur. [E] `fauna::hide` tient déjà 10°.
    - Dos plus sombre que ventre, en fondu, cou et queue compris (fiche robes, règle 3). Départ : clarté 0,15 à 0,3 au dos, 0,7 à 0,9 au ventre, chez les nageurs (`anatomie-aquatique` § 6, [E]) ; écart plus faible à terre. Le plafond `LIGHTEST` (205 sur 255) reste.
    - Le motif s'éteint vers le bas des pattes, le museau et le dessous, ou y rapetisse ; il n'est jamais plus gros en bas qu'au tronc (fiche robes § 1, girafe, zèbre, guépard). Sur l'aile, il a l'échelle du corps. Aucune tache n'est plus large que la moitié de la partie qui la porte [E]. Sur un pelage, son bord se fond sur la longueur d'un poil.
14. **Une touche vive au plus**, sur 1 à 10 % du corps [E], fondue dans la peau voisine, à la gorge ou au bas des flancs : c'est là qu'elle est chez l'agame et le lézard ocellé (`pelage-et-cuir-mouilles`, « Couleurs franches », photos regardées), et les oiseaux la portent vers la tête et le dessous (fiche robes § 1). Un organe planté dans cette zone la prolonge ; les autres restent dans la robe. Les branchies sont couleur de chair, sans lueur. Yeux et bouche ne comptent pas. La lueur du leurre et des bulbes prend la couleur de la touche et ne se voit que dans l'ombre. La lignée se lit à la **forme** de ses organes et aux ocelles des ailes.
15. **Le plan et la tête sont de la même famille.** Couples interdits : `anatomie-mammiferes` § 7, colonne « jamais avec » ([E]) : sabots sans griffes, crocs ni gueule large ; fouisseur sans grands yeux ni longues pattes ; long cou jamais avec tête lourde. S'y ajoutent les règles 7 à 10 d'`anatomie-aquatique` § 8. Ni crâne ni long cou de vertébré sur un corps à six pattes ou plus : aucun modèle vivant (fiche robes § 3).
16. **Pour un plan d'arthropode, d'amphibien ou de tortue, tout vient avec le plan** : tête, yeux, cuirasse, matière et proportions. Le milieu ne choisit que la couleur.
    - Insecte : six pattes, toutes au thorax ; pas de long cou (chez la mante, c'est l'avant du thorax qui s'allonge et porte les bras). Arachnide : huit pattes, toutes à l'avant ; ni tête séparée, ni antennes, ni ailes (fiche robes § 3).
    - Araignée : une paire d'yeux principale et trois secondaires, lu chez l'araignée sauteuse (`yeux` § 6). Mante : tête triangulaire et mobile, gros yeux, trois ocelles (`tetes-etranges` § 1).
    - Amphibien : peau nue et humide, jamais de poils ni d'écailles (`pieces-de-surface` § 5). Tortue : bec sans dents (`anatomie-aquatique` § 4).
    - Aucune fiche ne donne de proportions chiffrées d'arthropode : à écrire, photos regardées.
17. **Une aile porte son animal, ou elle n'est pas là.** Loi en entiers, plus bas. Nageoires, palmures et voile de dos ne sont pas des ailes.
18. **L'aile sort d'une épaule.** Aile de peau : la toile court le long du flanc, sans racine étroite, et une masse de chair relie le bras au coffre. Aile d'insecte : racine étroite et charnière nette sur un thorax bombé (fiche robes § 2 ; ce que l'œil doit voir est [E]). Fermée, l'aile suit le flanc ; `ailes-repliees` n'a regardé aucune image et ne chiffre pas sa longueur.
19. **La brillance a une adresse.** À sec, œil, lèvres et truffe brillent, genoux, soles et plis sont mats : 0,3 d'écart de rugosité au moins sur un même corps, œil exclu (fiche robes § 4, [E]). Le film d'eau vient de la pluie, de l'eau, ou d'une peau à mucus : amphibien, anguille, silure (`anatomie-aquatique` § 6). Mouillée, les reflets se groupent en larges plages sur le dessus (`pelage-et-cuir-mouilles`, observation 5). À sec, chaque matière a un plancher de rugosité que le tirage du luisant ne franchit pas : écaille 0,45, creux entre écailles 0,8, cuir 0,65 (fiche robes § 4, [E]). Le reflet irisé des écailles est rare et ne couvre jamais tout le corps. Les écailles ne se recouvrent pas toutes : chez un varan, elles se touchent.
20. **Les règles 1 et 2 valent pour tous les plans, chacun à sa façon.** Coude vers l'arrière, genou vers l'avant, toujours : humérus 34 à 45° en arrière, fémur 13 à 20° en avant (`anatomie-mammiferes` § 2, mesuré chez les félins). Patte de vertébré écartée (`biomecanique` § 2.2) : la cuisse se fond dans le flanc par une masse couchée, avec un creux d'aisselle. [E] Patte d'arthropode : pas de chair, un anneau souple entre deux plaques dures (fiche robes § 2).

**La peau suit le corps (ajout du 26/12)**

21. **La robe se lit au soleil.** La couleur affichée en plein jour est celle de la fiche : un gris moyen reste un gris moyen. La correction se fait à l'envoi au shader ; la recette, l'exposition du monde et `LIGHTEST` ne bougent pas.
    - Départ : un fond de clarté 138 ne s'affiche pas au-dessus de 185 au soleil [E] ; l'espèce 45 s'affiche aujourd'hui à 210.
    - Dos plus dense et bouts plus sombres pour toutes les espèces, sans passer par `flush_zone`, qui reste la touche vive (règle 14).
    - La lumière ne diffuse sous la peau que là où elle est nue et mince : oreille, toile, lèvre, amphibien. Presque rien sous le poil, l'écaille et la plaque. Aucun liseré rouge à la limite de l'ombre.
22. **Le pelage couvre la bête et ne s'arrête nulle part.** Il raccourcit par région jusqu'au ras, sur le museau, le bas des pattes et autour des yeux ; il ne se coupe pas.
    - Le plus long n'est pas forcément au dos : jupe et selle courte du bœuf musqué, gorge, épaules et bosse du dromadaire. Deux profils au moins, choisis par le milieu.
    - Le poil a un sens : du museau vers l'arrière, du dos vers le ventre, le long du membre vers le pied.
    - Un brin a la couleur du motif sous lui et prend la lumière de la peau qui le porte.
    - Au loin, la peau garde le sens du poil quand les brins disparaissent : même teinte, même clarté, aucun saut.
    - Sous le ventre, là où la chair bouge, le poil reste ras ou suit la chair : jamais un brin qui flotte.
23. **La peau a des plis, même debout.** Toutes les matières en ont, à la gorge, à l'aisselle, au pli du flanc, au coude et au grasset, en travers de l'os.
    - Une part est permanente ; la flexion la creuse et l'extension l'efface.
    - Cuir : plis francs. Écailles : plis fins, écailles plus petites dans le creux. Pelage : un creux d'ombre, pas une ride. Plaques : le pli est entre elles.
    - Jamais un anneau complet autour d'un membre, jamais un trait noir (défaut corrigé le 25/12).

### La taille d'une aile (règle 17)

En Rust, en entiers, dans `creature_core` : `wing_area_needed(mass_g)` rend une aire en mm², toutes ailes et les deux côtés compris, ou rien au-delà de la limite de masse. Table, interpolée en ligne droite, tirée de S ≈ 0,13·M^0,72 m² (fiche robes § 3, [C], à un facteur 1,7 près) :

| Masse (g) | 125 | 250 | 500 | 1 000 | 2 000 | 4 000 | 8 000 | 16 000 | 32 000 | 64 000 |
|---|---|---|---|---|---|---|---|---|---|---|
| Aire (cm²) | 291 | 479 | 789 | 1 300 | 2 141 | 3 527 | 5 810 | 9 571 | 15 765 | 25 969 |

- **Plafond gardé** : 200 N/m² (`MAX_WING_LOADING_MN_M2`). On exige la plus grande des deux aires ; au-delà de 31 kg environ, c'est ce plafond qui commande. Sous 125 g, la première valeur en proportion de la masse.
- **Limite de masse** : 67 kg, où la loi atteint 25 kg/m² ; au-delà, pas d'ailes. Au-delà de 21 kg (l'outarde record, `biomecanique` § 4.2), l'aile plane et ne bat pas en continu. Les deux sont des constantes à régler : des ptérosaures de 200 kg ont peut-être volé.
- **Aile trop petite, bête du monde : agrandie.** `Sketch::strengthened` le fait déjà, par pas de 12 % (`fauna.rs:1397`), mais seulement jusqu'au vol possible ; il ira jusqu'à l'aire demandée. Si le corps ne tient plus debout, ou s'il dépasse 67 kg, la graine est refusée. **Jamais retirée** : un bâti ailé sans ailes n'est plus un animal. Si le niveau n'admet que des masses de plus de 67 kg, la stature ailée n'y est pas tirée.
- **Corps du joueur : rien ne change.** L'éventail hérité pèse 16 kg et porte environ 2,8 m² (calcul à la main sur `families.rs:158-184`, à confirmer par le test), près de trois fois l'aire demandée. Un corps sauvegardé n'est jamais retouché. Un choix de la Trame qui ferait passer sous l'aire demandée est refusé avec sa raison (règle 11).
- La loi règle ce que le tirage et la Trame acceptent, pas `Capabilities::flight` : les statistiques des corps existants ne bougent pas.

### Où se perdent les règles 1 à 6

Lu dans le code le 26/12, sur deux images : le joueur dans le monde (`tour-1e15c7d/13-monde-garder.png`) et le corps à huit pattes du banc (`planche_fauna_species.png`). **Aucune des deux ne montre une espèce du monde**, seul endroit où les règles 5 et 6 s'appliquent pleinement.

| Règle | Dans le code | Joueur | Banc | Pourquoi on ne la voit pas |
|---|---|---|---|---|
| 1. Charnu en haut, sec en bas | oui, `masses.rs:267-365` (`04f7f98`) | un peu | à peine | tout est multiplié par `upright` (`masses.rs:241`), nul sur une patte écartée. L'éventail a des os fins : rayon 30 à la cuisse, 11 à la cheville |
| 2. Épaule et croupe | oui, `masses.rs:369-486` (`04f7f98`) | à l'envers | à peine | le code reconnaît l'avant au sens de la cuisse (`masses.rs:200`). Le bras de l'éventail penche vers l'avant (`families.rs:146-153`) : il reçoit la fesse, et la patte arrière un mélange. Échasses : pareil (`:320-326`). Dalle et chapelet : aucune masse. **Fausse sur les quatre corps de départ** |
| 3. Section du tronc, encolure | oui, `masses.rs:86-115` (`04f7f98`) | non | un peu | les ailes fermées couvrent le coffre, le flanc et le bassin ; l'éventail n'a qu'une nuque de 52 mm |
| 4. Pied selon `Foot` et le poids | oui, `feet.rs` (`3fa0ab7`) | oui, petit | oui, petit | rien ne se perd ; bout de pied de 8 mm de rayon |
| 5. Crâne et mâchoire | oui, `heads.rs` (`3fa0ab7`), deux régimes seulement (`:42-46`) | non, exclu | non | les corps de départ sont sans museau par choix, gardé par un test (`tests/trame.rs:211`). Le banc tire l'ancienne grammaire |
| 6. Familles réelles | oui, `fauna/breeds.rs` (`4d5c0e4`) | non, exclu | non | le joueur garde son plan (choix provisoires plus bas). Le banc appelle `species_body`, que le jeu n'emploie pas (`build_proof.gd:179`) |

Les études se perdent donc à quatre endroits : le corps du joueur en est dispensé ; les masses s'annulent hors du plan « patte sous le corps » ; le banc photographie une bête qui n'existe pas dans le jeu ; robes, raccords d'aile et familles n'étaient écrits dans aucune règle. Et aucune espèce n'est passée au `juge` avec sa peau.

### Plans du lot D1 qui ne respectent pas la règle 16

Lu dans `out/essaim/dir-creatures/corps/reprise-non-compilee.patch`. **Aucun plan ne déclare sa matière** : le correctif ne touche pas au choix du milieu (`habitat.rs:181`). Sur la glace, la toundra et la taïga, tous en reçoivent un, celui du duvet. Le nombre et l'attache des pattes suivent la règle 16, à la lecture des tables. `tatou` existait avant D1 ; il est là pour comparer.

| Bâti | Tête et yeux | Cuirasse et matière |
|---|---|---|
| `spider` | crochets, justes ; **une paire d'yeux** (`fauna.rs:414`) | duvet plausible, peau mouillée non |
| `scorpion` | pinces, justes | **pas de cuirasse** |
| `scarab` | antennes et mandibules, justes | **pas d'élytres ni de cuirasse** |
| `ant` | juste | pas de cuirasse |
| `mantis` | **ni triangle, ni gros yeux, ni ocelles** | pas de cuirasse |
| `scolopendra` | antennes et mandibules, justes | anneaux sans plaques |
| `trundler` (cloporte) | dôme, antennes | **pas de cuirasse : c'est elle qui le fait lire** |
| `hellbender` | large ; gueule au lot D2 | **peau humide non garantie** |
| `tortoise` | **crâne court de félin, pas de bec** | carapace oui (55 ‰), matière non |
| `tatou` | crâne de mammifère, juste | cuirasse oui, matière non garantie |

Depuis, D1 commité donne aux sept arthropodes leur tête, leurs yeux et des plaques, et leur retire le cou. R4 ne garde donc que la matière de tous les bâtis, le bec de `tortoise` et la peau humide de `hellbender`.

Proportions : plausibles à l'œil sur les silhouettes, pas vérifiées. D1 dit lui-même que ses photos n'ont pas été regardées.

## Lots, dans l'ordre (chacun se voit et se commite seul)

**Avant D2 (les museaux de C3b).** R0 à R2 ne touchent pas à Rust et partent pendant que D1 se termine ; R3 à R7 attendent son commit.

| Lot | Contenu | Où | Ce qui bouge |
|---|---|---|---|
| R0 | Photos de la fiche robes : fait le 26/12, sauf l'okapi et la truffe. Photographier la bonne bête : le banc prend une vraie espèce et `Looks.species` ; la ronde garde la Filante, lignée d'un nouveau joueur, mais passe `--robe=3.4` (brun, marbrures) et un iris noisette, écrit en dur aujourd'hui. Planche « avant » | la fiche ; `creature/build/build_proof.gd` ; `game/trame_passage.gd:281` ; `scripts/ronde.sh:64` (`dir-technique`) | rien dans le jeu |
| R1 | Organes dans la robe (13, 14) : plus aucune couleur écrite dans une pièce ; touche vive à la gorge | `organs_heritage.gd`, `trame_robe.gd`, `skin_presets.gd` | image seule |
| R2 | Brillance (19) : film posé par l'anatomie et non par un bruit, `wetness` de la Dalle réduite aux plis et au ventre, rugosité par zone ; **complété le 26/12** : plancher de rugosité à sec, reflet irisé rare (19), valeurs au soleil et diffusion (21) | `skin.gdshader`, `skin_presets.gd` | image seule ; vaut aussi pour le corps du joueur, à regarder |
| R3 | Robe des espèces (13, 14) : marque de la teinte du fond, ventre plus clair, motif éteint sur pattes et museau ; touche vive une fois sur quatre [E] ; largeur de tache et bord fondu (13, 26/12) ; **et ramener à 9 les « jumeaux » entre deux mondes voisins** (`two_worlds_share_almost_nothing`, 39 paires de mondes) : la matière donnée par le bâti (R4) les porte à 16, limite provisoire 19 ; dans un même monde, rien ne change | `species.rs` (`dress`), pont, `skin_presets.gd`, `skin.gdshader` | couleurs des bêtes, empreinte des espèces, `SPECIES_VERSION` ; ni maillage ni statistiques |
| R4 | Matière, cuirasse, yeux et tête donnés par le bâti (15, 16) ; carapace d'une seule pièce pour les bâtis cuirassés, portée par la chair seule (ni os, ni tirage, ni quota ne changent) | `fauna/breeds.rs`, `fauna.rs`, `species.rs` | recettes, maillages, masses et statistiques des bâtis du tableau ; empreinte, `SPECIES_VERSION` |
| R5 | Taille d'aile (17) | `creature_core`, `fauna.rs`, `species.rs`, `compose` | recettes, maillages et statistiques des ailées trop peu voilées ou trop lourdes ; empreinte, `SPECIES_VERSION` ; corps du joueur inchangé |
| R6 | Épaule et repli de l'aile (18) ; toile et nageoire de queue de la couleur du corps (13) : la membrane d'une roussette a le brun de son poil, seul le collier est roux ; masse couchée des pattes écartées de vertébré (20) | `masses.rs`, `anatomy.rs`, `locomotion/wing_pose.gd` | maillages du joueur et des espèces ailées ou écartées ; ni recette, ni statistiques, ni sauvegarde |
| R7 | Pattes avant de l'éventail, des échasses et de la faux de l'Aplomb remises à l'endroit (20) | `families.rs`, `fixed_bodies.gd` refait | recette, maillage et statistiques du corps hérité ; empreinte de `tests/trame.rs:32` |
| R8 | Fin de la dispense du joueur (5, 6) : crâne et mâchoire selon le régime, proportions tirées d'une famille réelle proche de son plan. Le corps hérité de la cellule reste reconnaissable à sa silhouette et à ses organes ; le test qui impose « sans museau » (`tests/trame.rs:211`) est remplacé | `trame.rs`, `families.rs`, `heads.rs` | recette, maillage et statistiques des **nouveaux** corps ; un corps sauvegardé se relit octet pour octet |
| R9 | Forme et attache des organes hérités (ajouté le 26/12, verdict du `juge` sur R1) : la crête naît de l'échine et ne descend plus sur le cou en feuille plate à bord droit ; les branchies sont des panaches à tige ronde sortis d'une fente, pas des lames collées sur la joue ; l'œil est tenu par des paupières qui l'entourent, sans vide dessous ni arceau détaché ; le leurre a une base charnue ; le bulbe est porté par le flanc, pas par un doigt d'aile ; la nageoire de queue a des rayons et un bord découpé | `organs_heritage.gd`, `organs.gd`, `appendage.gdshader`, `eye.gdshader` | image seule ; ni recette, ni statistiques |
| R10 | Plis de repos et de flexion (23). Avant de coder : regarder le sens des plis chez un cheval, un varan, un éléphant | `skin.gdshader`, `soft_flesh.gd`, `living_skin.gd` | image seule ; après la marche (R6) |
| C5a | Pelage sans coupure (22) : longueur par région, couleur du motif, lumière de la peau | `living_skin.gd` (`_down`), `down.gdshader` | image seule ; après R2, mêmes fichiers Godot |
| C5b | Sens du poil et longueur cuits par sommet, peau peignée au loin (22) ; motif qui rapetisse (13) | `coat.rs`, pont, `living_skin.gd` (`_surface`), `skin.gdshader`, `down.gdshader` | un attribut de plus par sommet ; ni recette, ni statistiques ; après D2 |
| R11 | **Pièces qui signent un arthropode** (16, 20 ; ajouté le 26/12, verdict du `juge` sur les sept corps en jeu : trois tiennent presque, araignée, fourmi et mante ; quatre ne tiennent pas). Patte commune : articles nets, membrane sombre au joint, tibia effilé, tarse fin à deux griffes. Scorpion : cinq anneaux de queue, vésicule à peine plus large, long aiguillon courbe, grosses pinces à deux doigts, corps bas. Coléoptère : tête séparée, pronotum, deux élytres à suture droite. Mante : tête en triangle, yeux composés, pattes ravisseuses épineuses et repliées, long prothorax. Fourmi : pétiole fin à nœud, antennes coudées. Araignée : filières, pédipalpes, yeux posés sur la carapace. Scolopendre : une paire de pattes par anneau, 21 dans le réel, à concilier avec 80 os au plus ([E] : pattes à un seul os). Cloporte : pattes sous le bord, ventre plat, uropodes. Ne pas toucher : silhouettes de l'araignée, de la fourmi et de la mante, genoux hauts de l'araignée, mandibules de la fourmi | `fauna/breeds.rs`, `compose`, `anatomy.rs`, `field.rs` | recettes, maillages et statistiques des arthropodes ; empreinte, `SPECIES_VERSION` ; après la masse bornée, R4 et D2 : mêmes fichiers |

**Ordre retenu le 26/12, par ce que le joueur voit d'abord sur son propre corps : R0, R1, R7, R6, R9, R8, puis R2, R3, R4, R5.** Une planche avant et après par lot, sur le corps du joueur dans le monde.

**Depuis la décision 172 (26/12), un corps déjà sauvegardé peut changer d'une version à l'autre ; il doit seulement se charger sans erreur.** Ce qui suit décrit l'effet des lots, ce n'est plus une contrainte. Corps déjà sauvegardés : aucun lot ne change leur recette. R1, R2, R6 et R9 changent leur aspect (couleurs, reflets, chair), donc leur maillage pour R6 ; R7 et R8 ne valent que pour les corps composés après eux.

R3, R4 et R5 montent la version une seule fois s'ils se suivent. Les sauvegardes se relisent : la partie garde son corps en octets (`open_door.gd:72`), et les bêtes du monde se refont de leur graine, avec une autre robe ou un autre corps. R7 change ce qu'une partie **encore à l'âge de la cellule** recevra ; la direction le note dans `decisions.md` avant de coder.

Ensuite D2, qui garde les museaux de mammifères et la gueule du `hellbender` ; C4, dont cornes et oreilles suivent la règle 13 ; C5, qui garde les matières, le poil et le motif qui rapetisse (calcul dans `coat.rs`, après K4), mais plus la couleur des robes.

**Suite du chantier**

| Lot | Contenu | Où |
|---|---|---|
| C1 | La chair des membres, l'épaule, la croupe, l'encolure, la section du tronc | `creature_mesh/src/anatomy.rs`, `field.rs` |
| C1b | La faune sur les mêmes bases : plus de tronc en perles, coudes vers l'arrière, bassin oblique, angles avant et arrière distincts | `fauna.rs` |
| C2 | Pieds et mains : quatre formes au moins, avant et arrière ; le gène `Claws` (nombre, longueur, largeur, courbure) compte déjà dans les stats mais n'est pas dessiné | `anatomy.rs`, `shape.rs` (choix D4 de la Trame) |
| C3 | Têtes : crânes et mâchoires par régime, yeux dans leur orbite | `fronts.rs`, `anatomy.rs` |
| C3b | **Diversité (25/12, passe avant C5)** : plans de corps ni mammifère ni oiseau (six et huit pattes, segments, carapace, sans cou, rampant) ; cinq familles de museaux. Sur chaque planche de vingt, six silhouettes uniques au premier coup d'œil et trois plans de corps nouveaux au moins | `fauna/breeds.rs`, `heads.rs` |
| C4 | Format de recette des pièces (**ADR avant**) ; cornes, bois, défenses, oreilles, crêtes | `creature_core/src/part.rs`, `codec.rs`, `creature_mesh` |
| C5 | Pelages et peaux : matières franchement différentes, longueur et sens du poil | `godot/creature/**` |
| C6 | Corps fuselé d'abord, puis nageoires réglables (aujourd'hui toujours dressées, symétriques, d'une seule forme), puis la peau | `fauna.rs`, `veil.rs`, lot E9 de la spec 018 |
| C7 | Le choix dans la Trame, au fil des lots C2 à C6 | `TrameChoices` ici ; écrans et prix chez `dir-jeu` |

C1 passe avant tout : une corne posée sur des boules reste fausse.

## Preuves de la peau (règles 19, 21 à 23)

Planche avant et après : espèces 45, 7 et 40 de la graine 1, et le corps du joueur ; même caméra, à 3 m, 5,5 m et 15 m, au soleil et à l'ombre, debout et patte pliée. Diagnostic et mesures : `out/essaim/dir-creatures/peaux/diagnostic.md`.

Questions au `juge`, oui ou non pour chaque corps :

1. Au soleil, nomme-t-on la couleur écrite sur la fiche ?
2. Reste-t-il un liseré rouge entre les cuisses ou sous le ventre ? (attendu : non)
3. Peut-on montrer du doigt où le poil s'arrête ? (attendu : non)
4. Debout, voit-on un pli à la gorge et à l'aisselle, sans anneau autour des pattes ?
5. Le motif est-il plus petit ou éteint sur les pattes et le museau ?
6. À sec, les reflets sont-ils brisés, et absents des genoux et des plis ?
7. Vernis, plâtre ou céramique : un de ces mots vient-il à l'esprit ? (attendu : non)

## Hors périmètre

Écrans et prix de l'éditeur (`dir-jeu`), sons, optimisation et mesure de coût (décision 119), pièces ou noms d'un jeu existant.

Pour R0 à R7 : nouvelles teintes dans l'éditeur, gène de couleur dans la recette, nouvelle texture ou passe de rendu, plumes, pattes d'arthropode qui se croisent en marche, museau pour les corps de départ.

## Preuves de fin

- Règles 1 à 6 : planche avant et après des mêmes graines (2312 et 7841) et des quatre corps de départ, avec la peau, dans Godot, à 3 m et à 15 m ; une marche filmée ; puis le `juge`. Cible de départ : 16 espèces sur 20 jugées crédibles.
- Règles 13 à 20, planche : les mêmes six corps avant R1 et après R7, mêmes caméra, heure et réglage. Cinq espèces du monde (un coureur, un lourd, une ailée, une écartée, un arthropode) au banc `species_shot`, et le corps du parcours. L'arthropode n'a son « avant » qu'une fois D1 commité. Le `juge` les compare à des photos d'animaux réels de la même famille.
- **Critères du `juge`** : les dix règles de la fiche robes, une par une, oui ou non pour chaque corps : un fond et un accent ; l'accent à sa place ; dos plus sombre que ventre ; motif qui rapetisse vers les bouts ; pièce partie de la robe ; aucun membre planté ; aile avec une épaule ; un seul plan de corps ; aile à la mesure ; brillance à son adresse. Puis une question : un animal, ou des pièces posées ? Cible de départ : cinq corps sur six. « Rapetisse » n'est exigé qu'après C5 : ici, « éteint » suffit.
- Règles 13 à 20, contrôles automatiques. Un **test** ne porte que sur un fait de structure ; un **relevé** donne un chiffre à lire à côté de l'image, sans faire échouer :

| Règle | Contrôle |
|---|---|
| 13 | test : aucune couleur écrite dans une pièce portée par le joueur (recherche dans `organs_heritage.gd`, `grow_heritage` et ses outils) |
| 13, 14 | relevé : familles de teintes vives par corps (départ : saturation d'au moins 0,55, écart d'au moins 30°), sur 100 mondes et sur les quatre familles avec chaque robe de la Trame ; attendu, 2 au plus, fond compris |
| 15, 16 | test : la table des couples permis entre bâti et avant ; tout bâti hors mammifère et oiseau déclare matière, cuirasse et yeux ; aucun duvet sur `hellbender`, `tortoise`, `scorpion`, `scarab`, `trundler` dans les treize milieux |
| 17 | test : sur 100 mondes, les quatre familles et toutes les formes de la Trame, chaque corps à membrane sur un membre respecte `wing_area_needed`, quelle que soit la valeur de ses constantes ; un corps sauvegardé se relit octet pour octet |
| 18 | aucun : l'œil du `juge` |
| 19 | test : `wetness` nulle hors peaux à mucus (la Dalle en est une) ; relevé : écart de rugosité à sec |
| 20 | test : bras vers l'arrière et cuisse vers l'avant pour toute patte sous le corps, joueur et espèces |

- Règles 8, 9 et 11 : `cargo test -p creature_core -p creature_mesh`, avec relecture des anciennes recettes.
- Règle 10 : tests sur `Body` et `Capabilities`.
- Branchement : le corps du joueur change dès la DLL suivante ; les espèces avec le lot E4 de la spec 018 ; les choix avec C7.

## Choix provisoires, à valider par Tom en jeu

- L'anatomie réelle passe avant l'étrangeté : la plupart des espèces ont une vraie tête. Depuis le 22/12 tous les corps tirés étaient sans museau, pour fuir la tête de reptile. On garde ce but autrement : têtes de brouteur, de rongeur, de fouisseur, de nageur, et le museau de reptile reste rare.
- Les quatre corps de départ du joueur gardent leur plan, mais reçoivent la nouvelle chair. Une exception depuis le 26/12 : R7 remet des pattes avant à l'endroit. Des muscles posés sur des angles faux donnent « de plus belles boules » (`anatomie-mammiferes`).
- **La touche vive est sur la peau, pas sur un organe.** Écarté : un seul organe la porte (crête ou leurre), le reste dans la robe. Le corps resterait une bête terne avec une pièce colorée, donc un assemblage, et les espèces du monde n'ont pas ces organes : la règle ne serait plus commune. Retenu : une zone de peau, gorge ou bas des flancs. Nos photos la montrent là, et le shader sait déjà la peindre (`color_flush`, `flush_zone`), sans coût. À revoir si le `juge` ne reconnaît plus la lignée à 3 m.
- Pas de duvet forcé par le froid sur un arthropode, un amphibien ou une tortue : la couleur suffit à situer le milieu.
- **Cause de l'aspect « céramique »** : le film de base du shader, oui, mais seulement là où `wetness` n'est pas nulle. Il couvre alors presque tout le corps (0,94 de sa force là où le bruit vaut zéro, calcul sur `skin.gdshader:520`), ramène la rugosité vers 0,20 et pose un vernis. Le corps du banc le doit au préréglage de la Dalle (0,75, `skin_presets.gd:400`). En jeu, à sec, la Dalle et les espèces en matière `slick` ou `warts` en ont ; les autres matières et l'éventail n'en ont pas. Déduit du code, pas essayé.
- Peu de pièces très réussies par lot, plutôt que beaucoup d'un coup.
