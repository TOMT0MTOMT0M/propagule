# Bornes des vertébrés : pattes, os, cou, ailes, masses

Ce que le contrôle d'anatomie des bêtes sauvages (`crates/creature_mesh/src/fauna/anatomy.rs`, spec 045, règle 6) prend au monde réel. Extrait d'une recherche du 31/12/2026.

**Marques.** [M] mesuré, texte ou tableau lu. [R] vu dans un résumé. [K] calculé par nous sur des données [M]. [E] estimation de paléontologue. [J] jugement : aucune source, un choix à nous. M : masse en kg.

## Ce que le code borne

| Borne | Valeur | D'où elle vient |
|---|---|---|
| Écart au bâti : patte, tronc, cuisse, patte sur tronc | 0,75 à 1,33 | [J] |
| Patte arrière, J = (fémur + tibia + métatarse, en cm) / M^(1/3) | 8 à 22 | [K sur S1] extrêmes de 49 espèces : rhinocéros 8, renne 22 |
| La même au-delà d'une tonne | 13 au plus, sauf `sloper` (girafe : 15,6 [K sur S1]) | [J], peu d'espèces de cette masse |
| La même chez un fouisseur ou un cuirassé | 7 au moins | [J] ; blaireau et mouffette : 11 [K sur S1] |
| La même chez `otter`, `tatou`, `wallower` ; chez `tortoise` | 5 au moins ; aucune | [J] |
| Avant-bras sur humérus, à quatre pattes | 0,55 à 1,35, et 0,75 à 1,33 fois celui du bâti | extrêmes lus de 0,63 (pangolin) à 1,17 (hyène, dik-dik) [M, S10 à S12] ; jeu de 15 % [J] |
| Os du fémur, diamètre sur longueur | 0,07 au moins | [K sur S2] moyenne de 0,086 à 0,097 ; marge d'un cinquième [J] |
| Cou sur patte, à terre | 1,5 au plus | [J] |
| Charge de la nuque, (tête % × cou/tronc) + (cou % × cou/tronc ÷ 2) | 8 au plus | [J] le double d'un cheval, environ 4 (tête 4,4 %, cou 5,1 % du corps [R, S3]) |
| Envergure | 0,67 à 1,49 fois 1,12·M^0,35 m | [K sur S4] 130 oiseaux ; deux écarts types |
| Charge alaire | 245 N/m² au plus | [R, S5] repère publié, 25 kg/m² ; le plus chargé des 130 oiseaux : 209 [M, S4] |
| Allongement d'aile | 3 à 15 | [M, S6] |
| Oiseau volant | 20 kg au plus | [M, S6] plage mesurée jusqu'à 15 kg ; outarde kori jusqu'à 19 (`biomecanique.md`) |
| Fouisseur | 80 kg au plus | [R, S7] oryctérope, 60 à 80 kg, le plus gros vivant |
| Pattes écartées | 100 kg au plus, ventre à une demi-épaisseur de tronc au plus | [J] |
| Bipède | 160 kg au plus, sauf `strider` | [R] grande autruche, environ 150 kg |

J ne vaut que pour quatre pattes dressées. Un bipède, un oiseau et une bête aux pattes écartées n'ont **aucune** borne de longueur de patte pour leur masse : seule la fidélité à leur bâti les tient.

## Repères de J et du pied

MT/F : métatarse seul sur fémur [M, S1]. Notre os du pied compte le tarse en plus : ajouter environ 0,2.

| Groupe | J | MT/F |
|---|---|---|
| Cerfs, renne, élan | 14,5 à 22 | 0,93 à 1,00 |
| Gazelles, antilopes légères | 17 à 20 | 0,78 à 1,14 |
| Chevaux | 12,4 à 13,6 | 0,78 à 0,87 |
| Buffle, bison, éland | 10 à 12,6 | 0,57 à 0,81 |
| Tapir / rhinocéros | 11,8 / 8 à 8,7 | 0,31 / 0,33 à 0,36 |
| Canidés | 17 à 20 | 0,40 à 0,48 |
| Guépard / grands félins | 17 / 13,5 à 14,3 | 0,44 / 0,35 à 0,40 |
| Hyène rayée / tachetée | 18 / 14 | 0,31 / 0,37 |
| Ours, raton, coati | 13 à 14,7 | 0,20 à 0,29 |
| Girafe | 15,6 | 1,42 |

Tapir, tarse compris : 0,31 + 0,2 = 0,51. C'est le pied de `rooter`.

## Les deux os longs de chaque patte

