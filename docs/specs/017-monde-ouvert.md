# Spec 017 — Monde ouvert

Demande de Tom, 23/12/2026 : un seul monde d'un tenant, tous les biomes reliés, mieux répartis, sans endroits vides ni grosses montagnes nues. Statut : taille validée (décision 106) ; carte, relief et parois codés ; **la planète est générée en entier depuis la décision 120**, la vraie Terre est abandonnée. Chargement, coordonnées et sauvegarde : ADR du monde continu (`dir-technique`). Espèces du monde : autre spec (`dir-creatures`, `dir-jeu`).

## But

On naît quelque part sur une planète tirée pour cette partie, de type terrestre, après la disparition de ceux qui l'ont bâtie, et on peut marcher jusqu'à n'importe quel autre endroit, sans écran de chargement. Partout, il y a quelque chose à voir, où se cacher et où vivre à moins d'une minute.

**Jalon** : phase créature (jalon 5), avancée par décision de Tom.

## La taille : toute une planète, condensée

**Une planète entière, ramenée à 64 km d'est en ouest sur 32 km du nord au sud.** Une créature moyenne court à 6,6 m/s (fiche de la Trame).

| Choix | Ce que ça donne | Verdict |
|---|---|---|
| Planète à l'échelle 1 (40 000 km) | 70 jours de course pour en faire le tour ; vide par force | non |
| Une région vraie de 30 km | dense, mais un ou deux biomes : pas « la planète du globe » | non |
| **Planète condensée, 64 × 32 km** | tour du monde en 2 h 40 de course, un biome en 5 à 15 min, deux lieux de naissance voisins à 10 min | **oui** |

La graine dessine les continents, d'après la science : plaques, marges, chaînes, climat, rivières (décision 120). Ce qu'on voit d'en haut est ce qu'on parcourt.

**Surface.** 2 081 km² en tout, 26 à 34 % de terres selon la graine (540 à 710 km²), relevées sur chaque carte.

## Comportement attendu

**Monde**
1. Le monde est une carte de 64 × 32 km (exactement 64 512 × 32 256 m, 336 × 168 morceaux de 192 m, [ADR 0005](../adr/0005-monde-continu.md)). L'est rejoint l'ouest sans couture ; au nord et au sud, la banquise puis la mer libre ferment le monde, jamais un mur invisible.
2. Le globe montre la planète de la partie. Un point du globe (longitude, latitude) correspond à un point du monde, et l'inverse, par une seule fonction en Rust. Le lieu choisi sur le globe est le lieu où l'on naît.
3. Le plus haut sommet culmine vers 700 m. Le générateur donne les continents, les massifs et une altitude naturelle qui sert au climat ; elle n'est jamais recopiée au sol, la condensation multiplierait les pentes par 50. Vallées, cols, crêtes et rivières sont calculés (« Étape 0 »).
4. Tous les lieux de naissance sont reliés à pied, avec des nages de 200 m au plus. Là où la mer coupe, un arc d'îles, des hauts-fonds ou la banquise font le pont, au plus étroit et au moins profond. Tout continent de plus de 10 km² est joint de même.
5. La carte du monde (climat, biomes, relief à grande maille, rivières, lieux singuliers) est calculée en Rust, en entiers, depuis une graine : même graine, même monde, au bit près. La hauteur du sol est calculée en Rust jusqu'au pas de 0,375 m : l'image, la collision et les règles lisent ce même tableau. La carte graphique ne garde que le détail plus fin, sans collision.

