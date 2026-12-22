# Le monde physique mesuré (vers l'an 6200)

Données chiffrées pour l'équipe paysage. Les techniques de rendu sont dans `terrain-photorealiste.md` et `paysage.md`.

## Comment lire

| Marque | Sens |
|---|---|
| [L] | page ou document lu directement |
| [R] | chiffre vu dans un extrait ou un résumé de recherche ; source primaire non ouverte |
| [C] | calcul fait ici à partir de chiffres sourcés |
| [NV] | non vérifié : ordre de grandeur connu, aucune source consultée |
| non trouvé | cherché, pas de chiffre fiable |

Les lignes « Paysage » sont des propositions de réglage, pas des mesures. Consultation : 22/12/2026. La plupart des chiffres [R] sont à confirmer avant de servir d'argument ; ils suffisent pour régler un rendu.

---

## 1. Pentes et matières

### 1.1 Angle de repos et tenue du sol

| Grandeur | Valeur ou loi | Plage | Source |
|---|---|---|---|
| Sable sec | 34° | 34 à 35° | [L] Glover 1995, via https://en.wikipedia.org/wiki/Angle_of_repose ; [R] https://www.engineeringtoolbox.com/dumping-angles-d_1531.html |
| Sable humide (cohésion) | 45° | 40 à 45°, parois presque verticales en petit | [L] idem ; [R] https://cushman.host.dartmouth.edu/books/PracticalFM/Chap16.pdf |
| Sable saturé, sous l'eau | 15 à 30° | | [L] Wikipedia, ci-dessus |
| Gravier naturel mêlé de sable (roulé) | 25 à 30° | | [L] idem |
| Gravier concassé (anguleux) | 45° | 40 à 45° | [L] idem |
| Argile humide remaniée | 15° | mottes sèches 25 à 40° | [L] idem |
| Terre | 30 à 45° | | [L] idem |
| Neige | 38° | | [L] Rikkers et Rodriguez 2009, via idem |
| Talus d'éboulis naturel | rupture de profil vers 33 à 34° ; angle courant 35° | profil concave | [R] IRD, https://horizon.documentation.ird.fr/exl-doc/pleins_textes/divers19-08/010048761.pdf |
| Versants à débris | pente modale près de 37° ; au-dessus de 30° la roche affleure de plus en plus | attribution à vérifier | [R] DiBiase et al. 2012, https://www.public.asu.edu/~aheimsat/publications/DiBiase%20et%20al%20ESPL%2012.pdf |
| Roche nue (Sierra Nevada) | pente locale > 42° | résumé de congrès | [R] https://ui.adsabs.harvard.edu/abs/2021AGUFMEP55A1062J |
| Pente limite de la végétation (milieu semi-aride) | nord 63°, est 50°, ouest 46°, sud 41° | dépend du climat | [R] Bochet et al. 2009, https://www.uv.es/patricio/docs/ESPL_Bochet_et_al_2009.pdf |

Il n'y a pas de seuil net entre sol et roche : la roche apparaît par taches de plus en plus nombreuses [R] (https://par.nsf.gov/servlets/purl/10133074).

**Paysage** : mélange terre → roche par rampe, pas par coupure : début vers 30°, moitié vers 38°, roche dominante au-delà de 45°. Ajouter un bruit, et 5 à 10° de tolérance en plus sur les faces nord. Aucun tas de matière meuble plus raide que son angle de repos, sauf berge argileuse ou sable humide.

### 1.2 Tailles de grains (Udden-Wentworth)

| Classe | Diamètre | Source |
|---|---|---|
| Bloc | > 256 mm | [L] https://en.wikipedia.org/wiki/Grain_size ; Wentworth 1922, https://zenodo.org/record/1431467/files/article.pdf |
| Galet (cobble) | 64 à 256 mm | idem |
| Caillou (pebble) | 4 à 64 mm | idem |
| Granule | 2 à 4 mm | idem |
| Sable | 0,063 à 2 mm | idem |
| Limon | 0,004 à 0,063 mm | idem |
| Argile | < 0,004 mm | idem |

