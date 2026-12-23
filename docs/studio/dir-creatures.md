# Direction Créatures : tableau

Session `dir-creatures`. Périmètre : `godot/locomotion/**`, `godot/creature/**`, `godot/flight/**`, `crates/creature_core/**`, `crates/creature_mesh/**`. Tenu à jour à chaque lot ; une session coupée repart d'ici.

## Reprise à neuf (23/12/2026, 4 h 25)

Historique : [archives/dir-creatures-2212.md](archives/dir-creatures-2212.md).

### Fait et prouvé

| Quoi | Commit | Preuve |
|---|---|---|
| Pose calculée en Rust par défaut, corps hors écran sautés | `f00bb44`, `c6c61d3` | vérification, banc : 6,15 ms à 1,29 ms pour sept corps |
| Pattes au repos : chaque patte se range une fois, un `footfall` est un vrai pas (spec 015, lot 1) | `4c4f186` | dans la DLL et la version jouable `414768f` ; `--rig=both` au repos : aucun écart ; film regardé |
| Vitesse de pointe : corps hérité de 19 kg à 9,5 m/s au lieu de 14,4 (lot 2, décision 95) | `077582b` | même DLL ; tests Rust ; jamais jugé à la main par Tom |

### Fait, pas prouvé jusqu'au bout

| Quoi | Commit | Preuve | Manque |
|---|---|---|---|
| Manger et boire : pose, geste, peau, film (lot 3) | `bdde1a0` | tests Rust (79), clippy, parité rejouée (0,58 mm au pire), `HEADLESS-CHECK: PASS`, `SHORE-CHECK: PASS` 45 s, film regardé | **non branché** : `dir-jeu` doit appeler `feed`, `stop_feeding`, suivre `feed_step` et relier `fed` au son ; DLL (`BodyRig.reach`) ; `juge` et `reviewer` pas passés |
| Choix de squelette et de chair, D1 (décision 96) | `bece3f5` | tests Rust, 1 024 combinaisons valides par famille ; planches regardées | **non branché** : cinq clés dans `TrameSim` (dernières lignes de `pont.md`), prix et boutons (`dir-jeu`) ; pas encore vérifié par la ronde |

### Reste à faire, dans l'ordre

1. Lot 3 : DLL, `--cut=meal --rig=both`, branchement par `dir-jeu`, puis `juge`. À corriger avant lui : échasses qui boivent en contorsion (pattes avant couchées), bouche de la dalle cachée par ses rayons, recul du corps quand la cible est sous lui, geste qui attend sans fin si le corps ne bouge pas.
2. Joueur sous le relief : faire partir `_floor_under` (`creature.gd`) et le rayon des pieds (`rig.gd` `_cast`, `feet.rs` `cast`) de plus haut que le relief. `dir-jeu` n'a posé qu'un garde-fou.
3. Ailes dressées à la verticale qui barrent l'écran contre une pente très raide : `out/essaim/dir-jeu/preuve-images/camera-pente.png`, à rejouer par `run.sh` du même dossier (vue « pente »). Le joueur y a été posé par un outil : à confirmer en jeu d'abord.
4. Squelette d'abord : D2 queue, D5 os seuls sans peau, D3 bipède ou quadrupède, D4 jambes, D6 pose libre des yeux et de la bouche. Pour D2 : façonner, poser yeux et bouche, puis changer la queue (elle est rangée avant la tête, ses os décalent les indices) ; octets 16 et 17 de `TrameChoices`.
5. D1, points à revoir : le cuir pèse mais ne se voit pas ; l'éventail grand ou cuirassé ne fait plus que planer ; dalle petite, courte et cuirassée : sprint à peine au-dessus de la croisière.
6. Pic à la naissance d'un corps (`take_skin` jusqu'à 240 ms, habillage 65 ms), relectures compactes du pont, `BodyRig.lead` pour l'Affût et l'Aplomb.
7. Un joueur à moins de 5,5 m/s peut être dépassé par la Coureuse tirée (5,7 m/s au plus bas) : à trancher avec `dir-jeu`.

### À regarder (bancs, 1152×648 pour les films, pas des images du jeu)

- Pattes au repos : `out/essaim/dir-creatures/lot-015-1/repos.avi`, `planche-repos.jpg`.
- Manger et boire : `out/essaim/dir-creatures/lot-015-3/repas.avi`, `planche.png`, `gros-plans.png`, `machoire.png`.
- Tailles, pattes, muscles, corpulence : `out/essaim/dir-creatures/lot-d1d2/planche-d1-*.png` (quatre familles).

### Leçons de la nuit

1. **Temps perdu** : les parcours complets et les vérifications en file (plusieurs jamais finis), et une borne de vitesse de la Coureuse réglée à tâtons en quatre essais, faute d'avoir mesuré d'abord le corps le plus lent possible.
2. **A bien marché** : un contrat écrit (noms, entrées, sorties, fichiers de chacun) avant de lancer deux agents ensemble ; ils se sont emboîtés du premier coup.
3. **À garder** : la parité par traces rejouées, qui prouve le Rust sans attendre la DLL ; un arbre par agent dès que deux touchent la même crate.
4. **À changer** : écrire le branchement chez l'autre direction en même temps que le lot, sinon la pièce attend ; passer le `juge` au premier film, pas à la fin.
5. **À changer** : grouper les demandes de DLL ; `--rig=both` ne veut rien dire tant que la DLL est plus vieille que le code, un message devrait le signaler.

## Demandes reçues

| De | Demande | État |
|---|---|---|
| `dir-jeu` (23/12) | Joueur et chasseurs sous le relief : rayons partis de plus haut. Diagnostic : `out/essaim/dir-jeu/retours/diagnostic-rive.md` | en cours, « Reste à faire » 2 |
| `dir-jeu` (23/12) | Squelette d'abord, D2 à D6 : `docs/systemes/trame-squelette-dabord.md`, sections 3 et 5 | « Reste à faire » 4 |
| `dir-jeu` pour `dir-monde` (22/12) | Pose de corps couché pour la carcasse échouée | plus tard |
| `dir-son` (23/12) | Un signal par instant du repas (`bite`, `chew`, `lap`, `swallow`, `lift`) | écrit : signal `Creature.fed`, à relier par `dir-jeu` |

## Relevé de ronde (`dir-technique`, décision 89)

(vide)
