# Comment se pose un animal mort

Recherche du 26/12/2026 pour la [spec 034](../specs/034-corps-mort.md). Textes seulement, lus pour la plupart en résumé : aucune image gardée. Les angles viennent rarement des sources ; ceux marqués [E] sont estimés et se règlent sur image.

## Ce qui sépare la mort du sommeil

| | Endormi | Mort |
|---|---|---|
| Ruminant | couché sur le sternum, pattes repliées sous lui, tête portée ou posée ; ils y sont [presque limités](https://bioone.org/journals/journal-of-mammalogy/volume-100/issue-2/gyz044/Resting-postures-in-terrestrial-mammalian-herbivores/10.1093/jmammal/gyz044.full) | sur le flanc, pattes tendues hors du corps |
| Cheval, vache | parfois à plat sur le flanc, [tête et cou au sol](https://madbarn.com/horse-lying-down-too-much/) : le cas ambigu | même flanc ; ce qui tranche : pattes dépareillées, cou rejeté en arrière, gueule ouverte, rien ne respire |
| Muscles | un tonus reste | d'abord [tout est mou](https://www.ncbi.nlm.nih.gov/books/NBK539741/) : paupières lâches, [mâchoire qui tombe](https://www.bhu.ac.in/Content/Syllabus/Syllabus_300620200503073641.pdf) ; la raideur vient après, pattes [tendues comme des piquets](https://veterinaryhandbook.com.au/ContentSection.aspx?id=49) |
| Tortue | rentrée, ou un reste de tonus | pattes et cou [sortis et ballants](https://www.hepper.com/how-to-tell-if-a-tortoise-is-dead/) |
| Mygale | en mue, sur le dos, pattes étalées | [à l'endroit, pattes recroquevillées dessous](https://tomsbigspiders.com/2014/12/31/the-tarantula-death-curl/), presque jointes au milieu |

Règle tirée de là : **un dormeur se range, un mort s'étale** ; seul l'arthropode se referme.

## Par plan de corps

| Plan | Appuis | Pattes | Cou, tête, queue |
|---|---|---|---|
| Sabots, carnivore | épaule, côtes, hanche ; axe dos-ventre à 80-90° de la normale [E] | celles du dessous à plat ; celles du dessus retombent en travers, décalées de 10 à 25° [E] ; genou un peu plus ouvert que debout, pied dans l'axe de la jambe [E] | cou dans le prolongement du dos ou rejeté de 10 à 30° vers le dos [E] ; joue au sol ; queue molle |
| Oiseau | flanc ou dos | repliées ou tendues vers l'arrière, doigts [crispés après coup](https://bigbird.alibaba.com/question/how-to-tell-if-a-bird-is-dead) | corps [mou tout de suite](https://bigbird.alibaba.com/question/how-to-tell-if-a-bird-is-dead) ; ailes entrouvertes d'un tiers [E] ; le grand [cou renversé](https://en.wikipedia.org/wiki/Opisthotonic_death_pose) des fossiles est rare et discuté : on n'en garde qu'un peu |
| Lézard, tortue | ventre | étalées de côté, une arrière qui traîne [E] | cou allongé, menton au sol, tourné d'un côté [E] |
| Araignée, insecte | versé sur le côté, parfois un peu sur le dos [E] | refermées contre le ventre, genoux serrés, bouts joints : [plus de pression pour les tendre](https://www.mentalfloss.com/animals/invertebrates/why-spider-legs-curl-up-when-they-die), et des [fléchisseurs plus forts](https://www.livescience.com/33334-dead-bugs-lying-on-back.html) chez l'insecte | abdomen posé |
| Scolopendre | ventre et flanc, l'échine vrillée [E] : aucune source trouvée | repliées | antennes au sol |

Beaucoup d'insectes finissent sur le dos. On ne va pas jusque-là : les pattes resteraient en l'air (règle 4), et une mygale sur le dos est vivante.

## Poser un corps sans moteur physique

- [XPBD](https://matthias-research.github.io/pages/publications/XPBD.pdf) et [PositionBasedDynamics](https://github.com/InteractiveComputerGraphics/PositionBasedDynamics) (MIT) : points tenus par des contraintes, itérés. Rien n'y garantit la longueur d'un os ni une plage d'angle au dernier tour, et tout dépend du départ.
- Retenu : **de la racine au bout**. Le tronc se pose d'abord sur ses deux appuis de part et d'autre de son milieu (enveloppe convexe des hauteurs), puis chaque os tombe autour de son articulation jusqu'au sol, à un os déjà posé ou à sa butée. Longueurs et butées sont exactes par construction, et la même entrée rend la même pose.

Aucun code repris : rien à ajouter dans `THIRD_PARTY.md`.
