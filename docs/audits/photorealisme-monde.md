# Audit d'image : ce qui sépare le monde d'une photo

**Périmé en partie depuis le 22 décembre 2026, après-midi** (captures antérieures aux rives par site et à la neige) : voir [textures.md](../references/textures.md), [effet-waouh.md](../references/effet-waouh.md) et [le tableau monde](../studio/dir-monde.md).

Date : 22 décembre 2026. Captures lues dans `out/essaim/`, une par une, avec agrandissements ×2 sur les zones douteuses et mesure des niveaux (luminance 0 à 255).

**À savoir avant de lire**

- Godot n'a pas été lancé. Les défauts sont vus sur les images ; les causes sont déduites du code. « Hypothèse » signale une cause à confirmer.
- Les coûts en millisecondes sont mes estimations pour une RTX 3060 Ti en 1080p, pas des mesures.
- `out/essaim/locomotion/iter-2/` est vide : la locomotion est jugée sur `film-1` à `film-3` et `hexapode`. `out/boucle/` n'a que des dossiers HUD et cellule (non ouverts) ; les créatures sont jugées sur `creature-maillage` et `creature-peau`.
- `godot/locomotion/` est en cours de modification par un autre agent : ses captures peuvent déjà être dépassées.
- Les chantiers déjà écrits dans `passes-de-rendu.md` et `veille-textures-eclairage.md` (macro-variation, porosité, BC7, étalonnage par heure, hex-tiling, XeGTAO, nuages temps réel, caustiques) ne sont pas recomptés ici.

## Verdict

Le paysage large tient presque : `echelle-grande` et `3-surface` passent pour des photos en vignette. Tout s'effondre à moins de 5 m et par mauvais temps. Quatre causes reviennent partout :

1. **Les niveaux.** Le paysage brûle ses clairs, la météo n'a ni noir ni blanc, la locomotion est entièrement grise.
2. **Le contact avec le sol.** Herbe, arbres, rochers, neige, créature et eau rencontrent le sol par une ligne nette ou un moignon noir.
3. **L'échelle des détails.** Rameaux trop grands, gouttes de pluie trop larges, étoiles et anneaux identiques : le décor se lit comme une maquette.
4. **Des scènes séparées.** La météo, la créature et le paysage ont chacun leur sol, leur ciel et leurs arbres. Les meilleures briques ne sont jamais dans la même image.

| Capture | 1 % sombre | Médiane | 1 % clair | Lecture |
|---|---|---|---|---|
| `paysage-2/troisieme-personne` | 25 | 127 | 254 | 2,1 % de pixels brûlés, noirs relevés par le voile |
| `paysage-2/vestige` | 22 | 98 | 183 | plat |
| `meteo/pluie-flaques` | 35 | 72 | 161 | ni noir ni reflet |
| `meteo/neige-traces` | 41 | 177 | 196 | la neige tient dans 20 niveaux |
| `meteo/arc-en-ciel` | 36 | 157 | 187 | plat |
| `locomotion/film-1` | 66 | 157 | 174 | tout au milieu |
| `ouverture/3-surface` | 11 | 116 | 245 | bonne étendue, à prendre pour repère |

---

## 1. Paysage (`paysage-2`)

### `troisieme-personne`

1. **Lumière.** Le tiers gauche est noyé dans un voile laiteux chaud ; la berge mouillée et les reflets virent au blanc pur. Une photo à contre-jour garde des silhouettes sombres sous la brume et ne brûle que l'éclat de l'eau.
2. **Géométrie.** L'herbe est un tapis de brins presque identiques, couleur paille, sans touffe dominante ni herbe couchée.
3. **Caméra.** Bords des brins en escalier et en pointillés : trop fins pour l'image interne à 67 %, FSR 2 ne peut pas les reconstruire.
4. **Contact.** Le corps n'enfonce rien ; son ombre est juste mais l'herbe ne s'écrase pas dessous. La capsule est provisoire, avec des coulures verticales dues à ses UV étirés.
5. **Feuillage.** Couronnes en grandes cartes plates, masses noires à droite.
6. **Ciel.** Fin liseré clair juste au-dessus de l'horizon.