### 1.3 Tri le long de la rivière

| Grandeur | Valeur ou loi | Plage | Source |
|---|---|---|---|
| Affinement vers l'aval (Sternberg 1875) | D(x) = D0 · exp(−a·x) | a dépend du bassin ; les affluents cassent la loi | [R] Holušová et Galia 2020, https://www.cupress.cuni.cz/data/clanek/8465/Geogr_55_2_0229.pdf |
| Vitesse pour arracher du sable de 0,2 à 1 mm | 20 à 30 cm/s (le plus facile à éroder) | courbe de Hjulström, approximative | [R] https://en.wikipedia.org/wiki/Hjulstr%C3%B6m_curve |
| Vitesse pour arracher un gravier de 10 mm | environ 105 cm/s | | [R] https://opentextbc.ca/physicalgeology2ed/chapter/13-3-stream-erosion-and-deposition/ |
| Limon 0,01 mm | environ 60 cm/s pour l'arracher (cohésion), 0,1 cm/s suffit à le garder en suspension | | [R] idem |
| Arrondi des galets | d'abord les arêtes s'émoussent sans grande perte de taille, puis le galet rond rapetisse | distance en km : non trouvé | [R] Domokos et al. 2014, https://arxiv.org/abs/1311.6574v2 |
| Banc de méandre (coupe verticale) | gravier à la base, sable fin au sommet | | [L] https://en.wikipedia.org/wiki/Meander |

**Paysage** : la taille médiane décroît avec la distance à la source. Localement, piloter la classe par la vitesse du courant : extérieur du coude et radier = galets ; intérieur = gravier puis sable en montant ; bras mort et aval d'un obstacle = limon. Sur un même banc, les plus gros éléments en tête amont et en bas [NV].

---

## 2. Rivière

`w` = largeur à pleins bords (la rivière remplie jusqu'au sommet de ses berges, pas le niveau d'été).

| Grandeur | Valeur ou loi | Plage | Source |
|---|---|---|---|
| Longueur d'onde des méandres | environ 11 w | 10 à 14 w | [L] Leopold et Langbein 1966, via https://en.wikipedia.org/wiki/Meander |
| Loi ajustée | λ = 7,5 · w^1,12 (mètres) | 194 sites | [R] Williams 1986, https://pubs.usgs.gov/publication/70015687 ; équation reprise dans https://www.ars.usda.gov/ARSUserFiles/6112/meanderShapeAndTheDesign.pdf |
| Rayon de courbure | 2 à 3 w | | [R] Leopold et Wolman 1960, https://pubs.usgs.gov/publication/70185557 |
| Ceinture de méandres | 15 à 18 w | | [L] Charlton 2007, via Wikipedia « Meander » |
| Sinuosité d'une rivière « à méandres » | ≥ 1,5 | | [L] Leopold et al. 1957, via idem |
| Espacement des radiers | 5 à 7 w | lits de gravier ou plus grossiers | [L] https://en.wikipedia.org/wiki/Riffle-pool_sequence |
| Rapport largeur / profondeur, lit de gravier sinueux | > 12 | maximum non trouvé | [R] Rosgen 1994, https://docs.ufpr.br/~foliveira/GB101/Textos/Rosgen%20DL%201994%20Classification%20of%20Natural%20Rivers%20-%20Catena%2022.pdf |
| Profondeur, largeur et vitesse selon le débit | lois de puissance ; exposants : non vérifiés | | [R] Leopold et Maddock 1953, https://pubs.usgs.gov/publication/pp252 |
| Crue à pleins bords | revient environ tous les 1,5 an | 1,26 à 1,75 an | [R] https://pubs.usgs.gov/sir/2005/5153 |
| Berge concave (extérieur) | souvent verticale, sapée par le courant hélicoïdal | | [L] Wikipedia « Meander » |
| Berge convexe (intérieur) | banc en pente douce, dépôt | | [L] idem |
| Pente du banc convexe, hauteur de berge | non trouvé | | |
| Hauteurs des crues décennale ou centennale | non trouvé (propres à chaque rivière) | | |

