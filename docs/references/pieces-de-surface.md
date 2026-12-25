# Catalogue de pièces de surface : vivant réel et fabrication

Direction Créatures, 25/12/2026. Éclaireur : rien n'a été codé, lancé ni mesuré.

**Réponse.** Quatre fabriques couvrent presque tout : (1) un **tube effilé courbe** (cornes, bois, défenses, épines, piquants, griffes, barbillons) ; (2) des **lames souples** (oreilles, crêtes, palmures, fanons) ; (3) des **rubans de poils par région** (crinière, toupets, laine, vibrisses, plumes) ; (4) des **motifs de peau par région** dans le shader. Commencer par le tube et les oreilles : ce sont eux qui changent la silhouette à 15 m.

**Légende.** [M] mesuré, lu dans la source liée. [R] résultat de recherche seul, page non lue. [C] calculé. [E] estimé. [G] connaissance générale non sourcée (à vérifier avant d'en faire une règle). **Aucune photo n'a été regardée** (voir § 9) : rien n'est « lu sur photo ».

## 0. Constats dans notre code (lus)

- `part.rs` : `Ear` et `Nostril` sont réservés, sans effet. `MAX_PARTS` = 16. Une pièce = genre, segment, attache, angle, taille (mm), miroir : **aucune place pour la forme** (courbure, pointes, variante).
- `tissue.rs:113` : le gène `Claws {count, length_mm, width_mm, curve}` existe et compte dans les stats, mais `anatomy.rs` (`limb_details`, l. 585-655) l'ignore : **toujours 3 doigts et 3 griffes à proportions fixes**, fondus dans la peau (même matière que la peau). Gain immédiat.
- `Foot::{Plantigrade, Digitigrade, Unguligrade}` existe ; aucun sabot n'est dessiné (rien trouvé dans `creature_mesh`).
- `living_skin.gd` (`_down`) : duvet en rubans skinnés, dos et nuque seulement, brin borné à 65 mm, semé en GDScript. `organs.gd` sait déjà : `strand`, `bristle`, `whisker` (tube fin courbé), `sail` (membrane), `ridge_line` (ligne du dos).
- `skin.gdshader` a déjà plaques (`plate_size/depth/tilt`), plis (`fold_*`, `fold_across`), verrues, gouttes, `sheen`, translucidité. Il manque la **variation par région**.
- `field.rs` : union lisse à largeur de raccord variable (le bon outil pour un socle) ; les détails sous `finest` sont omis : ni pavillon d'oreille ni pointe fine dans le champ.

## 1. Ce qui se voit [C, champ vertical de 60° supposé, 1080p]

1 pixel ≈ 3,2 mm à 3 m, 16 mm à 15 m. Donc à 15 m seul compte ce qui dépasse ~8 cm (5 px) ; un poil, une écaille ou une verrue n'est qu'une teinte et une rugosité. À 3 m, une écaille de 2 cm se lit (6 px), un brin isolé non.

| Rang | Pièce | 15 m | 3 m | Fabrique |
|---|---|---|---|---|
| 1 | Cornes, bois, défenses | silhouette | oui | tube |
| 2 | Oreilles | silhouette | oui | lame |
| 3 | Crinière, collerette, queue touffue, barbiche | silhouette | matière | rubans / cartes |
| 4 | Longueur et nature du pelage par région | contour, teinte | matière | rubans, coques |
| 5 | Crêtes, rangées d'épines et de piquants | silhouette | oui | tube en série, lame |
| 6 | Sabots, pattes larges, pinces, pelles | appui, contact au sol | oui | pièce rigide + champ |
| 7 | Peaux régionales (écailles, plaques, plis, callosités) | teinte, brillance | fort | shader |
| 8 | Trompe, groin, museau | silhouette (trompe) | oui | segments / pièce |
| 9 | Truffe, vibrisses, paupières, pupille | non | visage | shader, rubans |

## 2. Cornes et apparentés

| Type | Nature, croissance | Place, proportions | Fonction | Va avec / jamais |
|---|---|---|---|---|
| Corne vraie (bovidés) | noyau d'os + étui de kératine, permanente, grandit par la base [M1] | frontal, 1 paire (plus chez certains moutons) ; chèvre des montagnes 20-30 cm [M1] ; paire de mouflon jusqu'à 14 kg [M4] | combat, défense | sabots fendus ; jamais avec des bois [G] |
| Antilocapre | noyau d'os, étui tombé chaque année [M1] | une dent avant [G] | parade | |
| Bois (cerfs) | os nu, repousse annuelle sous velours, pousse par la pointe [M2] ; ~2,5 cm/jour [M3] | sur pivots ; cerf élaphe 71 cm typique, 115 cm gros [M3], corps 175-250 cm [M3], soit 0,3 à 0,4 du corps [C] | rut, signal | mâles (renne : les deux sexes [M2]) ; muntjac : petits bois + canines ; hydropote et porte-musc : canines sans bois [M2] |
| Ossicône | cartilage ossifié sous peau poilue [M5] | pariétaux ; jusqu'à 13,5 cm [M5] ; toupet (femelle, jeune), dénudé et bosselé (mâle) [M5] | combat | |
| Corne de rhinocéros | kératine sans os, croît sans fin [M1] | **sur la ligne médiane du nez**, 1 ou 2 à la file [G] | défense | peau épaisse, 3 doigts |
| Casque | excroissance creuse (calao, casoar, caméléon) [G] | dessus du crâne ou du bec | résonance, signal | |
| Défense | dent (canine ou incisive) à croissance continue [M6] | bouche, paire ; éléphant 3,49 m record, morse > 95 cm, hippopotame 50 cm, babiroussa > 20 cm [M6] | fouir, combat | bouche obligatoire |
| Piquant | poil creux modifié [M7] | tout sauf ventre, face, pieds ; ~30 000 [M7] ; 5 à 7,5 cm [R8], jusqu'à ~50 cm (porcs-épics de l'Ancien Monde) [R8] | défense | pelage ; absent du ventre [M7] |
| Épine, crête osseuse | écaille ou ostéoderme [M9] | ligne du dos, queue, tête | défense, signal, chaleur [G] | peau écailleuse |

