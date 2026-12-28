# Optimiser la phase créature (Godot + Rust) : document de recherche de Tom

Envoyé par Tom le 28 décembre 2026, collé dans la conversation du producteur. Recopié tel quel, sans les liens (ils n'ont pas passé le collage). C'est une recherche, pas une règle : ce qu'on en tire est dans `campagne-2812.md`. Les chiffres cités sont ceux de leurs auteurs, pas des mesures du projet.

## Godot 4.8 : ce qui sert à la phase créature

Godot 4.8 est stable depuis le 10 décembre 2026.

| Nouveauté 4.8 | Intérêt |
|---|---|
| Streaming des mipmaps de textures (expérimental, Forward+ et Mobile) | Budget de mémoire vidéo fixe pour un grand monde. À activer dans Rendering > Textures > Streaming. |
| `BoneSpaceAdjuster3D` et `skin_scale` | Allonger ou raccourcir un membre dans l'éditeur de créature sans déformer les os enfants. |
| Requêtes physiques sans allocation | Lancers de rayon des pattes jusqu'à plus de 10 fois plus rapides dans certains cas. |
| Ombres de contact en espace écran | Pattes, herbe et cailloux ancrés au sol sans grosse carte d'ombres. |
| Occlusion ambiante à plusieurs rebonds | Peaux colorées moins ternes dans les creux, pour un faible coût. |
| Préservation de la couverture alpha à l'import | La végétation en alpha découpé ne s'éclaircit plus au loin. |
| Suppression de nœuds enfants optimisée | Décharger un groupe : 16 000 retraits passent de 3 134 ms à 14 ms dans leur banc. |
| Jolt 5.6 | Moteur physique plus récent, requêtes qui réutilisent leurs tampons. |

Depuis les versions précédentes :

- 4.6 : l'IK 3D native est revenue (`TwoBoneIK3D`, `FABRIK3D`, `CCDIK3D`, `JacobianIK3D`, `SplineIK3D`).
- 4.7 : lumières surfaciques et fondations Vulkan du lancer de rayons, sans réflexion ni éclairage global prêts à l'emploi. Ne pas bâtir le rendu dessus.

## Architecture Rust (godot-rust)

La règle qui rapporte le plus : simuler les créatures en Rust pur, et ne créer des nœuds Godot que pour celles que le joueur voit de près. Une image se déroule ainsi :

1. La simulation lit des tableaux compacts (position, vitesse, faim, état), un tableau par champ.
2. `rayon` répartit le calcul sur les cœurs, sans aucun appel Godot dans ces fils.
3. Le fil principal écrit le résultat : nœuds pour les proches, `RenderingServer` pour les autres.

Pour les foules, envoyer toutes les transformations en un seul appel `multimesh_set_buffer()` ; la documentation 4.8 recommande cette voie depuis une extension native. Exemple (non compilé) :

```rust
use godot::classes::RenderingServer;
use godot::prelude::*;
use rayon::prelude::*;

// buf.len() == 12 * instance_count du MultiMesh
fn upload(mm: Rid, poses: &[Transform3D], buf: &mut [f32]) {
    buf.par_chunks_mut(12).zip(poses.par_iter()).for_each(|(o, t)| {
        let r = t.basis.rows;
        let p = t.origin;
        o.copy_from_slice(&[
            r[0].x, r[0].y, r[0].z, p.x,
            r[1].x, r[1].y, r[1].z, p.y,
            r[2].x, r[2].y, r[2].z, p.z,
        ]);
    });
    let packed = PackedFloat32Array::from(&*buf);
    RenderingServer::singleton().multimesh_set_buffer(mm, &packed);
}
```

Réglages à appliquer :

- godot-rust 0.5.5 ou plus récent : singletons mis en cache et comptage de références moins coûteux.
- La version 0.5 a supprimé le verrou interne de `Gd<T>`.
- Les niveaux de garde-fous (Strict, Balanced, Disengaged) règlent le compromis vitesse et sécurité. Rester en Balanced en release tant qu'un profil ne prouve pas le besoin.
- En release : `lto = "thin"` et `codegen-units = 1`. En debug : `opt-level = 3` pour les dépendances.
- Pas un appel Rust ↔ Godot par créature et par image : regrouper.

## Créatures procédurales : maillage et skinning

Deux représentations : un aperçu rapide dans l'éditeur de créature, puis un maillage précalculé en jeu. C'est, pour l'auteur du document, le meilleur gain.

Un jeu d'évolution connu emploie des métaballes pour la peau, régénérée en temps réel pendant l'édition ; les poids d'os viennent des parties qui ont produit chaque métaballe, et son auteur signale des torses épais qui cisaillent, faute de poids lisses.

Dans l'éditeur : la technique dite « SDF blend-shell » (projet Kinwild). Un shader de sommets plaque les sommets de formes simples sur leur surface fusionnée, sans extraction d'isosurface ni skinning. Le rendu y est « toon » : tester la qualité avant de l'adopter pour du réaliste.

À la validation de la créature, chaîne proposée, dans un fil de fond :

1. Calculer le champ de distance avec fusion lisse des capsules et ellipsoïdes.
2. Extraire la surface avec « surface nets » (crate `fast-surface-nets`), plus simple et régulier que les marching cubes.
3. Simplifier et générer les niveaux de détail (crate `meshopt`).
4. Calculer les poids depuis les primitives, puis les lisser en 2 ou 3 passes sur le torse.
5. Stocker la position de repos par sommet, pour un triplanaire qui ne glisse pas à l'animation.
6. Mettre le résultat en cache sous une empreinte de l'ADN : une espèce = un maillage partagé.

Les individus d'une même espèce ne diffèrent alors que par l'échelle, la couleur et la phase d'animation.

## Animation procédurale et IK

Décrire les mouvements par intention (« pose le pied », « mords »), pas par os : c'est ce qui permet d'animer un corps inconnu à l'avance. La recherche plus récente (ReConForM) vise le report de mouvement en temps réel en préservant les contacts.

| Distance | Animation | Fréquence conseillée |
|---|---|---|
| Proche | IK complet, queue et oreilles à ressorts, pieds sur le terrain | Chaque image |
| Moyenne | IK analytique à 2 os, sans ressorts | 20 à 30 Hz |
| Loin | Animation cuite en texture, jouée par shader | Carte graphique seule |
| Très loin | Imposteur ou rien | 1 à 5 Hz pour la logique |

Les distances et fréquences sont des points de départ à régler par profilage.

- Près du joueur, nœuds natifs : `TwoBoneIK3D` pour les pattes, `FABRIK3D` ou `SplineIK3D` pour queue et colonne.
- Si les nœuds coûtent trop cher, calculer l'IK en Rust. Un portage Rust des solveurs de Godot mesure environ 0,33 ms pour 75 chaînes de 6 articulations.
- Ne lancer un rayon que quand un pied se lève, vers son point de chute prévu.
- Pour un nombre quelconque de pattes, piloter la démarche par un déphasage par patte, déduit de sa position sur le corps.

## Foules : niveaux de détail, instances, imposteurs

Au-delà de quelques dizaines de créatures, supprimer le `Skeleton3D` par individu : cuire l'animation dans une texture et dessiner chaque espèce en `MultiMesh`.

Préférer une texture d'os à une texture de sommets. Une expérience sur un personnage de 5 000 sommets, 30 os et 300 images donne 0,43 Mo pour les os, contre 24 Mo par niveau de détail pour les sommets.

| Palier | Rendu | Outil à évaluer |
|---|---|---|
| Héros (quelques-uns) | Squelette réel, IK, ragdoll | Natif Godot |
| Proches | Squelette mis à jour 1 image sur N, en décalé | `gdmob` (MobBudget) |
| Foule | Animation cuite sur `MultiMesh` | `gdmob` (MobCrowd), plugin VAT |
| Horizon | Imposteurs (vues précalculées sur un carré) | À écrire ou importer |

Pièges :

- Un `MultiMesh` est visible en entier ou pas du tout : le découper par cellules du monde.
- Changer le maillage de 160 `MultiMesh` en une image a causé des blocages de 24 à 33 ms. Un `MultiMesh` par niveau de détail, affiché ou masqué, a réglé le problème.
- Cuire les cycles de marche de chaque espèce à sa création, en tâche de fond.

Ordre de grandeur annoncé par un vendeur, non testé sur 4.8 : 5 000 personnages passant de 4,4 à 78,3 images par seconde sur carte intégrée.

## IA et écosystème

Le joueur ne doit payer que l'intelligence qu'il peut observer. Trois niveaux :

| Niveau | Représentation | Mise à jour |
|---|---|---|
| Autour du joueur | Individus, perception, décisions par score d'utilité | 10 à 20 Hz, étalée sur les images |
| Zone voisine | Individus simplifiés, déplacement de groupe | 1 à 2 Hz |
| Reste de la planète | Effectifs par espèce et par région | Toutes les quelques secondes |

Techniques qui rapportent :

- Une grille de hachage spatial reconstruite dans `rayon`, au lieu de zones `Area3D` par créature.
- Un budget en millisecondes pour l'IA : ce qui dépasse passe à l'image suivante.
- Une promotion déterministe : un groupe lointain redevient des individus à partir d'une graine, donc les mêmes à chaque visite.
- Des champs de bruit de Perlin pour diriger troupeaux et migrations sans calcul entre agents (article de 2026, à prototyper).
- Des champs de flux partagés quand beaucoup de créatures vont au même endroit, plutôt qu'un chemin par individu.

Les fréquences ci-dessus sont des valeurs de départ, pas des mesures.