La photo aurait des brins à demi transparents, des tiges sèches, des graminées en épi, et un vrai noir au pied des touffes.
**À garder :** soleil bas à contre-jour, plans qui s'éclaircissent au loin, reflets de la rivière, gros cumulus.

### `echelle-grande`

La meilleure image du lot. Ce qui la trahit :

1. **Échelle des arbres.** Chaque rameau se lit comme une feuille de 30 à 50 cm. L'arbre de 12 m devient un bonsaï.
2. **Répartition.** Arbres espacés comme un verger, sans lisière, jeunes pousses, bois mort ni sous-bois.
3. **Profondeur de champ lointaine.** Avec des arbres trop petits, le flou du fond confirme la maquette. À cette focale, une photo de paysage est nette jusqu'à l'horizon.
4. **Sol.** Plaques de litière à bord franc ; herbe rase qui fait fourrure.
5. **Rive.** Ligne d'eau propre, sans dépôt ni végétation couchée.

**À garder :** composition, montagnes, nuages, longues ombres, rivière.

### `echelle-petite`

La plus faible. C'est pourtant la vue de départ d'une petite créature, donc une image que le joueur verra longtemps.

1. **Géométrie.** Brins en rubans droits, coudes de polygones visibles, crénelage franc.
2. **Contact.** Des moignons noirs coupés net semblent flotter au-dessus du sol.
3. **Matière.** Brins unis, sans nervure ni bord abîmé ; sol étiré et flou, sous la densité de texels utile à cette distance.
4. **Couleur.** Tout est jaune (saturation moyenne 0,58, la plus forte du paysage).
5. **Vide.** Ni grain de terre, ni débris, ni mousse, ni insecte, ni rosée.
6. **Caméra.** Aucune mise au point : tout est net au même degré.

Une macrophotographie aurait des brins courbes traversés par la lumière, des feuilles mortes au sol et un fond qui se dissout. C'est le seul cas où un flou lointain marqué se justifie en jeu.

### `vestige`

1. **Matière.** La mousse fait velours côtelé : son motif s'étire en rayures sur les faces verticales.
2. **Lumière.** Image plate, vert-brun, sans direction lisible.
3. **Géométrie.** Murs minces comme du carton déchiré ; ni tranche de béton, ni armature, ni éboulis au pied.
4. **Végétation.** Lierre à feuilles de même taille et de même clarté ; herbe étalée en traînées.

La photo aurait des coulures sombres sous les arêtes, de la mousse seulement sur les replats et un tas de gravats envahi par la terre.
**À garder :** dessin du vestige, implantation du lierre, rouille, terre remontée au pied.

### `feuillage`

1. **Lumière.** Côte à côte : des cartes presque noires, des cartes gris-lavande sans contraste et des cartes vert citron. Un vrai houppier passe de l'une à l'autre en continu.
2. **Géométrie.** Rameaux vus de face comme des plumes plates, posés en peigne le long de la branche ; rachis orangés nus et répétés.
3. **Échelle.** Le rameau entier se lit comme une seule feuille.
4. **Troncs.** Tubes lisses, facettes visibles, branches qui percent le tronc sans collet.
5. **Absences.** Pas de petites trouées de ciel, peu de ramilles, aucune feuille isolée.

Le gris-lavande peut venir du reflet rasant du ciel, de la brume ou d'un niveau de détail (hypothèse).
**À garder :** bleu du ciel, taches de soleil sur le tronc de droite.

### `traces-de-pas`

1. **Le sujet est absent.** On ne voit pas d'empreintes.
2. **Rive.** Courbe nette, voile lilas uniforme, aucune bande mouillée, écume ni débris.
3. **Trame.** Fin quadrillage régulier sur le sol, visible sans agrandir.
4. **Ombres.** Taches noires en forme de limace à la lisière de l'herbe : l'ombre de brins grossiers que l'image n'affiche pas.
5. **Couleur.** Trèfles blanchâtres, comme talqués, à côté de trèfles vert sombre.
6. **Contact.** Bases de brins noires et suspendues.

**À garder :** la litière de feuilles, meilleure matière de sol.

---

## 2. Météo (`meteo`)