Formes à offrir (variante) [G] : pointe droite, faucille, lyre, spirale ouverte (koudou), spirale fermée (bélier), torsade, plaque frontale, bois à fourche, bois à perche, bois palmé (élan).

**Fabrication.** Un seul générateur : ligne médiane intégrée pas à pas (courbure + torsion constantes ou croissant avec la longueur : arc, spirale, hélice) et rayon en « cône de puissance » `r(d) = R·(d/L)^p`, d compté depuis la pointe. Exposants mesurés [M10, article CC BY 4.0] : noyaux de cornes 0,4 à 0,8 ; dents 0,25 à 0,95 ; défense d'éléphant ~0,3. La spirale logarithmique seule donne le trajet, pas l'épaisseur [M10]. Anneaux : modulation du rayon (amplitude 2 à 6 % [E]) + bandes dans le shader, resserrées vers la base avec l'âge [G]. Section ronde, ovale ou triangulaire ; crête avant (bouquetin : cornes ridées en travers [M11]). Bois : le même tube, récursif (perche + 0 à 8 andouillers, un niveau, deux pour le palmé), perlure granuleuse à la base, velours = rubans très courts. Palmure d'élan : lame épaisse tendue entre andouillers.

Limites : un tube ne fait ni le casque massif ni le « boss » soudé du buffle (les faire dans le champ) ; spirales serrées : vérifier l'auto-croisement.

## 3. Oreilles, nez, visage

| Type | Proportions | Fonction / chaleur | Règle |
|---|---|---|---|
| Ronde courte | < 0,3 longueur de tête [E] | froid | |
| Triangulaire dressée | 0,4 à 0,7 [E] ; fennec 9 à 10 cm pour 35-40 cm de corps [M12], soit ~0,25 du corps [C] | ouïe + chaleur [M12] | dos rayé, intérieur très poilu [M12] |
| Longue (lièvre, âne) | 0,8 à 1,2 [E] | ouïe, chaleur | |
| Pendante | idem, carriage bas | domestication [G] | |
| Éventail | éléphant jusqu'à 2 × 1,5 m, couvre l'épaule [M13] | refroidit [M13] | peau nue, veinée |
| À pinceau | toupet 0,2 à 0,5 de l'oreille [E] | signal | |
| Aucune, ou trou / tympan | phoque, reptile, amphibien [G] | eau, sang froid | pas de pavillon avec écailles ou peau d'amphibien [G] |

