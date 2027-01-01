# Les ailes en tissu

Entrée : [creatures.md](creatures.md). Référence animale : [ailes-repliees.md](../references/ailes-repliees.md).

## Ce qui s'affiche

- **Ailes** (membrane sur un membre qui se divise en rayons) : une étoffe simulée à chaque image.
- **Nageoires et palmures** : une nappe pondérée sur les os, comme Rust la donne (`creature_mesh/src/veil.rs`, shader `veil.gdshader`).

Visuel seulement : le vol lui-même est calculé en Rust (`crates/godot_bridge/src/aloft.rs`) et ne dépend pas de la toile.

## La chaîne

| Fichier | Rôle |
|---|---|
| `godot/locomotion/wing_pose.gd` | où **doivent** aller épaule, coude, poignet et rayons (`pose`) |
| `godot/locomotion/veil_cloth.gd` | où ils vont **vraiment** : `aim` puis `solve` (`_bend_rays`, `_stretch`, `_tie`, `_tether`, `_settle`, `_packed`, `_outside`, `_over`), `faults` |
| `godot/locomotion/veil_rig.gd` | toutes les ailes d'un corps : air, eau, sol (`advance`), os de rendu (`add_bones`, `write_bones`), `crossings` |
| `godot/creature/scripts/veil_sheet.gd` | découpe la nappe (`blocks`) et envoie les points au shader par une texture (`drape`) |
| `godot/creature/shaders/wing.gdshader` | plis, veines, contre-jour, eau |

Ordre par image (`creature.gd`, `_drape`) : le corps se pose, puis les voiles se posent contre lui.

## Comment ça marche

- **Repli** : l'éventail se ferme, puis le bras se plie en Z contre l'épaule. Fermée, l'aile devient une lame plissée contre le haut du flanc. L'aile arrière se range la première et s'ouvre la dernière.
- **Étoffe** : dynamique par positions, deux pas par image (liens, attache à longue portée, peau, sol à chaque pas) ; les liens ne résistent qu'à l'étirement. Les plis fins viennent de l'étoffe en trop.
- **Attache à longue portée** (`_tether`) : aucun point ne s'éloigne de ses deux bords ni du poignet de plus de 1,10 fois le repos. Unilatérale. Une attache qui saute de plus de `JUMP` en une image emporte sa toile, vitesse effacée.
- **Ordre en fin d'image** (`_settle`) : paquet, peau, longueurs, peau, puis une borne dure à 1,25. La peau et la longueur se contredisent près du poignet : ni l'une ni l'autre ne gagne tout à fait.
- **Ouverture** : les rayons quittent le paquet d'un bloc, la toile se libère de la base au bout.
- **Plané** : dièdre presque nul ; il ne revient qu'avec le battement ou le frein (`wing_pose.gd`, `_beaten`).
- **Repos** : une aile fermée dont rien ne bouge (moins de `STILL`) n'est résolue qu'une image sur deux.
- **Rayons** : raides à la racine, souples au bout.
- **Collisions** : capsules du corps (`flesh.gd`), échine, sol (un rayon physique sous le pli et le bout de chaque rayon), aile du dessous.
- **Air** : vent moins vitesse ; freiner gonfle la toile ; dans l'eau seul le fond compte.
- Les ailes se résolvent l'une après l'autre, l'arrière d'abord. Le repli en GDScript ne passe plus par deux fils : un défaut de Godot 4.8 peut y fermer le jeu (`docs/technique/gdscript-et-fils.md`).

## Voir et juger

