# La morsure

Mis à jour le 1/01/2027. Règles : [spec 026](../specs/026-vivre-dans-le-monde-ouvert.md), 18 à 40 ; [spec 034](../specs/034-corps-mort.md) pour la chute. Retour à [la vue d'ensemble](README.md).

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
- **La réussite s'entend plus fort que l'échec** : tué, blessé, puis les autres, à toutes les masses devant le plafond du bus (voir « Limites » pour les plus lourds).
- **Les coups des autres** : 5 dB de moins (`OTHERS_DB`), en plus de la distance.
- **Une plaie rouverte** sonne comme `wounded` (quatre variantes, jamais deux fois la même de suite).
- **L'élan** (`lunge`), à l'appui : un peu d'air, fini avant que la gueule puisse prendre (0,10 s).
- **Mordu, on entend de dedans** : le même événement, un peu plus grave, aigus coupés à 1 300 Hz. Notre tronc n'est secoué que si la gueule a pris : le choc est presque absent de `too_strong` et de `struggling`. Dans `wounded`, il porte le coup, 10 ms après les dents, et la gueule passe derrière ; dans `killed`, c'est l'inverse, pour que le poids qui s'affaisse s'entende (`INSIDE_DB`, `JOLT_DB`). Le côté d'où vient le coup reste sensible (`INSIDE_PAN`).
- **La chute** : l'épaule, le tronc, puis la tête, sans rebond, de plus en plus grave avec la masse ; le pas du sol, plus bas ; et, si la bête était lancée, le flanc qui freine sur l'herbe, les grains ou la pierre. Dans l'eau, le clapot sans la glisse.
- **La bouchée** : `bite_chair` et `chew_chair` de la rive, sans goutte ni bulle depuis le 27/12/2026 ; pour une charognarde, le nœud pose `bite_chair` à sa place, sans la faire mâcher. Une prise comptée en à-coups (spec 054) la remplace : voir « La carcasse qu'on mange ».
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

En tête de `bite_sound.gd` : `LEVELS` (dB par son), `SOFT_DB` (force nulle), `OTHERS_DB` (coups où nous ne sommes pas), `HEFT_DB` et `FALL_HEFT_DB` (dB par décade de masse), `FLESH_PITCH`, `TEETH_PITCH` et `FALL_PITCH` (hauteur du plus lourd au plus léger), `RELEASE_S`, `INSIDE_HZ`, `INSIDE_DB`, `INSIDE_PAN`, `JOLT_DB` (choc de notre corps, par issue), `OUTCOME_JITTER_DB` (hasard d'une issue, ±0,5 dB). Le bus plafonne à -12 dBFS (`World.MOVE_CEILING_DB`) : passé là, monter un niveau n'ajoute presque rien, il faut une crête plus douce. Les timbres sont dans `bite_voices.gd` ; y toucher fait refaire le cache d'ambiance. La crête y est réglée variante par variante pour `prise`, `poids` et `derobe`, afin que toutes portent autant. `DRAWS` y fixe le tirage de deux familles : un bruit de 10 ms peut, par hasard, tomber sur une note. Si une recette de chair change, relancer la mesure et, si `TIMBRE` échoue, prendre un autre nombre. Les dents changent peu avec la masse, exprès : une issue doit se reconnaître chez un corps de 4 kg comme chez un de 230 kg.

## Mesures

Rendu du moteur, le 27/12/2026, remonté hors ligne avec les niveaux, les hauteurs, les retards et les filtres des bus. Sur les 200 premières millisecondes : médiane, puis bornes sur 128 cas (quatre masses de 4 à 230 kg pour chacun des deux corps, peau nue ou cuirassée, quatre variantes).

| Issue | Attaque (ms) | Centre du spectre (Hz) | Tiers d'octave le plus fort (% de l'énergie) | Reste de 80 à 230 ms (dB sous la crête) | Force à l'oreille, peau nue (LUFS sur 125 ms, devant le plafond du bus) |
|---|---|---|---|---|---|
| `missed` | 3 | 2 330 (1 910 à 2 722) | 46 | -39 | -25,4 |
| `too_strong` | 3 (3 à 4) | 660 (527 à 815) | 70 | -64 | -26,6 |
| `struggling` | **72** (56 à 99) | 1 721 (1 535 à 2 004) | 31 | -8 | -23,0 |
| `wounded` | 8 (4 à 15) | 359 (246 à 487) | 20 (14 à 25) | -31 | -21,2 |
| `killed` | 4 (3 à 13) | 319 (244 à 431) | 18 (15 à 22) | **-9** | -18,3 |

**« Trop forte » contre « se débat »**, dans le pire des cas (toutes masses, peaux et variantes croisées) : l'attaque est au moins **9 fois** plus lente, l'instant moyen 2,8 fois plus tardif et le centre 1,9 fois plus haut. Les trois indices vont ensemble, dans le même sens.

Pire cas des autres paires, sur leur meilleur indice : `missed` et `too_strong`, centre à un rapport de 2,3 ; `too_strong` et `wounded`, une note contre un coup mat (tiers d'octave le plus fort, rapport de 2,7 ; leurs centres, eux, peuvent se toucher) ; `wounded` et `killed`, 18 dB sur la fin (même début, c'est voulu) ; `too_strong` et `killed`, 19 dB sur la fin ; les autres, un rapport de 3,9 ou plus.

- **Matière** : prise, poids, choc et chute portent 80 % de leur énergie sur 2,4 octaves au moins, et 25 % au plus dans un tiers d'octave ; reçus, 2,1 octaves et 34 % au pire. Variantes recalées en hauteur : 0,52 de ressemblance au plus.
- **Forces**, les deux oreilles comptées à part, à masses égales : `killed` reste au moins 2,3 dB au-dessus de `wounded`, et `wounded` 1,1 dB au-dessus des autres. Les quatre `prise` portent autant à 0,1 dB près (2,5 avant), comme les quatre `derobe` (3,0 avant). Pour une gueule de 18 kg, à la sortie du bus et variante contre variante, il reste 2,3 et 1,1 dB au pire : le hasard de ±0,5 dB n'inverse donc plus deux coups.
- **Frottement** : l'enveloppe de `struggling` s'écarte d'elle-même lissée de 0,30 à 0,37 ; l'élan, de l'air, de 0,15 à 0,17.
- **Vu de dedans**, « trop forte » et « se débat » restent séparées (12 dB sur la fin au pire). `wounded` et `killed`, reçus par un corps de 18 kg, gardent 17 dB sur la fin. `too_strong` et `wounded` se séparent par la note (deux tiers de l'énergie dans un tiers d'octave, contre un quart), l'attaque (3 ms contre 18) et 3,7 dB de moins au pire.
- **Être mordu contre mordre**, à la sortie du bus, joueur de 18 kg : -21,6 à -19,8 LUFS reçus d'une bête de 18 à 230 kg, contre -22,5 à -22,0 pour notre `wounded` sur elle. Dans l'extrait : -21,9 (`wounded`) et -22,4 (`killed`) reçus, -23,9 donné ; avant, -27,0 et -25,6 reçus.
- **Petite enceinte** (rien sous 150 Hz) : `killed` perd 1,6 dB (2,6 au pire) et garde sa fin, à -7 dB de sa crête, contre -30 pour `wounded`.
- **Dans le vent et la pluie** (vent à mi-force, puis avec une averse, en prairie ; joueur de 18 kg contre 4 à 230 kg). Ce qui dépasse du fond dans le meilleur tiers d'octave, sur 125 ms, médiane et pire cas en dB :

| Fond | `missed` | `too_strong` | `struggling` | `wounded` | `killed` |
|---|---|---|---|---|---|
| vent, forêt | 9 (7) | 23 (20) | 9 (6) | 23 (20) | 27 (24) |
| vent, prairie | 11 (11) | 18 (16) | 7 (6) | 16 (14) | 20 (17) |
| averse, prairie | 6 (3) | 14 (12) | 5 (3) | 14 (11) | 18 (15) |

- **Bande de la voix** (120 à 800 Hz), de 80 à 230 ms après le choc, sous la crête du même son : `too_strong` -40 dB, `wounded` -31, `struggling` -22, `killed` **-6**.
- **Débordement** : la plus longue issue finit 0,41 s après le contact ; la gueule peut resservir 0,6 s après, au plus tôt. Le raté du joueur part au plus tard vers 0,35 s et finit avant 0,5 s.
- **Élan** : fini en 80 ms, 18 dB sous le contact.
- **Variantes** : même graine, mêmes échantillons ; deux variantes ne sont jamais identiques (corrélation de 0,67 au plus, entre deux butées).
- **Chute**, de 4 à 230 kg : de -33 à -22 dBFS sur 125 ms, 0,82 s au plus, dans l'eau. Entre 60 et 230 kg, sur le même sol : 1,7 à 2,6 dB de plus à la sortie du bus, et un centre 20 % plus bas (205 puis 161 Hz dans l'herbe, 189 puis 152 sur la pierre, en échelle d'octaves). Avant : 0,3 dB et 3 Hz. Repère : un pas de 18 kg dans l'herbe est à -38.
- **Dans le moteur** (extrait, 35 appels) : tout sort, du bon côté. Une prise à 13 m par une bête de 60 kg s'entend 6 à 8 dB sous la nôtre. L'extrait finit par une prise dans le vent, une bête qui marche à côté.

## La carcasse qu'on mange

Ajouté le 1/01/2027. Règles : [spec 054](../specs/054-la-carcasse-entamee.md). **Personne ne l'a écouté**, et rien ne l'appelle encore dans le jeu. La règle compte les à-coups et décide ; le son ne compte rien et ne devine pas la suite.

| Moment | Peau entière | Chair ouverte | Os |
|---|---|---|---|
| la prise | un coup mat, puis deux crocs qui percent | les dents s'enfoncent, sourd | deux coups durs, rien n'entre |
| l'à-coup | elle colle et glisse, plus serré et plus haut à mesure qu'elle raidit [3] ; cuirassée, des plaques frottent par-dessus | un froissement grave et mou : un muscle tiré ne fait presque rien entendre [4] | des coups de râpe secs, toujours pareils |
| ça cède | la première fibre, puis l'avalanche des autres [5], le bord qui se détend ; cuirassée, les plaques se décrochent | elle se sépare, mat et bref | jamais |
| ça lâche | les dents glissent et se rejoignent à vide | pareil | pareil |
| avaler | | trois temps mats [6], sans bulle | |

- **Ça va céder** : chaque à-coup est plus fort que le précédent, selon ce qui reste à tirer (`SLACK_DB`). **Jamais de fausse annonce** : une traction enfle sans attaque, seule la déchirure claque. Sur l'os, rien ne monte.
- **Sobre** : ni jet, ni goutte, ni bulle, et une déchirure reste sous une prise sur le vivant.

### Appeler

`by` : qui mange ; `kg` et `on_kg` : lui et la carcasse ; `at` : sa gueule ; `matter` : `HIDE`, `FLESH` ou `BONE`, dans l'ordre de `layer` (`MATTERS`) ; `hide` : 0 nue, 1 cuirassée (`thick`), lu sur `HIDE` seul ; les plaques s'entendent à partir de 0,5.

| Appel | Quand |
|---|---|
| `grip(by, kg, on_kg, at, matter, hide, force)` | les dents touchent et la règle accepte |
| `tug(by, kg, on_kg, at, matter, index, tugs, hide, pull_pm)` | `tug` change dans l'état, le premier (0) compris : une fois par à-coup, pas par image. `pull_pm` : 0, sauf pour une bête prise en route |
| `gave(by, kg, on_kg, at, matter, hide, tear_mm)` | la règle a dit « cédé » : le seul appel qui déchire. `tear_mm`, facultatif : la longueur arrachée ; 0 (bouche en trou), la bouche se ferme sur ce qu'elle prend, sans déchirure ; de même sur `BONE`, qu'on ronge |
| `let_go(by, kg, on_kg, at, matter)` | l'autre fin : dérangé, touche relâchée, plus de chair. La traction s'éteint en 0,2 s, les dents se rejoignent |
| `gulp(by, kg, at)` | le morceau descend, après `gave` seulement |
| `hush(by)` | la traction s'éteint sans rien d'autre : mangeur mort ou disparu |

Un appel qui manque donne le silence : un à-coup s'éteint seul en 0,8 s au plus. Un refus avant que les dents touchent ne s'appelle pas.

**Ce que cela remplace, sur la chair seulement** : `ambience.bite(&"chair")` et `mouthful`, à ne plus appeler pour une prise qui passe par ici (`gave` est leur déchirure), et `ambience.swallow` (c'est `gulp`). `ambience.chew(&"chair")` reste. Dans `feeding.gd`, sorte `&"chair"`, les pas `bite` et `swallow` du signal `fed` ne doivent donc plus sonner. Le broutage et la rive ne changent pas.

**Les voix** : les mêmes, trois pour nous, quatre pour les autres. Chacune suit son mangeur : sa suite éteint sa traction, jamais celle d'un autre, et prend sa voix si tout est pris. Une cinquième bête qui tire se tait.

### Mesures

Rendu du moteur, le 1/01/2027. Cibles écrites avant la première mesure, tenues au pire de quatre masses de mangeur (4 à 230 kg), quatre de carcasse, peau nue ou cuirassée, trois variantes. Les noms sont ceux des lignes `CARCASSE …` de la mesure.

| Cible | Seuil | Mesuré au pire |
|---|---|---|
| `MATIÈRES`, rapport des centres du spectre | 1,5 | prise : 2,19 (chair et peau), 1,93 (peau et os) ; à-coup : 1,90 et 1,52 ; déchirure : 2,06 |
| `PEAUX`, cuirassée contre nue | 1,2 | à-coup 1,20 ; déchirure 1,25 |
| `TENSION`, d'un à-coup au suivant | 1,5 dB | 1,6 dB ; l'os reste égal à 0,8 dB près |
| `DÉCHIRURE`, au-dessus du dernier à-coup | 3 dB | 3,0 dB |
| `SOBRE`, sous `wounded` à masses égales | 0 dB | 0,0 dB (peau cuirassée, petite bête) |
| `FAUSSE ANNONCE`, montée | traction 80 ms au moins, déchirure 30 au plus | 126 et 24 ms |
| `DÉBORDEMENT`, fin du son | 0,9 s | à-coup 0,74 s ; avaler 0,55 ; déchirure 0,34 |
| `SANS NOTE`, tiers d'octave le plus fort | 50 % | 47 % |
| `VARIANTES`, ressemblance | 0,7 | 0,70 (prise dans la chair) |
| `DANS LE FOND`, vent à mi-force, 18 kg : prise, dernier à-coup, déchirure | 6 dB | 6 dB en prairie, 7 en forêt |
| les premiers à-coups, lâcher, avaler | 3 dB | 3 dB |

Centres médians : chair 201, 278 et 384 Hz (prise, à-coup, déchirure), peau nue 704, 708 et 1 012, os 2 024 et 2 097. Même graine, mêmes échantillons : 83 sons rendus deux fois. Les cibles de la morsure restent vertes, aux mêmes chiffres.

Deux corrections de la mesure après le premier passage : les forces se comparent les deux oreilles à part, comme les issues, et la sobriété se compare à une prise à peau nue (une peau cuirassée étouffe `wounded` de 3 dB). Aucun seuil n'a bougé. Dans le moteur (`CARCASSE-NOEUD`) : sans suite, ni déchirure ni reste ; deux mangeurs ne se coupent pas ; cinq bêtes tiennent dans quatre voix ; l'os et la bouche en trou cèdent sans déchirure, les autres en font une.

### Limites

- Sous l'averse (hors cible), les premiers à-coups, `let_go` et `gulp` se perdent : 0 à 3 dB au-dessus du fond au pire.
- Plusieurs cibles passent sans marge (peaux, déchirure, sobriété, vent en prairie) : monter un niveau de `tend-cuir` ou `cede-cuir` en fait tomber une autre.
- **Rien ne les appelle encore** : le pont et le geste viennent avec les morceaux C et D1 de la spec 054. Jamais écoutés ni essayés en jeu ; sons provisoires.
- `let_go` est le même pour les trois matières.
- La masse s'entend surtout par la force : la hauteur ne varie que de 25 %, pour que la matière se reconnaisse.
- La déchirure ne suit ni `grams` ni `tear_mm` (la lanière) : toujours 0,2 à 0,3 s.
- Mélange avec les cris, et trois bêtes ou plus à l'oreille : pas mesurés.
- Aucune mesure publiée trouvée d'une peau qu'on déchire, de dents sur un os ou d'une grande bête qui avale : timbres choisis.

## Refaire la preuve

Sans fenêtre :

```bash
godot --headless --path godot -s res://audio/ambience/bite_proof.gd -- --out=<dossier>
godot --headless --path godot -s res://audio/ambience/bite_proof.gd -- --beds --out=<dossier>  # une fois
godot --headless --path godot -s res://audio/ambience/bite_proof.gd -- --carcasse --out=<dossier>  # le nœud, et carcasse.wav
python godot/audio/ambience/bite_measure.py <dossier>
python godot/audio/ambience/bite_measure.py carcasse <dossier>  # la carcasse seule
python godot/audio/ambience/bite_measure.py ordre
```

La mesure échoue, code de sortie compris, si l'une de ces cibles tombe : `TIMBRE` (80 % de l'énergie sur 1,5 octave au moins, 40 % au plus dans un tiers d'octave, variantes à moins de 0,7 de ressemblance une fois recalées en hauteur), `ORDRE DES FORCES` (`killed` 2 dB au-dessus de `wounded`, `wounded` 1 dB au-dessus des autres, au pire des masses), `ÊTRE MORDU` (à 18 kg, une prise reçue d'une bête de notre masse ou plus porte au moins autant que la nôtre sur elle, côté et plafond du bus compris), `TUÉ REÇU` (sa fin garde 10 dB de plus que celle de `wounded`), `MASSE DES CHUTES` (de 60 à 230 kg, sur chaque sol, 1,5 dB de plus et un centre 10 % plus bas au moins), `FROTTEMENT` (accrocs de « se débat » au-dessus de ceux de l'élan). `ordre` compare `OUTCOMES` à `Outcome` dans `hunt.rs` et échoue s'ils diffèrent ; la mesure complète commence par là. Sans les fonds, le tableau du vent manque.

## Limites

- Jamais écouté, jamais essayé en jeu. Mesuré contre le vent et une averse, pas contre les cris, la mer ni un orage.
- **`wounded` ne passe les autres issues que de 1,1 dB au pire**, pas des 2 dB visés. Pour y arriver, il faudrait monter `prise` d'environ 1 dB ou baisser `struggling` d'autant, ce que l'accord sur les niveaux exclut.
- **Au-delà de 18 kg, le plafond du bus resserre l'ordre** : pour une gueule de 60 kg, il reste 1,3 et 0,9 dB en moyenne ; à 230 kg, `struggling` passe devant `wounded` de 0,6 dB. Le timbre dit encore l'issue.
- Les coups reçus travaillent toujours le plafond, de 2 dB (bête de 18 kg) à 8 dB (230 kg).
- Reçus par un corps de 230 kg, `wounded` et `killed` se rapprochent (4 dB sur la fin au pire) : notre tronc, très grave, dure presque aussi longtemps que le poids qui s'affaisse.
- Dans le vent, la fin de `wounded` (les dents qui ressortent) disparaît : il ne reste que le choc.
- `missed` et `struggling` sont les plus fragiles sous l'averse : 3 dB au-dessus du fond au pire. C'est le prix de l'ordre des forces.
- La fin de `killed` occupe la bande de la voix. Si un cri d'agonie doit partir au même moment, baisser `poids` dans `LEVELS`.
- L'attente du raté (voir « Appeler ») est écrite pour l'appelant, pas encore essayée en jeu.

## Sources

1. Son du contact entre les dents (gnathosonie), chez l'humain : un choc franc est simple et dure moins de 10 ms, un contact glissé dure plus longtemps. [Journal of the Japanese Society of Periodontology, 24-3](https://www.jstage.jst.go.jp/article/perio1968/24/3/24_3_456/_article/-char/en), [Japanese Journal of Pediatric Dentistry, 30-1](https://www.jstage.jst.go.jp/article/jspd1963/30/1/30_164/_article/-char/en).
2. Résistance de la peau à la déchirure : [Nature Communications, 2015, ncomms7649](https://www.nature.com/articles/ncomms7649).
3. Peau tirée : les fibres de collagène se redressent, s'alignent, puis glissent ; une entaille s'émousse au lieu de courir. [Nature Communications, 2015](https://pmc.ncbi.nlm.nih.gov/articles/PMC4389263), le même article que 2.
4. Muscle de porc tiré jusqu'à la rupture sous un hydrophone : aucun changement du son avant qu'il cède. [Université de Strathclyde](https://strathprints.strath.ac.uk/65290).
5. Papier, faute de peau : une matière de fibres cède par impulsions dont l'énergie suit une loi de puissance, beaucoup de petites, peu de grosses. [Émission acoustique du papier](https://arxiv.org/abs/cond-mat/0301299).
6. Déglutition, chez l'humain : trois sons, d'environ 72, 185 et 106 ms. [Dysphagia, 2008](https://link.springer.com/doi/10.1007/s00455-007-9134-z). Rien trouvé pour une grande bête.

Lu dans des résumés, pas dans les articles entiers. Aucune mesure publiée n'a été trouvée du claquement de mâchoires d'un animal terrestre dans l'air, ni du son d'une morsure dans la chair : les fréquences d'ici sont des choix, calés sur ces durées et sur les gestes de la rive.
