# 018 — Espèces du monde

**Demande :** Tom, 23/12/2026 (`docs/studio/session.md`, « Monde ouvert », point 3).
**Statut (26/12/2026) :** partie « corps » écrite par `dir-creatures` ; partie « règles » par `dir-jeu` (section 5). En jeu dans le monde ouvert : tirage des espèces, semis des troupeaux, réactions au joueur. Pas en jeu : nombres qui changent, morts, chasse entre espèces, mutation ; c'est la section 5 bis (décision 168). État détaillé, avec les fichiers : [especes-du-monde.md](../systemes/especes-du-monde.md). Le monde lui-même (biomes, génération) est la spec de `dir-monde` ; le chargement par morceaux est l'ADR de `dir-technique`.

## 1. But

La planète est peuplée d'espèces au même stade que le joueur, bâties comme lui : on en croise de plus avancées, donc plus dangereuses, de moins avancées, et quelques-unes d'amicales. On les reconnaît de loin, et deux espèces ne se ressemblent pas.

**Jalon :** session « Monde ouvert », après le premier lot du monde.

## 2. Ce qui existe et se réutilise

| Brique | État | Ce qui manque |
|---|---|---|
| `fauna::species_body(traits, graine)` : une recette complète, même format que celle du joueur, 6 troncs × 7 avants, rejet des corps qui ne tiennent pas | testé ; en jeu, remplacé par `species::species_from(graine, traits, climat, niveau, joueur)`, qui a l'écart entre espèces et trois niveaux | les niveaux −2 et +2 (E5) ; une fille qui garde le plan de sa mère (`species_kin`, règle 74) |
| `fauna::hide(graine)` : deux teintes, motif, relief, duvet | utilisé par les chasseurs de la rive | choisi sans connaître les voisines ni le biome |
| `eco_sim` : 40 espèces au plus, traits entiers, évolution, dix sites | testé, **relié à rien** : aucune crate n'en dépend | un mode « terre » sur les 32 provinces, et le lien avec la partie (section 5 bis). Ses dix sites ne servent pas au monde ouvert |
| Pose en Rust, corps hors écran sautés, globes d'yeux selon la distance | en jeu | paliers de distance pour la peau et la cadence |
| Chasseurs de la rive (`shore_cast.gd`), trois genres | en jeu | ils deviennent des espèces comme les autres |

`SpeciesTraits` utilise déjà les échelles d'`eco_sim::Genome` (taille, vitesse, défense, rythme, chair, lumière) : le lien entre les deux ne demande pas de nouveau format.

## 3. Règles du corps

**Tirage**
1. Une espèce est une donnée pure : `(graine du monde, numéro d'espèce, traits, niveau)`. Recette et robe s'en déduisent en Rust, à l'identique à chaque fois. On sauvegarde ces entiers, jamais un maillage ; et la fiche des espèces déjà bâties (règle 78).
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

12. Espèces chargées en même temps : 8 (6 du biome, 2 de passage). Sur la planète : 56 (décision 127), quatre places gardées pour notre espèce et les rivales. `eco_sim` s'arrête à 40 par défaut : son mode terre en admet 64 (règle 53). En changeant de biome, les peaux nouvelles poussent à l'avance ; tant qu'une peau n'est pas prête, l'espèce n'apparaît pas.
13. Budget des corps de faune : 3 ms de processeur et 3 ms de carte par image. Aucune naissance ne fige l'image plus de 8 ms.
14. Un changement de palier ne se voit pas à la caméra de jeu.

## 5. Règles du jeu (`dir-jeu`)

Tout est en entiers, dans `core_sim` ; Godot affiche. Valeurs provisoires. En jeu : le tirage (règles 17, 18, 23, 26, 37), le semis (19, 23) et les réactions (24 à 26). Le reste ne l'est pas : voir [especes-du-monde.md](../systemes/especes-du-monde.md). Les règles 16, 20, 22 et 36 sont corrigées par la section 5 bis, là où c'est dit.

### Qui vit où

