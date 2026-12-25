# Spec 026 — Vivre dans le monde ouvert : manger, boire, le danger, la mort, le gîte

Demande de Tom, 25/12/2026 : passer au monde ouvert. Statut : écrite par `dir-jeu`, provisoire. Troisième pas du chantier, après les bêtes paisibles ([troupeaux.md](../systemes/troupeaux.md)) et la première espèce forte. Monde : [spec 017](017-monde-ouvert.md). Espèces : [spec 018](018-especes-du-monde.md). La rive : [spec 008](008-creature-jouable.md) et [page des sens](../systemes/rive-sens-et-regime.md).

## But

On marche dans le monde ouvert avec les mêmes besoins que sur la rive. On a faim, on trouve à manger ; on a soif, on cherche de l'eau douce ; une bête plus forte peut nous blesser, puis nous tuer ; on se relève au dernier gîte. Aucun écran n'arrête la partie, et le jour suivant commence tout seul.

**Jalon** : phase créature (jalon 5).

## Ce qu'on garde, ce qui change

Les besoins sont déjà réglés et joués sur la rive. Ils sortent de `Shore` dans une pièce commune, `core_sim::vitals`, que la rive et le monde ouvert appellent. **Une seule règle, jamais deux copies.** Ce qui est propre à la rive y reste : sa chasseuse, ses deux bêtes, ses présages, sa nuit qui finit par la couvée.

| | La rive | Le monde ouvert |
|---|---|---|
| Danger | la Coureuse, l'Affût, l'Aplomb | les espèces de la province (`herds`) |
| Nourriture | quinze plantes posées à la main | semée par carré, d'après le biome |
| Eau | rivière et flaques | lacs et rivières de la carte ; la mer est salée |
| Aube | fin de la nuit, écran de couvée | un nouveau jour, sans écran |
| Mort | reprise à la rive de départ | reprise au dernier gîte où l'on a dormi |

## Règles

**Le corps**
1. Faim, soif, chaleur, blessure, noyade, chute et maladie : les valeurs et les fonctions de la rive, sans un changement. Les épreuves de la rive passent au bit près avant et après l'extraction.
2. L'horloge tourne en rond : jour, crépuscule, nuit, aube, dix minutes en tout, puis le jour d'après. Le numéro du jour compte (règle 23 de la spec 018, allure des bêtes).

**Manger**
3. La nourriture est semée par carré de 32 m, en entiers, d'après la graine, le biome et la saison du lieu : baies, pousses, champignons, racines à creuser. Même graine, mêmes plantes. Elle ne pousse ni dans l'eau, ni sur une paroi, ni dans un tronc.
4. De jour, en marchant droit, on passe à 25 m d'une nourriture toutes les 45 s au plus dans un biome vert, 120 s au désert et sur la glace. Un corps qui ne mange pas de plantes trouve autant de proies à −1 ou −2 : à compter, pas à supposer.
5. Une plante mangée reste vide le jour même et repousse au bout de deux jours. On n'écrit dans la sauvegarde que les plantes vidées depuis moins de deux jours.
6. Ce que le corps sait manger vient de sa morphologie (`Build`), comme sur la rive.

**Boire**
7. On boit à l'eau douce : lac, rivière, flaque. Eau à 400 m au plus, 1 000 m au désert et en savane (spec 017, règle 12) : mesuré sur dix planètes, et ce qui manque est dit à `dir-monde`. Depuis un gîte, l'eau est à 700 m au plus partout : une reprise rend la moitié de la soif, soit environ 800 m à pied, et plus loin on mourrait en boucle.
8. La mer se boit, et elle punit : la soif baisse plus vite pendant une minute. Le joueur l'apprend une fois, par un signe du corps, jamais par une fenêtre.

**Le danger**
9. Un contact (`strikes`) vaut une morsure de la rive : la première blesse, la seconde avant que la plaie se ferme tue. Le dommage dépend de l'écart : à +2, la première blessure laisse aussi boiter 20 s. Après un coup qui blesse, aucun autre ne porte pendant 2 s : deux bêtes ne tuent pas un corps intact d'un seul élan.
10. Tout ce que la rive accorde au joueur vaut ici : 1,5 s d'annonce, deux menaces au plus, 30 s de répit après une reprise, première mort rattrapée une fois.
11. Au gîte, les bêtes s'arrêtent dehors. Dans l'eau, celles d'écart +1 ou moins renoncent (règle 24 de la spec 018). Une territoriale y menace au plus : ni charge ni poursuite, même provoquée ou attaquée.

**La mort et le gîte**
12. Le premier gîte est au lieu de naissance. On en ouvre d'autres en y dormant une nuit ; où ils sont posés viendra des abris de la spec 017 (règle 11). Ce lot n'en a qu'un.
13. Mourir ramène au dernier gîte, même corps, réserves à moitié au moins, l'heure ramenée avant le crépuscule. Le monde ne recule pas : les plantes mangées le restent.
14. Aucune mort sans cause dite : une phrase, celle de la rive, avec le nom de ce qui a tué.
15. Trop loin pour rentrer avant la nuit : on peut survivre dehors, dans l'eau de nulle bête et sous un couvert, au prix du froid. Tapi, au sec et sous un couvert, la rigueur du lieu est plafonnée à 100 % : un corps qui a chaud au crépuscule passe la nuit partout. Rien n'oblige à revenir.

**L'écran**
16. Le souffle seul est permanent ; faim, soif et chaleur se lisent sur le corps, leur jauge ne vient que sous 40 % (décision 45).
17. La sauvegarde du monde ouvert porte la place, les besoins, l'horloge, le jour, le gîte et les plantes vidées, avec un numéro de version. Une sauvegarde sans ces champs se lit encore.

## Hors périmètre

Couvée et éditeur (avec le départ du globe), compagnons, tuer et manger une bête, chasse entre espèces, `eco_sim`, météo par région, abris du monde, vol, multijoueur, optimisation (décision 119).

## Lots

| Lot | Contenu | Fini quand | Fichiers |
|---|---|---|---|
| V1 | `vitals` sort de `Shore` | toutes les épreuves de la rive et du serveur inchangées, une rive rejouée donne la même sauvegarde au bit près | `core_sim/src/vitals.rs`, `shore.rs`, `shore/harm.rs` |
| V2 | `core_sim::wild` : horloge en rond, danger, mort, gîte, sauvegarde | tests des règles 2 et 9 à 15, sans carte | `core_sim/src/wild.rs` |
| V3 | nourriture semée, eau douce | règles 3 à 8 mesurées sur dix planètes, chiffres dans la page | `core_sim/src/wild/forage.rs` |
| V4 | pont `WildSim`, scène : manger, boire, gîte, jauges, mort | une partie jouée par le pilote : naître, manger, boire, être blessé, mourir, se relever au gîte ; images regardées | `godot_bridge/src/wild.rs`, `godot/world/open_life.gd` ; `open_world.gd` par correctif à `dir-technique` |

V1 et V2 ne demandent rien à personne. V3 lit les lacs de la carte ; V4 attend que `dir-technique` les dessine. Page à écrire au premier commit : `docs/systemes/vivre-dans-le-monde.md`.

## Ce qui reste ouvert

- Dix minutes par jour, c'est court pour un monde de 64 km : à revoir quand on y jouera (rien d'autre n'en dépend que l'horloge).
- Les plantes à manger ont besoin d'une forme qui se voie de loin dans chaque biome : on part des objets de la rive.
- Un corps carnivore a peu à manger tant qu'on ne peut pas tuer : il se rabat sur les charognes et les œufs de la rive.