Exemple [C] pour w = 20 m : méandre de 215 m de long (7,5 · 20^1,12), rayon 40 à 60 m, radiers tous les 100 à 140 m, profondeur moyenne à pleins bords au plus 1,7 m, ceinture de 300 à 360 m.

**Paysage** : générer le tracé avec ces rapports plutôt qu'au bruit. Fosse profonde collée à la berge concave, juste en aval du sommet du coude ; radier au point d'inflexion. Trois niveaux lisibles : basses eaux (bancs découverts), pleins bords (limite basse de la végétation ligneuse, bois flotté), crue (laisses de branches et limon sur la prairie). Dans la ceinture de méandres, poser d'anciens bras morts et des bourrelets arqués.

---

## 3. Sol et végétation

### 3.1 Selon l'eau

| Grandeur | Valeur ou loi | Plage | Source |
|---|---|---|---|
| Roseaux (Phragmites), rivières japonaises | moins de 2,5 m au-dessus du niveau ordinaire ; Miscanthus plus haut | propre au site | [R] https://koreascience.kr/article/JAKO202030363136469.pdf |
| Humidité du sol selon la hauteur sur l'eau | décroît en exponentielle | coefficient différent gravier / sable | [R] idem |
| Bande de germination des peupliers riverains | 0,6 à 2 m au-dessus du niveau de fin d'été | mesuré sur peuplier, pas saule | [R] Mahoney et Rood 1998, https://www.waterboards.ca.gov/waterrights/water_issues/programs/bay_delta/docs/cmnt091412/sldmwa/mahoney_and_rood_1998.pdf |
| Profondeur d'eau maximale des roseaux | non trouvé (usage courant : environ 1 m) | [NV] | |
| Largeurs des bandes roselière / prairie / fourré / forêt | non trouvé | elles suivent la hauteur sur l'eau, pas la distance | |

**Paysage** : calculer la zonation à partir de la hauteur au-dessus des basses eaux, pas de la distance horizontale. Réglage de départ [NV] : roselière de −0,5 à +0,5 m ; prairie humide 0,3 à 1 m ; fourré de saules 0,6 à 2 m ; forêt au-dessus de 2 m. Bords dentelés, jamais de bandes parallèles.

### 3.2 Altitude et exposition

| Grandeur | Valeur ou loi | Plage | Source |
|---|---|---|---|
| Limite des arbres : température moyenne de saison | 6,4 °C (air), saison d'au moins 94 jours | sol 6,7 ± 0,8 °C | [R] Paulsen et Körner 2014, https://doc.rero.ch/record/324784?ln=fr ; Körner et Paulsen 2004 |
| Limite en Suisse centrale | nord environ 2 100 m, sud environ 2 200 m | l'effet d'exposition est contesté | [R] https://bioone.org/journals/Arctic-Antarctic-and-Alpine-Research/volume-40/issue-4/1523-0430(07-060)[TREML]2.0.CO;2/The-Effect-of-Exposure-on-Alpine-Treeline-Position--a/10.1657/1523-0430(07-060)[TREML]2.0.CO;2.full |
| Gradient de température | 6,5 °C par 1 000 m | atmosphère standard | [NV] |

**Paysage** : limite des arbres diffuse sur 100 à 200 m [NV], arbres rabougris puis isolés, plus haute de 100 m au sud. Climat de l'an 6200 inconnu : garder l'altitude en réglage.

### 3.3 Mousse, lichen, litière

