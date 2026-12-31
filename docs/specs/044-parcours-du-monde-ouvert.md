# Spec 044 : un parcours de preuve du monde ouvert

**Statut (31/12/2026) :** proposée, à valider par Tom. Rien de codé, rien de lancé pour l'écrire. Suite de la décision 291. **[P]** : chiffre provisoire. **[lu]** : lu dans le code ou un journal. **[supposé]** : à vérifier dans le lot cité.

## But

Une commande joue une journée dans le monde ouvert, avec les touches d'un joueur, et rend une ligne : `DAY-CHECK: PASS` ou `FAIL`, avec le geste fautif. Un geste cassé se voit alors sans que personne joue.

**Jalon :** phase créature (5). C'est un outil : aucune règle de jeu ne change.

## Où on en est

| Outil | Ce qu'il joue [lu] | Ce qui manque |
|---|---|---|
| `world-check.sh`, dans `verify-commit.sh` | ouvre le monde, 12 s, corps immobile | tous les gestes |
| `open_tour.gd`, dans la ronde | nage, plongée, course à travers un recentrage, image de nuit ; besoins coupés (`set_untouchable`) | manger, boire, chasse, gîte, aube, mort |
| `open_life_proof.gd` (`--life=<dossier>`) | manger, boire, dormir jusqu'à l'aube, relire la sauvegarde, mourir, se relever, boire en nageant | **aucun script ne l'appelle** ; plusieurs gestes sont forcés (ci-dessous) |
| Ancienne rive (`tour.sh --start=creature`) | tout, portée comprise | ne prouve plus rien (décision 291) |

`--life` a déjà rendu `LIFE: PASS` dans une fenêtre (journal `out/essaim/dir-jeu/horloge/preuves3/nuit.log`). L'outil neuf est donc surtout un assemblage.

Ce que `--life` force [lu], et que le parcours ne fera pas :
- la touche d'action passe par une variable (`held`), pas par la vraie touche ;
- la soif est avancée en appelant la règle à la main (`_parch`) ;
- la mort vient de faux coups (`_on_struck(0, 0)`) : **aucune bête n'y frappe** ;
- on se relève par un appel à `rise()`, pas par la touche.

