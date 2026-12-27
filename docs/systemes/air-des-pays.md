# L'air des pays

État au 27/12/2026. Direction : `dir-monde`. Première version vue en jeu ; **la reprise (forêt humide, toundra, marais, neige) ne l'est pas encore** : ses valeurs sont calculées à partir des images de la première.

## Ce que ça fait

Dans le monde ouvert, l'air change avec le pays : portée et couleur de la brume, force et teinte du soleil, sa hauteur à midi, voile du ciel, brume du matin, un peu de saturation et de contraste. Avant, tout le monde avait l'air de `low_streets` (`landscape/place.gd`).

- **Au désert**, le lointain est net et ocre, le ciel pâle, le soleil haut.
- **En forêt humide**, une vapeur gris-vert reste tout le jour entre les troncs.
- **Dans le froid et en montagne**, l'air est net, le lointain bleuté, le soleil bas (dans le froid seulement). En toundra, le bleu du ciel est plus profond.
- **Au marais**, tout est laiteux, et le matin on ne voit pas loin : gris sur les côtés, chaud vers le soleil.
- **En forêt tempérée**, à midi, c'est l'image d'avant. Près de la mer, la brume y est un peu plus épaisse (9 % au lieu de l'essai).

L'ancienne rive ne change pas : elle garde `place.gd`, et les deux réglages ajoutés à son ciel (`site_dust`, `site_ray`) y valent 1, des facteurs sans effet.

## Comment

`godot/world/open_air.gd`. Pas de table par biome : douze **causes**, de 0 à 1, continues sur la carte, dont les effets se multiplient. Il n'y a donc pas de frontière.

| Cause | D'où elle vient |
|---|---|
| sec, doré (savane), maquis, steppe, moite (humide et chaud), boréal, froid, glace | température et eau de la carte du monde (`PlanetMap.overview(1)`), lissées sur un demi-kilomètre |
| marais, cendre (volcan) | part de ces biomes autour du joueur (`WorldGround.heard`) |
| sel | distance à la mer, de 60 à 700 m |
| haut | altitude, de 80 à 340 m |

La forêt tempérée loin de la mer n'a aucune cause : tous les facteurs valent 1.

**La brume du matin** vient d'un pays humide, puis d'un creux, d'une rivière ou d'un marais. Elle se lève à la fin de la nuit (2,62), elle est pleine au lever, partie à 0,25. Elle s'efface quand l'œil monte de 18 à 70 m au-dessus du sol, et sous les nuages de pluie. Au marais, elle prend moins de soleil et plus de ciel, sinon elle a la couleur de la poussière.

**La vapeur du pays moite** reste tout le jour : légère à ciel ouvert (0,0006 par mètre), jusqu'à sept fois plus épaisse sous les arbres, où le ciel éclaire la brume deux fois moins. Le couvert est lu comme pour la nuit (`open_sky.gd`).

**Le soleil de midi** change de hauteur avec le pays, de 0,05 degré par seconde au plus (`SUN_PACE`). Sans ce frein, une course à 20 m/s le ferait bouger de 0,54 degré par seconde. Sa course du jour en fait 0,7 à 0,9.

**Avec l'heure et la météo.** L'air du pays multiplie ce qu'elles ont posé.

- Teintes, couleur de brume, voile du ciel : entiers dès que le soleil est à 14°, nuls sous 2°. L'aube et le soir gardent leurs couleurs.
- La nuit est celle d'avant, exactement : la mer compense la brume avec une épaisseur fixe (`AIR` dans `open_sea.gdshader`).
- Sous la pluie, l'épaisseur du pays ne joue plus que pour un tiers, le reste s'efface.

**En marchant**, la carte est relue toutes les 0,5 s et l'air la rejoint en 5 s. Un saut de plus de 100 m (voyage, mort) pose l'air d'un coup, derrière le rideau.

**Coût** : quelques réglages par image, 20 à 100 µs sur le processeur selon la charge de la machine, mesurés sans fenêtre. Aucune passe, aucune lecture de texture par pixel de plus.

## Régler

