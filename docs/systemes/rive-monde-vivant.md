# La rive vivante : plus de monde, plus de choses à faire

Retour de Tom (22/12 au soir) : « Monde trop vide : très peu de créatures, peu de choses à faire. »
Retours antérieurs liés : « rien à faire en vol », « allures invisibles ».
Page d'exécution de la direction Jeu, écrite le 23/12. Décision provisoire à la fin de `docs/propositions/decisions.md`.

Lu dans le code, pas mesuré en jeu, sauf mention. Les coûts sont des budgets supposés.

## 1. Constat

### Ce qui vit sur la rive

| Être | Quand | Ce qu'il est à l'écran |
|---|---|---|
| Le joueur | toujours | corps complet |
| La Coureuse | jour 1 | corps complet, le seul autre être du premier jour |
| L'Affût | dès le jour 2 | corps complet, seulement quand la règle le fait apparaître |
| L'Aplomb | dès le jour 3 (jamais en Calme, sauf si l'on vole) | idem |
| Scarabées, 162 moucherons, 420 grains de pollen | toujours | millimétriques (`fauna.gdshader` : 3 mm), invisibles pour un corps de 19 kg |
| Troupeau | un des 17 événements de la Donne | **rien à voir** : une phrase et des cris lointains |
| Carcasse | idem | **rien à voir** : une place dans la règle, un son |
| Éclosion d'insectes | idem | **rien à voir** |

Donc, au premier jour : **deux corps visibles**, dont un qu'on fuit.

### Ce qu'il y a à faire, une journée type (jour 1, allure Vive)

Horloge de la règle : crépuscule 6 min 30, nuit 7 min 30, aube 10 min ; au gîte la nuit passe en 20 s environ.

| Minute | Ce que la règle propose | Ce qui est neuf à l'écran |
|---|---|---|
| 0 à 1,5 | répit de la Coureuse (90 s) ; boire, manger | accueil, phrase de l'événement du jour |
| 1,5 à 4 | la Coureuse rôde ; la soif (partie à 50 %) demande une gorgée | une chasseuse, parfois |
| 4 à 6,5 | la faim (partie à 60 %) demande quelques plantes | rien |
| 6,5 à 7,5 | rentrer au gîte | la lumière baisse |
| 7,5 à 10 | dormir, puis choisir un petit à l'aube | la portée |

- Plantes : 107 sur 346 le jour 1 (journal de parcours). Une plante rend 18 à 33 % de faim (3 bouchées, environ 3 s) : **4 ou 5 plantes et 2 gorgées suffisent à la journée**, soit moins d'une minute d'actes sur dix.
- Verbes : marcher, courir, se baisser, bondir, boire, manger, dormir. Voler et plonger existent, mais rien n'est à atteindre en l'air ni sous l'eau.
- Les allures changent le bruit (4, 8, 14, 25 m, 2 m baissé) et `tick` rend `noise` : aucun affichage ne s'en sert.

### Ce qui existe et n'est pas branché (vérifié le 23/12)

| Pièce | État |
|---|---|
| Tubercules à creuser (`mounds`, `dig`, `dug()`, événement `DUG`) | **branchés** (`94680dd`) : `shore_mounds.gd`, `shore_places.gd`, force en sol meuble (décision 93) |
| Nids d'œufs (`set_build`, `picked()["nests"]`, refus du brouteur) | prêt ; `trame_passage.apply` envoie `nests` vide |
| Charogne | branchée, mais sans aucune image, et posée seulement le jour de l'événement |
| Mottes et nids de la Donne (`day()["mounds"]`, `["nests"]`) | tirés ; `shore_deal.pick_day` ne donne aucune place candidate |
| `FaunaSim.species_body` | jamais appelé sur la rive (banc seulement) |
| `field()`, `experience`, `touch_loss` | jamais appelés |
| Eaux croupies (`foul`) | prêtes, non passées : ajoutent un danger, pas de vie. Hors de cette page |

Depuis la dernière note de `dir-jeu.md`, `sightings`, `sight`, `spotting`, `bite_pace`, `bites_per_plant`, `picked`, `refused` sont appelés (`shore_senses.gd`, `shore_meal.gd`).

## 2. But de jeu

Sortie de l'eau, la petite espèce arrive sur une rive **habitée**, qui réagit à elle. Sans texte de quête ni inventaire : le monde montre où aller.

