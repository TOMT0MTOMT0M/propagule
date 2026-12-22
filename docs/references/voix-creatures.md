# Voix des créatures : références et choix

**Section 4 (prototype) dépassée (22/12/2026)** : plus de gestes, voix déduite du corps et non d'un préréglage seul, export dans `out/studio/son/wav/`. La recherche reste valable. État actuel : [son/voix-des-creatures.md](../son/voix-des-creatures.md).

Recherche courte (22/12/2026). Licences relevées sur la page ou le fichier cité. Aucun code ni donnée n'a été repris.

## 1. Approches possibles

| Approche | Calcul | Taille | Pilotage par le corps | Implémentations regardées |
|---|---|---|---|---|
| Source-filtre (source + résonateurs) | très faible | quelques Ko de code | direct : masse vers hauteur, longueur vers formants | [DogBox](https://github.com/danja/dogbox), MIT, voix de chien (LF + formants) |
| Guide d'ondes du conduit vocal | faible à moyen (un pas par tronçon et par échantillon) | petit | très fin : profil de section le long du cou | [pink-trombone-mod](https://github.com/chdh/pink-trombone-mod), affiché MIT ; texte de licence et licence de l'original de N. Thapen non vérifiés |
| Granulaire | faible | lourd en échantillons | faible : on transpose des sons existants | demande des enregistrements |
| DDSP | faible en version « tiny » ([environ 15 MFLOPS](https://arxiv.org/abs/2401.10460) pour une variante vocodeur) | petite | indirect | [magenta/ddsp](https://github.com/magenta/ddsp), Apache-2.0 |
| Vocodeurs neuronaux | moyen à fort | [Vocos : 13,5 M paramètres](https://github.com/gemelo-ai/vocos) | mauvais : ils reconstruisent un spectre, ils n'inventent pas un corps | Vocos MIT ; [LPCNet](https://github.com/xiph/LPCNet) BSD-3 |
| RAVE | 20 fois le temps réel sur CPU ([article](https://arxiv.org/pdf/2111.05011)) | entraînement : 5 à 32 Go de GPU | latent opaque | [écarté : CC BY-NC 4.0](https://github.com/acids-ircam/RAVE/blob/master/LICENSE) |

Écartés pour la licence : [soundgen](https://cogsci.se/soundgen.html) (GPL, mais bonne lecture sur la méthode), la caisse Rust [prani](https://crates.io/crates/prani) (GPL-3.0-only) et RAVE (non commercial).

## 2. La science utile

- **Hauteur et masse.** La fréquence de communication varie à peu près comme M^-0,4 ([Fletcher 2004](https://www.phys.unsw.edu.au/music/people/publications/Fletcher2004.pdf)). La tendance est nette chez les primates et les carnivores ([Bowling et al. 2017](https://pmc.ncbi.nlm.nih.gov/articles/PMC5259760)), avec de larges écarts.
- **Cordes vocales.** En modèle de corde, des cordes plus longues donnent une note plus basse ; l'étendue atteignable dépend de l'élongation et de la tension des tissus ([Titze, Riede et Mau 2016](https://dx.doi.org/10.1371/journal.pcbi.1004907)).
- **Conduit vocal.** L'écart entre formants suit la longueur du conduit, donc la taille, plus fidèlement que la hauteur ([Fitch 1997](https://www.ece.uvic.ca/~bctill/papers/numacoust/Fitch_1994.pdf), macaques). Tube fermé à la source : F_n = (2n-1) c / 4L.
- **Sacs vocaux.** Chez les primates, un sac ajoute une ou deux résonances graves et déplace les autres ([de Boer](https://dare.uva.nl/id/b3447062-7a17-4cf7-a5c8-d314985aab0b)). Chez les grenouilles, il rayonne surtout une partie du spectre et se comporte comme une membrane plus qu'une cavité rigide ([Purgue](https://acoustics.org/pressroom/httpdocs/134th/purgue2.htm)).
- **Syrinx.** Deux sources indépendantes chez les oiseaux chanteurs, qui interagissent : sauts de fréquence, sous-harmoniques, deux voix ([revue](https://pmc.ncbi.nlm.nih.gov/articles/PMC2569999)).
- **Stridulation.** Un grattoir sur une râpe multiplie un battement lent en milliers de chocs par seconde ; la résonance de l'aile fixe la porteuse, environ 4,5 kHz chez un grillon ([article](https://pmc.ncbi.nlm.nih.gov/articles/PMC3365161)).
- **Peur et alarme.** Les cris humains se concentrent dans les modulations de 30 à 150 Hz, la « rugosité » ([Arnal et al. 2015](https://pmc.ncbi.nlm.nih.gov/articles/PMC4562283)).
- **Clics.** Le conduit colore chaque impulsion ; le message passe par la cadence. Non sourcé ici : choix de conception.

## 3. Recommandation

**Modèle physique source-filtre.** L'avis de l'orchestrateur est confirmé, avec une nuance.

- Le corps pilote chaque paramètre sans apprentissage.
- Il produit des animaux qui n'existent pas : deux voix, sac géant, insecte de 4 kg.
- Aucune donnée d'animaux, donc aucun droit à vérifier ; aucun poids de modèle à livrer.
- Un modèle appris demanderait des heures d'enregistrements sous licence propre et ne saurait pas extrapoler hors de ces animaux.
- Nuance : le réalisme d'un modèle physique est plafonné par le soin mis dans la source et les irrégularités. Si l'oreille de Tom le juge trop synthétique, l'étape suivante est un guide d'ondes (profil du cou réel), pas un réseau de neurones.

## 4. Prototype (`godot/audio/voice/`)

- `voice_body.gd` : anatomie (masse, conduit, bouche, sac, source, rugosité, régime, individu).
- `voice_gestures.gd` : six émotions, chacune un contour de hauteur, d'ouverture et d'intensité, tiré au hasard à graine.
- `voice_synth.gd` : cordes, syrinx, stridulation, clics ; jitter, shimmer, sous-harmoniques, souffle ; formants ; sac ; 32 kHz mono.
- `creature_voice.gd` : lecteur, synthèse à la demande dans un fil de travail, 4 variantes en cache par émotion.
- `godot/scenes/voice_proof.tscn` : boutons à l'écran ; `-- --export` écrit les WAV dans `out/essaim/voix/`.

Choix de calibrage : f0 = 820 M^-0,4 Hz (150 Hz à 70 kg), bornée à 22 et 3 600 Hz ; syrinx × 1,7.

Contrôle (une passe) : aucun WAV muet ni écrêté ; fondamentale mesurée de 3 556, 1 391, 571, 213 et 87 Hz pour 0,05, 0,5, 5, 50 et 500 kg. Coût moyen en GDScript : environ 44 ms par seconde de son (15 à 63 selon la créature). Un cri de 3 s se prépare donc en 0,2 s : à précalculer à la naissance. Portage en Rust à prévoir si beaucoup d'individus crient.
