# L'ambiance de la rive

Mis à jour le 23/12/2026.

Un seul nœud, `godot/audio/ambience/world_ambience.gd`, fait tout le son du monde de la rive : météo, rivière, faune, pas et gestes du corps. Le jeu lui pousse des valeurs ; il ne connaît aucune règle. Retour à [la vue d'ensemble](README.md).

```gdscript
var ambience := preload("res://audio/ambience/world_ambience.tscn").instantiate()
add_child(ambience)
ambience.connect_weather(weather)          # pluie, vent, neige, tonnerre
ambience.footstep("boue", 45.0)
```

## API publique

« Niveau » : reste en place jusqu'au prochain appel. « Coup » : à appeler à chaque événement. Valeurs de 0 à 1 sauf mention.

| Méthode | Type | Effet |
|---|---|---|
| `connect_weather(weather)` | une fois | suit `rain_level`, `wind_level`, `thunder` ; lit neige et température |
| `set_rain_level(l)`, `set_wind_level(l)`, `set_snow_level(l)` | niveau | à la main, sans météo |
| `set_water_distance(m)` | niveau | mètres jusqu'à la rivière (`INF` : aucune) |
| `set_snow_wetness(l)` | niveau | neige lourde au-dessus de 0,5 |
| `set_night(l)` | niveau | fond plus bas, plus sombre, creusé d'accalmies ; faune rare |
| `set_tension(l)` | niveau 0..1 | danger : vent, feuilles et rivière reculent de 6 dB et s'assombrissent, la faune et la vie proche se taisent, la pluie recule un peu, les voix ressortent |
| `set_glide(l)` | niveau | air sur la voilure ; remettre à 0 |
| `set_submerged(l)` | niveau | tête sous l'eau : tout s'étouffe |
| `set_breath(rythme, profondeur, froid)` | niveau | cycles par seconde ; profondeur 0 : muet |
| `aurora(l)` | niveau | souffle très haut |
| `set_fauna_seed(n)` | une fois | mêmes espèces pour la même graine |
| `announce(event, l)` | niveau | annonce d'un événement ; 0 éteint |
| `thunder(m, force)` | coup | grondement maintenant ; distance en mètres |
| `strike(m)` | coup | éclair : le grondement suit à 343 m/s |
| `footstep(surface, kg, impact_speed, leg, at)` | coup | un pas ; plus lourd, plus grave et plus fort ; les trois derniers sont facultatifs (voir « Garde-fous ») |
| `snow_dig(force)`, `snow_throw(force)` | coup | neige raclée (six par seconde au plus) ou projetée |
| `wing(&"beat"` ou `&"snap", force)` | coup | battement, toile qui claque |
| `dive(entering, m/s)` | coup | entrée ou sortie de l'eau |
| `first_breath()` | une fois par nœud | première inspiration ; l'appelant retient si elle a eu lieu |
| `drink()` | coup | gorgée d'un seul tenant (ancien geste, gardé) |
| `lap(kg)`, `swallow(kg)`, `drip_from_mouth(kg)` | coup | boire geste par geste (voir « Manger et boire ») |
| `bite(&"tendre"`, `&"dur"` ou `&"chair", kg)`, `chew(sorte, kg)` | coup | la prise, puis chaque coup de mâchoire |
| `lie_down(kg)`, `shake(kg)` | coup | se coucher, s'ébrouer |
| `land(kg, m/s)` | coup | atterrissage ; rien sous 0,3 m/s |
| `brush(m/s)` | coup, répétable | frôlement d'herbe ; s'espace seul |
| `dig(force, kg)` | coup, répétable | patte dans la terre meuble (cinq par seconde au plus) |
| `unearth(kg)` | coup | le tubercule sort de terre |
| `scurry(m, pan, taille)` | coup | petite bête qui file se cacher (trois par seconde au plus) |
| `scrape(m/s, matière, kg)` | coup, répétable | le corps frotte un obstacle ; s'espace seul |
| `bump(m/s, matière, kg)` | coup | choc d'entrée en contact ; rien sous 0,5 m/s |
| `meteor()` | coup | une note de verre lointaine |
| `masking()` | lecture | part d'un pas couverte par pluie, vent, tonnerre, troupeau |
| `is_bank_ready()` | lecture | sons de base calculés |
| `animals = false` | propriété | fait taire la faune |

**Surfaces** de `footstep` : `herbe`, `boue`, `neige`, `pierre`, `eau`, `sable`, `mousse`, `cendre`, `vase`, `galets`. Autres noms admis : `roche` et `rocher` (= `pierre`), `gravier` (= `galets`). Une surface inconnue sonne comme `herbe`. Au-dessus de 80 kg, un choc sourd s'ajoute.

## Ce qui se joue tout seul

- **Rafales**, par vent soutenu.
- **Gouttes** des feuilles après la pluie, d'autant plus longtemps qu'il a plu.
- **Glace** qui craque : sous -6 °C à moins de 25 m de l'eau.
- **Insecte** près de l'oreille : temps calme, chaud, de jour.
- **Faune**.
- **Vie proche** (ci-dessous).

La température vient de la météo branchée (12 °C sinon).

## Nuit, danger, masquage

La nuit retire au lieu d'ajouter. `masking()` rend 0 (rien n'est couvert) à 1 : pluie et vent forts, un tonnerre récent ou un troupeau proche. **Aucune règle de jeu ne le lit encore** ; la règle « la pluie couvre le bruit des pas » reste à écrire.