**Biomes**
6. Le biome vient de la température et de l'eau, pas d'un tirage. Température : latitude, puis − 6,5 °C par 1 000 m d'altitude réelle (avant condensation). Eau : distance à la mer, vents, versant, rivière.
7. Douze biomes : banquise et glacier, toundra, taïga, forêt tempérée, forêt humide, prairie et steppe, maquis, savane, désert, marais et mangrove, littoral, terre volcanique. Les ruines et les zones irradiées se posent par-dessus.
8. Un biome se traverse en 2 à 6 km. Aucun ne dépasse 25 % des terres ; chacun en couvre au moins 3 %, sauf la terre volcanique (1 %).
9. Pas de ligne entre deux biomes : 150 à 400 m où sols, herbes et arbres se mêlent par plaques. Voisins impossibles (désert contre taïga) interdits : un biome intermédiaire s'intercale.

**Plus de vide** (par kilomètre carré de terre ; plancher, pas moyenne)

| Biome | Arbres | Arbustes et grandes plantes | Recoins habités | Abris où passer la nuit |
|---|---|---|---|---|
| Forêt humide, taïga, forêt tempérée | 20 000 | 15 000 | 60 | 16 |
| Marais et mangrove | 5 000 | 20 000 | 60 | 16 |
| Savane, maquis | 800 | 6 000 | 40 | 12 |
| Prairie, steppe | 150, en bosquets | 3 000 | 40 | 12 |
| Toundra, littoral, terre volcanique | 0 à 50 | 2 000 | 30 | 12 |
| Désert | 20, plus les oasis | 300 | 20 | 8 |
| Banquise, glacier | 0 | 0 | 10 | 8 |

10. Recoin habité : souche creuse, terrier, éboulis à passages, surplomb, grotte, mare, nid, ruine envahie. Il porte des traces de vie et une raison d'y aller (nourriture, abri, point de vue).
11. Règle des 200 m : d'où qu'on soit, un recoin, un abri ou un repère est à 200 m au plus (30 s de course) ; 300 m dans le désert et sur la glace.
12. Eau douce à 400 m au plus, 1 000 m dans le désert et la savane.
13. Montagnes : sous la limite des arbres, la forêt du biome monte sur les pentes de moins de 35° ; au-dessus, arbres rabougris, pelouse, éboulis, névés, cascades. Aucune face nue de plus de 60 × 60 m sans vire, faille, végétation, éboulis ou eau. Chaque massif a au moins un col praticable et un recoin par 100 m de dénivelé.
13 bis. **Reliefs raides qu'on ne franchit pas à pied** (décision 117) : falaises, canyons, gorges, escarpements, parois. Ce sont des barrières et des repères, qu'on contourne. Leur paroi dépasse 40° (seuil provisoire), avec un haut et un bas nets, et un talus d'éboulis de 30 à 38° au pied, sauf au bord de l'eau. Ils sont là où le réel les met : roche dure sur roche tendre, rivière qui incise, vallée de glacier, cap battu par la mer, faille. Aucun ne coupe le chemin garanti entre deux lieux voisins, et aucun n'enferme un lieu de naissance.
14. Les rivières naissent en hauteur, se rejoignent et finissent en mer ou en lac ; aucune ne remonte.

**Les dix lieux**
15. Ils deviennent dix types de lieux, posés par règle selon le climat et le relief (table plus bas), à plus de 3 km les uns des autres et sur deux continents au moins. Chacun garde sa palette, son relief, son gîte, sa nourriture dans un rayon de 600 m, puis se fond dans son biome sur 400 m. L'Anneau Muet reste caché.
16. Les règles du lieu (`SiteModifiers`) s'appliquent dans ce rayon ; ailleurs, elles viennent du climat du point (à écrire par `dir-jeu`).

| Lieu | Où il est posé |
|---|---|
| `low_streets` | côte basse et abritée, douce et humide, près d'une grande embouchure |
| `meltwater_pool` | bord d'un glacier ou d'une calotte, là où la glace fond |
| `red_pit` | collines sèches (maquis, steppe chaude), roche dure, loin de la mer |
| `chimneys` | côte volcanique froide, au bord d'une eau profonde |
| `brine` | terre polaire sèche et glacée, en creux, près de la côte |
| `sunken_marsh` | delta affaissé, chaud et humide |
| `white_lagoon` | côte désertique et chaude, eau peu profonde |
| `iridescent_slick` | rive basse et aride d'une mer intérieure ou d'un golfe fermé |
| `two_water_lake` | grand lac profond d'un fossé, chaud et humide, près d'un volcan |
| `silent_ring` | intérieur isolé et froid, loin des autres et de la côte |

