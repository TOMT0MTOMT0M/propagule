# Tableau de `dir-technique`

## Reprise à neuf (23/12/2026)

Périmètre et règles : [charte](README.md). Ordre des lots : [session.md](session.md). Historique et leçons de la nuit : [archives/dir-technique-2212.md](archives/dir-technique-2212.md) (rien n'y fait foi).

**Fait et prouvé**
- `out/jouable` : voir la dernière ligne « FROZEN » de `out/studio/rondes.log` (elle dit aussi quelle DLL est posée).

**Fait, à prouver par la prochaine ronde**
- Pont : `TrameSim.choices` et `choice_bytes` portent `size`, `legs`, `brawn`, `flesh`, `leather`.
- `verify.sh` allégé : `scripts/rust-tests.sh` joue chaque test une seule fois, de front ; `net-test.sh` n'y est plus.

**Non branché**
- Les cinq clés du squelette : l'éditeur ne les lit pas encore, `price` et `upkeep` n'en tiennent pas compte (`dir-jeu`).
- Chauffe des shaders `7100a5a` (arbre `out/essaim/dir-technique/chauffe`) : personne n'appelle `add_tree`.

**Reste à faire, dans l'ordre**
1. Ronde en boucle sur HEAD, toute la session.
2. Cache du chargement : `git cherry-pick d49d4e4` si `ground.gd`, `remains.gd` et `gpu_bake.gd` ne sont pas en cours de modification ; prévenir `dir-monde`.
3. Chauffe : lister les pics visibles (`--perf=`), proposer les branchements à `dir-jeu`.
4. Au premier point d'étape, machine au calme : `PERF_CALM=1 bash scripts/perf-bench.sh <nom>` contre 14,63 ms (« moyen ») et 19,65 ms (« élevé ») ; tableau avant/après dans [perf.md](perf.md) et `docs/ETAT.md`. En profiter pour les gains seuls : GI en demi-résolution, animation selon la distance, interface.
5. Nom du nœud orphelin à la fermeture.

**Non prouvé, à garder en tête**
- Le garde-fou de rive contre le lot fautif `503acc6` ; la lecture de chaque clé du profil « preuve » par le paysage.

## À ne pas refaire

1. Un script partagé ne se modifie jamais sur place : écrire à côté, puis `mv -f`.
2. La preuve courte joue 20 s de rive, de jour : la nuit et l'aube ne sont prouvées que par la ronde.
3. N'écrire que des heures et des durées lues dans un journal.

Demandes de pont : [pont.md](pont.md). Demandes et relevés des autres directions : à ajouter sous cette ligne.
