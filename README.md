# PROPAGULE

Jeu original d'évolution, de la cellule aux étoiles (Godot 4.8, règles en Rust).
Sur une planète tirée de la graine de la partie, on choisit où naître et l'on mène sa lignée.
Aujourd'hui : un jeu solo d'un seul tenant, de la cellule (contre des bots) à la première créature sur la rive ; encore une ébauche.
Aucun contenu repris d'un autre jeu. Open source sous [GPL v3](LICENSE), emprunts dans [THIRD_PARTY.md](THIRD_PARTY.md).

## Lancer

Une première fois (et après toute modification du pont Rust), construire et installer la bibliothèque (Git Bash, fenêtres Godot fermées) :

```bash
export PROPAGULE_GODOT="T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe"
bash scripts/smoke.sh
```

Puis, en PowerShell :

```powershell
& "T:\tools\godot\4.8\Godot_v4.8-stable_win64_console.exe" --path T:\propagule\godot
```

Sans option, le jeu s'ouvre sur le menu. Pour sauter une étape, ajouter `-- --start=globe` (choix du lieu), `opening` (ouverture), `play` (cellule) ou `creature` (rive). L'état du jeu : `docs/ETAT.md`.

## Touches en partie

| Action | Clavier et souris | Manette |
|---|---|---|
| Nager | ZQSD ou flèches ; clic gauche maintenu pour suivre la souris | stick gauche |
| Effort | Espace ou clic droit | A ou gâchette droite |
| Se diviser | F | Y |
| Choisir une ébauche | 1, 2, 3 | croix gauche, haut, droite |
| Former le Kyste (à l'abri) | E | X |
| Pause, retour | Échap | Start, B pour revenir |

Ouverture : Échap, Entrée, Espace ou A pour la passer. Globe : glisser, molette et clic, ou flèches, Entrée et N (nuit) ; à la manette, stick, gâchettes, LB/RB, A et Y.

## Scènes de démonstration

```powershell
& "T:\tools\godot\4.8\Godot_v4.8-stable_win64_console.exe" --path T:\propagule\godot res://scenes/locomotion_proof.tscn
```

| Scène (`godot/scenes/`) | Montre | Touches principales |
|---|---|---|
| `locomotion_proof` | Marche procédurale de trois corps | ZQSD, Maj, Espace, souris, 1 à 3 ou Tab, B |
| `landscape_proof` | Rive et forêt de la phase créature | ZQSD, souris, Maj, 1 à 4 (qualité), + et - (taille) |
| `weather_proof` | Météo et événements rares | 1 à 9 et 0 (temps), A E P M H R (événements), N, T, C, flèches |
| `voice_proof` | Voix des créatures | boutons à l'écran |
| `opening_proof` | Ouverture, de l'orbite à la cellule | Espace pour passer |

Il y a aussi `abyss_proof`, `audio_proof`, `cell_proof`, `creature_proof`, `globe_proof`, `hud_proof` et `kyste_proof`. Les arguments de chacune sont en tête de son script.

## Vérifier

```bash
bash scripts/verify.sh
```

Rend `VERIFY: PASS`, `FAIL` ou `UNVERIFIED` (outil manquant). Utilise Godot 4.8 (`PROPAGULE_GODOT`, ADR 0004). Un code de sortie 0 de Godot ne prouve rien.

## Documentation

- [docs/README.md](docs/README.md) : index de tous les documents.
- [docs/ROADMAP.md](docs/ROADMAP.md) : où on en est et la suite.
- [docs/studio/README.md](docs/studio/README.md) : le travail en studio (cinq directions et un producteur).
- Prochaines specs : [011, éditeur de créature](docs/specs/011-la-trame-editeur-de-creature.md) et [012, parties différentes](docs/specs/012-la-donne-tirage-par-partie.md).
