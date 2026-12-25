# 018 — Espèces du monde

**Demande :** Tom, 23/12/2026 (`docs/studio/session.md`, « Monde ouvert », point 3).
**Statut :** partie « corps » écrite par `dir-creatures` ; partie « règles » par `dir-jeu` (section 5). Rien n'est codé. Le monde lui-même (biomes, génération) est la spec de `dir-monde` ; le chargement par morceaux est l'ADR de `dir-technique`.

## 1. But

La planète est peuplée d'espèces au même stade que le joueur, bâties comme lui : on en croise de plus avancées, donc plus dangereuses, de moins avancées, et quelques-unes d'amicales. On les reconnaît de loin, et deux espèces ne se ressemblent pas.

**Jalon :** session « Monde ouvert », après le premier lot du monde.

## 2. Ce qui existe et se réutilise

| Brique | État | Ce qui manque |
|---|---|---|
| `fauna::species_body(traits, graine)` : une recette complète, même format que celle du joueur, 6 troncs × 7 avants, rejet des corps qui ne tiennent pas | testé, exposé par `FaunaSim`, **appelé seulement par un banc** | une mesure d'écart entre espèces ; un niveau d'évolution |
| `fauna::hide(graine)` : deux teintes, motif, relief, duvet | utilisé par les chasseurs de la rive | choisi sans connaître les voisines ni le biome |
| `eco_sim` : 40 espèces au plus, traits entiers, évolution, dix sites | testé, **relié à rien** | lien avec la partie ; ses sites deviennent des biomes |
| Pose en Rust, corps hors écran sautés, globes d'yeux selon la distance | en jeu | paliers de distance pour la peau et la cadence |
| Chasseurs de la rive (`shore_cast.gd`), trois genres | en jeu | ils deviennent des espèces comme les autres |

`SpeciesTraits` utilise déjà les échelles d'`eco_sim::Genome` (taille, vitesse, défense, rythme, chair, lumière) : le lien entre les deux ne demande pas de nouveau format.

## 3. Règles du corps

**Tirage**
1. Une espèce est une donnée pure : `(graine du monde, numéro d'espèce, traits, niveau)`. Recette et robe s'en déduisent en Rust, à l'identique à chaque fois. On sauvegarde ces entiers, jamais un maillage.
   **Sans exception** (Tom, 23/12) : aucune espèce écrite à la main, aucun catalogue, aucun préréglage qui revient d'une partie à l'autre, chasseurs de la rive compris. Dans une partie la faune est stable ; d'une partie à l'autre elle change. Ce qui est encore fixe est listé dans `docs/studio/dir-creatures.md`, « Fixé à la main, à retirer ».
2. Même système que le joueur : mêmes os, chairs, organes, capacités et statistiques déduites du corps. Aucun corps fait à la main, aucun bonus caché.

**Écart entre espèces**
3. Une distance entre deux espèces, en entiers, additionne : tronc, avant, nombre d'appuis, gréement, queue, silhouette (longueur, largeur, hauteur rapportées à la masse), teinte de fond, motif.
   **3 bis. Un plan de corps d'abord** (décision 129) : la graine tire une stature parmi treize, qui choisit ensemble tronc, cou, garde au sol, pattes et queue. Dans une faune de vingt : huit plans au moins, deux hautes, deux massives, deux bipèdes au moins ; quatre à pattes écartées et trois à huit pattes ou plus, au plus. Détail : [creatures-faune.md](../systemes/creatures-faune.md).
