# 0001 — Versions figées : Godot 4.7.2, gdext 0.5.6

**Statut :** accepté pour le jalon 0 (22/12/2026). À confirmer par Tom.

## Contexte

Godot 4.8 est stable depuis le 10/12/2026. Trois dépendances ne le suivent pas encore en version publiée : gdext (l'API 4.8 n'est vue que sur sa branche principale), gdUnit4 (6.2.x annonce 4.5 à 4.7.1) et godot_voxel (1.7 construit sur 4.7).

Constaté sur la machine de Tom : Godot 4.7.2 est installé (`GODOT4_BIN`), et le couple gdext `=0.5.6` avec `api-4-7` tourne déjà sur un autre projet.

## Options

- **Godot 4.8.x** : streaming de textures, ombres de contact, occlusion ambiante multi-rebond. Mais pont Rust, tests et terrain voxel non garantis.
- **Godot 4.7.2** : tout l'outillage existe et a déjà tourné ici. On se prive des trois nouveautés de rendu ci-dessus.

## Décision

Godot **4.7.2**, gdext **=0.5.6** avec `api-4-7`, physique Jolt, rendu Forward+. Les versions des crates sont figées dans `Cargo.toml` à la racine.

## Conséquences

- Les nouveautés de rendu de la 4.8 ne sont pas disponibles ; la pipeline du master prompt les traite comme un bonus à venir.
- Les addons repris doivent annoncer la 4.7 (la démo planète Cuberact vise 4.6, les nuages sphériques 4.6+, le rivage 4.7+).

## Révision

Rouvrir quand gdext publie une version avec `api-4-8` et que gdUnit4 annonce la 4.8 en stable. La montée se fait alors sur une branche, avec `verify.sh` comme juge.