Remarque commune : `godot/weather` ne règle **aucun anticrénelage**. Troncs, collines, branches et bord de dalle sont en escalier sur toutes les captures. Ses arbres (cartes de 75 cm groupées en boules), son ciel et son sol sont des copies d'essai, inférieures à ceux de `godot/landscape`.

### `pluie-flaques`

1. **Lumière.** Image serrée entre 35 et 161. Une photo de pluie a peu de couleur, mais des noirs mouillés et un ciel clair qui se reflète.
2. **Anneaux.** Élastiques métalliques de même épaisseur, parfois déformés en huit. Un vrai impact donne plusieurs rides fines qui s'amortissent vite.
3. **Pluie.** Quelques bâtons blancs, larges et droits.
4. **Éclaboussures.** Petits signes blancs en « Λ », identiques, comme des caractères de police.
5. **Matière.** Sol flou à mi-distance ; herbe du premier plan bleu-vert.

**À garder :** flaque dans le creux qui suit le relief, galets assombris, profondeur de l'air.

### `neige-traces`

1. **Couleur.** Neige saumon uniforme. À soleil bas, la vraie neige est chaude sur les pentes éclairées, bleue ailleurs, avec toutes les nuances entre les deux.
2. **Matière.** Lisse comme du plâtre, semée de carrés blancs répartis également.
3. **Empreintes.** Ellipses propres, sans bourrelet, miettes ni fond tassé.
4. **Contact.** Rochers, troncs et dalle coupent la neige net, sans congère ni creux.
5. **Cohérence.** Arbres en feuilles d'été, sans charge de neige.

**À garder :** ombres bleues, calottes sur les rochers, sol abrité sous la dalle.

### `neige-fonte`

L'image de météo la plus crédible.

1. Taches de neige en peau de léopard, à bord flou ; la fonte réelle laisse un bord mince, translucide et déchiqueté, plus tenace à l'ombre et au nord.
2. Blanc uni : aucune nuance dans la neige, sans être brûlé pour autant (1 % clair à 224).
3. Flaque brune sans reflet, rivière laiteuse et plate.
4. Arbres en sucette, ciel vide.

**À garder :** répartition entre neige, herbe et galets.

### `orage`

1. **Éclair.** Il naît en plein ciel, sous les nuages. Zigzag d'épaisseur constante, branches détachées du tronc.
2. **Lumière.** Le nuage ne s'éclaire pas autour de lui ; le sol, lui, reflète du blanc pur, comme du métal ou de la glace.
3. **Contradiction.** Lueur orangée de couchant en bas à gauche et sur des feuilles.
4. **Ciel.** Nuages en bruit étalé, sans base ni volume.

La photo aurait un canal surexposé, un halo dans le nuage, un sol presque noir.
**À garder :** l'ambiance, le principe du sol mouillé.

### `aurore`

1. **Exposition.** Le sol enneigé turquoise est plus clair que le ciel. Une aurore éclaire faiblement ; la neige doit rester sous le rideau.
2. **Ombres.** Les ombres d'arbres sont **vertes** et découpées : l'ambiance verte remplit ce que la lune n'éclaire pas.
3. **Trame.** Bas du rideau en grain grossier.
4. **Étoiles.** Même taille, même éclat, points carrés.
5. **Eau.** Ruban sombre sans reflet de l'aurore.

**À garder :** forme des rideaux et passage du vert au violet.

### `halo`

1. Soleil réduit à une pastille blanche sans éblouissement.
2. Intérieur de l'anneau pas plus sombre que l'extérieur ; c'est pourtant ce qui signe un vrai halo.
3. Anneau trop régulier ; il devrait se renforcer et s'effacer avec le voile de cirrus.
4. Bord de neige de la dalle en ruban dentelé, texture de pierre étirée, bande grise à l'horizon.

**À garder :** rayon de 22° et faux soleils.

### `arc-en-ciel`

1. Pas de rideau de pluie ni de ciel sombre derrière. Un arc se photographie sur un nuage noir, avec un premier plan au soleil.
2. La bande sombre d'Alexandre, entre les deux arcs, ne se voit pas.
3. Sol nu brun-rouge qui évoque Mars ; nuages gris flous.

**À garder :** ordre des couleurs, second arc inversé, flaques.

