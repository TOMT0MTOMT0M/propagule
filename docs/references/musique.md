# Musique : le motif et son usage (décision 50)

**En partie dépassé (22/12/2026)** : la notation du motif reste valable ; les scènes, les signatures (il y en a trois de plus) et les démos sont décrites dans [son/musique.md](../son/musique.md).

## Notation du motif
Ré, 72 à la noire, 4/4, deux mesures. Ré4 (noire pointée), mi4 (croche), si4 (blanche), la4 (ronde).
Demi-tons depuis le ré : 0, +2, +9, +7. Ni tierce ni septième : il se recolore (fa dièse en vol). Source : `godot/audio/music/motif.gd`.

| Variante | Notes | Où |
|---|---|---|
| Germe | ré, puis ré mi (timbre d'eau) | goutte, cellule |
| Complet | ré mi si la | menu, sortie de l'eau, jour |
| Ombre | ré mi si bémol la, deux fois plus lent | nuit |
| Coupé | ré mi au bois | danger |
| Brisé | ré mi la grave, sans quatrième note | mort |
| Résolu | motif puis ré aigu | aube (et vol) |

Signatures (1,9 s) : organite mi-si (verre), division ré qui devient ré-mi-si (eau), dépôt le motif vite au bois, nuit passée si-la-ré (harpe). La créature chante le motif à l'aube (voix « motif »).

Instruments, tous calculés : corde pincée, corde frottée à guide d'onde, souffle, lame de bois, bol de verre, peau, goutte.
Démos : `godot --headless --path godot --script res://audio/music/render.gd -- --out=<dossier>`.
Personne n'a encore écouté : niveaux et hauteurs vérifiés par analyse seulement.
