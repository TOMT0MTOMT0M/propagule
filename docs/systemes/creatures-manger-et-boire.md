# Manger et boire : le geste et la peau

Spec 015, lot 3. Références : `docs/references/manger-et-boire.md`. La pose (bouche amenée à la cible) est dans `rig.gd` et `creature_mesh::rig`.

## Appeler

- `creature.feed(kind, at)` à chaque image tant que l'action dure ; `kind` : `&"tendre"`, `&"dur"`, `&"chair"`, `&"eau"` ; `at` : point visé dans le monde.
- `creature.stop_feeding()` : finit la mastication, relève la tête.
- Le corps fait lui-même ses petits pas : avant, côté, recul, cap gardé, à 45 % de la marche. Il se tourne d'abord si la cible est à plus de 60° et hors de sous son ventre. L'appelant laisse `wish` nul ; un ordre de marche arrête ces pas.
- `creature.feed_step()` : direction (x, z) où l'appelant doit mener le corps ; nulle quand le corps s'en charge. Non nulle seulement si la place est à plus d'une longueur de corps du début de la prise, derrière une marche (30 % de la hanche) ou dans l'eau profonde (35 %).
- `creature.feed_spot(near)` : le point le plus proche de `near`, même hauteur, que la bouche atteint sans bouger les pieds de plus d'un quart de hauteur de hanche. `near` si cette hauteur est hors d'atteinte.
- `creature.fed(step, at)` : `bite`, `chew`, `lap`, `swallow`, `lift`, `miss`. `bite` et `lap` seulement au contact. `miss` : il a renoncé ; il surveille, puis réessaie.
- Avec un pont sans `BodyRig.reach`, seule la tête baisse par le regard, sans signal. Avec un pont sans `foresee`, il n'y a pas de petits pas.

## États (`godot/locomotion/feeding.gd`)

- Avant de descendre : regard, mise en place (pas ou demi-tour), appuis (un corps haut perché écarte ses pattes avant, 4 s au plus).
- Renoncement : si l'écart (ou le chemin restant) ne diminue plus pendant 1,2 s, bouche fermée, tête relevée, `miss`. La bouche ne s'ouvre qu'à moins de 25 % de hanche de sa cible.
- Manger : regard, descente en cloche, contact (0,16 s), prise, traction, tête relevée, mastications, déglutition, surveillance, puis reprise.
- Boire : regard, descente, contact, lapement (3 à 12 coups), déglutition, tête relevée, surveillance, puis reprise. Avec un siphon : 2 à 4 gorgées aspirées à la place du lapement.
- Le temps avance à pas fixe de 1/120 s ; l'irrégularité (±10 %) vient d'un tirage à graine fixe par corps.

## Réglages

| Réglage | Valeur |
|---|---|
| Contact | 3 cm, ou 2 % de la hauteur de hanche |
| Lapement | 4,6 × M^-0,18 Hz, borné 1,5 à 5 (M en kg) |
| Mastication | 1,2 × (M/500)^-0,2 Hz, borné 0,7 à 5 |
| Hochement en buvant | 5 % de la hanche à chaque coup de langue, bouche visée 1 cm sous la surface, gorgée à chaque coup |
| Remontée | 1,05 × √trajet de la descente, au moins 0,31 × M^0,17 s |
| Descente | 1,0 × √distance (m) en s, borné 0,45 à 1,8 |
| Traction | 0,32 s, 7 % de la hanche ; chair : 0,9 s, 14 %, secousse amortie |
| Mastications par bouchée | tendre 2 à 4, dur 5 à 8, chair 2 à 3 |
| Déglutition | longueur du cou / 0,4 m/s, borné 0,4 à 1,2 s |
| Place cherchée | tous les 4 % de hanche le long du cap ; au bord de ce qui est atteint en avançant, 16 % plus loin en reculant, au milieu si la zone est étroite ou si les pattes s'écartent |
| Renoncement | 1,2 s sans gagner 0,4 % de hanche |

## Peau (`skin.gdshader`, `living_skin.gd`)

- Mâchoire sans os : les sommets sous la fente, devant la charnière et portés par l'os de la bouche tournent (24° au plus, 13° si des organes pendent près de la bouche) et glissent de côté (10 % de la longueur de bouche). L'intérieur s'assombrit.
- Gorgée : renflement sous la gorge, de la tête au poitrail, 45 % du rayon mesuré de l'os.
- Un siphon n'a pas de mâchoire.

## Limites

- La peau n'est pas fendue : la gueule ouverte est une surface étirée et sombre, sans dents ni langue.
- Barbillons et poche à la gorge ne suivent ni la mâchoire ni le renflement.
- Échasses : pattes avant écartées, genoux au-dessus des épaules, la silhouette tient plus de l'araignée que de la girafe (cou trop court). En chemin la cuisse passe par l'horizontale ; pour une prise à mi-hauteur (chair) elle y reste. La cheville est à 21 % de la hanche : c'est la longueur de son métapode.
- Dalle : tête basse avant la descente, un rayon au repos peut frôler ou piquer une pente (4 cm) ; ouvert, jamais.
- Les petits pas ne connaissent que le sol et l'eau : ni obstacle ni autre corps. Bloqué, le corps renonce.
- Le siphon n'a été vu sur aucun corps.

## Sur la rive (`godot/shore/shore_feeding.gd`)

- La rive choisit le point visé et fait les sons ; l'approche, les pas et le renoncement sont ceux de la créature. Elle ne mène le corps que si `feed_step()` le demande.
- Plante : parmi 96 sommets du maillage sous 50 cm, celui que la bouche approche le plus sans bouger les pieds (`rig.foresee`), sinon celui que désigne `feed_spot`.
- `miss` : « Trop loin : approche ta bouche », le point est écarté et la créature réessaie ; après deux ratés la tête se relève jusqu'à ce qu'on relâche. La règle compte à son rythme, geste abouti ou non : ce qu'elle a compté s'entend toujours.
- Tubercule : à la prise il reste en travers de la gueule (`shore_mounds.gd`), raccourcit à chaque mastication, disparaît à la déglutition (14 s au plus).
- Motte creusée : un maillage par trou, posé sommet par sommet sur le sol ; cuvette, bourrelet, déblais d'un côté, mottes de 6 à 34 mm de rayon.
- Première prise, hip 36 cm, plante à portée de bouche (temps de jeu, 480×270) : médiane 1,27 s, pire 2,23 s sur 9 prises, un dixième repas raté. Avant : 8 prises sur 10, médiane 1,86 s, pire 2,31 s. Quand il faut des pas (corps 0 à 40 cm plus loin) : 2,37 s de médiane, 2,87 s au pire (avant 2,33 et 3,02).
- Sous 1,2 s il faudrait raccourcir le regard de la première prise (`feeding.gd`, `State.LOOK`, 0,38 s).
- Boire : sur quatre approches du banc, la gueule n'a lapé aucune fois, avant comme après ce changement. Cause non cherchée.

## Film

`--cut=meal` de `locomotion/film.tscn` : quadrupède, échasses et dalle mangent puis boivent ; puis le quadrupède recule vers une cible sous lui et renonce à une cible trop haute. Lignes `MESURE` du journal : genou, cheville, segments, glissement, pas, organes de la tête.
- Pousser le stick interrompt le repas. Interrompu à la descente : la bouche bouge de 3 cm par image au plus (5 cm en marchant sans repas). Pas mesuré pendant la mastication.
- Le tubercule pend sous le menton plus qu'il n'est serré entre les mâchoires.