### `meteorite-cratere`

1. Herbe verte intacte dans le cratère.
2. Braises en losanges orange, comme des confettis.
3. Disque d'eau plat et propre au fond ; arbre planté dedans.
4. Fumée : une tache bleu sombre, molle, sans volutes.
5. Aucun éjecta, bloc, rayon de terre ni herbe couchée ou brûlée.
6. Trame croisée dans les ombres.

**À garder :** relief du cratère, galets, ombres.

---

## 3. Ouverture (`ouverture/iter-2`)

### `1-espace`

1. **Côtes en escalier** : la frontière terre-mer est un test net par pixel. C'est le premier plan du jeu et c'est là que l'œil va.
2. **Étoiles** nombreuses et alignées sur une grille. Une photo exposée pour la Terre éclairée n'en montre presque aucune.
3. **Océan** en aplat, sans reflet étalé du soleil.
4. **Nuages** étirés et flous, ombre portée presque invisible.

**À garder :** mince limbe bleu, terminateur chaud.

### `3-surface`

L'image la plus proche d'une photo.

1. Trame régulière et marches horizontales dans les nuages.
2. Arbres en dômes sombres identiques.
3. Piles du pont à intervalle constant.
4. Teinte jaune-vert générale et vignettage appuyé.

**À garder :** scintillement du soleil, hauts-fonds turquoise, perspective aérienne.

### `5-goutte`

1. **La goutte ne montre pas la même mer.** Dedans, l'eau est sombre ; derrière, elle est pâle. Les collines manquent aussi.
2. Ni éclat ponctuel du soleil, ni bord réfléchissant net.
3. Sphère parfaite, gouttes satellites clonées.
4. Le flou du fond garde un motif de mosaïque.

Cause de la mer sombre : `bead()` appelle `world(..., fine = false)`. Dans `water_color()`, ce mode remplace le ciel réfléchi par une couleur constante, et les collines sont cherchées en 34 pas au lieu de 130.
**À garder :** image inversée correcte, profondeur de champ.

### `sheet.jpg`

Suite cohérente et bon rythme de distances. Deux ruptures : nuages en bandes vers 27,6 s ; collines derrière les ruines absentes vers 45,4 s. La partie microscope est solide.

---

## 4. Créatures et locomotion

### `locomotion/film-1`, `film-2`, `film-3`, `hexapode`

1. **Lumière.** Tout tient entre 48 et 174. Aucun noir sous le ventre, aucun éclat sur l'œil ou la peau.
2. **Matière.** Peau d'argile mate. Le vrai shader (`creature/shaders/skin.gdshader`) existe et n'est pas utilisé.
3. **Géométrie.** Cuisses et bras collés au tronc avec une ligne d'intersection dure ; membres en tubes ; cassure à la base de la queue du bipède.
4. **Sol.** Bruit flou à deux teintes ; pierres lisses ; touffes rares et identiques.
5. **Contact.** Empreintes en taches brunes collées, sans relief.
6. **Yeux.** Billes noires sans paupière, iris ni reflet.
7. **Ciel.** Dégradé gris, bande plus sombre sous l'horizon.

**À garder :** poses lisibles, appuis et ombres portées justes.

### `creature-maillage`

Rendus de diagnostic : la matière n'y est pas jugée.

1. Corps en tonneau, pattes en tubes, bourrelets réguliers le long de l'échine.
2. Pas de relief d'omoplate, de bassin ni de masses musculaires : la recherche anatomique ne se voit pas encore dans la silhouette.
3. Facettes sur les membres, museau minuscule.
4. `pli-graine3` : aisselles effondrées et pieds fusionnés dès 20° de flexion par os.

Aucun shader ne rattrapera ces volumes.

### `creature-peau`

L'asset le plus photographique du dépôt.

1. Écailles en pyramides à facettes, de taille presque égale, sans recouvrement.
2. `wide1` : rides trop profondes et régulières, effet d'écorce.
3. `wide0` : brillance d'amphibien trop uniforme.
4. `macro0` et `macro1` sous-exposés (médianes 22 et 43).
5. Pieds en moignons, paupières sans épaisseur.

**À garder :** motifs, lumière qui traverse la peau, œil.

