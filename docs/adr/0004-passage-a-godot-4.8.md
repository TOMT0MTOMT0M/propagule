# 0004 — Passage à Godot 4.8

Date : 22 décembre 2026. Remplace la version de Godot de l'ADR 0001 ; le reste de l'ADR 0001 tient (gdext `=0.5.6`, `api-4-7`, Jolt, Forward+).

## Contexte

Tom demande la dernière version de Godot pour le rendu (ombres de contact, occlusion ambiante à rebonds multiples, chargement progressif des textures). L'ADR 0001 avait figé 4.7.2 parce que gdext, gdUnit4 et godot_voxel n'annonçaient pas encore 4.8. Depuis : le projet n'utilise ni gdUnit4 ni godot_voxel, et gdext compilé pour l'API 4.7 tourne dans un moteur 4.8 (règle de compatibilité ascendante de godot-rust).

## Essai (branche `essai/godot-4.8`, copie de travail à part)

- Godot 4.8 stable téléchargé du dépôt officiel `godotengine/godot`, empreinte SHA-512 vérifiée, installé dans `T:\tools\godot\4.8\` à côté de 4.7.2.
- Import du projet : 0 erreur. Le pont s'annonce « API v4.7, runtime v4.8 ».
- Lancés sans erreur : `game.tscn` (partie automatique avec captures), `landscape_proof` (17 captures), `locomotion_proof`, `opening_proof` (jusqu'au bout), `weather_proof`, `flight_proof`.
- Image : très proche de 4.7.2 ; lointains un peu plus brumeux. Pas de gain visible tant que les nouveautés ne sont pas activées.

## Décision

Godot **4.8**. Les scripts du dépôt lisent `PROPAGULE_GODOT` (par défaut `T:/tools/godot/4.8/Godot_v4.8-stable_win64_console.exe`) et **plus** `GODOT4_BIN` : cette variable globale pointe sur la 4.7.2 d'un autre projet de Tom, qui ne doit pas bouger.

## Conséquences

- Le pont reste en `api-4-7` : les classes propres à 4.8 ne sont pas appelables depuis Rust tant que gdext ne publie pas `api-4-8`. Côté GDScript et réglages de projet, tout 4.8 est disponible.
- Retour arrière : le moteur 4.7.2 reste installé ; revenir = remettre le chemin dans les scripts, tant qu'aucune ressource n'est enregistrée dans un format propre à 4.8.
- À faire ensuite : activer et juger les nouveautés de rendu une par une, sur captures.
- Performance non mesurée (reportée à la grande optimisation, décision de Tom).
