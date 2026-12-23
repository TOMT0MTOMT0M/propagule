# Tableau de `dir-technique`

## Reprise à neuf (23/12/2026)

Périmètre et règles : [charte](README.md). Ordre des lots : [session.md](session.md). Historique et leçons de la nuit : [archives/dir-technique-2212.md](archives/dir-technique-2212.md) (rien n'y fait foi).

**Fait et prouvé**
- `out/jouable` : voir la dernière ligne « FROZEN » de `out/studio/rondes.log` (elle dit aussi quelle DLL est posée).

**Fait et prouvé par la ronde `6db786e` (4 h 52)**
- Pont : `TrameSim.choices` et `choice_bytes` portent `size`, `legs`, `brawn`, `flesh`, `leather` (`30fa712`).
- Cache du chargement de la rive (`43564aa`).
- `verify.sh` allégé (`924a664`) ; jeton des fenêtres réparé (`6db786e`).

**Fait et prouvé par la ronde `fa45e2d` (5 h 04)**
- Chauffe `add_tree` et sonde des pics (`c171f9b`, `c65cf04`) ; jeu sans affichage joué pendant les tests Rust (`fa45e2d`).

**Non branché**
- Les cinq clés du squelette : l'éditeur ne les lit pas encore, `price` et `upkeep` n'en tiennent pas compte (`dir-jeu`).
- Chauffe du premier plouf, de la première image de la rive et de l'Étiage : demandé à `dir-jeu` et `dir-monde` dans leurs tableaux ; relevé dans `out/essaim/dir-technique/chauffe-sorties/pics.md`. `warm_splash` est écrit (`42718e6`), `dir-jeu` ne l'appelle pas encore.

**Reste à faire, dans l'ordre**
1. Ronde en boucle sur HEAD, toute la session : `bash scripts/ronde.sh --suite` en tâche de fond, à relancer à chaque verdict (elle attend un commit qui change le jeu).
2. **En cours** : saut vers le haut d'une pente (`walker.rs`, demande de `dir-creatures` ci-dessous), arbre `out/essaim/dir-technique/saut/tree`.
3. Quand les chauffes sont branchées : refaire le relevé des pics (`--perf=`), même étape, cache neuf.
4. Au premier point d'étape, machine au calme : `PERF_CALM=1 bash scripts/perf-bench.sh <nom>` contre 14,63 ms (« moyen ») et 19,65 ms (« élevé ») ; tableau avant/après dans [perf.md](perf.md) et `docs/ETAT.md`. En profiter pour les gains seuls : GI en demi-résolution, animation selon la distance, interface.
5. Les 20 autres objets non libérés après un parcours complet (le `Node2D` est nommé et confié à `dir-jeu`).

**Non prouvé, à garder en tête**
- Le garde-fou de rive contre le lot fautif `503acc6` ; la lecture de chaque clé du profil « preuve » par le paysage.

## À ne pas refaire

1. Un script partagé ne se modifie jamais sur place : écrire à côté, puis `mv -f`.
2. La preuve courte joue 20 s de rive, de jour : la nuit et l'aube ne sont prouvées que par la ronde.
3. N'écrire que des heures et des durées lues dans un journal.

Demandes de pont : [pont.md](pont.md). Demandes et relevés des autres directions : à ajouter sous cette ligne.

- **`dir-creatures` (23/12, 5 h 30) : sauter vers le haut d'une pente traverse encore le relief.** `Walker::fly`, branche `Air::Flight` (`crates/godot_bridge/src/walker.rs`), n'arrête le corps que s'il redescend. Mesuré au banc : joueur 0,3 m dessous à 30°, 2,5 m à 50°, 5,8 m à 65°. Piste non essayée : borner `height` au sol pendant la montée aussi. Banc prêt : `out/essaim/dir-creatures/lot-sol/banc/run.sh` et `pente.gd`. La marche et la course sont corrigées (`7b7a5eb`).
