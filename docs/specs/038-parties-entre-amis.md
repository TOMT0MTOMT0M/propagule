# 038 — Parties entre amis

Décisions 211 et 212 (Tom, 27/12/2026). Audit du code : `out/essaim/producteur/multi/audit.md`. Recherche Steam : `out/essaim/producteur/multi/steam.md`. Mené par le producteur ; les cinq directions restent sur le solo.

## But

Deux à quatre amis jouent dans le même pays. L'un d'eux héberge la partie **dans son jeu** : c'est le serveur. Les autres le rejoignent, à terme par une invitation Steam. Aucun serveur en ligne, aucun compte à créer chez nous, aucune recherche de partie entre inconnus.

Cette spec couvre le socle et le premier pas visible : **voir le corps d'un ami bouger dans son pays**. Partager les bêtes, les coups et la sauvegarde aura sa propre spec, après E7-1b.

## Où on en est (lu dans le code, 27/12)

- La phase cellule passe par `Server` et `Client` ; le transport UDP est prouvé à 2 et 12 robots, avec retard et perte.
- Le monde ouvert n'a ni commande ni serveur : 58 entrées directes du pont vers les règles et le mouvement.
- Un client ne voit jamais l'hôte disparaître ; il ne peut envoyer que 512 octets d'un coup, alors qu'un corps en pèse jusqu'à 2 570.

## Étapes

| Étape | Contenu | Se voit ? |
|---|---|---|
| M1 | Socle : le client sait que l'hôte est parti ; deux transports réunis sous un seul serveur ; événements de lien | non |
| M2 | Un hôte et des invités dans des processus séparés, lancés par un script | non |
| M3 | La rencontre : qui est là, avec quel corps, où, dans quel pays | non |
| M4 | L'ami dans le monde ouvert : son corps, sa robe, sa démarche | oui |
| M5 | Écran « Héberger, Rejoindre » | oui |
| M7 | Transport Steam, salon « amis seulement », invitation | oui |

M6 (la cellule à deux) attend que Tom la demande.

## Règles

### Le lien (M1)