Aucune chaleur ni pluie n'est ajoutée pour faire tenir un lieu : si le climat manque, c'est la planète qui est retirée.

## Ce qui est fixe, ce qui est tiré à chaque partie

- **Fixe** : la taille du monde, les lois (plaques, climat par latitude, écoulement, pentes) et les dix types de lieux.
- **Tiré par la graine de la partie** : tout le reste. Continents, chaînes, îles, volcans, climats, vallées, rivières, lacs, limites des biomes, place des dix lieux, arbres, recoins, gîtes, grottes et merveilles (décision 120 ; il n'y a pas de graine « vraie Terre »).
- **Preuve** : trois graines côte à côte donnent trois planètes qu'on ne confond pas ; la même graine redonne le même monde, au bit près.

## Hors périmètre

Espèces et tempéraments, son, multijoueur, tribu et civilisation, creuser ou modifier le terrain, vue continue de l'orbite au sol (l'ouverture actuelle reste), saisons.

## Étape 0 : des plaques au relief jouable (lot 1)

Sur la carte à 48 m (1 344 × 672 cases), en Rust et en entiers, est et ouest voisins, dans cet ordre :

0. **Générer** plaques, continents, chaînes, fonds marins et volcans ; un tirage sans tous les climats est retiré avec une sous-graine.
1. **Mettre de côté** l'altitude naturelle : elle ne sert plus qu'au climat (règle 6).
2. **Lisser** pour ne garder que continents et massifs, puis une courbe de hauteur : plaines presque plates, montagnes qui montent surtout en leur centre.
3. **Limiter la pente** entre cases voisines, en gardant les dix lieux et les passages de la règle 4.
4. **Écouler l'eau** : cuvettes et bassins par inondation depuis la mer (priority-flood). Cuvette grande et humide : un lac ; sinon on creuse la sortie, pour ne pas noyer les cols.
5. **Creuser les vallées** : érosion par le courant, schéma implicite, puis adoucir les crêtes et déposer les éboulis. L'écoulement est refait à la fin.
6. **Garder les champs** : surface drainée, distance à la rivière et à la crête, humidité du relief, ensoleillement, épaisseur d'éboulis. Le sol (lot 3) et la végétation (lot 4) lisent les mêmes.

Vérifiable par tests, sur dix graines :
- 70 % des terres sous 20°, et 5 % au plus au-delà de 35° (décision 116 ; 80 % avant elle, le relief était trop doux), entre cases de 48 m. Sur le sol fini, au pas de 3 m, 10 % dépassent 35° à cause des ravines : pas tenu, à corriger ;
- entre deux lieux de naissance voisins, un chemin sous 20° ; tous les lieux reliés sans passage obligé au-dessus de 30° (nages de 200 m au plus). Voisins : les neuf liaisons qui relient les dix lieux par les plus courtes marches ;
- part des terres au-dessus de 40° relevée par graine, mesurée sur le sol fini (détail compris, au pas de quelques mètres), jamais nulle ; aucune paroi sur un chemin garanti, vérifié au même pas (règle 13 bis) ;
- chaque rivière atteint la mer ou un lac sans remonter (règle 14) ;
- même empreinte de la carte en debug et en release.

Temps attendu : de l'ordre de 10 s à la création du monde, puis lecture du cache (estimation, à mesurer). La carte donne les pentes à 48 m : les parois et falaises plus fines viennent du détail par morceau (lots 2 et 5).

### Interface de la carte (`core_sim::planet`)

`map.rs` (`dir-monde`) produit la carte ; `height.rs` (`dir-technique`) la lit et ne la modifie jamais ; le reste de `core_sim` reste à `dir-jeu`.

