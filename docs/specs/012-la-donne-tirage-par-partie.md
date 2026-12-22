# 012 — La Donne : chaque partie est différente

**Statut :** règles écrites (voir [la page](../systemes/la-donne.md)), branchement sur la rive en cours, 22/12/2026. Demande de Tom du même jour (décisions 70 et 71). Valeurs provisoires.
**Sources :** spec 002 (`eco_sim`), spec 006 (météo, six événements rares), spec 008 et 010 (rive), décisions 24, 44 et 63, `docs/optimisation/reutilisation.md` n° 9, 14, 15, 31.
**Partage :** tirage et règles à `dir-jeu` ; corps tirés à `dir-creatures` ; places candidates, météo et mise en scène des événements à `dir-monde` ; voix à `dir-son` ; pont à `dir-technique`.

## But

Le monde reste le même : la Terre de 6200, ses dix sites, leur relief. Mais deux parties au même endroit ne montrent ni les mêmes bêtes, ni les mêmes chasseurs, ni les mêmes événements, ni la nourriture aux mêmes places. Tout sort de la graine de la partie : la même graine redonne exactement la même partie.

Aujourd'hui, la graine existe (`game_world.gd:194`, tirée à chaque nouvelle lignée) mais ne sert qu'à peu : le lot de petits, le climat du jour, quelques places. La chasseuse est la même, les plantes aussi.

## Ce qui reste fixe

- La Terre, les sites, leur relief, leur eau, leur climat moyen, leurs vestiges, leur son de fond.
- Les règles : faim, soif, froid, noyade, journée de dix minutes, justice (annonce 1,5 s avant, deux menaces pressantes au plus hors allure Rude).
- **L'ordre d'apprentissage** (décision 63) : jour 1 un seul chasseur, à pied, qui s'annonce ; jour 2 un danger du corps (maladie) et un chasseur qui attend ; jour 3 un danger du milieu (chaleur, froid) et un chasseur d'un autre genre. La Donne tire QUI tient chaque rôle, pas l'ordre des leçons.
- La première partie de toutes (profil vierge) : Donne d'accueil, tirée dans une liste réduite et douce.
- La Strate et ses dépôts ; les textes du guide.

## Ce que la partie tire

Cinq tirages, chacun avec sa propre suite de nombres (voir « Graines »).

### 1. Les espèces du site

- Le milieu du site ouvre un écosystème (`eco_sim::World::at_site(graine, …)`), avancé d'un nombre fixe de générations : selon la graine, ce ne sont pas les mêmes lignées qui ont survécu.
- La Donne en retient **quatre à six espèces visibles**, avec un plancher par site (décision 24) : au moins deux brouteurs, une petite proie, un charognard ou un fouisseur. Si l'écosystème n'en fournit pas assez, on complète dans la liste propre au site.
- Chaque espèce reçoit de son génome : taille, vitesse, défense, régime, nombre. `dir-creatures` en tire un corps (plan, proportions, robe, organes) et `dir-son` une voix accordée à ce corps.
- Ce que cela change en jeu : ce que le mêle-tout peut manger (spec 011), ce qui fuit devant soi, ce qui attire les chasseurs ailleurs que sur soi, et les nombres qui baissent si l'on prélève trop (`harvest`).

### 2. Les chasseurs

