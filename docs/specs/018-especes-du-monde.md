# 018 — Espèces du monde

**Demande :** Tom, 23/12/2026 (`docs/studio/session.md`, « Monde ouvert », point 3).
**Statut :** partie « corps » écrite par `dir-creatures` ; partie « règles » à écrire par `dir-jeu` (section 5). Aucune ligne de code avant que les deux soient là. Le monde lui-même (biomes, génération) est la spec de `dir-monde` ; le chargement par morceaux est l'ADR de `dir-technique`.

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
2. Même système que le joueur : mêmes os, chairs, organes, capacités et statistiques déduites du corps. Aucun corps fait à la main, aucun bonus caché.

**Écart entre espèces**
3. Une distance entre deux espèces, en entiers, additionne : tronc, avant, nombre d'appuis, gréement, queue, silhouette (longueur, largeur, hauteur rapportées à la masse), teinte de fond, motif.
4. Dans un même biome, deux espèces ne partagent jamais à la fois le tronc et l'avant, et leurs teintes de fond sont à 40° au moins l'une de l'autre, ou de clarté nettement différente. Trop proche : on retire, 32 essais au plus, puis on change de numéro d'espèce.
5. La robe dépend du biome (camouflage chez les proies et les chasseurs à l'affût) et du tempérament (couleurs franches chez les espèces toxiques ou en parade). Le rouge-orangé vif reste la marque du danger, le jaune d'or celle des objectifs.
6. Deux individus d'une espèce diffèrent un peu : échelle ± 8 %, clarté et saturation ± 10 %, décalage du motif, cicatrices. Rien qui oblige à refaire une peau.

**Niveau d'évolution**, de −2 à +2 autour de celui du joueur
7. « Plus avancée » se lit dans le corps, et ses chiffres en découlent :

| Niveau | Masse, face au joueur | Organes | Armes et défense |
|---|---|---|---|
| −2 | × 0,2 à 0,5 | un sens simple | aucune ; fuit ou se cache |
| −1 | × 0,5 à 0,8 | deux sens | une seule, faible |
| 0 | × 0,8 à 1,25 | comme le joueur au même moment | comparable |
| +1 | × 1,25 à 2 | un organe de plus (lueur, sac à air, antenne) | griffes ou cuirasse |
| +2 | × 2 à 4 | deux de plus | griffes et cuirasse, ou venin annoncé par la couleur |

8. Le niveau se devine à 15 m par la taille, les armes et la posture, sans texte.
9. Une espèce amicale se reconnaît aussi au corps : tête basse, armes absentes ou repliées, pas de couleur d'alerte. Le comportement est à `dir-jeu` (section 5).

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

12. Espèces chargées en même temps : 8 (6 du biome, 2 de passage). Sur la planète : 40, le plafond d'`eco_sim`. En changeant de biome, les peaux nouvelles poussent à l'avance ; tant qu'une peau n'est pas prête, l'espèce n'apparaît pas.
13. Budget des corps de faune : 3 ms de processeur et 3 ms de carte par image. Aucune naissance ne fige l'image plus de 8 ms.
14. Un changement de palier ne se voit pas à la caméra de jeu.

## 5. Règles du jeu (à écrire par `dir-jeu`)

À trancher ici, sans toucher aux sections 3 et 4 : tempéraments (hostile, craintive, amicale) et ce qui les fait changer ; ce que l'amitié apporte ; rencontres et combats selon l'écart de niveau ; comment les espèces évoluent pendant la partie, au rythme du joueur ; qui fait foi entre `eco_sim` et la partie (populations, extinctions, prélèvement) ; plancher d'espèces par biome (checklist, ligne 657) ; ce que deviennent les trois lignées rivales.

**Ce que le corps attend des règles :** pour chaque espèce, `SpeciesTraits`, un niveau de −2 à +2, un tempérament et un biome. **Ce qu'il rend :** la recette, la robe, les capacités, la distance entre deux espèces.

## 6. Lots, un critère visible chacun

| Lot | Contenu | Critère | Qui, après quoi |
|---|---|---|---|
| E1 | Mesurer 1, 5, 10 et 20 corps d'espèces différentes sur la rive : processeur, carte, mémoire vidéo | tableau de mesures ; chiffres de la section 4 confirmés ou corrigés | `dir-creatures`, au calme avec `dir-technique` |
| E2 | Distance entre espèces et tirage d'une faune de 8 (règles 1 à 5) | planche de 8 espèces à 15 m : le `juge` les nomme toutes différentes | `dir-creatures` |
| E3 | Peau partagée et gardée sur le disque, naissance étalée (règles 10 et 13) | deuxième lancement : 8 espèces prêtes en moins de 5 s, aucune image au-delà de 33 ms | `dir-creatures`, après E1 |
| E4 | Une première espèce paisible sur la rive actuelle, 3 individus différents (règle 6) | on la voit vivre en jeu, sans attendre le monde ouvert | `dir-creatures` puis `dir-jeu`, après E3 |
| E5 | Niveaux −2 à +2 (règles 7 à 9) | planche : même espèce à cinq niveaux, classée dans l'ordre par le `juge` sans légende | `dir-creatures`, après E2 |
| E6 | Paliers de distance (règles 11 et 14) | 30 corps en vue à 30 images/s au moins | `dir-creatures`, après E1 |
| E7 | Tempéraments, rencontres, lien avec `eco_sim` | selon la section 5 | `dir-jeu`, après E4 |
| E8 | Une faune par biome | traverser deux biomes : deux faunes distinctes | tous, après le premier lot du monde |

E1 et E2 ne dépendent pas du monde ouvert et peuvent partir tout de suite.

**Touché :** `crates/creature_mesh` (`fauna.rs`), `crates/creature_core`, `godot/creature/`, `godot/locomotion/` (`dir-creatures`) ; `crates/core_sim`, `crates/eco_sim`, `godot/shore/` (`dir-jeu`) ; pont `FaunaSim` (`dir-technique`).

**Preuves :** barreau 0 pour les règles 1 à 5 et 7 (200 graines, aucune paire trop proche, même graine même faune) ; 4 pour les planches ; 5 sur la rive, 15 h et crépuscule, « élevé » ; 7 pour E1 et E6.

## 7. Hors périmètre

Dressage, élevage, langage, tribu ; reproduction entre espèces ; faune aquatique et cellulaire ; multijoueur ; génération des biomes.

## 8. Choix provisoires, à valider par Tom en jeu

- 40 espèces sur la planète, 8 chargées à la fois, 10 corps complets autour du joueur.
- Le niveau des espèces se mesure par rapport au joueur, et une espèce +2 pèse au plus quatre fois son poids.
- Le danger se lit dans le corps, sans niveau affiché au-dessus de la bête.
- Une espèce dont la peau n'est pas prête n'apparaît pas, plutôt que d'apparaître à moitié.