---

# Conclusions

## 1. Les 15 corrections, classées par gain rapporté au coût

### 1. Rendre au paysage ses noirs et ses blancs
- **Vu dans :** `troisieme-personne`, `vestige`.
- **Cause probable :** `landscape_proof.gd` l. 213-241, `shaders/mist.gdshader` l. 6. Exposition haute, brume, halo `SOFTLIGHT` et contraste s'additionnent.
- **Correction :** `tonemap_exposure` 1,15 → **0,95** ; `strength` de brume 0,05 → **0,025** ; halo en `SCREEN`, seuil HDR **1,0**, `glow_bloom` **0** ; `adjustment_saturation` 1,08 → **1,0**. Cible : 1 % sombre entre 5 et 12, moins de 0,5 % de pixels au-dessus de 248.
- **Coût :** 0 ms. **Dossier :** `godot/landscape`.

### 2. Refaire le pied et la forme de l'herbe
- **Vu dans :** `echelle-petite`, `traces-de-pas`, `troisieme-personne`.
- **Cause probable :** `shaders/grass.gdshader` l. 51 et 72-77, `cover.gd` l. 55-58. Le pied est assombri par l'albédo, l'occlusion, l'ombre de contact et l'ombre portée ; il n'est enfoncé que de 15 mm.
- **Correction :** enfoncement 0,015 → **0,04** ; albédo du pied 0,40 → **0,65**, fondu vers la couleur du sol sur les 15 % bas ; `AO` 0,22 → **0,50** ; `AO_LIGHT_AFFECT` 0,65 → **0,20**. 10 à 15 % de brins morts, 5 % couchés, trois longueurs de touffe. Largeur minimale à l'écran : **1 pixel interne**, en réduisant le nombre de brins d'autant. Lit « shade » : largeur 0,018 → **0,009**, deux segments.
- **Coût :** +0,1 à 0,3 ms. **Dossier :** `godot/landscape`.

### 3. Remettre les arbres à l'échelle
- **Vu dans :** `feuillage`, `echelle-grande`.
- **Cause probable :** `cover.gd` l. 21-25 (`card` 0,56 et 0,50) ; `shaders/foliage.gdshader` l. 84-93, où `open` assombrit l'albédo, la transmission, le spéculaire et l'occlusion.
- **Correction :** recomposer l'atlas pour que chaque carte porte **4 à 6 petits rameaux** au lieu d'un grand : l'échelle est divisée par deux sans un triangle de plus. Plancher de `open` 0,34 → **0,60** ; ne le garder que sur `AO` et `BACKLIGHT`. Ajouter environ **15 %** de lumière du ciel transmise dans `leaf_light.gdshaderinc`. Regrouper les arbres en bosquets, avec jeunes pousses. Isoler la cause des cartes grises en coupant tour à tour brume, spéculaire et imposteurs.
- **Coût :** 0 à +0,3 ms ; compenser au besoin en ramenant les imposteurs de 82 à 65 m. **Dossier :** `godot/landscape`.

### 4. Mettre la vraie peau sur la créature qui marche
- **Vu dans :** `film-1` à `film-3`, `hexapode`.
- **Cause probable :** `locomotion/shaders/hide.gdshader` (`SSS_STRENGTH = 0`, rugosité 0,62 à 0,82) à la place de `creature/shaders/skin.gdshader` ; union dure des membres.
- **Correction :** brancher `skin.gdshader` et l'œil de `creature_proof` ; fondre la racine des membres sur **25 à 35 %** de leur rayon ; variation de rugosité de **0,35 à 0,75** ; rétablir un noir sous le ventre (occlusion de rayon 0,3 m, ambiance réduite d'un tiers).
- **Coût :** +0,8 à 1,5 ms pour une créature proche, à mesurer ; version allégée au-delà de 8 m. **Dossiers :** `godot/creature`, `godot/locomotion`.

