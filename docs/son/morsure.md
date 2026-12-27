# La morsure

Mis à jour le 27/12/2026. Règles : [spec 026](../specs/026-vivre-dans-le-monde-ouvert.md), 18 à 40 ; [spec 034](../specs/034-corps-mort.md) pour la chute. Retour à [la vue d'ensemble](README.md).

`godot/audio/ambience/bite_sound.gd` fait entendre les contacts d'une morsure dans le monde ouvert : la nôtre, celle qu'on reçoit, celle des autres. L'image ne montre ni sang, ni éclair, ni chiffre : le son est donc ce qui dit au joueur s'il doit insister, attendre ou renoncer. Les recettes sont à part, dans `bite_voices.gd` : régler un niveau dans le nœud ne recalcule donc aucun son. **Personne ne l'a écouté**, et rien ne l'appelle encore dans le jeu.

## Ce qu'on entend

| Issue | Ce qu'elle dit | Le son | D'où il vient |
|---|---|---|---|
| `missed` | rien touché | un claquement clair, puis l'air que la gueule chasse en se fermant | dents sur dents : le choc dure moins de 10 ms [1] ; le souffle qui suit est un choix |
| `too_strong` | inutile d'insister | un coup sec et dur, puis un petit rebond | les dents butent sur une masse qui ne cède pas : la mâchoire rebondit |
| `struggling` | pas maintenant | aucun choc : un frottement qui enfle et monte, avec des accrocs jamais réguliers | la peau colle aux dents, lâche, colle encore |
| `wounded` | la prise tient | un coup mat, éteint en 30 ms, une tension à peine audible, puis, à 0,24 s, les dents qui ressortent | la chair amortit ; la peau ne se déchire pas, ses fibres se redressent et résistent [2] |
| `killed` | c'est fini | le même coup, puis la masse de chair qui s'affaisse 0,1 s après, et rien ne lâche | la fin change, pas la violence |

- **Aucun sang** : pas de déchirure, d'os ni de liquide. L'étude [2] le justifie : une entaille dans la peau s'arrondit au lieu de courir.
- **De la chair, pas un tambour** : prise, poids, choc reçu et chute sont des bruits larges et très courts (`_flesh`), sans aucun sinus. Un seul sinus amorti y portait 73 à 88 % de l'énergie dans un tiers d'octave ; la pâte frappée et les corps qui tombent, enregistrés, en ont 11 à 30 %.
- **La réussite s'entend plus fort que l'échec** : tué, blessé, puis les autres, à toutes les masses.
- **Les coups des autres** : 5 dB de moins (`OTHERS_DB`), en plus de la distance.
- **Une plaie rouverte** sonne comme `wounded` (quatre variantes, jamais deux fois la même de suite).
- **L'élan** (`lunge`), à l'appui : un peu d'air, fini avant que la gueule puisse prendre (0,10 s).
- **Mordu, on entend de dedans** : le même événement, un peu plus grave, aigus coupés à 1 300 Hz. Notre tronc n'est secoué que si la gueule a pris : le choc est presque absent de `too_strong` et de `struggling`. Le côté d'où vient le coup reste sensible.
- **La chute** : l'épaule, le tronc, puis la tête, sans rebond ; le pas du sol, plus bas ; et, si la bête était lancée, le flanc qui freine sur l'herbe, les grains ou la pierre. Dans l'eau, le clapot sans la glisse.
- **La bouchée** : `bite_chair` et `chew_chair` de la rive, sans goutte ni bulle depuis le 27/12/2026 ; pour une charognarde, le nœud pose `bite_chair` à sa place, sans la faire mâcher.
- **La voix a sa place** : passé 80 ms, le contact quitte la bande de 120 à 800 Hz, pour le cri de douleur. Seule exception, `killed`, dont la fin tient dans cette bande : la bête est morte.
- **Rien ne déborde** : un nouvel élan éteint ce qui restait du même corps.

## Appeler

| Appel | Quand |
|---|---|
| `setup(ambience, me)` | une fois ; `me` : notre numéro dans la simulation |
| `lunge(by, kg, at)` | à l'appui, si la règle accepte |
| `bite(outcome, by, on, by_kg, on_kg, at, force, hide)` | quand la règle rend l'issue ; un nom de `OUTCOMES`. Raté du joueur : quand ses dents se touchent |
| `fall(id, kg, ground, glide, at, after)` | une bête tuée touche le sol, à `glide` m/s |
| `mouthful(by, kg, at)` | une bouchée de carcasse |
| `follow(delta, ear)` | à chaque image ; `open_world_sound.gd` le fait déjà, depuis la caméra |
| `moved(by)`, `clear()` | l'origine se rapproche ; voyage |
| signal `heard(kind, by, on, at, db, own)` | un son part, pour les preuves |

**Le raté du joueur** part sur `snapped` (`world/open_jaws.gd`), 0,04 à 0,05 s après l'issue, pour tomber avec l'image. `snapped` part pour toute morsure, prise comprise : l'appelant garde l'issue en attente et ne sonne que si c'était un raté, sans quoi chaque prise sonnerait deux fois. Si `snapped` ne vient jamais (corps changé, voyage), c'est le silence, et l'attente s'efface au voyage ou à l'appui suivant. Les quatre autres issues, et le raté des bêtes, sonnent sur l'issue.

Masses en kg, places en mètres, `force` et `hide` de 0 à 1. `hide` (la peau, de nue à cuirassée) colore le son et ne change jamais l'issue entendue. La simulation ne le rend pas encore à Godot : 0 par défaut.

Notre corps a trois voix, sur `WorldMoves` ; la plus éteinte cède. Les autres en ont quatre, `WorldHerdBite0..3`, vers `WorldHerdSteps` : même limiteur, même portée et même recul devant un cri que leurs pas.

## Régler

En tête de `bite_sound.gd` : `LEVELS` (dB par son), `SOFT_DB` (force nulle), `OTHERS_DB` (coups où nous ne sommes pas), `HEFT_DB` et `FALL_HEFT_DB` (dB par décade de masse), `FLESH_PITCH` et `TEETH_PITCH` (hauteur du plus lourd au plus léger), `RELEASE_S`, `INSIDE_HZ`, `JOLT_DB` (choc de notre corps, par issue). Les timbres sont dans `bite_voices.gd` ; y toucher fait refaire le cache d'ambiance. `DRAWS` y fixe le tirage de deux familles : un bruit de 10 ms peut, par hasard, tomber sur une note. Si une recette de chair change, relancer la mesure et, si `TIMBRE` échoue, prendre un autre nombre. Les dents changent peu avec la masse, exprès : une issue doit se reconnaître chez un corps de 4 kg comme chez un de 230 kg.

## Mesures

Rendu du moteur, le 27/12/2026, remonté hors ligne avec les niveaux, les hauteurs, les retards et les filtres des bus. Sur les 200 premières millisecondes : médiane, puis bornes sur 128 cas (quatre masses de 4 à 230 kg pour chacun des deux corps, peau nue ou cuirassée, quatre variantes).

| Issue | Attaque (ms) | Centre du spectre (Hz) | Tiers d'octave le plus fort (% de l'énergie) | Reste de 80 à 230 ms (dB sous la crête) | Force à l'oreille (LUFS sur 125 ms) |
|---|---|---|---|---|---|
| `missed` | 3 | 2 330 (1 910 à 2 722) | 46 | -39 | -26,5 |
| `too_strong` | 3 (3 à 4) | 660 (527 à 815) | 70 | -64 | -26,6 |
| `struggling` | **72** (56 à 99) | 1 721 (1 535 à 2 004) | 31 | -8 | -25,5 |
| `wounded` | 7 (4 à 14) | 348 (245 à 493) | 22 (15 à 23) | -31 | -24,2 |
| `killed` | 4 (3 à 12) | 299 (220 à 408) | 19 (15 à 26) | **-13** | -21,6 |

