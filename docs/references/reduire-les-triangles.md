# Réduire les triangles de la rive (objectif : moins de 8 millions en « élevé »)

22/12/2026. Lecture du code et recherche web. Rien n'a été lancé. Mesure de départ : 17,5 M de triangles, 24,7 ms ([mesures](../optimisation/mesures.md)). Chemins sous `godot/landscape/`.

## 1. Où sont les triangles (estimations)

Hypothèses : lieu `low_streets`, temps sec, échelle 0,47, part des tuiles dans le champ estimée à l'œil. Fiabilité : environ ±50 % par ligne. La somme (environ 18 M) recoupe la mesure, sans la prouver. Seuls les triangles des rochers et des pièces de béton sont relevés (cache `user://landscape_*_solids.bin`).

| Famille | Instances en vue et triangles | Portée, LOD, ombre | Vue | Ombres | Total (M) | Constantes |
|---|---|---|---|---|---|---|
| Herbe `near` | 27 000 touffes × 55 | 11 m, sans ombre | 1,5 | 0 | 1,5 | `cover.gd:63` |
| Herbe `mid`, `far`, `sweep` | 50 000 × 27 ; 75 000 × 9 ; 90 000 × 7 | 31, 68, 165 m, sans ombre | 2,8 | 0 | 2,8 | `cover.gd:65-67` |
| Ombre d'herbe `shade` | 734 par tuile × 21, environ 45 dessins de tuile | 17 m, ombres seules | 0 | 0,7 | 0,7 | `cover.gd:64` |
| Roseaux, fougères, tapis | ×35, ×264, ×6 | 62, 38, 18 m ; roseaux et fougères avec ombre | 1,2 | 0,8 | 2,0 | `cover.gd:68-72` |
| Litière, brindilles, cailloux, mousse, laisses | feuilles 880, galets 2 200, mousse 1 260 par instance | 6 à 17 m, sans ombre | 2,9 | 0 | 2,9 | `undergrowth.gd:720-771`, `litter_forms.gd` |
| Ville et ruines | 6 ruines et jusqu'à 50 pièces de 74 000 à 151 000 (avant LOD), plus lierre | 260 m, LOD auto, avec ombres | 1,2 | 1,8 | 3,0 | `features.gd:34-39, 368`, `remains.gd:93-103, 336` |
| Rochers de berge | environ 1 000 nœuds, 14 000 à 17 500 (cailloux : 6 100) | `taille × 260`, LOD, ombre dès 0,12 | 0,6 | 1,0 | 1,6 | `remains.gd:241-298` |
| Blocs de rivière | jusqu'à 210, 14 000 à 17 500 | 30 à 150 m, LOD, avec ombres, souvent sous l'eau | 0,4 | 0,8 | 1,2 | `river.gd:132-160` |
| Arbres, buissons | arbre 16 000 à 21 000 puis 2 000 à 2 500 ; buisson 6 000 à 7 300 puis 1 500 à 1 700 | relais à 9-20 m et 75-82 m, pas de LOD auto | 0,4 | 0,5 | 0,9 | `cover.gd:310-360` |
| Comestibles, bois mort | environ 325 plantes de 2 400 à 9 400 | 45 m, LOD, avec ombres | 0,4 | 0,5 | 0,9 | `undergrowth.gd:325-375` |
| Terrain proche et lointain | dalle fine 33 800, grossière 2 300, lointaine 33 800 | fines sous 78 m ; le lointain sans ombre | 1,0 | 0,5 | 1,5 | `ground.gd:81-93` |

Imposteurs : négligeables (2 triangles). Neige : 0 par temps sec ; `snow/snow.gd:467-507` donne environ 225 000 triangles (et non 420 000), sans ombre.

**Plus gros postes** : herbe et plantes en tuiles (environ 7 M), ville et roches (environ 6 M), petit décor du sol (environ 3 M).

## 2. Techniques

- **Compteur** (source 4.5 [1], à revérifier en 4.8) : il compte la passe visible (transparents compris) et les ombres, pas la prépasse de profondeur, qui coûte pourtant ses sommets. Le LOD des ombres se choisit d'après la distance à la caméra principale. Un MultiMesh sans LOD compte toutes ses instances visibles, même écrasées par le shader.
- **LOD automatique** (doc [2]) : seuil de 1 px par défaut (`mesh_lod_threshold`), `lod_bias` par nœud. Un MultiMesh n'a qu'un niveau pour tout le nœud.
- **Visibility ranges** (doc [3]) : sans fondu, c'est le plus rapide ; le fondu alpha rend transparent. Préférer le tramage, déjà en place.
- **Ombres** (doc [4]) : un objet couvrant les quatre cascades est dessiné cinq fois. Baisser `max_distance`, couper `cast_shadow` par famille. `blend_splits` coûte un peu.
- **Herbe** : un brin réduit à un triangle au loin donne environ un dixième des triangles (Hexaquo [5], contenu CC BY-SA : idée seulement). GodotGrass [6] (MIT) : tuiles à deux maillages et densité selon la distance ; son auteur juge l'ombre de l'herbe très chère. OpenGrass [7] (MIT annoncé, non vérifié). Ghost of Tsushima, de seconde main : moins de brins, plus larges, au loin (conférence GDC [8]). Nos tuiles le font déjà en grande partie.
- **Occlusion** (doc [9]) : surtout utile en intérieur, coût CPU, MultiMesh non cuits. Vallée ouverte : à ne pas faire.
- **Terrain en clipmap** : Terrain3D [10] (MIT). Trop gros chantier pour 1,5 M : réduire les dalles suffit.
- **Imposteurs** : déjà en place pour les arbres.