### 5. Une pluie fine et des impacts qui s'amortissent
- **Vu dans :** `pluie-flaques`.
- **Cause probable :** `weather/shaders/rain.gdshader` l. 22 et 33, `splash.gdshader`, `wx_rings` dans `common.gdshaderinc`, `ground.gdshader` l. 99.
- **Correction :** largeur 8 mm → **2 mm**, avec au moins un pixel à l'écran et une opacité réduite d'autant ; longueur **0,13 à 0,17 m** (8 à 10 m/s pendant 1/60 s) ; `ALPHA` 0,34 → **0,12** ; 3 à 4 fois plus de gouttes proches et une nappe lointaine. Anneaux : 2 à 3 rides, rayon et force tirés au sort (facteur 3), amortissement en 0,4 s, normale 0,55 → **0,20**. Éclaboussures en courts traits flous, visibles à moins de 6 m.
- **Coût :** +0,1 à 0,2 ms. **Dossier :** `godot/weather`.

### 6. Une neige avec du relief, pas du plâtre
- **Vu dans :** `neige-traces`, `neige-fonte`, `halo`.
- **Cause probable :** `weather/shaders/ground.gdshader` l. 28-30, 115 et 126-130 ; soleil bas (1 ; 0,56 ; 0,36) dans `renderer.gd` l. 217.
- **Correction :** soleil bas vers **(1 ; 0,72 ; 0,52)** sur la neige ; ondulation du vent à deux échelles (0,4 m et 3 m). Éclats plus petits qu'un pixel, tirés selon la demi-direction entre vue et soleil, **dix fois moins nombreux**, éteints à l'ombre. Empreinte : bourrelet de **15 à 20 %** de la profondeur, fond plus rugueux, bord cassé par un bruit. Congère de **10 à 25 cm** au pied des objets. Bord de fonte découpé par un bruit fin plutôt qu'un fondu.
- **Coût :** +0,1 à 0,2 ms. **Dossier :** `godot/weather`.

### 7. Une mousse qui ne s'étire plus
- **Vu dans :** `vestige`.
- **Cause probable :** `shaders/solid.gdshader` l. 85-86, projection `world.xz * 0.9 + world.y * 0.4`.
- **Correction :** projection sur trois axes, exposant **4** ; densité × `smoothstep(0,2 ; 0,7 ; normale.y)` ; coulures sombres sous les arêtes ; éboulis instanciés au pied des murs.
- **Coût :** +0,05 à 0,1 ms. **Dossier :** `godot/landscape`.

### 8. Une vraie rive
- **Vu dans :** `traces-de-pas`, `echelle-grande`.
- **Cause probable :** `shaders/water.gdshader` l. 104-106 (`edge` sur 35 mm), bande mouillée régulière dans `terrain.gdshader`.
- **Correction :** `edge` 0,035 → **0,12**, modulé de ±50 % par un bruit ; bande mouillée irrégulière de **10 à 40 cm**, albédo × **0,55**, rugosité **0,25** ; cordon de brindilles et feuilles déjà en stock ; écume seulement aux obstacles et dans le courant.
- **Coût :** +0,05 à 0,1 ms. **Dossier :** `godot/landscape`.

### 9. Une nuit qui reste la nuit
- **Vu dans :** `aurore`.
- **Cause probable :** `weather/renderer.gd` l. 229-230 (ambiance 2,6, exposition 1,7) ; `weather/shaders/sky.gdshader` l. 129-132 et 192.
- **Correction :** ambiance nocturne 2,6 → **1,0** ; exposition 1,7 → **1,2** ; vert ambiant (0,02 ; 0,14 ; 0,07) → **(0,008 ; 0,03 ; 0,018)**. Étoiles : éclat en loi de puissance, 90 % sous le quart du maximum, taille d'un pixel, douces. Rideau : bruit bleu ou flou léger de la passe demi-résolution. Reflet dans l'eau. Cible : neige sous la luminance du rideau.
- **Coût :** 0 à +0,1 ms. **Dossier :** `godot/weather`.

### 10. Un seul ciel pour tout le jeu
- **Vu dans :** `orage`, `arc-en-ciel`, `halo`, `neige-fonte`.
- **Cause probable :** `weather/shaders/sky.gdshader` : dégradé à deux couleurs et nuages 2D, alors que `landscape` a un dôme de cumulus en volume.
- **Correction :** dans ce lot, isoler les phénomènes (aurore, halo, arc, éclair) dans un fichier à inclure, sans fond de ciel. Halo : intérieur assombri de **8 à 12 %**, anneau modulé par le voile, éblouissement large autour du soleil. Arc : fond assombri de **30 %**, bande d'Alexandre à **−10 %**. Le raccord au ciel du paysage se fait à l'intégration.
- **Coût :** +0,1 ms. **Dossier :** `godot/weather`, puis intégration.

