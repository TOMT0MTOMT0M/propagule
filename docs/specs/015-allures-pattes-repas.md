# Spec 015 : pattes au repos, vitesse, manger et boire

Origine : essai de Tom du 22/12 au soir (`docs/propositions/retours-tom-2212-soir.md` : « Pattes et sons de pas », « Déplacement », « Animations »). Direction : `dir-creatures`. Statut au 23/12, 4 h 30 :

- **Lot 1, pattes au repos : fait** (`4c4f186`), dans la DLL de 3 h 03 et prouvé par la ronde (`414768f`).
- **Lot 2, vitesse : fait** (`077582b`), même DLL, même preuve. Décision 95 à valider par Tom.
- **Lot 3, manger et boire : écrit, pas fini.** Pose, geste, peau et film commités ; restent la DLL, le branchement sur la rive (`dir-jeu`), le `juge`, la pose des échasses qui boivent. Limites : `docs/systemes/creatures-manger-et-boire.md`.

## But

Un corps immobile se tient tranquille, un corps de 18 kg ne court pas à 50 km/h, et manger ou boire se lit comme un geste d'animal : la bouche va à ce qu'elle prend.

## État des lieux (23/12)

- La pose se calcule en Rust (`creature_mesh::rig`, exposée par `BodyRig`) ; `godot/locomotion/rig.gd` garde le même calcul en repli. **Toute règle de pose se change des deux côtés**, et le côté Rust n'arrive en jeu qu'avec une DLL refaite par `dir-technique` (ligne dans `docs/studio/pont.md`).
- À l'arrêt, une patte se replace sans cesse : chaque replacement émet `footfall`, que le son et les traces prennent pour un pas.
- Quadrupède hérité de 18,4 kg : sprint à 13,8 m/s (`creature_core::capabilities`, `tuning.rs`).
- Manger et boire : le corps baisse la tête sur place, raide, parfois à plusieurs mètres de l'eau (parcours de 0 h 32).

## Règles

### Lot 1 : pattes au repos

1. Une patte posée reste **verrouillée** tant que son écart à sa place de repos reste sous un seuil (part de la longueur de patte) et que le corps ne se déplace ni ne tourne. Le seuil de départ est plus grand que le seuil de retour (hystérésis) : pas d'aller-retour.
2. À l'arrêt, une seule patte se replace à la fois, et au plus une fois : après un replacement elle ne repart pas avant que le corps ait bougé.
3. `footfall` n'est émis que pour un **vrai pas** : la patte a quitté le sol, parcouru plus d'une distance minimale (part de la foulée) et retombe avec une vitesse d'impact. Un recalage sous ce seuil ne s'entend pas et ne laisse pas de trace.
4. Même règle en Rust et en GDScript ; `--rig=both` reste sous 2 mm hors départ.

Acceptation : au banc, sept corps immobiles pendant 20 s sur sol en pente et sur sol plat : chaque patte se replace une fois au plus, puis zéro `footfall` et aucune patte qui bouge de plus de 2 mm (sur sol plat ; quelques centimètres tolérés, sans bruit, après un arrêt net en pente) ; en marche, le nombre de `footfall` par cycle est inchangé. Test Rust de la règle. Film court regardé (arrêt après une course, demi-tour sur place).

### Lot 2 : vitesse

1. Page système et décision provisoire d'abord (`docs/systemes/creatures-pose-et-allures.md`, `docs/propositions/decisions.md`) : la loi qui lie masse, longueur de patte et vitesse de pointe, avec ses repères réels (décision 86 : la science informe, le plaisir décide).
2. Cible : le corps hérité de 18 kg reste vif (sprint nettement au-dessus de la croisière) sans dépasser l'ordre de grandeur d'un animal de sa taille ; les rapports entre corps (un grand corps à longues pattes court plus vite) sont gardés ; les chasseurs gardent leur marge sur le joueur (bornes de la Donne, spec 012).
3. Règle en Rust seulement (`creature_core`), déterministe, tests de capacités mis à jour ; rien de réglé côté Godot.

Acceptation : tableau avant/après des sept corps de banc et du corps hérité (marche, croisière, sprint, saut) dans la page système ; tests Rust verts ; `reviewer` contre cette spec.

### Lot 3 : manger et boire

