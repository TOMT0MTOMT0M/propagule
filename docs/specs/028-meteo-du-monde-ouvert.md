# Spec 028 : la météo du monde ouvert

Statut : écrite par `dir-monde` le 26/12/2026, provisoire. Demandée par la décision 150 : une des reprises avant que la rive sorte du menu. Rendu existant : [spec 006](006-meteo.md). Monde : [spec 017](017-monde-ouvert.md). Vie du corps : [spec 026](026-vivre-dans-le-monde-ouvert.md).

## But

Le temps change dans le monde ouvert. On voit la pluie arriver, elle mouille le sol et le pelage, elle passe. Un désert reste sec, une forêt humide prend l'eau, la toundra prend la neige. Deux lieux éloignés n'ont pas le même temps au même moment.

## Ce qu'on garde, ce qui change

| | La rive | Le monde ouvert |
|---|---|---|
| Qui décide | `weather/director.gd`, tirage à graine, flottants, un seul lieu | une règle en Rust, entière, partout sur la carte |
| Climat | table de dix sites | la carte du monde : température, eau, biome, saison |
| Rendu | `weather/renderer.gd`, globaux `wx_*` | le même rendu, alimenté par la règle, sans ses défauts de coût |
| Effets sur le corps | froid, soif, sol glissant (`core_sim`) | les mêmes fonctions, aucune copie |

## Règles

**Le temps qu'il fait**
1. Le temps est une fonction de la graine, du lieu, de l'heure du monde et des naissances des joueurs (`core_sim::planet::sky`, neuf). Les naissances sont une liste, une par joueur, vide pour un monde sans joueur (spec 038, règle 2) ; elles ne servent qu'à la trêve de la règle 6. Le temps ne garde aucun état : une sauvegarde n'a que l'horloge et le lieu de naissance à écrire, et l'on peut lire le temps d'ailleurs ou de tout à l'heure.
2. Des fronts traversent la carte avec le vent dominant de leur latitude, celui du climat de la carte : vents d'ouest au-delà de 32,5° environ, alizés entre les deux, pas de vent d'est polaire. La pluie d'un front mesure de 4 à 11 km d'ouest en est en pays arrosé ; vers un pays sec, elle se resserre jusqu'à rien ; il se déplace assez pour passer sur un joueur immobile en une à trois minutes réelles. La carte est ronde d'est en ouest : aucune couture.
3. La règle rend, en entiers : couverture du ciel, chute (pluie ou neige selon la température du lieu et de l'heure, seuil 1 °C, les deux mêlées de 0,5 à 1,5 °C), brouillard, vent (force et sens), orage.
4. Le climat décide de la part du temps : la pluie tombe de moins de 2 % du temps au désert à 25 à 33 % en forêt humide, vérifié graine par graine. Un orage demande la chaleur et l'eau ; le brouillard, une nuit calme près de l'eau.
5. Ce qui reste au sol (mouillé, flaques, neige, gel) se calcule sur les chutes des dernières heures du monde, par la même fonction. Il ne dépend pas du chemin du joueur.
6. Le premier jour à la naissance commence sans pluie ni orage pendant trois minutes. À plusieurs, chacun a sa trêve, autour de son lieu de naissance ; où deux se recouvrent, la plus forte l'emporte.
7. Le temps ne coupe jamais le jeu : pas de pluie de plus de six minutes réelles d'affilée, sauf mousson et blizzard, huit au plus.

**Ce qu'il change en jeu** : rien de neuf dans ce lot. Le froid, le vent et l'eau passent par `core_sim::vitals` comme sur la rive ; les plantes, les bêtes et les cris n'y réagissent pas encore.

**Ce qu'on voit**
8. Pluie, éclaboussures, sol et corps mouillés, flaques, brouillard, éclairs, neige qui tombe et couvre. Rien ne tombe sous un abri ni sous l'eau.
9. Un voyage, un recentrage de l'origine et une reprise de partie ne font sauter ni le ciel, ni la pluie, ni les flaques.
10. Temps sec : aucun coût. Rien n'est dessiné, rien n'est écrit, et le sol garde sa variante sèche (`OPEN_DRY`, lot M1).
    - Écart provisoire (27/12), règles 10 et 11 : le jeu prend la variante entière du sol par temps sec aussi, et n'en change jamais ; son coût au sec n'est pas mesuré.
11. Les deux variantes du sol sont prêtes au chargement ; passer de l'une à l'autre ne se voit pas et ne fige pas l'image. Le changement se fait avant la première goutte, à ciel couvert.

## Étapes, un commit chacune

1. **La règle** (`sim-dev`) : `planet/sky.rs`, tests, page `docs/systemes/meteo-du-monde.md`. Accès par le pont : `WildSim.weather(at)`, l'appel de la vie du monde, qui a déjà l'heure et le lieu de naissance ; sans vie ouverte (pilote, preuves), `WorldGround.weather(at, day, clock)`, la même lecture sans trêve de naissance. `next_rain`, des deux côtés, dit dans combien de secondes vient la prochaine averse.
2. **Le ciel, la pluie et le sol mouillé** (`render-dev`) : un nœud `godot/weather/open_weather.gd` lit la règle deux fois par seconde, lisse, écrit les `wx_*` seulement quand ils changent. Repris à neuf, relevés dans `out/essaim/dir-monde/perf/eau-ciel-meteo.md`, partie 5 : un seul tampon pour les gouttes au lieu de 104 030 appels ; hauteur du sol lue dans les cartes déjà sur la carte graphique, pas 65 536 lectures en GDScript.
3. **Orage et brouillard.**
4. **Neige au sol**, puis la neige qui se creuse (`godot/snow`). À part si l'étape 2 prend plus d'un lot.
5. **Branchement** : `open_land.gd` et `open_world.gd` à `dir-technique` ; niveaux de pluie, de vent et tonnerre à `dir-son` (mêmes signaux que sur la rive : `rain_level`, `wind_level`, `thunder`) ; corps mouillé et froid à `dir-jeu`.

## Hors périmètre

Crue des rivières et lacs qui montent, aurore, étoiles filantes, météorite, arc-en-ciel, saisons qui changent la végétation, bêtes qui s'abritent, tempête de sable.

## Preuves de fin

- **Règle** : mêmes octets en debug et en release ; sur dix graines, part du temps pluvieux par biome dans les bornes de la règle 4 ; aucune pluie au-delà de la règle 7 en trente jours du monde, sur cent lieux tirés ; aucune couture est-ouest ; un pas de temps ou de lieu ne fait jamais sauter la couverture de plus de 5 %. Trois `reviewer`.
- **Image** : la même prairie sèche, sous l'averse, puis après ; la toundra sous la neige ; un orage de nuit. « Élevé », `juge` à côté.
- **Temps sec** : la même vue avant et après le lot, sans différence.
- **En marche** : `--ribbon=walk` sous la pluie, recentrage compris, sans erreur ; aucun gel au changement de variante du sol.

## À trancher par Tom, plus tard

La durée des averses (une à six minutes ici), et si la neige doit ralentir le corps.
