# 035 : le bestiaire

**Statut (26/12/2026) :** écrite par l'architecte pour `dir-jeu`. Lot B1 (la règle et le fichier, en Rust) écrit le 27/12 ; rien en jeu : le regard et l'écran (B3, B4) viennent au lot 2. Suite de la décision 172 de Tom. Règles 1, 7, 9 à 11, 14, 26, 32, 34 et 35 précisées le 27/12 après la relecture du lot B1. Tous les choix sont provisoires (section 10).

**Jalon :** monde ouvert en solo. **Préalable :** l'étape E7-1c de la [spec 018](018-especes-du-monde.md) (une partie garde ses espèces, règles 78 et 79). Elle n'est pas redécrite ici. Cette spec fixe seulement le contenu de la fiche que les deux partagent (section 4).

Dans tout le texte : **[C]** vérifié dans le code, **[K]** calculé, **[S]** supposé, à régler en jeu.

## 1. But

Chaque partie tire ses propres bêtes. Le bestiaire est la mémoire du joueur entre ses parties : toutes les bêtes qu'il a vraiment vues, avec leur corps, leur nom, leur pays et ce qu'il a compris d'elles.

Il se remplit en jouant. Il n'y a rien à cocher, aucun menu à remplir, aucune récompense chiffrée.

## 2. Ce que voit et fait le joueur

1. **Il marche, une bête paît au loin.** Rien ne se passe : une tache de quelques pixels n'est pas une rencontre.
2. **Il s'approche et la regarde deux secondes.** Une ligne pâle en bas de l'écran : « Nouvelle bête : la Vorinde. » Un son bref. Elle s'efface seule.
3. **Il reste, tapi.** La bête broute, le regarde, s'écarte. La fiche se complète sans rien dire à l'écran.
4. **Une chasseuse le surprend et le mord** avant qu'il l'ait vue. Elle est inscrite tout de suite. La ligne attend le calme.
5. **Il ouvre le bestiaire** (C, ou Select). La dernière bête rencontrée est là, grande, en 3D, vivante, qui tourne lentement. Dessous, son nom et trois ou quatre phrases courtes. S'il manque quelque chose, une seule phrase pâle le dit : « Tu ne l'as jamais vue manger. »
6. **En bas, la planche du voyage** : les silhouettes de toutes les bêtes de cette partie, à la même échelle, debout sur la même ligne de sol, la sienne parmi elles. Il passe de l'une à l'autre.
7. **Il meurt, commence une autre partie.** D'autres bêtes, un autre voyage. L'ancien reste dans le bestiaire, ouvrable depuis le menu principal.
8. **Plus tard, une espèce dérive ou s'éteint** (spec 018, E7-4 et E7-5). Sa fiche montre la forme d'avant et celle d'aujourd'hui, un trait vers sa fille, ou une barre courte au bout de sa branche : elle n'est plus.

## 3. Règles

### Rencontrer

1. **Rencontrer, c'est voir.** Une espèce entre au bestiaire quand le joueur a regardé une de ses bêtes **2 s cumulées dans une fenêtre de 10 s**, à une taille d'au moins **3 % de la hauteur de l'écran**, ou 6 % la nuit. [S]
   - 3 % font 32 px à 1080p. Une bête de 0,55 m fait 4 px à 130 m [C] ; elle passe donc le seuil vers 16 m, une bête de 3 m vers 90 m. [K]
   - Le regard se compte **par espèce**, avec sa plus grande bête visible. Plusieurs espèces comptent dans le même relevé : une géante déjà connue n'empêche pas une nouvelle d'entrer. Si deux entrent ensemble, l'écran les dit l'une après l'autre.
   - Les temps de deux bêtes de la même espèce s'ajoutent quand on les voit l'une après l'autre. Vues ensemble, elles ne comptent pas double.
   - Un relevé vaut une demi-seconde au plus : une image gelée n'est pas un regard.