| Grandeur | Valeur ou loi | Plage | Source |
|---|---|---|---|
| Mousse sur roche | dépend de l'humidité, de la roche, de l'altitude et de l'âge de la surface ; faces nord plus humides | pourcentage de couverture par exposition : non trouvé | [R] https://www.mdpi.com/2071-1050/15/3/1990 |
| Croissance d'un lichen (Rhizocarpon, diamètre) | 0,67 ± 0,16 mm/an et 0,29 ± 0,12 mm/an (deux sites d'Écosse) | 0,1 à 0,7 mm/an | [R] Bradwell 2010, https://nora.nerc.ac.uk/id/eprint/10285/1/BRADWELL_2010_nora.pdf |
| Lichen, vallée de Saas | environ 0,2 mm/an | | [R] https://nora.nerc.ac.uk/id/eprint/2361/1/BRADWELL_ARMSTRONG_2007_nora.pdf |
| Masse de litière | pin 28 t/ha, chêne 16 t/ha (Chine) | résineux environ 1,7 fois plus | [R] https://doaj.org/article/687486bdbf1f44338415d183aa0e17d4 |
| Retombée annuelle de litière | 0,87 à 0,99 kg/m² (Corée) | | [R] https://www.mdpi.com/1999-4907/16/10/1516 |
| Épaisseur de litière | non trouvé ; 2 à 10 cm comme réglage | [NV] | |
| Types d'humus | mull : litière mince, décomposée en moins de 2 ans ; mor : épaisse, sols acides, froids | | [R] https://hal.archives-ouvertes.fr/hal-00505505/file/Ponge_Delhaye_1995.pdf |

**Paysage** : mousse = humidité × ombre × âge de la surface (aucune sur un bloc fraîchement tombé ou brassé chaque année par la crue). Lichen en disques ronds de quelques cm, qui se rejoignent ; après des siècles, les faces stables sont couvertes. Litière épaisse sous les résineux et dans les creux, nulle sur les bancs balayés.

---

## 4. Neige et glace

### 4.1 Neige

| Grandeur | Valeur ou loi | Plage | Source |
|---|---|---|---|
| Albédo neige fraîche sèche | 0,9 | 0,8 à 0,9 | [R] Cuffey et Paterson 2010, cité dans https://tc.copernicus.org/articles/14/3249/2020/tc-14-3249-2020.pdf ; [L] 0,80 sur https://en.wikipedia.org/wiki/Albedo |
| Albédo neige vieille, mouillée | 0,5 | | [R] idem |
| Albédo glace de glacier | 0,1 (très sale) à 0,6 | | [R] idem |
| Densité neige neuve | moyenne 70 à 110 kg/m³ | 10 à 350 | [R] https://hess.copernicus.org/articles/22/2655/2018/hess-22-2655-2018.pdf |
| Vent | plus de vent, neige plus dense ; plaques à vent très dures | 40 à l'abri contre 400 au vent | [R] https://www.eoas.ubc.ca/courses/atsc113/snow/met_concepts/07-met_concepts/07b-newly-fallen-snow-density/ |
| Névé / glace à bulles / glace pure | 550 à 830 / 830 à 917 / 917 kg/m³ | | [R] Cuffey et Paterson, via https://arxiv.org/html/2509.06224v1 |
| Cupules de fonte (suncups) | jusqu'à plus de 0,9 m de profondeur et 3 m de diamètre (maximums) | courant : 5 à 50 cm [NV] | [R] https://pubs.usgs.gov/of/2004/1216/s/s.html |
| Pénitents | jusqu'à plusieurs mètres | haute montagne sèche et ensoleillée | [R] https://www.nps.gov/mora/learn/nature/glacier-features.htm |
| Persistance : creux, ombre, nord, sous le vent | qualitatif | chiffres : non trouvé | [NV] |

**Paysage** : masque de neige = altitude + exposition + courbure concave + abri du vent, pente < 45° environ. La vieille neige est grise et tachée (albédo 0,4 à 0,6), surtout au bord ; la neige fraîche n'est pas blanc pur uniforme. Cupules sur les névés au soleil ; crêtes dénudées, combes remplies.

### 4.2 Bleu de la glace