Règle d'Allen (appendices plus grands au chaud) : tendance, discutée [R14] : la « science informe, le jeu décide ».

| Nez, bouche | Traits | Avec |
|---|---|---|
| Truffe (rhinarium) | peau nue, craquelée, humide ; capte odeurs et vent [M15] | carnivores ; absent chez singes et humains [M15] |
| Naseaux mobiles | fentes sur museau poilu [G] | herbivores à sabots |
| Groin | disque ferme, fouisseur [M15] | défenses, soies |
| Trompe | nez + lèvre, tactile [M15] | gros corps ; dans notre code : chaîne de segments (avant « Trompe » déjà là) |
| Bec de corne | étui de kératine [G] | jamais avec lèvres ni vibrisses [G] |
| Vibrisses | 4 groupes : sourcil, joue, moustache (grille en rangs), menton ; aussi au poignet [M16]. Rat ≤ 50 mm, souris ≤ 30 mm, ~30 grandes par côté ; chinchilla > 1/3 du corps [M16] | mammifères poilus |
| Barbiche, fanon de gorge | touffe de poils ou repli de peau [G] | chèvres, élans ; barbillons : poissons |

**Fabrication.** Oreille : lame à 3 × 6 points de contrôle (longueur, largeur à mi-hauteur, pointe, creux, pli), deux faces (dehors pelage, dedans nu rosé et translucide, `translucency` existe), épaisseur au bord, base en cornet noyé dans un socle du champ ; un os ou un ressort comme `soft_flesh` pour pivoter et se rabattre (alerte). Truffe : zone de peau (cellules de 2-4 mm, rugosité basse) + 2 creux. Vibrisses : `whisker` existe ; les ranger en grille au lieu de les semer.

## 4. Poils et plumes

Couches : **duvet/bourre** (ondulé, court, très dense, isole), **jarres intermédiaires**, **poils de garde** (raides, longs, dépassent) [M17].

| Type | Longueur réelle | Où | Avec / jamais |
|---|---|---|---|
| Ras | 5-20 mm [E] | chauds, rapides | plis et muscles lisibles |
| Dense moyen | renne : garde ~39 mm, épaisseur au dos 35-40 mm [R18] | froid | |
| Laineux | 30-100 mm, mèches bouclées [E] | froid, sec | |
| Long pendant | bœuf musqué : garde ~30 cm [M17] | flancs, ventre | cache les pattes |
| Crinière | lion : tête, cou, épaules, poitrine, vers le bas et l'arrière [M19] ; 10-25 cm [E] ; girafe : courte dressée [M5] ; cerf : en automne [M3] | ligne du cou | mâles |
| Toupet de queue | lion : toupet sombre [M19] | bout de queue | |
| Plume de duvet | sans crochets, mousseux [G] | jeunes, sous les autres | jamais avec de vrais poils [G] |
| Plume de contour | rachis + vexille, en tuiles vers l'arrière [G] | corps, ailes, queue | pattes écailleuses [G] |

Sens du poil [G, à vérifier] : du museau vers l'arrière ; le long du dos vers la queue ; des flancs vers le ventre et vers le bas ; le long des membres vers les doigts ; queue vers le bout ; épis (tourbillons à rebrousse-poil : front, poitrail, ventre, grasset, jarret chez le cheval [M20]). Bourre au froid, ras au chaud ; mue : en plaques qui se détachent au printemps, poil d'hiver plus long [G] (la source lue ne la décrit presque pas [M17]).

