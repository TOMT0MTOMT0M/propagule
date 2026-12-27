# Parties entre amis

Spec : `docs/specs/038-parties-entre-amis.md`. Décisions 211 à 213. ADR 0003. Mené par le producteur.

## Ce que c'est

Deux à quatre amis dans le même pays. L'un d'eux héberge la partie dans son jeu : c'est le serveur. Pas de serveur en ligne. À terme, on entre par une invitation Steam.

## Ce qui existe (27/12/2026)

**Rien ne se voit encore à l'écran.** Le socle est en place et prouvé par des tests :

| Brique | Où | Ce qu'elle fait |
|---|---|---|
| Lien | `crates/server/src/client.rs`, `server.rs` | Le client sait en 10 s que l'hôte est parti ; une connexion sans réponse s'arrête en 10 s ; un refus dit pourquoi. Événements de lien : `take_link_events()` des deux côtés |
| Deux transports en un | `crates/transport/src/both.rs` | Un seul serveur sert l'hôte par le canal mémoire et les amis par le réseau. Le pair `n` d'un côté devient `2n`, de l'autre `2n + 1` |
| La rencontre, format | `crates/protocol/src/party.rs` | Messages, empreinte du pays (`WorldStamp`), envoi d'un corps en morceaux de 448 octets, place d'un corps en 40 octets environ |
| La rencontre, session | `crates/server/src/party.rs` | `PartyHost` et `PartyGuest` : qui est là, avec quel corps, où. Indépendante du serveur de la cellule |
| Suivre un ami | `crates/server/src/follow.rs` | Où le dessiner à cet instant : 120 ms en arrière, entre deux places reçues, sur les dates de l'émetteur. Une réapparition ne s'interpole pas |
| Le pont | `crates/godot_bridge/src/party.rs`, classe `PartyLink` | Héberger, rejoindre, donner son corps et sa place, lire les événements et la place des amis. **Rien dans `godot/` ne l'appelle encore** |
| Ami robot | `crates/server/examples/friend.rs`, `party_host.rs` | Un ami sans affichage qui entre, marche en rond, réapparaît une fois et part ; et un hôte de la rencontre sans affichage |
| Hôte et invité en processus | `crates/server/examples/host.rs`, `join.rs` | Un hôte sans affichage et un invité robot, pour la phase cellule |

## Comment le lancer

| Besoin | Commande | Verdict |
|---|---|---|
| Les tests des trois crates | `bash scripts/rust.sh test -p protocol -p transport -p server` | 83 tests |
| Un hôte et deux invités en trois processus, hôte tué | `bash scripts/net-amis.sh` | `NET-AMIS: PASS` |
| Un hôte et un ami robot en deux processus | `bash scripts/net-ami-robot.sh` | `NET-AMI-ROBOT: PASS` |
| Un ami robot dans une partie déjà ouverte | `target/debug/examples/friend.exe <adresse:port> --around=<x>,<y>,<h> --radius=4000 --seconds=60` (millimètres) | `LEFT` |
| La suite réseau de la cellule et la charge à douze robots | `bash scripts/net-test.sh` | `NET: PASS` |

Journaux de `net-amis.sh` : `out/net-amis/`.

## Les réglages

`PartyLimits`, dans `crates/server/src/party.rs` : quatre joueurs hôte compris ; 20 places par seconde et par joueur ; silence de 10 s ; vitesse la plus haute admise 120 m/s, avec 20 m d'écart pardonné ; un changement de corps toutes les 10 s ; une réapparition au loin toutes les 5 s ; 256 événements gardés.

Dans `crates/server/src/follow.rs` : 120 ms de retard d'affichage (`DELAY`) ; sans nouvelle place, 100 ms sur la lancée puis arrêt ; un changement de trajet se rattrape en allant 10 % plus vite ou plus lentement ; après un trou, l'écart se referme en 250 ms, sans bond.

## Ce que le jeu devra faire pour s'en servir (M4)

- Passer par `PartyLink` : `host` ou `join`, `set_body`, puis à chaque image `set_place`, `update` et `friend_places`. La classe tient l'horloge, la version des espèces, les conversions et `unroll`.
- Appeler `reappear` à la place de `set_place`, une seule fois, quand le corps réapparaît au loin (gîte, mort, voyage). Sans cela, l'hôte ignore la place quelques secondes. `travel` (`open_world.gd`) dure plusieurs images : suspendre `set_place` dès son début, mais pas `update`, et appeler `reappear` après `player.move_to`. Plus tôt, la réapparition part avec l'ancienne place, et la vraie est ignorée comme un saut interdit.
- Poser le corps d'un ami sans le faire marcher quand son nombre `leaps` change.
- Appeler `update()` à chaque image (la classe tient l'horloge), **même pendant un chargement** : dix secondes sans appel et l'autre côté croit la partie perdue.
- Donner sa place par `set_place` juste avant `update()` : la date d'une place est celle de son envoi, et l'affichage interpole sur ces dates.
- Passer la vraie version des espèces à `world_stamp` : elle vit dans `creature_mesh`.
- Prendre les écarts de place avec `planet::grid::unroll` : `x` est ramené dans un tour du monde.
- Lire les événements à chaque image. Pleine, la file perd d'abord des places, puis des corps, jamais une arrivée ni un départ.

## Limites

- Aucun écran, aucun corps d'ami dessiné : c'est l'étape M4.
- UDP seulement, sans chiffrement, adresse à taper : un outil de développement, pas ce qui sera vendu. Steam fera le relais et l'invitation (M7).
- Jamais essayé entre deux machines, ni à travers un pare-feu.
- Dans « la rencontre », chacun dit où est son propre corps ; l'hôte borne et relaie. Aucune règle de jeu n'en dépend encore.
- Écarts acceptés : voir la spec, « Écarts connus ».
