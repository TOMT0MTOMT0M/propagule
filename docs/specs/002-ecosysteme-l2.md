# 002 — Écosystème L2 de la phase cellule

**Jalon :** 2, socle.
**Statut :** construit, 22/12/2026. À relire par le `reviewer`, à valider par Tom.

## But

Faire vivre le milieu loin des joueurs : des populations par espèce et par zone, qui mangent, meurent, migrent et évoluent à basse fréquence. Rust pur, sans affichage, dans `crates/eco_sim`.

## Modèle

**Milieu.** Une grille de zones : colonnes du froid au chaud, rangées de la surface claire au fond sombre et riche. Chaque zone a lumière, température, capacité, nutriments dissous, matière organique dissoute et restes solides. Saisons (120 générations) et dérive lente du climat.

**Matière.** Tout est fait de la même matière : nutriments → vivants → restes et matière dissoute → nutriments. Seuls l'apport d'eau, le lessivage et le prélèvement du joueur la font entrer ou sortir, et un bilan le vérifie à l'unité près.

**Espèce.** Un génome de traits entiers : taille, vitesse, défense, rythme, quatre parts de nutrition (photosynthèse, absorption, prédation, charognage), optimum et tolérance pour la température et la lumière. Le coût d'entretien n'est pas un trait libre : il découle des autres. Une espèce compte jusqu'à trois variétés ; son génome affiché est celui de la dominante.

**Une génération.**
1. Repas : chaque apport sature, multiplié par l'accord avec le climat. La prédation dépend du rapport de tailles, de la vitesse et de la défense ; les proies rares trouvent refuge.
2. Coûts : entretien, âge, encombrement, maladies partagées entre génomes proches.
3. Le solde va dans une réserve, qui donne des naissances ou des morts entières.
4. L'eau diffuse, les restes tombent, des individus migrent chez les voisins, les groupes trop petits risquent de disparaître.

**Évolution.** Toutes les 10 générations, trois mutants par espèce. Un mutant est jugé par les mêmes règles que les vivants ; il s'installe s'il croît mieux que sa variété mère dans la zone, au climat du moment et au climat moyen. Au-delà d'une distance de 24 au génome fondateur, il fonde une espèce, sauf si une autre espèce proche occupe déjà la zone. L'arbre garde parent, apparition et extinction.

**Sources des idées** (aucun code repris) : prédation saturante de Holling et Rosenzweig-MacArthur ; métabolisme selon la taille (Kleiber ; Yodzis et Innes 1992) ; réseaux trophiques structurés par la taille (Loeuille et Loreau 2005) ; dynamique adaptative (Metz ; Geritz et coll. 1998) ; similarité limite (MacArthur et Levins 1967). Citées de mémoire, références non revérifiées en ligne.

## Interface

`World::new(graine, Params)`, `advance()`, `zones()`, `population(espèce, zone)`, `total_population`, `biomass`, `genome`, `living_species()`, `tree()`, `harvest(espèce, zone, n)` (rend le nombre réellement retiré), `state_hash()`, `total_matter()` et `matter_balance()`.

## Critères vérifiés (`cargo test -p eco_sim --release`)

1. Même graine, même empreinte après 5 000 générations ; une empreinte témoin est figée dans le test.
2. Matière conservée à l'unité près, prélèvements compris.
3. 20 graines sur 5 000 générations : jamais d'extinction générale, biomasse toujours sous la capacité, 6 à 39 espèces à la fin.
4. Dans le noir, les producteurs tombent sous 1 % de leur biomasse de départ en 300 générations.
5. Sans prédateurs, la biomasse des producteurs monte à 132 à 350 % du témoin et les nutriments baissent, sur les 20 graines.
6. Après un prélèvement de 98 % du producteur dominant, il revient à 80 % du témoin en 77 à 436 générations. Prélevée entièrement, une espèce est notée éteinte.
7. Des espèces apparaissent ; parents connus et plus anciens, dates croissantes.
8. Des cycles existent aussi sans saisons.

*Chiffres ci-dessus : modèle 1. Pour le modèle 2, voir « Lieux de départ ».*

## Hors périmètre

Lien avec la simulation détaillée (L0), retour d'individus vers L2, sauvegarde, réseau, affichage, composés chimiques détaillés, phases suivantes.

## Questions ouvertes pour Tom

- Combien d'espèces vivantes le joueur doit-il croiser ? Le plafond est à 40, et le modèle finit par l'atteindre.
- À quelle vitesse l'évolution doit-elle se voir ? À un pas toutes les 10 s, 1 000 générations durent près de 3 heures, et certaines graines n'ont pas de nouvelle espèce durable avant 2 500 générations.
- L'espèce du joueur évolue-t-elle ici comme les autres, ou seulement dans l'éditeur ?
- Le génome d'ici doit devenir celui de la recette de cellule (`creature_core::cell`) : qui fait foi, et comment les traits se déduisent-ils des organites ?
- Peut-on éteindre pour toujours tout un mode de vie, ou faut-il une arrivée extérieure ?

