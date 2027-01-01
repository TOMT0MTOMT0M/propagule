# 049. Ce que le monde ouvert dépose dans la Strate

État : **acceptée** par `dir-jeu` (1/01/2027), rien d'écrit. Décisions 319 (point 1) et 320. Jalon : phase créature (5). **[P]** : chiffre provisoire, à régler en jouant.

## But

Trois trouvailles et trois parures de la Strate se gagnaient sur la rive, que l'on ne joue plus. Elles se gagnent de nouveau en vivant dans le monde ouvert, et le joueur le voit sur le moment.

## Ce qui change de sens

| Récompense | Sur la rive | Dans le monde ouvert |
|---|---|---|
| « La nuit intacte », « Anneaux de veille » (titre Lignée Veilleuse) | la partie entière sans morsure ni mort | pareil, d'une aube à la suivante |
| « Les traces de fuite », « Boue de fuyarde » (titre Lignée Fuyarde, 3 fois) | une bête qui chargeait renonce | pareil |
| « Le premier gîte » | entrer dans un gîte de l'autre rive | **remplacé** : dormir dans son gîte jusqu'à l'aube. Il n'y a ni autre rive, ni second gîte |
| « Limon d'en face » (titre Lignée Riveraine) | le même gîte | **remplacé** : gagner une autre berge à la nage. Le nom et le titre restent justes |

Identifiants gardés (`vigil`, `runner`, `riverside`) : un dépôt déjà obtenu le reste. `riverside` suit un compteur neuf, `crossed` ; `den` ne sert plus qu'à la trouvaille.

## Règles

**En Rust, dans `Wild`** (une vie, un joueur ; la Strate ne fait que compter)

1. **Jour intact** (`Unmarked`) : dit à l'aube si, depuis l'aube d'avant ou la naissance, aucune bête n'a blessé cette vie et qu'elle n'est pas morte, de quoi que ce soit. Un coup paré par le gîte, le répit ou l'eau n'est pas une blessure. Une mort compte même si l'on s'est relevé. Quitter et reprendre n'efface rien : la marque se garde dans la sauvegarde, en champ ajouté, sans monter la version.
2. **Nuit au gîte** (`Woke`) : dit à l'aube à qui dort dans un gîte à cet instant, celui de sa naissance compris.
3. **Fuite** (`Escaped`) : au moins une bête charge ou chasse, pendant 1 s en tout [P] ; puis plus aucune pendant 2 s [P] ; et aucun coup n'a blessé ni tué entre-temps. Deux bêtes ensemble font une seule fuite. Se mettre à l'abri, à l'eau ou en l'air est une fuite. Se faire menacer sans charge n'en est pas une.
4. **Autre berge** (`Crossed`) : partir d'une place sèche, nager, reprendre pied au sec à 30 m au moins de là, à vol d'oiseau [P], après 5 s de nage au moins [P]. Au sec : pas plus d'eau que `WETTING`. Voler ou mourir en route annule. Une partie reprise au milieu de l'eau ne compte pas celle-là.
5. Une reprise après une mort, un changement de planète ou le menu de debug (`untouchable`, voyage) ne donnent ni fuite ni berge.
6. Entiers seulement. Mêmes sens, mêmes faits. Le pas de sommeil (un sur huit) ne change ni les durées des règles 3 et 4, ni leurs issues.

**Entre les deux.** Godot dit dans les sens si une bête charge ou chasse (`chased`), comme il dit déjà le contact (`strike`). Il le lit dans la posture que `HerdSim` a rendue. Ni `herds.rs` ni `open_herds.gd` ne changent : ils sont au lot des bêtes.

**À l'écran** (`godot/world/open_strate.gd`, neuf)

7. Le compte s'écrit dans le profil commun (`strate.cfg`) aussitôt, par `Tracker` et `Profile` tels quels. Seule une partie tenue par un joueur écrit : un pilote, un tour ou une preuve garde son profil en mémoire, sauf `--strate-profil=<chemin>`.
8. Un dépôt s'annonce par la goutte de la Strate (`announce.gd`) : jamais sous un voile, en pause, endormi, blessé, en noyade ou poursuivi. Il attend, et s'efface si un danger vient. 15 s entre deux, comme dans la cellule.
9. Il manque une ou deux fuites : une phrase de la vie le dit (« Boue de fuyarde : encore 2 fuites »), après les phrases de survie, jamais à leur place.
10. Textes : « Un jour et une nuit sans être mordue » (Anneaux de veille, et la trouvaille) ; « Échapper 3 fois à une bête qui te charge » ; « Gagner une autre berge à la nage » ; trouvaille du gîte : indice « Là où l'on s'endort. », puis « Une nuit dormie jusqu'à l'aube ». Aucun mot de rive ni de rivière ne reste dans ces lignes.

## Hors périmètre

La couche des lieux (les neuf sites du globe) ; ouvrir la Strate depuis la pause du monde ouvert ; porter une parure sur le corps d'une créature ; de nouvelles récompenses ; un gîte ailleurs (spec de la nuit loin du gîte) ; plusieurs joueurs : la règle est déjà par vie, mais `chased` devra alors dire **qui** est poursuivi.

## Limites assumées

- Longer la berge à la nage sur 30 m compte comme une traversée : la règle ne lit pas la forme de l'eau. L'effort est le même.
- Quand on pourra mordre dans le monde ouvert, tuer la bête qui charge passerait pour une fuite : à fermer dans ce lot-là.

## Fichiers et agents

| Lot | Fichiers | Agent |
|---|---|---|
| S1, règle et pont | `core_sim/src/wild.rs`, `wild/deeds.rs` (neuf), `wild/save.rs`, `tests/wild.rs` ; `godot_bridge/src/wild.rs` (codes 22 à 25, `chased`) | `sim-dev` |
| S2, écran | `world/open_strate.gd` et sa preuve (neufs) ; `world/open_life.gd` (le sens, un signal), `world/open_world.gd` (la création) ; `game/progress/catalog.gd`, `finds.gd` | `godot-dev`, après S1 |

## Preuves de fin

- **Barreau 0** (`cargo test -p core_sim --test wild`) : chaque règle 1 à 6, avec son contraire : mordue le jour, puis nuit calme ; morte de froid ; sauvée et relue entre la morsure et l'aube ; aube vue debout ; charge de 0,9 s ; charge suspendue 1,9 s puis reprise ; coup pendant la charge ; 29 m et 30 m ; envol en route ; vie d'avant, sans le champ neuf.
- **Sans fenêtre** : `OPEN STRATE: PASS`, avec le vrai `WildSim`. Chaque fait monte son compteur une fois ; la troisième fuite dépose ; la goutte attend la fin du danger ; un pilote n'écrit aucun fichier ; un profil qui a déjà `riverside` le garde.
- **Dans le monde ouvert** : `--life=<dossier>` dort jusqu'à l'aube et doit entendre les faits 1 et 2 ; une traversée de lac à la nage entend le 4. La fuite devant une vraie bête, si le pilote y arrive en deux essais ; sinon c'est dit.
- **Une image** de la goutte sur le monde, à l'aube, au `juge`. `save_lock_proof` rejoué (profil partagé).
- Trois relectures (règle et sauvegarde), dont `dir-son`. DLL neuve : posée par la ronde.
- Page `vivre-dans-le-monde.md` et table de `rive-vers-monde-ouvert.md` à jour.

## Choix provisoires, à valider par Tom

Le premier gîte devient la première nuit dormie ; la Riveraine se gagne à la nage ; l'intacte demande le jour **et** la nuit.