### 11. Un éclair qui sort du nuage
- **Vu dans :** `orage`.
- **Cause probable :** `weather/renderer.gd` l. 217-218, 230 et 247-250, et la construction de l'éclair.
- **Correction :** départ **au-dessus de la base** du nuage ; largeur de 1 à **0,3** du haut vers le bas ; branches partant d'un sommet du tronc, à 30 % de son éclat ; lueur dans le nuage sur **15 à 20°**. Couleur chaude du soleil à **0** quand l'orage vaut 1. Lumière d'éclair 2,2 → **1,2** ; rugosité du sol mouillé au moins **0,25** hors flaques.
- **Coût :** 0 ms. **Dossier :** `godot/weather`.

### 12. Effacer la trame et montrer les empreintes
- **Vu dans :** `traces-de-pas`, `meteorite-cratere`.
- **Cause probable :** occlusion en qualité `LOW` à demi-résolution (`landscape_proof.gd` l. 131) et bruit de `contact_shadows.gd` (hypothèse : couper l'un puis l'autre pour trancher). Empreintes : seule la normale change (`terrain.gdshader` l. 148).
- **Correction :** occlusion `MEDIUM` ou une passe de flou de plus ; puissance de contact 0,5 → **0,35**. Empreinte : albédo × **0,75** en terre humide, fond plus lisse, bourrelet clair, `print_depth` 0,045 → **0,07**.
- **Coût :** +0,2 à 0,3 ms. **Dossier :** `godot/landscape`.

### 13. Des écailles bombées et variées
- **Vu dans :** `creature-peau/wide2`, `close2`, `macro2`, `wide1`.
- **Cause probable :** `creature/shaders/skin.gdshader` l. 107-113 : le relief suit la distance au bord d'une cellule de Voronoï, donc des plans qui se coupent en arêtes, et `plate_edge` 0,25 occupe presque toute l'écaille.
- **Correction :** distance au bord lissée (minimum doux, **k = 0,08**) ; `plate_edge` 0,25 → **0,10** ; taille × **0,4** au museau et aux articulations, × **1,6** sur le dos ; inclinaison de **5 à 8°** vers l'arrière pour simuler le recouvrement ; rides de `wide1` réduites de **40 %**.
- **Coût :** 0 à +0,1 ms. **Dossier :** `godot/creature`.

