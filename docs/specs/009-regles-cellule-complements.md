# 009 — Règles de la phase cellule : compléments

**Statut :** règles Rust (`core_sim`), 22/12/2026. Allumées en jeu et reliées au pont (refus et essoufflement compris, voir [la page](../systemes/cellule-rythme-refus-souffle.md)). Toutes les valeurs sont provisoires, à régler en jouant.
**Source :** décisions 4, 5, 6, 14 et 23 ; `phase-cellule.md` §4, §7 ; `boucle-de-jeu.md` §3, §4, §6.

## Principe

Tout est **additif** et **éteint par défaut** : `WorldConfig::default()` joue exactement comme avant (même empreinte). On allume avec `WorldConfig::complements` (`Complements::ALL`) et `WorldConfig::site`. Aucun nouvel événement ni nouvelle commande.

## 1. Fenêtre des bouches (`mouth_window`)

Une bouche ne prend qu'une cellule dont le rayon vaut entre **un tiers** et **quatre cinquièmes** du sien. Sous un tiers, la proie n'est ni mangée, ni chassée, ni menacée : l'eau l'écarte. Un géant ne compte plus comme un danger à la naissance d'un tout petit. La nourriture en grains n'est pas concernée. Le repas de naissance donne des proies assez grosses pour la fenêtre.

## 2. Contact sans être avalé (`touch_damage`)

Quand un prédateur (au sens de la fenêtre) touche la membrane du joueur sans l'avaler, le joueur perd **3/20 de sa réserve d'énergie**, une fois par rencontre (au moment de `Touched`). L'énergie ne descend pas sous 0 et ne tue pas. Le frôlement qui suit rend toujours un dixième. Le répit de naissance protège. Les cellules sauvages ne sont pas concernées.

## 3. Surcroît (`surplus_effects`)

