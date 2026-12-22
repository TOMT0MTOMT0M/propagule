# Tableau de la direction son (`dir-son`)

Périmètre d'écriture : `godot/audio/**` et ce fichier. Tenu à jour à chaque lot ; une session coupée repart d'ici.

**Personne n'entend.** Ni la direction ni ses agents ne peuvent écouter. « Vérifié » veut dire ici : analysé (niveau de crête et RMS, absence d'écrêtage et de clics, spectrogramme lu, hauteurs mesurées), jamais « ça sonne bien ». Le jugement à l'oreille est celui de Tom, sur des extraits MP3 courts (10 à 30 s) déposés dans `out/studio/son/`.

Ligne de goût (Tom a jugé la première version « slop ») : sobre, peu de couches, du silence, des matières plutôt que des nappes, rien de démonstratif. Références : `docs/references/musique.md`, `son-anti-generique.md`, `voix-creatures.md`. Jeu original : aucune mélodie ni échantillon d'une œuvre existante, tout est synthétisé dans le projet.

## État au 22 décembre 2026 (lecture du code, rien lancé)

- `sound_director.gd` (cellule), `ambience/world_ambience.gd` (rive : vent, rivière, pluie, tonnerre, faune, pas), `voice/` (voix source-filtre), `music/` (motif ré mi si la, `conductor.gd` ajouté par `game/game.gd:98`).
- Trois banques séparées (`sound_bank.gd`, `ambience_bank.gd`, `music_bank.gd`), caches dans `user://`.
- Attente : feu vert du producteur avant tout agent de code.

## En cours (à relire d'abord si la session a été coupée)