2. **Une bête cachée ne compte pas** : hors du cadre, derrière le relief ou derrière un tronc. L'herbe et les buissons ne cachent rien pour cette règle : le jeu ne sait pas le calculer à bon prix. Limite acceptée.
3. **Entrée immédiate**, sans regard : elle frappe le joueur, elle le tue, il la tue, ou il touche son corps.
4. **« Bâtie » n'est pas « rencontrée ».** Le jeu bâtit un corps dès 300 m, souvent hors de vue [C]. La partie garde les espèces bâties (E7-1c) ; le bestiaire n'inscrit que les espèces vues.
5. Une bête morte vue d'aussi près est rencontrée. Une bête qui dort compterait comme une autre ; aucune ne dort encore dans le jeu [C].
6. **Qui calcule quoi.**
   - Godot seul sait : la taille à l'écran en millièmes, et si le relief ou un tronc la cache. Il l'envoie quatre fois par seconde pour les bêtes posées et dans le cadre, douze au plus. Il n'applique aucun seuil.
   - Rust sait déjà : la distance, la posture, l'espèce, le jour et l'heure. Il cumule, applique les seuils et décide. Tout en entiers (millièmes, millimètres, millisecondes).
   - Un regard ne change jamais le monde : le bestiaire n'entre pas dans l'empreinte de la simulation.

### Observer

7. **Quatre observations**, chacune acquise une fois pour toutes. Aucune barre, aucun pourcentage, aucun compteur. Ce que le joueur a vu d'une bête avant de la rencontrer au sens des règles 1 et 3 ne se perd pas : sa fiche le reçoit en s'ouvrant, au jour de la rencontre.

| Observation | Comment | Ce qu'elle ajoute à la fiche |
|---|---|---|
| Vue | règle 1 ou 3 | le corps, la robe, le nom, le paysage, le jour |
| Approchée | 3 s cumulées à 12 m ou moins, sans être cachée [S] | la taille et la masse face à la sienne, les faits de danger, la voix à réécouter |
| À table | vue brouter, boire ou manger une carcasse ; pour une chasseuse, vue chasser | le régime |
| Son humeur | vue fuir, menacer, charger ou venir voir le joueur | le tempérament |

8. Le troupeau pose aujourd'hui « broute » sur toute bête calme qui n'est pas chasseuse, et « guette » sur une chasseuse calme. [C] Seule la posture « chasse » vaut donc « à table » pour une chasseuse.
9. **Vue seulement morte** : corps, taille, masse et faits. Ni humeur, ni voix, ni « à table » ; la phrase dit « Tu ne l'as vue que morte. » Un aperçu d'une vivante, assez grande à l'écran, suffit alors à compléter la même fiche, sans attendre deux secondes ; il compte aussi s'il a précédé la carcasse.
10. **Éteinte** : la fiche reste entière. Elle dit le jour où l'espèce a disparu, seulement si cette partie le savait. Ce qui manque ne se complétera plus : la phrase pâle disparaît. **Revoir l'espèce vivante efface « disparue »** (le même monde rejoué) ; la partie qui la voit s'éteindre la remarquera à nouveau. Une carcasse ne l'efface pas.
11. **Mère jamais vue** : on montre un contour vide et « Fille d'une bête que tu n'as jamais vue. » On ne dit ni son nom ni sa forme. Le lien se complète seul si le joueur la rencontre. La mère se reconnaît comme toute espèce (règle 13) : numéro, graine demandée, climat, niveau, traits.

### Une fiche, un voyage

