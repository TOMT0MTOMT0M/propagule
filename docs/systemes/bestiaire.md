# Le bestiaire : ce que le joueur a vraiment vu

État au 27/12/2026 : lot B1, la règle et le fichier en Rust, écrits avec leurs essais ; lot B2, la silhouette et la bête en 3D. **Rien en jeu** : personne n'appelle encore ce code (B3), et aucun écran ne l'affiche (B4) ; les deux viennent au lot 2. Règle : [spec 035](../specs/035-bestiaire.md), règles 1 à 17, 20, 26, 27, 32, 34 et 35 ; décision 172. Code : `crates/core_sim/src/bestiary.rs` et `bestiary/save.rs`.

## Ce que ça fait

- **Le regard** (`Gaze`) cumule les relevés envoyés par Godot et rend des signes : regardée, vivante, approchée, à table, humeur. Une espèce est rencontrée après 2 s de regard dans une fenêtre de 10 s. Le compte se fait **par espèce** : une géante déjà connue n'empêche pas une nouvelle d'entrer, et deux bêtes de la même espèce vues ensemble ne comptent pas double.
- **Sans regard** : l'appelant donne lui-même `Sign::Fought` (elle frappe ou tue le joueur, il la tue) ou `Sign::Touched` (il touche son corps mort). L'entrée est immédiate.
- **Ce qui est vu avant la rencontre se garde** : `Gaze::memory` retient vivante, approchée, à table et humeur ; la fiche les reçoit en s'ouvrant.
- **Le voyage** (`Journey`) est un monde : graine, lieu, corps de naissance. Il garde une fiche par espèce, dans l'ordre des rencontres. Redire un signe ne change rien ; `note` dit s'il faut écrire le fichier et s'il faut annoncer une bête.
- **Une espèce est ce que le tirage a demandé** (`Identity`) : numéro, graine demandée, climat, niveau, traits. Un seul qui change, et c'est une autre fiche. Une mère se reconnaît de la même façon.
- **Vue seulement morte** : corps, et approche si l'on reste près. Ni humeur, ni « à table », ni voix. Un seul relevé d'une vivante assez grande à l'écran suffit à lever cela, avant ou après la carcasse.
- **Disparue** : la revoir vivante efface la mention ; une carcasse, non.
- **Deux formes au plus** : la première, et la dernière qui en diffère. Revoir la première ne change rien. Une forme se reconnaît à l'empreinte de son corps (`Meeting::look`), pas à la version du jeu qui l'a écrite. Seul le regard change une forme ; un coup reçu, non.
- **256 fiches au plus** : la suivante est refusée, celles qui sont là se complètent encore.
- **Le fichier ne s'écrase pas** : `Bestiary` tient le voyage ouvert, ou scellé s'il vient d'un jeu plus récent ou d'un autre monde. Scellé, rien ne le change et `save` rend les octets reçus.
- Le bestiaire n'entre pas dans l'empreinte de la simulation et n'influence aucune règle.

## Réglages

Tous au début de `bestiary.rs`, aucun essayé en jeu.

| Constante | Valeur | Sens |
|---|---|---|
| `ENOUGH_MS`, `WINDOW_MS` | 2 000 et 10 000 | regard qu'il faut, et fenêtre où il se cumule |
| `LEAST_PM`, `LEAST_PM_NIGHT` | 30 et 60 | taille à l'écran, en millièmes de sa hauteur ; la nuit commence à `vitals::NIGHT` |
| `NEAR_MM`, `NEAR_ENOUGH_MS` | 12 000 et 3 000 | approchée |
| `MOST_READING_MS` | 500 | un relevé ne compte pas plus : une image gelée n'est pas un regard |
| `MOST_ENTRIES` | 256 | fiches par voyage |

## S'en servir (lot B3)

