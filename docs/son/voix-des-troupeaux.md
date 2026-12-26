# Les voix des troupeaux

Mis à jour le 26/12/2026. Spec : [024](../specs/024-son-du-monde-ouvert.md), règles 10 à 15. Synthèse : [voix-des-creatures.md](voix-des-creatures.md). Retour à [la vue d'ensemble](README.md).

`godot/audio/voice/herd_voices.gd` donne une voix aux bêtes du monde ouvert. Il ne décide rien : il lit les fiches de `HerdSim.step`. **Personne ne l'a écouté** : tout ce qui suit est mesuré.

## API

```gdscript
var voices := preload("res://audio/voice/herd_voices.gd").new()
add_child(voices)
voices.setup(world_seed)
```

| Appel | Quand | Effet |
|---|---|---|
| `species(numero, entry)` | la peau d'une espèce commence à pousser, quelques secondes avant sa première bête | `HerdSim.body` (`seed`, `mass_g`, `legs`, `recipe` ; facultatifs : `diet`, `temperament`) ; 13 rendus partent sur un fil, 11 pour une craintive |
| `follow(delta, orders, bodies, listener, night)` | à chaque image | `orders` : `HerdSim.step` ; `bodies` : `id -> Vector3` (mètres) des bêtes posées ; `listener` : la caméra |
| `moved(by)` | recentrage | l'origine s'est rapprochée de `by`, en mètres |
| `clear()` | voyage | tout se tait en fondu |

**Moins de calcul.** Une craintive (`temperament` 0) fuit ou ignore, même attaquée (`core_sim::fauna::react`) : ses deux menaces ne sont pas calculées, soit un quart de ses secondes de son (22 à 28 % sur cinq craintives). Si une fiche la faisait menacer quand même, le premier cri manquerait, le calcul partirait et les suivants sonneraient. Sans `temperament`, tout est calculé. Si cette règle change dans `react.rs`, revoir `kinds_of`.

**Squelette déjà lu.** `species(numero, entry.merged(HerdVoices.measures_of(plan)))` reprend cou, tête et ailes d'un `BodyPlan` existant ; il faut aussi `diet`. Sans eux, la recette est relue. La voix est la même.

Une bête sans place dans `bodies` se tait. Aucune vitesse n'est demandée : la posture suffit.

## La voix d'une espèce

Masse (hauteur), cou et tête lus sur la recette (résonance), pattes et ailes (source), régime (rudesse), graine de l'espèce (accent). Un petit écart de hauteur par bête. Au-dessus de 420 Hz la hauteur se tasse ; la râpe des stridulantes est plafonnée à 1 500 Hz de porteuse ; les voix des créatures et des chasseuses de la rive ne changent pas (48 rendus comparés avant et après, identiques).

La **forme** (`herd_form.gd`) est tirée de la graine, parfois orientée par le corps :

| Trait | Valeurs |
|---|---|
| rythme de l'alerte | un long ; deux coups ; trois serrés (pas au-dessus de 600 kg) ; coup puis tenue ; tenue puis coup |
| contour, repris par les quatre appels | monte, descend, cloche, saut |
| timbre | clair, soufflé, râpé (plus souvent chez les mangeurs de chair) |
| formants | gorge lâche, moyenne, serrée |
| fuite | 4 à 6 coups, réguliers, par paires ou pressés |
| menace | battement de 15 à 31 Hz |

## Les quatre appels

| Appel | Sens | Quand |
|---|---|---|
| contact | bref et doux, attaque de gorge puis note mobile | au calme, par groupe toutes les 12 à 40 s (jusqu'à 2,5 fois plus la nuit), une réponse une fois sur trois |
| alerte | nette, au rythme de l'espèce | la majorité du groupe fixe le joueur ; une par groupe, 25 s au moins entre deux |
| fuite | hachée | passage à `Flee` : une à trois bêtes |
| menace | tenue environ 1,5 s | passage à `Threaten` ou `Charge` ; prioritaire |

Chaque appel vise le même volume pour toutes les espèces (contact -24, alerte -19, fuite -20, menace -18 LUFS, crête -6,6 dBFS au plus), et met son corps entre 120 et 800 Hz (harmoniques et formants relevés pour les grosses bêtes) : une grosse bête s'entend sur une petite enceinte.

Quatre voix au plus, la menace d'abord. Pas de cri au réveil d'un groupe.

**La menace n'est prouvée que hors ligne** : des espèces qui menacent vivent en jeu depuis le 25/12, mais leur cri n'y a pas été relevé.

### Reconnaître une alerte

Au calme, une bête au moins guette et elles se relaient : la majorité est souvent levée sans raison (7 % du temps à trois). Si les fiches portent `wary` (la bête regarde le joueur), le nœud compte les bêtes `wary`. Sinon, repli : il compare `gaze` et `at` (un coup d'œil au calme porte à 25 m devant la bête, `look_out` de `core_sim::herds`, donc `LOOKOUT_M` doit suivre la règle). Sans `gaze` non plus, il faut tout le groupe, levé à l'instant.

## Distance et côté

Plein jusqu'à 6 m, puis -12 dB par décade, éteint à 150 m (250 m à partir de 400 kg), coupure des aigus de 8 à 1,2 kHz, côté selon la caméra. Bus `WorldHerd0..3`, vers `Voice`.

## Preuves

Fichiers jetables (faune tirée, traces d'un vrai troupeau) : `out/essaim/dir-son/voix/` (`dump/`, `trace/`).

```bash
godot --headless --path godot -s res://audio/voice/herd_proof.gd -- --mode=calls --fauna=<faune.json> --out=<dossier>
python godot/audio/voice/herd_measure.py <dossier> [<dossier des MP3>]
godot --headless --path godot -s res://audio/voice/herd_proof.gd -- --mode=trace --fauna=<faune.json> --trace=<x.jsonl>
godot --path godot --resolution 160x90 --write-movie <x.avi> --fixed-fps 60 \
  -s res://audio/voice/herd_proof.gd -- --mode=scene --fauna=<faune.json> --marks=<x.json>
```

Mesures (25/12/2026) : 13 espèces de 11 graines, 169 rendus. Au pire 0,3 % d'énergie au-dessus de 4 kHz, crête -7,1 dBFS, montée 8,8 ms ; au moins 66 % entre 120 et 800 Hz ; alertes de -21,1 à -19,4 LUFS ; 99 % des paires d'espèces se distinguent par la forme de l'alerte ou par 9 demi-tons (62 % par le seul nombre de coups, 76 % par le seul contour). Même graine, mêmes échantillons. Vrai troupeau (`core_sim::herds`, pré plat) : dix minutes au calme à 3, 5 et 8 bêtes sans alerte ; une approche : une alerte puis la fuite, avec `wary`, avec `gaze` seul et sans rien. Extraits et tableaux : `out/studio/son/faune/` (`appels_treize_especes.mp3`, `mesures.txt`). Calcul : 0,15 à 0,5 s par seconde de son sur un fil, machine chargée.

## Limites

- Jamais écouté, jamais joué avec de vraies bêtes à l'écran.
- Deux espèces peuvent tirer le même rythme et le même contour : seuls le timbre, la hauteur et la gorge les séparent alors.
- Chez les très grosses, l'alerte et la fuite ont la même couleur : seul le rythme les distingue.
- Le volume commun arrondit les crêtes (saturation douce) des appels très pointus.
- Aucune espèce de moins de 15 kg ni à râpe dans les parties tirées : cette voie n'est pas mesurée sur une vraie bête.
- Les cris ne passent pas par le chef d'orchestre : la musique ne s'efface pas devant eux.
- `wary` n'existe pas encore dans le pont : prouvé seulement sur des traces.