**« Trop forte » contre « se débat »**, dans le pire des cas (toutes masses, peaux et variantes croisées) : l'attaque est au moins **9 fois** plus lente, l'instant moyen 2,8 fois plus tardif et le centre 1,9 fois plus haut. Les trois indices vont ensemble, dans le même sens.

Pire cas des autres paires, sur leur meilleur indice : `missed` et `too_strong`, centre à un rapport de 2,3 ; `too_strong` et `wounded`, une note contre un coup mat (tiers d'octave le plus fort, rapport de 2,9 ; leurs centres, eux, peuvent se toucher) ; `wounded` et `killed`, 15 dB sur la fin (même début, c'est voulu) ; `too_strong` et `killed`, 16 dB sur la fin ; les autres, un rapport de 3,9 ou plus.

- **Matière** : prise, poids, choc et chute portent 80 % de leur énergie sur 2,4 octaves au moins, et 24 % au plus dans un tiers d'octave ; reçus, 1,8 octave et 35 % au pire. Variantes recalées en hauteur : 0,60 de ressemblance au plus.
- **Forces** : à masses égales, `killed` reste au moins 0,7 dB au-dessus de `wounded`, et `wounded` 0,7 dB au-dessus des autres (moyenne des variantes). Le hasard de ±1 dB par coup peut donc inverser deux coups isolés chez les plus gros.
- **Frottement** : l'enveloppe de `struggling` s'écarte d'elle-même lissée de 0,30 à 0,37 ; l'élan, de l'air, de 0,15 à 0,17.
- **Vu de dedans**, « trop forte » et « se débat » restent séparées (19 dB sur la fin au pire) ; `wounded` et `killed`, 10 dB sur la fin ; `too_strong` et une prise ne se séparent plus que par la note (rapport de 1,8 au pire).
- **Petite enceinte** (rien sous 150 Hz) : `killed` perd 1,8 dB (3 au pire) et garde sa fin, à -11 dB de sa crête, contre -30 pour `wounded`.
- **Dans le vent et la pluie** (vent à mi-force, puis avec une averse, en prairie ; joueur de 18 kg contre 4 à 230 kg). Ce qui dépasse du fond dans le meilleur tiers d'octave, sur 125 ms, médiane et pire cas en dB :

