# Parties entre amis

Spec : `docs/specs/038-parties-entre-amis.md`. Décisions 211 à 213. ADR 0003. Mené par le producteur.

## Ce que c'est

Deux à quatre amis dans le même pays. L'un d'eux héberge la partie dans son jeu : c'est le serveur. Pas de serveur en ligne. À terme, on entre par une invitation Steam.

## Ce qui existe (27/12/2026)

**Personne ne l'a encore vu à l'écran.** Le socle et la couche du jeu sont en place et prouvés sans fenêtre. `open_world.gd` n'appelle pas encore cette couche : voir « Côté jeu ».

| Brique | Où | Ce qu'elle fait |
|---|---|---|
| Lien | `crates/server/src/client.rs`, `server.rs` | Le client sait en 10 s que l'hôte est parti ; une connexion sans réponse s'arrête en 10 s ; un refus dit pourquoi. Événements de lien : `take_link_events()` des deux côtés |
| Deux transports en un | `crates/transport/src/both.rs` | Un seul serveur sert l'hôte par le canal mémoire et les amis par le réseau. Le pair `n` d'un côté devient `2n`, de l'autre `2n + 1` |
| La rencontre, format | `crates/protocol/src/party.rs` | Messages, empreinte du pays (`WorldStamp`), envoi d'un corps en morceaux de 448 octets, place d'un corps en 40 octets environ |
| La rencontre, session | `crates/server/src/party.rs` | `PartyHost` et `PartyGuest` : qui est là, avec quel corps, où. Indépendante du serveur de la cellule |
| Suivre un ami | `crates/server/src/follow.rs` | Où le dessiner à cet instant : 120 ms en arrière, entre deux places reçues, sur les dates de l'émetteur. Une réapparition ne s'interpole pas |
| Le pont | `crates/godot_bridge/src/party.rs`, classe `PartyLink` | Héberger, rejoindre, donner son corps et sa place, lire les événements et la place des amis |
| Les amis dans le monde | `godot/world/open_friends.gd`, `open_friend_motor.gd` | Tient le lien, dit notre corps et notre place, montre ceux des autres, et rend une visite muette sur le disque |
| Ami robot | `crates/server/examples/friend.rs`, `party_host.rs` | Un ami sans affichage qui entre, marche en rond, réapparaît une fois et part ; et un hôte de la rencontre sans affichage |
| Hôte et invité en processus | `crates/server/examples/host.rs`, `join.rs` | Un hôte sans affichage et un invité robot, pour la phase cellule |

## Comment le lancer

| Besoin | Commande | Verdict |
|---|---|---|
| Les tests des trois crates | `bash scripts/rust.sh test -p protocol -p transport -p server` | 83 tests |
| Un hôte et deux invités en trois processus, hôte tué | `bash scripts/net-amis.sh` | `NET-AMIS: PASS` |
| Un hôte et un ami robot en deux processus | `bash scripts/net-ami-robot.sh` | `NET-AMI-ROBOT: PASS` |
| Le jeu en hôte puis en invité, sans fenêtre | `bash scripts/net-amis-godot.sh` (`--no-build` si tout est construit) | `NET-AMIS-GODOT: PASS` |
| Un ami robot dans une partie déjà ouverte | `target/debug/examples/friend.exe <adresse:port> --around=<x>,<y>,<h> --radius=4000 --seconds=60` (millimètres) | `LEFT` |
| La suite réseau de la cellule et la charge à douze robots | `bash scripts/net-test.sh` | `NET: PASS` |

Journaux de `net-amis.sh` : `out/net-amis/`.

## Les réglages

`PartyLimits`, dans `crates/server/src/party.rs` : quatre joueurs hôte compris ; 20 places par seconde et par joueur ; silence de 10 s ; vitesse la plus haute admise 120 m/s, avec 20 m d'écart pardonné ; un changement de corps toutes les 10 s ; une réapparition au loin toutes les 5 s ; 256 événements gardés.

Dans `crates/server/src/follow.rs` : 120 ms de retard d'affichage (`DELAY`) ; sans nouvelle place, 100 ms sur la lancée puis arrêt ; un changement de trajet se rattrape en allant 10 % plus vite ou plus lentement ; après un trou, l'écart se referme en 250 ms, sans bond.

## Côté jeu : `OpenFriends` (M4)

`godot/world/open_friends.gd` est un nœud, enfant du monde ouvert. Il tient le `PartyLink` et avance seul à chaque image, après le monde, en pause et pendant un chargement aussi. `open_world.gd` n'appelle que trois fonctions :

| Appel | Quand | Ce qu'il rend |
|---|---|---|
| `join(adresse)` | invité, avant de choisir la graine et le lieu ; s'attend (`await`) | vrai : `visit` (`seed`, `site`, `x_mm`, `y_mm`, `heading`) se lit comme une partie gardée. Faux : `refusal` (une phrase, pour le menu) et `ended` ont dit pourquoi |
| `host(port)` | hôte, une fois la graine, le lieu et le corps connus ; 0 : le système choisit, voir `port()` | faux si le lien ne s'ouvre pas ; la partie continue seule |
| `born_of(corps)` | avant d'ouvrir les troupeaux | le corps qui règle la taille des espèces : chez l'invité, le fondateur du pays |