1. `world_key(graine, lieu, octets du corps de naissance)` nomme le fichier. Donner les octets **tels que la partie les garde** : réécrits dans un autre format, ils donneraient un autre voyage.
2. `Bestiary::open(fichier, graine, lieu, corps de naissance)`. `None` seulement si le fichier **n'existe pas** ; présent mais vide, il est abîmé. Erreur `Damaged` : essayer le `.bak`, puis mettre de côté, puis seulement ouvrir avec `None`.
3. Juste après, lire chaque `Form::sheet` avec `creature_mesh::sheet::Sheet::read`. Si l'une rend `SheetError::Newer`, appeler `seal()`. `is_sealed()` : une phrase, et rien ne s'écrit.
4. Quatre fois par seconde : `Gaze::look(ms écoulées, Clock::time (du pays), bêtes dans le cadre)`, puis `Bestiary::note` pour chaque signe. Un `Gaze` neuf par séance.
5. À chaque `note`, un `Meeting`, aussi pour un coup ou un corps touché :
   - `kind` : `Kind::of(espèce, écart, masse)`. Dans le pont (`godot_bridge/src/herds.rs`), l'espèce est dans la faune de `HerdSim`, l'écart est celui de `gap_at`, la masse est celle du joueur de référence du livre (`Book::player`), **pas** celle du joueur du jour ;
   - `sheet` : `Book::sheet(numéro)` ;
   - `look` : l'empreinte de cette fiche sans son `SPECIES_VERSION` (les octets 2 et 3). Elle se garde dans le fichier : son calcul ne doit plus changer ;
   - `memory` : `Gaze::memory(numéro)`, demandé après `look`.
6. `Sight::comes` : `Beast::comes`, à passer par le pont. `Sight::posture` : celle de `Beast`, telle quelle ; `Posture::Down` vaut une bête morte.
   Le joueur porte partout le même numéro que dans les troupeaux (`Player::id`, `PLAYER` en solo), jamais -1.
7. `Change::Entered` : la phrase et le son ; si deux bêtes entrent ensemble, l'une après l'autre. `Entered` ou `Learned` : le voyage a changé, l'écrire au prochain moment prévu. `Full` : le dire dans l'écran.
8. `set_player` donne la recette du joueur pour sa silhouette.

Pour le menu (B4) : `Header::load` rend clé, graine, lieu, date, joueur et nombre de fiches sans lire les fiches ; `Journey::load` ouvre un voyage en lecture seule, qui ne peut ni changer ni s'écrire.

## La silhouette et la bête en 3D (lot B2)

Deux pièces que l'écran (B4) appelle ; personne ne les appelle encore.

- **La silhouette** : `creature_mesh::outline::outline(&recette, Veils)`, rendue à Godot par `FaunaSim.outline`, dessinée par `godot/creature/outline.gd`. Elle vient de la recette seule : les formes sont celles de la peau (`anatomy::pieces`), lues de profil sur une grille de 176 cases dans la plus grande dimension, puis suivies, allégées et remplies de triangles. Aucune peau n'est construite, et la même recette rend toujours le même contour. Hauteur et longueur sont celles du corps debout, sans aile ni voile. Une aile se montre levée : repliée, de profil, on ne la verrait pas. Une toile plus de cinq fois plus grande que le corps ne se dessine pas (les os seuls). Un corps sans patte est couché, son point le plus bas au sol. **Coût** : 6 à 9 ms par bête, 9 à 22 ms pour la pire (`glider`, `pelican`), sur quatorze bâtis, trois passages, DLL optimisée, machine occupée le 27/12 ; à lire quelques-unes par image, jamais tout un voyage d'un coup.
- **La bête** : `godot/creature/sheet_stage.gd`, un `SubViewportContainer` à fond transparent. Le corps est celui du monde (`locomotion/creature.gd`), dans un monde à lui, à l'origine ; la caméra tourne avec ses lampes. Ordre : silhouette, ébauche, peau entière (règle 46). Un corps se pose caché et ne se montre que quand sa tête tient. Une recette illisible, ou un corps sans patte, rend le signal `refused` (règle 36). Cachée avant la peau entière, la scène abandonne son calcul et le reprend `DELAY` après son retour ; ce qui était déjà montré reste. L'ombre au sol est peinte (une tache sous le corps, une sous chaque pied) : une ombre portée ne se pose pas sur un fond transparent. Limite : Godot coupe la diffusion sous la peau (SSS) dans une vue transparente et le dit une fois au journal ; la chair y est un peu plus mate que dans le monde. Limite : abandonner un calcul en cours (changer de bête, cacher, fermer) attend que son fil s'arrête (`give_up`, `godot_bridge/src/creature.rs`), donc une image de 40 à 170 ms, une fois 630 ms, mesurée le 27/12 sur une machine occupée. Reste à faire : les bêtes ailées (`soarer`, `glider`) n'ont été vues que sur une planche, arrêtées, de profil et de trois quarts ; à revoir en mouvement et par le `juge` ; et les pieds du `scorpion` touchent le bas de l'image.