Glace pure, sans bulles. L'indice imaginaire k vient de la table de Warren et Brandt 2008 [L] (https://atmos.uw.edu/ice_optical_constants/IOP_2008_ASCIItable.dat) ; absorption ka = 4πk/λ et transmission = exp(−ka·L) [C].

| Longueur d'onde | k | ka (1/m) | Longueur d'absorption 1/ka | Reste après 1 m | Reste après 5 m |
|---|---|---|---|---|---|
| 450 nm | 9,2e-11 | 0,0026 | 390 m | 100 % | 99 % |
| 470 nm | 2,0e-10 | 0,0052 | 190 m | 99 % | 97 % |
| 550 nm | 2,3e-9 | 0,052 | 19 m | 95 % | 77 % |
| 600 nm | 5,7e-9 | 0,12 | 8 m | 89 % | 55 % |
| 650 nm | 1,4e-8 | 0,28 | 3,6 m | 76 % | 25 % |
| 700 nm | 2,9e-8 | 0,52 | 1,9 m | 59 % | 7 % |

L est le trajet de la lumière dans la glace, rallongé par les rebonds : le bleu devient visible dès quelques mètres de trajet (crevasses, grottes, cassures fraîches). Les bulles et les grains de surface rendent la glace blanche.

**Paysage** : absorption volumétrique avec ces coefficients (R ≈ 650, V ≈ 550, B ≈ 470 nm, soit 0,28 / 0,052 / 0,005 par mètre). Surface altérée blanche ou grise ; bleu seulement en profondeur et sur les faces de vêlage récentes.

### 4.3 Front de glacier

| Grandeur | Valeur ou loi | Plage | Source |
|---|---|---|---|
| Falaise d'un front dans un lac | 10 à 38 m au-dessus de l'eau | exemples | [R] https://cambridge.org/core/services/aop-cambridge-core/content/view/S0022143024000340 (attribution à vérifier) |
| Profondeur des crevasses, glacier tempéré | souvent 20 à 30 m au plus | maximum 45 m ; 60 m mesurés | [R] https://en.wikipedia.org/wiki/Crevasse ; https://tc.copernicus.org/articles/14/4121/2020/tc-14-4121-2020.pdf |
| Hauteur des moraines | non trouvé ; 10 à 100 m pour le Petit Âge glaciaire | [NV] | |
| Amincissement depuis le Petit Âge glaciaire (un glacier suisse) | environ 60 m | | [R] https://esurf.copernicus.org/articles/11/203/2023/esurf-11-203-2023.pdf (attribution à vérifier) |

**Paysage** : falaise de 15 à 30 m, faces fraîches bleues et faces anciennes blanches, débris à la base ; moraine en arc, crête aiguë, blocs anguleux non triés ; en avant, plaine de graviers et lac laiteux. Voir `front-glaciaire.md`.

---

## 5. Roche

| Grandeur | Valeur ou loi | Plage | Source |
|---|---|---|---|
| Fracturation par le gel (fenêtre de modèle) | −8 à −3 °C | −9 à −4 °C (calcaire) ; dépend de la roche | [R] https://epub.uni-bayreuth.de/id/eprint/5789/1/2021JF006163.pdf |
| Produit du gel | blocs anguleux, arêtes vives | | [NV] |
| Produit de l'eau | arêtes émoussées en premier, puis galets ronds | | [R] Domokos et al. 2014, voir 1.3 |
| Tri sur un éboulis | les gros blocs finissent souvent en bas | pas systématique : des relevés LiDAR ne le confirment pas partout | [R] https://nhess.copernicus.org/preprints/nhess-2020-322/nhess-2020-322.pdf ; https://en.wikipedia.org/wiki/Scree |
| Taille des blocs en fonction de la distance (loi chiffrée) | non trouvé | | |
| Lichen | 0,1 à 0,7 mm/an (voir 3.3) | | [R] |
| Patine (vernis désertique), recul du calcaire | non trouvé | | |

