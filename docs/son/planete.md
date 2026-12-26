# Le son de la planète vue de haut

Mis à jour le 26/12/2026. Spec : [033](../specs/033-la-planete-s-entend.md). Retour à [la vue d'ensemble](README.md).

`godot/audio/ambience/planet_sound.gd` donne un son d'altitude discret à l'écran « Où naître ? » et au satellite. **Personne ne l'a écouté** : tout ce qui suit est mesuré.

## Où on l'entend

| Écran | Comment on y arrive | Son |
|---|---|---|
| « Où naître ? » (`globe/globe_proof.gd`) | en jeu, à chaque partie neuve : cellule ou monde ouvert | oui |
| Satellite (`satellite/satellite.gd`) | jamais en jeu : outil de studio, `scripts/satellite.sh` | branchement écrit, jamais lancé, attend l'accord de `dir-monde` ; à la main seulement, pas pour les images ni les films |
| Carte du menu de contrôle (`world/debug/debug_map.gd`) | menu de développement | non : une carte à plat, sans hauteur |

## API

```gdscript
var sound := PlanetSound.new()
add_child(sound)
sound.watch(view, spot)   # à chaque image ; spot : lieu désigné (m, monde), ou PlanetSound.NOWHERE
```

Il lit la hauteur (`view.orbit.high`) et la carte (`view.data`), quatre fois par seconde au plus. Il ne décide de rien et n'écrit rien. **Dès qu'on ne l'appelle plus, il se tait** en 0,35 s : il n'y a rien d'autre à faire pour sortir. `follow(high, place, named)` fait la même chose à la main, pour les preuves.

## Ce qu'on entend

Rien ne tourne en fond. Chaque son est une bouffée tirée seule : un passage au hasard dans une boucle de la banque, avec sa durée, sa forme, sa force et sa hauteur, puis un creux.

| Hauteur | Vent | Lieu |
|---|---|---|
| 30 km et plus (vue de départ du globe : 33 km) | bouffées de 4 à 9 s, creux de 7 à 17 s | rien |
| entre les deux | creux plus courts ; le vent grave (`wind`) se mêle au vent mince (`altitude`) | à partir de 14 km |
| 6 km et moins (au plus près du globe : 5,6 km) | bouffées de 5 à 12 s, creux de 1,5 à 5 s | plein |

Un lieu **désigné** (fiche ouverte, le lieu caché compris) s'entend plein dès qu'il est choisi, quelle que soit la hauteur ; le vent recule de 3 dB.

Le lieu vient de la carte : 25 points autour du site, ou du point visé. Mer et lacs, puis les douze biomes (`LAND`). Les deux matières les plus fortes se partagent les bouffées. Un lieu est pris quand il tient 0,4 s sous l'œil : ce qui sonnait s'éteint en 2,2 s, et la matière la plus forte du nouveau parle d'abord. Deux lieux désignés de même matière se font entendre l'un après l'autre.

| Matière | Son de la banque |
|---|---|
| mer | une vague à la fois, quatre au choix |
| lac | `ouvert-houle` |
| glace | `snowfall`, doublé d'`altitude` plus aigu |
| sable, herbe, aiguilles, feuilles, dures | la boucle du même nom du monde ouvert |
| roche (volcan) | `ouvert-roche`, doublé d'`altitude` plus grave |

La toundra donne glace et roche ; la côte, herbe et sable.

Aucune recette neuve. Neige et roche ont moins de 20 % de leur énergie au-dessus de 400 Hz : seules, elles feraient une oreille sous l'eau, d'où le souffle qui les double.

## Niveaux et bus

Bus `WorldPlanet`, vers `World` : le réglage « monde » du joueur s'applique, `--no-music` n'y touche pas. Coupe-bas à 110 Hz, passe-bas de 2,8 kHz (loin) à 3,6 kHz (près). Chaque bouffée est ramenée à une force visée (`AIR_DB`, `PLACE_DB`), corrigée par matière dans `MATTERS`.

Mesuré à pas fixe, sources de la banque (26/12/2026) :

| Mesure | Demandé | Relevé |
|---|---|---|
| De loin (33 km, trois tirages de 150 s) | moins que de près | -48,3 à -48,7 LUFS |
| De loin, temps sous -55 LUFS | 40 % au moins | 78 à 80 % |
| Lieu désigné, neuf matières (40 s chacune) | -40 à -34 LUFS | -38,3 à -35,7 |
| Lieu désigné, les dix vrais lieux de la graine 1 | -40 à -34 LUFS | -38,3 à -36,2 |
| Écart sous la musique du globe (-27,2) | 6 dB au moins | 8,5 dB au moins, en intégré |
| Énergie au-dessus de 4 kHz | moins de 3 % | 1,1 % au plus |
| Énergie au-dessus de 400 Hz, mer | du souffle | 64 % |
| Clics | 0 | 0 |

Au sommet d'une vague ou d'une rafale, la sonie momentanée monte à -27 LUFS : le niveau moyen de la musique du globe.

## Mémoire et chargement

Rien n'est demandé au menu. À l'arrivée sur l'écran : `altitude` (déjà là, l'ouverture s'en sert) et `wind`. Le son d'un lieu n'est demandé que quand on le regarde ; pas prêt, il entre dès qu'il l'est. Ce qui a été entendu reste en mémoire comme le reste de la banque (31 Mo si l'on a tout entendu).

