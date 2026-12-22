# La faune tirée d'une graine

État au 22/12/2026 : Rust écrit et testé (`dbb2725`), pont `FaunaSim` fait. **Pas visible en jeu** : aucun script Godot ne l'appelle, la chasseuse de la rive reste le corps fixe `CreatureBody.hunter()`. Entrée : [creatures.md](creatures.md). Règles du tirage : [la-donne.md](la-donne.md).

## Ce que ça fait

Même graine, mêmes octets. Le code produit une recette de chasseur, une recette d'espèce et une robe.

Code : `crates/creature_mesh/src/fauna.rs`.

| Fonction | Entrée | Sortie |
|---|---|---|
| `hunter_body(kind, seed, sprint_min, sprint_max)` | genre, graine, bornes de pointe en mm/s | recette |
| `species_body(&SpeciesTraits, seed)` | taille, vitesse, défense, rythme, chair, lumière | recette |
| `hide(seed)` | graine | `Hide` : deux teintes, motif, réaction-diffusion, relief, duvet |
| `hunter_drawn`, `species_drawn` | idem | recette et nombre d'essais rejetés |

## La grammaire

Une esquisse (`Sketch::draw`) tire chaque trait à part.

| Trait | Choix |
|---|---|
| Tronc | goutte, dalle, perles, colonne dressée, arche, joug |
| Pattes | paires d'appui, six ports (zigzag, pilier, échasse, arqué, bas, coudé), pied |
| Autres membres | voile, rame, antenne |
| Cou et tête | absent, court, long ; devant, au bout d'un mât, retombant, dessous ; quatre crânes |
| Queue | absente, courte, longue, en lame |
| Reste | yeux, bouche, régime, organes, muscles rapides |

Un seul trait est exagéré par espèce : pattes, cou, voile, tête ou nombre.

## Le rejet

`TRIES` (32) essais au plus. Un essai est jeté si :

- il ressemble à un animal connu ou devient illisible (`familiar`) ;
- il ne tient pas debout, est `fragile`, s'écarte de plus de 20 % de la masse visée, ou ne va nulle part (`viable` : course ou nage) ;
- un chasseur ne remplit pas le trait de son genre.

Après 32 échecs, repli sur un plan sûr : le chasseur fixe de `families.rs` réglé au plus près des bornes, ou le chapelet pour une espèce.

## Les trois chasseurs

| Code | Genre | Trait exigé | Masse visée |
|---|---|---|---|
| 0 | Coureuse | au moins deux pattes, haute sur pattes | 37,7 kg |
| 1 | Affût | bas et large | 51,4 kg |
| 2 | Aplomb | des voiles, plane loin (finesse au moins 5), envergure 5,6 m au plus | 37 kg |

L'Aplomb ne bat pas des ailes à cette masse : il plane.

## Bornes de vitesse

L'effort des pattes est cherché par dichotomie pour mettre la pointe dans les bornes (`drive`). Hors de portée (moins de 6 m/s ou plus de 16), on obtient le chasseur fixe réglé au plus près : tous les tirages se ressemblent alors. Côté Godot les bornes sont en m/s (`ShoreSim.speed_bounds`).

## La robe

`hide` tire un fond (ocre, vert, bleu, violet : jamais de rouge-orangé, réservé au danger), un motif qui tranche (taches, bandes, réseau), ses paramètres de réaction-diffusion, un relief et un duvet (35 %). `FaunaSim.hide` rend `base`, `accent`, `motif`, `relief`, `down`, et `pattern` à passer à `CreatureBody.grow_skin`.

## Planche de contrôle

```bash
cargo run --release -p creature_mesh --example fauna              # taux de rejet, couverture des motifs
cargo run --release -p creature_mesh --example fauna -- 1 <dossier>   # graines 1 à 8, un OBJ par corps
python scripts/render_obj.py <obj> <png> <titre>                  # image d'un OBJ
```

La planche jugée (28 corps, sans peau) est `out/essaim/dir-creatures/lot-r2/planche.png`. La façon d'assembler les images en une planche n'est pas notée (non vérifié).

## Réglages

En tête de `fauna.rs` : `TRIES`, `MASS_SWING_PC`, `GIRTH`, `WINGED_GIRTH`, `WINGED_MASS_G`, `LEAST_RUN`, `LEAST_SWIM`, `LEAST_SOAR_PM`, `WIDEST_SKY_MM`, `HUES`. Masses par genre : `HunterKind::mass_g`.

## Limites et reste à faire

- Les trois Aplombs de la planche sont le même papillon : la voile domine.
- Rien n'écarte les silhouettes d'une même faune.
- Robes jamais vues dans Godot. Marque rouge-orangé des chasseurs à poser côté peau.
- `families.rs` garde des têtes « reptile » : à varier.
- Brancher : remplacer le corps fixe sur la rive (direction Jeu).