**Paysage** : une forme de bloc par origine. Paroi et éboulis : anguleux, cassures claires sur les chutes récentes (sans lichen). Rivière : arrondis, sans lichen dans la zone de crue annuelle, ligne de marque à la hauteur de l'eau. Éboulis : graviers en haut, gros blocs au pied et quelques isolés loin devant, avec des exceptions. Profil concave, 37° en haut vers 30° en bas.

---

## 6. Ruines après 4 000 ans

| Matériau / processus | Valeur ou loi | Plage | Source |
|---|---|---|---|
| Béton armé moderne : durée de service | 50 à 100 ans avant désordres ; l'acier gonfle en rouillant et fait éclater le béton | parfois moins | [R] https://theconversation.com/the-problem-with-reinforced-concrete-56078 |
| Carbonatation | profondeur = k·√t ; k ≈ 1 à 3 mm/√an (bon béton), 6 à 8 (poreux) | source faible (glossaire) | [R] https://www.infralens.in/term/carbonation-depth |
| Carbonatation sur 4 000 ans | 60 à 500 mm : au-delà de l'enrobage des armatures | | [C] |
| Béton non armé (romain) | Panthéon intact après près de 1 900 ans, avec entretien | le béton romain diffère du moderne | [R] https://en.wikipedia.org/wiki/Roman_concrete |
| Acier à l'air, rural | 1,3 à 25 µm/an la première année, puis plus lent | urbain 25 à 50, côtier 80 à 200 | [R] ISO 9223, via https://galvanizing.org.uk/corrosion/rates |
| Acier mesuré, monde | 0,5 à 88 µm la première année (hors mer) | 9 à 411 en bord de mer | [L] https://pmc.ncbi.nlm.nih.gov/articles/PMC5553418/ |
| Perte sur 4 000 ans | 5 à 100 mm par face en prolongeant linéairement (majorant) : les tôles et profilés ont disparu, sauf milieu sec ou sans oxygène | | [C] |
| Verre | s'altère vite au début puis beaucoup plus lentement (couche protectrice) ; des verres romains subsistent | vitesse à long terme non trouvée | [R] https://eprints.whiterose.ac.uk/id/eprint/224797 |
| Brique bien cuite | se conserve des millénaires ; mal cuite, se délite à l'eau | chiffre : non trouvé | [R] https://buildingconservation.com/articles/trad-brickwork/trad-brickwork.html |
| Asphalte | non trouvé ; racines entre asphalte et grave, qui le soulèvent | | [R] https://meetingorganizer.copernicus.org/EGU2015/EGU2015-12009.pdf |
| Plastique, demi-vie enterré (extrapolée) | PEBD 4,6 ans ; PEHD 250 ans ; PET, PVC, PS > 2 500 ans | très incertain | [R] Chamas et al. 2020, https://doi.org/10.1021/acssuschemeng.9b06635 ; tableau repris https://pmc.ncbi.nlm.nih.gov/articles/PMC8404760/ |
| Enfouissement par les vers et la poussière | environ 2 mm/an (Darwin) ; 2 à 10 mm/an (reprise en 2016) | prairie anglaise, pas des gravats | [R] Butt et al., https://knowledge.lancashire.ac.uk/id/eprint/11790/1/Butt%20et%20al%20DARWIN%20FLINTS%20Revised%20Text%20for%20CLoK.pdf |
| Formation de sol sur gravats (mm/an) | non trouvé | | |
| Succession après retrait glaciaire (Glacier Bay, 0 à 220 ans) | prêle et épilobe, dryade, saules, aulne, épicéa, pruche | l'ordre varie selon les graines disponibles | [R] https://www.nps.gov/glba/learn/nature/succession.htm ; Fastie 1995 |
| Pripyat après une trentaine d'années | arbres entre les immeubles, chaussées sous terre et mousse, effondrements par l'eau | observations de presse | [R] https://archive.kyivpost.com/ukraine-politics/nature-reclaims-tainted-lands-chornobyl-zone.html |
| Ta Prohm | arbres enracinés dans les joints, pierres disloquées | quelques siècles | [R] https://en.wikipedia.org/wiki/Ta_Prohm |