Surcroît : un palier gagné non transmis, et au moins la moitié du palier suivant (ou deux paliers d'avance). En plus de la troisième ébauche :
- le corps **traîne** : poussée à 17/20 ;
- il **attire** : les chasseuses le perçoivent et le poursuivent à une distance et demie ;
- il **luit** : affaire de l'affichage.

## 4. Tempéraments (`temperaments`)

Un par espèce sauvage, tiré à la graine (tirage à part, les quatre sont distribués avant de se répéter). Les formes des joueurs restent « ordinaires ».

| Tempérament | Conduite |
|---|---|
| Ordinaire | Comme avant : fuir, chasser, se nourrir |
| Craintif | Fuit d'alarme trois fois plus loin ; ne chasse que de tout près (moitié de la distance) |
| Opportuniste | Prend le plus proche, proie ou grain ; fuit tard (moitié de l'alarme) |
| Embusqué | Reste immobile ; fonce à pleine poussée sur une proie proche ; ne broute que sous un quart d'énergie |
| Grégaire | Rejoint sa semblable la plus proche quand elle s'éloigne, avant de chercher des grains |

## 5. Ébauches nées du vécu (`lived_drafts`)

Depuis la dernière division, on compte les repas, les proies, les frôlements, les contacts subis et les pas passés sous un dixième d'énergie. Chaque ébauche a un poids de 1 plus son score (8 au plus) ; on garde 2 ou 3 ébauches par tirage pondéré **à graine**, sans remise.

| Organite | Score |
|---|---|
| Cornue (digestion) | repas / 10 |
| Battant (nage) | proies + frôlements |
| Braise (effort) | 3 × frôlements + contacts |
| Grenier (réserve) | pas de famine / 30 + 2 × contacts |

Les compteurs repartent à zéro après chaque division.

## 6. Fin de phase et bilan

- **Fin :** le palier transmis à la lignée atteint **6** (quatrième palier, `PHASE_GOAL_TIER`), donc par une division. La simulation ne s'arrête pas.
- **Bilan**, tenu par joueur, toujours (il ne change aucune règle) : durée (figée à la fin), grains mangés par sorte, proies, divisions, organites gardés, morts (pas, espèce du mangeur, paliers perdus), contacts, frôlements.
- **Classement** (décision 23), à afficher seulement entre lignées rivales : descendance vivante 40 %, zones habitées 30 % (découpage 4 × 4), diversité des formes 30 %, chacun rapporté au meilleur. Ni morts infligées, ni rapidité.

## 7. Le site (`site`)

Quatre réglages, neutres par défaut.

| Réglage | Effet |
|---|---|
| Température (50 à 200 %) | Multiplie entretien et digestion : la chaleur affame, le froid économise |
| Lumière (50 à 150 %) | Multiplie les perceptions des cellules sauvages |
| Richesse (25 à 200 %) | Multiplie la quantité de grains et leur repousse |
| Courant | Dérive ajoutée à toutes les cellules, en unités par pas (les grains restent) |

`SiteModifiers::for_site(n)` donne un préréglage provisoire pour les sites 1 à 9 de `monde.md` (0 et au-delà : neutre).

## À brancher (pont, serveur, affichage)

| Besoin | Fonction ou champ public |
|---|---|
| Allumer les règles | `WorldConfig::complements = Complements::ALL` |
| Choisir le site | `WorldConfig::site = SiteModifiers::for_site(n)` |
| Bots et affichage des proies | `rules::too_small(mangeur, proie)`, à combiner avec `rules::can_eat` |
| Perte au contact (HUD) | `rules::touch_cost(capacité)` sur l'événement `Touched` |
| Lueur du surcroît | `World::surplus(joueur) -> bool` |
| Tempérament (carnet, silhouettes) | `World::temperament(espèce) -> Temperament` |
| Raison des ébauches | `World::experience(joueur) -> Option<Experience>` (à lire avant `Divide`) |
| Fin de phase | `World::phase_complete(joueur) -> bool` |
| Bilan | `World::report(joueur) -> Option<Report>` |
| Classement | `World::ranking() -> Vec<(PlayerId, u32)>` (points sur 100) |

## Hors de ce lot

Première mort offerte, choix de la sœur, essoufflement des chasseuses, champs locaux (oxygène, zones, soir), nouveaux organites.

## Rééquilibrage du 22/12/2026 (après l'essai de Tom)

Tom a joué : tout allait trop vite, les poursuivants ne lâchaient jamais, la nourriture manquait, et vers le palier 5 il ne pouvait plus manger certaines cellules ni regagner d'énergie. `RULES_VERSION` passe à 3. Valeurs provisoires, à régler en jouant. Ce qui suit remplace les valeurs correspondantes plus haut.

- **Fenêtre des bouches (§1)** : une proie est « trop petite » sous **un cinquième** du rayon du mangeur (au lieu d'un tiers). Cause du blocage : au palier 5, l'espèce la plus nombreuse devenait impossible à avaler, sans message.
- **Raison du refus** : `World::meal_refusal(mangeur, proie)` rend 1 trop grosse, 2 trop petite, 3 même lignée, 4 protégée à la naissance. L'écran la dit au contact (demande de pont P11).
- **Essoufflement** (n'est plus « hors de ce lot ») : poursuivre la même proie fait baisser la poussée ; après 4 s elle tombe à 60 % pendant 6 s, et une cellule sauvage renonce. Même règle pour les cellules sauvages, les bots et le joueur ; aucun coup de pouce caché. État exposé au joueur : `winded`, `chase` (P12).
- **Rythme** : vitesse du joueur au palier 3 de 75 à 51 µm/s ; grandes cellules 57 → 37, géantes 81 → 45, petites 42 → 32 ; couple de virage 8 → 6 ; traînée qui croît avec la vitesse.
- **Détection d'une proie** : 20 µm + 1 rayon (au lieu de 30 µm + 2 rayons). Fuite des cellules sauvages : poussée 127 → 100.
- **Nourriture** : grains 2 600 → 3 900, repousse 5 → 8 par pas ; part digérée rendue en énergie 1/4 → 1/3 ; le corps digère aussi, en plus des cornues (une recette à une seule petite cornue restait à zéro énergie) ; matière par palier 3 600 → 4 200 × rayon².
- **Premier palier** : attendu entre 15 et 50 s (au lieu de 20 à 40 s).
- **Reste à régler** : durée de l'essoufflement quand c'est le joueur qui chasse, coût de l'effort répété, bots qui ne renoncent pas d'eux-mêmes (`crates/server/src/bot.rs`), énergie par palier sur les sites froids ou pauvres.
