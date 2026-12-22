# Milieu sans soleil — technique et coût attendu

**Date :** 22/12/2026. **Statut : performance à auditer**, rien n'est mesuré. Scène : `godot/scenes/abyss_proof.tscn`, code dans `godot/abyss/`, faux monde compris.

```bash
"$GODOT4_BIN" --path godot res://scenes/abyss_proof.tscn -- --demo --pace=0.35
```

Options : `--seed=N`, `--view=N` (hauteur vue en µm), `--pace=0..1` (allure en démo), `--soft-flash` (éclairs à 30 %, joueurs photosensibles). Sans `--demo` : clavier ou manette.

## Principe

Aucune lampe. Tout ce qui luit est dessiné une seconde fois, en petit, dans une carte de lumière. Cette carte, floutée, éclaire tout le reste.

| Passe | Taille | Rôle |
|---|---|---|
| Champ d'agitation | 640×360 | Jamais effacé : les nageuses y tirent la valeur vers 1, l'oubli vers 0 (1,1 s). C'est un tore ancré au monde : la caméra bouge sans rien recopier. |
| Carte de lumière | 480×270 | Émission seule : organes, minuscules, colonies, eau remuée. |
| Flou proche | 240×135, 2 passes | Halo court, et pente de la lumière. |
| Flou large | 120×68, 2 passes | Diffusion lointaine. |
| Image | plein écran, HDR | Fond, cellules, minuscules, neige organique. |
| Développement | plein écran | Halo de l'eau, bruit de photons, bruit de lecture, courbe. |

- **Relief :** la pente du flou proche donne la direction d'éclairage du fond et des membranes.
- **Minuscules :** sans état. L'âge de l'agitation se relit dans le champ ; chacune en déduit ses éclairs brefs et décalés.
- **Neige organique :** son éclat est la lumière diffusée là où elle flotte, avec un seuil. Loin d'une source, elle n'est pas dessinée.
- **Couleurs :** émission à 475 et 490 nm environ. Pourpre, vert et rouge viennent des pigments et de leur fluorescence, excitée par le bleu.
- **Fond :** cuit une fois au démarrage en 2048×2048, puis simple texture.

## Coût attendu

- Carte de lumière, champ et flous : coût presque fixe, quel que soit le nombre de sources. Ensemble, environ un cinquième des pixels de l'écran (hors recouvrement).
- Postes principaux probables : le shader des cellules quand elles couvrent l'écran, puis le fond.
- 5 200 minuscules et 1 300 particules : rectangles de quelques pixels, réduits à zéro quand ils sont éteints ; le coût est surtout dans les sommets.
- Mémoire vidéo : environ 65 Mo, dont 43 Mo pour le fond en demi-flottants.

## À auditer

- Mesure à 1080p sur la RTX 3060 Ti, scène seule, avec 200 cellules.
- Fond en format compressé ou 8 bits (divise sa mémoire par deux ou plus).
- Saccade possible à la cuisson du fond, au démarrage.
- Une image de retard possible entre la carte de lumière et l'image nette : à vérifier à grande vitesse.