## La faune d'ambiance

Des animaux qu'on entend sans les voir, avec la synthèse des [voix](voix-des-creatures.md). Corps types (`Voices.FAUNA`) : `echassier` (3 kg), `sac` (200 kg), `siffleur` (0,2 kg), `stridulant` (1 kg), `nocturne` (8 kg), `troupeau` (90 kg). La graine choisit l'espèce parmi 8 par corps.

- De jour : les quatre premiers. La nuit (`set_night` ≥ 0,5) : `nocturne` et `stridulant`. Le `troupeau` seulement par `announce`.
- Appels situés : direction, distance, air (aigus perdus au loin), retard du trajet. Un second individu répond 4 fois sur 10.
- Toutes les 8 à 24 s, plus espacés la nuit, avec de longs silences. Muets sous forte pluie, neige ou grand vent.

## Manger et boire : déclencheurs

Chaque geste de l'animation appelle son son, à l'instant du contact. La masse est facultative (20 kg par défaut) : plus lourd, plus grave (hauteur plafonnée à 1,2) et plus fort.

| Instant de l'animation | Appel |
|---|---|
| la langue touche l'eau et la remonte (environ 3 fois par seconde) | `lap(kg)` |
| la tête se relève, la gorge descend | `swallow(kg)` |
| le museau sort de l'eau, une fois ; les deux ou trois gouttes sont dans le son | `drip_from_mouth(kg)` |
| les mâchoires se ferment sur la bouchée et la tirent | `bite(&"tendre"`/`&"dur"`/`&"chair", kg)` |
| chaque fermeture de mâchoire ensuite | `chew(sorte, kg)` |
| dernière déglutition du repas | `swallow(kg)` |

`drink()` reste pour qui n'a qu'un appel ; ne pas le cumuler avec `lap`. Ces sons comptent dans la limite de huit sons de mouvement. Preuve : `feed_proof.gd`. Dans `godot/shore/`, seuls `chew(&"tendre")` et `drink()` sont appelés.

## Déterrer un tubercule

- `dig(force := 0.5, mass_kg := 20.0)` : à chaque coup de patte dans la terre meuble (griffes, mottes, petits cailloux ; 0,2 à 0,35 s). `force` 0 à 1 règle le niveau (−16 à −12 dB), la masse la hauteur. Un appel à moins de 200 ms du précédent est tu : on peut appeler à chaque coup sans compter.
- `unearth(mass_kg := 20.0)` : une fois, quand le tubercule sort (radicelles qui lâchent, « pop » sourd et mouillé, terre qui retombe ; 0,45 à 0,6 s).

Les deux passent par `WorldMoves` : c'est un geste à l'air libre, qui doit rester sous le passe-bas et le limiteur des mouvements et s'étouffer tête sous l'eau (`WorldBody` échappe à ces filtres).

## Petites bêtes qui détalent

`scurry(distance_m := 3.0, pan := 0.0, size := 0.5)` : une fois, quand une petite bête dérangée par le joueur file se cacher (6 à 14 contacts de pattes dans la litière ; une variante sur quatre couine).

