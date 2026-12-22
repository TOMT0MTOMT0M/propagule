# Tissu stable : membrane d'aile (recherche)

Date : 22/12/2026
Périmètre : recherche seule. Aucun fichier du jeu modifié. Idées libres ; code repris seulement sous MIT, BSD, Apache-2.0, MPL-2.0, CC0 ou domaine public. Rien venant d'un jeu propriétaire.

Légende : **[vérifié]** = lu dans la source ou un résumé de la source ; **[connu]** = pratique standard de la littérature, source non relue ici.

---

## 1. Limiter l'étirement (strain limiting)

- Contrainte de distance XPBD : C(x) = |x1 - x2| - d, compliance α (inverse de la raideur), α̃ = α / h². Δλ = (-C - α̃·λ) / (w1 + w2 + α̃), Δx_i = ±w_i · ∇C · Δλ, puis λ accumulé par contrainte. **[vérifié : Macklin, Müller, Chentanez 2016]**
- La raideur XPBD ne dépend pas du nombre d'itérations ni du pas de temps dans sa définition (le résultat exact reste dépendant de ces paramètres). **[vérifié : résumé XPBD 2016]**
- Petits pas : découper chaque pas visuel en n sous-pas, une seule itération XPBD par sous-pas, plutôt que 30 itérations. Dans l'article de 2019, la version à 1 sous-pas et 30 itérations montre un étirement visible sur un tissu de 150 000 particules. **[vérifié : Macklin et al. 2019, légende de figure]**
- Limite de vitesse par sous-pas : un point ne peut pas traverser plus d'un rayon de collision par sous-pas, donc v_max = r · n / Δt. Plus de sous-pas = limite plus haute. **[vérifié : diapositives Müller, tutoriel 15]**
- Piège : une contrainte de distance au repos plus petite que 2 rayons de collision se bat contre la collision. Régler d_collision = min(2r, d_repos). **[vérifié : tutoriel 15]**
- Piège : une raideur « douce » qui dépend des itérations fait que l'aile s'étire quand la machine ralentit. Passer à XPBD (compliance en m/N) pour que le réglage ne dépende pas du FPS. **[connu]**

## 2. Points d'attache qui bougent vite ou sautent (cinématique)

- Attache à distance (LRA) : contrainte unilatérale entre un point libre et un point d'attache distant du corps, qui ne fait que tirer le point vers l'attache (jamais le pousser). Cible : une cape épinglée à l'épaule. **[vérifié : résumé de Kim, Chentanez, Müller-Fischer 2012]**
- Formule pratique (sur le papier de l'article, à confirmer en lisant le PDF, illisible dans l'outil) : L = distance au repos entre le point et son attache, prise à la pose de départ ; contrainte active seulement si |p - a| > L. **[connu, à confirmer]**
- Ce qui règle le ruban de 3× la longueur de l'aile : une attache à distance par point du bord, relâchée seulement vers l'intérieur, plus une vitesse maximale. **[connu]**
- Interpoler la cible des attaches sur les sous-pas (la pose du rayon à t + k·h/n), pas une seule pose par image. **[connu]**
- « Teleport reset » : si un rayon se déplace de plus d'un seuil (ex. 2 cm) dans une image, remettre x_prev = x pour les points liés à ce rayon, pour que la vitesse implicite ne soit pas gonflée et que le tissu ne soit pas catapulté. **[connu]**
- Amortissement : x_prev → velocity damping de 0,98 à 0,995 par image, en plus du frottement de l'air. **[connu, à régler]**

## 3. Collisions tissu contre capsules et sol

