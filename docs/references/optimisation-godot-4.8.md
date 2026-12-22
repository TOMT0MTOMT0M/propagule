# Optimiser sans toucher l'image : ce que Godot 4.8 permet

Recherche du 22/12/2026 (agent de recherche de `dir-monde`, chantier de la décision 88). Sources : documentation 4.8 (`docs.godotengine.org/en/4.8`), code `4.8-stable` (`servers/rendering`), propositions et PR de `godotengine/godot`. Faits rapportés par l'agent, non revérifiés un à un ; les numéros de ligne sont approximatifs.

## Ce qui n'existe pas (inutile d'y revenir)

- **Cache d'ombres statiques du soleil** : absent. Les découpes sont redessinées à chaque image (`render_forward_clustered.cpp`, vers la ligne 1670). Proposition ouverte : godot-proposals 6948 ; PR 76291 en attente.
- **Rectangle de dessin resserré des ombres** (PR 119867, gain annoncé 0,25 à 1 ms) : non fusionnée.
- **Savoir, dans un shader, qu'on est dans la passe de profondeur** : aucun `IN_DEPTH_PASS`, `render_mode` ni define. `IN_SHADOW_PASS` est faux dans la passe de profondeur. Proposition ouverte : godot-proposals 15797 (1,9 → 0,8 ms sur un moteur modifié).

## Ce qui coûte, et pourquoi

- **Le `fragment()` d'un matériau opaque tourne deux fois** dès que SSAO ou SDFGI sont actifs : une fois dans la passe de profondeur, qui écrit aussi normale et rugosité, une fois en couleur. La passe est forcée (`force_depth_pre_pass`) : `rendering/driver/depth_prepass/enable=false` ne l'enlève pas. Le compilateur retire ce qui n'alimente ni la normale, ni la rugosité, ni un `discard`, mais pas toujours selon le pilote. Conséquence pour nous : tout ce qu'on enlève du sol sans changer sa normale compte double.
- **Un MultiMesh est dessiné en entier ou pas du tout** : aucun tri par instance. D'où des tuiles. Le tri par découpe d'ombre et `visibility_range` se font par nœud.
- **Occlusion** (`OccluderInstance3D`) : test côté caméra seulement, sans effet sur les passes d'ombre ; gain réduit en Forward+ puisque la passe de profondeur fait déjà ce travail. À mesurer avant d'y passer du temps.

## Ce qui peut servir

- **Pics de compilation** : depuis 4.4, les pipelines sont précompilés au chargement des maillages. Pour éviter un pic à la première apparition : afficher tôt, pendant le chargement, une scène qui utilise toutes les fonctions (SDFGI, normale-rugosité, ombres), charger les maillages en fil, et surveiller les moniteurs de compilation (une compilation « Surface » ou « Draw » en jeu est un à-coup). Page : `tutorials/performance/pipeline_compilations.html`. Cache de shaders et de pipelines déjà actifs par défaut.
- **Tampon d'un MultiMesh** : `multimesh_set_buffer` renvoie tout ; `set_instance_transform` marque des régions de 512 instances et renvoie tout au-delà de 32 régions. Nos tuiles d'herbe partagent un tampon fixe et ne le réécrivent jamais : rien à gagner là.
- `Light3D.shadow_caster_mask` choisit qui projette, `light_cull_mask` qui est éclairé. Retirer un projeteur change l'image, sauf si son ombre n'est jamais visible.
- `rendering/driver/threads/thread_model=2` : gain processeur possible, marqué expérimental avec plantages connus. Non retenu.

## Ce qui change l'image (exclu par la décision 88)

Nombre et portée des découpes d'ombre, taille et filtre des ombres, réglages de SSAO, de brume et de SDFGI, `shading/overrides`, seuil de niveau de détail des maillages.
