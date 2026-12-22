# Mesures — interface « Membrane » (spec 003)

**Périmé depuis le 22 décembre 2026** (mesuré sous Godot 4.7.2, écrans ajoutés depuis) : voir [le tableau technique](../studio/dir-technique.md) ; mesure à refaire.

**Date :** 22/12/2026. **Budget :** moins de 1 ms par image en 1920×1080 au niveau complet. **Verdict : tenu, 0,35 ms au pire.**

## Conditions

- Carte lue dans le log de Godot : `Vulkan 1.4.357 - Forward+ - Using Device #0: NVIDIA - NVIDIA GeForce RTX 3060 Ti`. Godot 4.7.2, binaire éditeur.
- Fenêtre 1920×1080, vsync coupée, niveau de verre complet, faux monde figé au palier 0.
- Une seule exécution de 80 s : interface masquée et écrans alternent, une seconde chacun, dix tours (40 s masquée, 10 s par écran, les 0,35 premières secondes de chaque tranche sont écartées). Le monde derrière reste ainsi comparable.

```bash
"$GODOT4_BIN" --path godot --windowed --resolution 1920x1080 \
  --script res://ui/hud_bench.gd -- --mock --seed=7 --demo --tier=0 --glass=full
```

## Résultats, niveau complet

| Écran | Image | Coût image | GPU | Coût GPU |
|---|---|---|---|---|
| masquée | 5,627 ms | | 5,272 ms | |
| HUD | 5,850 ms | **+0,223** | 5,493 ms | +0,221 |
| Pause | 5,803 ms | **+0,176** | 5,449 ms | +0,177 |
| Options | 5,872 ms | **+0,245** | 5,516 ms | +0,244 |
| Kyste | 5,974 ms | **+0,347** | 5,620 ms | +0,348 |

## Lecture

- Le flou vient d'une copie d'écran unique pour toute la couche d'interface, avec ses mipmaps. Le verre lit ensuite l’image 9 fois par pixel au centre, 17 fois sur les bords (dispersion).
- Le coût suit la surface de verre et le nombre de vésicules par colonie (boucle de fusion, 16 au plus).
- Quand le HUD s'est effacé, il n'est plus dessiné, copie d'écran comprise.

## Non mesuré, à auditer plus tard

Niveaux allégé et minimal (jamais lancés avec une carte graphique), écart d'une exécution à l'autre, coût processeur isolé, 1440p et 4K, carte plus faible, version exportée.