**Paysage** : à 4 000 ans, plus de tours debout, plus de charpentes ni de voitures, plus de vitres. Restent des tertres végétalisés, des fondations et dalles fracturées, des massifs de béton non armé, des culées, barrages ou ouvrages enterrés, de la pierre de taille, des tessons de brique, de céramique et de verre dans le sol. Les routes se lisent comme des replats, des tranchées et des remblais, pas comme de l'asphalte noir. Sur les ruines : sol mince en haut, épais au pied ; végétation différente du voisinage. Toute structure métallique visible doit être justifiée (abri sec, tourbe, fond de lac).

---

## 7. Zone irradiée

Source principale : rapport AIEA du Forum Tchernobyl, 2006, document lu [L], https://www.who.int/docs/default-source/documents/radiation/environmental-consequences-of-chernobyl-accident.pdf (noté « AIEA » ci-dessous).

| Grandeur | Valeur | Contexte | Source |
|---|---|---|---|
| Forêt rousse : dose aux aiguilles de pin | 80 à 100 Gy (gamma calculé) ; aiguilles mortes rousses en 2 à 3 semaines | à proximité du réacteur, 1986 | [L] AIEA |
| Zones de dégâts aux résineux | mort des pins 4 km² ; sublétal 38 km² ; dégâts moyens 120 km² | | [L] AIEA, tableau 6.3 |
| Seuils pin sylvestre | cytogénétique 0,5 Gy ; croissance et formes > 1 Gy ; reproduction > 2 Gy ; rien de visible < 0,1 Gy | | [L] AIEA |
| Épicéa (plus sensible) | aiguilles et pousses malformées dès 0,7 à 1 Gy | | [L] AIEA |
| Invertébrés de la litière | divisés par 30 en deux mois (3 à 7 km) ; abondance rétablie en 2,5 ans, diversité en 1995 | | [L] AIEA |
| Grands mammifères | hausse marquée (sanglier, chevreuil, cerf, élan, loup, castor) : arrêt de la chasse et de l'agriculture | | [L] AIEA |
| Élan, cerf, sanglier, Biélorussie | abondances comparables à quatre réserves non contaminées | | [R] Deryabina et al. 2015, https://www.nature.com/articles/526166a |
| Controverse | certaines études trouvent des effets à faible dose, d'autres non ; pas de consensus sur le chronique | | [R] https://nora.nerc.ac.uk/id/eprint/524855/1/N524855PP.pdf ; https://pmc.ncbi.nlm.nih.gov/articles/PMC7442794 |
| Fukushima, sangliers (images en 120 jours) | 26 000 en zone évacuée, 13 000 en zone restreinte, 7 000 en zone habitée | l'activité humaine pèse plus que la radiation | [R] Lyons et al. 2020, doi 10.1002/fee.2149, https://srel.uga.edu/study-shows-animal-life-thriving-around-fukushima |
| Fukushima, papillon Zizeeria maha | anomalies 12,4 % chez les adultes capturés, 18,3 % en première génération (2011) | interprétation discutée | [R] Hiyama et al. 2012, https://pmc.ncbi.nlm.nih.gov/articles/PMC3414864 ; débat https://www.biomedcentral.com/1471-2148/13/168 |