```rust
pub const PLANET_VERSION: u32 = 1;      // monte à chaque changement de la carte
pub const WIDTH_MM: i32 = 64_512_000;   // est-ouest, boucle
pub const DEPTH_MM: i32 = 32_256_000;   // nord-sud, borné

impl WorldMap {
    pub fn generate(seed: u64) -> WorldMap;
    /// Altitude en millimètres, 0 au niveau de la mer, négative dessous.
    pub fn altitude_mm(&self, at: Vec2) -> i32;
    pub fn climate_at(&self, at: Vec2) -> Climate;
    pub fn provinces(&self) -> &[Province; 32];
    /// La carte entière, 1 344 × 672 cases de 48 m, d'ouest en est puis du nord au sud.
    pub fn altitudes_mm(&self) -> &[i32];
    pub fn biomes(&self) -> &[Biome];
    pub fn waters(&self) -> &[Water];
}

/// Millionièmes de degré ; longitude vers l'est, latitude vers le nord.
pub struct LonLat { pub lon: i32, pub lat: i32 }
pub fn world_from_globe(at: LonLat) -> Vec2;   // règle 2 : seul passage entre globe et monde
pub fn globe_from_world(at: Vec2) -> LonLat;

pub enum Water { Land, Sea, Lake, River }

pub struct Climate { pub temperature: i32, pub water: i32, pub light: i32, pub altitude: i32, pub biome: Biome }
pub struct Province { pub land: i32, pub biome: Biome, pub temperature: i32, pub water: i32, pub light: i32, pub altitude: i32, pub by_land: [bool; 2] }
```

- `Vec2` est celui de `core_sim`, en millimètres : `x` croît vers l'est et peut dépasser un tour (ramené par `rem_euclid`), `y` croît vers le sud, de 0 au bord nord à `DEPTH_MM` ; au-delà, la valeur du bord.
- `altitude_mm` est lissée entre les cases de 48 m, sans cassure de pente, et identique des deux côtés de la couture est-ouest. Le détail fin s'ajoute par-dessus dans `height.rs`.
- Températures, eau, lumière et part de terre : entiers de 0 à 100, aux échelles d'`eco_sim::Site` (°C = 0,8 × valeur − 20).
- `altitude` : 0 au niveau de la mer et dessous, 100 à 700 m et au-dessus ; moyenne des terres pour une province.
- Provinces : 8 × 4, de 8 064 m de côté, rangées d'ouest en est puis du nord au sud ; biome dominant et moyennes prises sur les terres. Une province sans terre a `land` à 0. `by_land` (est, sud) : vrai si l'on passe à pied d'une province à sa voisine, 30° au plus, nages de 200 m au plus, sans sortir des deux provinces, entre leurs plus grands morceaux de terre. L'est de la dernière colonne est la première ; au sud de la dernière rangée, ou sans terre : faux.
- Projection équirectangulaire et linéaire : longitude = x × 360 / 64 512 − 180, latitude = 90 − y × 180 / 32 256 (x et y en mètres).
- Hasard : `core_sim::rng`, graine dérivée propre au domaine. Un test fige l'empreinte de la carte pour une graine.

### Relevé de la planète générée (dix graines, `PLANET_VERSION` 7)

Sommets de 434 à 752 m ; 73,4 à 87,8 % des terres sous 20° et 2,6 % au plus au-delà de 35° entre cases de 48 m. Chaque biome tient de 3 à 25 % des terres, 1 % au moins pour le volcan : une planète qui ne le fait pas est refusée. Les deux planètes les plus proches diffèrent sur 24 % des cases.

Les dix lieux tiennent leur règle sur les dix graines (un test par lieu, sur la carte finie), à 4 km au moins les uns des autres, sur 2 à 7 terres séparées par la mer, tous reliés à pied. Pour rester sous 20°, le détour est de 31 % au plus, sauf sur une graine, où une liaison double.

