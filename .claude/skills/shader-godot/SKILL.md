---
name: shader-godot
description: Écrit ou modifie un shader Godot de PROPAGULE et le valide (compilation, image, coût). Utiliser pour tout matériau, effet de post-traitement, membrane, eau, peau ou particule.
---

1. **Intention d'abord.** Écris en une phrase ce que le joueur doit voir, d'après la fiche `docs/references/` du sujet. La référence est le réel (microscopie, nature), pas un autre jeu.
2. **Le plus simple qui marche** en Forward+ sous Godot 4.8. N'utilise une API marquée expérimentale (`CompositorEffect`, `DrawableTexture2D`) que derrière une interface, et dis-le.
3. **Tout est généré** : bruits, motifs et textures par shader ou par calcul. Aucun asset téléchargé sans passer par `/emprunt`.
4. **Compilation** : Godot ne plante pas sur un shader cassé, il affiche du magenta ou rien, et sort en code 0. Lance `bash scripts/world-check.sh` (petite fenêtre : sans affichage, aucune erreur de shader n'apparaît) et lis le journal : `SHADER ERROR` est un échec.
5. **Image** : regarde la capture toi-même. Cherche les défauts habituels : facettes, bandes dans les dégradés, scintillement, bords crénelés, transparence triée dans le mauvais ordre, image trop sombre ou saturée.
6. **Coût** : on ne le mesure pas (décision 119), on l'écrit dans la page du système : ce que le shader lit, combien de lectures de texture, dans quelles passes il entre. Un shader qui lit `TIME` au sommet ou fait un `discard` entre dans la passe de mouvement et dans la prépasse : dis-le.
7. **Réglages exposés** : les paramètres utiles deviennent des `uniform` nommés, avec des valeurs par défaut qui donnent la bonne image.
8. **Qualité** : l'auteur écrit le shader sans rien lancer ; la session l'essaie (`/verify`), prend les captures (`/capture`) et mène les tours (`/boucle-qualite`).

Subsurface scattering : Forward+ seulement. Triplanar : projette en pose de repos, sinon la texture glisse sur un corps animé.