## 3. Plan, dans l'ordre

Nouvelles clés dans `PROFILES` (`landscape_proof.gd:40-45`) : « ultra » garde l'actuel, « élevé » prend la nouvelle valeur. Les maillages sont construits au chargement : préparer les deux et échanger au changement de profil.

### Image identique ou presque

| # | Changement | Gain (M) | Risque | Où | Clé |
|---|---|---|---|---|---|
| 0 | Compter par famille (ci-dessous) | 0 | nul | `bench.gd` | aucune |
| 1 | Ombres des pièces de béton et des gros rochers par un double `SHADOWS_ONLY` à `lod_bias` 0,25 ; le nœud visible n'en projette plus | 1,5 à 2,5 | faible : auto-ombrage à surveiller (biais) | `features.gd:34`, `remains.gd:286-298, 336` | `shadow_proxy` |
| 2 | Blocs de rivière : pas d'ombre s'ils sont immergés, `lod_bias` 0,5 | 0,5 à 0,9 | très faible | `river.gd:150-161` | `river_lod` |
| 3 | Tuiles d'herbe : instances triées par `rnd.x`, 4 MultiMesh préfixes (25 à 100 %) choisis selon la couverture maximale de la tuile (`meadow`, recopiée côté CPU, avec marge) | 1 à 2 | nul si la marge est juste ; des trous sinon. Plus de travail | `cover.gd:202-216, 247-280` | aucune |
| 4 | `mesh_lod_threshold` à 1,5 px | 0,3 à 0,8 | très faible | `landscape_proof.gd:339` | `lod_px` |

### Changements visibles de près, à comparer en capture

| # | Changement | Gain (M) | Risque | Où | Clé |
|---|---|---|---|---|---|
| 5 | Feuilles 11×5 vers 7×3 ; galets : subdivision 2 vers 1 ; 90 pousses de mousse au lieu de 170 | 1,2 à 1,6 | moyen au ras du sol | `undergrowth.gd:720-771` | `litter_fine` |
| 6 | `near` en 2 segments (33 au lieu de 55), `micro` en 4 ; fougères en 4 segments | 0,9 | faible à moyen : brins moins courbes | `cover.gd:62-63, 69` | `blade_lod` |
| 7 | Terrain lointain en 64 cases ; dalles fines sans ombre, remplacées par la grille grossière en ombres seules | 0,8 | moyen : crêtes, contact des ombres | `ground.gd:81-93` | `ground_cells` |
| 8 | Cailloux : ombre dès 0,25 au lieu de 0,12 ; comestibles : ombre coupée au-delà de 15 m (double nœud) | 0,5 | faible | `remains.gd:294`, `undergrowth.gd:372` | `caster_min` |
| 9 | Fougères sans ombre portée ; ombre d'herbe jusqu'à 12 m au lieu de 17 | 0,6 | moyen : sous-bois moins ancré | `cover.gd:64, 69` | `blades` en trois niveaux |

### En réserve, s'il reste plus de 8 M

| # | Changement | Gain (M) | Risque | Où | Clé |
|---|---|---|---|---|---|
| 10 | Portée des ombres de 190 à 130 m | 0,5 à 1 | moyen : relief lointain plus plat | `landscape_proof.gd:43, 424` | `reach` (existe) |
| 11 | Densité de l'herbe de 0,85 à 0,7 | environ 1 | moyen à fort | `landscape_proof.gd:43` | `density` (existe) |

Somme des lignes 1 à 9 : 7,3 à 10,6 M, avec recouvrements (4 avec 1, 2 et 8). Atteindre 8 M n'est pas acquis : mesurer après chaque lot, puis puiser dans la réserve.

## Méthode de comptage par famille (non écrite dans le code)

1. Figer la caméra (`walker.driven = false`) à trois points du trajet du banc.
2. Ranger les nœuds par famille : `_cover._beds[i].nodes`, `_cover._lods[i].fine/rough/dark`, `_cover._far_cells`, enfants de `_remains`, `river`, `undergrowth`, dalles de `ground`, pièces de `Features`.
3. Lire la référence avec `viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)`, puis `RENDER_INFO_TYPE_SHADOW`, et le total `RenderingServer.get_rendering_info(RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)`.
4. Pour chaque famille : mémoriser puis mettre `node.layers = 0` (et non `visible`, que `_trim` réécrit), attendre trois `frame_post_draw`, relire, noter l'écart, restaurer. Vérifier sur une famille que `layers = 0` la retire aussi des ombres.
5. Imprimer « famille, vue, ombres, total », et le reste non attribué (créatures, couvée, eau).

## Sources

1. <https://raw.githubusercontent.com/godotengine/godot/4.5/servers/rendering/renderer_rd/forward_clustered/render_forward_clustered.cpp>
2. <https://docs.godotengine.org/en/stable/tutorials/3d/mesh_lod.html>
3. <https://docs.godotengine.org/en/stable/tutorials/3d/visibility_ranges.html>
4. <https://docs.godotengine.org/en/stable/tutorials/3d/lights_and_shadows.html>
5. <https://hexaquo.at/pages/grass-rendering-series-part-4-level-of-detail-tricks-for-infinite-plains-of-grass-in-godot/>
6. <https://github.com/2Retr0/GodotGrass>
7. <https://godotengine.org/asset-library/asset/5668>
8. <https://gdcvault.com/play/1027214/contactUs>
9. <https://docs.godotengine.org/en/stable/tutorials/3d/occlusion_culling.html>
10. <https://github.com/TokisanGames/Terrain3D>

Internes : docs/optimisation/paysage.md, rendu.md, mesures.md.
