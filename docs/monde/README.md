# Le monde : une page par système

Pages de la direction Monde (paysage, ciel, eau, météo, globe). Écrites le 22/12/2026 (les six pages de rattrapage en lisant le code, sans rien lancer). Les pages des autres systèmes du jeu sont dans [systemes/](../systemes/). Qui fait quoi et ce qui est en cours : [studio/dir-monde.md](../studio/dir-monde.md).

| Page | Sujet |
|---|---|
| [textures-du-terrain.md](textures-du-terrain.md) | matières du sol et des pierres, mélange par hauteur, pavage par hexagones |
| [reflets-du-ciel-dans-l-eau.md](reflets-du-ciel-dans-l-eau.md) | ciel, lune, aurore et nuages dans l'eau |
| [reglages-video-du-paysage.md](reglages-video-du-paysage.md) | préréglages, clés une à une, menu Image |
| [etalonnage-de-l-image.md](etalonnage-de-l-image.md) | ancrage, lointain, tons, teinte et grain (lot W2) |
| [effets-d-objectif.md](effets-d-objectif.md) | mise au point, défauts optiques, comment les régler et les capturer |
| [chargement-du-paysage.md](chargement-du-paysage.md) | construction par étapes |
| [neige.md](neige.md) | manteau, congères, traces, gerbes (à compléter) |
| [globe-et-ouverture.md](globe-et-ouverture.md) | choix du lieu et arrivée de l'orbite à la goutte |
| [sol-de-pres.md](sol-de-pres.md) | semis du sous-bois : galets, brindilles, litière, mousse |
| [moteur-de-traces.md](moteur-de-traces.md) | la carte unique des traces, sa lecture par matière, le registre des corps, `matter_at` |
| [modeles-et-blender.md](modeles-et-blender.md) | pose et ancrage des pierres, formes des abris, pied des troncs, essai Blender |
| [triangles-de-la-rive.md](triangles-de-la-rive.md) | comptes de triangles par famille, clés de géométrie par profil, reste à faire |
| [vegetation-du-monde-ouvert.md](vegetation-du-monde-ouvert.md) | plantes, arbres et bois mort par biome, densités selon pente, altitude et eau, coût attendu, son du monde continu (rien n'est codé) |
| [passes-et-ordre-de-dessin.md](passes-et-ordre-de-dessin.md) | prépasse, passe de mouvement, priorités du sol et des roches, variantes de la litière, zones de teinte cuites |
| [rendu-realiste-fait-manquant.md](rendu-realiste-fait-manquant.md) | par thème, ce que le monde ouvert montre et ce qui manque face au réel ; les dix manques qui changeraient le plus l'image |

Météo, sans page à elle : sous le toit du gîte (disque de 2 m autour de `den.place`, hauteur par gîte dans `Shelter.ROOF`), ni goutte, ni éclat, ni flocon, ni rond au sol, ni goutte sur l'objectif. `landscape_proof.gd` transmet le gîte au module météo (`renderer.set_shelter`) et au terrain (uniform `shelter`).

Les shaders de la météo (pluie, neige, rideaux, météorite) sont décrits dans la [spec 006](../specs/006-meteo.md), « Les shaders ».

## Pages encore à écrire, par les lots en cours

| Page attendue | Lot |
|---|---|

Tenir une page à jour fait partie du lot (règle 8 de la [charte](../studio/README.md)). Marquer « obsolète » en tête une page dépassée.