- `distance_m` : distance au joueur, de 1 m (−8 dB, aigus jusqu'à 7 kHz) à 12 m et au-delà (−17 dB, 1,8 kHz).
- `pan` : −1 à gauche de l'écran, 1 à droite.
- `size` : 0 minuscule et rapide, 1 taille d'un lapin (plus grave, plus espacé, 2 dB de plus).

Muet sous l'eau (`set_submerged` à 0,5 ou plus). Trois par seconde au plus. Ne compte pas dans les huit voix de mouvement du joueur, et ne se tait pas sous le danger (ses bus `WorldScurry*` sont distincts de ceux de la vie de fond).

## Frottement et choc contre un obstacle

`matière` : `&"pierre"` (râpeux, sec, grave), `&"bois"` (sourd, creux, fibreux) ou `&"metal"` (vieille tôle mate) ; une autre valeur sonne comme la pierre.

- `bump(speed, material := &"pierre", mass_kg := 20.0)` : à la première image du contact, avec la vitesse d'approche en m/s. Rien sous 0,5 m/s, niveau de −16 à −11,5 dB, plein à 4 m/s, jamais deux en moins de 200 ms. Un seul jeu de variantes, coloré par la hauteur seule (bois 0,8, métal 1,12).
- `scrape(speed, material := &"pierre", mass_kg := 20.0)` : à chaque image tant que le corps glisse, avec la vitesse de glissement en m/s. Rien sous 0,15 m/s ; niveau de −22 à −20 dB jusqu'à 2,5 m/s (corps de 30 kg ; 3 dB de plus ou de moins par facteur dix de masse) ; un grain toutes les 0,18 à 0,12 s. Rien à appeler pour l'arrêter : le dernier grain finit en moins de 0,3 s.

Les deux passent par `WorldMoves` et comptent dans les huit voix de mouvement.

## La vie proche

De petits sons ponctuels, tout près, pour que le monde ne paraisse pas vide : `life_peep` (cri bref d'une petite bête cachée), `life_buzz` (insecte posé puis reparti), `life_rustle` (quelque chose dans les feuilles), `life_plop` (« ploc » à moins de 20 m de l'eau).

- Un son toutes les 4 à 14 s, parfois 16 à 32 s de silence. Direction, distance, niveau (−15 à −24 dB) et air tirés à chaque fois.
- Jour (`set_night` < 0,25) : surtout pépiements et bourdonnements. Crépuscule : froissements et clapotis. Nuit (≥ 0,7) : de rares froissements seulement.
- Bourdonnement au-dessus de 10 °C seulement. Rien sous l'eau, sous forte pluie, grand vent, neige, ni avec `animals = false`.
- `set_tension` au-dessus de 0,3 : tout se tait, le son en cours compris ; retour 4 à 9 s après le calme.

Rien à brancher : le nœud suit les valeurs qu'il reçoit déjà. Preuve : `life_proof.gd`. Réglages : constantes `LIFE_*`.

## Annonces

`announce(event, niveau)`, pour `crue`, `brume`, `floraison`, `troupeau`, `carcasse` (mouches, d'un côté), `eboulis` (chutes répétées toutes les 9 à 16 s). Un nom inconnu est ignoré. La brume assourdit aussi vent, rivière et faune.

## Branché dans `godot/shore/` aujourd'hui

Météo, graine de faune, distance à l'eau, nuit, faune coupée quand la chasse commence, pas (sur toutes les matières que donne `land.trail.matter_at`, galets, sable, vase, mousse et cendre compris ; frôlement d'herbe haute `brush`, danger `set_tension`), neige creusée et projetée (signaux de `snow/snow.gd`), atterrir, s'ébrouer, déterrer (`dig`, `unearth`, `shore_mounds.gd`), petites bêtes (`scurry`, `shore_critters.gd`), choc et frottement contre la pierre (`bump`, `scrape`, `shore_contact.gd`), plongée, première inspiration, ailes, plané, sous l'eau (`underwater.gd`), se coucher, souffle, manger (toujours `&"tendre"`), boire, annonces (le soir pour le lendemain), aurore, étoile filante et tonnerre (`night_sky.gd`).

**Pas branché** : `masking`, `lap`, `swallow`, `bite`, `drip_from_mouth`, `chew(&"dur"` / `&"chair")`. Rien ici n'a été essayé en jouant : contrôlé par recherche des appels.

## Essayer et régler

`ambience_proof.gd` écrit les sons en WAV (voir [rendre-et-mesurer.md](rendre-et-mesurer.md)). Les réglages sont les constantes en tête du fichier (`LOOPS`, `SHOTS`, `NIGHT_DB`, `TENSE_DB`, `CALLERS`, `EVENTS`) et les volumes dans les méthodes.

## Limites connues

- Jamais écoutée. Doutes : souffle au repos peut-être inaudible sous le vent, sable et frôlement proches d'un bruit sans forme, stridulant électronique, fond de vent qui couvre les appels.
- Timbres en cours de correction au 22/12/2026.

## Garde-fous des sons de mouvement

Pas, chocs sourds, ailes, neige et frôlements passent par le bus `WorldMoves` : aigus coupés au-dessus de 4,5 kHz, limiteur à −12 dB. Jamais plus de huit sons de mouvement à la fois. Un pas ne dépasse ni −9 dB ni une hauteur de 1,2 ; deux pas sont séparés d'au moins 70 ms ; au-delà de huit pas dans la seconde, les suivants reculent. Tout se règle par les constantes `MOVE_*` et `STEP_*` en tête de `world_ambience.gd`.

Une patte qui tressaute sur place ne doit pas sonner. Le son ne peut le savoir que si l'appelant le lui dit, par l'un des trois paramètres facultatifs de `footstep` :

- `at` (point de pose, `Vector3`) : un pas reposé à moins de 8 cm d'un pas récent (2 s) est tu. Le plus simple à fournir : le signal `footfall` le donne déjà.
- `leg` (entier propre à une patte d'un corps) : 160 ms au moins entre deux pas de la même patte.
- `impact_speed` (m/s au contact) : rien sous 0,25 m/s, niveau plein à 1 m/s.

Preuve chiffrée : `godot --headless --path godot -s res://audio/ambience/steps_proof.gd -- --out=<dossier> [--spots | --keyed]`.
