# Dormir dehors, et la pluie sur les pas

Écrit le 27/12/2026. **Jamais écouté, jamais essayé en jeu.** La pluie sur les pas joue dans le monde ouvert. Le sommeil est prêt (`open_world_sound.gd`, `sleep`), mais **le jeu ne l'appelle pas encore** : il manque `lie_down`, `set_night` et `wake` dans `world/open_life.gd`. Règles : [spec 026](../specs/026-vivre-dans-le-monde-ouvert.md) (12 à 15), [spec 028](../specs/028-meteo-du-monde-ouvert.md), et la première vague de `docs/propositions/gameplay-complet.md`. Retour à [la vue d'ensemble](README.md).

Deux fichiers de `godot/audio/ambience/` : `night_out.gd` (un nœud) et `rain_cover.gd` (une fonction). Aucune règle dedans : ils reçoivent des nombres.

## Dormir dehors : `night_out.gd`

Aucune note, aucune nappe, aucune recette neuve. Le nœud se sert de `world_ambience.gd` et n'ajoute que ce qui manque.

| Moment | Ce qu'on entend | D'où ça vient |
|---|---|---|
| on se couche | le corps se pose, puis le souffle commence, 2,2 s après | `lie_down`, `set_breath` |
| on s'endort (9 s) | le souffle ralentit et s'approche, inspiration claire, expiration sourde, puis la longue pause ; les aigus du monde tombent, le reste recule à peine | `set_breath` ; un plateau sur les aigus et un recul, sur `World` et `WorldRiver` |
| de temps en temps | un froissement minuscule, d'un côté, toujours dans la pause d'après l'expiration ; le souffle se retient une à deux secondes, puis reprend | `life_rustle`, sur `WorldNightNear`, hors du monde assourdi ; signal `stirred(côté)` pour lever la tête |
| le froid monte | le souffle se presse, se raccourcit et tremble | troisième valeur de `set_breath` |
| l'aube, dès 74 % de la nuit | les aigus reviennent d'abord, avec de petits cris un par un ; le reste suit à partir de 88 % | la sourdine s'ouvre par le haut ; `life_peep`, plus aigu |
| réveil à l'aube | un long souffle, transi s'il fait froid, qui s'efface en 5 s | |
| on cesse de dormir avant l'aube (touche relâchée) | le même réveil calme ; le long souffle part dès que les poumons sont vides | `wake()` |
| mort, voyage | plus un souffle, le monde se rouvre en fondu | `quiet()` |
| réveil en sursaut | le monde revient d'un coup, le corps aspire aussitôt ; le souffle est court et fort | `gasp()` de `world_ambience` ; seulement si une bête a frappé |

**Un bruit proche n'est jamais une fausse alerte.** On se réveille de soi-même (la touche relâchée), à l'aube, ou frappé : aucun bruit ne réveille. Ceux-ci ne doivent donc ni ressembler à un coup ni en annoncer un. D'où cinq bornes : une seule matière (des feuilles, 0,1 % d'énergie sous 200 Hz), une entrée en fondu de 0,18 s, un bruit toujours plus faible et plus sourd que le précédent (une suite qui approche serait une annonce), aucun après 75 % de la nuit, et jamais de pas, de choc ni de cri. Sous la pluie ou la neige, par grand vent, sous l'eau ou là où rien ne vit (`life_scale` nul), il n'y en a pas. **Dès qu'une bête nous a repérés non plus** (décision 239) : ce silence-là avertit, un froissement le démentirait.

**Les appels lointains du monde** ne savent pas qu'on dort : sans rien faire, l'un d'eux sortait 22 dB au-dessus du souffle juste après le coucher. Pendant le sommeil, ils reculent de 18 dB de plus que le reste (`CALLS_DB`), jusqu'au réveil : l'aube ne les rend pas avant, et un réveil calme les rend en 5 s. Un sursaut les rend d'un coup.

**Les accalmies de la nuit** (-15 dB sur le vent et les feuilles) s'ajouteraient à la sourdine, et le monde s'éteindrait. Le dormeur n'en garde que 30 % (`LULL_SHARE`), et un bruit proche y perd 4 dB de plus, comme dans les 3 s qui suivent, le temps que le fond remonte : sur un fond presque muet, il sonnerait comme un pas.

**Au gîte, plus fermé et plus sûr** : les aigus sont coupés plus bas et plus fort, aucun bruit proche, un souffle plus ample, et l'aube n'entre qu'au tiers, jusqu'au réveil. Dans un vrai terrier, l'air porte mal au-dessus de 1 kHz, même sur quelques mètres.

**Sans arbre**, le monde reste plus ouvert, et les bruits proches sont plus faibles et plus lointains.