15. **La planète est une seule histoire.** Un seul `eco_sim::World` : 8 × 4 provinces de 8 064 m de côté sur la carte de la spec 017, l'est rejoint l'ouest, une province sans terre est vide. Température, lumière et eau de chaque province sortent de la carte du monde (`provinces()`, moyennes sur les terres seules) ; ce ne sont plus les dix sites qui décident.
16. À la nouvelle lignée, la graine de la partie tire la faune (`Fauna::draw`) ; `eco_sim` part d'elle et la fait vivre (règle 53). Remplacé le 26/12 : on disait que la faune sortait d'un nombre fixe de générations. Le tirage tient déjà ses garanties sur 300 parties ; une sélection aveugle les casserait. D'une partie à l'autre, d'autres espèces, ailleurs. Même graine, même faune. **Règle de Tom, sans exception (23/12) : rien n'est décidé à l'avance.** Aucune espèce, aucun niveau, aucun tempérament n'est écrit à la main pour un lieu ; une bête fixe ne sert que de preuve, demandée par un argument.
17. **Plancher par province de terre** (décision 24) : quatre espèces au moins, dont une qui broute, une petite proie, une qui chasse. **Deux suffisent, dont une à chasser**, sur la glace (moins de -5 °C de moyenne), sur une province qui a moins de 5 % de terre, et sur une île seule : une petite terre nourrit moins d'espèces. L'île en reçoit une troisième s'il reste des places. Un **carrefour**, pauvre ou glacé mais voisin de trois provinces trop différentes entre elles pour partager une espèce, en a quatre lui aussi : il en faut une à partager avec chacune. La province de naissance en a toujours quatre. S'il en manque, une espèce d'une province voisine est étendue ; sinon une espèce neuve est fondée, sous le plafond de 56.
18. Une espèce occupe une à quatre provinces qui se touchent, sans traverser la mer : sont voisines deux provinces où l'on va de l'une à l'autre à pied. Deux provinces voisines partagent une espèce au moins et diffèrent de deux au moins : on sent le voyage sans rupture. Une exception : deux voisines au climat trop différent ne partagent rien (la règle 38 l'emporte). Une île n'a pas de voisine, donc rien à partager. Si trop de terres sont séparées pour tenir le plancher sous 56 espèces, le tirage le signale.
19. **Pas de marche vide.** De jour, en marchant droit, un groupe vivant passe à portée de vue toutes les 60 s au plus, 120 s dans le désert et sur la glace.
20. `eco_sim` fait foi sur les nombres, la partie sur les individus. Ce qui est tué ou planté près du joueur est rendu à `eco_sim` à l'aube (`harvest`) ; il avance alors de 10 générations. Une espèce trop chassée se raréfie, puis disparaît de la province. Celle-ci garde son plancher. Comment : règles 55 à 70.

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
   - **territoriale** : ignore de loin, menace à 15 m, charge à 6 m, ne poursuit pas au-delà de 40 m, à toutes les allures de jeu ;
   - **chasseuse** : la Coureuse, l'Affût et l'Aplomb deviennent trois façons de chasser, portées par les espèces de la province. Elle entend comme les autres, et elle voit : 40 m de jour, 17,5 m en pleine nuit, moitié moins si le corps est tapi (20 m et 8,75 m). La nuit garde le rapport de la décision 87 (7 m pour 16). Une fois lancée, elle ne perd plus sa proie des yeux, et la suit sur 40 m au plus (27 m en Calme, 60 m en Rude) ; pendant l'annonce, si : se tapir assez loin la fait renoncer. Pas encore ici : herbe haute, couvert, brume. Le relief non plus ne cache pas : elle voit à travers une colline. À coder avec le pont de la spec 026 (T4) : quelques hauteurs lues entre les deux corps, au seul moment où elle va s'annoncer ;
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
36. **Sauvegarde** : l'état du pays à la dernière aube, les morts du jour, niveau et confiance par espèce, compagnons ; détail en règles 77 à 80. Aucun individu ordinaire n'est écrit. Remplacé le 26/12 : on voulait garder la liste des actes et rejouer l'histoire. Rejouer attache chaque vieille partie à toutes les versions du modèle, et s'allonge à chaque jour joué.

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

**Ce que le corps attend des règles :** pour chaque espèce, `SpeciesTraits`, un niveau de −2 à +2, un tempérament et un biome. **Ce qu'il rend :** la recette, la robe, les capacités, la distance entre deux espèces.

## 5 bis. Branchement d'`eco_sim` (décision 168)

Au 27/12/2026, le mode terre (E7-1a) est écrit, relu trois fois et en correction ; rien n'est branché au jeu. Tous les nombres sont à régler ; aucun n'est mesuré, sauf mention.

### Qui tient quoi

53. **Le pays** est l'état des populations. Il vit en Rust, dans `core_sim`, tenu par le serveur local (`HerdSim` côté pont). Godot n'en lit que des résultats. `core_sim` dépend d'`eco_sim`, jamais l'inverse. `eco_sim` reçoit un **mode terre** (`land.rs`) à côté de son eau, qui ne change pas :
   - 32 zones, les provinces ; voisines et climat donnés par l'appelant ; l'est rejoint l'ouest ; on ne passe que par la terre (`by_land`) ;
   - l'axe du sel devient l'eau disponible ; acidité neutre, air plein, ni poison, ni courant, ni rayonnement, ni chute des restes ;
   - la végétation est un stock par province, nourri par la lumière et l'eau ; ce n'est pas une espèce, elle n'est jamais montrée ;
   - régimes : l'herbe se broute, la chair se chasse, les restes vont aux charognardes ;
   - une chasseuse prend au mieux une proie à peu près de sa masse. Le rapport de l'eau (onze fois plus lourde) ne vaut pas à terre ;
   - taille jusqu'à 48, comme `fauna` ; 64 espèces au plus : un tirage en rend 52 d'ordinaire (56 moins les quatre places gardées), 56 au pire.
54. **Quel génome fait foi.** `Fauna::draw` fonde : le numéro d'espèce est le même des deux côtés, les six traits passent tels quels (mêmes échelles, vérifié dans le code), la part de chair devient chasse ou charogne selon le régime. Ensuite, nombres et traits du pays font foi. Régime, tempérament, heures, niveau et milieu restent ceux du tirage.

### Le temps

