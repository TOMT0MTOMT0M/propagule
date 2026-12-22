# Synthèse organique : pas, interface, voix, nuit

Recherche en ligne du 22/12/2026 (direction son, règle 9 de la charte), lancée après le verdict du juge (« bruit blanc », « bips », genres de chasseurs peu distincts, « mur de bruit » la nuit). On reprend des **idées**, aucun code ni échantillon. `[S]` = lu dans la source ; `[A]` = avis de l'agent de recherche, à régler par la mesure puis à l'oreille de Tom.

## 1. Pas et frôlements (contre le bruit blanc)

- [S] Deux couches : un tirage de micro-impacts (loi de Poisson, énergies inégales), puis une résonance par impact ; chaque matière additionne plusieurs composantes. La force au sol (talon puis pointe) pilote le moteur. Source : [Nordahl, Serafin, Turchet 2011](https://vbn.aau.dk/ws/files/58485705/NORDAHL_IEEE_TVCG_VOL_17_NO._9_SEPTEMBER_2011.pdf).
- [A] Principe PhISEM (Perry Cook) par échantillon : l'énergie du système décroît ; avec une petite probabilité un grain ajoute du niveau ; le niveau décroît vite ; la sortie est un bruit multiplié par ce niveau, passé dans des résonateurs.
- [A] Force en deux ou trois bosses (talon, plante, pointe) qui alimentent l'énergie en continu ; 60 à 150 ms pour une petite créature.
- [A] Ce qui distingue les matières : sable très dense, grains très courts, 1 à 5 kHz, sans pics ; gravier à impacts séparés, 2 à 7 kHz ; neige en grappes de craquements, 0,4 à 2 kHz, avec une compression grave ; herbe et feuillage en frottement à montée lente, plus quelques cassures rares (2 à 6 kHz).
- [A] Pas de lit de bruit continu : une impulsion filtrée différente par grain.

## 2. Sons d'interface (contre les bips)

- [S] Somme de sinusoïdes amorties ; l'amortissement est le premier indice de matière. Sources : [Klatzky, Pai, Krotkov](https://www.cs.ubc.ca/labs/lci/papers/docs2000/pai-KlaPai00.pdf), [Hjortkjær, McAdams 2016](https://mcgill.ca/mpcl/files/mpcl/hjortkjaer_2016_jasa.pdf).
- [A] Rapports de modes à essayer : membrane (peau) 1 ; 1,59 ; 2,14 ; 2,30 avec 30 à 120 ms de tenue et une légère chute de hauteur ; verre mouillé : modes inharmoniques amortis en 0,1 s, avec une goutte qui glisse en fréquence.
- [A] Excitation : bruit de 1 à 5 ms, plus sombre quand le geste est doux. Quatre à huit variantes : fréquences à ±1 %, gains à ±3 dB.

## 3. Voix distinctes par espèce

- [S] Sous-harmoniques, biphonation, sauts de fréquence et chaos distinguent les individus et attirent l'attention : [Fitch, Neubauer, Herzel 2002](https://www.ece.uvic.ca/~bctill/papers/numacoust/Fitch_etal_2002.pdf).
- [S] Ordres de grandeur (description des paramètres de soundgen, logiciel GPL : description lue, code non repris) : sous-harmoniques à f0/2 ou f0/3, modulation d'amplitude vers 30 Hz, vibrato vers 5 Hz, pente de −12 dB par octave, un régime non linéaire tient au moins 300 ms. [Page](https://rdrr.io/cran/soundgen/man/soundgen.html).
- [A] Signature fixe par espèce ou par genre : le **rythme** (durées, pauses, nombre de syllabes), le contour, les formants, et un seul accident favori. L'individu ne varie que de quelques pour cent.
- [S] Insectes : la porteuse vient de la résonance de l'aile, excitée dent par dent ; la cadence dépend de la température. [J. Exp. Biol.](https://cob.silverchair.com/jeb/article-pdf/203/3/585/3288225/jexbio_203_3_585.pdf).
- [A] Contre le « buzzer » : résonateur étroit (4 à 5 kHz), 3 à 5 impulsions par stridulation, 25 à 40 par seconde, chacune avec sa montée et sa descente, amplitude inégale, dérive lente, pauses irrégulières.

## 4. Nuit (contre le mur de bruit)

- [S] Niche acoustique (Krause, une hypothèse) : les espèces se partagent les fréquences et les créneaux. [Aperçu](https://link.springer.com/chapter/10.1007/978-3-030-97540-1_7).
- [S] Fond, plan moyen et avant-plan séparés ; le volume seul ne dit pas la densité ; fond bas, détails rares. [Game Developer](https://gamedeveloper.com/audio/dynamic-game-audio-ambience-bringing-i-prototype-i-s-new-york-city-to-life), [Audiokinetic](https://blog.audiokinetic.com/en/designing-ambience-systems-in-wwise/) (lu par extraits).
- [A] Une bande et un créneau par espèce, deux ou trois voix à la fois au plus, appel et réponse ; fond 15 à 25 dB sous les événements proches ; accalmies de 3 à 10 s ; silence après le passage d'un prédateur.

## Code repéré, non repris

- STK (Synthesis ToolKit, Cook et Scavone) : licence propre, permissive de type MIT. Ses tables de préréglages (`Shakers.cpp`, `ModalBar.cpp`) n'ont **pas** été copiées. Si on les reprend un jour : `/emprunt` et une ligne dans `THIRD_PARTY.md` avec le texte exact de la licence.