Quand le fossé du Lac à Deux Eaux ou les volcans des Cheminées manquent, le générateur les pose là où la géologie l'admet (`planet/mend.rs`). Tirages, graines 1 à 40 : six au plus pour 39 d'entre elles, neuf pour la dernière, aucune carte de secours. Si les seize tirages échouent, seul le lieu qui manque perd l'exigence qui manque.

**Pas tenu ou pas relevé** : règle 8 (traversée d'un biome en 2 à 6 km), sans test ; règle 9 (biomes mêlés sur 150 à 400 m), les bords sont nets ; règle 12 (eau douce à 400 m), à relever sur les nouvelles cartes ; règle 14 sur le sol fini, le détail fin fait remonter le lit des rivières.

## Ordre de remplissage

1. **Région pilote** : un carré de 5 km de la graine 1, choisi sur la carte générée parce qu'il réunit au moins quatre biomes, une montagne, une côte et un lieu de naissance. Ses coordonnées sont écrites ici dès que la carte est commitée.
2. Les lots 2 à 7 ne se jugent que dans cette région. Le `juge` note la densité sur image ; les planchers du tableau sont corrigés là, une fois, avant d'aller plus loin.
3. Ensuite, extension de proche en proche autour de la région pilote, puis les autres continents. Une terre pas encore remplie reste fermée (mer, brume ou banquise), jamais montrée vide.

## Lots, un critère visible chacun

| Lot | Contenu | Critère | Qui |
|---|---|---|---|
| 1 | Carte du monde en Rust, étape 0 comprise | tests de l'étape 0 verts, puis une image 2D de la planète pour trois graines côte à côte (trois planètes qu'on ne confond pas), rivières et lacs compris : biomes conformes aux règles 6 à 9, dix lieux placés, surface de terres totale et par biome écrite dans cette spec | `sim-dev` |
| 2 | Relief d'un tenant autour du joueur (après l'ADR), ravines et talus | marcher 2 km en ligne droite sans arrêt, sans trou ni marche | `dir-technique`, `render-dev` |
| 3 | Sols et couleurs par biome, transitions | une traversée prairie-forêt-montagne sans ligne visible | `render-dev` |
| 4 | Arbres et plantes selon le tableau | cinq vues, cinq biomes, plus de verger clairsemé | `render-dev` |
| 5 | Montagnes | les mêmes sommets avant et après : plus de face nue | `render-dev` |
| 6 | Rivières, lacs, côtes : lit, eau et rives sur le tracé du lot 1 ; pour les espèces de l'eau (spec 018, règles 40 à 46), une fonction qui donne en un point le milieu (aucun, eau douce, côte, mer proche) et l'identifiant du cours d'eau ou du lac | suivre une rivière de sa source à la mer | `sim-dev`, `render-dev` |
| 7 | Recoins et abris | marche de 5 min dans trois biomes : règle des 200 m tenue | `render-dev`, `dir-jeu` |
| 7 bis | Grottes et merveilles (section plus bas), après un ADR sur les volumes hors champ de hauteur | entrer dans un tube de lave généré et en ressortir ; puis une voûte aux vers luisants vue de nuit | `sim-dev`, `render-dev`, `dir-jeu` pour le gîte |
| 8 | Les dix lieux raccordés, naissance depuis le globe | aller à pied d'un lieu de naissance à son voisin | `dir-monde`, `dir-jeu` |
| 9 | Extension au reste du monde, dans l'ordre ci-dessus | à chaque région ouverte : relevé des planchers et deux vues jugées | `dir-monde` |
| 10 | Retrait de l'ancien décor séparé | la ronde passe dans le monde continu | `dir-technique` |

Recherche à lire avant chaque lot, dans [generation-du-monde-ouvert.md](../references/generation-du-monde-ouvert.md) :