55. Le pays avance **à l'aube**, de 10 générations par jour de jeu. Dormir compte, puisque le jour passe. Le temps hors du jeu ne compte pas. Une partie neuve fait tourner le pays derrière le rideau jusqu'à l'équilibre : 1 280 générations, mesuré le 26/12 (à 200, les espèces lentes dérivent encore). À l'ouverture, chaque population reçoit une « adresse à se nourrir » qui équilibre sa province ; ensuite rien n'est tenu, sauf le refuge de la règle 61. Le nombre moyen de chaque espèce, sur un cycle entier de sa province (règle 56), est sa **norme**. **Une génération n'est jamais plus lente que celle d'une faune faite pour un joueur de 18 kg** : un corps lourd vit plus lentement, la faune est taillée sur le joueur, et sans ce plancher le pays ne bougeait presque plus à partir de 50 kg (mesuré le 27/12). C'est une convention de temps de jeu, pas de la biologie. Une population dont la norme est **sous une bête entière** n'existe pas : elle est partie dès l'ouverture, et n'y revient jamais. Exception, pour que le plancher de la règle 61 tienne : la dernière espèce que la province ait pour un besoin, ou une compagne de la naissance (`kept`), reste, avec une bête.
56. **Années grasses et maigres.** L'apport d'herbe de chaque province va de 60 à 140 % de sa moyenne, sur un tour de 8 à 16 jours, **en plateaux** : quelques bonnes années, puis quelques maigres (en dents de scie, trop peu de provinces changent assez pour que cela se voie). La durée et la force (30 à 40 %) de chaque tour sont tirées à neuf d'après la graine, la province et le numéro du tour : un cycle fixe viderait toujours les mêmes prés, au même rythme. Pendant l'ouverture, les tours restent réguliers, pour que la norme soit juste. Sans cela un pays à l'équilibre ne bouge plus, et rien ne se verrait. Le décor ne change pas : les saisons restent hors périmètre (spec 017).

### Du nombre aux troupeaux

57. **L'indice** d'une espèce dans une province est son nombre rapporté à sa norme, en millièmes, de 0 à 3 000. À 1 000 partout, le semis est celui d'aujourd'hui, au groupe près.
58. Chaque carré a un seuil fixe, tiré de la graine, de 0 à 999.
   - On compare au seuil l'indice à l'écart doublé : `1000 + 2 × (indice − 1000)`, borné à 0 et 3 000. Sans ce doublement, une vingtaine de groupes sur 180 changent à 1 km en cinq jours, trop peu pour le voir (calculé, pas mesuré) ; à 1 000, rien ne change.
   - Sous le seuil : l'espèce quitte ce carré. Elle y revient quand l'indice remonte. Les autres carrés ne bougent pas.
   - Un carré quitté va à une espèce de la province dont l'indice passe 1 000, tirée selon la part de son régime dans la faune et son surplus, avec une part « reste vide » : sinon, quand l'herbe manque, les chasseuses, en retard sur leurs proies, prendraient tous les carrés vides.
   - La taille d'un groupe suit l'indice, dans les bornes de son régime, 8 bêtes au plus.
59. **Le monde ne se vide pas.** Un carré sur deux, en damier, n'est jamais quitté : au pire son groupe tombe au minimum de son régime. La règle 19 tient donc. Au désert et sur la glace, où le damier est déjà à moitié vide, aucun carré n'est quitté. Une espèce **partie** de la province (règle 61) ne garde rien, damier compris : ses carrés vont à une autre espèce de la province. Une espèce étrangère à la province (près d'une frontière, règle 23, menu de debug) compte pour 1 000.
60. **Rien ne change sous les yeux.** Un groupe éveillé garde son carré, son espèce et son nombre jusqu'à ce qu'il s'endorme. Les carrés endormis se resèment à l'aube ; un carré éveillé est marqué, et se resème quand il s'endort. Le premier kilomètre suit la règle 23 : rien n'y change avant le quatrième jour.
61. **Bornes.** Un régime exigé par la règle 17 ne tombe jamais sous 50 dans une province : quelques bêtes y trouvent refuge. Une espèce que rien n'exige, tenue sous 20 pendant trois aubes, quitte la province ; elle peut y revenir d'une voisine que la règle 38 permet, mais seulement dans une province où elle vivait au départ. Le refuge garde les régimes, pas le compte de quatre espèces de la règle 17. Une espèce partie de toutes ses provinces est éteinte ; passer un jour sous une bête n'est pas une extinction. Une espèce dont la seule province est un îlot peut donc manquer ou s'éteindre, tant que le tirage des faunes la pose là (à corriger dans `fauna`). Les trois compagnes de la naissance (règle 21) ont le même refuge dans cette province. Le partage entre voisines (règle 18) et les niveaux par province (règle 23) valent au tirage ; ensuite, seul le plancher de la règle 17 est garanti.
62. **On l'apprend sans chiffre.** La phrase de l'aube dit le changement le plus fort de la province quand il dépasse un tiers en trois jours : « Il y a moins de chasseuses par ici. » Une phrase par aube au plus. Aucun nombre à l'écran, sauf dans le menu de debug.

### Elles se chassent

63. Une chasseuse éveillée qui perçoit un groupe plus faible (écart plus petit que le sien, craintive ou petite proie) à moins de 60 m le chasse. Le groupe fuit ensemble. La chasse finit à 25 s, à 150 m du départ, ou quand le joueur menace la chasseuse. Une chasse à la fois autour du joueur. Elle ne compte pas dans les deux menaces pressantes de la règle 25, qui ne visent que lui.
64. Une chasse réussit ou échoue par la distance réelle entre les corps, jamais par un tirage. Tant que la mort ne se montre pas (E7-3a), une proie rattrapée se dégage et la chasse s'arrête.

### Tuer, et le pays s'en souvient

65. Le joueur mord ce qui est à portée de sa gueule. Un premier coup blesse, un second avant que la plaie se ferme tue : la même règle que contre lui. Au-delà d'un écart de +1, un coup ne tue jamais. L'attaque compte comme un acte envers l'espèce (`Player::struck`, déjà lu par les réactions).
66. Une bête morte reste une carcasse jusqu'à l'aube suivante. On la mange, les charognardes aussi. Ses bouchées suivent sa masse.
67. **Deux mémoires**, parce qu'une province compte des milliers de bêtes et qu'un seul coup ne s'y verrait pas.
   - *Le carré* : la bête morte manque à son groupe. Une place revient tous les deux jours. Un groupe tué en entier laisse son carré vide cinq jours, même sur le damier de la règle 59.
   - *La province* : à l'aube, chaque mort retire 15 millièmes de la norme (`harvest`), et le pays avance ensuite. À 5, dix morts par jour ne retiraient que 103 millièmes en cinq jours (médiane, mesuré le 26/12), loin du quart de la règle 69 : l'espèce se refait pendant ce temps. À 15 (mesuré le 27/12, joueur de 18 kg), la perte médiane est de 430 millièmes, et 205 espèces sur 269 perdent leur quart (soixante lieux de naissance, planètes 1 à 20). 200 millièmes au plus par espèce, province et aube : on ne raye pas une espèce en quelques jours.
68. Une proie tuée par une chasseuse sous les yeux du joueur marque le carré, pas la province : `eco_sim` compte déjà la prédation.
69. But à tenir, **pour la plupart des espèces (six sur dix au moins)**, face au même pays sans chasse : dix bêtes d'une espèce tuées par jour pendant cinq jours font tomber son indice d'un quart au moins ; dix jours sans chasse en rendent la moitié.
70. Des chasseuses réduites au refuge laissent leurs proies monter ; l'herbe baisse, et les proies se tassent à un nouveau nombre. Sans omnivore dans la province, il est plus haut qu'avant ; une omnivore peut prendre la place de la chasseuse et le ramener plus bas. Le test le constate, aucune règle ne l'écrit. (Écrit d'abord « puis les proies retombent » : mesuré faux dans 198 provinces sur 552.)