Scène `godot/locomotion/veil_film.tscn` : quatorze vignettes (repos, dépliage, battement haut et bas, plané, contre-jour, piqué, cabré, contact vu de face, repli, sous l'eau, plané de profil et de trois quarts). Arguments : [bancs](creatures-bancs-et-planches.md).

Le journal donne quatre mesures :

- `VEIL_FAULTS` : pires défauts en mètres (sous la peau, au-delà de l'échine, sous le sol) et leur instant ;
- `VEIL crossed` : des rayons percent une autre aile (relevé toutes les 6 images dessinées) ;
- `VEIL uneven` : par vignette, écart en mètres entre une aile et le miroir de l'autre ;
- `VEIL cost` : millisecondes par image pour résoudre toutes les nappes ;
- `VEIL worst at` : où se trouve chaque pire défaut.

## Réglages (`veil_cloth.gd` sauf mention)

| Constante | Rôle |
|---|---|
| `ROWS` 10, `COLS` 5 | finesse de la nappe simulée |
| `SUBSTEPS` 2 | pas de toile par image |
| `REACH` 1,10 | longueur permise par l'attache à longue portée |
| `JUMP` 0,12 m, `STILL` 0,004 m | saut d'attache ; seuil de repos |
| `PLEATS` 6 | nombre de plis |
| `SKIN` 0,026 | écart à la peau (pour une hanche à 1 m) |
| `LAYER` 0,034, `RELIEF` | écart et maillage du relief de l'aile du dessous |
| `JOINTS` (`veil_rig.gd`) | rangs où un rayon ploie dans la peau |
| `HINGE` (`wing_pose.gd`) | pli transversal |
| `ACROSS` 36, `ALONG` 27 (`veil_sheet.gd`) | finesse du maillage affiché |

Raideur et traînée des rayons : dans `_bend_rays`. Apparence : entrée `veil` d'un préréglage de `skin_presets.gd`.

## État honnête (lot A3, non commité, jugé sur `out/essaim/dir-creatures/lot-a3/final/planche.png` et `lot-a3/vol-apres/planche.png`)

| Point | Avant | Après |
|---|---|---|
| Sous la peau (`skin`, film complet) | 1,97 cm | 1,37 cm ; cible de 0,5 cm **pas tenue** |
| Sous le sol (`ground`, rayons seuls) | 0 | 0 ; la toile elle-même n'est pas mesurée contre le sol |
| Étirement (`stretch`) | 1,41 | 1,69 ; **pas tenu**, et pire qu'avant |
| Coût moyen / p95 (machine partagée, bruité) | 25,2 / 29,4 ms | 18,8 / 23,8 ms ; **très au-dessus du budget** |
| Symétrie au toucher | une aile semblait dressée | vue de face : symétriques ; bout des ailes arrière à 13 cm d'écart |
| Plané et approche | ailes dressées en paquet | à plat ; de trois quarts lisibles, **de profil vues par la tranche, peu lisibles** |
| Dépliage | petit amas | une lame puis l'éventail ; lisible mais bref |
| Sous l'eau | sombre, quelques croisements | inchangé (2 relevés) |
| Sur la rive, dans le jeu | non vérifié | non vérifié |

**Pire étirement** (5,73 s, au galop, aile fermée) : une rangée de 4 cm contre le poignet, où la peau du corps écarte les deux rayons et la toile. Caché sous le paquet. **Cause des grands pics** (jusqu'à 7,9 au flanc pendant les essais) : `_part` poussait sans borne un point libre quand l'autre bout du fil était fixé sous la peau ; le déplacement est maintenant borné.

Les rangs 1 et 2 du flanc, contre l'épaule, ne comptent pas dans `stretch` : ils sont mesurés à part (`root`, 1,36 au pire).

Film : `lot-a3/vol-apres/film-vol.mp4` (vol complet), `lot-a3/final/film-depliage.webp`.

**Lot A5 (non commité, `out/essaim/dir-creatures/lot-a5/planche.png` et `film-planche.png`)** : plané en dièdre (19,5° devant, 3,4° derrière) ; de profil, de trois quarts et de face l'aile se lit ouverte et tendue, **la ligne « de profil vues par la tranche » ci-dessus est réglée** (de profil pur, les deux côtés se recouvrent). Contact et repli inchangés à l'œil.
Mesures : `skin` 1,38 cm, `stretch` 1,77 (contre 1,69, pas tenu), `root` 1,36, `ground` 0,28 cm ; coût moyen 18,4 ms, bruité. Non vérifié : virage appuyé, rive en jeu, `smoke.sh`.

## Solveur en Rust (lot A6)

La toile se résout par défaut en Rust (`VeilSolver`, voir [pont.md](../technique/pont.md)), sur le fil principal, une aile après l'autre, l'arrière d'abord. Le GDScript mesure la forme, vise les rayons, puis écrit le résultat aux mêmes endroits (`sheet`, `_at`, `ray`).

- **Réglage** : `static var rust` en tête de `veil_cloth.gd` ; `-- --veil=gdscript` ou `--veil=rust` l'emporte.
- **Repli automatique** sur le GDScript (plus lent, une aile après l'autre) : classe absente, `setup` ou `set_body` refusé, ou `step` vide (un avertissement, retour définitif pour cette aile).
- **À maintenir** : les deux solveurs ont les mêmes règles ; un réglage se change des deux côtés.

Mesures sur `veil_film` (corps 3, 4 ailes, 2701 images, machine partagée), planche `out/essaim/dir-creatures/lot-a6/planche.png` :

| | GDScript | Rust |
|---|---|---|
| Coût moyen / p95 / max (ms par image) | 13,74 / 19,63 / 49,12 | 0,63 / 0,82 / 12,66 |
| `skin` / `stretch` / `root` | 2,10 cm / 1,60 / 1,36 | 2,10 cm / 1,60 / 1,36 |

Les 17 vignettes sont identiques à l'œil. `skin` (2,1 cm, sous l'eau) et `stretch` restent au-dessus des cibles, dans les deux chemins.

Non vérifié : autres corps que le 3, ailes en jeu sur la rive, repli après un refus en cours de partie, `smoke.sh`.

## Reste à faire

- Peau et longueur près du poignet : donner aux capsules une sortie par le dehors, ou écarter l'attache de la toile du corps dans Rust.
- Plané : la paire arrière, petite et presque à plat, se lit peu de profil.
- Voiles sans rayons (planeur) : elles se dessinent mais ne se déploient pas.
- `bash scripts/smoke.sh` à repasser fenêtres Godot fermées (le lot n'a pas pu le lancer).

Nageoires (`VeilKind::Fin`) : `panel.y` vaut 2 (1 pour une palmure, 0 pour une aile). `UV.x` va du pied au bord libre, `UV.y`
d'un rayon au suivant. Le dernier os s'ouvre en éventail dont les deux moitiés partagent le rayon du milieu ; le shader dessine
neuf intervalles de rayons par panneau, dédoublés vers le bord, et entaille le bord entre eux.
