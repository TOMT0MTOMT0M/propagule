# Réseau : débit et temps de pas

Mesuré le 22/12/2026. Intel Core i7-10700K, 32 Go, Windows 11, rustc 1.100.1, build release. Un autre agent travaillait sur la même machine : les temps sont indicatifs.

Refaire la mesure : `cargo run --release -p server --example load_bots -- 20`

## Conditions

- Simulation à 30 Hz, un instantané par client à 15 Hz.
- Monde de la phase cellule (spec 001) : 2 048 µm de côté, 496 cellules sauvages de 4 espèces, 2 200 nourritures.
- Zone d'intérêt : 12 rayons du joueur + 40 µm, donc 280 µm au palier 3 (entrée en jeu) et 832 µm au palier 7 (le dernier).
- Robots en temps réel pendant 20 s, vraies sockets UDP sur `127.0.0.1`, tout dans un seul processus. Ils mangent et montent de palier pendant la mesure.
- « Dégradé » : 150 ms **dans chaque sens** (300 ms aller-retour), 0 à 20 ms de gigue, 2 % de perte par datagramme.
- Débit compté à l'émission du serveur, en-têtes IP et UDP compris (28 octets par datagramme).

## Résultats

| Cas | Entités visibles (max) | Débit moyen par client | Pire seconde d'un client | Pas serveur médian / p99 / max |
|---|---|---|---|---|
| 2 joueurs | 212 | 4,0 Ko/s | 6,5 Ko/s | 455 / 508 / 627 µs |
| 2 joueurs, dégradé | 217 | 4,9 Ko/s | 13,0 Ko/s | 455 / 519 / 562 µs |
| 12 joueurs | 270 | 3,3 Ko/s | 8,8 Ko/s | 582 / 692 / 1 412 µs |
| 12 joueurs, dégradé | 294 | 4,9 Ko/s | 16,1 Ko/s | 572 / 682 / 885 µs |
| 12 joueurs au dernier palier, dégradé | 1 253 | **26,6 Ko/s** | 111,5 Ko/s | 1 024 / 1 309 / 1 416 µs |

Dans tous les cas, chaque vue reconstruite était identique à celle du serveur au même pas, et tous les clients avaient l'état final en 300 ms au plus après l'arrêt du monde.

- Le débit moyen a doublé ou triplé par rapport au monde minimal précédent : une cellule tourne et accélère sans cesse, la prédiction en ligne droite tombe rarement juste. La nourriture, immobile, ne coûte qu'à son apparition.
- **Le dernier palier dépasse le budget de 16 Ko/s.** Sa zone couvre près de la moitié du monde. Pistes : cadence réduite pour les cellules lointaines ou minuscules à l'écran, positions moins fines quand la vue recule.
- La recette d'une espèce (58 à 98 octets pour les recettes prédéfinies) part une fois, à l'entrée en jeu, répétée jusqu'à l'acquit.
- La latence augmente le débit : le delta se calcule contre le dernier instantané acquitté, donc plus ancien.
- La pire seconde comprend l'entrée en jeu : tant que le premier acquit n'est pas revenu, chaque instantané est complet.

## Budgets provisoires

Vérifiés par `scripts/net-test.sh`, sauf au dernier palier : 16 Ko/s en moyenne par client, 3 ms de p99 pour le pas du serveur. À revoir au jalon 1.

## Pas mesuré

- Le débit montant (client vers serveur), et la mémoire.
- Un vrai réseau, le relais Steam, plusieurs machines ou plusieurs processus.
- Une session longue : 20 s par cas ici.
- Une machine modeste ou un hôte qui affiche le jeu en même temps.