- Ordre dans chaque sous-pas : prédiction (gravité, vitesse) → contraintes (étirement, flexion, attaches) → collisions (projection) → mise à jour de la vitesse v = (x - x_prev) / h. Les collisions viennent après les contraintes pour que la projection gagne. **[vérifié : tutoriel 15 (sous-pas, reconstruction de la grille à chaque sous-pas) ; ordre détaillé [connu]]**
- Capsule : si |p - axe| < r + marge, projeter p sur la surface à r + marge. Marge 0,5 à 1 mm pour que la pénétration résiduelle ne dépasse pas 1 mm. Le 1,5 cm actuel signale presque sûrement une collision faite une fois par image au lieu de chaque sous-pas. **[connu]**
- Frottement : décomposer le déplacement relatif en normal et tangent ; corriger le tangent seulement de la quantité μ · |correction normale| (Coulomb simplifié). **[connu]**
- Passage à travers à grande vitesse : sans CCD complet, le sous-pas suffit si v_max · h < r. Les sources recommandent les sous-pas plutôt que CCD pour le cloth PBD. **[vérifié : tutoriel 15 ; Frostbite GDC 2018 décrit le problème et les balayages continus]**
- Sol : même projection que la capsule, avec plan et marge.

## 4. Nappes ou rayons qui se croisent

- Pas de collision tissu-tissu complète : limiter l'angle entre rayons voisins (contrainte angulaire d'ordre, bornes min/max sur l'angle de chaque rayon par rapport à son voisin). **[connu]**
- Plan séparateur : pour deux nappes, calculer le plan médian entre les rayons, et projeter les points de chaque nappe qui passent de l'autre côté, avec une marge. Bon marché : un test par point. **[connu]**
- Contrainte de flexion (angle dièdre entre triangles voisins) pour que la nappe ne se retourne pas. **[vérifié : résumé Physics-Based Simulation book, sur les contraintes de flexion ; page lec32.2 trouvée, non relue]**
- Pour les rayons eux-mêmes : les garder rigides et calculer leur ordre angulaire ; les rayons qui se croisent ne sont pas un problème de tissu, c'est un problème de pose (voir §5).

## 5. Plis réguliers au repli (accordéon)

- Flexion avec angle au repos non nul : chaque arête a un angle de repos ; pour un plissé, alterner le signe (montagne/vallée) d'une arête sur l'autre. Cela pré-forme les plis. **[vérifié : Bridson, Marino, Fedkiw 2003 utilisent des angles au repos non nuls pour pré-former les rides ; alternance précise [connu]]**
- Longueur au repos du pli : la longueur de chaque segment au repos doit valoir la longueur du pli à l'état replié, pas la longueur déployée, sinon la nappe tire les plis plats.
- Pilotage direct quand l'aile est fermée : au-delà d'un seuil d'ouverture (ex. 15 %), ne plus simuler ; placer les points sur une surface paramétrée par la pose des rayons (interpolation des sommets de pli), puis simuler seulement l'ouverture. Mélange simulation et pose, c'est la voie la plus sûre pour un résultat net. **[connu]**

## 6. Coût

- Ordre de grandeur pour 2 ailes, ~1 200 points, ~4 000 à 5 000 contraintes (étirement + attache + flexion) : 8 sous-pas × 1 itération = 8 passes × 5 000 = 40 000 projections par image. En GDScript, une projection avec quelques accès à des tableaux est probablement de l'ordre de la microseconde : plusieurs dizaines de ms par image, donc hors budget. **[estimation, à mesurer avant de conclure]**
- Garder la boucle en GDScript seulement pour prototyper. Porter le solveur en Rust (gdext, crate godot_bridge) une fois la forme validée. Les avis sur le gain sont partagés : le gain dépend du travail par appel, et le coût de franchissement entre GDScript et natif peut annuler un petit gain. **[vérifié : fils du forum Godot, pas de chiffre fiable]**
- Passer les tableaux par PackedVector3Array en un seul appel par image, jamais un appel par point. **[connu]**
- Budget à tenir : 60 images/s sur RTX 3060 Ti en 1080p. Un solveur de tissu qui prend plus de 2 ms par image est à porter. **[estimation, à valider avec /budget-perf]**

---

## Ce qu'on applique en premier

Classé gain/effort, du plus haut au plus bas :

