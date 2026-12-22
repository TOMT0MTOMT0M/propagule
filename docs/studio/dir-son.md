# Tableau de la direction son (`dir-son`)

Périmètre d'écriture : `godot/audio/**` et ce fichier. Tenu à jour à chaque lot ; une session coupée repart d'ici.

**Personne n'entend.** Ni la direction ni ses agents ne peuvent écouter. « Vérifié » veut dire ici : analysé (niveau de crête et RMS, absence d'écrêtage et de clics, spectrogramme lu, hauteurs mesurées), jamais « ça sonne bien ». Le jugement à l'oreille est celui de Tom, sur des extraits MP3 courts (10 à 30 s) déposés dans `out/studio/son/`.

Ligne de goût (Tom a jugé la première version « slop ») : sobre, peu de couches, du silence, des matières plutôt que des nappes, rien de démonstratif. Références : `docs/references/musique.md`, `son-anti-generique.md`, `voix-creatures.md`. Jeu original : aucune mélodie ni échantillon d'une œuvre existante, tout est synthétisé dans le projet.

## État au 22 décembre 2026 (lecture du code, rien lancé)

- `sound_director.gd` (cellule), `ambience/world_ambience.gd` (rive : vent, rivière, pluie, tonnerre, faune, pas), `voice/` (voix source-filtre), `music/` (motif ré mi si la, `conductor.gd` ajouté par `game/game.gd:98`).
- Trois banques séparées (`sound_bank.gd`, `ambience_bank.gd`, `music_bank.gd`), caches dans `user://`.
- Attente : feu vert du producteur avant tout agent de code.

## Maintenant (trois premiers lots, briefs prêts)

### Lot 1 — La musique présente dès le menu, et sur la mesure
Fichiers : `audio/music/conductor.gd`, `music_bank.gd`, `sequencer.gd`, `score.gd`. Agent `godot-dev` (Sonnet).
1. Menu et globe muets en jeu : trouver pourquoi (`_scene()` du chef, état du jeu lu, bus `Score`, banque pas prête) et faire jouer le motif complet au menu, une version dépouillée sur le globe.
2. Retard d'environ vingt secondes au premier lancement : rendre d'abord les notes de la scène courante (menu), le reste ensuite en fond ; une note prête se joue sans attendre la banque entière ; entrée en fondu, jamais d'attaque au milieu d'une phrase.
3. Vol et danger : les changements de scène se font à la prochaine barre de mesure (ou au prochain temps pour le danger), plus sur un délai en secondes (`FLIGHT_HOLD`).
Fini quand : démo `render.gd` du menu et d'une bascule jour → vol → danger exportée ; bascules mesurées sur la grille (écart < 20 ms) ; premier son du menu < 3 s après un cache vide (chronométré dans le log) ; aucun clic aux raccords.
Extraits : `out/studio/son/01-menu.mp3`, `02-globe.mp3`, `03-vol-danger.mp3`.

### Lot 2 — Une seule banque, gardée entre les âges, et le mixage d'ensemble
Fichiers : `audio/sound_bank.gd`, `ambience/ambience_bank.gd`, `music/music_bank.gd`, `sound_director.gd`, `sound_buses.gd`, `ambience_mix.gd`, `music/mixing.gd`. Agent `godot-dev` (Sonnet). Disjoint du lot 1 sauf `music_bank.gd` : le lot 2 démarre quand le lot 1 a commité ce fichier.
1. Une seule classe de banque (recettes, dossier, version en paramètres ; écriture puis renommage partout), `static`, démarrée une fois : plus de relecture de 19 Mo à chaque retour au menu (optimisation n° 5 et réutilisation n° 25).
2. Sons de l'ouverture mis en cache dès le menu (optimisation n° 9).
3. Mixage : une table de niveaux par bus dans un seul fichier ; cibles provisoires musique −20 LUFS, ambiance −24, voix et événements −16 en crête courte, limiteur sur le maître, crête ≤ −1 dBFS ; la musique s'efface sous la voix et le danger.
Fini quand : mesure LUFS (ffmpeg `ebur128`) d'un rendu de chaque bus et du mélange ; retour au menu sans rechargement (log).
Extraits : `out/studio/son/04-mix-rive-jour.mp3`, `05-mix-rive-nuit-danger.mp3`.