- Par partie : **deux ou trois chasseurs** parmi ceux que le site permet. Aujourd'hui trois sont écrits (Coureuse, Affût, Aplomb, `shore/beasts.rs`) ; les trois autres (Éventail, Pilleuse, Rivale) entreront dans le tirage quand leur règle existera.
- Chaque site a ses exclus (pas d'Aplomb sans ciel ouvert, pas d'Affût sans mares ni couvert).
- Chaque chasseur tiré reçoit un **corps tiré** : masse à ± 20 %, robe, organes, voix. Le nombre de pattes, la tête et la queue se tirent aussi. Trois choses ne se tirent pas : son **trait de genre**, défini comme une propriété testable et non comme un corps fixe (Affût : bas et large ; Coureuse : haute sur pattes ; Aplomb : vient d'en haut, donc porte des voiles), sa marque rouge-orangé, et sa vitesse de pointe, bornée par rapport au corps du joueur (la fuite reste possible). La règle passe ces bornes au tirage : `corps(genre, graine, pointe_min, pointe_max)` en mm/s ; `dir-creatures` retire jusqu'à tenir dedans.
- Chaque chasseur tiré reçoit un **penchant** : heures d'activité (crépuscule, nuit, aube), patience, terrain préféré. C'est ce qui s'apprend dans une partie et ne vaut pas pour la suivante.

### 3. Le calendrier

- **L'année** : sèche, humide, froide ou douce, tirée une fois. Elle biaise la météo de chaque jour (le climat du site reste la base) et la pousse des plantes.
- **Un événement par jour**, pioché sans remise dans un paquet de la partie :
  - du ciel : les six événements rares de la spec 006 (aurore, étoiles filantes, météorite…), brume épaisse, nuit sans lune, orage sec ;
  - de l'eau : crue (le gué se ferme, le courant double), étiage (un passage s'ouvre) : le plan d'eau monte ou baisse d'environ 0,3 m, berges, roseaux et carte d'écoulement restent fixes (à confirmer par `dir-monde`) ;
  - du vivant : floraison (nourriture abondante un jour), passage d'un troupeau (bruit qui couvre le sien, chasseurs détournés), carcasse échouée (nourriture du mêle-tout, attire un chasseur ; le corps couché est une recette de `dir-creatures`, pas un modèle à part), éclosion d'insectes ;
  - du sol : gel précoce, éboulis : un tas de blocs posé sur une place candidate « pied de pente », qui barre ou ouvre un passage ; le relief lui-même ne change jamais.
- Chaque événement dit ce qu'il change dans la règle et s'annonce (ciel, son, phrase du guide la première fois).
- Contraintes : jour 1, un événement doux seulement ; jamais deux événements durs de suite en Calme et en Vive ; un événement n'est proposé que si le site le permet (pas de crue sans rivière).
- La météo fine de chaque jour sort de la même Donne : l'année biaise les poids de `weather/climate.gd` et la température, et une graine par jour entre dans `director.setup` (aujourd'hui `director._rng.seed = graine + jour`, `shore_stage.gd:497`). L'état du sol (mouillé, neige, flaques) se poursuit d'un jour au suivant : on ne repart pas de zéro à l'aube.
- **Un seul événement de terrain par jour au plus**, annoncé la veille quand c'est possible (la crue suit un jour de pluie) : la Donne tire donc l'événement du lendemain en même temps que le ciel du jour.

### 4. La nourriture et l'eau

