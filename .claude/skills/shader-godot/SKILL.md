---
name: shader-godot
description: Écrit ou modifie un shader Godot de PROPAGULE et le valide (compilation, image, coût). Utiliser pour tout matériau, effet de post-traitement, membrane, eau, peau ou particule.
---

1. **Intention d'abord.** Écris en une phrase ce que le joueur doit voir, d'après `docs/gdd/`. La référence est le réel (microscopie, nature), pas un autre jeu.
2. **Le plus simple qui marche** en Forward+ sous Godot 4.7.2. N'utilise une API marquée expérimentale (`CompositorEffect`, `DrawableTexture2D`) que derrière une interface, et dis-le.
3. **Tout est généré** : bruits, motifs et textures par shader ou par calcul. Aucun asset téléchargé sans passer par `/emprunt`.
4. **Compilation** : Godot ne plante pas sur un shader cassé, il affiche du magenta ou rien, et sort en code 0. Lance `bash scripts/shot.sh <scène> <png>` et lis le log : `SHADER ERROR` est un échec.
5. **Image** : regarde la capture toi-même. Cherche les défauts habituels : facettes, bandes dans les dégradés, scintillement, bords crénelés, transparence triée dans le mauvais ordre, image trop sombre ou saturée.
6. **Coût** : `/budget-perf`, effet activé puis désactivé. Donne le coût en millisecondes.
7. **Réglages exposés** : les paramètres utiles deviennent des `uniform` nommés, avec des valeurs par défaut qui donnent la bonne image.
8. **Qualité** : pour tout ce qui se voit, passe par `/boucle-qualite` et envoie les captures à Tom avec `/capture`.

Subsurface scattering : Forward+ seulement. Triplanar : projette en pose de repos, sinon la texture glisse sur un corps animé.
