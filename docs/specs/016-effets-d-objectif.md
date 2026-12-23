# Spec 016 : effets d'objectif

Origine : essai de Tom du 22/12 au soir (`docs/propositions/retours-tom-2212-soir.md`, « Rendu »). Joué en « ultra », il n'a perçu aucun effet d'objectif. Direction : `dir-monde`. Statut : à faire.

## But

L'image du monde doit avoir l'air filmée par un vrai objectif : mise au point, flou de bougé, défauts optiques légers. Chaque effet se voit sans gêner le jeu, a son réglage dans les options vidéo, et arrive avec son coût mesuré.

## État des lieux (23/12, 1 h)

| Effet | Aujourd'hui | Où |
|---|---|---|
| Profondeur de champ | existe (loin, et près quand la créature est petite) ; trop discrète | `landscape_proof.gd` (`_lens`, profils) |
| Halo des hautes lumières | existe (`glow_intensity` 0,3, `glow_bloom` 0) ; trop discret | `landscape_proof.gd` (`_environment`) |
| Vignettage | existe, réglage « Bords assombris » | `grade.gd`, `shaders/grade.gdshader` |
| Grain | existe, réglage « Grain de l'image » | idem |
| Flou de mouvement | absent (pas d'effet intégré au moteur en 4.8 : à vérifier dans la doc, sinon passe d'image sur les vecteurs de mouvement) | - |
| Aberration chromatique | absente | - |
| Reflets d'objectif (soleil dans le champ) | absents | - |

## Règles

1. **Recherche d'abord** (`/reference`) : une fiche `docs/references/objectif.md` avec des photos et des images de film réelles pour chaque effet (ce qu'un 35 mm ouvert fait au premier plan et au fond, l'ampleur réelle d'une frange colorée, d'un halo, d'un flou de filé), et les valeurs physiques qui en découlent. Aucun réglage « au jugé ».
2. **Profondeur de champ** : mise au point sur la créature du joueur ; flou du fond et du premier plan lisible en « élevé » et « ultra » ; jamais de flou sur la créature ni sur ce avec quoi elle agit (plante mangée, proie, gîte). Plus marquée quand la créature est petite (échelle macro), plus faible en course.
3. **Flou de mouvement** : par pixel, sur les vecteurs de mouvement, obturateur à 180° au plus ; coupé à l'arrêt ; la créature du joueur reste nette. Vérifier qu'il ne dégrade pas FSR 2.
4. **Aberration chromatique** : frange aux bords seulement, nulle au centre, d'un à deux pixels au plus en 1080p ; dans la passe d'image existante (`grade.gdshader`), pas de passe en plus.
5. **Halo et reflets** : halo réglé sur les fiches (soleil, reflets de l'eau, neige) ; reflets d'objectif seulement quand le soleil est dans le champ, discrets, masqués par le décor.
6. **Vignettage et grain** : revoir leur force sur la fiche ; ils existent.
7. **Un réglage par effet** dans les options vidéo (liste de `landscape_proof.gd`), valeur par défaut selon le profil ; flou de mouvement et aberration peuvent être coupés seuls. L'interface n'est jamais touchée par ces effets (la passe reste sous l'interface).
8. **Coût** : chaque effet nouveau ou renforcé est chiffré au banc (`scripts/perf-bench.sh`, lignes `PASS`) et inscrit dans la file de `docs/studio/perf.md`. Budget de l'ensemble des effets d'objectif : 1,5 ms en « élevé » sur la RTX 3060 Ti en 1080p ; au-delà, l'effet est allégé ou réservé à « ultra ».

## Critères d'acceptation

- Sur une paire de captures au même point de vue (effets coupés / effets par défaut en « élevé »), chaque effet est reconnaissable sans agrandir l'image, **sauf les reflets d'objectif** ; le `juge` le confirme contre la fiche de référence (deux itérations au plus). Amendé le 23/12 (provisoire, à valider par Tom) : le producteur veut des reflets presque invisibles, ce qui contredit ce critère ; ils se prouvent par une différence d'images. La profondeur de champ peut rester discrète là où tout est entre la créature et 60 m.
- La créature du joueur est nette dans toutes les captures, à l'arrêt comme en course.
- Chaque effet a sa ligne dans les options vidéo et s'éteint seul ; captures à l'appui.
- Coût de chaque effet noté ; total ≤ 1,5 ms en « élevé ».
- `bash scripts/tour.sh` : PASS, 0 erreur ; `scripts/verify.sh` : PASS.

## Ce qu'on ne fait pas

- Pas d'effet sur l'interface, les menus, la Trame ni la phase cellule (autre rendu).
- Pas de distorsion de l'image (barillet), pas de salissures d'objectif, pas de flou de mouvement de caméra seule sans vecteurs par pixel.
- Pas de montée de version du moteur ni de plugin tiers sans accord de Tom ; tout code repris passe par `/emprunt`.

## Avancement (23/12, 3 h) : codé, jugé « à corriger », non commité

Patch : `out/essaim/dir-monde/objectif/effets-d-objectif-tout4.patch` (s'applique sur HEAD ; code, fiche `objectif.md` et page `docs/monde/effets-d-objectif.md`). Les sept effets tournent, chacun avec sa clé vidéo (`dof`, `glow`, `flare`, `motion_blur`, `fringe`, `vignette`, `grain`). Godot 4.8 n'a pas de flou de mouvement intégré : il est écrit sur les vecteurs de mouvement, après FSR 2.

| Critère | État |
|---|---|
| Créature nette | tenu à l'arrêt ; en course, non prouvé |
| Effets reconnaissables | tenu, sauf franges « à peine » et profondeur de champ presque invisible sur la rive |
| Franges de 2 px au plus | **non** : 3,2 px au coin ; `FRINGE` de 0,0015 à 0,0009 dans `grade.gd` |
| Jugé en « élevé » | **non** : paires prises en « ultra », à refaire |
| Chaque effet s'éteint seul, captures | bords assombris et grain coupés ensemble seulement |
| Coût, 1,5 ms au plus | non mesuré |
| `verify` | non passé |

À voir aussi : nuit, sous l'eau, petite créature, soleil décentré.