## Sortie de l'écran

- Vers le film d'ouverture : le son s'éteint sous le rideau (0,6 s). Le premier vent du film n'arrive qu'à 13 s, son grave d'espace à 0,3 s.
- Vers le monde ouvert : il s'éteint pendant que le voile tombe (0,35 s), bien avant que le vent du monde commence.

## Preuves

```bash
godot --headless --path godot -s res://audio/ambience/planet_proof.gd -- --mode=sites --out=<x.json>
godot --headless --fixed-fps 60 --path godot -s res://audio/ambience/planet_proof.gd -- \
  --mode=<loin|pres|lieux> --out=<dossier> --sources [--places=<x.json>]
godot --headless --path godot -s res://audio/ambience/planet_proof.gd -- \
  --mode=<passages|extrait> --record --out=<dossier>
python godot/audio/ambience/planet_measure.py <dossier> <mode>...
```

- `sites` : ce que la carte d'une graine donne à entendre à chaque lieu de naissance.
- À pas fixe : `loin` (150 s à 33 km), `pres`, `lieux` (les neuf matières, ou les vrais lieux avec `--places`). Le nœud tourne plus vite que le temps réel, la preuve note chaque bouffée image par image, et `planet_measure.py` refait le son. Le mode film de Godot plante sans fenêtre, d'où ce détour.
- En temps réel : `passages` (entrée, deux changements de lieu, sortie, bande son du film) et `extrait` enregistrent le vrai mélange de Godot. Sur le même `extrait`, le son refait et le vrai s'écartent de 1,5 LU au plus sur un lieu, de 2,3 LU pendant l'approche.
- `--draw=<n>` change les tirages.

## Limites

- Personne n'a écouté : ni si le vent fait « altitude », ni si un lieu se reconnaît.
- « Où naître ? » n'a pas été essayé avec son image et son son ensemble. Sans carte graphique, la nature du sol n'est pas lue : `headless-check` (PASS) n'y a exercé que le vent. Le curseur du joueur et `--no-music` n'ont pas été essayés non plus.
- De loin, une bouffée dure 4 à 9 s mais n'en dépasse -55 LUFS que pendant 3 à 6.
- Les fiches des lieux ne disent pas toujours ce que dit la carte : Les Cheminées (« côte volcanique froide ») sonnent en feuillage, comme le sol qu'on y voit.
- Une vague est un son proche ramené au lointain par le niveau et le filtre seulement.