**Fabrication.**
- **Carte de pelage par région** (tête, face, cou, dos, flancs, ventre, haut et bas des membres, queue) : longueur, densité, raideur, mèche. Direction = tangente tête→queue puis vers le bas, calculée sur la pose de repos (comme `sweep` de `_down`, à rendre variable par os).
- **Court (< 3 cm)** : au plus proche, coques (8 à 24 passes d'un maillage gonflé, trous par bruit) ; au-delà ~5 m, texture anisotrope et frange de contre-jour dans `skin.gdshader`. Principe et limite : la silhouette rasante se délite, d'où les « ailettes » ajoutées [Lengyel et coll., 23, R]. En Godot, une passe `next_pass` sur le maillage skinné doit suivre le squelette [supposé, à essayer] ; le `MultiMesh` ne suit pas un squelette [G], or la version MIT trouvée [24] ne traite que le maillage fixe.
- **Moyen (3-10 cm)** : les rubans actuels, étendus aux flancs, au cou et à la queue, borne de 65 mm levée par région. Ils pâlissent sous un demi-pixel (déjà fait).
- **Long, crinière, toupet, plumes** : **cartes** (bandes de 4 à 6 points, 2-6 cm de large, découpe alpha d'une mèche calculée), 200 à 2 000 [E], skinnées comme `bristle`. C'est la seule voie qui change la silhouette à 15 m. Limite : vues par la tranche, elles disparaissent (les croiser) ; tri de transparence (préférer découpe franche ou `depth_prepass_alpha`, déjà utilisé). Plumes : mêmes cartes, rangées en tuiles, forme rachis + vexille dessinée dans le shader.

## 5. Peaux

| Peau | Traits réels | Région | Chez nous / à ajouter |
|---|---|---|---|
| Cuir nu plissé | plis aux articulations ; éléphant : réseau de fissures de la couche cornée par flexion, qui retient l'eau [R21] | tout ; peau de girafe jusqu'à 2 cm [M5] | plis là ; ajouter réseau de fissures (cellules dans les creux) |
| Écailles lisses, carénées, granuleuses | plus grosses là où ça frotte (pieds, queue, tête), petites aux articulations ; bandes larges au ventre des serpents [M9] | toute la bête | `plate_*` là ; taille par région, carène, bandes ventrales |
| Écussons / ostéodermes | os sous l'écaille (crocodile, tortue) [M9] | rangs sur le dos | relief shader + rang d'épines en géométrie sur la crête |
| Peau d'amphibien | nue, humide, verrues, glandes [G] | | `wetness`, `wart_*` là ; jamais de poils, d'écailles ni de griffes (rares exceptions) [G] |
| Callosités | peau épaisse, pâle ou sombre, mate [G] | genoux, poitrail, fesses, soles | masque de taches rugueuses aux points d'appui |
| Plaques articulées (tatou), écailles de pangolin | bandes rigides ; écailles de kératine avec poils entre elles [G] | dos | plaques en tuiles : géométrie, pas seulement relief |
| Mue | lambeaux (mammifère), d'un bloc (serpent), par plaques (lézard) [G] | | état temporaire, faible priorité |

Techniques : cellules de Voronoï étirées et orientées par la direction du poil (une écaille = une cellule ; recouvrement = pente vers la queue, déjà là) ; fondre par région avec une bande bruitée ; au loin, remplacer le relief par de la rugosité pour éviter le scintillement. Limite : aucune de ces techniques ne change le contour.

## 6. Yeux (complète `docs/references/yeux.md`)

Déjà en place : globe, paupières, pupille fente / barre / rond, éclat, clignement. Manquent, par gain : **arcade et paupière lourde** (champ, comme les arcades actuelles) ; **cils** (rubans courts, grands herbivores [G]) ; **troisième paupière** (balayage translucide [voir § 5 du doc]) ; œil sans paupière à « lunette » (serpent, gecko) ; œil sur tourelle conique (caméléon [G]) ; yeux en haut du crâne (amphibie, grenouille, hippopotame [G]) ; pupille en U, W, cœur (style). Place : latérale = proie, frontale = prédateur ; girafe : latéraux et grands [M5].

## 7. Pieds et mains

| Type | Traits | Animaux | Règle |
|---|---|---|---|
| Sabot unique | un doigt [M22] | chevaux | unguligrade ; jamais de griffes en plus |
| Sabot fendu + ergots | deux onglons ; ergots en arrière, touchent le sol meuble [M22] | cerfs, bovins, porcs | girafe et antilocapre sans ergots [M22] |
| Trois doigts à onglons | [M22] | rhinocéros ; tapir 4 avant, 3 arrière | gros corps |
| Sole molle à ongle | [M22] | chameau | sable |
| Coussinets + griffes | digitigrade ; griffes rétractiles ou non [G] | félins, canidés | |
| Plante + 5 doigts longs | [G] | ours, ratons | manipulation |
| Pelle | griffes larges droites [G] (`curve` = 0) | taupes | bras courts et forts |
| Crochet | 120° et plus (déjà dans le gène) | paresseux, grimpeurs | |
| Ventouses / lamelles, palmure | [G] | rainettes, geckos ; loutres, canards | palmure = `sail`/voile |
| Pince | 2 mors opposés [G] | crustacés, scorpions | membre libre seulement |

Corne du sabot et de la griffe : croît sans fin, l'usure compense [M22]. Fabrication : **d'abord brancher `Claws`** (`count`, `length_mm`, `width_mm`, `curve`) et un nombre de doigts 1 à 5 dans `limb_details` ; sortir griffes et sabots de la peau en pièces rigides (le même tube ; sabot = tronc de cône oblique strié) avec leur matière ; coussinets = petites boules dans le champ, teinte mate. Piège : la sole doit rester au même niveau (pieds au sol, locomotion).

## 8. Recette, raccord, priorités

**Paramètres entiers proposés** (format 4). La pièce passe de 7 à 11 octets : genre, segment, attache, angle, `size u16`, miroir, **`variant u8`, `a u8`, `b u8`, `c u8`**.

| Genre | `size` (mm) | `variant` | `a` | `b` | `c` |
|---|---|---|---|---|---|
| Horn (corne, ossicône, rhino) | longueur | forme 1-8 | courbure /2° | torsion /2° | rayon de base en ‰ de la longueur / 2 |
| Antler | perche | à fourche, à perche, palmé | andouillers 0-8 | ouverture ° | velours 0/1 |
| Tusk | longueur | canine / incisive, sens | courbure | torsion | épaisseur |
| Ear | longueur | forme 1-7 | largeur % | port ° (dressée → pendante) | pinceau % |
| Nose | diamètre | truffe, naseaux, groin, bec | largeur % | avancée % | humide |
| SpineRow | hauteur | épine, piquant, écusson, lame | nombre 1-64 | longueur de la rangée (attach) | inclinaison |
| Whiskers / Beard / Tuft | longueur | moustache, sourcil, menton, toupet | nombre | raideur | retombée |
| Hand/Foot (ou gène `Claws`) | longueur de griffe | pied 1-10 | doigts 1-5 | courbure | largeur |

**Pelage et peau** : hors des pièces, une table de 6 régions × {couverture, `length_mm u8` (ou cm), densité u8, taille de grain u8}. Place : 16 pièces partagées entre bouche, yeux et le reste : relever `MAX_PARTS` (32 [E]) et compter une rangée d'épines ou une ramure comme **une** pièce. `TrameChoices` n'a que 13 octets réservés : prévoir la version 2. Masse : cornes et bois doivent peser sur les stats (invariant « la morphologie donne les stats »), le pelage sur la chaleur.

**Raccord d'une pièce** : (1) socle dans le champ implicite (petit cône à union lisse, comme arcades et narines de `head_details`) ; (2) la pièce rigide, maillage à part porté par **un seul os**, commence enfoncée sous la peau (comme `_eyeball` enfonce le globe) ; (3) dans `skin.gdshader`, un bourrelet assombri et rugueux autour des bases (tableau d'uniformes comme `orbits`, 8 à 16) ; (4) collier de rubans pour cacher le joint sur une bête poilue. Éviter de mailler la corne entière dans le champ : grille trop grosse pour la pointe et matière unique.
**Où** : maillage des pièces en Rust (`creature_mesh`, testable, même fil que la peau) ; Godot n'habille que la matière.

**Ordre de livraison** (gain visuel / travail [E]) : 1. tube (cornes, défenses, épines, piquants) + socle. 2. oreilles. 3. griffes et sabots (le gène existe). 4. cartes : crinière, toupet, barbiche, crête. 5. bois. 6. pelage par région. 7. peau par région. 8. museau, truffe, vibrisses en grille. 9. plumes (dernières : elles entraînent bec, pattes, ailes).

**Garde-fous pour l'éditeur** [G] : proposer d'office les associations réelles sans les interdire, sauf l'impossible géométrique (défense sans bouche, sabot sur un membre libre, deux pièces au même point). Jamais dans la nature : cornes vraies + bois ; poils + plumes ; sabot + coussinets sur le même pied ; bec + vibrisses de mammifère. La faune tirée les respecte ; le joueur peut les enfreindre ou non : choix de la direction.

**Code tiers.** Rien à reprendre : tout s'écrit à partir des idées. Au cas où : [24] coques en `MultiMesh`, MIT annoncée sur la page, maillage fixe ; [25] squiggles-fur, MIT affichée sur GitHub (fichier LICENSE non lu ; une fiche de l'Asset Library annoncerait AGPL [R] : à écarter tant que non levé). ShellFurGodot (MIT [R]) vise Godot 3.5.