| Fond | `missed` | `too_strong` | `struggling` | `wounded` | `killed` |
|---|---|---|---|---|---|
| vent, forêt | 9 (7) | 23 (20) | 9 (7) | 23 (20) | 27 (24) |
| vent, prairie | 11 (11) | 18 (16) | 8 (6) | 17 (13) | 21 (18) |
| averse, prairie | 6 (3) | 14 (13) | 5 (3) | 13 (10) | 19 (16) |

- **Bande de la voix** (120 à 800 Hz), de 80 à 230 ms après le choc, sous la crête du même son : `too_strong` -40 dB, `wounded` -31, `struggling` -22, `killed` **-9**.
- **Débordement** : la plus longue issue finit 0,40 s après le contact ; la gueule peut resservir 0,6 s après, au plus tôt. Le raté du joueur part au plus tard vers 0,35 s et finit avant 0,5 s.
- **Élan** : fini en 80 ms, 18 dB sous le contact.
- **Variantes** : même graine, mêmes échantillons ; deux variantes ne sont jamais identiques (corrélation de 0,67 au plus, entre deux butées).
- **Chute**, de 4 à 230 kg : de -32 à -22 dBFS sur 125 ms, centre de 600 à 340 Hz dans l'herbe, 0,82 s au plus, dans l'eau. Repère : un pas de 18 kg dans l'herbe est à -38.
- **Dans le moteur** (extrait, 33 appels) : tout sort, du bon côté. Une prise à 13 m par une bête de 60 kg s'entend 6 à 8 dB sous la nôtre. L'extrait finit par une prise dans le vent, une bête qui marche à côté.

## Refaire la preuve

Sans fenêtre :

```bash
godot --headless --path godot -s res://audio/ambience/bite_proof.gd -- --out=<dossier>
godot --headless --path godot -s res://audio/ambience/bite_proof.gd -- --beds --out=<dossier>  # une fois
python godot/audio/ambience/bite_measure.py <dossier>
python godot/audio/ambience/bite_measure.py ordre
```

La mesure échoue, code de sortie compris, si l'une de ces cibles tombe : `TIMBRE` (80 % de l'énergie sur 1,5 octave au moins, 40 % au plus dans un tiers d'octave, variantes à moins de 0,7 de ressemblance une fois recalées en hauteur), `ORDRE DES FORCES`, `FROTTEMENT` (accrocs de « se débat » au-dessus de ceux de l'élan). `ordre` compare `OUTCOMES` à `Outcome` dans `hunt.rs` et échoue s'ils diffèrent ; la mesure complète commence par là. Sans les fonds, le tableau du vent manque.

## Limites

- Jamais écouté, jamais essayé en jeu. Mesuré contre le vent et une averse, pas contre les cris, la mer ni un orage.
- **Être mordu s'entend moins que mordre** (juge, 27/12 : -27,5 et -26,1 LUFS reçus, contre -24,9 et -23,1 donnés) : poussé d'un côté, le coup reçu bute sur le plafond du bus. À corriger d'abord, par `INSIDE_PAN` et une crête plus douce ; réglage en cours.
- L'ordre des forces tient en moyenne, pas à chaque coup : environ un couple sur cinq s'inverse. Le timbre dit l'issue, le niveau ne fait qu'appuyer.
- Un corps de 60 kg et un de 230 kg tombent presque pareil : le plafond du bus efface la masse.
- Dans le vent, la fin de `wounded` (les dents qui ressortent) disparaît : il ne reste que le choc.
- `missed` et `struggling` sont les plus fragiles sous l'averse : 3 dB au-dessus du fond au pire. C'est le prix de l'ordre des forces.
- La fin de `killed` occupe la bande de la voix. Si un cri d'agonie doit partir au même moment, baisser `poids` dans `LEVELS`.
- L'attente du raté (voir « Appeler ») est écrite pour l'appelant, pas encore essayée en jeu.

## Sources

1. Son du contact entre les dents (gnathosonie), chez l'humain : un choc franc est simple et dure moins de 10 ms, un contact glissé dure plus longtemps. [Journal of the Japanese Society of Periodontology, 24-3](https://www.jstage.jst.go.jp/article/perio1968/24/3/24_3_456/_article/-char/en), [Japanese Journal of Pediatric Dentistry, 30-1](https://www.jstage.jst.go.jp/article/jspd1963/30/1/30_164/_article/-char/en).
2. Résistance de la peau à la déchirure : [Nature Communications, 2015, ncomms7649](https://www.nature.com/articles/ncomms7649).

Lu dans des résumés, pas dans les articles entiers. Aucune mesure publiée n'a été trouvée du claquement de mâchoires d'un animal terrestre dans l'air, ni du son d'une morsure dans la chair : les fréquences d'ici sont des choix, calés sur ces durées et sur les gestes de la rive.
