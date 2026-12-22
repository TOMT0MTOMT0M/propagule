# Banques et caches

Mis à jour le 22/12/2026.

Calculer les sons prend du temps. Trois **banques** le font en arrière-plan, gardent le résultat en mémoire et l'écrivent sur disque pour les lancements suivants. Retour à [la vue d'ensemble](README.md).

## Les trois banques

| | Cellule | Ambiance | Musique |
|---|---|---|---|
| Fichier | `sound_bank.gd` | `ambience/ambience_bank.gd` | `music/music_bank.gd` |
| Rend | les sons de `Voices.NAMES` (`sound_voices.gd`), environ 19 Mo | des couches et des sons de la rive et de l'ouverture, à la demande | chaque note que la partition demande, et les signatures courtes |
| Dossier | `user://audio_cache` | `user://audio_cache_ambience` | `user://audio_cache_music` |
| `VERSION` | 3 | 1 | 1 |
| Fichiers suivis (`SOURCES`) | `sound_voices.gd`, `sound_canvas.gd` | `ambience_voices.gd`, `voice_synth.gd`, `voice_body.gd`, `voice_gestures.gd`, `sound_canvas.gd`, `sound_voices.gd` | `instruments.gd`, `motif.gd` |
| Partage | banque `static` du directeur | données `static` partagées | une par chef d'orchestre |

`fetch(nom)` rend `null` tant que le son n'est pas prêt : un appel trop tôt reste muet, sans erreur.

Deux sons ne passent par aucun cache disque : la **Trame** (recalculée à chaque création du nœud, dans un fil) et les **cris** (calculés au premier cri, voir [voix-des-creatures.md](voix-des-creatures.md)).

## Fils de travail et priorités

Tout passe par `WorkerThreadPool`.

- Cellule : un groupe en basse priorité, lancé à la création du premier `SoundDirector`.
- Ambiance : `AmbienceBank.prepare(noms)` ajoute un lot en basse priorité ; un même nom n'est jamais demandé deux fois.
- Musique : d'abord les notes **urgentes** (première mesure des scènes `menu`, `globe`, `germ`) en haute priorité, puis le reste en basse priorité (`pump()`, appelé à chaque image).

## Préchauffage depuis le menu

Dès que la musique joue, le chef d'orchestre (`_warm()`) demande à la banque d'ambiance les couches de l'ouverture (`Opening.LAYERS` et `CUES`) et les boucles de la rive (`WorldAmbience.LOOPS`). Les pas, gestes et appels de faune sont calculés à l'arrivée sur la rive.

## La clé : quand un son est recalculé

Chaque fichier s'appelle `<nom>.<clé>.res`. La clé est faite de `v<VERSION>` et d'une empreinte MD5 (8 caractères) des fichiers suivis : un par fichier pour la cellule et la musique, une seule pour l'ensemble en ambiance.

- Modifier un fichier suivi change la clé : **toute** la banque est recalculée au lancement suivant, et les anciens fichiers sont effacés.
- Dans un jeu exporté, les sources ne sont pas lisibles : **il faut alors augmenter `VERSION`** quand une recette change.
- Une recette placée dans un fichier non suivi ne change pas la clé : augmenter `VERSION`.

## Écriture sûre

Chaque son est écrit dans un brouillon `<nom>.<processus>.<fil>.tmp.res`, puis renommé. Deux jeux ouverts en même temps ne lisent jamais un fichier à moitié écrit. Si le disque refuse, rien n'est signalé : le son reste en mémoire et sera refait la fois suivante.

## Arrêt à la fermeture

- `SoundDirector.shutdown()` (statique) : abandonne les sons de la cellule pas encore commencés. Appelé par `game.gd` (`_leave_game`) et sur la demande de fermeture de la fenêtre.
- `AmbienceBank.shutdown()` (statique) : appelé quand le chef d'orchestre sort de l'arbre.
- Musique : `cancel()`, à la sortie du chef.

`cancel()` d'une instance de banque d'ambiance n'abandonne rien, puisque la banque est partagée.

## Vider un cache sans risque

Jeu fermé, supprimer l'un des trois dossiers (ou les trois). Ils ne contiennent que des sons recalculables. Sous Windows, `user://` est par défaut `%APPDATA%\Godot\app_userdata\PROPAGULE\` (nom du projet dans `project.godot` ; chemin standard de Godot, non revérifié sur disque). Ne supprimer que les dossiers `audio_cache*` : `user://` contient aussi les réglages et les parties.

## Premier lancement

- Avant le lot 1, le menu restait muet tant que toute la banque n'était pas prête, une vingtaine de secondes.
- À cache vide, première note mesurée à 2,15 / 2,67 / 3,10 / 2,73 s (machine chargée).
- Caches pleins, mais avec quatre autres Godot ouverts : 2,6 à 6,0 s depuis le lancement du moteur. Trop variable pour conclure. **Cible : 3 s**, à remesurer machine au calme.

Pour la mesurer : le log affiche `MUSIC: first note after X.XX s` (temps depuis le démarrage du moteur, chargement du jeu compris).

## Limites connues

- Le délai des autres banques au premier lancement n'a pas été mesuré pour ces pages.
- Tant que les voix de la faune ne sont pas calculées, la rive joue d'anciennes recettes de secours.