- Feu vert reçu le 22/12. Consigne : enchaîner les lots sans attendre, tableau à jour à chaque lot ; pour 19 h 45 tout commité, aucun agent en cours, fenêtres Godot fermées, note finale au producteur.
- Lot 1 (musique) : rendu, relu, commité `cab1414`. `verify.sh` lancé après ce commit (résultat dans « Notes au producteur »).
- Lot 3 (sons de la rive) : commité `fec5cda`. Branchements acceptés par `dir-jeu` (pierre, neige, plongée, ailes, sous l'eau, première inspiration mémorisée, aurore, étoile filante, `shutdown()`) ; `dir-monde` ajoutera `dug(force)` et `thrown(force)` dans `snow/snow.gd`. **Noms des méthodes de `world_ambience.gd` gelés jusqu'à ce soir.**
- Lot 5 (voix d'après le corps) : commité `a120ef4`. Branchements demandés à `dir-creatures` (`creature.gd` `_build_voice`, graines, `set_voice_state`) et à `dir-jeu` (état, genre du chasseur, portée).
- Lot 2 (banques d'ambiance et de musique partagées, ouverture préparée au menu, table de mixage, effacement de la musique) : agent lancé. Écrit dans `sound_bank.gd`, `sound_buses.gd`, `sound_director.gd`, `ambience/ambience_bank.gd`, `opening_soundtrack.gd`, `ambience_mix.gd`, `music/mixing.gd`, `music_bank.gd`, `conductor.gd`, `render.gd`. Non commité tant que non relu.
- Lot 8 (sons de détail) : commité `e19f85e`, branchements demandés à `dir-jeu` (message en file d'attente).
- Lot 2 : commité `7d6837f` ; `dir-technique` prévenue (erreur de cache corrigée, optimisation n° 9 faite). Deux lignes de niveau de pluie à appliquer dans `world_ambience.gd` (`"drizzle": 0.42 * …`, `"downpour": 0.32 * …`) : confiées à l'agent du lot 6 qui tient ce fichier ; à vérifier à son retour.
- Voix d'après le corps branchée par `dir-creatures` dans `locomotion/creature.gd` (`3040082` : masse, cou, tête, préréglage ; `species_seed`, `individual_seed` ; `set_voice_state`). Vérifié par un cri sans erreur dans le log seulement ; reste à `dir-jeu` l'état, le genre du chasseur et la portée.
- Lot 4 (Trame) : commité `083a2f9`, `dir-creatures` et `dir-jeu` prévenues (comment relier).
- Lot 6 (faune et annonces) : commité `b73472f` puis `96e2498` (correction d'une erreur de la direction : paramètre renommé à moitié, `world_ambience.gd` ne compilait pas pendant une minute ; revérifié par la rive sans fenêtre). Niveaux de pluie baissés (`drizzle` 0,42, `downpour` 0,32), `BUS_GAIN` supprimée. Branchements demandés à `dir-jeu` : `set_fauna_seed`, `announce`, et ne plus couper la faune la nuit (`shore_stage.gd` ~896).
- Aucun Godot entre 13 h 03 et le message « DLL copiée » de `dir-technique` ; ensuite relancer `bash scripts/verify.sh` (les tests Rust sont annoncés au vert depuis `54162d2`).
- Lot 9 (cellule) : commité `66b63d9`, branchements demandés à `dir-jeu` (`set_energy`, `draft_offer`, `ui_accept` / `ui_back`, `shell_clap` au Kyste).
- Lot 10 (finitions) : commité `0c5d10a`. Décisions provisoires 75 à 79 ajoutées à `docs/propositions/decisions.md` (`dec5776`), lignes du son mises à jour dans `docs/CHECKLIST.md` (`a68c363`).
- Juge (lecture seule, sans Godot) : note les 26 extraits par l'analyse du signal et rend les dix corrections les plus rentables. À son retour : en faire le lot 12 (corrections du juge).
- Lot 11 (signatures musicales `brood`, `chosen`, `first_breath` avec silence avant ; musique raréfiée sous la pluie forte ; `SoundBuses.set_volume(group, linear)` pour les options) : agent lancé, écrit dans `godot/audio/music/**` et `sound_buses.gd`. Non commité tant que non relu.
- Aucun Godot entre 13 h 48 et le message « DLL copiée » de `dir-technique`.
- **Branché en jeu** (`dir-jeu`, `5342855` pour la rive, puis `game.gd` et `game_world.gd` pour la cellule ; contrôlé par recherche des appels dans le code, pas en jouant) : pas pierre et neige, plongée, ailes et plané, sous l'eau, première inspiration, aurore, étoile filante, boire, mâcher, s'ébrouer, atterrir, se coucher, nuit, souffle, graine de la faune, faune de nuit (`animals = now["mood"] < 3`), annonces, neige creusée et projetée, état et genre de la voix, cris de la portée, `shutdown()` ; cellule : `set_energy`, `draft_offer`, `ui_back` / `ui_accept`, `shell_clap` au Kyste, frôlement. **Pas branché** : frôlement d'herbe haute sur la rive et surfaces sable, mousse, cendre, vase (faute de donnée : attend `matter_at` de `dir-monde`), son de la Trame (attend l'écran et l'animation).
- `dir-monde` a commité les signaux de neige `dug(force)` et `thrown(force)` (`2ab8392`) ; `snow_dig` se limite seul à six sons par seconde (`b1880cc`). `dir-jeu` a pris les quatre lignes de la cellule et le frôlement (code envoyé) : partent avec son lot HUD cellule.
- À faire ensuite, par ordre : (1) premier son du menu : remesuré sept fois caches pleins, sans fenêtre, avec quatre autres Godot en marche : 2,6 à 6,0 s depuis le lancement du moteur (3,30 / 3,11 / 4,98 / 3,32 / 5,98 au menu ; 2,63 / 4,32 en démarrant sur la rive). Trop variable pour conclure : la charge de la machine domine et le chrono compte le chargement du jeu. À remesurer machine au calme (cible 3 s) ; si c'est encore au-dessus, chercher ce que le lot 2 a ajouté avant la première note (préchauffage, attente de la première mesure) ; (2) nuit sous l'averse : la musique n'émerge presque pas sous la pluie (le cri, si) ; choix provisoire de la direction : on laisse, la pluie forte fait taire la musique (à trancher à l'écoute de Tom ; sinon effacer la pluie de 3 dB quand une phrase musicale entre) ; (3) `verify.sh` quand le Rust des autres est stable ; (4) corriger selon l'écoute de Tom.
- `verify.sh` : quatre essais, quatre échecs hors du son (tests réseau, test d'ouverture de `core_sim`, lint de `creature_core`, test `creature_mesh --test trame`), tous sur du Rust en cours d'écriture ailleurs ; la scène de fumée n'a jamais tourné. Contrôle de remplacement après tous les lots : menu, cellule (`--start=play`) et rive (`--start=creature`) lancés sans fenêtre, aucun `SCRIPT ERROR` ni `SHADER ERROR`. À relancer quand le Rust est stable, au plus tard à l'intégration de 19 h 30.
- Consigne de Tom : chaque brief rappelle les skills et boucles de `.claude/` ; la direction refait le contrôle elle-même : `python out/studio/son/tmp/dirson_check.py "out/studio/son/wav/*.wav"`, LUFS par ffmpeg, spectrogrammes lus.
- Reprise après coupure : `git status godot/audio` montre ce que les agents ont laissé ; relire, exporter les extraits dans `out/studio/son/`, `bash scripts/verify.sh`, commiter.
- À prévoir : `dir-jeu` ralentit la phase cellule ; réaccorder ensuite les sons de la cellule liés à la vitesse.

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

- **Lot 5 — Voix d’après le corps et la Donne** (`audio/voice/**`) : la voix lit le vrai corps (masse, longueur du cou, bouche, régime, état : faim, froid, peur) au lieu d'un préréglage ; voix des nouveaux chasseurs ; cris de la portée et son du choix du petit ; chant du motif à l'aube revu. Attend de `dir-creatures` la liste des mesures du corps disponibles.
- **Lot 6 — Faune qui a une vraie voix** (réutilisation n° 27) : les quatre animaux d'ambiance passent par `voice_synth` avec des corps types, situés en 3D.
- **Lot 7 — Pluie qui couvre les pas** : côté son, la pluie et le vent masquent déjà à l'oreille ; la règle (portée d'écoute de la chasseuse réduite sous la pluie) est à écrire par `dir-jeu` ; le son fournit `masking()` (0 à 1) lu par la règle.
- **Cellule** : pouls lié à l'énergie et non au danger (C24) ; claquement de coque (troisième geste propre) ; nuées d'insectes (P21) ; boue.
- Signatures musicales pour portée, choix du petit, première inspiration.

## Effet « waouh » : ce que le son apporte (demande de Tom, 22/12)

L'impression de jeu fini vient de petites réponses justes, pas de couches en plus. Trois familles, à glisser dans les lots au fil de l'eau (petits sujets : agents Haiku après le feu vert).

- **Réponse sonore à chaque action** : rien de ce que fait le joueur ne reste muet. Boire (gorgées au rythme de l'animation), mâcher selon la nourriture, se coucher (poids qui se pose, souffle), se secouer en sortant de l'eau (gouttes), frôler l'herbe haute, atterrir (masse et sol), se retourner vite (frottement de peau), menus et éditeur (touchers de verre très courts, accordés sur le ré du motif, jamais de « bip »).
- **Silence et respiration de la nuit** : la nuit retire des couches au lieu d'en ajouter. Vent plus bas et plus grave, faune rare et lointaine, propre souffle de la créature audible au repos (plus court quand elle a froid ou peur), cœur seulement en danger ; un creux de silence presque total avant l'aube, puis le motif résolu. La musique se tait souvent : elle entre sur un événement, pas en continu.
- **Petits détails qui situent** : gouttes qui tombent des feuilles après la pluie, glace qui craque près de l'eau par grand froid, insecte qui passe près de l'oreille, galet qui roule sous le pas, écho court sous un vestige ou dans le gîte (réflexion courte, pas de grande réverbération), son qui s'étouffe sous la neige qui tombe. Chaque détail n'existe que dans sa plage de taille et de météo.

Pistes retenues de la recherche (agent Haiku, 22/12 ; liens non vérifiés un à un, peu de sources techniques, donc surtout des principes) :

- Une action = deux ou trois couches très courtes (matière, information, émotion), jamais une seule ni cinq. Une créature ou une matière tient en deux ou trois couches.
- Un seul générateur de matière à quatre réglages (sec, humide, mou, dur) pour pas, frottements et impacts : cohérence et variation sans banque de plus.
- Neige : deux paramètres, sèche et froide (crisse, grince) ou humide (sourde), lus de la météo.
- Aile en toile : un claquement bref au retournement du battement, plus un souffle grave ; pas de battement régulier.
- Entrée dans l'eau en deux temps : impact, puis bulles piégées (résonateurs amortis, déjà dans nos références). Sous l'eau : passe-bas vers 500 Hz à 1 kHz, fondu à la sortie.
- Tonnerre en quatre temps : craquement, grondement, queue réverbérée, grave. Aucun modèle n'égale un enregistrement : rester lointain et sobre.
- Nuit : les sons longs et continus pèsent plus que les brefs ; donc baisser le fond avant de raréfier les événements, garder la bande 300 Hz à 3 kHz libre pour la voix et le danger, viser 20 à 30 dB entre le fond et l'événement le plus fort (ordre de grandeur, à valider à l'oreille).
- Construction du corps : transitoires sourds de moins de 60 ms, rien d'aigu ni de rebondissant, niveau qui suit l'avancement réel ; le corps se construit « sans faire de bruit ».
- Interface : pas de clic pour le plaisir du clic ; un son seulement quand il dit ce que l'action a changé.
- Source écartée : un article arXiv cité pour le claquement de membrane a un identifiant douteux ; ne pas le citer sans le relire.

## Specs nouvelles

- **Spec 011, la Trame (éditeur de créature)** : sonoriser les quatre gestes (régime, bouche, yeux, charpente : un toucher de matière par geste, hauteur selon le prix en étoffe) et la **construction du corps** pendant l'inspiration tenue (environ 6 s, abrégeable) : contour qui s'étire (membrane tendue), os qui se déposent (lames de bois sèches, espacées, sur les notes du motif), muscles (frottement sourd), peau qui se referme (souffle qui se ferme), yeux qui s'ouvrent (silence, puis la première inspiration). Le son doit suivre l'animation réelle et supporter le relâché-repris : il me faut de `dir-creatures` des signaux d'étape (`stage(nom, progression)`), pas une durée fixe. Devient le **lot 4**.
- **Spec 012, la Donne (tirage par partie)** : chaque espèce tirée reçoit une voix tirée de son génome (taille, régime, défense) et de son corps (masse ± 20 %, cou, bouche) : c'est le lot « voix d'après le corps », avec une graine par espèce (même partie, même voix) et un trait de voix par genre de chasseur pour qu'on le reconnaisse à l'oreille. Annonce sonore de chaque événement (crue, brume, floraison, troupeau qui couvre le bruit du joueur, carcasse, éboulis) : un son d'approche avant l'image. Devient le **lot 5** ; la règle de masquage (pluie, troupeau) partage `masking()`.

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
| `dir-jeu` | Appeler `SoundDirector.shutdown()` avant `get_tree().quit()` (sinon des tâches de la banque restent en attente si on quitte pendant le premier calcul) | `game/game.gd` `_quit` (~155), ~785, ~936 |
| `dir-jeu` | Dire si `game.gd` expose au chef l'écran courant (menu, lignée, globe) | `game/game.gd:98` |
| `dir-monde` | Appeler `snow_dig`, `snow_throw`, pas « neige » selon la profondeur ; signaux d'aurore, d'étoile filante, d'orage | `snow/snow.gd`, `snow/spray.gd`, `weather/` |
| `dir-creatures` | Signal de battement d'aile et de claquement de toile (force, type) ; mesures du corps pour la voix ; liste des nouveaux chasseurs | `locomotion/veil_*.gd`, `wing_pose.gd`, `creature.gd` |
| `dir-technique` | Banque unique `static` : accord sur la durée de vie (annulation à la fermeture seulement) ; chargement en fil au menu ; ajout éventuel de bus dans `project.godot` | `game.gd` `_clear_age`, `project.godot` |

## Demandes reçues

| De | Quoi | État |
|---|---|---|
| `dir-technique` (22/12) | Banque de `sound_director.gd` `static`, démarrée une fois, `cancel` à la fermeture (optimisation n° 5) | Fait : `static var _bank`, `SoundDirector.shutdown()` ; analyse syntaxique seule, à passer dans `verify.sh` avec le lot 1 |
| `dir-technique` (22/12) | Couches de l'ouverture en cache dès le menu ; `ambience_bank.gd` écrit en `.tmp` puis renomme (n° 9) | Dans le lot 2, après le retour de l'agent du lot 3 (même dossier) |

## Fait

- 22/12, lot 10 (finitions) : cellule : passe-haut à 32 Hz sur les bus `Ambience` et `Sfx`, boucle d'eau allégée, pouls à 73 Hz avec un partiel à 146 Hz ; part d'énergie sous 40 Hz : 23,9 % → 2,5 % (calme), 13,4 % → 2,1 % (poursuite) ; scène calme −24,1 → −24,4 LUFS, poursuite −20,6 → −22,3 (si le grave paraît maigre : remonter `WATER_LOOP_DB`, ne pas retirer le filtre). Nuit sous l'averse remesurée : mélange −17,1 → −18,3 LUFS, averse seule −19,7 ; le cri émerge d'environ 18 dB dans le médium, la musique presque pas. Trame : succion de la bouche assombrie (plus rien au-dessus de 4 kHz). Clé du cache d'ambiance : suit maintenant les fichiers de voix et de synthèse (les sons d'ambiance et de la cellule seront recalculés une fois au prochain lancement). Extraits remplacés : `05`, `19`, `20`, `25`, `26` (les versions d'avant sont dans `out/studio/son/tmp/lot10_before/`). Contrôle de la direction : niveaux remesurés (05 : −18,5 LUFS ; 25 : −24,6 ; 26 : −22,5), spectrogramme de la poursuite relu. Jamais écouté.
- 22/12, lot 9 (`66b63d9`) : tension de la cellule par paliers (0,35 / 0,65 / 1) qui retombe vers 45 % après 4 s sans aggravation ; bouchées en série jusqu'à −6 dB ; halètements, voix d'eau et craquements plus espacés ; pouls créé (`set_energy(value)`, lent et plein à haute énergie, rapide et faible à basse) ; `shell_clap` (troisième geste propre), `draft_offer`, `sigh` (seul, à la fin de la récupération), `brush` ; `ui_hover` refait, `ui_accept`, `ui_back`. Contrôle de la direction : aucun écrêtage ni muet ; scène calme −24,5 LUFS, poursuite −22,9 LUFS ; spectre très chargé sous 200 Hz. Extraits : `out/studio/son/24-cellule-details.mp3` (normalisés), `25-cellule-calme-energie.mp3`, `26-cellule-poursuite.mp3`. Jamais écouté ; le pouls ne joue pas tant que `dir-jeu` n'appelle pas `set_energy`.
- 22/12, lot 6 (`b73472f`, `96e2498`) : faune d'ambiance par `voice_synth` (cinq corps types : échassier 3 kg, sac 200 kg, siffleur 0,2 kg, stridulant 1 kg, nocturne 8 kg ; plus le troupeau), appels situés (direction, distance, air, retard), réponse d'un second individu 4 fois sur 10, seuls le nocturne et le stridulant la nuit ; `set_fauna_seed(value)` (même graine, mêmes espèces) ; `announce(event, level)` pour `crue`, `brume`, `floraison`, `troupeau`, `carcasse`, `eboulis` ; le troupeau entre dans `masking()`. Contrôle de la direction : aucun écrêtage ni muet, espèces distinctes au spectrogramme. Extraits : `out/studio/son/21-faune-appels.mp3`, `22-faune-soir-et-nuit.mp3` (au niveau réel du jeu, donc très bas : −30 LUFS), `23-annonces-evenements.mp3`. Doutes : stridulant électronique, siffleur crépitant, sac et troupeau presque tout sous 200 Hz, fond de vent qui couvre les appels. À faire plus tard : la clé du cache d'ambiance ne suit pas `voice_synth.gd` ni `voice_body.gd` (si la voix change, monter `VERSION` de `ambience_bank.gd`). Jamais écouté ; pas branché.
- 22/12, lot 2 (`7d6837f`) : banque d'ambiance partagée en statique ; le chef d'orchestre préchauffe dès le menu les couches de l'ouverture et les boucles de la rive ; table des niveaux unique dans `sound_buses.gd` (Game +3,5 ; Score −1 ; Voice −5,5 ; World et WorldRiver −3,5 ; WorldBody −7), nouveau bus `Voice`, limiteur sur `Master` ; la musique baisse de 5 dB et l'ambiance de 2,5 dB sous un cri (0,2 s, retour 1,5 s) ; trois banques : écriture de cache sans aucune ligne `ERROR:` (essais à deux instances et dossier supprimé, par l'agent). Mesures de l'agent (LUFS) : musique menu −24,1, jour −24,0, globe −27,2 (le −30 du lot 1 était un rendu hors bus) ; rive calme −26,3 ; averse −17,3 (cible −20 : d'où les deux lignes de pluie). Contrôle de la direction sur les extraits : jour −24,3 LUFS, nuit avec averse et danger −17,1 LUFS (la pluie écrase la voix et la musique). Extraits : `out/studio/son/04-mix-rive-jour.mp3`, `05-mix-rive-nuit-danger.mp3`. Jamais écouté.
- 22/12, lot 4 (`083a2f9`) : `godot/audio/trame/trame_sound.gd` (nœud), `trame_mix.gd`, `trame_voices.gd`, `trame_proof.gd`. API : `stage_started`, `stage`, `stage_finished`, `bone_set(length_m, position)`, `part_set(kind)`, `gesture(kind, cost)`, `refuse()`, `open()`, `close()`, `is_ready()`, signal `breath_wanted`. Os accordés sur le motif, muscles liés à la vitesse de progression, peau qui s'assombrit, recul sans clic. Contrôle de la direction : aucun écrêtage ni muet, étapes distinctes au spectrogramme, extraits vers −27 LUFS. Extraits : `out/studio/son/18-trame-gestes.mp3`, `19-trame-construction.mp3`, `20-trame-interrompue.mp3`. Doutes : succion de la bouche avec une traînée aiguë, peau qui peut sonner « whoosh », niveaux non calés contre la musique. Jamais écouté ; rien n'est branché (l'écran et l'animation n'existent pas encore).
- 22/12, lot 8 (`e19f85e`) : pas `sable`, `mousse`, `cendre`, `vase` ; `drink()`, `chew(kind)`, `lie_down(mass_kg)`, `shake(mass_kg)`, `land(mass_kg, speed)`, `brush(speed)`, `set_breath(rate, depth, cold)`, `set_night(level)` ; gouttes après la pluie, craquement de glace et insecte joués seuls. Contrôle de la direction : aucun écrêtage, aucun muet, bords à zéro. Extraits (gain d'écoute de +18 à +22 dB, pas le niveau du jeu) : `out/studio/son/14-pas-matieres.mp3`, `15-gestes-du-corps.mp3`, `16-souffle.mp3`, `17-details.mp3` (ce dernier touche 0 dB en crête dans le MP3). Doutes : souffle au repos peut-être inaudible sous le vent, sable et frôlement proches d'un bruit sans forme, 62 sons de plus à calculer au premier lancement. Jamais écouté ; rien n'est branché.
- 22/12, lot 1 (`cab1414`) : cause du silence : à cache vide le chef attendait toute la banque (une vingtaine de secondes), le choix de lignée était forcé au silence, le globe rejouait le menu sur des mesures vides. Maintenant : premières mesures rendues d'abord (premier son mesuré à 2,15 / 2,67 / 3,10 / 2,73 s à cache vide, machine chargée), le choix de lignée garde le motif, scène `globe` (harpe seule, motif deux fois plus lent), bascules à la barre (vol) et au temps (danger), écarts de 0,3 à 2,7 ms dans le rendu hors ligne. Contrôle de la direction : menu −26 LUFS, globe −30 LUFS (très creux, à remonter au lot 2), vol et danger −22 LUFS ; aucun clic. Extraits : `out/studio/son/01-menu.mp3`, `02-globe.mp3`, `03-vol-danger.mp3`. Jamais écouté ; pas essayé en fenêtre.
- 22/12, lot 5 (`a120ef4`) : `VoiceBody.from_body(measures, species_seed, own_seed)`, `hunter_trait(genre)` (`runner`, `ambush`, `sky`, `fan`, `raider`, `rival`), `setup_from_body`, `set_state({hunger, cold, fear, fatigue})`, gestes `brood` et `chosen`. Fondamentales mesurées : 1143, 390, 205, 170, 73 Hz pour 0,5, 5, 19, 60, 300 kg ; exports identiques à graines égales. Extraits : `out/studio/son/10-voix-cinq-corps.mp3`, `11-voix-chasseurs.mp3`, `12-voix-etats.mp3`, `13-voix-portee.mp3`. Doutes : sifflement du `sky` très pur (électronique ?), beaucoup de grave sous 90 Hz pour les gros corps, petits d'une portée proches en hauteur. Jamais écouté ; rien n'est branché.
- 22/12, lot 3 (`fec5cda`) : recettes `neige`, `neige_mouillee`, `snow_dig`, `snow_throw`, `wing_beat`, `wing_snap`, `wing_glide`, `dive_in`, `dive_out`, `underwater`, `first_breath`, `gust`, `aurora`, `meteor`, deux tonnerres de plus. API dans `world_ambience.gd` : `footstep` (avec `"neige"`, `"pierre"`), `set_snow_wetness`, `snow_dig`, `snow_throw`, `wing(&"beat"|&"snap", force)`, `set_glide`, `dive(entering, speed)`, `set_submerged`, `first_breath`, `aurora`, `meteor`, `masking`. Analysé seulement, jamais écouté : crêtes de −8 à −1,1 dBFS, aucun fichier muet. Extraits : `out/studio/son/06-neige.mp3`, `07-ailes.mp3`, `08-plongee-inspiration.mp3`, `09-orage-ciel.mp3`. Doutes à l'écoute : `first_breath` (peut sonner frottement plutôt que respiration), `aurora` (peut siffler, facultative), neige (peut sonner « bois »), `wing_glide` (air sans caractère de toile). Rien n'est encore branché dans le jeu.
- 22/12 (`08cf5d6`) : banque de la cellule gardée entre les âges (`SoundDirector.shutdown()` à la fermeture).
- 22/12 : lecture des sources, tableau écrit, briefs des lots 1 à 3 prêts. Aucun code touché.

## Notes au producteur

- 22/12, fin des lots 1, 3 et 5 : note envoyée. `verify.sh` lancé deux fois : `VERIFY: FAIL (cargo test)` les deux fois, sur des tests Rust hors du son (`server --test net` puis `core_sim --test opening`) ; la scène de fumée n'a donc pas tourné. Les lots sont « analysés, non vérifiés par `verify.sh` » : à relancer quand les tests Rust repassent. Extraits à faire écouter : `out/studio/son/01` à `03`, `06` à `13`.