**Paysage** : après 4 000 ans, les césium 137 et strontium 90 (demi-vies d'environ 30 ans [NV]) ont disparu ; un site encore actif suppose des éléments à vie longue ou une source fictive, à assumer comme choix de jeu. Réaliste : faune abondante, pas de monstres ni de lueur. Indices discrets : clairière ou changement d'essence, troncs tordus ou fourchus, litière qui s'accumule [NV], rares anomalies de pigment ou de forme.

---

## 8. Lumière et ciel

### 8.1 Albédo

| Surface | Albédo | Source |
|---|---|---|
| Neige fraîche | 0,80 à 0,90 | voir 4.1 |
| Sable de désert | 0,40 | [L] https://en.wikipedia.org/wiki/Albedo |
| Béton neuf | 0,55 | [L] idem |
| Herbe verte | 0,25 | [L] idem |
| Sol nu | 0,17 (sol mouillé plus sombre [NV]) | [L] idem |
| Forêt de feuillus | 0,15 à 0,18 | [L] idem |
| Forêt de résineux | 0,08 à 0,15 | [L] idem |
| Asphalte neuf / usé | 0,04 / 0,12 | [L] idem |
| Roche (granite, calcaire) | non trouvé ; 0,1 à 0,4 | [NV] |
| Eau, vue à 0° / 60° / 75° / 80° / 85° de la verticale | 2 % / 6 % / 21 % / 35 % / 58 % | [C] Fresnel, n = 1,33, eau plane |

### 8.2 Couleur du soleil et du ciel

| Situation | Température de couleur | Source |
|---|---|---|
| Lever et coucher | environ 1 850 K | [L] https://en.wikipedia.org/wiki/Color_temperature |
| Lumière du jour verticale | 5 500 à 6 000 K | [L] idem |
| Soleil hors atmosphère | environ 5 900 K | [R] idem |
| Ciel couvert | 6 500 K | [L] idem |
| Ciel bleu seul | 15 000 à 27 000 K | [L] idem |
| Lumière totale du jour mesurée à Grenade | 3 758 à 34 573 K (2 600 spectres) | [R] Hernández-Andrés et al. 2001, https://opg.optica.org/abstract.cfm?URI=josaa-18-6-1325 |
| Courbe selon la hauteur du soleil | non trouvée | |

### 8.3 Visibilité

| Grandeur | Valeur ou loi | Source |
|---|---|---|
| Koschmieder | V = 3,912 / b (b = extinction en 1/m, contraste 2 %) | [L] https://en.wikipedia.org/wiki/Visibility |
| Air parfaitement pur | environ 296 km ; 240 km observés en Arctique | [L] idem |
| Brouillard / brume humide / brume sèche | < 1 km / 1 à 2 km / 2 à 5 km | [L] idem |
| Brume humide ou sèche (usage britannique) | humidité ≥ 95 % : « mist » ; en dessous : « haze » (1 à 5 km) | [R] https://en.wikipedia.org/wiki/Fog |
| Visibilité en fonction de l'humidité (courbe) | non trouvée ; les aérosols gonflent et la visibilité chute à forte humidité | [NV] |

### 8.4 Nuit

| Situation | Éclairement | Source |
|---|---|---|
| Pleine lune, latitudes tempérées, été | 0,05 à 0,1 lux ; maximum exceptionnel environ 0,3 | [R] Kyba et al. 2017, https://pmc.ncbi.nlm.nih.gov/articles/PMC5532222 |
| Quartier de lune | environ 0,01 lux | [R] https://en.wikipedia.org/wiki/Orders_of_magnitude_(illuminance) |
| Nuit claire sans lune (étoiles et lueur de l'air) | environ 0,001 lux | [R] idem |
| Nuit couverte sans lune, sans ville | environ 0,0001 lux | [R] idem |

**Paysage** : perspective aérienne en exp(−3,912·d/V). Réglages : temps sec et clair V = 50 à 100 km, humide 10 à 20 km, brume 2 à 5 km, brouillard de marais < 1 km. Aucune lumière de ville en 6200 : nuit très noire sans lune, rapport 100 entre pleine lune et étoiles seules (à compresser à l'écran, en gardant l'ordre). Eau : sombre et transparente vue d'en haut, miroir en rasant.

---

## Les manques à combler en priorité

- Hauteur de berge, pente des bancs, profondeurs de fosse : aucune mesure sourcée ici.
- Largeurs réelles des bandes de végétation et profondeur maximale des roseaux.
- Couverture de mousse selon l'exposition, épaisseur de litière.
- Sol sur gravats, asphalte, brique, verre à très long terme.
- Albédo des roches, température de couleur selon la hauteur du soleil.
