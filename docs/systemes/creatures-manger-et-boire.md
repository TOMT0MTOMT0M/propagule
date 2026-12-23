# Manger et boire : le geste et la peau

Spec 015, lot 3. Références : `docs/references/manger-et-boire.md`. La pose (bouche amenée à la cible) est dans `rig.gd` et `creature_mesh::rig`.

## Appeler

- `creature.feed(kind, at)` à chaque image tant que l'action dure ; `kind` : `&"tendre"`, `&"dur"`, `&"chair"`, `&"eau"` ; `at` : point visé dans le monde.
- `creature.stop_feeding()` : finit la mastication, relève la tête.
- `creature.feed_step()` : direction (x, z) du pas à faire, nulle si la bouche touche. L'appelant déplace le corps.
- `creature.fed(step, at)` : `bite`, `chew`, `lap`, `swallow`, `lift`. `bite` et `lap` seulement au contact.
- Avec un pont sans `BodyRig.reach`, seule la tête baisse par le regard, sans signal.

## États (`godot/locomotion/feeding.gd`)

- Manger : regard, descente en cloche, contact (0,16 s), prise, traction, tête relevée, mastications, déglutition, surveillance, puis reprise.
- Boire : regard, descente, contact, lapement (3 à 12 coups), déglutition, tête relevée, surveillance, puis reprise. Avec un siphon : 2 à 4 gorgées aspirées à la place du lapement.
- Le temps avance à pas fixe de 1/120 s ; l'irrégularité (±10 %) vient d'un tirage à graine fixe par corps.

## Réglages

| Réglage | Valeur |
|---|---|
| Contact | 3 cm, ou 2 % de la hauteur de hanche |
| Lapement | 4,6 × M^-0,18 Hz, borné 1,5 à 5 (M en kg) |
| Mastication | 1,2 × (M/500)^-0,2 Hz, borné 0,7 à 5 |
| Descente | 1,0 × √distance (m) en s, borné 0,45 à 1,8 |
| Traction | 0,32 s, 7 % de la hanche ; chair : 0,9 s, 14 %, secousse amortie |
| Mastications par bouchée | tendre 2 à 4, dur 5 à 8, chair 2 à 3 |
| Déglutition | longueur du cou / 0,4 m/s, borné 0,4 à 1,2 s |
| Pas demandé | après 0,35 s sans contact, si l'écart à plat dépasse 80 % du seuil |

## Peau (`skin.gdshader`, `living_skin.gd`)

- Mâchoire sans os : les sommets sous la fente, devant la charnière et portés par l'os de la bouche tournent (24° au plus, 13° si des organes pendent près de la bouche) et glissent de côté (10 % de la longueur de bouche). L'intérieur s'assombrit.
- Gorgée : renflement sous la gorge, de la tête au poitrail, 45 % du rayon mesuré de l'os.
- Un siphon n'a pas de mâchoire.

## Limites

- La peau n'est pas fendue : la gueule ouverte est une surface étirée et sombre, sans dents ni langue.
- Barbillons et poche à la gorge ne suivent ni la mâchoire ni le renflement.
- Échasses : pour boire au ras du sol, les pattes avant se couchent presque à plat, contorsion peu crédible à reprendre (avancer davantage, ou écarter les pattes comme une girafe).
- Dalle : les rayons de la tête cachent la bouche, la prise ne se lit pas de près.
- La bouche n'atteint le sol que 5 à 40 cm plus près du corps que sa place au repos : l'appelant doit suivre `feed_step()`, reculer compris. Si le corps ne bouge pas, le geste attend gueule ouverte.
- **Pas branché sur la rive** : rien n'appelle encore `feed`. Le siphon n'a été vu sur aucun corps ; `BodyRig.reach` n'a jamais été appelé depuis Godot (DLL à refaire).

## Film

`--cut=meal` de `locomotion/film.tscn` : quadrupède, échasses et dalle mangent puis boivent.