### 14. Corriger les plans d'ouverture
- **Vu dans :** `1-espace`, `5-goutte`, `3-surface`.
- **Cause probable :** `opening/world.gdshaderinc` (`h > 0.0` pour la côte, `fine = false` pour la goutte), `world.gdshader` l. 8-19 (grille d'étoiles), `drop.gdshader`.
- **Correction :** côte fondue sur **1,5 pixel** ; étoiles × **0,1** dès que la Terre éclairée entre dans le champ ; reflet solaire élargi sur l'océan. Goutte principale avec `fine = true`, ou au moins le ciel de `air()` ; éclat solaire visible ; aplatissement de **3 à 5 %** ; satellites variés. Nuages : bruit bleu par image et accumulation. Vignettage 0,34 → **0,18**.
- **Coût :** hors budget de jeu ; la goutte peut coûter +2 à 4 ms pendant quelques secondes, à mesurer. **Dossier :** `godot/opening`.

### 15. Un cratère qui a vraiment explosé
- **Vu dans :** `meteorite-cratere`.
- **Cause probable :** `weather/shaders/ground.gdshader` l. 138, `renderer.gd` (fumée), semis d'herbe de `test_ground.gd`, qui ignore l'impact.
- **Correction :** aucune herbe sous **1,5 rayon**, herbe brûlée et couchée jusqu'à **2,5** ; 30 à 60 blocs et des rayons de terre jusqu'à **4 rayons** ; braises de moins de 2 cm, éclat divisé par **3**, éteintes en une minute ; fumée découpée par un bruit animé ; eau trouble, qui n'arrive qu'après la pluie.
- **Coût :** +0,1 à 0,2 ms, événement rare. **Dossier :** `godot/weather`.

**Budget.** Le profil élevé était mesuré à 13,17 ms en moyenne et 15,62 ms au 99e centile, sur une machine chargée et avant les derniers changements. Les corrections 2, 3, 7, 8 et 12 ajoutent 0,4 à 1,1 ms, la créature jusqu'à 1,5 ms : au pire, on dépasse 16,7 ms au 99e centile. Il faut donc **remesurer avant de commencer** et garder prêtes les compensations : imposteurs plus tôt, ombre d'herbe plus courte, éclairage global à demi-résolution.

## 2. Ce qui est déjà au niveau

- Le dôme de cumulus précalculés et la perspective aérienne du paysage.
- Le soleil bas à contre-jour et la composition d'`echelle-grande`.
- La mer, le scintillement et les hauts-fonds de `3-surface`.
- La peau, ses motifs et l'œil dans `creature-peau`.
- Les ombres bleues sur la neige et la répartition de `neige-fonte`.
- Les flaques qui suivent le relief.
- Les matières de litière et de galets.
- Le dessin des vestiges et leur occupation par la végétation.
- Les ombres et les appuis des créatures en marche.

Ces points servent de référence : une correction qui en dégrade un est à annuler.

## 3. Ce qu'il ne faut pas faire

- **Masquer par l'objectif** : aberration chromatique, reflets d'objectif, grain fort, vignettage lourd, flou de mouvement.
- **Flou de profondeur marqué en jeu**, sauf à l'échelle d'une très petite créature et dans les cinématiques.
- **Rayons de soleil permanents.** Ils sont rares et dépendent de la brume.
- **Tout rendre mouillé et miroitant** sous la pluie, ou semer des éclats partout sur la neige.
- **Pousser la saturation ou l'orange et bleu** pour « faire cinéma ».
- **Augmenter la netteté** de FSR 2 pour compenser l'herbe : cela durcit l'escalier.
- **MSAA 4x avec FSR 2, reflets planaires, SSIL hors ultra, nuages en volume temps réel** sans mesure qui les justifie.
- **Passer aux textures 4K.** Le défaut vient de l'échelle, de la projection et du contact, pas de la définition.
- **Polir les arbres, le ciel et le sol d'essai de `godot/weather`.** Ils seront remplacés par ceux du paysage.
- **Corriger l'anatomie au shader.** Un corps en tonneau reste un tonneau avec de belles écailles.

## 4. Quatre lots indépendants

| Lot | Dossiers, en exclusivité | Corrections | Preuve attendue |
|---|---|---|---|
| **A. Paysage** | `godot/landscape` | 1, puis 2, 3, 7, 8, 12 | les six vues `paysage-2` refaites, niveaux mesurés, temps par image |
| **B. Météo** | `godot/weather` | 5, 6, 9, 10 (phénomènes seuls), 11, 15 | les huit vues `meteo` refaites avec FSR 2 ou TAA activé |
| **C. Créature** | `godot/creature`, `godot/locomotion`, `crates/creature_mesh` | 4, 13, puis épaules, bassin et plis | les trois films avec la vraie peau, coût par créature |
| **D. Ouverture** | `godot/opening` | 14 | les cinq plans et `sheet.jpg` refaits, continuité à 45,4 s |

Règles communes :

- Le lot C attend que l'agent qui modifie `godot/locomotion` ait rendu son travail.
- Le lot B lit les textures de `godot/landscape/textures` sans les modifier ; le lot A n'en change ni le nom ni le format. Le nouvel atlas de rameaux porte un nouveau nom.
- `project.godot` reste à l'orchestrateur.
- Mêmes caméras et mêmes graines qu'aujourd'hui, pour comparer avant et après.
- Une seule mesure de performance à la fois sur la machine, sinon les temps ne valent rien.

**Étape suivante, par un seul agent :** poser la créature du lot C dans le paysage du lot A, sous la météo du lot B. C'est cette image-là, et non les quatre preuves séparées, qui dira si le jeu est photoréaliste.