`--life` reste tel quel, pour ses contrôles fins (niveau de l'eau, octets, vitesse de la nuit).

## Ce que la rive nous laisse

La rive jouait ces gestes avec `shore_pilot.gd` : un pilote qui lit l'état et rend une direction, une course, une action. Elle abrégeait le jour (`--haste`) et prenait une image à chaque fait constaté (`shore_stage.gd`).

| Pièce | Sort |
|---|---|
| L'ordre d'une journée, et « un fait constaté, puis une image » | repris |
| `_walk` : aller tout droit, contourner | non repris ; `open_first_steps_proof.gd` a mieux pour ce monde (`_walk_to_mark`) |
| Fuir à l'opposé de la chasseuse | repris |
| `bait` : tourner en rond pour être trouvé | non repris : sur la rive, la chasseuse a manqué dans 5 rondes réussies sur 69 (`rondes.log`) ; ici, on va à elle |
| Mottes et geste de creuser (`shore_mounds.gd`) | pas dans le monde ouvert, voir « creuser » |
| Portée (`brood_view.gd`) | remplacée par la spec 040 |

## Règles du pilote

1. **Tout geste passe par une touche** : `Input.action_press` sur `swim_up`, `creature_run`, `creature_crouch`, `creature_act`. Le regard s'oriente par `_camera.face`, comme dans les pilotes existants.
2. **Il lit, il n'écrit pas.** Lectures : `_life.now`, `_life.heard` (compte des événements), `bites_left`, la fiche d'une bête (`Beast.told`), `_light.night`, `day()`.
3. **Deux mises en place seulement, entre deux gestes, jamais pendant** :
   - la place du corps, au sec, par `travel` : la fonction qui sert déjà au réveil après une mort ;
   - l'heure, vers l'avant, par `force_hour`, arrêtée **avant** chaque seuil (0,97 ; jamais 1, 2 ou 3), pour que le jeu passe lui-même le crépuscule, la nuit et l'aube.
4. **Interdits** : `held`, `refill`, `set_untouchable`, `hasten`, `summon`, `strike`, `_on_struck`, `rise`, `tick`, `_lead`, et toute écriture dans `now`. Le script refuse de partir s'il en trouve un dans `open_day.gd`.
5. **Départ fixe** : graine 1, lieu par défaut (`meltwater_pool`), corps d'essai, vie neuve (`--fresh`), temps clair (`--weather=sec`), dossier de joueur vidé à chaque lancement.
6. **Pas de temps fixe** : `--fixed-fps 30`, soit un pas de la règle par image. Le déroulement ne dépend plus de la vitesse de la machine, et le ralenti sous 25 images par seconde (décision 292) disparaît. Déjà employé par nos bancs ; pas encore essayé avec le monde entier [supposé, J1].
7. **On attend un fait, pas une durée.** Le sol, les plantes et les peaux des bêtes se calculent sur des fils : leur délai varie. Chaque attente a une patience en temps de jeu et une limite en temps réel.
8. **Même verdict, pas même film.** Le pilote fixe le hasard de Godot (`seed(1)`), car `open_herds.gd` tire au sort. Deux lancements peuvent quand même différer de quelques pas.

## Les gestes

Une vie neuve naît avec faim et soif à moitié. Sans boire, la soif est vide en 180 s [lu, calcul]. On joue donc boire d'abord, sans rien forcer.

| N° | Geste | Comment on le provoque | Ce qu'on vérifie | Temps de jeu [P] |
|---|---|---|---|---|
| 1 | **Boire** | posé au sec à 30 m de l'eau que le jeu connaît ; marcher jusqu'à elle ; tenir l'action | « Boire » proposé (`target` 2, `water` 1), événement 1, soif remontée, corps pas enfoncé de plus de 0,1 m | 25 s |
| 2 | **Manger** | marcher à la plante la plus proche ; tenir l'action | `target` 1, événement 0, faim remontée, une bouchée de moins, puis plante vide et cachée | 15 s |
| 3 | **Creuser** | aller à la racine la plus proche (sorte 5) ; tenir l'action | comme manger, sur une racine | 25 s |
| 4 | **Être chassé et fuir** | posé à 110 m d'un groupe de chasseuses, face à lui ; attendre qu'il soit là ; marcher vers lui ; dès l'annonce, demi-tour et course | posture 4, puis 6 ; la chasse finit ; aucun coup (événements 5, 9, 11) | 40 s |
| 5 | **Dormir au gîte** | heure à 0,97 ; posé à 15 m du gîte ; entrer à pied ; au crépuscule, tenir l'action | événements 8 puis 6, « Dormir » proposé, `resting` vrai, chaleur tenue | 20 s |
| 6 | **Passer l'aube** | garder l'action tenue toute la nuit, sans toucher à l'heure ; relâcher à l'aube | événements 7 puis 10, une fois chacun ; jour + 1 ; lumière revenue ; sauvegarde écrite ; **2 s après, la touche d'avancer déplace le corps d'un mètre** et l'heure avance | 30 à 45 s |
| 7 | **Quitter et reprendre** | rouvrir la même vie, comme `open_moves_proof.gd` | même jour, même faim à 0,05 près, même gîte, à 10 m au plus | 5 s, plus un chargement |
| 8 | **Mourir d'une vraie bête** | revenir devant les chasseuses et ne plus bouger | événement 5 (blessée), puis 11 (première mort rattrapée), puis 9 ; `cause` 10 ; `killer` est l'espèce du groupe ; le voile la nomme | 60 à 150 s |
| 9 | **Se relever** | relâcher puis presser l'action devant le voile | vivante, au gîte à 5 m près, jour gardé, faim et soif à moitié au moins, répit en cours, on peut marcher | 10 s |
| 10 | **La portée** | spec 040, pas codée [lu] | rien pour l'instant : le verdict l'écrit | 0 |

Précisions :

- **Creuser.** Dans le monde ouvert, une racine se mange comme une baie : il n'y a **ni geste ni règle de creusage** [lu]. L'étape prouve qu'une racine nourrit, et le verdict dit « racine ». Le jour où le geste existe, on l'ajoute ici.
- **Trouver les chasseuses.** Aucune place écrite en dur : la reprise de la faune (décision 294) la fausserait. Rust sait déjà chercher (`Sowing::strong`, `Sowing::nearest`), mais le pont ne l'expose pas. On ajoute **une lecture** : `HerdSim.nearest_hunters(near, from_m, rings)`, qui rend l'espèce et la place. `from_m` vaut 1 100 : à moins d'un kilomètre de la naissance, la règle 23 peut retirer le groupe les trois premiers jours.
- **Pourquoi 110 m.** Un groupe s'éveille à 130 m. À moins de 90 m, il ne s'éveille plus ; à moins de 80 m, il attend d'être hors du champ [lu].
- **La fuite peut rater** si l'espèce court plus vite que nous. J3 mesure les deux pointes et retient la première espèce plus lente que le corps d'essai. S'il n'y en a pas, on fuit dans l'eau, où une bête d'écart +1 renonce.
- **La mort est longue** parce que la première est offerte, avec 30 s de répit. C'est voulu : les deux chemins sont joués.

Quand la spec 040 sera codée, l'étape 10 deviendra : s'endormir la faim à 60 % au moins, trouver trois petits à l'aube, marcher jusqu'à l'un, presser l'action ; vérifier que le corps a changé, que les autres sont restés et que la sauvegarde garde le nouveau corps.

## Deux longueurs

| | Gestes | Temps de jeu | Temps réel visé [P] | Où |
|---|---|---|---|---|
| **Court** | 1, 2, 3, 5, 6 | 115 à 130 s | 2 min 30 au plus, chargement compris | `verify-commit.sh`, et chacun avant de rendre un lot |
| **Complet** | 1 à 9 | 4 à 6 min | 7 min au plus | la ronde, à la place de l'ancienne rive |

Le chargement a pris de 8 à 29 s dans sept vérifications [lu]. Le gain du pas fixe n'est pas mesuré : si la machine calcule moins de 30 images par seconde, le parcours dure plus longtemps, sans changer de verdict.

## Le verdict

Commande : `bash scripts/day-check.sh [--full] [--only=<geste>]`. Journal : `out/day-check.log`. Une ligne `DAY: <geste> OK|MANQUÉ|CASSÉ …` par geste, puis une seule ligne finale :

```
DAY-CHECK: PASS (court, 5 gestes sur 5, 96 s ; pas dans le jeu : creusage, portée)
DAY-CHECK: FAIL (boire CASSÉ : action tenue 6 s, soif 0,41 puis 0,40 ; voir out/day-check.log)
DAY-CHECK: FAIL (chasse MANQUÉE : aucune chasseuse posée en 60 s)
DAY-CHECK: REFUSED (Tom joue)
```

- **CASSÉ** : la situation était là, l'effet n'est pas venu. **MANQUÉ** : la situation n'est pas venue. Les deux sont un échec : un geste non joué n'est jamais un succès.
- Un geste raté n'arrête pas les suivants, sauf la mort de l'essayeur.
- Toute ligne `SCRIPT ERROR`, `SHADER ERROR` ou `ERROR:` est un échec. Les fuites à la fermeture sont écartées avec les motifs de `tour.sh` (`LEAKS`).
- `--only=` pose le corps droit devant le geste demandé. Il rend `DAY-CHECK: PARTIAL`, jamais `PASS`.
- Le nom garde `CHECK: PASS` et `CHECK: REFUSED`, que `verify-commit.sh` sait lire.

## Place dans l'échelle de preuve

- **Barreau 3** : le parcours court. Même petite fenêtre que `world-check.sh` (480 × 270, qualité basse). Il ne juge ni image, ni vitesse, ni son.
- **Barreau 6** : le parcours complet, dans la ronde.

**`verify-commit.sh`.** Un seul des deux contrôles tourne, jamais les deux : `day-check.sh` ouvre le même monde, donc il contient `world-check.sh`.

| Depuis le dernier PASS, le lot touche | On joue |
|---|---|
| `crates/`, `godot/world/`, `godot/shore/`, `godot/locomotion/`, `godot/creature/`, `godot/game/` | `day-check.sh`, court |
| un autre dossier de `godot/` déjà surveillé (paysage, météo…) | `world-check.sh`, comme aujourd'hui |
| rien de tout cela | rien, comme aujourd'hui |

`VERIFY_DAY=1` force, `VERIFY_DAY=0` retombe sur `world-check.sh`. Surcoût : environ 2 min sur 7 à 10, pour ces lots seulement.

**`ronde.sh`.** Le bloc `RONDE_RIVE` devient `RONDE_JOUR` (1 par défaut) : `day-check.sh --full` après `tour.sh`. La ligne de `rondes.log` gagne `; JOUR PASS (9 gestes sur 9)`. L'ancienne rive sort de la ronde ; ses scripts restent.

## Avec ou sans fenêtre

| Sans affichage | Avec une fenêtre |
|---|---|
| les règles, en Rust : dormir, blessure puis mort, reprise, répit, chasse contre une vie (`core_sim`, tests `wild` et `herds`) | tous les gestes ci-dessus |
| la bouche et l'eau sur un sol d'essai (`open_drink_proof.gd`) | |
| la lecture du verdict (`day-check.sh --self-test`, sur des journaux d'exemple) | |

Le monde ouvert **ne s'ouvre pas sans affichage** : son sol est cuit sur la carte graphique (`LANDSCAPE: no compute device`) [lu]. Un sol sans carte graphique serait un autre chantier.

**Une seule fenêtre de jeu sur la machine** : le script passe par `window-token.sh`.
- Court : `window_small_take`, garde de 240 s [P].
- Complet : `window_token_take` avec `TOUR_ROUND=1`, comme le second parcours d'aujourd'hui. Avec `window_small_take`, il attendrait la fin de la ronde dont il fait partie, donc pour toujours [lu]. Hors de la ronde, `--full` est refusé, comme un parcours complet de `tour.sh`.

## Hors périmètre

- Juger une image, un son, une animation ou une vitesse.
- Coder le creusage, la portée ou la morsure du joueur : le pont n'appelle pas encore cette dernière [lu].
- Vol, plongée, recentrage, pause, amis, corps d'une lignée : ils ont leur preuve (`open_moves_proof.gd`, `open_tour.gd`, `open_pause_proof.gd`, `open_friends_proof.gd`).
- Froid, maladie, noyade, chaleur : prouvés en Rust, pas en jeu.
- Autres graines et autres lieux ; tout réseau.
- Supprimer les outils de la rive.

## Lots d'une heure

| Lot | Contenu | Fichiers | Agent |
|---|---|---|---|
| J1 | Le pilote court : gestes 1, 2, 3, 5, 6 | `godot/world/open_day.gd` (neuf) ; une ligne dans `open_life.gd` (`--day=court` ou `complet`) ; `day` ajouté à `PILOTED` dans `open_world.gd`, sinon la fenêtre se met en pause dès qu'elle perd la main | `godot-dev` |
| J2 | Le script, son verdict, son essai à vide | `scripts/day-check.sh` (neuf) | `godot-dev`, avec J1 |
| J3 | Les chasseuses : lecture du pont, puis geste 4 | `crates/godot_bridge/src/herds.rs`, `core_sim/src/herds/sow.rs` ; `open_day.gd` | `sim-dev`, puis `godot-dev` |
| J4 | Reprendre, mourir, se relever : gestes 7 à 9 | `open_day.gd` | `godot-dev`, après J3 |
| J5 | Branchement et pages | `verify-commit.sh`, `ronde.sh`, `echelle-de-preuve.md`, `verifier-et-lancer.md`, `vivre-dans-le-monde.md` | `dir-technique`, après les preuves de J2 pour le court, de J4 pour le complet |
| J6 | La portée : geste 10 | `open_day.gd` | `godot-dev`, après le lot C5 de la spec 040 |

J1 et J2 suffisent pour fermer le plus gros trou. Le court se branche sans attendre J3.

## Preuves de fin

1. **Il passe** : dix lancements de suite du court, cinq du complet, même verdict. Durées relevées et écrites ici.
2. **Il attrape** : dans un arbre à part, on casse un geste à la fois, et le verdict nomme ce geste. Cinq casses au moins : la touche d'action ignorée, une plante qui ne se vide pas, le réveil qui ne rend pas la main (le défaut du 23/12), les coups des bêtes débranchés, la reprise loin du gîte. **Sans cette preuve, l'outil n'est pas fini.**
3. **Il ne triche pas** : aucun appel interdit par la règle 4.
4. **Il refuse** quand Tom joue : `REFUSED`, code 75, sans mettre un commit en cause.
5. Un `reviewer` relit J3 (Rust), contre cette spec.

## Risques

| Risque | Parade |
|---|---|
| Un verdict qui change d'une fois à l'autre : personne ne le croirait plus | dix PASS de suite avant de brancher ; attendre des faits ; un geste instable sort du court, avec une note au tableau, sans affaiblir son contrôle |
| La reprise de la faune (décisions 293 et 294) change les chasseuses | la place se cherche à chaque lancement ; s'il n'y en a plus, `MANQUÉ` le dit |
| Une bête approche pendant un autre geste | le court ne quitte guère la naissance, où aucune forte ne vit à moins de 200 m du semis ; un coup reçu s'écrit dans le verdict |
| Le pas fixe gêne le son, la physique ou les fils | essayé en premier dans J1 ; sinon `--max-fps 60`, et des patiences plus longues |
| La carte graphique : gels déjà vus sur ce PC | une fenêtre, petite, qualité basse ; le court remplace `world-check.sh` au lieu de s'y ajouter |
| La file des vérifications s'allonge | déclenché par dossier ; si le court dépasse 3 min, la racine passe dans le complet |

## Ce que je n'ai pas vérifié

- Les durées sont des calculs, sauf la marche jusqu'à l'eau (11 s) et le chargement, lus dans des journaux.
- Qu'une racine pousse à moins de 90 m de la naissance. Le lieu est une prairie, où une plante sur trois environ est une racine : très probable. Sinon, on change de lieu.
- Qu'une chasseuse plus lente que le corps d'essai vit au-delà d'un kilomètre. La page des troupeaux en a vu une frapper deux fois avec la graine 1, sur un semis plus ancien.
- Que la nuit dort aussi vite au pas fixe : 26 s en théorie, 5,5 fois la vitesse normale au dernier relevé, soit 38 s.

## Ce qui dépend de Tom

| Question | Pris en attendant |
|---|---|
| Un outil neuf, alors que la campagne en cours est l'optimisation ? | oui pour J1 et J2, qui la protègent : elle touche ces mêmes scripts. Les autres lots après elle |
| Retirer l'ancienne rive de la ronde pour de bon ? | oui, dès que le complet passe |
| Deux minutes de plus par vérification de gameplay ? | oui |

**Ce qui ferait réviser cette spec** : un monde ouvert qui s'ouvre sans affichage (tout passerait au barreau 2), ou plus d'un faux échec sur vingt lancements.

## Retouches demandées par `dir-technique` (31/12/2026, lecture et contrôle partiel du code, rien lancé)

1. La ronde jouerait la journée deux fois (le court dans `verify-commit.sh`, puis le complet qui le contient) : la ronde appelle la vérification avec `VERIFY_DAY=0`.
2. Les preuves de fin coûtent environ une heure de fenêtre (dix courts, cinq complets, une casse par geste). Avec une seule fenêtre sur la machine, J1 et J2 se font **après** la campagne d'optimisation, et non pendant.
3. `ronde.sh` ne cite que `WORLD-CHECK`, `SHORE-CHECK` et `SMOKE` dans sa ligne d'échec : y ajouter `DAY-CHECK` dans J5, pour que `rondes.log` dise quel geste a cassé. `verify-commit.sh` nomme déjà le script qui a échoué (corrigé par `dir-technique` le soir même).
4. Hors périmètre, à écrire en clair : le pas fixe cache les défauts de lenteur (images longues, ralenti sous 25 images/s). `tour.sh` et le banc les couvrent.

Contrôlé et juste : aucune option `--day` n'existe déjà ; le hasard de `open_herds.gd` est bien celui que `seed(1)` fixe ; `force_hour` existe dans la vie du monde ouvert.