| Lot | Sections | À retenir |
|---|---|---|
| 1 | 1.1 à 1.3, 1.5, 1.8, 3.1, 3.3, 4.1, 5.3 | étape 0, drainage, champs de climat, déterminisme |
| 2 | 1.4 à 1.6, 5.1, 5.2 | ravines guidées par le drainage, passage entre anneaux (nos pas ont un rapport de 4, pas de 2) |
| 3 | 3.1 à 3.3 | des poids, jamais un identifiant de biome ; matières mêlées par leur hauteur, avec bruit de bord |
| 4 | 3.4 | mêmes champs que le sol ; au mélange, tirer l'espèce au prorata des poids ; plancher appliqué après |
| 5 | 2.1, 2.2, 2.4 | strates et failles, blocs et surplombs posés, crevasses |
| 6 | 4.1, 4.2 et la suite du § 4 | méandres et profil du lit posés sur le tracé |
| 7 | 1.5, 2.2 | éboulis, lieux à volume |
| 7 bis | [grottes-et-merveilles.md](../references/grottes-et-merveilles.md), synthèse, puis § 2 à 4 | un outil unique, éclairage précalculé, gabarit de mise en scène |

RichDEM, fastscapelib et Dendry sont en GPL : à lire seulement, on réécrit la méthode depuis les articles.

L'ancien décor reste jouable jusqu'au lot 8 : le monde continu vit d'abord derrière un argument de lancement.

## Coordonnées de preuve (caméra « satellite »)

Elles remplacent les vues fixes pour le monde ouvert. Position en degrés, hauteur au-dessus du sol, cap depuis le nord vers l'est. Les vues qui dépendent du relief sont fixées quand la carte du lot 1 est commitée, pour une graine de preuve.

Périmées depuis la décision 120 : la planète change avec la graine. Pour la graine de preuve (1), les points sont relevés sur la carte générée et écrits dans `docs/systemes/carte-du-monde.md` ; les dix lieux se lisent par `WorldMap::birthplaces()`.

## Grottes et merveilles (lot 7 bis, demande de Tom)

Des lieux souterrains à effet « waouh », en plus des recoins ordinaires (règle 10). Aucun n'est repris d'un jeu : le modèle est le réel.

| Rang | Lieu | Où | Ce qu'on voit |
|---|---|---|---|
| 1 | Voûte aux vers luisants | forêt humide, forêt tempérée | un faux ciel étoilé bleu-vert, doublé par une eau noire |
| 2 | Puits de lumière | forêt humide, maquis, forêt tempérée | un rayon oblique dans le noir, une forêt au fond |
| 3 | Faille étroite | montagne, désert, toundra, glacier | parois hautes, ruban de ciel, puis un grand paysage |
| 4 | Tube de lave à lucarnes | terre volcanique, littoral volcanique | couloir rond, stalactites noires, taches de jour ; **aussi un gîte** |
| 5 | Galerie de glace bleue et son moulin | glacier, toundra | plafond qui luit en bleu, eau qui tombe |
| 6 | Plage et grotte à plancton | littoral, mangrove | chaque pas et chaque vague s'allument en bleu |
| 7 | Cristaux géants, **un seul lieu au monde** | désert ou terre volcanique | poutres translucides de 10 m, la créature minuscule dessus |
| 8 | Sous-bois qui luit | forêt humide, marais, forêt tempérée | champignons verts la nuit, mousse dorée dans les creux |
| 9 | Salle aux gours et draperies | maquis, forêt tempérée | vasques en escalier, rideaux de pierre ambrés |
| 10 | Cénote | forêt humide, savane | trou rond dans la jungle, eau turquoise |