### La lignée dérive, et parfois se sépare

71. **Amplitude d'une mutation.** Un ou deux traits par mutant, comme dans l'eau, mais à plus petits pas et sans grand saut de régime :

| Trait | Pas d'une mutation | Bornes de la lignée |
|---|---|---|
| Taille | ± 1 (19 % de masse) | la fourchette de masse de son niveau (règle 7) |
| Vitesse, défense | ± 1 à 4 | celles de son régime (`bounds`) |
| Rythme | ± 1 à 3 | idem |
| Part de chair | ± 1 à 4 | idem : une brouteuse ne devient jamais chasseuse |
| Chaleur, eau, lumière supportées | ± 1 à 4 | 0 à 100 |

   Les autres gènes d'`eco_sim` (sel, acide, souffle, flair, épuration, réparation, ancrage) ne mutent pas à terre : ils feraient des espèces nouvelles que rien ne montre.
72. **Dérive : même espèce, corps retouché.** Le corps montré est celui de la variété la plus nombreuse. Il se renouvelle quand ses traits s'écartent de 6 au moins de la forme montrée (deux fois l'écart de taille, plus vitesse, plus défense), au plus une fois tous les cinq jours par espèce et deux fois par aube pour la planète. Entre deux formes montrées : 2 de taille, 8 de vitesse, 8 de défense au plus.
73. **Espèce nouvelle.** Il faut les cinq à la fois :
   - la variété est à plus de 24 du génome fondateur de sa mère (le seuil d'`eco_sim`), dont 12 au moins sur taille, vitesse et défense, donc visibles ;
   - elle tient plus de la moitié de l'espèce dans une province depuis cinq aubes ;
   - la mère vit encore dans une autre province. Sinon toute la lignée a changé : c'est une dérive ;
   - son corps tient (règle 74) et sa robe se distingue de celle de la mère, au critère de la règle 4 ;
   - il reste une place sous 52. Une naissance par aube au plus.

   L'isolement fait l'espèce, comme dans la nature le plus souvent. Elle garde le régime, le tempérament et le niveau de sa mère, et prend la moitié de sa confiance.
74. **Un corps de fille ne passe jamais par `species_from`**, qui peut sauter vers un tout autre animal pour un petit écart (vérifié dans le code : seuils de chair à 24 et de lumière à 35 ; autre bâti après 24 échecs). Il vient de `species_kin(mère, traits de la fille, climat, joueur de référence) -> Option<Species>`, écrit par `dir-creatures` : graine, traits de naissance et niveau de la mère figent bâti, tronc, tête, pattes, ailes et motif ; les traits de la fille ne règlent que taille, épaisseur, longueur des pattes, muscles, cuirasse et un peu la couleur.
75. `None` : la forme échoue. La lignée garde son corps, les nombres continuent. On ne prend jamais une autre graine. On réessaie quand les traits ont encore bougé de 6.
76. **Cadence visée** : une à quatre espèces nouvelles par heure de jeu sur la planète, deux en moyenne, et autant d'extinctions. Dans la province du joueur et ses voisines, une toutes les deux heures environ (estimé). Une espèce qu'il a rencontrée est restée sous 200 pendant trois aubes au moins avant de s'éteindre. Le tour de mutation passe à chaque génération au lieu d'une sur dix ; c'est le premier réglage à toucher.

### Ce qui se garde

77. **Aux étapes E7-1 et E7-2, rien des populations** (les corps des espèces se gardent dès E7-1c ; l'horloge et les plantes mangées dès E7-1h, dans le bloc `country`) : sans acte du joueur, le pays est une fonction de la graine, de la carte, du jour et du joueur de référence, dont dépend la taille des espèces : celui qu'E7-1c fige une fois par partie, avec l'écart de départ, jamais celui du jour. On le refait au chargement. Une vie déjà commencée le reçoit à son jour ; ni le corps du joueur, ni sa place, ni son jour ne bougent.
78. **À partir d'E7-3b**, les populations entrent dans le bloc `country`, ouvert par E7-1h avec sa graine, son horloge et ses plantes ; sa version monte :

| Partie | Contenu | Taille estimée |
|---|---|---|
| Pays | jour, aubes et génération ; par province : sol, herbe, restes, `carrion_half`, début, durée et numéro du tour, force du tour en cours (`swing`) ; par variété et province : nombre, norme, `target`, `skill`, `prey_half`, `lean`, `away`. Pour tout le pays : matière entrée et sortie, `strayed`, et la **taille médiane de la fondation**, qui règle le rythme de la faune et ne se recalcule jamais. Pas de générateur : les tours suivants se tirent de la graine et de leur numéro, mais pas celui qui court à la fin de l'ouverture, d'où `swing` | 8 à 14 Ko |
| Morts du jour, carrés entamés | carré, espèce, nombre, jour | 1 Ko au plus |
| Chaque lignée, éteintes comprises | numéro, mère, jour de naissance, graine du corps, traits de naissance, traits du jour, régime, tempérament, milieu, niveau, joueur de référence, `SPECIES_VERSION` | 60 octets |
| Chaque espèce **déjà bâtie**, éteinte comprise (décision 172) | la fiche de la [spec 035](035-bestiaire.md), section 4 : la recette en octets et 147 octets de robe, matière, traits, faits, climat et joueur de référence | pour la recette, 1 Ko (mesuré sur une espèce de 37 os : 947 octets ; 2 488 au plus d'après le format) |

   Au plus 75 Ko, 100 en texte ; 45 après dix heures. Estimé avant d'y ajouter les éteintes rencontrées et la matière : à refaire en E7-3b. Le bestiaire copie la fiche quand le joueur voit la bête (spec 035). « Bâtie » : le jeu a fait son corps une fois, dès 300 m, vue ou non ; « rencontrée » veut dire vue (spec 035). Une espèce jamais bâtie se refait de sa graine, personne ne verra la différence.
79. Une espèce bâtie s'affiche **depuis sa recette gardée**, jamais depuis un nouveau tirage : `SPECIES_VERSION` peut monter sans changer une bête connue. Mais `species_kin` refait la mère depuis sa graine. Si ce corps n'est plus, octet pour octet, celui qui est gardé, la lignée ne change plus de forme et ne se sépare plus ; elle continue de compter et de vivre.
80. Un bloc d'une version plus ancienne n'est pas relu avant la vente (décision 214) : pays neuf, sans erreur. Absent, illisible ou d'une version inconnue : pays neuf à ce jour, le reste de la vie intact, l'ancien fichier copié à côté. Autre version de la planète (décision 157) : le pays et la confiance sont oubliés, la faune se retire, la même phrase le dit. Les autres versions (modèle, tirage) ne touchent pas un pays gardé : on reprend son état, le nouveau modèle continue.

### Le calcul

81. **En E7-1b, sans fil** : une aube prend 1 à 2 ms (mesuré), l'ouverture se fait derrière le rideau, et l'on évite une course entre le semis et le résultat. **Le pays a sa propre horloge** (décision 211, règle 1 du jeu entre amis) : il tient l'heure et le jour, il avance avec le pas de la simulation, et une nuit dormie l'amène à l'aube. Quand son jour change, il appelle `dawn` lui-même, une fois par jour passé. La vie d'un joueur lit cette horloge, elle ne la tient pas ; l'écran ne la relaie jamais, et `HerdSim.set_day` disparaît. Règles écrites en E7-1h (`core_sim::clock`, `core_sim::country`), **provisoires** :
    - **La nuit passe plus vite quand tous ceux qui sont là dorment**, un au moins. Présents : tous les joueurs qui sont dans le pays à cet instant, un en solo, les morts compris ; un mort ne dort pas. Le serveur les compte, il ne lit jamais l'état d'un client.
    - **Aucun pas n'est sauté** (condition du producteur, 27/12). Une nuit dormie a exactement les pas d'une nuit jouée à vitesse normale, pays, vies et bêtes ensemble ; une image affichée en joue jusqu'à huit au lieu d'un, 26 s au mieux vues du joueur (environ 38 s sur une machine chargée, mesuré le 27/12). Ce huit est un nombre d'images, pas une règle : à un, trois ou huit, l'aube trouve le même état. « À l'octet près » vaut pour les règles, à mêmes places données : les corps affichés avancent en flottants, à la durée de chaque image, et rien ne leur promet la même place à l'aube d'une nuit à l'autre. Trop coûteux, il baisse seul : passé 20 ms de rattrapage dans une image, on affiche, et la nuit dure plus de 26 s sans saccader ; un pas de rattrapage au moins, et jamais un pas sauté.
    - **Le joueur garde son temps** : une phrase affichée dure ce qu'elle dure d'habitude, le dormeur respire à son rythme, et les images que l'on ne voit pas n'ont ni son ni bête nouvelle. Une première mort rattrapée rend la vitesse normale tant que sa phrase est à l'écran.
    - **Le premier qui se lève arrête tout**, au milieu même d'une image : `wild::leaps` se redemande après chaque pas. À l'abri, une bête qui rôde ou menace près du gîte n'arrête rien : elle ne peut pas l'atteindre, et la nuit durerait 210 s.
    - **Endormi, le corps vit huit fois moins vite** : plaie, maladie, soin, froid et délais passent un pas sur huit, à l'heure du pays, que la nuit soit accélérée ou non. Une nuit entière l'use donc de 26 s, comme avant ; faim et soif ne bougent pas. Les bêtes, elles, vivent les 210 s.
    - **Un seul dort, les autres veillent** : la nuit passe à sa vitesse, le dormeur reste couché et peut se lever. Ni vote ni minuterie.
    - **L'heure est au pays, jamais à une vie.** La sauvegarde du monde porte l'heure, celle d'une vie ne la porte pas ; un invité n'écrit jamais l'heure.
    - **Se relever après une mort** ne ramène l'heure avant le crépuscule que si l'on est seul dans le pays. Quand tous sont morts, le pays attend.
    - **Le temps est donné par l'appelant**, un pas à la fois, jamais lu sur l'horloge de la machine : même graine, mêmes gestes, même état.
    - **Une vie compte ses propres jours** : une aube de plus chaque fois qu'elle est là, morte ou vive ; ni celles d'avant elle, ni ses absences. Ce sont eux qui la ménagent : soleil, eau croupie, retenue des bêtes (décision 241), et espèces fortes tenues loin de la naissance (règle 23), où la plus jeune vie présente compte pour tous. Les plantes suivent le jour du pays.
    - **Une vie neuve naît à l'aube** : seule dans un pays entamé, le pays passe d'abord à l'aube suivante, sans jouer la nuit. À plusieurs, elle arrive à l'heure des autres.
    - **On rejoint un pays debout** : le sommeil ne se garde pas. L'arrivant ne compte comme dormeur qu'une fois recouché.
    - **Une plante est au pays** : deux joueurs y prennent chacun leurs bouchées, à la taille de leur gueule, et la vident à deux. Tous apprennent qu'elle est vide, et tous entendent l'aube qui la rend, les morts aussi.

    **À partir des mutations (E7-4)**, l'aube se calcule sur un fil, comme le semis des plantes (`Sower`, `godot_bridge/src/wild.rs`). Le résultat s'applique quand il est prêt. Un départ du monde ou une sauvegarde l'attend, 100 ms au plus. **Estimé** d'après la mesure de l'eau (24 zones, 33 espèces : 0,14 ms par génération en médiane, 0,7 au pire à trois mutants) : 2 à 10 ms par aube, 20 à 100 ms avec la mutation, sous 0,2 s à l'ouverture. À mesurer en E7-1a ; plus de 100 ms par aube sur ce fil, on allège.
82. **Déterminisme.** Entiers partout, générateur d'`eco_sim`. Le résultat ne dépend ni de la durée du fil, ni de l'ordre des carrés, ni du nombre d'images. Les morts entrent triées par carré puis par espèce. Le mode terre a sa version (`LAND_VERSION`) et son empreinte ; le pays a les siennes. `MODEL_VERSION` 2 et l'empreinte de l'eau ne bougent pas.

## 6. Lots, un critère visible chacun

| Lot | Contenu | Critère | Qui, après quoi |
|---|---|---|---|
| E1 | Mesurer 1, 5, 10 et 20 corps d'espèces différentes sur la rive : processeur, carte, mémoire vidéo | tableau de mesures ; chiffres de la section 4 confirmés ou corrigés | `dir-creatures`, au calme avec `dir-technique` |
| E2 | Vingt espèces par faune : distance entre espèces, niveaux −1 à +1, adaptation au milieu (règles 1 à 8, 37, 47 et 48) | deux planches de vingt espèces, deux graines : le `juge` n'en confond aucune ; une planche des mêmes graines dans quatre milieux, dont le bord de l'eau | `dir-creatures`, en cours, hors du jeu |
| E3 | Peau partagée et gardée sur le disque, naissance étalée (règles 10 et 13) | deuxième lancement : 8 espèces prêtes en moins de 5 s, aucune image au-delà de 33 ms | `dir-creatures`, après E1 |
| E4 | Une première espèce paisible sur la rive actuelle, 3 individus différents (règle 6) | on la voit vivre en jeu, sans attendre le monde ouvert | `dir-creatures` puis `dir-jeu`, après E3 |
| E4r | Une espèce paisible tirée vit dans le ruban (`--world=open`). Règles écrites et testées, [troupeaux.md](../systemes/troupeaux.md). **Fait** : pont et image posés, toutes les espèces tirées y vivent, pas seulement une paisible | une vue du sol avec un petit groupe qui broute et s'écarte à l'approche, borné par la pente et la mer | `dir-jeu`, sans attendre E4 |
| E5 | Niveaux −2 à +2 (règles 7 à 9) | planche : même espèce à cinq niveaux, classée dans l'ordre par le `juge` sans légende | `dir-creatures`, après E2 |
| E6 | Paliers de distance (règles 11 et 14) | 30 corps en vue à 30 images/s au moins | `dir-creatures`, après E1 |
| E7.0 | Règles seules, `core_sim::fauna` : tirage des espèces d'une carte de provinces (règles 16 à 18, 21, 23, 26, 37), réaction selon tempérament, écart et confiance (règles 24 à 29). **Fait, et en jeu** par les troupeaux | un tableau, trois provinces et trois niveaux de joueur : qui vit là, de quel niveau, avec quel caractère | `dir-jeu` |
| E7-1 à E7-8 | Le branchement d'`eco_sim` : tableau suivant | | `dir-jeu` |
| E8 | Une faune par biome | traverser deux biomes : deux faunes distinctes | tous, après le premier lot du monde |
| E9 | Espèces de l'eau (règles 40 à 46, corps en 51 et 52) | d'abord une planche : trois nageuses et une amphibie, en nage ; puis en jeu : boire à une rivière habitée : une ride en V arrive, on recule, elle renonce ; une espèce sociable suit la nage d'une rive à l'autre | `dir-creatures` puis `dir-jeu`, après E8 et le lot 6 de la spec 017 |

E1 et E2 ne dépendent pas du monde ouvert et peuvent partir tout de suite.

### Les étapes E7, refaites le 26/12/2026

Les lettres E7a à E7f ne servent plus.

| Avant | Devient | Raison |
|---|---|---|
| E7a | retirée | déjà en jeu : les craintives fuient, les territoriales menacent, chargent et s'arrêtent |
| E7b | E7-6 | ne dépend plus d'E7a ; peut avancer dès qu'un agent est libre |
| E7c | E7-7 | bloquée : la couvée n'existe pas dans le monde ouvert, le cran du joueur reste à 0 |
| E7d | E7-1, puis E7-4 et E7-5 | coupée : les nombres d'abord, sans mutation ; la dérive attend `species_kin` |
| E7e | E7-3a et E7-3b | coupée : il faut d'abord pouvoir tuer une bête |
| E7f | E7-8 | inchangée |
| rien | E7-2 | nouvelle : sans chasse visible, la prédation ne se comprend pas |

Une étape vaut une journée d'agent au plus. E7-1, E7-2, E7-3 et E7-6 se font **sans** `species_kin`.

| Étape | Contenu et règles | Fichiers | Après quoi | Version à figer | Preuve la moins chère | Preuve en jeu |
|---|---|---|---|---|---|---|
| E7-1a | Mode terre d'`eco_sim`, sans mutation (53 à 56, 61, 82) | `eco_sim/src/land.rs` (neuf), retouches de `genome.rs`, `hash.rs`, `lib.rs`, `tests/land.rs` | rien : **peut partir tout de suite**, aucun fichier partagé | `LAND_VERSION` 1 ; l'empreinte de l'eau ne bouge pas | `cargo test -p eco_sim` : 30 graines, 100 jours, planchers tenus, matière conservée, temps par aube imprimé | aucune : ce lot ne se livre pas seul, il ouvre E7-1b |
| E7-1h | L'horloge du pays, avant E7-1b (81) : l'heure, le jour et les plantes mangées sortent de la vie du joueur ; la sauvegarde sépare le monde (graine, lieu, espèces, horloge, plantes) de la vie (corps, besoins, place, gîte) ; une partie d'avant n'est pas relue, une vie neuve s'ouvre (décision 214) | `core_sim/src/clock.rs`, `country.rs` et `godot_bridge/src/country.rs` (neufs), `wild.rs`, `wild/save.rs`, `wild/forage.rs`, `godot_bridge/src/wild.rs` et `herds.rs`, `open_life.gd`, `open_world.gd`, `open_save.gd` (neuf) | boire | `COUNTRY_VERSION` 1, `WILD_VERSION` 2, `SAVE_VERSION` 4 | `cargo test -p core_sim --test country` : dix minutes jouées deux fois, même empreinte ; une nuit dormie à un, trois ou huit pas par image, même état à l'aube, 26 s au plus avec des bêtes autour du gîte ; écrites juste après une aube et relues, tout y est et la suite est la même ; une seconde vie arrive de nuit puis repart, deux fois pareil ; octets du pays figés | aucune |
| E7-1b | Le pays dans la partie, l'indice, les carrés (57 à 60, 77, 81) | `core_sim/Cargo.toml`, `core_sim/src/country.rs` (ouvert par E7-1h : `dawn` s'appelle dans `Country::step`), une fonction dans `herds/sow.rs`, une méthode dans `herds.rs`, `godot_bridge/src/herds.rs` | E7-1a ; commit des collisions ; la DLL | empreinte du pays ; `HERDS_VERSION` ne bouge pas, le semis nu reste le même | `cargo test -p core_sim` : à indice 1 000, semis identique ; joueur de 18 kg, sur les 60 faunes des planètes 1 à 20, 54 fois au moins une espèce de la province de naissance change d'un tiers entre les jours 1 et 6 ; carrés changés à 1 km comptés entre les jours 4 et 9 ; une aube avec un groupe éveillé à 50 m ne le touche pas ; `nothing_appears_in_sight` vert | même place, même heure, jours 1 et 6 : deux images, les groupes ont changé de taille et d'espèce |
| E7-1c | **Une partie garde ses espèces** : la dernière ligne de la règle 78 seule, dans un bloc `species` à côté de `life`, avec sa version ; le pays la lira ensuite, sans la recopier. Une espèce y entre quand son corps est pris pour vivre dans le monde (`_grow_kind`, pas `HerdSim.body()`, que le menu de debug appelle pour toutes), et s'affiche ensuite depuis sa fiche (79). La fiche ne s'applique que si la graine demandée, le climat, le niveau, les traits et le joueur de référence sont ceux que le tirage demande (spec 035, règle 25) ; ce joueur est figé une fois en tête du bloc, et `HerdSim` s'en sert au lieu de le recalculer. Vérifié le 26/12 : aujourd'hui tout est refait de la graine (`godot_bridge/src/herds.rs`, `body`), et `SPECIES_VERSION` n'est pas écrite | la fiche, `creature_mesh/src/sheet.rs` (neuf), qui part tout de suite ; `godot_bridge/src/herds.rs`, `open_herds.gd` ; `open_world.gd` avec `dir-technique` | pour le branchement, commit des collisions ; **avant E7-1b**, et avant que le générateur change (têtes, matière) | version du bloc 1 ; `SAVE_VERSION` ne bouge pas : une partie sans ce bloc s'ouvre et le remplit | `cargo test` : écrire, relire, même espèce octet pour octet ; une statistique du joueur changée exprès : les fiches s'appliquent encore ; bloc tronqué, retourné ou d'une version inconnue : espèces refaites de la graine, vie intacte | une partie sauvée, le générateur changé exprès, la partie rouverte : la même bête, image contre image |
| E7-2 | Elles se chassent ; la phrase de l'aube (62 à 64) | `herds/mind.rs`, `godot/world/open_life.gd` (ligne de l'aube) | E7-1b ; collisions ; boire, pour `open_life.gd` | aucune, le mouvement est en flottants | essai de conduite dans `core_sim/tests/herds.rs` | suivre une chasseuse : elle poursuit un groupe, qui fuit ensemble |
| E7-3a | Tuer et manger une bête (65, 66, 68) | `herds.rs`, `herds/mind.rs`, `wild.rs`, pont, `open_life.gd`, `open_herds.gd` ; spec 026 à ouvrir | boire ; pose de corps mort (`dir-creatures`) | aucune | `cargo test -p core_sim` ; `LIFE` sans fenêtre | mordre deux fois une craintive, elle tombe, on la mange |
| E7-3b | Le pays s'en souvient ; première sauvegarde (67, 69, 70, 77 à 80) | `country.rs`, `country/save.rs` (neuf), pont ; `open_world.gd` par `dir-technique` | E7-3a | `COUNTRY_VERSION` 2 | sauver, relire, continuer : même empreinte que sans relire ; règle 69 sur 30 graines ; octets abîmés : pays neuf, vie intacte | tuer un groupe, quitter, revenir : le carré est vide ; cinq jours de chasse : l'espèce se raréfie, la phrase le dit |
| E7-4 | La lignée dérive (71, 72, 74, 75, 79) | `land.rs`, `country.rs`, pont, `open_herds.gd` | E7-3b ; `species_kin` | `LAND_VERSION` 2, `COUNTRY_VERSION` 3 | 30 graines, 100 jours : aucune forme hors bornes, aucun plan changé, part de `None` comptée | planche de la même espèce aux jours 1, 20 et 60 ; puis en jeu, revenir vingt jours plus tard |
| E7-5 | Espèces nouvelles et extinctions (73, 76) | les mêmes | E7-4 | `LAND_VERSION` 3 | 30 graines, 100 jours : de 17 à 67 naissances, jamais plus de 52 vivantes | croiser la mère et la fille dans deux provinces voisines, et les distinguer |
| E7-6 | Confiance (27 à 29), gardée dans `country` | `fauna/react.rs`, `herds.rs`, pont | E7-1b ; sa sauvegarde après E7-3b | `COUNTRY_VERSION` montée | `cargo test -p core_sim` | trois jours calmes près d'un groupe : il ne fuit plus |
| E7-7 | Niveaux (21 à 24) | `herds.rs`, pont | la couvée dans le monde ouvert, E5 | aucune | essai existant de `gap_at` | la même chasseuse nous évite à −1 et nous traque à +1 |
| E7-8 | Berceaux, rivales, jour tiré, bilan (30 à 35) | à écrire | E7-5 et E8 | `DEAL_VERSION` | à écrire | croiser une rivale à sa couleur, hors du berceau |

**Ordre retenu (décision 173)** : E7-1a, E7-1c (décision 184), E7-1b, E7-3a, E7-3b, E7-2, E7-4, E7-5 ; les numéros restent. E7-2 prend la place d'E7-3a si la pose de corps mort ou le lot « boire » se font attendre. E7-6 à tout moment après E7-1b.

E7-4 attend E7-3b parce qu'une forme montrée doit être gardée : avant la sauvegarde du pays, une bête connue pourrait changer d'un chargement à l'autre.

**Touché :** `crates/creature_mesh` (`fauna.rs`), `crates/creature_core`, `godot/creature/`, `godot/locomotion/` (`dir-creatures`) ; `crates/core_sim`, `crates/eco_sim`, `godot/world/open_herds.gd`, `godot/world/open_life.gd` (`dir-jeu`) ; pont `HerdSim`, `godot/world/open_world.gd` (`dir-technique`).

**Preuves :** barreau 0 pour les règles 1 à 5 et 7 (200 graines, aucune paire trop proche, même graine même faune), et pour les règles 15 à 18, 20 à 29 et 36 (`cargo test`, vingt graines ; reprise d'une sauvegarde : même empreinte) ; règles 53 à 82 : la colonne de chaque étape ; règle 19 par un marcheur automatique, 10 min dans trois biomes ; 4 pour les planches ; 5 sur la rive, 15 h et crépuscule, « élevé » ; 7 pour E1 et E6.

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
- Le pays n'avance qu'aux aubes jouées, de dix générations ; jamais quand le jeu est fermé.
- Tuer se voit d'abord sur place, puis dans la province. Aucun chiffre à l'écran, une phrase à l'aube.
- Une espèce ne change jamais de régime ni de plan de corps en mutant ; une à quatre espèces nouvelles par heure de jeu sur la planète.