1. Fiche `/reference` d'abord (animaux réels qui broutent, arrachent, lapent, aspirent).
2. Le geste part de la **bouche** : le cou et le tronc amènent la bouche au contact de la nourriture ou de l'eau (point donné par la rive) ; si la bouche ne peut pas l'atteindre, le corps avance ou fléchit les pattes avant, il ne mime pas dans le vide.
3. Manger : saisie, traction ou arrachement, mastication visible à la mâchoire et à la gorge, tête qui se relève pour avaler et regarder autour. Boire : selon la bouche, laper ou aspirer, gorge qui pulse, rides à la surface (signal vers `dir-monde`), tête relevée entre deux prises.
4. Le geste dépend du corps (cou long, tête basse, mât, siphon) : calculé, pas une animation par corps.
5. Signaux pour le son (`bite`, `chew`, `gulp`, `lap`) convenus avec `dir-son`.

Acceptation : planche et film de trois corps différents qui mangent et boivent, jugés par le `juge` (deux itérations au plus) ; la bouche touche la cible sur chaque image de prise.

### Lot 3, découpage et contrat (23/12)

Trois couches, un sens unique : le **geste** décide où va la bouche et quand elle prend ; la **pose** l'y amène ; la **peau** ouvre la gueule et fait descendre la gorgée.

**Pose** (`rig.gd` et `creature_mesh::rig`, mêmes règles des deux côtés ; pont `BodyRig`)

- Entrées de `rig.gd` : `mouth_rest` (point de la bouche au repos, repère du corps), `mouth_bone` (os qui la porte), `mouth_target` (point du monde, `Vector3.INF` = rien), `mouth_weight` (0 à 1).
- Sorties : `mouth_at` (la bouche dans le monde, à chaque image, même sans cible) et `mouth_gap` (distance à la cible, `INF` sans cible).
- Dans l'ordre, chacun ne prend que ce que le précédent n'a pas pu : la tête et le cou descendent ; le tronc pique ; la ceinture avant s'abaisse, pattes avant pliées, pieds plantés. Aucun os ne s'allonge, aucun pied ne glisse, le tronc ne touche pas le sol.
- À poids 0, la pose est exactement celle d'aujourd'hui.
- Pont : `BodyRig.reach(rest: Vector3, bone: int, target: Vector3, weight: float)` avant `advance`, `mouth() -> PackedFloat32Array` (x, y, z, écart). DLL sans `reach` : le corps garde le geste d'avant (tête baissée par le regard).

**Geste** (`godot/locomotion/feeding.gd`, une machine d'états par corps, aucune règle de jeu)

- `Creature.feed(kind, at)` à chaque image tant que l'action dure, `kind` parmi `&"tendre"`, `&"dur"`, `&"chair"`, `&"eau"`, `at` le point visé dans le monde (surface de l'eau comprise) ; `Creature.stop_feeding()` finit la mastication et relève la tête.
- Suite : regarder, descendre (en cloche, ralentie avant le contact), toucher, prendre, tirer, relever, mâcher, avaler, surveiller. Boire : laper, aspirer ou puiser selon la bouche. Rythmes tirés de la masse, règles 1 à 15 de `docs/references/manger-et-boire.md`.
- Une prise n'a lieu que si `mouth_gap` est sous 3 cm (ou 2 % de la hauteur de hanche s'il est plus grand). Sinon le geste attend et `Creature.feed_step()` rend la direction du pas à faire (nulle si la bouche touche).
- Signal `Creature.fed(step: StringName, at: Vector3)` : `bite`, `chew`, `lap`, `swallow`, `lift`. Un signal par instant visible, jamais sans contact pour `bite` et `lap`.

**Peau** (`skin.gdshader`, `living_skin.gd`) : `jaw` (ouverture et décalage de côté, autour du fond de la fente) et `gulp` (place et force du renflement le long de la gorge), nuls hors repas.

La rive (`shore_stage.gd`, `dir-jeu`) appelle `feed`, suit `feed_step` et relie `fed` au son et aux rides.

## Ce qu'on ne fait pas

- Les garde-fous des sons de pas (volume, aigus, délai par patte) : `dir-son`.
- Les règles de faim et de soif, la place de l'eau et des plantes : `dir-jeu`.
- Collisions et traversée du relief : spec 014.

## Preuve

Barreaux 0, 1 et 4 de `docs/technique/echelle-de-preuve.md`, puis `bash scripts/verify-commit.sh` et la planche ou le film regardé.