17. Une merveille par région, annoncée de loin (vapeur, courant d'air, cercle d'arbres plus verts, lueur au crépuscule) et cachée de près : un goulet coudé empêche de voir la salle trop tôt.
18. Chaque grotte a une seconde sortie et une raison d'y revenir (nourriture rare, gîte, raccourci).
19. Une grotte est un objet local, tiré de la graine du monde, généré d'un bloc avant l'arrivée du joueur. Les règles (dedans, plafond, eau, pente) la lisent en entiers dans `core_sim` ; le maillage ne sert qu'à l'image et à la collision.
20. **Un seul outil « grotte locale »** pour tous ces lieux, prouvé d'abord sur le tube de lave, hors du monde, derrière un argument de lancement : la région pilote n'a pas de terre volcanique. Le tube est ensuite posé à `chimneys`, première région de l'extension ; la région pilote reçoit la voûte aux vers luisants.
21. Éclairage précalculé à la génération (ciel visible et lueur reçue, par sommet), pas de SDFGI. Sous terre, au moins autant d'images par seconde que dehors. Un minimum reste lisible autour de la créature.

Preuves : tube traversé de bout en bout sans couture ni chute, le soleil ne traverse pas la roche ; captures bouche, coude et salle ; `juge` à 7,5/10 au moins sur la voûte de nuit ; test Rust : une seule salle de cristaux par monde, une merveille par région, entrée et seconde sortie reliées. Les rangs 2, 3 et 5 à 10 viennent avec les régions de l'extension (lot 9).

## Dossiers touchés

Règles et carte : `crates/core_sim` (module neuf `planet`, à créer avec `dir-jeu`). Pont : `crates/godot_bridge`. Rendu : `godot/landscape/`. Globe : `godot/globe/`, qui lira la carte générée.

## Preuves de fin

- Règles 1, 2, 4 à 9, 12, 14 : tests Rust sur dix graines (`cargo test`), barreau 1.
- Règles 10, 11, 13 et tableau : un relevé automatique par carrés d'un kilomètre, sur toute la région pilote puis sur chaque région ouverte ; 95 % tiennent le plancher, aucun n'est vide.
- Images : deux vues par biome, à 20 m et à 200 m, « élevé », jour ; `juge` à 7,5/10 au moins sur « vivant », « réaliste », « sans couture ».
- Marche de 10 min à travers trois biomes : aucun arrêt de plus de 50 ms, 30 images par seconde au moins partout en « élevé », forêt dense comprise ; 60 visées hors forêt dense, sans en faire un critère ; en « ultra », le réglage de Tom, 30 visées aussi (sans doute manquées en forêt d'après le calcul de l'[ADR 0005](../adr/0005-monde-continu.md)) ; mémoire vidéo sous 6 Go. Les arrêts d'aujourd'hui qui ne viennent pas du monde (petits 240 ms, premier plouf 343 ms) sont à lever par `dir-jeu` avant cette preuve.
- Branchement : le bouton « Naître ici » du globe pose le joueur dans le monde continu (lot 8).

## Risques

- **Le coût des arbres.** 20 000 par km² ne tient qu'avec les silhouettes lointaines existantes et un tri par morceau ; mesurer sur 1 km² au début du lot 4, en « élevé » et en « ultra », avant de généraliser. Si 30 images par seconde manquent, on optimise d'abord (silhouettes lointaines, tri par morceau, portée des ombres), sans jamais baisser le plancher de densité près du joueur. Ce qui reste impossible remonte au producteur avec le chiffre : Tom choisit entre densité et réglage.
- **Les pentes.** Trop limitées, les montagnes s'aplatissent ; pas assez, le monde est fait de murs. L'histogramme des pentes se regarde avant tout rendu.
- **La précision des positions** à 32 km du centre (environ 2 à 4 mm en simple précision) : à trancher par l'ADR.
- **Le temps de génération** d'un morceau pendant la course : à mesurer au lot 2.

## Choix faits

Validés le 23/12 : taille de 64 × 32 km, planète entière condensée. Validés par défaut, à revoir en jouant : douze biomes ; planchers du tableau (choisis, pas mesurés : la densité d'aujourd'hui est à relever au lot 1) ; région pilote ; même heure partout sur la planète ; les dix lieux gardés comme régions.