1. **Sous-pas (n tels que r·n/Δt ≥ vitesse max) avec une itération XPBD par sous-pas.** Gain le plus fort contre l'étirement et le passage à travers ; effort faible.
2. **Attache à distance unilatérale (LRA) sur les points du bord.** Corrige le ruban de 3× ; effort moyen.
3. **Collisions après les contraintes, à chaque sous-pas, marge 0,5 à 1 mm.** Corrige les 1,5 cm de pénétration ; effort faible.
4. **Interpolation des cibles d'attache sur les sous-pas + teleport reset au-delà d'un seuil.** Corrige l'étirement quand le corps pivote ; effort faible.
5. **min(2r, d_repos) pour la distance de collision.** Supprime le combat entre distance et collision ; effort très faible.
6. **Plis par angles de repos alternés et longueur de pli au repos.** Donne des plis réguliers ; effort moyen.
7. **Plan séparateur entre nappes et ordre angulaire des rayons.** Corrige les croisements sans collision complète ; effort moyen.
8. **Porter le solveur en Rust (gdext) une fois la forme validée.** Coût ; effort élevé, à faire après mesure.

---

## Sources

- Macklin, Storey, Lu, Terdiman, Chentanez, Jeschke, Müller, « Small Steps in Physics Simulation », SCA 2019. DOI 10.1145/3309486.3340247. https://diglib.eg.org/handle/10.1145/3309486-3340247 (PDF : https://diglib.eg.org/bitstreams/5ccd0aa4-edd9-48a1-8ed5-1c50d227a37a/download)
- Macklin, Müller, Chentanez, « XPBD: Position-Based Simulation of Compliant Constrained Dynamics », MIG 2016. DOI 10.1145/2994258.2994272. https://matthias-research.github.io/pages/publications/XPBD.pdf
- Kim, Chentanez, Müller-Fischer, « Long Range Attachments: A Method to Simulate Inextensible Clothing in Computer Games », SCA 2012. DOI 10.2312/SCA/SCA12/305-310. https://matthias-research.github.io/pages/publications/sca2012cloth.pdf (PDF non lu : texte illisible par l'outil)
- Müller, tenMinutePhysics, tutoriel 15 « Self Collision » (diapositives). https://matthias-research.github.io/pages/tenMinutePhysics/15-selfCollision.pdf (texte partiellement lu)
- Bridson, Marino, Fedkiw, « Simulation of Clothing with Folds and Wrinkles », SCA 2003. https://www.cs.ubc.ca/~rbridson/docs/cloth2003.pdf
- Bridson, Fedkiw, Anderson, « Robust Treatment of Collisions, Contact and Friction for Cloth Animation », SIGGRAPH 2002. https://www.cs.ubc.ca/~rbridson/docs/cloth2002.pdf (non lu)
- Lewin, « Cloth Self Collision with Predictive Contacts », GDC 2018 (Frostbite). https://media.contentapi.ea.com/content/dam/eacom/frostbite/files/gdc2018-chrislewin-clothselfcollisionwithpredictivecontacts.pdf (non lu en entier)
- Physics-Based Simulation (livre en ligne), chapitre contraintes de flexion. https://phys-sim-book.github.io/lec32.2-bending_constraints.html (page trouvée, non relue ; la page lec32.1 a renvoyé 404)
- Fil du forum Godot sur la longueur max de corde (contrainte de distance par rapport à un point d'attache). https://forum.godotengine.org/t/crope2d-enforce-max-rope-length-tension/142859
- Fil du forum Godot sur la performance du natif par rapport à GDScript. https://forum.godotengine.org/t/performance-implications-of-using-native-code-instead-of-gdscript/120365
- Verlet Rope 4 (addon Godot 4, licence non vérifiée : ne pas reprendre le code sans la lire). https://github.com/Tshmofen/verlet-rope-4

Non trouvé ou non vérifié : formule exacte de l'attache à distance (PDF illisible) ; les cinq astuces détaillées de Müller (texte des diapositives partiellement lu) ; alternance précise des angles de flexion pour les plis.
