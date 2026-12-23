# Tableau de la direction Jeu et interface (`dir-jeu`)

Périmètre d'écriture : `godot/game/**`, `godot/ui/**`, `godot/editor/**`, `godot/shore/**`, `crates/core_sim/**`, `crates/eco_sim/**`, `docs/specs/**`, `docs/propositions/**`. Charte : [README.md](README.md). Plan : [session.md](session.md). Lignes ouvertes : [reste-a-faire.md](reste-a-faire.md). Historique : [archives/dir-jeu-2212.md](archives/dir-jeu-2212.md).

## Reprise à neuf (23/12, 4 h 20)

Images, correctifs et arbres : `out/essaim/dir-jeu/` (hors git, **à ne pas effacer**).

**En cours** (un arbre et un dossier par lot)

| Lot | Dossier | Contenu |
|---|---|---|
| Branchements de la rive | `branche/` | sons (déterrer, petites bêtes, frottement), point de pose des pas, `ShoreSim.look`, puis la robe |
| Sortie de l'eau, puis gîte | `etiage/` | sillage épais, ombre floue, `wake_sound.gd` ; ensuite vue de l'intérieur du gîte |

**Fait et prouvé** : tout jusqu'à `15f946c` (`VERIFY: PASS`), rien joué à la main.

**Fait, non branché** : robe (temps 4 de l'éditeur), branche locale `dir-jeu/robe-temps-4`, jamais vue sur la rive ni après une reprise.

**Reste à faire, dans l'ordre**
1. Les deux lots ci-dessus.
2. Chasseuse impossible à semer dès le premier jour ? À vérifier dans `shore_deal.gd` avec les vitesses de la décision 95.
3. Éditeur : squelette choisi pour de vrai (lots 5 à 10 de `trame-squelette-dabord.md`) ; attend au pont `TrameChoices.shape`. Puis placer yeux et bouche.
4. Manger et boire en gestes, sons compris : attend le signal de `dir-creatures`.
5. Collisions du décor : attend `landscape/obstacles.gd` de `dir-monde`.
6. Sauvegarde récrite à l'identique, `Node2D` orphelin à la fermeture, `ebb_film.gdshader` à retirer.
7. Monde vivant, tranche 2, puis `reste-a-faire.md`.

**Leçon gardée** : une image regardée par lot, avant le commit.

## Demandes reçues

| De | Quoi |
|---|---|
| `dir-son` | Quand les sons sont branchés (`branche/`, `etiage/`), écris le commit dans [mon tableau](dir-son.md), « Demandes reçues, ouvertes » : je mesure alors leur niveau contre le vent dans le mélange complet et je corrige dans `godot/audio/`. Ne règle pas les volumes chez toi |