`stop()` quitte la partie ; sortir de l'arbre le fait aussi. Signaux : `ended(reason, detail)`, et `said(words)`, une phrase à montrer telle quelle (`_life._say_words`). Options du monde : `--host=<port>`, `--join=<ip:port>`, `--name=<nom>`.

- **Notre corps** : dit dès que `player` a sa recette, puis à chaque changement. **Notre place** : à chaque image, sauf quand `is_open` est faux. Au retour, elle part une fois par `reappear`. `travel`, donc le voyage et le réveil après une mort, n'a rien à appeler.
- **Le corps d'un ami** pousse par `Creature.grow`, avec la robe de `trame_passage.gd`, comme celui du joueur. Il entre dans le monde une fois sa peau prête. `open_friend_motor.gd` recopie sa place à la place du moteur ordinaire ; pas, voiles et squelette sont ceux de `creature.gd`. Au sol, le relief d'ici donne la hauteur ; en l'air et dans l'eau, c'est la hauteur reçue.
- **`leaps` change** : le corps est reposé d'un coup (`move_to`).
- **Le sol sous un ami éloigné** : les dalles de `open_herds.gd`. Au-delà du sol fin (384 m au moins), le corps est caché, et reposé quand il revient.
- **Les dalles** partent dès qu'un voyage commence et quand la partie finit : personne ne les déplacerait plus avec l'origine.
- **Entrer** s'arrête au bout de 30 s si l'hôte répond sans que son pays ou son corps fondateur arrive, trois fois le silence qui fait croire un ami perdu (10 s). Échap, ou B, abandonne. Un échec ramène au menu, qui dit pourquoi ; un abandon n'y dit rien.
- **La fin de partie** est dite dans le monde. Si elle tombe pendant un chargement ou un voyage, la phrase attend qu'il soit fini.
- **`--join` et `--host`** ne servent qu'à la première ouverture du monde : ensuite, « Continuer » rouvre sa propre partie. Une nouvelle planète du menu de debug ferme donc la partie aux amis.
- **Naître près de l'hôte** : à 5 m de lui, si sa place est dans le pays et hors des pôles ; sinon au lieu de naissance. La hauteur vient du sol, et `foothold` écarte des versants trop raides.
- **Une visite n'écrit rien** : `join` remplace le `SaveFile` du monde par un livre de visiteur, qui répond oui à tout et n'ouvre aucun fichier. Tout ce qui passe par `_file` est couvert ; un nouvel écrivain qui ouvrirait son propre fichier ne le serait pas.

Preuve : `bash scripts/net-amis-godot.sh` (`--no-build` refuse un pont plus vieux que ses sources), d'une copie de travail, 3 à 5 min sans la compilation ni l'attente de la place légère, qu'elle prend deux fois. Elle joue la doublure `open_friends_stage.gd` : les fonctions du monde ouvert pour la place, l'origine et la sauvegarde, sur le vrai sol, sans décor. `--unguarded` rend à l'invité son vrai livre : le verdict doit être `FAIL`.

## Limites

- La ligne de menu de la règle 23 (chacun a ses bêtes, son heure et ses plantes) n'existe pas encore : elle viendra avec l'écran (M5).
- Une vie de lignée illisible est renommée `.illisible` avant l'entrée, comme en solo. C'est la seule écriture possible autour d'une visite.
- `world_stamp` ne couvre pas la table des lieux, et le lien donne le lieu par son rang : deux versions qui la rangent autrement s'accepteraient et montreraient deux lieux. Le pont devra donner la clé du lieu.
- Un joueur sans lignée porte la robe d'essai (`_grow_player`) ; ses amis lui en voient une autre, faute de cellule à envoyer.
- Règles restées en GDScript, à remonter dans le pont : la naissance à 5 m de l'hôte et la marge des pôles (`open_friends.gd`), les bornes de 120 m/s et 3 000 m recopiées de Rust (`open_friend_motor.gd`).
- Le corps d'un ami n'a jamais été regardé à l'écran : la preuve lit sa place, ses pieds et ses pas, pas son image. Le vrai `open_world.gd` ne se construit pas sans carte graphique.
- Poser un corps coûte une image longue (jusqu'à 130 ms pour un corps ailé), une fois par ami.
- Battement, voiles repliées et armement d'un ami sont déduits de sa vitesse : le réseau ne les dit pas. Il ne regarde personne, ne mange pas à l'écran, et les corps se traversent.
- Pendant le chargement de l'invité, l'hôte continue d'avancer : on naît près de la place qu'il avait à l'entrée.
- La partie finie, l'invité reste seul dans le pays, une phrase le dit ; le retour au menu est à décider avec l'écran (M5).
- UDP seulement, sans chiffrement, adresse à taper : un outil de développement, pas ce qui sera vendu. Steam fera le relais et l'invitation (M7).
- Jamais essayé entre deux machines, ni à travers un pare-feu.
- Dans « la rencontre », chacun dit où est son propre corps ; l'hôte borne et relaie. Aucune règle de jeu n'en dépend encore.
- Écarts acceptés : voir la spec, « Écarts connus ».