- `dir-monde` fournit pour chaque site `candidates(site, genre)` : une liste ordonnée et stable de quelques centaines de places par genre (plantes des trois sortes, mottes à tubercules, mares croupies, nids, points d'eau sûrs, pieds de pente). La Donne en retient une partie chaque jour : les plantes repoussent ailleurs.
- **La règle choisit des indices, jamais des coordonnées** : les hauteurs du terrain sont cuites sur la carte graphique en flottants et ne sont pas identiques au bit près. Pour les planchers de distance, chaque candidat porte une position arrondie au décimètre, en entiers, donnée à la règle au départ comme aujourd'hui pour les plantes.
- Seuls les objets de jeu changent d'un jour à l'autre (nourriture, mottes, nids, gîtes : quelques centaines), reconstruits à l'aube. Herbe, arbres et rochers de décor restent fixes.
- Planchers : de quoi tenir la journée à moins de 40 s de course du départ le jour 1 ; toujours un point d'eau sûr ; la quantité totale suit l'année et la courbe des jours (`shore/curve.rs`).

### 5. Les abris

- Deux ou trois gîtes possibles parmi les candidats du site ; un seul est sûr d'être atteignable sans traverser l'eau profonde (critère 7 de la spec 008 : toujours finissable).
- Les trouvailles (dépôts de Strate liés à un lieu) changent de place de la même façon.

### Et la cellule

La phase cellule tire déjà de la graine les tempéraments des lignées rivales et les ébauches (spec 009). S'ajoutent, dans un second temps : quelles lignées rivales sont présentes (trois sur un choix plus large), la répartition des amas de nourriture, et un événement d'eau par palier.

## Graines

- **Graine de partie** : 64 bits, tirée à la nouvelle lignée, gardée dans la sauvegarde, affichée au bilan.
- **Une suite par domaine** : `graine_du_domaine = mélange(graine de partie, nom du domaine, jour)`, avec les domaines `species`, `hunters`, `bodies`, `calendar`, `weather`, `food`, `shelter`, `finds`. Ajouter un tirage dans un domaine ne décale pas les autres.
- Générateur : le SplitMix64 figé de `core_sim::rng`. Entiers seulement.
- **Version** : `DEAL_VERSION` dans la sauvegarde. Une partie en cours garde la Donne de sa version ; changer les listes ne change que les nouvelles parties.
- Godot ne tire rien qui compte pour le jeu : il lit la Donne. Le hasard de pur décor peut rester côté Godot. Les `randf` de jeu existants (dont `shore_pilot.gd`) passent par la Donne.

## Où cela vit

- `core_sim::deal` (nouveau module, Rust pur) : `Deal::draw(graine, site, allure, profil_vierge) -> Deal` pour la partie, `Deal::day(jour) -> DayDeal` pour chaque jour. Rien n'est stocké d'autre que la graine et la version : tout se redéduit.
- `Deal` contient : espèces (génome, nombre, rôle), chasseurs (genre, graine de corps, penchant, jour d'entrée), année, paquet d'événements. `DayDeal` : événement, météo, places retenues, gîtes.
- `core_sim` dépend d'`eco_sim` (première utilisation : la spec 002 est enfin reliée). Préalable : un seul nom par lieu (`reutilisation.md` n° 9).
- La configuration de la rive (`ShoreSim`) est remplie par la Donne, plus par `shore_stage.gd`.
- Les listes par site (chasseurs permis, événements permis, planchers) sont une table Rust, clé du site.

## Ce que le joueur en voit

- Rien d'expliqué d'avance : on découvre.
- Au bilan et dans la pause : une ligne par partie, par exemple « Année humide. Une Coureuse pâle, un Affût. Crue au deuxième jour. », et la graine.
- Plus tard : « rejouer cette graine » dans Nouvelle lignée.

## Partage

| Qui | Quoi |
|---|---|
| `dir-jeu` | Cette spec ; `core_sim::deal` ; tables par site ; effets des événements dans la règle ; lien avec `eco_sim` ; ligne de bilan |
| `dir-creatures` | Recette d'un corps couché pour la carcasse ; `corps(genre, graine, pointe_min, pointe_max) -> recette` et `corps(génome, graine) -> recette` ; trait de genre testable par genre ; robes et organes tirés |
| `dir-monde` | `candidates(site, genre)`, liste stable par site et par genre (nourriture, eau, mares, mottes, gîtes, pieds de pente, ciel ouvert, couvert) ; météo dirigée par la Donne (année, jour) ; mise en scène des événements (crue, brume, floraison, carcasse, éboulis) |
| `dir-son` | Voix des corps tirés ; annonce sonore de chaque événement |
| `dir-technique` | Pont : lire la Donne et le jour ; graine sur 64 bits de bout en bout |

## Tranches

1. **La Donne existe et place** : module, graines par domaine, nourriture et gîtes tirés parmi les candidats, année et météo. Deux graines donnent déjà deux journées différentes.
2. **Chasseurs tirés** : genres par partie (Coureuse, Affût, Aplomb), corps et penchants tirés.
3. **Calendrier d'événements**, du moins cher au plus cher : ceux du ciel et la brume (déjà dessinés), floraison, crue et étiage, carcasse, éboulis, troupeau.
4. **Espèces par `eco_sim`** : quatre à six espèces visibles, corps tirés du génome, prélèvement.
5. La cellule.

## Fini quand

1. Même graine, même site : même Donne, empreinte identique (test).
2. Deux cents graines par site : planchers tenus partout (nourriture, eau sûre, gîte atteignable, jour 1 doux), aucune paire d'événements durs de suite hors Rude (test).
3. Deux graines voisines diffèrent sur au moins trois des cinq tirages (test).
4. Ajouter un événement au paquet ne change ni la nourriture ni les chasseurs d'une graine donnée (test d'indépendance des domaines).
5. Trois parties sur le même site, captures côte à côte : on voit au premier regard que ce ne sont pas les mêmes (bêtes, ciel, places), jugé en boucle de qualité.
6. Une sauvegarde reprise retrouve sa Donne.

## Hors de cette spec

Relief tiré par partie, sites nouveaux, règles des trois chasseurs manquants, évolution des espèces pendant la partie (spec 002, plus tard), multijoueur.

## Tranche 1 écrite (22/12/2026)

`crates/core_sim/src/deal.rs` et `sites.rs` ; pas encore branchée (pont : demande P13 de `docs/studio/pont.md`). Choix faits là où la spec était muette, provisoires :

- **Chasseurs** : la Coureuse est de toutes les parties (elle seule est à pied et s'annonce) ; l'Affût entre au jour 2, l'Aplomb au jour 3. Pas d'Affût à la Fosse Rouge ni à la Saumure, pas d'Aplomb au Lac à Deux Eaux. En Calme et en accueil : Coureuse et Affût ; sur les deux sites sans Affût, l'Aplomb vient au jour 4 (à accorder avec `Pressure` en tranche 2).
- **Événements** : 17 (les six rares de la spec 006 et onze autres). Durs : brume, nuit sans lune, orage sec, crue, carcasse, gel, éboulis. Paquet de 8 au plus, dont 2, 3 ou 4 durs selon l'allure, aucun en accueil ; épuisé, il est rebattu. La veille d'une crue, la pluie pèse cinq fois plus. Tous les événements ont la même chance : la rareté relative reste à régler.
- **Nourriture** : 90 plantes au jour 1 en Vive et année neutre (130 aujourd'hui) ; 100, 85, 75 puis 65 % selon le jour ; + 20 % en Calme, − 20 % en Rude ; de − 25 à + 20 % selon l'année. Plancher : une journée entière de faim à moins de 30 s de course en ligne droite (les 40 s, détours compris). Pas de mare croupie au jour 1. Gîtes retirés chaque jour.
- **Météo** : `warmth` (dixièmes de degré) s'ajoute à la température, `weights` (pour cent) multiplient les poids de `weather/climate.gd`, `weather.seed` remplace `graine + jour`.
- **Sauvegarde** : version, graine, site, allure, profil vierge.
- L'Anneau Muet a le rang 10 dans `sites.rs` ; `game.gd` (`_site_number`) rend encore 0 pour lui.

**Reste, tranche 2** : la rive obéit aux chasseurs tirés (`hunters`, `enters`) au lieu des jours de `Pressure` ; heures, patience et terrain appliqués ; bornes de vitesse passées au tirage du corps. Les tests de planchers tournent sur des places fictives : à refaire avec les vraies listes de `dir-monde`.

## Tranche 2 écrite (22/12/2026)

`crates/core_sim/src/shore/cast.rs` : `shore.set_cast(Cast)` juste après `Shore::new` ou `Shore::load` ; sans `Cast`, la rive se comporte comme avant (journées témoins identiques). Pont : demande P14. Choix provisoires :

- **Heures** (journée de 600 s), larges pour que chaque chasseur soit croisable avant le gîte : jour 0 à 390 ; crépuscule 210 à 480 ; nuit 300 à 600 ; aube 0 à 270 puis 540 à 600. Hors de ses heures, la Coureuse rentre à sa tanière, l'Affût reste couché sans frapper, l'Aplomb s'en va (il ne chasse jamais la nuit). Un assaut déjà annoncé se termine.
- **Patience** : multiplie la durée de la filature et de la charge de la Coureuse, et l'attente des deux autres (60 s à 100 %).
- **Terrain** : une ronde de la Coureuse sur deux y passe ; l'Aplomb ne quitte pas le sien. Terrains : berge, fourré, ouvert, hauteur (places données par Godot).
- **Calme, sites sans Affût** : l'Aplomb vient au jour 4, adouci (il ne corrige pas son piqué, se repose deux fois plus).
- Voler n'attire plus l'Aplomb avant son jour, ni dans une partie où il n'est pas tiré.
- **Deux menaces** : avec la Donne, la Coureuse renonce à sa filature si une menace de trop presse.
- **Vitesses de pointe admises**, en pour cent de celle du joueur : Coureuse 85 à 108, Affût 30 à 80, Aplomb 110 à 200 (en vol). `shore::speed_bounds`.
- Affût et Aplomb ne s'éveillent que si l'affichage dit qu'ils sont dessinés (`drawn`).

**Ce que Godot doit envoyer et lire** (`shore_stage.gd`, après le pont) : `temper` à `begin` ; `pools` (places au bord de l'eau, pour l'Affût) ; `set_cast` avec les chasseurs de `DealSim.describe()`, `drawn_ambush`, `drawn_sky`, les quatre listes de terrain ; lire `beasts[0]` et `beasts[1]` (`phase`, `at`, `height`, `aim`, `from`, `since`, `share`) et poser un corps là où la règle le dit, sans passer par le marcheur, avec un fondu au retour à la phase 0 ; dans `_drive_hunter`, quand `hunter_eager` est vrai et l'humeur 0, faire avancer la Coureuse à `cruise_speed` et non au pas (cause probable de « pas de chasseurs » : elle vient au pas de très loin).

**Reste** : l'Affût annonce environ une fois pour cinq journées dans la mesure d'essai, à régler avec les vraies places ; effets des événements (tranche 3) ; espèces (tranche 4).

## Tranche 3, part des règles, écrit le 22/12

`crates/core_sim/src/shore/omens.rs` lit `Cast.event`, déjà donné par `set_cast`. Rien n'est sauvegardé en plus ; sans `Cast`, les journées témoins sont identiques. Le tirage n'a pas changé (`DEAL_VERSION` reste à 1). L'événement dure toute la journée, sauf le troupeau. Valeurs provisoires :

| Événement | Effet dans la règle |
|---|---|
| Aurore | la perte de vue de la nuit est réduite de moitié |
| Brume épaisse | Coureuse et Aplomb vus à 15 m au plus, Affût à 8 m ; l'Aplomb ne vole pas |
| Nuit sans lune | portée de vue la nuit : 60 % de celle du corps |
| Orage sec | bruit du joueur − 25 %, mais il entend les chasseurs de moitié moins loin ; l'Aplomb ne vole pas |
| Crue | plan d'eau + 300 mm, nager coûte 300 au lieu de 200, mares croupies rincées |
| Étiage | plan d'eau − 300 mm, nager coûte 150, détente de l'Affût 3,6 m au lieu de 5,2 |
| Floraison | plantes : + 40 % de faim rendue |
| Troupeau | de 90 à 210 s : bruit du joueur et ouïe à 50 %, aucun chasseur n'ouvre d'assaut |
| Carcasse | la Coureuse y passe une ronde sur deux (places de `Build.carrion`) |
| Éclosion d'insectes | plantes : + 40 % pour le mêle-tout seul |
| Gel précoce | froid 30 s avant le crépuscule, × 1,25 (sans pousser la rigueur au-delà de 160) |
| Éboulis | trotter et courir s'entendent 25 % plus loin |
| Étoile filante, pluie d'étoiles, météorite, halo, arc-en-ciel | aucun |

`Shore::water_shift()` dit de combien déplacer l'eau ; la règle ne l'ajoute pas à `Senses::depth`, qui doit venir de l'eau déplacée. `Shore::herd_passing()` dit quand le troupeau passe. Aucun événement ne raccourcit une annonce (testé pour les 17, avec reprise de sauvegarde).

**Manque** : pont pour ces deux lectures ; plan d'eau, courant doublé, gué fermé, blocs de l'éboulis, corps de la carcasse, troupeau et annonces à l'écran et au son ; places de la carcasse à passer dans `carrion` le jour venu ; fuite des chasseurs à l'impact de la météorite (la règle ne connaît pas l'heure de l'impact). Les effets jouent dès que le pont est reconstruit, même si l'événement n'est pas encore montré.

## Chasseurs présents et ration, écrit le 22/12

Retour d'essai de Tom : « chasseurs absents ». `DEAL_VERSION` passe à 2 (les plantes garanties changent ; le tirage des chasseurs, de l'année et des événements est le même). Valeurs provisoires :

- **Rondes** : hors de sa garde, la Coureuse sort de 0 à 120 s, de 210 à 270, de 390 à 450 et de 540 à 600. Jamais plus de 120 s sans chasseur en garde, chaque jour. Le troupeau, qui écarte tout le monde, passe de 90 à 210 s au lieu de 240.
- **Premier répit** : au jour 1, avec un `Cast`, 45 s au lieu de 90 ; 60 s au lieu de 120 en Calme, 60 s aussi en accueil. Durée d'annonce, de charge et vitesse engagée inchangées.
- **Ration** : les plantes garanties atteignables couvrent deux journées de `DAY_HUNGER` (12 420) au lieu d'une, car le trot coûte 110 % et la course 220 %. Le nombre total de plantes n'a pas bougé : il couvre au moins 6,9 journées.
- Sans `Cast`, rien ne change (journées témoins identiques).

Tests : `some_hunter_is_always_about` (200 graines, 5 jours, avec et sans Affût et Aplomb dessinés), `the_first_meeting_comes_early_and_can_be_fled` (200 graines), `the_leanest_day_still_feeds` (200 graines, 5 jours).

**Reste** : les biais de météo ne valent toujours que pour le matin (côté Godot).
