# Anatomie aquatique et semi-aquatique : règles codables

**Réponse.** Un animal d'eau crédible tient à quatre choses : un fuseau lisse (longueur/diamètre 4 à 6, plus gros vers 35-45 %) qui finit en **pédoncule étroit**, une queue dont le **plan et la forme** suivent le mode de vie (verticale = poisson, horizontale = mammifère), des nageoires de forme cohérente entre elles, et une peau unique sans bourrelets musculaires, sombre dessus et claire dessous. Aujourd'hui `veil.rs` ne sait faire ni queue horizontale, ni dorsale sans son double ventral, ni choix de forme de nageoire : c'est le premier manque.

**Marques.** [Mp] mesuré, page lue ; [Mr] mesuré, vu seulement dans un résultat de recherche ; [K] connaissance de manuel non revérifiée ; [E] mon estimation. **Aucune photo n'a été regardée** (je ne peux pas afficher d'image sans la télécharger) : aucun chiffre « lu sur photo ».
L = longueur du museau à la base de la caudale ; H = hauteur max ; W = largeur max.

## 1. Cinq formes de corps

| Forme | L/H | H/W (section) | plus gros à (% de L) | pédoncule (% de H, hauteur) | nage, vie |
|---|---|---|---|---|---|
| Fuselé (thon, maquereau, dauphin) | 4 à 6 | 1,0 à 1,4 | 35-45 | 12-25 (thon 10-15) | croisière, chasse au large |
| Comprimé (perche, brème, poisson de récif) | 2 à 3 | 2,5 à 5 | 35-45 | 30-45 | manœuvre, herbiers, récif |
| Aplati (raie, poisson-chat de fond, baudroie) | L/W 1 à 4 | 0,3 à 0,7 | 25-40 | 10-20 | posé au fond |
| Serpentiforme (anguille, murène) | 12 à 25 | 1 devant, 2 à 3 derrière | presque constant 15-60 | pas de pédoncule | onde, crevasses, vase |
| Globuleux (poisson-coffre, lompe, baudroie abyssale) | 1,3 à 2 | 0,8 à 1,2 | 30-50 | 20-30 | lent, affût, défense |

