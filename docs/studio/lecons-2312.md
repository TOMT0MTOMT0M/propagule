# Leçons de la nuit du 22 au 23 décembre

Pourquoi la charte, `CLAUDE.md`, `.claude/essaim.md` et les skills ont été réécrits le 23 décembre. À relire avant de changer une règle : chaque ligne vient d'un incident réel.

## Ce qui s'est passé

Une nuit à cinq directions et un producteur, sur deux chantiers : finir la passe d'optimisation, puis servir les retours de l'essai de Tom. Beaucoup de code écrit, peu de choses finies : à 2 h 40, la dernière version prouvée de bout en bout datait de 1 h 08, et dix lots attendaient sans preuve ni image.

## Les causes, et la règle qui en sort

| Ce qui a coûté | Constat | Règle nouvelle |
|---|---|---|
| **La preuve la plus chère pour tout** | Un parcours complet de dix minutes avant chaque commit, à quatre directions : trois parcours ensemble dépassaient quinze minutes et échouaient. | Échelle de preuve : le barreau le moins cher qui répond à la question. Parcours complet réservé à la ronde. |
| **Les files d'attente** | Un seul jeton de fenêtre 1080p tenu onze minutes ; quatre vérifications en file ; des agents en `sleep` répété pendant une demi-heure. Une ronde de 32 minutes dont la moitié d'attente. | Deux places, trois minutes de garde. Personne n'attend en boucle : au bout de cinq minutes on rend la main. Les lots ne lancent plus `verify-commit.sh` : une seule ronde continue vérifie HEAD. |
| **La preuve courte ne voit pas tout** | Un lot passait la vérification (vingt secondes de rive, de jour) et bloquait le jeu à l'aube. | Nuit, aube, portée, changement d'âge : prouvés par la ronde seule ; `figer-jouable.sh` refuse les plages de commits connues pour casser. |
| **Coder avant de mesurer** | Deux lots d'herbe écrits avant de savoir quelle passe coûtait : l'un a fait perdre 0,25 ms, l'autre n'a rien gagné. Le plus gros gain (1,4 ms, sol dessiné en dernier) est venu d'une revue en lecture seule puis d'une mesure par passe. | Mesurer par passe d'abord. Un lot sans gain mesuré est retiré. |
| **Des pièces livrées que rien n'appelle** | Cinq sons, vingt-sept petits objets, un format de recette, une faune tirée par graine : faits, prouvés « sans erreur », absents du jeu. | Fini veut dire branché dans le jeu. On ne commande pas une pièce sans son branchement. |
| **Le travail hors du dépôt** | Des agents travaillaient dans le dossier temporaire du système : 1 h 45 de travail à la merci d'un redémarrage. Un redémarrage a eu lieu à 1 h 55. | Un arbre et un dossier par agent sous `out/essaim/`, un correctif déposé à chaque étape. |
| **Des images qui ne disent pas d'où elles viennent** | Des paires prises en « ultra » annoncées en « élevé » ; c'est le `juge` qui l'a vu, dans les journaux. | Toute image porte point de vue, lieu, heure et réglage vidéo. Le juge le vérifie. |
| **Le juge supprimé par économie** | La règle « pas de juge séparé » a laissé passer des lots jugés par leur auteur ; quand le `juge` a été rappelé, il a trouvé de vrais défauts. | Le juge est séparé de l'auteur pour tout ce qui se voit, deux itérations au plus. |
| **Trop de consignes du producteur** | Des règles changées cinq fois dans la nuit, des messages en file lus une heure trop tard : une direction a attendu 1 h 40 un parcours qui n'était plus demandé. | Un plan écrit une fois ; trois consignes au plus par session et par direction, hors blocage. |
| **Des directions muettes** | « N'écris au producteur que pour un blocage » : le producteur découvrait le travail en fouillant le dépôt, avec retard. | Une ligne par lot commité, de forme fixe. |
| **Des directions qui codent** | Une direction qui écrit elle-même remplit son contexte et ne surveille plus rien. | Une direction dirige et délègue ; elle n'écrit que ce qui tient en quelques lignes. |
| **Des règles contradictoires** | Sept contradictions entre `CLAUDE.md`, la charte, les consignes des agents et les skills (modèles, images par seconde, juge, script de vérification, fenêtres, preuve, optimisation), accumulées par ajouts successifs. Chaque session vidée les relisait toutes. | Une seule version, réécrite d'un bloc. Une règle qui change se réécrit à sa place, elle ne s'ajoute pas en bas de page. |
| **La vérification lente** | `verify-commit.sh` : 7 à 10 minutes, dont 6 à 8 pour `verify.sh`, qui passe deux fois les tests de quatre crates en sommeil. | À alléger par `dir-technique` (premier lot de la session suivante). |
| **Personne n'entend** | Trente-cinq extraits sonores, aucun écouté. | Cinq minutes d'écoute de Tom avant de commander d'autres sons. |

## Ce qui a bien marché, à garder

- La revue en lecture seule du pipeline de rendu, avant d'écrire : les meilleures pistes de la nuit.
- Des variantes comparées en alternance dans une même fenêtre.
- Un seul agent avec une consigne complète et chiffrée, plutôt que plusieurs.
- Les planches de contact : dix objets jugés en une image.
- La section « Reprise à neuf » en tête de chaque tableau : une session vidée repart en deux minutes.
- La ronde : vérification, parcours, pose de la DLL et version jouable en une commande, qui refuse de figer un commit cassé.
- Le compte rendu en une ligne : le producteur a pu regarder et envoyer chaque image dans les minutes qui suivaient.

## Leçons des directions

Chaque tableau porte les siennes, dans sa section « Reprise à neuf » : `dir-son.md`, `dir-monde.md`, `dir-jeu.md`, `dir-creatures.md`, `dir-technique.md`.