12. **Un voyage est un monde** : graine, lieu et corps de naissance. Rejouer le même monde rouvre le même voyage : les observations s'ajoutent, rien ne se retire, il n'y a pas de doublon.
13. **Dans un voyage, une espèce est ce que le tirage a demandé : numéro, graine demandée, climat, niveau, traits**, tous lus dans sa fiche (règle 25). Ni le numéro ni la graine ne suffisent, car la graine ne vient que de la partie et du numéro : si le tirage de la faune ou la planète change de version (la 8 arrive), l'espèce 12 devient une autre bête. [C] Les deux fiches coexistent alors, et c'est juste : le joueur a vu les deux.
14. **Au plus deux formes par fiche** : la première vue et la dernière vue. La dernière remplace la précédente quand une forme nouvelle est rencontrée au sens de la règle 1. Les formes du milieu se perdent. Revoir la première ne change rien : la dernière reste. **Une forme se compare par son corps** : l'empreinte de sa fiche sans son `SPECIES_VERSION`, calculée par le pont. La même bête écrite par une autre version du jeu n'est pas une forme nouvelle. On montre la dernière ; un geste montre la première.
15. **Le nom** est celui que le jeu donne à l'espèce (`fauna::name_of`, lot des noms). Il s'affiche dès l'entrée, il est écrit dans la fiche, et ne change plus même si la règle des noms change. Le joueur ne renomme pas.
16. **L'espèce du joueur n'a pas de fiche** : la Trame et la lignée la montrent déjà. Sa silhouette sert d'échelle. Les rivales à terre (E7-8) auront une fiche comme les autres. Les cellules et l'ancienne rive n'en ont pas.
17. **256 fiches par voyage au plus.** À une à quatre espèces nouvelles par heure (spec 018, règle 76), il faut plus de cinquante heures pour l'atteindre. [K] Plein, on n'efface rien et on n'inscrit plus ; l'écran le dit.
18. **Le bestiaire ne donne rien** : ni pouvoir, ni parure, ni pour cent. Il n'influence aucune règle.

## 4. La fiche : un seul format, en Rust

### Où elle vit

19. **La fiche d'espèce** (« à quoi elle ressemble ») vit dans `crates/creature_mesh/src/sheet.rs`, fichier neuf : une structure, une écriture, une lecture. **C'est elle qu'E7-1c écrit dans le bloc `species`, elle que le pays lira, elle que le bestiaire copie.** Personne d'autre n'écrit ces octets.
20. **L'entrée du bestiaire** (« ce que le joueur en a vu ») vit dans `crates/core_sim/src/bestiary.rs`. `core_sim` ne dépend pas de `creature_mesh` [C], et ne doit pas : elle garde la fiche comme des octets qu'elle ne lit pas.
21. Entiers à taille fixe, petit bout en premier, sans dépendance nouvelle, sur le modèle de `core_sim/src/wild/save.rs`. Les énumérations s'écrivent par un **code stable, jamais réemployé**, à côté de leur `name()`. Un code inconnu à la lecture prend une valeur sûre (cuir, taches), sans refuser la fiche. Un essai échoue si un bâti, une matière ou un trait n'a pas de code. La fiche finit par une **queue de champs numérotés** (numéro, longueur, valeur ; numéro inconnu ignoré et gardé), comme `wild/save.rs` : une robe qui gagne une touche vive ne demande pas de version 2.

### Contenu de la fiche d'espèce