### Lot 3 — Les sons qui manquent sur la rive
Fichiers : `audio/ambience/ambience_voices.gd`, `world_ambience.gd`, `ambience_proof.gd`. Agent `godot-dev` (Sonnet). Disjoint des lots 1 et 2 (sauf `ambience_bank.gd` : n'y ajoute que des noms de recettes, après le lot 2).
Recettes nouvelles, 3 à 4 variantes chacune, sobres : neige creusée, neige projetée (retombée), pas dans la neige profonde (crissement grave, étouffé), ailes en tissu (battement, claquement de toile, glissement), plongée (entrée dans l'eau, filtre immergé, bulles, sortie), première inspiration à la sortie de l'eau, orage (tonnerre proche roulant, rafale), aurore (presque rien : un souffle très haut, facultatif), étoile filante (aucun son réaliste : une seule note de verre lointaine, ou le silence — à trancher par Tom à l'écoute).
API à ajouter à `world_ambience.gd` : `footstep("pierre" | "neige", masse)` (pierre existe déjà), `snow_dig(force)`, `snow_throw(force)`, `wing(kind, force)`, `dive(enter: bool, depth)`, `set_submerged(level)`, `first_breath()`.
Fini quand : chaque recette exportée en WAV, sans écrêtage ni clic, spectrogramme lu ; les branchements sont demandés aux directions (voir plus bas).
Extraits : `out/studio/son/06-neige.mp3`, `07-ailes.mp3`, `08-plongee-inspiration.mp3`, `09-orage.mp3`.

## Ensuite

- **Lot 4 — Voix d'après le corps** (`audio/voice/**`) : la voix lit le vrai corps (masse, longueur du cou, bouche, régime, état : faim, froid, peur) au lieu d'un préréglage ; voix des nouveaux chasseurs ; cris de la portée et son du choix du petit ; chant du motif à l'aube revu. Attend de `dir-creatures` la liste des mesures du corps disponibles.
- **Lot 5 — Faune qui a une vraie voix** (réutilisation n° 27) : les quatre animaux d'ambiance passent par `voice_synth` avec des corps types, situés en 3D.
- **Lot 6 — Pluie qui couvre les pas** : côté son, la pluie et le vent masquent déjà à l'oreille ; la règle (portée d'écoute de la chasseuse réduite sous la pluie) est à écrire par `dir-jeu` ; le son fournit `masking()` (0 à 1) lu par la règle.
- **Cellule** : pouls lié à l'énergie et non au danger (C24) ; claquement de coque (troisième geste propre) ; nuées d'insectes (P21) ; boue.
- Signatures musicales pour portée, choix du petit, première inspiration.

## Plus tard

- Rendu « enregistré » (décision 26) à juger après l'écoute de Tom.
- Sons selon la taille du joueur (couches fines actives seulement dans leur plage).
- Options de son (volumes par bus) avec `dir-jeu`.
- Portage en Rust de la synthèse : seulement si beaucoup d'individus crient.

## Demandes aux autres directions (à envoyer après le feu vert, quand l'API existe)

| À | Quoi | Où |
|---|---|---|
| `dir-jeu` | Jouer `footstep("pierre", …)` quand `ground.sample().w` dit roche | `shore/shore_stage.gd` `_on_step` (~771-784) |
| `dir-jeu` | Appeler `dive()`, `set_submerged()`, `first_breath()` ; sons de portée et de choix du petit | `shore/shore_stage.gd`, `shore/brood_view.gd`, `game/ebb.gd` |
| `dir-jeu` | Spec de la règle « la pluie couvre le bruit des pas », lisant `masking()` | `docs/specs/` |
| `dir-jeu` | Dire si `game.gd` expose au chef l'écran courant (menu, lignée, globe) | `game/game.gd:98` |
| `dir-monde` | Appeler `snow_dig`, `snow_throw`, pas « neige » selon la profondeur ; signaux d'aurore, d'étoile filante, d'orage | `snow/snow.gd`, `snow/spray.gd`, `weather/` |
| `dir-creatures` | Signal de battement d'aile et de claquement de toile (force, type) ; mesures du corps pour la voix ; liste des nouveaux chasseurs | `locomotion/veil_*.gd`, `wing_pose.gd`, `creature.gd` |
| `dir-technique` | Banque unique `static` : accord sur la durée de vie (annulation à la fermeture seulement) ; chargement en fil au menu ; ajout éventuel de bus dans `project.godot` | `game.gd` `_clear_age`, `project.godot` |

## Demandes reçues

Aucune.

## Fait

- 22/12 : lecture des sources, tableau écrit, briefs des lots 1 à 3 prêts. Aucun code touché.

## Notes au producteur

- 22/12 : en attente du feu vert. Rien à faire écouter pour l'instant.