Tout est en tête de `open_air.gd` : `CAUSES` (une ligne par cause), `THIN` et `MURKY` (bornes de l'épaisseur), `MIST…` (brume du matin), `MARSH…` (celle du marais), `STEAM…` (vapeur du pays moite), `SUN_PACE`, `DAY` et `DARK` (heures). Après un réglage, relancer la preuve : elle écrit aussi les valeurs par pays.

```
Godot --headless --path godot --script res://world/open_air_proof.gd -- --out=<fichier.json>
```

## Revenir en arrière

`--country-air=off` : l'objet n'est pas créé, l'air est celui d'avant.

## Ce qui est mesuré, ce qui est choisi

**Mesuré ou publié.** Le classement des pays s'en inspire, sauf pour le désert et la forêt humide (plus bas) :

| Air | Visibilité | Source |
|---|---|---|
| continental propre / moyen | 79 / 35 km | OPAC |
| désert | 19 km (poussière comprise, presque sans couleur propre : exposant d'Ångström 0,2) | OPAC |
| mer, propre / tropicale | 30 / 55 km | OPAC |
| arctique / antarctique | 88 / 130 km | OPAC |
| naturel, est humide / ouest sec des États-Unis | 75 à 150 / 200 à 300 km | EPA |

- OPAC : Hess, Koepke et Schult, 1998, [Optical Properties of Aerosols and Clouds](https://lweb.cfa.harvard.edu/hitran/HITRAN2012/Aerosols/papers/hess_opac_1998.pdf).
- EPA, [Regional Haze](https://cfpub.epa.gov/roe/indicator.cfm?i=21).
- Sahara : ciel très clair de novembre à février, poussiéreux au printemps et en été. Guirado et al., 2014, [Tamanrasset](https://acp.copernicus.org/articles/14/11753/2014/).
- Amazonie : air très propre en saison humide. Artaxo et al., 2013, [Faraday Discussions](https://pubs.rsc.org/en/content/articlehtml/2013/fd/c3fd00052d) (extrait seulement, article non lu en entier).
- Brouillard de rayonnement : la nuit, dans les vallées abritées et près de l'eau, il part au soleil. [National Weather Service](https://www.weather.gov/safety/fog-radiation).

**Choisi pour l'œil** :

- Les facteurs eux-mêmes. L'air du jeu est déjà bien plus épais que le vrai (10 km de portée) ; les écarts y sont resserrés, de 0,6 à 2,6 fois.
- Le désert est net, comme un jour sans poussière : OPAC, qui compte la poussière, le dit plus trouble. La poussière ne se voit que dans la couleur.
- La forêt humide épaisse, d'une vapeur gris-vert : l'air y est humide, mais propre selon Artaxo. C'est l'image attendue du pays, pas une mesure.
- La hauteur du soleil de midi (de 7° de moins à 5° de plus que les 28° communs) suit le climat, pas la latitude.

## Limites

- **La brume du matin n'est pas une nappe.** Godot ne sait pas poser sa brume de distance en couche basse, et la brume en volume s'arrête à 140 m. Sa brume de hauteur (`fog_height`) ne compte pas la distance : elle voilerait aussi l'herbe sous nos pieds. Du haut d'une colline, on ne voit pas la vallée pleine, et la brume n'est pas plus claire vers les cimes ; il faudrait un `FogVolume`.
- Sans la brume en volume (réglage vidéo bas), il ne reste du matin qu'un lointain plus pâle.
- Un air plus fin montre mieux le bord du sol dessiné, à 1 km : à regarder en premier au désert et en montagne.
- Le voile du ciel ajoute de la clarté sans rien cacher derrière lui.
- La hauteur du sol sous la caméra est relue deux fois par seconde, sans lissage : en vol au-dessus d'une pente, la brume du matin peut faire de petits pas (7 % d'épaisseur au plus, par le calcul).
- À heure figée (pilote, outils d'image), c'est toujours le plein matin, brume comprise : comparer avec `--country-air=off`.
- Vu en jeu le 27/12 (`juge` : matins 8, midis 8). Restent : un peu de beige au marais le matin, une vapeur de forêt humide à pousser vers le gris-vert, et le lointain lisse d'un désert vu de haut (le sol, pas l'air). Le passage complet d'un pays à l'autre et le soir au marais n'ont pas été vus.
- Pas de saisons, ni de vent de sable.
