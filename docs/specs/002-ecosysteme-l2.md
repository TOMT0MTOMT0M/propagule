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

## Hors périmètre

Lien avec la simulation détaillée (L0), retour d'individus vers L2, sauvegarde, réseau, affichage, composés chimiques détaillés, phases suivantes.

## Questions ouvertes pour Tom

- Combien d'espèces vivantes le joueur doit-il croiser ? Le plafond est à 40, et le modèle finit par l'atteindre.
- À quelle vitesse l'évolution doit-elle se voir ? À un pas toutes les 10 s, 1 000 générations durent près de 3 heures, et certaines graines n'ont pas de nouvelle espèce durable avant 2 500 générations.
- L'espèce du joueur évolue-t-elle ici comme les autres, ou seulement dans l'éditeur ?
- Le génome d'ici doit devenir celui de la recette de cellule (`creature_core::cell`) : qui fait foi, et comment les traits se déduisent-ils des organites ?
- Peut-on éteindre pour toujours tout un mode de vie, ou faut-il une arrivée extérieure ?