| Constante de `sheet_stage.gd` | Valeur | Sens |
|---|---|---|
| `TURN`, `REST` | 40 s le tour, 5 s | règle 41 |
| `DELAY` | 0,12 s | feuilleter plus vite ne lance aucun calcul |
| `SETTLE`, `SETTLE_MOST`, `CALM`, `CALM_STEPS` | 48, 240, 0,4 %, 16 | pas cachés, et ce qu'on appelle une tête qui tient |

Preuve : `cargo test -p creature_mesh --test outline`, et `trial` de `sheet_stage.gd`, sans fenêtre (`SHEET: PASS`). `trial` montre chaque bête, puis cache, change et ferme en plein calcul sur des corps jamais bâtis, et imprime la plus longue image. Le contour a la hauteur et la longueur des os à 5 % ; seule exception, le garrot : la chair du dos dépasse la plus haute vertèbre, d'un demi-rayon au plus (24 corps bas et massifs sur 104). Un bâti neuf s'ajoute à la liste `BREEDS` de `tests/outline.rs`.

## Le fichier

En-tête, fiches, somme de contrôle ; tout en petit-boutiste, détaillé en tête de `bestiary/save.rs`. Une fiche fait 129 octets avec un nom de huit lettres et une forme, plus la fiche d'espèce, que `core_sim` copie sans la lire ; une seconde forme en ajoute 10, plus la sienne.

- Somme fausse, marque absente : `Damaged`, sans paniquer.
- Somme et en-tête justes, contenu inconnu ou impossible : `Newer`. Rien n'est lu à peu près : ce qui se lit se récrit au bit près, sinon le voyage se refuse.
- Un régime, un tempérament ou un bit de plus, ou un changement de ce qui reconnaît une espèce, demande d'augmenter `ENTRY_VERSION` et de garder la lecture de l'ancienne.

## Limites

- **Une fiche dépend encore du cran du joueur** : l'écart entre dans ce qui reconnaît une espèce (`Identity`). À trancher avant B6 ; avis de la direction : la fiche garde l'espèce, l'écart n'est qu'un texte du moment.
- **Une carcasse mangée n'apprend rien** : aucune posture ne montre une chasseuse ou une charognarde à table sur un corps mort. Boire non plus.
- **Le temps de regard ne se garde pas** d'une séance à l'autre, ni ce qui a été vu avant la rencontre.
- L'herbe et les buissons ne cachent rien (règle 2).
- L'espèce du joueur n'a pas de fiche (règle 16) : à l'appelant de ne pas la donner.

## Preuve

`cargo test -p core_sim --test bestiary`. Un voyage de version 1 et une clé de monde sont figés dans l'essai (`JOURNEY_V1`, `LAKE_KEY`) ; ils ont été calculés hors du jeu, d'après le format écrit.