| Champ | D'où il vient | Octets |
|---|---|---|
| Version de fiche (1) ; `SPECIES_VERSION` du jour | constantes | 4 |
| Numéro ; graine du corps ; **graine demandée** (le corps peut naître d'une graine suivante : 65 espèces sur 500) ; niveau | `Species`, tirage | 21 |
| Climat : milieu, graisse, fourrure, extrémités | `Species.climate` | 4 |
| Traits : taille, vitesse, défense, rythme, chair, lumière | `Species.traits` | 6 |
| Joueur de référence : masse, danger, sprint, hauteur, volume, gueule, vole | `Reference` | 33 |
| Matière | `Species.cover` | 1 |
| Robe : deux couleurs, dessin, ses trois réglages, graine, relief, duvet | `Species.hide` | 24 |
| Ventre | `Species.belly` | 3 |
| Grain : taille, profondeur, brillance, densité | `Species.grain` | 8 |
| Plan : stature, bâti, trait franc, tronc, avant, port, queue, voiles | `Species` | 8 |
| Masse : la vraie, jamais déduite de `traits.size` (un arthropode s'en écarte beaucoup) | `Species.mass_g` | 8 |
| Faits, quatre au plus : code, valeur, signe | `Species.facts` | 25 |
| Longueur, puis recette | `Species.recipe` | 2 + 947 typique, 2 488 au plus |

22. **Taille : 147 octets plus la recette, soit 1,1 Ko typique et 2,6 Ko au plus.** [K]
23. **Pourquoi le joueur de référence.** Les faits sont des pourcentages « face au joueur » [C]. Lus dans une autre partie sans lui, ils ne veulent rien dire.
24. **Ce qui n'est pas gardé** : pattes, os, dimensions, danger, qui se recalculent depuis la recette. Jamais de maillage, de texture, d'image, de scène ni de script. **Conséquence voulue** : la fiche fige l'animal, pas son dessin. Quand le jeu apprend à mieux faire les têtes ou les plis, une bête connue en profite : même animal, mieux dessiné.
25. **Quand la partie applique une fiche** (précision demandée à E7-1c) : seulement si la graine demandée, le climat, le niveau, **les traits demandés** et le joueur de référence de la fiche sont ceux que le tirage de cette partie demande pour ce numéro. Les traits sont nécessaires : la graine demandée ne vient que de la partie et du numéro, donc une autre planète ou une autre faune donnerait la même à une espèce d'un autre régime. Contrepartie : retoucher les tables de traits de `core_sim` redessine les espèces touchées ; changer la façon de bâtir les corps, non. Sinon la planète ou la faune a changé, et poser l'ancien corps sur une autre espèce serait faux : on tire le nouveau et sa fiche remplace l'autre dans la partie. Le voyage du bestiaire garde l'ancienne.
    **Le joueur de référence est figé** : la partie écrit sa `Reference` une fois, au début de la vie, en tête du bloc `species`, et s'en sert ensuite partout, y compris pour la masse qui entre dans les traits. Recalculée depuis la recette (`Reference::of`), elle bougerait dès qu'un lot touche une statistique, et plus aucune fiche ne correspondrait. Une partie sans bloc la calcule à sa première ouverture et l'écrit.

### Contenu de l'entrée du bestiaire

| Champ | Octets |
|---|---|
| Version d'entrée (1) | 2 |
| Identité (règle 13) : numéro, graine demandée, climat, niveau, traits. Elle double une part de la fiche, que `core_sim` ne lit pas | 23 |
| Nom | 1 + 12 au plus |
| Régime, tempérament, écart de niveau | 3 |
| Première rencontre : jour, heure, province, paysage | 8 |
| Première rencontre : date réelle, donnée par Godot, en jours | 4 |
| `PLANET_VERSION` et `FAUNA_VERSION` de ce jour-là : un même voyage peut réunir des bêtes de deux planètes (règle 13), et la province ne se lit qu'avec la sienne | 8 |
| Observations acquises (4 bits), vue vivante ou non | 1 |
| Jour de chaque observation | 16 |
| Hauteur et masse du joueur ce jour-là | 12 |
| Mère : son identité, vide si aucune | 23 |
| État : vivante ou éteinte, et le jour | 5 |
| Jour de la dernière forme, présente ou non | 5 |
| Une ou deux fiches d'espèce, avec leur empreinte et leur longueur | 1 ou 2 × (10 + 1,1 Ko) |

26. **Environ 130 octets, plus une ou deux fiches : 1,2 ou 2,3 Ko typiques.** [K]
27. En tête de voyage : version, clé du monde, graine, lieu, date de la dernière rencontre, et la **recette du joueur** la plus récente, pour sa silhouette. 2,6 Ko au plus. [K]

## 5. Garder

28. **Un fichier par voyage** : `user://bestiaire/<clé du monde>.sav`, par `SaveFile` (`godot/game/save_file.gd`), à l'âge `bestiary`. Écriture dans un fichier temporaire relu, copie `.bak`, somme de contrôle : tout existe déjà. [C] Le contenu du bloc a en plus la somme de l'écriture Rust.
29. **Pourquoi pas un seul fichier** : un fichier abîmé ne perd qu'un voyage, et on n'écrit que celui qu'on joue. **Pourquoi pas dans la partie** : la partie s'efface, le bestiaire non.
30. **Quand** : aux mêmes moments que la vie (toutes les 45 s, au départ, à la mort), et seulement si le voyage a changé. Une entrée nouvelle s'écrit au prochain de ces moments, pas dans l'image où elle naît.
31. **Partie et bestiaire ne se lisent jamais l'un l'autre.** Le bestiaire **copie** les octets de la fiche au moment de la rencontre. Le doublon est voulu : 1,1 Ko contre la certitude que perdre l'un n'abîme pas l'autre.
32. **Fichier abîmé** : on lit le `.bak` ; sinon le fichier est mis de côté en `.illisible`, les autres voyages s'ouvrent, une phrase le dit. Dans la partie en cours, le voyage repart vide et se remplit en revoyant les bêtes.
    **La garde contre l'écrasement vit dans `core_sim`** (`Bestiary`), pas chez l'appelant. Le voyage de la partie y est ouvert ou **scellé**. Écrit par un jeu plus récent, ou venu d'un autre monde, il est scellé : rien ne le change et l'écrire rend les octets reçus. Abîmé, il ne s'ouvre pas : l'appelant essaie le `.bak`, met le fichier de côté, puis seulement repart à vide.
33. **Partie effacée, morte ou recommencée** : le voyage reste. Le bestiaire ne propose pas d'effacer un voyage en v1.
34. **Taille totale** : quinze à trente espèces vues par partie [S] font 25 à 45 Ko ; cinquante parties, 1,5 à 2,5 Mo. Un voyage plein pèse 0,8 Mo en texte, 2 Mo au pire. [K] Le menu ne lit que les en-têtes (clé, graine, lieu, date, joueur, nombre de fiches) et la planche du voyage ouvert.
35. **Versions.** Chaque version de fiche et d'entrée se relit toujours. Une version plus récente que le jeu : fichier intact, voyage fermé, une phrase. **Sous une somme et un en-tête justes, un contenu impossible** (code ou bit inconnu, valeur hors bornes, doublon, octets en trop) vient aussi d'un jeu plus récent : même refus, jamais « abîmé ». **Lire puis écrire rend les octets reçus, au bit près**, sinon le voyage se refuse. La version d'entrée monte si une fiche change de forme, si un code s'ajoute, ou si la règle qui reconnaît une espèce (13) change. Une fiche d'espèce plus récente que le jeu ferme aussi le voyage : le pont le voit, `core_sim` non. **À partir de la livraison d'E7-1c, qui garde déjà des fiches dans les parties, tout format de recette encore gardé dans une fiche garde son lecteur** : le retrait des formats 1 et 2, prévu avec l'effacement, est permis avant cette date et plus après pour les formats suivants.
36. **Corps que le code ne sait plus afficher** : la recette se relit mais le corps est refusé, ou son format est illisible. La fiche s'ouvre quand même avec ses mots ; à la place de la bête, « Son corps ne se dessine plus. » Les octets restent intacts pour une version suivante. **On ne retire jamais un corps nouveau de la graine pour le remplacer.**
37. **Essais** : pilote, `--autoplay` et `--debug` n'écrivent jamais dans `user://bestiaire/`. Un paramètre donne un autre dossier aux preuves.
38. **Multijoueur**, en sommeil : le regard d'un joueur est à lui, donc le bestiaire serait tenu par sa machine à partir de ce que le serveur lui montre. Rien à coder. Aucune règle ne vit dans Godot, c'est la seule précaution.

## 6. L'écran

39. **Un écran à part, « Bestiaire »**, dans le style Membrane ([page du système](../systemes/ecran-style-membrane.md)). **Pas une couche de la Strate** (décision 33) : la Strate compte jusqu'à cent pour cent, or le nombre de bêtes n'a pas de fin. Le lien : un bouton dans la Strate, avec « 41 bêtes, 3 voyages », hors du pourcentage.
40. **Ouvrir.** Au menu principal, un bouton « Bestiaire » sous « Strate », visible dès qu'un voyage existe. En jeu, C ou Select, et une entrée du menu de pause. Le monde s'arrête. C et Select n'y servent à rien d'autre aujourd'hui [C] ; la Strate les prend sur le globe seulement.
41. **Ce qu'on voit d'abord** : la dernière bête rencontrée, aux deux tiers de l'écran. Elle respire et regarde ; elle fait un tour en 40 s environ, dans une lumière fixe, la même pour toutes. Le joueur la tourne ; elle reprend après 5 s.
42. **Peu de mots.** Le nom ; sous lui, le régime et le tempérament en une phrase ; le lieu et le jour ; deux faits au plus. Puis la phrase pâle de ce qui manque, une seule. Exemple :

> **La Vorinde**
> Elle broute.
> Prairie humide, jour 3.
> Deux fois ta masse. Plus lente que toi.
> *Tu ne connais pas encore son humeur.*

43. **La planche du voyage**, en bas : silhouettes pleines tirées de la recette, à la même échelle, sur une ligne de sol, le joueur parmi elles. Une bête plus petite que 12 px y est montrée à 12 px. Plus de vingt : la bande défile.
44. **Trier** : par rencontre (au départ), par paysage, par taille. Un seul bouton fait le tour des trois. Pas de recherche ni de filtre en v1.
45. **Parenté** : sur la fiche, au plus la mère à gauche et trois filles à droite, en silhouettes reliées par un trait. Une éteinte a une barre courte au bout de son trait. On va de l'une à l'autre comme sur la planche. Pas d'arbre entier en v1.

| Geste | Clavier, souris | Manette |
|---|---|---|
| Ouvrir en jeu, fermer | C ; Échap | Select ; B |
| Bête d'avant, d'après | flèches gauche et droite, clic sur la planche | LB, RB, ou croix |
| Voyage d'avant, d'après | flèches haut et bas | croix haut et bas |
| Tourner la bête | glisser | stick droit |
| Trier | T | Y |
| Réécouter sa voix, si approchée | E | X |
| Première forme, dernière forme | F | A |

46. **Le corps se fait attendre** : 3,5 à 20 s pour une peau neuve. [C] La silhouette s'affiche tout de suite, puis l'ébauche de peau que la Trame sait déjà demander (`draft`), puis la peau entière. Passer vite d'une bête à l'autre annule le calcul en cours. Les textes n'attendent jamais.
47. **Écran vide** : « Aucune bête encore. Regarde-en une de près : elle viendra ici. »
48. **La phrase d'entrée** : « Nouvelle bête : la Vorinde. », 4 s, au calme : jamais pendant une fuite, une morsure ou une autre phrase. Plusieurs entrées en attente font une seule phrase : « Trois nouvelles bêtes. » Rien d'autre ne s'affiche en jeu, pas même quand une observation est acquise.
49. Texte de 21 px au moins, tutoiement, ni rouge-orangé ni jaune (réservés au danger et à l'objectif). « Mouvement réduit » : la bête ne tourne pas seule.

### Références réelles

Aucune image ni mise en page d'un jeu n'a servi. Aucune page de `docs/references/` ne traite des carnets ; ces sources sont donc notées ici.

| Source | Ce qu'on en prend |
|---|---|
| [Méthode Grinnell, musée de zoologie de Berkeley](https://mvz.berkeley.edu/the-grinnell-method) | un journal et, par espèce, un compte rendu de ses conduites, reliés par la date et le lieu : le voyage et la fiche |
| [Guide de terrain de Peterson, Linda Hall Library](https://lindahall.org/experience/digital-exhibitions/drawn-from-nature/05-the-making-of-a-field-guide) | la bête comme on la verrait, les semblables côte à côte, l'image avant le texte : la planche |
| [Maria Sibylla Merian, musée d'histoire naturelle de Londres](https://www.nhm.ac.uk/discover/maria-sibylla-merian-metamorphosis-art-and-science.html) | plusieurs formes d'une même vie sur une planche, dessinées d'après le vivant : première et dernière forme |
| [Carnet « I think » de Darwin, Cambridge](https://darwinproject.ac.uk/darwin-s-species-notebooks-i-think) | la branche éteinte finit par une barre courte : la parenté |
| [Étiquettes de l'herbier d'Arizona](https://herbarium.arizona.edu/labels) | nom, lieu, une seule date, « bref mais exact » : les lignes de la fiche |
| [Règle des observateurs d'oiseaux, Bangor Daily News](https://www.bangordailynews.com/2014/01/03/outdoors/the-easiest-rule-in-birding-if-its-dead-it-doesnt-count/) | une bête morte n'y compte pas ; ici elle entre, mais la fiche le dit (règle 9) |

## 7. Hors périmètre

Effacer les anciennes créatures (accord de Tom à demander à part). Renommer, noter, photographier. Récompenses, succès Steam, pourcentage. Plantes, cellules, ancienne rive. Partager ou exporter une fiche. Poser une bête du bestiaire dans une partie. Arbre de parenté entier. Bestiaire à plusieurs. Mesure et allègement des images par seconde.

## 8. Lots

| Lot | Contenu et règles | Fichiers | Qui | Après quoi | Preuve la moins chère | Preuve en jeu |
|---|---|---|---|---|---|---|
| **E7-1c**, préalable | la fiche d'espèce (19, 21 à 25), puis son branchement dans la partie | décrits en spec 018 ; la fiche : `crates/creature_mesh/src/sheet.rs` et une ligne de `lib.rs` | `dir-jeu`, codes avec `dir-creatures` | **la fiche en Rust : tout de suite** ; le branchement : les collisions | celle de la spec 018, plus : 500 fiches écrites et relues à l'identique, taille imprimée, code inconnu lu sans refus | celle de la spec 018 |
| **B1** | Règle et voyage en Rust (1 à 17, 20, 26, 27, 35) | `crates/core_sim/src/bestiary.rs`, `bestiary/save.rs`, `tests/bestiary.rs` (neufs), une ligne de `lib.rs` | `sim-dev` | rien : **tout de suite** (la fiche y est une suite d'octets) | `cargo test -p core_sim` : 1,9 s n'inscrit pas, 2 s inscrit ; cachée, trop petite, fenêtre dépassée : rien ; une géante connue n'arrête pas une nouvelle ; frappe : tout de suite ; même monde deux fois : une fiche ; tronqué, retourné : refus propre ; plus récent, autre monde : scellé, rendu intact ; un voyage de version 1 en octets figés ; 257e fiche refusée | aucune : ne se livre pas seul |
| **B2** | La bête en 3D depuis une fiche, silhouette depuis la recette (36, 41, 43, 46) | `godot/creature/sheet_stage.gd`, `godot/creature/outline.gd`, `crates/creature_mesh/src/outline.rs` (neufs) | `dir-creatures` | rien pour commencer : **tout de suite**, avec le dictionnaire d'aujourd'hui ; puis la fiche | essai Rust du contour ; planche de huit espèces, silhouette contre bête | aucune : passe par B4 |
| **B3** | Le regard, la phrase, le fichier (2, 3, 6, 28 à 32, 37, 48) | `crates/godot_bridge/src/bestiary.rs`, `godot/world/open_bestiary.gd` (neufs) ; quelques lignes d'`open_world.gd` par `dir-technique` | `godot-dev` | B1, collisions, E7-1c, lot des noms | `headless-check` : pilote face à une bête, un voyage dans le dossier d'essai ; relu, identique | marcher vers une bête, voir la phrase, quitter, revenir : elle n'est pas redite |
| **B4** | L'écran au menu (39, 41 à 44, 46, 47, 49) | `godot/ui/bestiary/screen.gd`, `card.gd`, `plate.gd` (neufs) ; `main_menu.gd`, `game.gd` | `hud-dev` | B1, B2 ; un voyage fabriqué suffit, B3 non requis | captures : vide, une bête, trente bêtes, corps refusé ; clavier et manette simulés | parcourir deux voyages réels |
| **B5** | L'ouvrir en jeu ; le lien dans la Strate ; la voix (39, 40) | `open_bestiary.gd`, le menu de pause, `godot/ui/strate/screen.gd` | `hud-dev` | B3, B4, menu de pause commité | parcours : ouvrir, fermer, le monde reprend au même instant | ouvrir à dix pas d'une bête qu'on vient de voir |
| **B6** | Formes, parenté, éteintes (10, 11, 14, 45) | `bestiary.rs`, `card.gd`, pont | `sim-dev`, `hud-dev` | E7-4, E7-5 | essai Rust : dérive, fille sans mère, mère vue ensuite | une espèce vue au jour 1 et au jour 60 |

« Vue morte » (règle 9) s'allume en jeu avec E7-3a ; la règle est écrite et essayée dès B1.

**Ordre conseillé** : la fiche en Rust, B1 et B2 de front ; puis le branchement d'E7-1c ; B4 ; B3 ; B5. B6 plus tard. Chaque lot tient en une journée au plus. [S] B4 est le plus serré : s'il déborde, la planche se livre après la fiche.

**Relectures** : fiche, B1 et B3 touchent une sauvegarde, donc trois `reviewer` de front. B2 et B4 se voient : `juge` sur capture.

## 9. Fini quand

- Deux parties différentes ont chacune leur voyage, et les deux s'ouvrent au menu.
- Une bête aperçue au loin n'y est pas ; une bête regardée deux secondes y est ; une bête qui a mordu y est.
- Le générateur changé exprès, la fiche montre la même bête, image contre image.
- Une partie effacée ne retire rien. Un voyage abîmé n'empêche pas les autres de s'ouvrir.
- Tout l'écran se parcourt à la manette seule.
- `docs/systemes/bestiaire.md` existe et dit les réglages et les limites.

## 10. Choix provisoires

| Choix | Écarté | Pourquoi | Ce qui le ferait réviser |
|---|---|---|---|
| Entrer par le regard, 2 s et 3 % de l'écran | la distance seule ; le corps bâti | de loin une grande bête se voit mieux qu'une petite ; bâti ne veut pas dire vu | Tom rate une bête qu'il a vue, ou en trouve une qu'il ne connaît pas |
| Quatre observations muettes | barres, niveaux, photos | une corvée remplacerait le regard | la fiche paraît vide, ou personne n'y revient |
| Le nom dès l'entrée | le nom à la mort seulement (lot des noms) | on collectionne ce qu'on peut nommer | le nom paraît tomber du ciel |
| Un fichier par voyage | un seul fichier ; dans la partie | une panne ne perd qu'un voyage | des centaines de parties ralentissent le menu |
| Une copie de la fiche | un renvoi vers la partie | la partie s'efface | jamais, sauf taille |
| Écran à part, relié à la Strate | une sixième couche | le pourcentage n'aurait plus de sens | Tom veut un seul écran |
| Deux formes au plus | toutes | la taille reste bornée | la dérive devient un plaisir à feuilleter |
| Le joueur sans fiche | une fiche pour lui | il a la Trame | Tom veut voir ses anciennes espèces côte à côte |

## 11. Questions ouvertes

1. **Les noms des filles.** Le lot des noms s'arrête à 56 espèces ; E7-5 en crée d'autres. À étendre avant B6 sans changer les 56 premiers.
2. **Les phrases des faits** (« deux fois ta masse ») dites dans une autre partie : on garde « ta », car c'était son corps ce jour-là. À entendre à la lecture.
3. **La silhouette d'un corps à voiles** : tranchée sur image le 27/12, avec les voiles, ailes levées. Les os seuls font un éventail de baguettes.
4. **Mémoire vidéo** d'une seconde scène ouverte par-dessus le monde arrêté : inconnue. À regarder en B5, à mesurer avec le reste de l'optimisation.