4. Dans un même biome, deux espèces ne partagent jamais à la fois le tronc et l'avant, et leurs teintes de fond sont à 40° au moins l'une de l'autre, ou de clarté nettement différente. Trop proche : on retire, 32 essais au plus, puis on change de numéro d'espèce.
5. La robe dépend du biome (règle 48 ; camouflage chez les proies et les chasseurs à l'affût) et du tempérament (couleurs franches chez les espèces toxiques ou en parade). Le rouge-orangé vif reste la marque du danger, le jaune d'or celle des objectifs.
6. Deux individus d'une espèce diffèrent un peu : échelle ± 8 %, clarté et saturation ± 10 %, décalage du motif, cicatrices. Rien qui oblige à refaire une peau.

**Niveau d'évolution**, de −2 à +2 autour de celui du joueur
7. « Plus avancée » se lit dans le corps, et ses chiffres en découlent :

| Niveau | Carrure et hauteur, face au joueur | Masse, conséquence | Organes | Armes et défense |
|---|---|---|---|---|
| −2 | à caler (lot E5) | à caler | un sens simple | aucune ; fuit ou se cache |
| −1 | carrure 25 à 60 %, hauteur 90 % au plus | × 0,2 à 0,6 | deux sens | une seule, faible |
| 0 | carrure 80 à 130 %, hauteur 70 à 130 % | × 0,7 à 1,8 | comme le joueur au même moment | comparable |
| +1 | carrure 180 % au moins ; hauteur 125 %, ou 100 % si la carrure passe 240 % | × 2,5 à 8 | un organe de plus (lueur, sac à air, antenne) | griffes ou cuirasse |
| +2 | à caler (lot E5) | à caler | deux de plus | griffes et cuirasse, ou venin annoncé par la couleur |

   **La taille se juge à l'œil** (décision 125) : la carrure est l'aire de la chair vue de profil, la hauteur celle du dos ou de la tête, sans voile, queue ni pointe. La masse en découle : à masse à peine plus forte, une bête compacte paraissait plus petite que le joueur.
8. Le niveau se devine à 15 m par la taille, les armes et la posture, sans texte.
9. Une espèce amicale se reconnaît aussi au corps : tête basse, armes absentes ou repliées, pas de couleur d'alerte. Le comportement est à `dir-jeu` (section 5).

**Adaptation au milieu** (Tom, 23/12 ; le côté règles est en 37 à 39)
47. **Le hasard choisit dans la plage que le milieu autorise, jamais en dehors.** L'identité (tronc, avant, port, motif) vient de la graine ; le milieu borne volume, longueurs, peau et robe. La même graine dans deux milieux donne deux parentes, pas deux copies. Le niveau garde ses bandes de masse (règle 7) : le climat joue à l'intérieur.
48. Les plages par biome, face à un corps de forêt tempérée :

| Biome | Corps | Extrémités (pattes, cou, queue, pédoncules) | Peau | Robe | Appuis |
|---|---|---|---|---|---|
| Banquise, glacier | massif, trapu, graisse épaisse | très courtes | duvet très dense, ou lisse sur graisse au bord de l'eau | ivoire, gris pâle, peu de motif | très larges |
| Toundra | massif | courtes | duvet dense | pâle, taches brunes | larges |
| Taïga | massif | courtes | duvet dense | gris et brun froids | larges |
| Forêt tempérée | moyen | moyennes | duvet moyen ou cuir | brun, vert sourd, taches | moyens |
| Forêt humide | petit à moyen | moyennes, griffues | nue, lisse ou écailles | sombre, motif contrasté | moyens |
| Prairie, steppe | moyen, élancé | longues | duvet ras | paille, brun, bandes | petits et durs |
| Maquis | petit à moyen | moyennes | cuir ou écailles | ocre gris, réseau | petits |
| Savane | élancé, ou très massif et nu | longues | nue ou duvet ras | sable, brun, bandes ou réseau | moyens |
| Désert | léger, sec | très longues et fines | nue ou écailles, jamais de duvet dense | sable, ocre pâle, peu de motif | larges et plats |
| Marais, mangrove | moyen, bas | moyennes | lisse, verrues | sombre, olive, marbrée | très larges ou palmés |
| Littoral | moyen, bas | courtes | lisse ou plaques | gris, ardoise, dessous clair | moyens, griffus |
| Terre volcanique | trapu | courtes | plaques, écailles | charbon, peu de motif | durs |

49. **Ce que dit la biologie, et ce qu'on en fait.** Plus grand au froid (Bergmann), extrémités plus courtes (Allen), plus sombre en milieu humide (Gloger) : la première tendance est faible mais réelle, surtout à l'intérieur d'une espèce ; la deuxième est discutée d'une espèce à l'autre ; les exceptions sont nombreuses ([revue de 2023](https://ecoevorxiv.org/repository/object/5119/download/10128), [Bergmann](https://en.wikipedia.org/wiki/Bergmann%27s_rule), [Allen](https://en.wikipedia.org/wiki/Allen%27s_rule) ; Gloger : pas de revue lue). Nous les forçons exprès, pour que le climat se lise sur le corps (décision 86).
50. Ce qui existe, ce qui manque :

| Besoin | Aujourd'hui | Manque |
|---|---|---|
| Masse, longueur des pattes | `SpeciesTraits.size` et `speed` | la borne du climat ; cou, queue et pédoncules aussi |
| Graisse | le rayon des segments ; l'éditeur a déjà une corpulence | un réglage dans le tirage ; la graisse n'est pas un tissu : elle pèse comme les viscères, et ne fait ni réserve ni flotteur |
| Fourrure | un oui ou non dans la robe (`Hide.down`), dessinée sur le dos et la nuque | densité, longueur, couverture du corps ; **aucun effet sur le froid** : c'est une image, pas une statistique (il en faut une pour la règle 39) |
| Appuis larges | type de pied, palmure (`VeilKind::Web`) | une largeur de pied : sur neige et sol mou, rien ne s'enfonce aujourd'hui |
| Robe | `fauna::hide`, cinq teintes, sans milieu | une palette par biome |
| Climat | `SpeciesTraits` ne connaît que la lumière | les trois entiers de la règle 37 et le biome, lus par `WorldMap::climate_at` (spec 017) |

**Corps de l'eau** (lot E9 ; le côté règles est en 40 à 46)
51. Ce que le corps doit savoir faire :

| Genre | Corps | Propulsion | Souffle |
|---|---|---|---|
| Nageuse de pleine eau | fuselée, trois à cinq fois plus longue que large, le plus gros vers le tiers avant | queue en lame, nageoires raides qui stabilisent | branchies |
| Nageuse de fond ou d'herbier | longue et souple, ou plate | nage ondulée, plus lente | branchies |
| Plongeuse | fuselée, graisse épaisse en eau froide | rames ou ailes sous l'eau | remonte respirer |
| Amphibie | tronc bas et fuselé, pattes courtes | pieds palmés, queue en lame | retient son souffle |

   Dessus sombre, dessous clair ; brun et vert en eau trouble, reflets froids en eau claire. Repères : [modes de nage](https://en.wikipedia.org/wiki/Fish_locomotion), [forme et propulsion](https://www.geol.umd.edu/~jmerck/geol431/lectures/d07swim.html). Les corps de la phase cellule n'y servent pas.
52. **Existe :** `Capabilities.swim` choisit le meilleur mode (rame, ondulation, queue en lame, ailes sous l'eau, jet) et rend vitesses, flottabilité et souffle ; les tissus ont palmures, nageoires et branchies ; la pose en Rust rame et ondule dans l'eau. **Manque :** un tirage de corps fuselé sans pattes (aujourd'hui, une espèce sans patte n'est qu'une exception à rames), la pose d'une nageuse permanente (virer, monter, rester sur place, en banc), le passage de la berge à l'eau, un palier d'affichage sous l'eau.

## 4. Combien en afficher, à 30 images/s au moins

Mesuré : tout le calcul d'un corps coûte environ 0,22 ms de processeur par image (banc de vol, 7 corps, 1,56 ms, `creatures-optimisations.md`). Faire pousser une peau à froid prend 3,5 à 20 s dans un fil (`creatures-construction.md`), et l'habillage fige encore l'image 37 à 306 ms. **Non mesuré :** le coût d'un corps de faune sur la carte et sa mémoire vidéo ; c'est le lot E1.

La limite n'est donc pas l'animation, mais la naissance d'une peau. D'où :

10. Une peau par espèce, partagée par tous ses individus, gardée sur le disque après la première fois.
11. Cibles à confirmer par E1, réglage « élevé », RTX 3060 Ti :

| Palier | Distance | Corps au plus | Rendu |
|---|---|---|---|
| Proche | 0 à 25 m | 10 | tout : pose à chaque image, yeux, duvet, chairs |
| Moyen | 25 à 70 m | 20 | peau allégée, pose une image sur deux ou trois, ni duvet ni chairs |
| Loin | 70 à 250 m | 60 | silhouette animée légère, instanciée |
| Au-delà | | | rien, sauf un grand troupeau ou un vol |

12. Espèces chargées en même temps : 8 (6 du biome, 2 de passage). Sur la planète : 56 (décision 127), quatre places gardées pour notre espèce et les rivales. `eco_sim` s'arrête encore à 40 : à relever quand il sera relié (E7d). En changeant de biome, les peaux nouvelles poussent à l'avance ; tant qu'une peau n'est pas prête, l'espèce n'apparaît pas.
13. Budget des corps de faune : 3 ms de processeur et 3 ms de carte par image. Aucune naissance ne fige l'image plus de 8 ms.
14. Un changement de palier ne se voit pas à la caméra de jeu.

## 5. Règles du jeu (`dir-jeu`)

Tout est en entiers, dans `core_sim` ; Godot affiche. Valeurs provisoires. Codé et testé, pas encore branché (E7.0) : le tirage et les réactions, voir [especes-du-monde.md](../systemes/especes-du-monde.md). Le reste n'est pas codé.

### Qui vit où

15. **La planète est une seule histoire.** Un seul `eco_sim::World` : 8 × 4 provinces de 8 064 m de côté sur la carte de la spec 017, l'est rejoint l'ouest, une province sans terre est vide. Température, lumière et eau de chaque province sortent de la carte du monde (`provinces()`, moyennes sur les terres seules) ; ce ne sont plus les dix sites qui décident.
16. À la nouvelle lignée, la graine de la partie fait vivre ce monde un nombre fixe de générations : d'une partie à l'autre, d'autres espèces ont survécu, ailleurs. Même graine, même faune. **Règle de Tom, sans exception (23/12) : rien n'est décidé à l'avance.** Aucune espèce, aucun niveau, aucun tempérament n'est écrit à la main pour un lieu ; une bête fixe ne sert que de preuve, demandée par un argument.
17. **Plancher par province de terre** (décision 24) : quatre espèces au moins, dont une qui broute, une petite proie, une qui chasse. **Deux suffisent, dont une à chasser**, sur la glace (moins de -5 °C de moyenne), sur une province qui a moins de 5 % de terre, et sur une île seule : une petite terre nourrit moins d'espèces. L'île en reçoit une troisième s'il reste des places. Un **carrefour**, pauvre ou glacé mais voisin de trois provinces trop différentes entre elles pour partager une espèce, en a quatre lui aussi : il en faut une à partager avec chacune. La province de naissance en a toujours quatre. S'il en manque, une espèce d'une province voisine est étendue ; sinon une espèce neuve est fondée, sous le plafond de 56.
18. Une espèce occupe une à quatre provinces qui se touchent, sans traverser la mer : sont voisines deux provinces où l'on va de l'une à l'autre à pied. Deux provinces voisines partagent une espèce au moins et diffèrent de deux au moins : on sent le voyage sans rupture. Une exception : deux voisines au climat trop différent ne partagent rien (la règle 38 l'emporte). Une île n'a pas de voisine, donc rien à partager. Si trop de terres sont séparées pour tenir le plancher sous 56 espèces, le tirage le signale.
19. **Pas de marche vide.** De jour, en marchant droit, un groupe vivant passe à portée de vue toutes les 60 s au plus, 120 s dans le désert et sur la glace.
20. `eco_sim` fait foi sur les nombres, la partie sur les individus. Ce qui est tué ou planté près du joueur est rendu à `eco_sim` à l'aube (`harvest`) ; il avance alors de 10 générations. Une espèce trop chassée se raréfie, puis disparaît de la province. Celle-ci garde son plancher.

### Niveau, face au joueur

21. Le joueur monte d'un cran toutes les trois couvées. À ce moment, chaque espèce tire son pas : rien (15 %), un cran (70 %), deux crans (15 %). L'écart est ensuite ramené entre −2 et +2. Certaines nous rattrapent, d'autres décrochent ; aucune ne recule parce que le joueur joue mal. Trois espèces de la province de naissance avancent toujours d'un cran, exactement comme nous : une plus faible, une plus forte (+1), une sociable. Le lieu de naissance garde donc toujours les trois. La plus forte y est chasseuse ou territoriale, jamais une bête qui fuit : c'est un danger. Une petite proie ne dépasse jamais −1, où qu'elle vive.
22. Une espèce ne change de corps qu'à l'aube, jamais sous les yeux du joueur, et deux espèces chargées au plus par aube (une peau est longue à pousser, section 4). Au moment où son corps est tiré, on fige et on sauvegarde avec l'espèce : l'écart, la masse et la menace du joueur ce jour-là, et l'essai de graine qui a donné un corps viable (sinon on passe au suivant, toujours dans le même ordre). Recharger une partie rend donc les mêmes bêtes, même après une couvée.
23. Au départ, par province : deux espèces en dessous, une ou deux égales, une au-dessus. **À moins de 1 km du lieu de naissance**, une seule espèce +1 et aucune +2 pendant les trois premiers jours. Cette espèce +1 y tient un groupe sur six au plus, aucun à moins de 200 m, et un au moins si la province en porte : on la croise, sans naître au milieu d'elle. Un groupe écarté cède sa place à une autre espèce, et au vide seulement si le sol est trop étroit pour elle (décision 135). Le danger grandit donc en s'éloignant.
24. L'écart décide des rencontres :

| Écart | Chasseuse | Territoriale | Si le joueur attaque |
|---|---|---|---|
| −2, −1 | ne s'en prend qu'aux petits du joueur | menace, puis cède | proie possible ; à −1 elle se défend |
| 0 | seulement de nuit, ou si le joueur est blessé | charge une fois, puis s'arrête | combat risqué, chacun peut rompre |
| +1 | chasse, abandonne à l'abri ou dans l'eau | charge jusqu'à sa limite | presque toujours perdant |
| +2 | chasse, l'eau ne l'arrête pas, l'abri si | charge et blesse | perdant |

25. La justice d'aujourd'hui vaut pour toutes : danger annoncé 1,5 s avant au moins, deux menaces pressantes au plus hors allure Rude (décision 44), toutes espèces confondues.

### Tempéraments

26. Quatre, tirés avec l'espèce et cohérents avec son régime :
   - **craintive** : fuit dès qu'elle entend (le rayon de bruit existe : 2 à 25 m) ;
   - **territoriale** : ignore de loin, menace à 15 m, charge à 6 m, ne poursuit pas au-delà de 40 m ;
   - **chasseuse** : la Coureuse, l'Affût et l'Aplomb deviennent trois façons de chasser, portées par les espèces de la province ;
   - **sociable** : curieuse, approche si l'on reste calme. Une espèce sur six environ, et toujours une à moins de 2 km du lieu de naissance.
27. **La confiance**, de −100 à 100, est tenue par espèce et sauvegardée. Elle ne monte que par des actes sur place, sans dialogue ni mini-jeu :

| Acte | Effet |
|---|---|
| Rester calme à moins de 12 m, une minute | + 4, une fois par jour et par groupe |
| Laisser à manger près d'eux (tubercule sorti, carcasse) | + 8 |
| Détourner ou faire fuir ce qui les chasse | + 15 |
| Courir dans le groupe | − 5 |
| En blesser un, en tuer un | − 20, − 40 |

28. Paliers. À 30, ils ne fuient plus et montrent sans le vouloir leurs points d'eau et leurs plantes. À 60, un à trois individus accompagnent le joueur jusqu'au crépuscule, guettent et s'alarment à deux fois sa portée. À 90, on dort chez eux : leur gîte compte comme un abri. Sous −30, une craintive fuit de plus loin et une territoriale charge plus tôt ; les voisines ne changent pas d'avis.
29. Un tempérament ne change pas, la confiance si. Une chasseuse peut finir par tolérer (plafond 30), jamais accompagner. Un compagnon n'obéit pas, ne se soigne pas par menu, peut mourir ou repartir.

### Ce que devient l'existant

30. **Choix du lieu sur le globe** : gardé (décision 14). On choisit où naître dans le monde unique ; les dix lieux sont dix berceaux. En cours de partie, le globe montre les provinces déjà parcourues. L'Anneau Muet se trouve à pied.
31. **Règles du lieu** (`SiteModifiers`) : dans les 600 m d'un berceau, celles du lieu ; ailleurs, celles du climat du point ; entre les deux, un mélange sur 400 m (spec 017, règles 15 et 16).
32. **Lignées rivales** : les trois de la cellule sortent de l'eau elles aussi. Chacune devient une espèce de niveau 0 au départ, à sa couleur, dans la province du berceau ou une voisine. Elles comptent dans les 56 et ne disparaissent pas avant le dixième jour.
33. **Notre espèce** est dans la même table, mais ne mute jamais seule : seuls la couvée et l'éditeur la changent. Les trois souches (décision 41) se plantent dans trois biomes différents, atteints à pied ; `eco_sim` les fait vivre ou décliner.
34. **Bilan** : l'écran de fin de cellule reste, avec le classement des trois rivales (décision 23). Ensuite, plus d'écran qui arrête la partie : à chaque couvée, une page courte dit où vivent notre espèce et les rivales, en part des provinces.
35. **Jour tiré** (spec 012) : l'année vaut pour la planète. L'événement du jour vaut pour la province où l'on s'est réveillé et s'éteint en en sortant ; le ciel appartient à `dir-monde`. Les places de nourriture se tirent par province et par jour. L'ordre des leçons des jours 1 à 3 suit le joueur, pas l'endroit. `DEAL_VERSION` monte.
36. **Sauvegarde** : graine, version, liste des prélèvements et des fondations par aube, niveau et confiance par espèce, compagnons. On rejoue l'histoire au chargement ; aucun individu ordinaire n'est écrit.

### Le climat façonne l'espèce

37. Le tirage d'une espèce part du climat de ses provinces : température, eau, lumière, altitude. Il **borne** ses traits, il ne les fixe pas ; la graine tire à l'intérieur. Les seuils se calent sur les moyennes par province des planètes générées, pour que chaque adaptation vive quelque part dans presque chaque partie, sans être partout : froid sous 8 °C, chaud au-dessus de 20 °C, sec sous 37 d'eau, humide au-dessus de 70, en altitude au-dessus de 7 (49 m de moyenne).

| Climat | Ce qui est borné |
|---|---|
| Froid | masse vers le haut de la fourchette de son niveau, graisse et fourrure fortes, extrémités courtes |
| Chaud | masse vers le bas, peu de graisse, poil ras ou peau nue, extrémités longues qui évacuent la chaleur |
| Sec | graisse en réserve, rythme lent, plus active au crépuscule et la nuit |
| Humide | peau nue ou poil court, rythme plus vif |
| En altitude | pattes courtes et fortes, poil dense, coffre large |

   Le niveau passe avant : une espèce +1 reste plus lourde que le joueur, même au chaud. Les règles donnent, en plus des six traits, trois entiers de 0 à 3 (graisse, fourrure, longueur des extrémités) et le climat du foyer ; `dir-creatures` en tire le corps et la robe.
38. **Une espèce ne quitte pas son climat.** Elle n'occupe que des provinces qu'elle supporte, et un compagnon s'arrête à la frontière de son aire : il hésite, appelle, puis rentre chez lui. Rien à gérer pour le joueur, aucune bête qui dépérit derrière lui. La confiance reste.
39. **Le joueur, lui, passe partout.** La chaleur du corps est le besoin qui existe déjà : hors de son climat, elle baisse (ou monte) plus vite, jamais plus de deux fois plus vite, et son corps (masse, graisse, poil) change ce rythme de 30 % au plus. Abri, eau, ombre, course et nuit restent les remèdes. Aucun biome n'est fermé, aucun ne tue sans l'avertissement habituel ; à la couvée, on peut choisir un petit mieux fait pour l'endroit.

### Les espèces de l'eau (lot E9, après la faune terrestre)

40. Trois milieux, lus sur la carte du monde : **eau douce** (rivières et lacs), **côte** (de la laisse de mer à 3 m de fond), **mer proche** (au-delà, jusqu'à 200 m du rivage ; plus loin, rien n'est peuplé). Une espèce d'eau vit dans un ou deux de ces milieux et suit la rivière ou la côte d'une province à l'autre, au lieu d'occuper des provinces entières. Le climat la borne aussi (règle 37), à l'exception du poil.
41. Elles comptent à part : 12 au plus sur la planète, en plus des 56 de terre, et 2 au plus parmi les 8 chargées. Plancher : une espèce par cours d'eau ou lac permanent, deux par province côtière. L'eau d'une partie n'est jamais vide.
42. **Trois façons de sortir de l'eau**, tirées avec l'espèce : jamais ; sur la berge, à 5 m de l'eau au plus, lente et vulnérable ; amphibie, à 60 m au plus, et compte alors dans les bêtes de la berge.
43. Mêmes quatre tempéraments, mêmes niveaux, même confiance, avec d'autres sens : dans l'eau, on est repéré à ses remous (nage calme 6 m, nage vive 20 m, immobile 2 m), pas à l'œil au-delà de 8 m, moins encore en eau trouble.
44. **Quand le joueur boit**, rien ne l'attaque dans les dix premières secondes au même endroit. Ensuite, une chasseuse d'eau de niveau 0 ou plus peut approcher ; elle s'annonce comme les autres (ride en V, 1,5 s au moins), et reculer de 3 m suffit. Jamais dans la province de naissance les trois premiers jours.
45. **Quand le joueur nage**, la chasseuse d'eau a l'avantage : une nage de plus de 30 m en eau profonde est un risque annoncé, jamais une surprise. La berge l'arrête, sauf l'amphibie, qui abandonne à 60 m. Une sociable d'eau accompagne la traversée et donne l'alerte.
46. Les deux menaces pressantes au plus (règle 25) comptent terre et eau ensemble. L'Affût d'aujourd'hui, qui tient les points d'eau, devient une façon de chasser de ces espèces.

### Ce qui manque à `eco_sim`

Son modèle 2 est une eau : colonnes, chute des restes, sel, acidité. Il faut un modèle 3 sur carte donnée : provinces et voisines fournies par l'appelant, un axe d'eau disponible (sec à humide) à la place du sel, les producteurs lus comme la végétation et jamais montrés comme des bêtes, le régime calculé selon ce qui est mangé (plante ou chair). Les tests de la spec 002 (matière conservée, empreinte, vingt graines sans extinction) restent exigés. Ordre de grandeur relevé le 23/12, machine chargée : 11 eaux × 2 graines × 3 000 générations en 5,5 s sur plusieurs fils. La planète a 32 zones au lieu de 24 : à remesurer, 2 s au plus derrière le rideau de chargement.

**Ce que le corps attend des règles :** pour chaque espèce, `SpeciesTraits`, un niveau de −2 à +2, un tempérament et un biome. **Ce qu'il rend :** la recette, la robe, les capacités, la distance entre deux espèces.

## 6. Lots, un critère visible chacun

| Lot | Contenu | Critère | Qui, après quoi |
|---|---|---|---|
| E1 | Mesurer 1, 5, 10 et 20 corps d'espèces différentes sur la rive : processeur, carte, mémoire vidéo | tableau de mesures ; chiffres de la section 4 confirmés ou corrigés | `dir-creatures`, au calme avec `dir-technique` |
| E2 | Vingt espèces par faune : distance entre espèces, niveaux −1 à +1, adaptation au milieu (règles 1 à 8, 37, 47 et 48) | deux planches de vingt espèces, deux graines : le `juge` n'en confond aucune ; une planche des mêmes graines dans quatre milieux, dont le bord de l'eau | `dir-creatures`, en cours, hors du jeu |
| E3 | Peau partagée et gardée sur le disque, naissance étalée (règles 10 et 13) | deuxième lancement : 8 espèces prêtes en moins de 5 s, aucune image au-delà de 33 ms | `dir-creatures`, après E1 |
| E4 | Une première espèce paisible sur la rive actuelle, 3 individus différents (règle 6) | on la voit vivre en jeu, sans attendre le monde ouvert | `dir-creatures` puis `dir-jeu`, après E3 |
| E4r | Une espèce paisible tirée vit dans le ruban (`--world=open`). Règles écrites et testées, [troupeaux.md](../systemes/troupeaux.md) ; pont et image à faire | une vue du sol avec un petit groupe qui broute et s'écarte à l'approche, borné par la pente et la mer | `dir-jeu`, sans attendre E4 |
| E5 | Niveaux −2 à +2 (règles 7 à 9) | planche : même espèce à cinq niveaux, classée dans l'ordre par le `juge` sans légende | `dir-creatures`, après E2 |
| E6 | Paliers de distance (règles 11 et 14) | 30 corps en vue à 30 images/s au moins | `dir-creatures`, après E1 |
| E7.0 | Règles seules, `core_sim::fauna` : tirage des espèces d'une carte de provinces (règles 16 à 18, 21, 23, 26, 37), réaction selon tempérament, écart et confiance (règles 24 à 29). Tirage provisoire, sans `eco_sim` : E7d remplacera la source, pas l'interface | un tableau, trois provinces et trois niveaux de joueur : qui vit là, de quel niveau, avec quel caractère | `dir-jeu`, tout de suite |
| E7a | Craintive et territoriale sur l'espèce d'E4 (règles 25 et 26) | s'approcher au galop, puis baissé : le groupe part, puis reste ; l'autre espèce menace, charge, s'arrête | `dir-jeu`, après E4 |
| E7b | Sociable et confiance (règles 27 à 29) | trois jours calmes près du groupe : un individu nous suit et donne l'alerte avant la chasseuse | `dir-jeu`, après E7a |
| E7c | Niveaux et rencontres (règles 21 à 24) | la même chasseuse nous évite à −1 et nous traque à +1 | `dir-jeu`, après E5 et E7a |
| E7d | `eco_sim` modèle 3 et table des espèces (règles 15 à 18, 36) | une carte 2D de la planète : qui vit où, deux graines, deux faunes | `dir-jeu`, après le lot 1 de la spec 017 |
| E7e | Nombres reliés à la partie (règles 19, 20) | chasser une espèce cinq jours : ses groupes se raréfient à l'écran | `dir-jeu`, après E4 et E7d |
| E7f | Berceaux, rivales, jour tiré, bilan (règles 30 à 35) | croiser une rivale à sa couleur, hors du berceau | `dir-jeu`, après E8 |
| E8 | Une faune par biome | traverser deux biomes : deux faunes distinctes | tous, après le premier lot du monde |
| E9 | Espèces de l'eau (règles 40 à 46, corps en 51 et 52) | d'abord une planche : trois nageuses et une amphibie, en nage ; puis en jeu : boire à une rivière habitée : une ride en V arrive, on recule, elle renonce ; une espèce sociable suit la nage d'une rive à l'autre | `dir-creatures` puis `dir-jeu`, après E8 et le lot 6 de la spec 017 |

E1 et E2 ne dépendent pas du monde ouvert et peuvent partir tout de suite.

**Touché :** `crates/creature_mesh` (`fauna.rs`), `crates/creature_core`, `godot/creature/`, `godot/locomotion/` (`dir-creatures`) ; `crates/core_sim`, `crates/eco_sim`, `godot/shore/` (`dir-jeu`) ; pont `FaunaSim` (`dir-technique`).

**Preuves :** barreau 0 pour les règles 1 à 5 et 7 (200 graines, aucune paire trop proche, même graine même faune), et pour les règles 15 à 18, 20 à 29 et 36 (`cargo test`, vingt graines ; reprise d'une sauvegarde : même empreinte) ; règle 19 par un marcheur automatique, 10 min dans trois biomes ; 4 pour les planches ; 5 sur la rive, 15 h et crépuscule, « élevé » ; 7 pour E1 et E6.

## 7. Hors périmètre

Dressage, élevage, langage, tribu ; reproduction entre espèces ; faune de la phase cellule ; haute mer et grands fonds ; multijoueur ; génération des biomes.

## 8. Choix provisoires, à valider par Tom en jeu

- Les effets du climat sur le corps sont exagérés exprès : on doit deviner le biome à la bête.
- 56 espèces sur la planète, 8 chargées à la fois, 10 corps complets autour du joueur.
- Le niveau des espèces se mesure par rapport au joueur, et une espèce +2 pèse au plus quatre fois son poids.
- Le danger se lit dans le corps, sans niveau affiché au-dessus de la bête.
- Une espèce dont la peau n'est pas prête n'apparaît pas, plutôt que d'apparaître à moitié.
- Quatre tempéraments ; la confiance se gagne par des actes et se perd vite. Pas de dressage.
- Un cran d'évolution toutes les trois couvées ; les espèces suivent à leur pas, jamais à plus de deux crans.
- Le danger grandit en s'éloignant du lieu de naissance.
- Les rivales de la cellule deviennent des espèces ; le bilan n'arrête plus la partie après la cellule.
