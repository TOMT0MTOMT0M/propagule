# Les pas des troupeaux

Mis à jour le 26/12/2026. Spec : [024](../specs/024-son-du-monde-ouvert.md), règles 17 à 25. Retour à [la vue d'ensemble](README.md).

`godot/audio/voice/herd_steps.gd` fait entendre les pattes des bêtes du monde ouvert. **Un son par vrai contact** : il écoute le signal `footfall` de chaque squelette, il n'invente ni rythme ni boucle. **Personne ne l'a écouté** : tout ce qui suit est mesuré.

## API

`open_herds.gd` crée le nœud (`steps`) et l'appelle ; `open_world.gd` lui donne ses sons (`setup`). Sans `setup`, il est muet.

| Appel | Quand | Effet |
|---|---|---|
| `setup(ambience, surface)` | une fois | `ambience` : le nœud `world_ambience` ; `surface.call(at) -> String` : la famille de sol |
| `watch(id, body)` / `forget(id)` | une bête est posée / retirée | branche et débranche son squelette |
| `contact(id, at, mass_kg, effort)` | un contact | `effort` : vitesse rapportée à la vitesse de pointe, de 0 à 1 ; `paw` (facultatif) : la patte. L'appelant répond de la bête, qui n'a pas besoin d'être suivie |
| `follow(delta, listener)` | à chaque image, après les corps | joue les contacts reçus depuis l'image d'avant |
| `moved(by)` / `clear()` | recentrage / voyage | tout suit l'origine / tout se tait |
| `make_way(kind, id, species)` | une voix de troupeau part (signal `voiced` de `herd_voices.gd`, relié par `open_herds.gd`) | alerte, fuite et menace font céder les pas ; un contact, non |
| signal `heard(id, at, family, db, rolled)` | un son part | pour les preuves ; `rolled` : plusieurs contacts en un |

## Ce qu'il fait d'un contact

1. **Il l'écarte** si la bête est cachée, en vol, à la nage, posée ou recalée depuis moins de `SETTLE_S`, ou si la même patte se repose sur place. La même, pas une autre : au pas, l'arrière se pose souvent dans l'empreinte de l'avant (un contact sur trois), et cela s'entend. `move_to` change de squelette et recopie les liens : le nœud voit le nouveau numéro et repart du silence.
2. **Il calcule son niveau** : la loi de masse du joueur (`step_law` de `world_ambience.gd`, une seule pour les deux), l'allure, la distance. Sous `HUSH_DB`, rien.
3. **Il freine la cadence, bête par bête, comme celle du joueur** : à moins de 70 ms du son d'avant, les contacts d'une bête comptent pour un seul ; au-delà de 8 sons dans la seconde, chacun perd 1,5 dB de plus, jusqu'à -9. Une patte qui vient de sonner garde son tour (`RELAY_S`) : ce sont les mêmes qui battent la foulée, le galop garde son rythme.
4. **Il lui donne une voix**, le plus fort d'abord, parmi six. Un contact qui dépasse de 10 dB ce qui reste d'un son en cours lui prend sa place.
5. **Sinon il le fond** dans le roulement : un grain toutes les 0,07 à 0,15 s, avec l'énergie des contacts sans voix, au milieu d'eux, plus sourd. Plus de contact, plus de grain.

Le sol sous la patte passe par le même chemin que pour le joueur (`trail.matter_at`, puis `surface_of`), litière, cailloutis et neige mouillée compris.

## Régler

Toutes les constantes sont en tête du fichier, chacune avec sa raison.

| Je veux… | Constante |
|---|---|
| tous les pas plus forts ou plus faibles | `BASE_DB` (rester sous 0 : jamais plus fort que le joueur) |
| moins de coups sourds | `THUD_DB` |
| plus d'écart entre marche et galop | `SOFT_DB`, `SOFT_TOP` |
| entendre de plus loin | `SCUFF_REACH`, `THUD_REACH` (portées), `SCUFF_FALL_DB`, `THUD_FALL_DB` (pentes), `FAR_HZ` |
| un grand troupeau plus discret | `CROWD_DB`, `ROLL_DB`, `ROLL_OVER_DB` |
| que les cris ressortent plus | `YIELD_DB` |

Sous un cri d'alerte, de fuite ou de menace, tous les pas baissent, jusqu'à `YIELD_DB`. Le genre de l'appel décide ; la crête du bus `Voice` ne fait que doser (un cri lointain ne creuse rien).

Bus : `WorldHerdStep0..5` et `WorldHerdRoll0..2` (coupure, côté), vers `WorldHerdSteps` (limiteur à -12 dB, à part de celui du joueur), vers `World`. La nuit, le danger et la sourdine de l'eau y jouent donc comme sur les pas du joueur.

## Mesures (26/12/2026, sans affichage, vrai mixage)

Sur l'herbe, avant le bus `World`. « Médium » : de 300 à 3 000 Hz.

**Jamais plus fort que le joueur (règle 18).** Contacts de vrais corps au galop, à 5 m ; le joueur a la même masse et les mêmes instants, appelé comme en jeu. Niveau moyen (dB) :

| Corps | Contacts/s | Joueur | Bête, avant les freins | Bête | Sons/s |
|---|---|---|---|---|---|
| 4 pattes, 555 kg | 10 | -22,8 | -22,2 | -23,7 | 7,5 |
| 4 pattes, 83 kg | 16 | -27,0 | -26,1 | -30,7 | 8,1 |
| 4 pattes courtes, 100 kg | 43 | -30,2 | -22,0 | -32,1 | 11,0 |
| 6 pattes, 49 kg | 63 | -34,1 | -30,5 | -34,9 | 8,8 |
| 6 pattes, 23 kg | 84 | -36,0 | -32,0 | -39,6 | 10,1 |

**Le galop ne s'entend pas comme des groupes suivis d'une suspension.** À 83 kg (foulée de 250 ms), les sons tombent tous les 83 à 167 ms : un battement presque régulier, un peu boiteux ; la cause est surtout dans les contacts du squelette. À 555 kg (foulée de 400 ms), écarts de 100 à 267 ms : un boitement irrégulier, que les freins de cadence accentuent. Au-delà de 40 contacts par seconde, il ne reste qu'un battement régulier, comme pour le joueur. 

**Tranché le 26/12 : on ne corrige pas le son.** Les vrais contacts, rejoués hors ligne avec dix-huit réglages du frein (écart minimal de 0 à 100 ms), donnent le même groupement avec ou sans lui : 1,20 à 83 kg, 1,27 à 555 kg (1 : battement égal ; 1,6 à 1,8 : un cheval, d'après l'écriture du test). Le réglage actuel garde 1,20 et 1,32, en médiane sur toutes les bêtes ; l'échec à 555 kg ne tient qu'à la bête mesurée. La cause est la foulée : 4,0 et 2,6 par seconde, contre 2,2 et 1,6 au passage trot-galop selon Heglund et Taylor (4,19·M^-0,15, [science-du-vivant.md](../references/science-du-vivant.md)). Des contacts plus espacés s'entendront sans toucher au son. Script : `out/essaim/dir-son/pas-preuve/freins.py`.

| Règle | Relevé |
|---|---|
| 21, portée | vingt bêtes de 30 kg au galop à 45 m : -65,1 dB, muettes à 50 m par calcul ; vingt de 400 kg à 60 m : -26,9 dB, muettes à 120 m par calcul |
| 22, vingt contre quatre au galop (83, 100 et 555 kg) | +3,7, +4,0 et +3,4 dB (médium +2,9, +4,2 et +1,1) |
| 22, un cri de fuite sur vingt bêtes au galop, médium | 13,6 dB au-dessus des pas (83 kg), 9,9 dB (555 kg) ; au pire 9,7 et 6,5 |
| 22, recul sous un appel de contact | aucun (6 dB avant, d'où un pompage) |
| 24, aigus au-dessus de 4 kHz | comme le joueur de même masse, à 0,1 point près ou moins : 1,2 % contre 1,1 (83 kg), 4,5 % contre 5,3 (23 kg, le pire) |
| 24, dix bêtes au pas à 30 m | 60 kg : -49,3 dB, 16 dB sous les pas du joueur ; 400 kg : -31,5 dB, surtout sous 100 Hz |
| 24, crête | -12 dB au plus (le limiteur travaille à partir de 400 kg, comme pour le joueur) |

Vrai sol, vraie faune et vrais corps menés par `open_herds.gd`, sans le décor (graine 1, naissance, espèces de 3 à 92 kg, 24 bêtes au plus, deux minutes) : 12 593 contacts émis, aucun d'une bête cachée, en vol ou à la nage ; 2,4 % écartés comme pattes sur place, 0,3 % comme pose récente ; aucun contact quand les bêtes sont gelées ; aucun son d'un squelette posé depuis moins de 0,5 s, voyage compris ; après un recentrage de 1 536 m, chaque son reste à moins de 0,5 m de sa bête ; quinze appels, dont trois pressants, et eux seuls ont fait céder les pas.

**En jeu** (`world-check.sh 45`, petite fenêtre, graine 1, 26/12/2026) : 20 bêtes posées, 576 pas joués sur l'herbe, la mousse et les galets, de 49 m et plus au premier, aucune erreur. Corps du joueur immobile : ni fuite, ni voyage, ni litière.

**Limites mesurées** : vingt bêtes de 555 kg au galop à 8 m font travailler leur limiteur (plus de 1 dB) 51 à 61 % du temps, 5,5 dB au pire ; jusqu'à huit, 8 % au plus. Groupement des sons d'un galop comparé à celui des contacts réels : 93 % à 83 kg, 85 % à 555 kg (90 % visés, seuil choisi après avoir vu les chiffres).

**Refaire la preuve** (sans fenêtre, une place Rust, `APPDATA` à part ; 15 min en entier, 2 min avec `--only=bed,side,effort,clear`) :

```
godot --headless --fixed-fps 60 --path godot -s res://audio/voice/herd_steps_proof.gd -- --mode=measure --contacts=<contacts.json> --out=<dossier>
python godot/audio/voice/herd_steps_measure.py check <dossier>
```

`contacts.json` (de vrais squelettes qui marchent et fuient) se met dans le dossier parent de `<dossier>` ; celui du 26/12 est dans `out/essaim/dir-son/pas-preuve/`, avec `betes.json` qui permet de le refaire par `--mode=record`. Depuis le 27/12, les bêtes de la prise sont posées par le pont, comme en jeu ; `STEPS-RECORD` dit combien, et la prise échoue si une seule retombe sur `rig.gd`. Contacts refaits ce jour-là : autant qu'avant pour sept prises, 12 061 contre 12 057 pour `arc_short` ; trois contrôles courts rejoués, tenus, pas toute la mesure. Mesure complète du 26/12 : 78 contrôles tenus, 3 non tenus (galop à 555 kg, et deux fois le limiteur à vingt bêtes). Elle date d'avant le découpage du script en deux fichiers ; depuis, seules ces quatre prises ont été rejouées, tenues. Le contrôle « vingt contre quatre » prouve peu : il tient même sans les freins de foule. Les contrôles sur les variantes, les aigus, les pas du joueur sautés, `clear`, `moved` et les bêtes cachées n'ont jamais été vus échouer sur un code cassé exprès.

## Limites

- Jamais écouté.
- La litière, le cailloutis et le sable sont décidés par les arbres et le biome **autour du joueur** (`surface_of`), pas sous la bête : à 100 m, dans un autre milieu, le sol peut être faux.
- Une bête qui patauge fait le pas « eau » du joueur ; aucune éclaboussure.
- Le son part à l'instant du contact, sans le retard de la distance (un tiers de seconde à 120 m).
- Une réception de saut fait les pas de ses pattes, sans choc à part.
- Les pas ne cèdent qu'aux cris des troupeaux. Ceux du joueur ne passent pas sur le bus `Voice` en monde ouvert : ils ne les font pas reculer.
- Deux contacts serrés d'une même bête : c'est le premier qui sonne, le plus fort seulement s'ils tombent dans la même image. À masse et allure égales, l'écart est nul ou presque.