Chiffres du tableau : [E], sauf ce qui suit.
- Finesse optimale à volume donné : 4,5 [Mr, [von Mises via Fish](https://www.wcupa.edu/sciences-mathematics/biology/fFish/documents/1991MRDolphin%20swimming.pdf)]. Scombridés : 4,5 (thon) à 8,4 (wahoo) [Mr, [thèse WMU](https://scholarworks.wmich.edu/cgi/viewcontent.cgi?article=4221&context=honors_theses)]. Dauphins et baleines : 3,3 à 8 [Mr, [revue](https://www.academia.edu/76051836/Review_of_Dolphin_Hydrodynamics_and_Swimming_Performance)].
- **Le 4,5 n'est pas un optimum universel (corrigé le 31/12/2026).** Chez des poissons de récif, la meilleure vitesse soutenue tombe vers 2,8 pour les nageurs de la queue et 6,2 (modèle) pour les nageurs aux pectorales ([PMC3799785](https://pmc.ncbi.nlm.nih.gov/articles/PMC3799785), lu en partie par l'éclaireur). Tirer 2,5 à 6 pour les actifs, et donner deux ou trois silhouettes à chaque niche.
- Épaisseur max des dauphins : 34 à 45 % de L depuis le bec [Mr, même revue].
- La section se règle en une ligne : profil fuselé `r(x)` avec max à x=0,4, avant en ellipse (nez arrondi), arrière en courbe **concave** vers le pédoncule [E]. Jamais un cône droit.
- Pédoncule rapide : plus **large que haut** chez le thon (carènes latérales, plaques) [Mp pour la carène, [Fish fin](https://en.wikipedia.org/wiki/Fish_fin)] ; chez les cétacés au contraire très **haut et étroit** (W/H 0,3-0,5) [E].

## 2. Nageoires (poissons)

| Nageoire | n | attache (% de L) | hauteur ou longueur (% de L) | notes |
|---|---|---|---|---|
| Dorsale | 1 à 3 | début 30-50 ; 2e à 60-75 | haut 8-15 ; base 10-60 | épines devant, rayons mous derrière [Mp] |
| Anale | 0-1 | 60-75, sous la 2e dorsale | un peu moins que la dorsale | jamais devant l'anus |
| Caudale | 1 | bout du pédoncule | haut 18-30 | voir tableau suivant |
| Pectorales (paire) | 2 | 22-30, derrière l'opercule, à mi-hauteur (fond : bas ; récif : haut) | 12-25 (thon long en faux ; poisson volant 60) | freinent, virent |
| Pelviennes (paire) | 2 | ventre : 45-55 (truite, carpe) ; sous les pectorales : 28-35 (perche) ; en avant : gorge (morue) [Mp pour les places] | 8-14 | soudées en ventouse chez le gobie [Mp] |
| Adipeuse | 0-1 | 75-85 | 3-5 | truite, saumon, silures ; petite bosse sans rayons |
| Pinnules | 0 ou 5-10 par bord | 70-95, dessus et dessous | 1-2 | thon, maquereau [Mp] |

Places et tailles : [E] sauf mention. Règle d'ordre : épineux toujours en **avant** des mous [Mp]. Truite = rayons mous, ventrales en arrière, adipeuse ; perche = épines, ventrales avancées, deux dorsales. Ne pas mélanger.

**Queue.** Élancement A = hauteur² / surface.

| Forme | A | profil (bord arrière) | dit |
|---|---|---|---|
| Effilée / continue (anguille) | <1 | dorsale + caudale + anale en un seul ruban | onde, fond, crevasses |
| Arrondie | 1-2 | convexe | accélère et vire, lent (affût, fond) |
| Tronquée | 2-3 | droit | polyvalent |
| Émarginée | 2,5-3,5 | creux 10-20 % | polyvalent actif |
| Fourchue | 3-5 | creux 40-60 % | nageur soutenu, banc |
| Croissant | 5-9 | lobes minces en faux, centre presque nul | grand rapide du large |
| Hétérocerque (requin, esturgeon) | 2-5 | lobe haut 1,3 à 3 fois le bas, l'axe monte dedans [Mp] | corps plus lourd que l'eau |

Valeurs A par forme : [E]. Bornes mesurées : un démersal à 1,22, une thonine à 9,51, les thons 6 à 9, les scombridés 4 à 9 [Mr, résultats de recherche, source primaire non identifiée ; voir [figure](https://www.researchgate.net/figure/Caudal-fin-shapes-and-aspect-ratios-ranging-from-low-in-the-mackerels-to-high-in-the_fig2_241069769)]. Formes existantes : [Mp](https://en.wikipedia.org/wiki/Fish_fin).

## 3. Mammalogie d'eau

| Animal | corps | queue | membres | tête |
|---|---|---|---|---|
| Cétacé (dauphin) | fuseau lisse, cou invisible, aucun poil | **palette horizontale** échancrée, envergure 27-38 % de L [Mr] ; A 2,0 à 6,2 [Mr] ; flèche 27-35° [Mp] | avant en palette rigide (10-18 % de L [E] ; baleine à bosse ~33 % [Mr]) ; **aucun arrière** | évent sur le dessus ; œil petit, latéral, près de la commissure [K] ; dorsale charnue sans rayons à 45-55 % [E] |
| Baleine | très grand, tête 25-35 % de L [E] | large, ~35 % de L [Mr] | longues ou courtes | plis de gorge, fanons |
| Phoque | torpille grasse, L/H 4-5 [E] | moignon | avant court, griffu ; arrière dirigé **en arrière**, se godille de côté, ne passe pas sous le corps [Mr] | pas d'oreille externe, grands yeux, moustaches |
| Otarie | plus svelte, cou mobile et net | moignon | avant en aile longue ~25 % de L [Mr] ; arrière se **ramène sous le corps** à terre [Mr] | petit pavillon d'oreille |
| Lamantin / dugong | tonneau mou, L/H 3,5-4,5 [E] ; 2,5-4 m [Mp] | **spatule** ronde (lamantin) / croissant horizontal (dugong) [Mp] | palettes (dugong ~15 % de L [Mp]), ongles chez le lamantin [Mp] ; aucun arrière | museau épais tourné vers le bas, lèvre fendue, vibrisses, peau épaisse presque nue [Mp] |
| Loutre | 60-90 cm, très allongé, L/H 4-5 | 36-47 cm, conique, très épaisse à la base [Mr] | courts, **doigts palmés** [Mr] | crâne plat ; yeux, oreilles, narines alignés en haut [Mr, [KFBG](https://www.kfbg.org/en/fauna-conservation/forgotten-but-not-gone-lantau-otter-conservation-project/eurasian-otter-basic-biology)] |
| Castor | trapu, L/H 2,5 [E] | plate horizontale écailleuse ~30 × 18 × 4 cm [Mr, [HWW](https://www.hww.ca/wildlife/mammals/beaver/)] | arrière grand et palmé, avant petits et préhensiles [K] | narines et oreilles se ferment, paupière transparente [Mr] |
| Hippopotame | tonneau, 2,9-5 m, garrot 1,3-1,65 m [Mp] | 35-56 cm, petite [Mp] | piliers courts, doigts palmés [Mp] ; marche au fond plus qu'il ne nage [Mp] | yeux, oreilles, narines **sur le dessus** ; peau ~6 cm presque nue, dos gris violacé, dessous et contour des yeux rosés [Mp, [Hippo](https://en.wikipedia.org/wiki/Hippopotamus)] |

**Membre en palette** : humérus et avant-bras **courts et soudés dans le corps** (la palette sort près de l'aisselle, sans coude visible), main longue, phalanges plus nombreuses chez les cétacés [Mp, [Flipper](https://en.wikipedia.org/wiki/Flipper_(anatomy))]. Départ codable [E] : bras/avant-bras/main = 20/25/55 (cétacé), 25/30/45 (otarie) ; épaisseur 12-20 % de la corde, bord d'attaque rond, bord de fuite fin, aucun doigt visible. Sirène : [Sirenia](https://en.wikipedia.org/wiki/Sirenia) [Mp].
**Graisse** : couche continue qui efface taille, garrot, genoux et côtes ; muscles `around/front/back` ≈ 0 sur le tronc d'un animal gras [E]. La loutre et l'otarie gardent une taille et un cou ; le cétacé n'en a aucun.

## 4. Autres silhouettes à offrir (chiffres [E], faits [K])

- **Requin** : museau avancé, bouche **dessous**, 5 à 7 fentes branchiales verticales, pas d'opercule, pectorales en aile rigides, dorsale triangulaire, queue hétérocerque. Fond : pectorales courtes et rondes ; large : longues et étroites [Mp, [Sternes et Higham 2022](https://biomechanics.ucr.edu/Sternes%20and%20Higham%202022.pdf), lue en partie].
- **Raie** : disque W 1 à 1,6 × sa longueur, pectorales soudées à la tête, yeux et évents dessus, bouche et branchies dessous, queue en fouet (dard possible).
- **Crocodilien** : crâne plat long, yeux, oreilles, narines en trois bosses du même plan ; queue 50 % du total, **comprimée en hauteur**, double crête qui fusionne en une ; pattes arrière palmées ; plaques dorsales.
- **Amphibien** (triton, salamandre) : peau humide, queue à voile dorsale et ventrale, 4 pattes courtes écartées, larve à branchies externes en panaches.
- **Tortue** : carapace bombée (terre) ou basse en goutte (mer), avant en longues ailes (humérus **allongé** [Mp]), bec sans dents.
- **Céphalopode** : manteau en fuseau ou sac, 8 bras (+2 tentacules), siphon, nageoires en losange ou frange, gros œil, pupille non ronde. Plan de corps à part.
- **Crustacé** : segments en plaques, pinces, antennes, éventail caudal, yeux pédonculés. Plan à part.
- **Oiseau plongeur** : pattes très en arrière, palmées ; manchot : ailerons rigides.

## 5. Têtes, bouches, sens

| Bouche | forme codable | régime, lieu |
|---|---|---|
| Terminale | au bout du museau | proie devant, pleine eau |
| Supère (vers le haut) | mâchoire du bas dépasse | insectes, surface |
| Infère / ventrale | sous le museau | fond (avec barbillons), requin |
| Aspiration | petite, ronde, protractile, lèvres ; gorge qui gonfle | proie entière, sans grandes dents |
| Morsure | longue fente jusque sous l'œil, dents coniques en arrière (brochet : museau en spatule) | chasse |
| Filtration | énorme ouverture, pas de dents, branchiospines ou fanons | plancton ; très grands corps |
| Bec | plaques soudées | corail, coquilles, méduses |

Positions supère, infère, terminale : [Mr] ; le reste [K]. Poisson osseux : **une** fente d'opercule courbe de chaque côté, à 22-28 % de L, devant la pectorale ; bord libre en arrière [E]. Ligne latérale : une ligne de pores de l'opercule au pédoncule [Mp pour les pores, [Fish scale](https://en.wikipedia.org/wiki/Fish_scale)]. Barbillons : 1 à 4 paires autour de la bouche, seulement fond, eau trouble ou nuit [K]. Œil (diamètre / tête) [E] : clair et chasse à vue 20-30 % ; trouble, fond, barbillons 5-12 % ; nuit ou profondeur 30-45 %. Latéral en pleine eau, dessus au fond, sans paupière chez le poisson.

## 6. Peaux

| Peau | qui | rendu (`skin.gdshader` a déjà écaille, recouvrement, humidité, reflet) |
|---|---|---|
| Cycloïde / cténoïde | truite, carpe / perche | recouvrement **vers la queue** [Mp] ; diamètre 1-3 % de L, plus petit sur tête et pédoncule, tête nue [E] ; 40 à 130 le long du flanc [E] |
| Ganoïde | esturgeon, lépisostée | losanges épais, joints, sans recouvrement [Mp] ; esturgeon : 5 rangs de boucliers [K] |
| Denticules | requin, raie | invisible à l'œil : mat, grain fin, aucune écaille lisible [E] |
| Nue à mucus | anguille, silure, baudroie, amphibien [Mp pour anguilles, silures] | lisse, très brillant, marbré |
| Cétacé, dauphin | | lisse, satiné comme du caoutchouc, aucune écaille ni pore, cicatrices claires [E] |
| Poil mouillé | loutre, castor, otarie | mèches en pointes, sombre, brillant par plages |

**Robe** [E, principe K] : contre-ombrage (dos 0,15-0,3 de clarté, ventre 0,7-0,9, fondu au tiers bas) chez presque tous les nageurs de pleine eau ; l'inverse sonne faux. Flanc argenté (miroir) réservé à la pleine eau claire. **Barres verticales** : herbiers, roseaux (perche, brochet en marbrures) ; **bandes longitudinales** : bancs ; taches et marbrures : fond ; couleurs vives : récif tropical seulement ; uniforme sombre : profondeur, vase. Reflet argenté par cristaux de guanine [Mr, [Humboldt](https://www.nature.com/articles/s41598-025-15570-z.pdf)]. Nageoires : translucides, rayons visibles, teintées près de la base.

## 7. De la terre à l'eau : un curseur `aqua` de 0 à 1

Trame : quadrupède, puis nage aux pattes arrière, puis queue (Rodhocetus puis Dorudon, deux phases distinctes) [Mp, [Gingerich](https://lsa.umich.edu/content/dam/paleontology-assets/paleontology-documents/1560305Gingerich.pdf)], [Mr, [Gingerich 2003](https://bioone.org/journals/paleobiology/volume-29/issue-3/0094-8373_2003_029_0429_LTIEWE_2.0.CO_2/Land-to-sea-transition-in-early-whales--evolution-of/10.1666/0094-8373(2003)029%3C0429:LTIEWE%3E2.0.CO;2.short)]. Seuils et valeurs : [E].

| `aqua` | stade (repère) | ce qui change |
|---|---|---|
| 0 | terrestre | |
| 0,2 | patauge (vison) | palmure partielle, poil dense |
| 0,4 | rame (loutre, castor) | pattes -25 %, pieds arrière grands et palmés, corps allongé +20 %, queue épaisse à la base, yeux et narines montent |
| 0,6 | propulseur arrière (stade Rodhocetus) | cuisse noyée dans le corps, pied arrière très long, avant petit, cou -40 % |
| 0,8 | amphibie lourd (otarie **ou** phoque : deux branches, avant-ailes ou arrière-godille) | coudes et genoux internes, graisse, oreilles réduites |
| 1,0 | pleinement aquatique (cétacé) | arrière disparu, palette caudale, dorsale charnue, narines sur le sommet, poil nul |

Interpolation continue des longueurs ; la **palette caudale n'apparaît qu'au-dessus de 0,7** et grandit à mesure que les pattes arrière raccourcissent [E] : jamais les deux grandes à la fois. Transitions rame vers portance : [Fish 1996](https://health-sciences.wcupa.edu/sciences-mathematics/biology/fFish/documents/1996AZ-Transitions.pdf) (lien mort à ma lecture, déjà cité dans `biomecanique.md`).

## 8. Ce qui va ensemble (à imposer au tirage et à avertir dans l'éditeur)

1. Queue en croissant implique : fuseau, pédoncule étroit, pectorales en faux, petites écailles ou peau lisse, grande taille, pleine eau.
2. Queue arrondie implique : corps trapu ou comprimé, nageoires rondes, fond ou herbier.
3. Serpentiforme implique : nageoires paires minuscules ou nulles, nageoire impaire continue, pas de caudale fourchue.
4. Aplati implique : yeux dessus, ventre clair et plat, dos mimétique.
5. Barbillons impliquent : bouche infère, petits yeux, peau nue ou petite écaille.
6. Filtreur implique : très grand, lent, sans dents.
7. Ondulation **verticale** et palette **horizontale** = mammifère ; latérale et lame verticale = poisson, crocodile, triton. Jamais l'inverse.
8. Poumons (narines, évent) et branchies (opercule) ne vont ensemble que chez l'amphibien.
9. Poil et écailles de poisson ensemble : non. Plaques de castor limitées à la queue.
10. Dorsale charnue (cétacé) : jamais de rayons ; dorsale à rayons : jamais sur un mammifère.

## 9. Ce que le code sait faire, ce qui manque

Existe : `Section{width,height,ridge,belly}` à chaque bout d'une forme, `swell`, `bend`, 3 `Muscle` ; `VeilKind::{Fin,Web}`, `OrganKind::Gills`, pièces `Mouth`, `Eye` (`Nostril`, `Ear` réservées, sans effet) ; dans `anatomy.rs`, rôles dont `Feeler` (barbillon) ; dans `skin.gdshader`, écailles, `plate_tilt`, `wetness`, `sheen`.

| Besoin | État lu | Manque |
|---|---|---|
| Fuselé, comprimé, aplati | `width/height` suffisent (comprimé 0,45/1,5 ; aplati 1,5/0,45 [E]) | un profil `r(x)` imposé sur la chaîne d'axe, à max à 40 % |
| Dorsale seule, anale seule | `strip` sur un os d'axe tire **toujours** `up` et `down` symétriques (`veil.rs` l.252-286) | largeur haute et basse séparées |
| Palette horizontale | nageoire d'axe toujours dressée (l.253) | orientation horizontale |
| Formes de caudale | un seul profil : bande à deux bords droits, fendue au dernier os (`lobe` 0,8, `middle` 0) | forme : arrondie, tronquée, émarginée, fourchue, croissant ; rapport lobe haut/bas |
| Dorsale au milieu d'un os, épines, pinnules, adipeuse | largeur linéaire début/fin seulement | pièce « nageoire » posée : place, base, hauteur, flèche, forme, nb d'épines |
| Flipper épais, dorsale charnue | voile d'une seule épaisseur | les faire dans le **champ** (forme très comprimée), pas en voile |
| Opercule, fentes, évent, ligne latérale | rien dans les pièces | pièces ou masques de peau |
| Position de bouche | `Mouth` : angle 0 ou 128 seulement | supère/infère = avancée d'une mâchoire sur l'autre |
| Carènes latérales | `ridge` sur le dessus seul | crête latérale |

## 10. Pièces et formes à offrir dans l'éditeur

- **Corps** : fuselé, comprimé, aplati, serpentin, globuleux, tonneau gras, disque de raie.
- **Queue** : ruban, ronde, droite, creuse, fourchue, croissant, hétérocerque, palette dauphin, spatule lamantin, plate castor, fouet, lame de triton/crocodile.
- **Nageoires** : dorsale (voile, triangle, faux, épineuse, longue), anale, adipeuse, pinnules, pectorale (ronde, faux, aile, plaque de raie), pelvienne, ventouse.
- **Membres** : patte palmée, palette de cétacé, aileron d'otarie, godille de phoque, aile de tortue.
- **Tête** : museau (pointu, rond, spatule, bec, fouisseur), les 7 bouches, opercule, fentes de requin, branchies en panache, évent, barbillons, moustaches, yeux (dessus, latéraux, grands, réduits).
- **Peau** : 6 lignes du tableau 6 ; motifs : uni, contre-ombré, argenté, barres, bandes, taches, marbrures.

## 11. Les dix défauts qui font « faux »

| Défaut | Correction |
|---|---|
| 1. Corps en saucisse ou en chapelet de boules | un seul profil continu nez-pédoncule, `Blend` large, `swell` nul |
| 2. Pas de pédoncule : la queue sort en cône épais ou en épingle | rétrécir à 10-25 % de H puis évaser dans la nageoire |
| 3. Nageoires collées comme des cartons | base épaisse fondue dans la peau, épaisseur qui diminue, rayons, bord fin translucide |
| 4. Muscles et articulations de quadrupède sur un nageur | muscles à 0, coude et genou noyés |
| 5. Queue dans le mauvais plan | règle 8.7 |
| 6. Dorsale et ventrale en miroir parfait | tailles, places et formes distinctes |
| 7. Tête soudée en boule avec un cou pincé | tête = début du fuseau, sans étranglement, opercule pour la marquer |
| 8. Yeux globuleux de face, avec paupières, sur un poisson | latéraux, affleurants, iris large, sans paupière |
| 9. Écailles géantes, de même taille partout, ou mat sec | gradient de taille, tête nue, mucus |
| 10. Une seule couleur, ou ventre sombre | contre-ombrage, puis un seul motif lié au milieu |

Animation (hors champ, pour mémoire) : amplitude de queue 0,15-0,25 L [Mr] ; Strouhal dans `biomecanique.md` §5.

## Photos à regarder (trouvées, **non regardées**)

- Dauphin : https://commons.wikimedia.org/wiki/File:Tursiops_truncatus_01.jpg ; https://commons.wikimedia.org/wiki/File:Anim1069_-_Flickr_-_NOAA_Photo_Library.jpg
- Planches et photos des pages lues : https://en.wikipedia.org/wiki/Fish_fin , https://en.wikipedia.org/wiki/Sirenia , https://en.wikipedia.org/wiki/Hippopotamus
- Loutre, otarie, thon, brochet, castor : à chercher sur Commons (non fait).

## Non vérifié

Toutes les proportions de nageoires de poissons, les A par forme, la table des formes de corps, les membres en palette, les stades `aqua`. Aucune mesure d'épaisseur de pédoncule trouvée. Liens morts ou illisibles : deux PDF de F. Fish (fluke, ornithorynque), Woodward 2006 (certificat).

## Ce que je ferais à la place de la direction

D'abord le couple « profil fuselé + nageoire paramétrée (orientation, haut/bas séparés, 6 formes) », puis peau et robe, puis le curseur terre-eau. Piège : ajouter des pièces sur le corps de quadrupède actuel, ce qui donne un chien à nageoires.