## 9. Sources

Lues : [M1] https://en.wikipedia.org/wiki/Horn_(anatomy) · [M2] https://en.wikipedia.org/wiki/Antler · [M3] https://en.wikipedia.org/wiki/Red_deer (partielle) · [M4] https://en.wikipedia.org/wiki/Bighorn_sheep (partielle) · [M5] https://en.wikipedia.org/wiki/Giraffe (partielle) · [M6] https://en.wikipedia.org/wiki/Tusk · [M7] https://en.wikipedia.org/wiki/North_American_porcupine · [M9] https://en.wikipedia.org/wiki/Scale_(anatomy) et /wiki/Hoof · [M10] https://pmc.ncbi.nlm.nih.gov/articles/PMC8008625/ (Evans et coll. 2021) · [M11] https://en.wikipedia.org/wiki/Ibex · [M12] https://en.wikipedia.org/wiki/Fennec_fox · [M13] https://en.wikipedia.org/wiki/African_bush_elephant · [M15] https://en.wikipedia.org/wiki/Rhinarium · [M16] https://en.wikipedia.org/wiki/Whiskers · [M17] https://en.wikipedia.org/wiki/Fur · [M19] https://en.wikipedia.org/wiki/Lion · [M20] https://en.wikipedia.org/wiki/Hair_whorl_(horse) · [M22] https://en.wikipedia.org/wiki/Hoof · [24] https://godotshaders.com/shader/multimesh-shell-texturing-fur/ · [25] https://github.com/QueenOfSquiggles/squiggles-fur
Résultats de recherche seulement : [R8] https://www.nationalzoo.si.edu/node/6871 , https://wildlifepark.novascotia.ca/node/1144 · [R14] https://www.wikiwand.com/en/articles/Allen's_rule · [R18] recherche « reindeer guard hair » (https://septentrio.uit.no/index.php/rangifer/article/download/1532/1438/5780 parmi les résultats ; page d'origine du chiffre non établie) · [R21] https://www.nature.com/articles/s41467-018-06257-3 · [23] https://people.csail.mit.edu/ericchan/bib/pdf/p227-lengyel.pdf

Photos **à regarder** (noms relevés sur les pages ci-dessus, adresses reconstruites, **aucune ouverte ni regardée**, licences non vérifiées) : https://commons.wikimedia.org/wiki/File:Male_impala_profile.jpg · https://commons.wikimedia.org/wiki/File:Red_deer_stag_velvet.jpg · https://commons.wikimedia.org/wiki/File:Moose_Antlers_in_Denali_National_Park.JPG · https://commons.wikimedia.org/wiki/File:Water_buffalo_horn_01.JPG