Comparaison de nos gabarits à des os mesurés (éclaireur, 01/01/2027). Les tables des sources n'ont pas été copiées : seulement les rapports lus.

| Patte | Bâtis | Jambe / fémur | Pied / fémur | Avant-bras / humérus | Réel |
|---|---|---|---|---|---|
| `PAW_FORE` | chien, félin, hyène, mustélidé, `springer` | | | 1,02 (était 2,05) | loup 1,00 à 1,04, hyènes 1,04 à 1,17, panthère 0,84 [M, S10] |
| `HOOF_FORE` | sabots | | | 1,10 (était 1,86) | daguet 0,98, dik-dik 1,16 [M, S12] |
| `DIG_FORE` | ours, blaireau, fouisseurs, `otter`, `tatou` | | | 0,86 (était 1,37) | ours 0,76 à 0,85, wombat 0,89 à 0,93, oryctérope 0,69 à 0,75 [M, S10, S11] |
| `RAPTOR` | `strider` | 1,09 (était 1,56) | 0,50 (était 1,36) | | Deinonychus 1,10 et 0,49, vélociraptor 1,07 et 0,42 [M, S13] |
| `STRIDE` | `loper` | 1,25 (était 1,56) | 0,65 (était 1,36) | | compromis [J] : pangolins 0,81 à 0,87 [M, S11], kangourous marcheurs fossiles plus de 1,20 et plus de 0,40 [R] |
| `NEWT_HIND` | `newt` | 0,59 (était 1,14) | 0,39 | | salamandre tachetée 0,57, *Eryops* 0,62 [M, S14] |

Encore faux, pour le lot L1b : `weasel` et `otter` (pattes deux fois trop courtes), `springer` (avant trop court), jambe de `prowler`, `stalker` et `bruin` (20 à 30 % trop longue), `rooter`, pied de `soarer`.

## Grands prédateurs fossiles

Ils donnent le haut de la plage de `stalker` et de `prowler` : environ le double du plus gros animal (décision 309).

- *Smilodon populator* : 220 à 360 kg, les plus grands au-delà de 400 [E, S8, résumé lu] ; 436 au plus d'après un crâne d'Uruguay [E, S9]. `stalker` : 800 kg.
- *Dinocrocuta gigantea*, de la forme d'une hyène sans en être une vraie : 200 kg, ou 380 dans une estimation plus ancienne [E, S9]. La plus grande hyène vraie, *Pachycrocuta brevirostris* : 110 kg en moyenne, 150 au plus [E, S9]. `prowler` : 400 kg, le double de l'estimation basse.

## Sources

- S1 Garland et Janis 1993 : https://biologyfiles.ucr.edu/people/faculty/Garland/GarlandJanis1993.pdf (figure 1 lue sur le scan)
- S2 Campione et Evans 2012 : https://www.ebi.ac.uk/europepmc/webservices/rest/PMC3403949/fullTextXML (tableau 1)
- S3 Buchner 1997, repris dans https://cob.silverchair.com/bio/article-pdf/11/3/bio058927/2138175/bio058927.pdf
- S4 Alerstam et al. 2007 : https://journals.plos.org/plosbiology/article?id=10.1371/journal.pbio.0050197 (tableau Protocol S1)
- S5 https://en.wikipedia.org/wiki/Wing_loading ; https://www.sciencelearn.org.nz/resources/301-wing-loading
- S6 https://sites.usc.edu/drydenwt/files/2022/06/HJS_BB_09.pdf (tableau 2)
- S7 https://peerj.com/articles/5216
- S8 Christiansen et Harris 2005 : https://data.zhenzhi.com/details/1/879279586 (résumé)
- S9 https://en.wikipedia.org/wiki/Dinocrocuta ; https://en.wikipedia.org/wiki/Pachycrocuta ; https://en.wikipedia.org/wiki/Smilodon ; https://www.app.pan.pl/archive/published/app60/app000172013.pdf
- S10 Law et al. 2025 : https://github.com/chrisjlaw/published_data-Law_etal_2025_IOB (aucune licence affichée : on compare, on ne copie pas)
- S11 Paleobiology Database, mesures : https://paleobiodb.org/data1.2/specs/measurements_doc.html
- S12 Croft et Anderson 2008 : https://palaeo-electronica.org/2008_1/138/appendix.htm
- S13 Persons et Currie 2016 : https://pmc.ncbi.nlm.nih.gov/articles/PMC4728391/ (tableau 1)
- S14 Herbst et al. 2022 : https://pmc.ncbi.nlm.nih.gov/articles/PMC9405718/ (tableau 1)