1. Un client qui ne reçoit plus rien de l'hôte pendant 10 s passe à l'état « hôte perdu », avec la raison. Il ne reste jamais « connecté » à un hôte muet.
2. Une tentative de connexion sans réponse s'arrête au bout de 10 s, avec la raison « pas de réponse ».
3. Un refus dit pourquoi : autre version du protocole, partie pleine, autre pays (règle 9).
4. Un serveur accepte à la fois un joueur par le canal mémoire (l'hôte) et des joueurs par le réseau (les amis). L'hôte est un joueur comme les autres : il passe par les mêmes messages.
5. Tout ce qui arrive au lien est un événement que le jeu peut lire : arrivé, parti de lui-même, perdu, refusé.
6. Aucune méthode ne bloque. Le temps est donné par l'appelant, jamais lu sur l'horloge par le protocole.

### Deux processus (M2)

7. `bash scripts/net-amis.sh` lance un hôte sans affichage et deux invités robots dans trois processus, en UDP sur `127.0.0.1`, et rend une ligne `NET-AMIS: PASS` ou `FAIL`. (`scripts/net-test.sh` reste la suite de tests réseau et la charge à douze robots.) Il prouve au moins : les deux invités entrent ; l'hôte tué, chaque invité l'annonce en moins de 15 s et se termine seul (10 s de silence, plus la marge d'une machine chargée).
8. Le script ne laisse aucun processus derrière lui, même en cas d'échec.

### La rencontre (M3)

9. À l'entrée, l'hôte et l'invité comparent la version du protocole et l'empreinte du pays (`server::party::world_stamp`, seule fonction qui la fabrique) : les numéros de version de tout ce qui tire le monde (planète, relief, bois, plantes, faune, troupeaux, espèces, format du corps). Un écart refuse l'entrée avec un message clair. Deux jeux de versions différentes ne se rejoignent jamais.
10. L'hôte donne à l'invité de quoi refaire le pays sans le transporter : graine, lieu, corps fondateur, place de l'hôte. Le terrain, les arbres et les plantes ne passent jamais par le réseau.
11. Chaque joueur envoie une fois la recette de son corps (2 570 octets au plus), la recette de sa cellule et son choix de robe. L'envoi se fait en morceaux de moins de 512 octets, acquittés et répétés : il arrive entier malgré 2 % de perte et des paquets en double ou dans le désordre.
12. Une recette reçue est décodée et validée par `creature_core` avant d'être acceptée ou relayée. Un joueur change de corps au plus une fois toutes les 10 s. Une recette invalide, trop grosse ou d'un autre format est refusée ; elle ne plante personne. Rien d'autre que des octets de recette ne décrit un corps.
13. Chaque joueur reçoit la liste de ceux qui sont là, avec un nom court et une identité stable, et apprend chaque arrivée et chaque départ.
14. Vingt fois par seconde au plus, sans garantie, chaque joueur dit où est son corps : place en millimètres du monde, hauteur, cap, vitesse, virage, et les signes de nage, de vol et de saut. Environ 40 octets. L'hôte relaie à chacun la place des autres.
15. Une place plus vieille que la dernière reçue du même joueur est ignorée.
16. L'hôte borne ce qu'il relaie : une place qui saute plus loin que ne le permet la vitesse la plus haute d'un corps est ignorée, et comptée.
17. Quatre joueurs au plus, hôte compris. Le cinquième est refusé avec « partie pleine ».
18. Quand un joueur part ou se tait 10 s, les autres l'apprennent et son corps disparaît chez eux.
19. Quand l'hôte part, la partie finit pour tous : chaque invité lit « l'hôte est parti ». Pas de passage de relais.

### L'ami dans le monde ouvert (M4)

20. L'invité arrive dans le pays de l'hôte, près de lui.
21. Le corps de l'ami se dessine avec sa recette et sa robe, et bouge d'après les places reçues, avec 100 à 150 ms de retard et une interpolation : pas de saccade à 20 messages par seconde.
22. **Une visite n'écrit rien** : ni la lignée de l'invité, ni `partie-monde.sav`, ni le bestiaire. C'est le premier essai exigé de M4.
23. Dans cette étape, chacun a ses propres bêtes, sa propre heure et ses propres plantes. Le menu le dit en une ligne.
24. Le corps de l'ami met quelques secondes à apparaître (la peau pousse) : il n'est montré qu'une fois prêt.

### Steam (M7)

25. Steam vit dans `crates/transport`, derrière l'option de compilation `steam`, éteinte par défaut. La version jouable et les tests tournent sans Steam et sans compte.
26. `SteamTransport` met en œuvre le trait `Transport` tel quel. Le salon, l'invitation et « un ami veut entrer » sont à côté du trait.
27. Le salon est « amis seulement ». Si l'hôte quitte, le jeu ferme le salon lui-même.

### Écarts connus, acceptés pour le socle

- L'hôte ne passe pas par les messages pour son propre corps dans « la rencontre » : il le donne directement, avec les mêmes bornes que les autres. La règle 4 est tenue pour le serveur de la cellule.
- Un ami qui revient après un plantage peut apparaître deux fois pendant 10 s, ou être refusé si la partie est pleine : à régler avec Steam, qui prouve l'identité.
- Une demande d'entrée de 20 octets reçoit jusqu'à 230 octets : acceptable sur un réseau local, à revoir avant Internet.
- Une réapparition au loin (gîte, mort) a son message, répété jusqu'à l'acquit. Une au plus toutes les 5 s : la suivante attend, et l'ami paraît immobile jusque-là. Sans l'annonce, la place est ignorée quelques secondes. Sans aucune réponse de l'hôte pendant 3 s, l'invité reprend ses places ordinaires. `PROTOCOL_VERSION` vaut 4 depuis ce message : deux copies d'avant et d'après se refusent.
- La première place d'une session est libre : partir et revenir contourne la borne de saut.
- L'invité ne borne pas les places venues de l'hôte. Godot borne `host_mm` au pays, pôles exclus, avant d'y faire naître le joueur, et lit la hauteur sur le sol (`open_friends.gd`).
- Après un trou de places, la position se rattrape en douceur, mais le cap, l'assiette et l'inclinaison sautent d'un coup.
- L'essai « une visite n'écrit rien » (règle 22) est dans `scripts/net-amis-godot.sh`, sur une doublure du monde ouvert. M4 n'est pas finie tant que `open_world.gd` n'appelle pas `OpenFriends` et que le corps d'un ami n'a pas été vu à l'écran.
- Une vie de lignée illisible est renommée `.illisible` avant l'entrée de l'invité, comme en solo : c'est une lecture de sa partie, pas une écriture de la visite (règle 22).
- `world_stamp` ne couvre pas la table des lieux (règle 9) : deux versions qui la rangent autrement s'accepteraient et montreraient deux lieux. Il faudra donner la clé du lieu, et non son rang.
- La ligne de menu de la règle 23 n'existe pas encore.
- La naissance à 5 m, la marge des pôles et les bornes de vitesse et de hauteur d'un ami sont écrites en GDScript : à remonter dans le pont.
- `world_stamp` reçoit la version des espèces en argument : elle vit dans `creature_mesh`, dont `server` ne dépend pas. Le pont la passe.

## Hors périmètre

- Bêtes, coups, plantes, heure et sauvegarde partagés (spec suivante, avec l'ADR 0009 sur « chacun fait foi pour son corps »).
- Migration d'hôte, reprise après coupure, pause à plusieurs.
- Internet sans Steam : pas de serveur de rencontre, pas de percement de NAT.
- La cellule à deux.

## Preuves de fin

| Étape | Preuve |
|---|---|
| M1 | tests Rust : hôte coupé, l'invité le sait en 10 s ; un client mémoire et un client UDP sur le même serveur ; connexion sans réponse |
| M2 | `NET-AMIS: PASS`, trois processus |
| M3 | test à deux clients : corps de 2 570 octets reçu entier avec 2 % de perte ; places suivies ; départ vu ; autre empreinte refusée ; recette invalide refusée ; cinquième joueur refusé |
| M4 | hôte et ami-robot en Rust sans fenêtre, puis une seule fenêtre avec un ami-robot ; l'essai « une visite n'écrit rien » |

## Ce que le solo doit tenir dès maintenant

Transmis aux directions le 27/12.

1. Le pays a son horloge : heure, jour, plantes mangées, carcasses et nombres d'espèces n'appartiennent pas à la vie d'un joueur.
2. Une règle qui parle du joueur prend une liste, ou dit lequel.
3. Tout acte est un verbe envoyé une fois à Rust. Aucune règle ne lit le clavier, la caméra ni un nœud.
4. `moved` reste la seule porte par où la place d'une bête revient aux règles.
5. Une sauvegarde sépare ce qui est au monde de ce qui est à la vie.
6. Un corps se décrit par des octets : recette, cellule, robe.
