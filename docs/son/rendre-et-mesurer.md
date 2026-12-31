# Rendre et mesurer un son

Mis à jour le 23/12/2026.

Aucune session ne peut écouter. On écrit donc le son dans un fichier, puis on le mesure et on regarde son spectrogramme (une image des fréquences au fil du temps). Retour à [la vue d'ensemble](README.md).

## Exporter

`godot` désigne l'exécutable 4.8 (`$PROPAGULE_GODOT`, voir `.claude/essaim.md`). Lancer depuis la racine du dépôt, puis lire le log : Godot rend 0 même avec un script cassé. Une seule fenêtre Godot à la fois.

| Quoi | Commande | Sortie |
|---|---|---|
| Cellule : détails et deux scènes | `godot --path godot res://scenes/audio_proof.tscn -- --cellule` | `out/studio/son/wav/` |
| Cellule : sons bruts par famille | `godot --headless --path godot res://scenes/audio_proof.tscn -- --render=<famille,…>` | `out/essaim/son-2/` |
| Rive, lot 3 (neige, ailes, plongée, orage) | `godot --headless --path godot -s res://audio/ambience/ambience_proof.gd -- lot3` | `out/studio/son/wav/` |
| Rive, lot 8 (pas, gestes, souffle, détails) | même commande, `-- lot8` | idem |
| Faune et annonces | même commande, `-- lot6 [graine=N] [sans-scenes]` | idem |
| Voix | `godot --headless --path godot res://scenes/voice_proof.tscn -- --export` | idem |
| Musique | `godot --headless --path godot --script res://audio/music/render.gd -- --out=<dossier>` | le dossier (sinon `user://musique`) |
| Trame | `godot --headless --path godot --script res://audio/trame/trame_proof.gd -- --out=<dossier>` | le dossier (sinon `out/studio/son/wav/`) |
| Mélange complet | `godot --headless --path godot -s res://audio/mix_proof.gd -- --out=<dossier> [--only=a,b]` | le dossier (sinon `user://mix`) |
| Pas : toutes les recettes (onze sols, neige mouillée comprise) | `godot --headless --path godot -s res://audio/ambience/steps_export.gd -- --out=<dossier>` | le dossier, un WAV par variante |
| Pas : garde-fous et six sols | `godot --headless --path godot -s res://audio/ambience/steps_proof.gd -- --out=<dossier> [--spots ou --keyed]` | le dossier |
| Gestes de la rive dans le mélange (émergences) et extrait 36 | `moves_mix_proof.gd` (mode film, `--mode=measure` ou `extract`) puis `moves_mix_measure.py` : voir [mixage-et-bus.md](mixage-et-bus.md) | le film et les repères |
| Vie de fond ; manger et boire ; sillage ; déterrer, détaler, frotter | même commande avec `life_proof.gd`, `feed_proof.gd`, `wake_proof.gd` ou `moves_proof.gd` | le dossier |

Ces preuves font deux choses : elles exportent des recettes hors ligne et enregistrent des scènes en temps réel. **Seules les recettes exportées servent de mesure** : une scène enregistrée pendant que la machine est chargée décroche et ajoute de faux aigus (constaté le 23/12, 5 à 12 % d'énergie au-dessus de 8 kHz absente des recettes). `steps_proof.gd` n'enregistre que des scènes.

`audio_proof.gd` dit que, pour des scènes calées au son près, il faut ajouter `--write-movie <tmp.avi> --fixed-fps 60` avant le `--`. Les commandes `--headless` des scènes `.tscn` n'ont pas été relancées pour cette page.

`out/` est ignoré par git (`.gitignore`) : WAV, MP3 et scripts qui s'y trouvent n'existent que sur la machine qui les a produits.

## Fabriquer un MP3 et un spectrogramme

```bash
ffmpeg -y -i son.wav -b:a 128k son.mp3
ffmpeg -y -i son.wav -lavfi "showspectrumpic=s=1600x600:legend=1:scale=log:drange=90" son.png
```

Les montages des extraits (plusieurs sons à la suite, parfois avec un gain d'écoute de +18 à +22 dB) ont été faits par des scripts jetables, rangés dans `out/essaim/dir-son/vieux-lots-textes.zip`. Il n'existe pas de script unique.

## Mesurer le niveau

```bash
ffmpeg -nostats -i son.wav -af ebur128=peak=true -f null -
```

Lire le bloc « Summary » : `I` (LUFS intégrés), `LRA` (amplitude), `Peak` (crête vraie).

## Le contrôle des WAV

```bash
python out/studio/son/tmp/dirson_check.py "out/studio/son/wav/*.wav"
```

Il signale `CLIP` (crête au-dessus de -1 dB), `BORD` (départ ou fin non nuls, donc clic), `MUET` (crête sous -40 dB), `DC` (composante continue). Le script n'étant pas versionné, le voici :

```python
# dir-son : contrôle de WAV (crête, RMS, bords, saut max entre échantillons, composante continue)
import sys, glob, wave, numpy as np
for f in sorted(glob.glob(sys.argv[1])):
    w = wave.open(f); n = w.getnframes(); ch = w.getnchannels(); sw = w.getsampwidth()
    a = np.frombuffer(w.readframes(n), dtype=np.int16 if sw == 2 else np.uint8).astype(np.float64)
    a = a / 32768.0 if sw == 2 else (a - 128) / 128.0
    a = a.reshape(-1, ch).mean(axis=1)
    pk = 20*np.log10(max(np.abs(a).max(), 1e-9)); rms = 20*np.log10(max(np.sqrt((a**2).mean()), 1e-9))
    edge = max(abs(a[0]), abs(a[-1])); jump = np.abs(np.diff(a)).max(); dc = a.mean()
    flag = ("CLIP " if pk > -1.0 else "") + ("BORD " if edge > 0.02 else "") + ("MUET " if pk < -40 else "") + ("DC " if abs(dc) > 0.01 else "")
    print(f"{f.split('/')[-1].split(chr(92))[-1]:28s} {n/w.getframerate():5.2f}s pk{pk:6.1f} rms{rms:6.1f} bord{edge:.3f} saut{jump:.2f} {flag}")
```

Attention : en mode boucle (`underwater`, `wing_glide`, `aurora`), un `BORD` ne veut pas dire un clic ; c'est le raccord qu'il faut regarder.

## Mesurer les pas

```bash
python godot/audio/ambience/steps_measure.py "<dossier>/*.wav"
```

Une ligne par WAV (numpy requis) : `crete` et `rms` en dBFS, `>4k` et `>8k` la part d'énergie au-dessus de 4 et 8 kHz, `centroide` la fréquence moyenne pondérée par l'énergie (haut : son clair).
`attaques` compte les fenêtres de 10 ms dont l'énergie dépasse quatre fois la précédente ; `ech>0.85` les échantillons proches de la saturation.

## Les indicateurs du juge

Une relecture « juge » a analysé le signal avec `out/studio/son/tmp/juge_a.py` à `juge_f.py` (non versionnés).

| Indicateur | Ce qu'il dit | Repère tiré de son verdict |
|---|---|---|
| Platitude spectrale (100 à 8 000 Hz) | 0 : hauteur nette ; élevée : bruit | 0,42 à 0,45 = « bruit blanc sans forme » (pas `herbe`, `sable`) |
| Tonalité | part d'énergie autour du pic le plus fort | près de 1 : sinus pur, « bip » |
| Corrélation entre variantes | les variantes diffèrent-elles ? | 0,98 à 1,00 = identiques |
| Part d'énergie par bande | infra-grave, aigus parasites | 21 à 49 % sous 60 Hz et 14 à 21 % vers 15-16 kHz = défauts |

Ce sont des valeurs qui ont été **rejetées**, pas des seuils officiels : aucun seuil chiffré n'est écrit dans le tableau.

## Les extraits (`out/studio/son/`, MP3)

| N° | Contenu |
|---|---|
| 01, 02, 03 | musique : menu ; globe ; jour, vol, danger |
| 04, 05 | mélange de la rive : jour ; nuit avec averse et danger |
| 06 | neige |
| 07 | ailes |
| 08 | plongée et première inspiration |
| 09 | orage et ciel (tonnerre, rafales, aurore, étoile filante) |
| 10, 11, 12, 13 | voix : cinq corps ; chasseurs ; états ; portée |
| 15 | gestes du corps |
| 16 | souffle |
| 17 | petits détails (gouttes, glace, insecte) |
| 18, 19, 20 | Trame : gestes ; construction ; construction interrompue |
| 21, 22, 23 | faune : appels ; soir puis nuit au niveau du jeu (très bas, -30 LUFS) ; annonces |
| 24, 25, 26 | cellule : détails ; calme et énergie ; poursuite |
| 27, 28 | musique : signatures ; sous la pluie |
| 29 | Trame : construction sur la vraie animation |
| 31, 32 | manger et boire ; sillage (gain d'écoute de +16 à +18 dB) |
| 33, 34, 35 | déterrer ; petites bêtes ; frottement et chocs (gain 0 ; niveaux d'avant le 36) |
| 36 | les gestes dans le mélange complet de jour, au niveau du jeu (28 s, -24,8 LUFS, crête -5,4 dBFS) |

Supprimés le 27/12, car dépassés : 14 (pas d'avant les garde-fous) et 30 (niveau remonté de 8 dB depuis). Pour les autres, regarder leur date.

## Ce que la mesure ne peut pas dire

Les cinq points que seule une oreille peut trancher, d'après le juge (22/12/2026) :

1. si les voix font « animal » ou « synthé vocal », surtout les cris proches, les insectes et la syrinx ;
2. si l'herbe, le sable et la neige évoquent leur matière une fois calés sur le pas animé ;
3. si le globe (64 % de silence) et le la tenu du menu sont sobres, ou vides et lassants ;
4. si les quatre gestes de la Trame et les genres de chasseurs se reconnaissent sans regarder ;
5. si la fatigue vient avec les fonds continus après vingt minutes de jeu.

Plus généralement, la mesure ne dit pas si un son est agréable ou crédible, ni comment il rend sur les enceintes ou le casque du joueur, et un extrait n'est pas le jeu : rien ne remplace un essai en jouant.

## Ce que le son coûte par image

`godot --headless --path godot -s res://audio/audio_bench.gd` (deux minutes) fait tourner les vrais nœuds du son à 60 images/s, caches pleins, dans trois situations (rive de jour, rive de nuit sous l'averse et le danger, cellule) et écrit des lignes `BENCH` : moyenne, médiane, p99 et maximum en microsecondes pour chaque `_process` et chaque appel du jeu (pas, cri, gestes), plus `BENCH SPIKE` pour tout appel de plus d'une milliseconde. La ligne `temoin` est un petit calcul sans rapport avec le son : s'il a les mêmes pics, c'est la machine qui est chargée.

Mesure du 22 décembre 2026 : 0,10 à 0,14 ms par image sur la rive, 0,04 à 0,05 ms dans la cellule. Limites : sans fenêtre, le pilote audio est factice, donc le mélange fait par le serveur audio (hors fil principal) n'est pas compté ; le premier lancement à cache vide non plus.

### Le monde ouvert (31/12/2026)

Fil principal, sans fenêtre, machine chargée : des ordres de grandeur, à confirmer au calme. Médianes en µs par image, ancien puis nouveau code. Les deux premiers postes sont pris dans la même image (`duel.gd`), les bêtes à la suite, à dix minutes d'écart.

| Poste | Avant | Après |
|---|---|---|
| Ambiance, musique, eau, morsures : prairie calme | 432 | 219 |
| Les mêmes : maquis, mer, pluie, charge | 433 | 235 |
| Voix de 40 bêtes | 375 | 130 |
| Pas de 40 bêtes, 200 contacts par seconde | 249 | 176 |

Le son est le même : ancien et nouveau code côte à côte, mêmes graines, sans écart de niveau, de hauteur, de côté, d'ordre ni de tirage. Seule différence, 0,00024 Hz sur la coupure des pas (arrondi).

Ce qui tient ce coût, et qu'un ajout doit respecter :

- **Au repos, rien ne tourne.** Morsures, eau, pas et voix gardent un drapeau (`_awake`, `_sounding`, `_leaving`). Qui fait sonner une voix par un chemin nouveau doit le lever, sinon elle n'est ni placée ni éteinte.
- **Une couche muette ne se calcule pas.** Une couche neuve d'`open_world_sound.gd` s'ajoute à `NAMES`, à son rang.
- **Les numéros de bus sont gardés tant que leur nombre ne change pas.** Remplacer un bus par un autre sans changer leur nombre les fausserait ; rien ne le fait en jeu.
- **Les comptes d'un groupe de bêtes tiennent tant que les fiches disent la même chose.** Une image où une fiche change relit tout (170 µs pour 40 bêtes).

Bancs hors du dépôt, dans `out/essaim/dir-son/perf-son/outils/` et `perf-betes/outils/`, à remettre dans `godot/` pour les relancer.
