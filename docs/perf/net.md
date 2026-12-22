# Réseau : débit et temps de pas

Mesuré le 22/12/2026. Intel Core i7-10700K, 32 Go, Windows 11, rustc 1.100.1, build release. Un autre agent travaillait sur la même machine : les temps sont indicatifs.

Refaire la mesure : `cargo run --release -p server --example load_bots -- 30`

## Conditions

- Simulation à 30 Hz, un instantané par client à 15 Hz, zone d'intérêt de 64 m de rayon.
- Monde minimal de 512 × 512 m : 400 créatures sauvages au départ, 1 500 nourritures au plus.
- Robots en temps réel pendant 30 s, vraies sockets UDP sur `127.0.0.1`, tout dans un seul processus.
- « Dégradé » : 150 ms **dans chaque sens** (300 ms aller-retour), 0 à 20 ms de gigue, 2 % de perte par datagramme.
- Débit compté à l'émission du serveur, en-têtes IP et UDP compris (28 octets par datagramme).

## Résultats

| Cas | Entités visibles (max) | Débit moyen par client | Pire seconde d'un client | Pas serveur médian / p99 / max |
|---|---|---|---|---|
| 2 joueurs | 96 | 1,1 Ko/s | 1,9 Ko/s | 84 / 142 / 231 µs |
| 2 joueurs, dégradé | 105 | 2,5 Ko/s | 7,5 Ko/s | 79 / 132 / 148 µs |
| 12 joueurs | 102 | 1,1 Ko/s | 1,9 Ko/s | 162 / 232 / 309 µs |
| 12 joueurs, dégradé | 113 | 2,8 Ko/s | 8,5 Ko/s | 176 / 236 / 271 µs |
| 12 joueurs, dégradé, monde de 128 m | 1 030 | 24,8 Ko/s | 98,6 Ko/s | 372 / 732 / 840 µs |

Dans tous les cas, chaque vue reconstruite était identique à celle du serveur au même pas, et tous les clients avaient l'état final en 300 ms au plus après l'arrêt du monde.

- La latence augmente le débit : le delta se calcule contre le dernier instantané acquitté, donc plus ancien.
- La pire seconde comprend l'entrée en jeu : tant que le premier acquit n'est pas revenu, chaque instantané est complet.

## Budgets provisoires

Vérifiés par `scripts/net-test.sh`, sauf pour le monde de 128 m : 16 Ko/s en moyenne par client, 3 ms de p99 pour le pas du serveur. À revoir au jalon 1.

## Pas mesuré

- Le débit montant (client vers serveur), et la mémoire.
- Un vrai réseau, le relais Steam, plusieurs machines ou plusieurs processus.
- De vraies créatures : pas de génome, de recette, d'animation ni de terrain. Le débit réel sera plus élevé.
- Une session longue : 30 s par cas ici.
- Une machine modeste ou un hôte qui affiche le jeu en même temps.