**Garde-fou** : si plus personne n'appelle `set_night` pendant une seconde, le dormeur se réveille seul. Sans lui, un oubli laisserait le monde assourdi pour toujours.

### Régler

Constantes en tête du fichier : `BARE`, `TREE`, `DEN` (la sourdine), `DEPTH_OUT`, `DEPTH_DEN` (le souffle), `NEAR_*` (les bruits proches), `DAWN_*` (l'aube), `START_BREATH` (le sursaut). `SHELF_DEPTH` : le plateau de Godot retire le double, en dB, de ce qu'on lui demande.

Le rythme suit la masse : `262 × g^-0,26` souffles par minute au repos, multiplié par 15/19 en dormant.

| Corps | Au repos | Endormi, au chaud | Endormi, froid à 1 |
|---|---|---|---|
| 4 kg | 30 | 24 | 34 |
| 18 kg | 21 | 16 | 23 |
| 60 kg | 15 | 12 | 17 |
| 230 kg | 11 | 8 | 12 |

### Mesures

Corps de 18 kg, forêt de nuit, vent faible, rendu sans affichage au pas du son.

**Ce que le sommeil retire au monde** (dB, mesuré au bruit blanc sur le bus `World` ; le fond lui-même bouge de 12 dB d'une prise à l'autre) :

| Où | 100 à 250 Hz | 1 kHz | 1,6 kHz et plus |
|---|---|---|---|
| sans rien | -1 | -3 | -5 |
| sous un arbre | -2 | -7 | -9 |
| au gîte | -8 | -21 | -22 |

Un appel de bête au plus près passe de -16,4 à -36,1 LUFS.

**Le souffle endormi**, seul, à quatre masses :

| Corps | Trou après l'inspiration | Pause après l'expiration | Centre, inspiration / expiration |
|---|---|---|---|
| 4 kg | 0,27 s | 0,83 s | 1 840 / 870 Hz |
| 18 kg | 0,29 s | 2,0 s | 1 690 / 810 Hz |
| 60 kg | 0,30 s | 2,8 s | 1 430 / 720 Hz |
| 230 kg | 0,31 s | 4,5 s | 1 300 / 650 Hz |

Le trou se compte entre deux plages à moins de 20 dB du plus fort. Un dormeur réel fait 0,22 s. La couleur descend avec la masse, comme la voix.

**Le fond dans une accalmie de nuit**, entre les souffles et les bruits proches (LUFS, médiane des fenêtres de 0,4 s ; la plus basse entre parenthèses) :

| Nuit | Accalmie entière (avant) | 30 % gardés (`LULL_SHARE`) |
|---|---|---|
| sous un arbre | -64,7 (-65,3) | -54,6 (-55,4) |
| sans arbre | -62,2 (-65,1) | -51,5 (-54,5) |
| sous un arbre, finie par un sursaut | -65,4 (-65,7) | -54,8 (-55,2) |
| au gîte | -75,2 (-75,3) | -64,8 (-64,8) |

Le but est de ne jamais passer sous -56 LUFS dehors. Au gîte, deux fenêtres seulement, et la sourdine y est voulue plus forte. À 40 %, la nuit sous l'arbre descendait à -56,6. Les feuilles sortaient de 25 dB du fond pendant l'accalmie ; elles en sortent de 9 à 18 dB.

**Ce qui ressort du fond** (écart dans la meilleure bande, sur la demi-seconde la plus calme des trois d'avant ; arbre, gîte et sans arbre) :

| Événement | Écart | Volume (LUFS) |
|---|---|---|
| le corps se couche | 12 à 18 dB | -42,5 à -39 |
| souffle endormi | 14 à 38 dB | -45,5 à -38,5 |
| bruit proche | 8 à 25 dB | -49 à -45 |

Le souffle du sursaut est à son plus fort 0,17 à 0,20 s après le coup (trois prises). Sur 240 bruits proches simulés avec le vrai code (quatre masses, au chaud et au froid), aucun ne tombe hors de la pause et aucun ne fait inspirer deux fois de suite.

**Bruits proches contre les cibles d'un bruit de matière** (quatre variantes de `life_rustle`) : 80 % de l'énergie sur 1,78 à 1,91 octave (1,5 au moins) ; 19 à 23 % dans le tiers d'octave le plus chargé (40 % au plus) ; ressemblance de 0,16 au plus (0,7 au plus) ; 0,1 % sous 200 Hz ; montée de 36 à 221 ms avant le fondu. Un grain isolé de la première variante atteint 42 %. Souffles : 2,1 à 2,4 octaves, 17 à 22 %, 0,14.

**Le coucher** : 24 à 26 % de l'énergie sous 250 Hz, 3,6 à 3,8 octaves, 12 à 14 % au plus dans un tiers d'octave, ressemblance 0,11. L'ancien son mettait 98 % sous 250 Hz et sonnait comme deux coups de tambour.

## La pluie sur les pas : `rain_cover.gd`

```gdscript
RainCover.cover(pluie, mètres, portée, genre)  # x : gain à ajouter (dB) ; y : part de la coupure gardée
RainCover.share_of(pluie)                      # part de la distance où l'on s'entend encore
```

**Un seul nombre porte la règle** : `HALF = 0.5`, « moitié moins loin ». Le reste en découle. C'est une proposition, pas encore une règle. **La part de distance que la pluie laisse appartiendra au Rust** : quand la règle existera, Godot recevra ce nombre et `HALF` comme `share_of` s'effaceront devant lui.

Le bruit de l'averse couvre déjà les pas d'environ 9 dB (`MASK_DB` ; de 5 à 16 selon la bande et le lieu, sous 5 kHz). Ajouter un retrait par-dessus aurait effacé les bêtes à quelques mètres ; ne rien faire donnait un rapport de 0 à 0,8 selon le sol, et aucun effet sous la bruine, qui ne couvre presque pas. La fonction calcule donc la perte de distance voulue, puis ne retire que ce que la pluie n'a pas déjà pris, ou rend ce qu'elle prend de trop :

`gain = perte(mètres / part) - perte(mètres) + ce que l'averse couvre`, borné à +5 dB.

- **Les bêtes** : la même loi de distance que `herd_steps.gd`, lue deux fois plus loin sous l'averse. Un corps de portée 50 m est muet à 25 m.
- **Nous** : -2 dB sous la bruine, +3 dB sous l'averse, jamais moins de -2. Nos pas se fondent mais restent là.
- **La coupure** baisse comme si la bête était deux fois plus loin, jamais sous la moitié.
- L'effet commence à 0,05 de pluie et est entier à 0,6. La bruine (0,3) laisse 78 % de la distance.

Dans la nature, une litière mouillée rend le pas d'un insecte environ 6 dB plus faible, ce qui divise par deux la distance où une chauve-souris l'entend : le rapport proposé est celui d'un vrai sol trempé.

### Mesures

Émergence au-dessus du fond (dB ; pas dans l'herbe, puis dans la boue), vent 0,25, prairie, bêtes à l'allure 0,6. Fonds enregistrés dans le moteur : -32,3 LUFS au sec, -27,5 sous la bruine, -22,9 sous l'averse.

| Qui | Herbe : sec / bruine / averse | Boue : sec / bruine / averse |
|---|---|---|
| nous, 18 kg | 8,5 / 2,3 / 2,4 | 18,8 / 15,2 / 14,1 |
| bête 18 kg à 5 m | 0,9 / -2,8 / -3,1 | 14,0 / 12,2 / 11,1 |
| bête 18 kg à 15 m | -7,2 / -12,4 / -16,0 | 8,4 / 5,4 / 3,1 |
| bête 18 kg à 40 m | muette | muette |
| bête 60 kg à 5 m | 3,7 / 0,7 / 1,2 | 14,6 / 12,8 / 11,8 |
| bête 60 kg à 15 m | -2,9 / -7,6 / -7,1 | 9,0 / 6,0 / 5,9 |
| bête 60 kg à 40 m | -14,5 / muette / muette | 0,6 / -15,2 / muette |
| bête 230 kg à 40 m | -2,2 / -2,5 / -6,5 | 5,8 / -0,6 / -6,5 |

Distance où une bête s'entend encore (émergence de -4 dB), et rapport au sec :

| Sol, lieu | 18 kg : sec, averse | 60 kg | 230 kg |
|---|---|---|---|
| boue, prairie | 32,8 m, 16,7 m : **0,51** | 43,5, 22,3 : **0,51** | 62,4, 35,6 : **0,57** |
| pierre, prairie | 28,0, 15,2 : **0,54** | 31,0, 20,1 : 0,65 | 61,5, 35,3 : **0,57** |
| herbe, prairie | 10,6, 5,7 : **0,54** | 17,2, 10,8 : 0,63 | 60,7, 34,9 : **0,57** |
| boue, forêt | 35,3, 16,8 : **0,47** | 48,2, 22,5 : **0,47** | 80,8, 37,0 : **0,46** |
| pierre, forêt | 32,2, 15,4 : **0,48** | 42,8, 20,2 : **0,47** | 80,8, 36,8 : **0,45** |
| herbe, forêt | 12,2, 5,4 : 0,44 | 21,7, 10,7 : **0,49** | 80,8, 36,4 : **0,45** |

Quinze cas sur dix-huit tiennent entre 0,45 et 0,57, et tous entre 0,44 et 0,65. Bruine : 0,71 à 0,82 hors de l'herbe, pour 0,78 visé. Avec un seuil à 0 dB (le pas ressort nettement), l'averse donne 0,40 à 0,90 hors de l'herbe. Sans la fonction, l'averse donnerait 0,34 à 0,82 hors de l'herbe et 0 à 0,35 dedans ; la bruine, 0,90 à 1 hors de l'herbe.

**Ce qui ne tient pas** : l'herbe. Son froissement est à 3 kHz, là où la pluie est la plus forte, et son rapport dépend du vent qu'il faisait au sec. **La bruine y coûte plus que prévu** : 0,43 à 0,56 à 18 et 60 kg. Sur une première série de fonds, plus calme de 3 dB au sec, l'herbe de la prairie ne gardait qu'un tiers de la distance (0,30 à 0,36), sous la bruine comme sous l'averse. **Une bête de 4 kg**, entendue à 6 ou 7 m au sec, y devient inaudible dès la bruine. Nos propres pas à 4 kg passent sous le bruit de l'averse (-1,5 dB) : ils se devinent, ils ne ressortent pas.

## Refaire les preuves

Sans fenêtre, au pas du son :

```bash
godot --headless --fixed-fps 60 --path godot -s res://audio/ambience/night_rain_proof.gd -- --mode=bits --out=<bits>
# puis --mode=fonds --out=<fonds>, --mode=mesures --out=<mesures>, --mode=nuit --out=<nuits>,
# --mode=souffle, --mode=bruits, --mode=pluie, --mode=sourdine
# --mode=fins (toutes les fins de sommeil) ; --mode=nuit --lull=1 garde les accalmies entières
python godot/audio/ambience/night_rain_measure.py pluie <bits> <fonds>     # copier mesures/loi.json dans <bits>
python godot/audio/ambience/night_rain_measure.py nuit <nuits>/nuit_arbre.wav
python godot/audio/ambience/night_rain_measure.py sourdine <nuits>
```

La sonde joue les scripts du jeu tels quels. L'émergence des pas est calculée hors ligne : vraies recettes, vraie loi, vrais fonds, mais ni limiteur ni panoramique.

## Limites

- Jamais écouté, jamais essayé en jeu.
- Le tremblement du souffle est fixe (9,3 et 6,1 Hz). En vrai, il suit la masse : environ 16 Hz à 4 kg, 12 à 18 kg, 8 à 230 kg.
- Le souffle d'un très gros corps est trop court pour son rythme : la recette dure une seconde au plus.
- Sans arbre, sur la glace ou au désert, la nuit n'a que le souffle et le vent.
- Tant que la règle n'est pas en Rust, rien ne garantit que les bêtes nous entendent à la distance que le joueur entend.
- Seuls les pas de troupeau, le vent, l'eau et les appels lointains sont assourdis par le sommeil. **Les cris des troupeaux ne le sont pas** : ils passent par le bus des voix (`herd_voices.gd`), au plein niveau.
- Les tableaux de la pluie tiennent à une seule série de fonds : au sec, le vent change le niveau de 3 dB d'une prise à l'autre.
- La pluie sur nos pas ne vaut que dans le monde ouvert (`rain_on_steps`) ; la rive ne change pas.

## Sources

- Rythme du souffle au repos selon la masse (`262 × g^-0,26`) : *Condor* 70, 1968, p. 358, <https://sora.unm.edu/sites/default/files/journals/condor/v070n04/p0358-p0365.pdf>. Chiens : 15 par minute endormis, 19 au repos, <https://pubmed.ncbi.nlm.nih.gov/22240295/>.
- Fréquence du frisson selon la masse : Spaan et Klussmann, 1970, <https://link.springer.com/article/10.1007/BF00656712>.
- Bruissement des petites bêtes, sol sec et sol mouillé : Goerlitz, Greif et Siemers, 2008, <https://cob.silverchair.com/jeb/article/211/17/2799/17731/Cues-for-acoustic-detection-of-prey-insect> (résumé seulement).
- Atténuation de l'air dans un terrier : Lange et al., 2007, <https://pubmed.ncbi.nlm.nih.gov/17119910/>, et les études qui le citent (résumés seulement).
- Le seuil de -4 dB dans une bande critique est une valeur d'usage en psychoacoustique (rapport critique de Scharf, 1970, environ 0,4) : <https://www.cns.nyu.edu/~msl/courses/2223/Lectures/Poeppel/Critical_band_class.pdf>.