## Lieux de départ (modèle 2, 22/12/2026)

**But.** Le lieu de naissance décide de qui vit et de quoi. `World::at_site(graine, Params, &Site)` ; `World::new` garde une eau de référence, douce et sans contrainte. `MODEL_VERSION` passe à 2 : les graines du modèle 1 donnent une autre histoire. `Params::surface_light` a migré dans `Site`.

**`Site`** est une donnée pure en entiers, avec un format texte versionné (`to_text`, `from_text`), sans dépendance. Le modèle ne lit jamais le nom du site. `Site::presets()` contient les dix sites de `docs/propositions/monde.md`, avec les noms de paramètres de sa section 8, plus `organic_supply`, `depth_shade` et `bottom_warming`.

| Propriété | Effet sur la vie | Réponse du génome et son prix | Fondement |
|---|---|---|---|
| `salinity` | Repas réduits, jusqu'à zéro, loin de l'optimum | Optimum ; plus il est salé, plus l'entretien coûte | Halophiles : solutés de compensation |
| `acidity` | Idem, des deux côtés du pH neutre | Optimum ; s'éloigner du neutre coûte | Acidophiles et alcalophiles : pompes à protons |
| `oxygen` | Présent, il attaque ; absent, chasser et digérer rapportent moins | `respiration` : protège et rend plus, coûte un peu | Fermentation, stress oxydant |
| `turbidity` | Coupe la lumière en profondeur et aveugle les chasseurs | `scent` | Chimiotaxie |
| `toxicity` | Tue ; jusqu'à deux fois plus chez un pur chasseur | `detox` | Pompes à métaux, bioamplification |
| `radiation` | Tue ; jusqu'à trois fois plus de mutants, et des sauts plus grands | `repair` : protège et réduit les mutations | *Deinococcus* |
| `flushing` | Emporte les vivants hors du milieu, renouvelle l'eau, disperse | `anchor` : tient, mais court et se disperse moins | Biofilms |
| Température | Accélère ou ralentit repas, dépenses et vieillissement | Optimum et tolérance, comme avant | Q10 |

**Sources d'énergie.** Deux modes de nutrition s'ajoutent. La *chimiosynthèse* vit de `chemical_supply`, sans lumière, et rend moins sans oxygène. La *radiolyse* vit de l'hydrogène que le rayonnement tire de l'eau. La matière organique garde ses deux modes, dissoute et restes. Chaque source se partage entre ses usagers ; les trois producteurs se disputent les mêmes nutriments.

**Espèces fondatrices.** Les mêmes types partout, plus les mangeurs de chimie ou de rayonnement là où ces sources existent. Elles arrivent à peu près accordées au sel, au pH et à la température, armées aux trois quarts contre le reste. Le milieu trie ensuite.

**Vérifié.** Un test : même graine, Rues-Basses et Cheminées, la source d'énergie dominante change, chaque histoire se rejoue à l'identique et la matière est conservée. Tableau comparatif : `cargo run -p eco_sim --release --example sites -- 3000 20`, écrit dans `out/essaim/eco-eau/sites.md`. Sur 20 graines et 3 000 générations, aucun site ne s'éteint, mais Mare, Saumure et Anneau peuvent finir avec une seule espèce.

**Simplifié**
- Les propriétés de l'eau sont fixes : les vivants ne produisent ni ne consomment d'oxygène, et n'épuisent ni les polluants ni la chimie. Seul le rayonnement varie, par pouls.
- Les composés chimiques et l'hydrogène sont un flux d'énergie, hors du bilan de matière.
- `toxicity` est une dose unique : ni métaux, ni plastique, ni huile distincts. Pas de charge accumulée par individu.
- La fermentation rend ici 65 à 75 % de la respiration ; l'écart réel est bien plus grand. La vitesse du vivant double tous les 32 °C, contre 10 °C environ en réalité. Sans cela, la Saumure serait vide.
- De grandes cellules pratiquent chimiosynthèse et radiolyse, qui sont surtout bactériennes. Le rayonnement du site est très amplifié.
- `glow` (lumière émise) n'est pas simulé.
- Coefficients réglés à la main ; fondements cités de mémoire ou d'après `monde.md`.

**Plafond.** Il reste à 40 espèces vivantes.

**Questions pour Tom**
- Rues-Basses et Marais ont très peu de chasseurs, alors que `monde.md` y promet une foule de prédateurs. L'Anneau Muet est plus divers que prévu (1 à 32 espèces), à cause de ses mutations. Régler le modèle, ou changer le texte ?
- Une partie peut-elle commencer dans un site à une seule espèce, ou faut-il un minimum garanti ?