- Toujours **quelque chose qui bouge** dans les 15 m, et **quelque chose à aller voir** au loin (charognards qui tournent, troupeau sur l'autre berge, envol d'oiseaux).
- Toutes les 30 à 60 s, une petite occasion : une motte à creuser, un nid, une bête qui détale, un saut de poisson.
- Deux ou trois rencontres par journée : le troupeau, une carcasse, un chasseur.
- Une surprise par journée, tirée par la Donne (éclosion, passage, chute d'une pierre du ciel).
- Les allures se **voient** : ce qui fuit fuit à la distance où l'on s'entend. Baissé, on traverse sans rien déranger ; au galop, la rive se vide devant soi.
- En vol : des volées à traverser et des repères qu'on ne voit que d'en haut.

## 3. Tranche 1 : sans règle Rust ni DLL

Tout le neuf va dans `godot/shore/life/` (`shore_stage.gd` fait 1359 lignes : n'y ajouter que le câblage).

### Règles communes au décor

- Un décor **n'est jamais une règle** : il lit `now`, la place du joueur et celle de la Coureuse, et n'écrit rien. Rien de lui n'est sauvegardé.
- Aucune instance de `Creature`, aucun `setup`, aucun squelette : maillages procéduraux simples en `MultiMesh`, pattes, ailes et nage animées dans le shader de sommet.
- Hasard tiré de la graine de la partie et du jour (`RandomNumberGenerator` semé), pour que deux parties diffèrent.
- Chaque couche a une plage de taille du joueur (`player.plan.hip_height`). Hors plage : aucune instance et `process_mode` désactivé, pas seulement caché.
- Budget de toute la tranche (supposé, à mesurer une fois à la fin) : 1 ms de carte, 0,5 ms de scripts, 10 appels de dessin, moins de 300 bêtes simulées par le processeur en tout.
- Créatures, formes et noms originaux.

### Fait au 23/12 (T1.1 et tubercules)

- **Petites bêtes** (`b65cdab`, `shore/shore_critters.gd`) : 18 sauteurs sur la berge, 22 filantes dans l'herbe, entre 3 et 22 m du joueur. Elles lisent le rayon de bruit du joueur, détalent quand elles l'entendent et reviennent au calme ; la chasseuse les dérange aussi. Décor seul, rien de sauvegardé, couche absente si le corps est trop petit ou trop grand pour les voir. Aspect refait en `15f946c` (`shore_critters.gdshader`) : sauteur d'une seule peau mouchetée, filante à plaques, moins de 800 triangles chacun. Restent la paupière du sauteur, qui traverse l'œil comme une corne, sa peau trop lisse, et des bêtes presque invisibles à 5 m. Image : `out/essaim/dir-jeu/betes-images/planche.jpg`.
- **Mottes à creuser** (`94680dd`, aspect refait en `57e2bad`, `shore/shore_mounds.gd`, `shore_places.gd`) : huit places, tirées de la graine et du relief, dont trois près de la sortie de l'eau ; tenir « agir » creuse, un tubercule sort. Règle en Rust, force en sol meuble (décision 93). Une nuit commencée avant les mottes se reprend sans elles. Image : `out/essaim/dir-jeu/mottes-images/finales/`.
- **La plante des mottes** : `godot/shore/shore_mound_plant.gdshader` (nervures, revers plus pâle, prise au vent du paysage), posé par `shore_mounds.gd` ; les racines du monde ouvert reprennent le même maillage (`world/open_life.gd`). Les couleurs viennent des sommets, `COLOR.a` est la souplesse au vent.

### T1.1 Les petites bêtes qui fuient (les allures deviennent visibles)

- Voit et fait : des **sauteurs** sur la berge (ils plongent, avec un rond dans l'eau) et des **filantes** dans l'herbe (les tiges bougent). Elles détalent quand le joueur entre dans son rayon de bruit `now["noise"]`, et restent quand il se baisse. On ne les attrape pas encore.
- Fichiers : `life/life.gd` (nœud unique), `life/critters.gd`, un shader ; câblage dans `shore_stage.gd`. Ronds : `land.trail.ripple`.
- Coût : 60 bêtes au plus, seules celles à moins de 25 m mises à jour ; 0,2 ms de scripts, 1 ou 2 appels.
- Fini quand : deux captures au même endroit, l'une au trot (berge vidée), l'autre baissé (bêtes à moins de 3 m) ; le parcours `--autoplay` passe.

### T1.2 La carcasse et ses charognards

- Voit et fait : une carcasse (côtes, chair, mouches grosses comme un ongle) et, au-dessus, des planeurs qui tournent, visibles à 80 m. L'omnivore la mange (anneau existant), le brouteur lit le refus existant. La chair diminue avec `picked()["carrion"]`.
- Une carcasse **chaque jour** ; le jour de l'événement 13, la Coureuse y est attirée comme aujourd'hui (règle inchangée).
- Fichiers : `life/carrion.gd` ; `shore_omens.carrion_places()` (retirer la condition sur l'événement).
- Coût : un maillage fixe, 7 planeurs ; négligeable.
- Fini quand : les planeurs se voient en capture depuis le départ ; 4 parts mangées font disparaître la chair.
- Attention : sans Trame (`trame` vide), la règle ignore la charogne ; la carcasse reste un décor.

### T1.3 Les nids

- Voit et fait : 4 nids à œufs dans les fourrés et sur les berges ; l'omnivore les vide, le brouteur est refusé. Une coquille vide remplace les œufs.
- Fichiers : nouveau `shore/shore_places.gd` (places candidates, semées, en décimètres) ; `shore_deal.pick_day` (clé `nests` de `set_places`) ; `game/trame_passage.apply` (paramètre `nests`) ; `life/nests.gd`.
- Coût : 4 maillages fixes.
- Fini quand : un nid se mange, se vide, reste vide après reprise (la règle le sauvegarde).

### T1.4 Creuser les tubercules

- Voit et fait : environ 8 mottes de terre soulevée coiffées d'une touffe. Tenir l'action : la terre gicle, un tubercule sort, gros repas (18 % de faim, 7 % de soif). Les griffes et la bouche règlent la durée.
- Fichiers : `shore_places.gd` (clé `mounds`, à plus de 3 m de l'eau, sinon la cible « creuser » prend la place de « boire ») ; `_begin_day` (`_place["mounds"]`, `_place["dig"] = able["dig"]`) ; `shore_hud.gd` (`ACTIONS` n'a que 4 entrées : **ajouter « Creuser », sinon la cible 4 déborde**) ; `_drive_player` (`target < 3` doit inclure 4) ; `_hear` (`ShoreSim.DUG`) ; `life/mounds.gd` (lit `dug()`).
- **Sauvegarde** : la règle refuse une sauvegarde dont le nombre de mottes diffère. Écrire `state["mounds"] = true` et ne passer de mottes à une nuit reprise que si la clé existe (même procédé que `deal`).
- Fini quand : une motte se creuse, ne se recreuse pas après reprise ; une sauvegarde d'avant se reprend.

### T1.5 Le troupeau se voit

- Voit et fait : tous les jours, 6 à 10 grandes silhouettes paissent au loin, sur l'autre berge. Le jour de l'événement 12, elles traversent à 15 à 30 m pendant que `herd_passing()` est vrai (90 à 210 s) : poussière, pas lourds, et la règle arrête déjà la chasse. On peut marcher près d'elles ; elles s'écartent.
- Fichiers : `life/herd.gd`, silhouette et shader de marche (`dir-creatures` ; robe par `FaunaSim.hide(graine)`), `shore_omens.gd`.
- Coût : 10 instances, 1 500 triangles au plus chacune, sans ombre au-delà de 40 m ; une ombre de contact simple.
- Fini quand : capture du passage et capture du lointain ; aucune silhouette ne flotte ni n'entre dans le relief.

### T1.6 Ciel et eau habités

- Voit et fait :
  - volées qui s'envolent de l'endroit où passe la Coureuse (un guet à apprendre) ou quand le joueur court vers elles ; en vol, on les traverse et elles se reforment ;
  - ombres de poissons et un saut de temps en temps ; en plongée, un banc qui s'ouvre devant soi ;
  - grandes libellules au-dessus de l'eau ; le jour d'éclosion (14), des nuées visibles.
- Fichiers : `life/flocks.gd` (`dir-jeu`) ; poissons et libellules dans `godot/landscape/` (`dir-monde`), à côté de `fauna.gdshader`.
- Coût : 3 volées de 15, 40 poissons, 30 libellules, tout au shader hormis les centres de groupe.
- Fini quand : captures au sol, en vol et sous l'eau.

### T1.7 Sons

Cri d'envol, plouf des sauteurs, mouches de la carcasse, terre creusée, pas du troupeau (`dir-son`). Passent par les plafonds de voix ; rien d'aigu (retour de Tom sur les pas).

## 4. Tranche 2 : règles nouvelles

`crates/core_sim/src/shore/`, DLL par `dir-technique`. Une spec (`/spec`) avant le code. Tout en entiers ; une entité ajoutée est sauvegardée et redite dans `state()`. Le client n'envoie que ce qu'il envoie déjà (place, allure, `acting`) sauf mention. Classées par plaisir rapporté au coût.

| Rang | Ajout | Règle en une phrase | Données | Commandes et événements | Coût |
|---|---|---|---|---|---|
| 1 | **Proies à l'affût** | Une petite bête fuit dès qu'elle entend le corps (`noise`) et se prend d'un coup de bouche si on l'approche avant. | 12 proies : place, état (paît, alertée, en fuite, mangée), retour après un délai | `acting` ; `Flushed`, `Caught` ; `prey` dans l'état | moyen |
| 2 | **Happer en vol** | Traverser une nuée en planant nourrit, au prix du souffle. | 5 nuées : place, hauteur, réserve ; réutilise `flying`, `altitude` | aucune commande ; `Snatched` ; `swarms` | petit après 1 |
| 3 | **Découvertes** | Approcher un lieu rare la première fois le grave dans la lignée et ouvre un cri ou une robe. | 3 lieux tirés par la Donne (dont un visible seulement du ciel, un sous l'eau) : place, trouvé | `Found { place }` | petit |
| 4 | **Rivaux de ta taille** | Une bête vient manger au même endroit et cède ou s'impose selon la masse et l'intimidation. | 1 ou 2 rivaux : place, but, humeur, réserve | commande nouvelle « menacer » ; `Contested`, `Yielded` | grand |
| 5 | **Un congénère** | Trouvé, nourri puis ramené au gîte avant la nuit, il ajoute un quatrième petit au choix. | 1 congénère : place, confiance | `acting` près de lui ; `Met`, `Joined` | grand |

- Rang 1 : ouvre aussi le régime de chasse reporté (décision 69) ; le brouteur les fait seulement fuir.
- Rang 4 : le rival décide par les mêmes commandes qu'un joueur (solo contre des bots).
- Les places et les mouvements de décision restent dans la règle ; Godot lisse l'affichage, comme pour la Coureuse.
- Les proies reprennent les maillages de T1.1 : le décor devient du jeu sans art neuf.

## 5. Lots de code

Un commit chacun. À chaque lot : journal sans `SCRIPT ERROR`, `SHADER ERROR`, `ERROR:`, parcours `bash scripts/tour.sh <dossier>` qui va au bout. `verify.sh` une fois en fin de tranche, une seule passe du `juge`.

| Lot | Contenu | Propriétaire | Dépend de |
|---|---|---|---|
| L1 | Socle `life/` et petites bêtes (T1.1) | `dir-jeu` | rien |
| L2 | Mottes et tubercules (T1.4), avec `shore_places.gd` | `dir-jeu` | rien |
| L3 | Carcasse et charognards (T1.2) | `dir-jeu` | L1 |
| L4 | Nids (T1.3) | `dir-jeu` | L2 |
| L5 | Silhouette du troupeau, puis passage (T1.5) | `dir-creatures`, puis `dir-jeu` | L1 |
| L6 | Volées (T1.6, ciel) | `dir-jeu` | L1 |
| L7 | Poissons, libellules, éclosion (T1.6, eau) | `dir-monde` | rien |
| L8 | Sons (T1.7) | `dir-son` | L1, L3, L5 |
| L9 | Mesure au calme, images par seconde avant et après | `dir-technique` | tous |
| L10 | Spec puis règle des proies (rang 1), DLL, affichage | `dir-jeu`, `dir-technique` | L1 |

`--autoplay` : le pilote ne connaît que les cibles 1 et 2. Il traverse le neuf sans s'y arrêter ; lui apprendre à creuser (cible 4) dans L2 pour que le chemin soit éprouvé.

## 6. Risques et points à valider par Tom

- Du décor qu'on ne peut pas attraper peut frustrer : les proies (rang 1) doivent suivre vite la tranche 1.
- Carcasse quotidienne, nids et tubercules rendent la faim bien plus facile : si la journée devient molle, retirer des plantes par la Donne, à l'essai.
- La volée qui part sous la Coureuse aide à la repérer : voulu, à retirer si le danger ne surprend plus.
- Des silhouettes simples à côté de corps détaillés peuvent jurer : le troupeau reste à plus de 15 m.
- La rive est limitée par la carte : toute couche qui dépasse son budget est allégée.
- À juger en jouant : y a-t-il assez à voir sans les règles de la tranche 2 ?
