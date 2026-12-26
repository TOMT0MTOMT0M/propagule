---
name: compresser
description: Compresse une image, un film ou un extrait de PROPAGULE avant de le ranger sous out/ (PNG vers JPG, film brut vers MP4, WAV vers MP3). Utiliser après chaque capture, chaque film et chaque extrait son, et avant de clore un lot.
argument-hint: <fichier ou dossier sous out/> [--taille=LxH --nombre=N --ips=30] [--essai]
---

Les images pèsent à elles seules un tiers du disque de travail (35 Go de PNG sur 101, mesure du 26/12/2026). Une capture se range **compressée** : même image à l'œil, quatre à cinq fois moins de place (décision 162).

## La commande

```
bash scripts/compresser.sh <fichier ou dossier>... [--qualite=92] [--taille=LxH --nombre=N --ips=30] [--age=H] [--images] [--essai]
```

| Ce que tu ranges | Ce qu'il devient | Gain mesuré |
|---|---|---|
| image `.png` ou `.ppm` de 300 Ko et plus | `.jpg`, qualité 92, couleur pleine | 3,3 Mo → 0,7 Mo (capture 1080p) |
| film brut `.rgb`, un seul, donné par son nom, avec `--taille=LxH` et `--nombre=<images>` | `.mp4`, H.264 crf 16 | 583 Mo → quelques Mo |
| film `.avi` sorti de Godot | `.mp4`, H.264 crf 16 | |
| son `.wav` de 1 Mo et plus | `.mp3`, environ 190 kbit/s | 1 Mo → 0,06 Mo |

L'original n'est supprimé qu'après relecture du fichier compressé (mêmes dimensions, même nombre d'images, même durée), forcé sur le disque : un gel du PC au milieu laisse l'original. Un film brut lu à la mauvaise taille est refusé. Verdict : `COMPRESSER: PASS n fichier(s), a Mo -> b Mo`. Un `FAIL` garde les originaux et dit pourquoi. `--essai` ne change rien et dit ce qui serait gagné.

Refait sous le même nom : si un `.jpg` (ou `.mp4`, `.mp3`) plus ancien est déjà là, le script s'arrête sur `FAIL` et ne touche à rien, parce que ce fichier montre la prise d'avant. Retire celui des deux qui ne sert plus, puis relance.

## Quand

1. **Juste après la prise**, une fois le verdict du script de capture lu et l'image regardée : `bash scripts/compresser.sh <dossier du lot>`. Le chemin donné au producteur et écrit au tableau est celui du `.jpg`.
2. **Un film** : il se monte et son brut part dans la même commande. Jamais un `.rgb` ni un `.avi` laissé sous `out/` à la fin d'une étape. Un film à la fois.
3. **Un extrait son** pour Tom : le `.mp3` va dans `out/studio/son/`. Le `.wav` ne reste que s'il sert encore de source à un mixage en cours.
4. **À la fin du lot** (`/fin-de-lot`) : un passage sur le dossier du lot, pour ce qui a échappé.

## Ce qui ne se compresse pas

- **Une mesure au pixel près** (différence d'images, comptage de pixels, courbe tirée d'un film) se fait sur l'original, **avant** de compresser. Pose un fichier `GARDER-PNG` dans le dossier, avec une ligne qui dit pourquoi ; le script ne touche plus à ce dossier ni à ses sous-dossiers, films et sons compris. Mesure écrite : retire le fichier et compresse.
- Une image **transparente**, de moins de 300 Ko (courbe, schéma), en 16 bits (hauteurs) ou animée reste telle quelle : le script la laisse.
- **Jamais un fichier du jeu.** Le script refuse tout ce qui n'est pas sous `out/`, et il saute les copies de travail (`tree/`), les caches de Godot et les dossiers de compilation.
- Une paire avant/après se compresse **ensemble**, au même réglage : on ne compare pas un PNG à un JPG.

## Limites

- Le JPG perd un peu : il suffit pour regarder et juger, pas pour mesurer. Dans le doute, mesure d'abord.
- La charge : une image prend une fraction de seconde, un film quelques dizaines de secondes sur un cœur. Pas de compression d'un gros dossier pendant qu'une fenêtre du jeu est ouverte (décision 160).
- Outils : `ffmpeg` et Python avec Pillow, déjà sur la machine. S'il en manque un, le script le dit : on n'installe rien, on prévient le producteur.
