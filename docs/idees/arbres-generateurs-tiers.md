# Idée : reprendre des techniques d'un générateur d'arbres tiers

Note du producteur, 01/01/2027, sur deux tweets envoyés par Tom. **Aucun lot ouvert** (décision 337) ; rien n'a été téléchargé ni installé.

## Ce qui a été regardé

| Source | Ce que c'est | Licence | Verdict |
|---|---|---|---|
| Tweet de Vo Hung, démo `japanese-tree.hungv76.dev` | Quatre arbres japonais en Three.js, quatre saisons, vent, feuilles qui tombent. Trois leviers cités : instances, fusion des matériaux, niveaux de détail | aucun code publié trouvé | des idées seulement ; rien à reprendre |
| Tweet de Tarkin, `freetreegenerator.com` | Générateur d'arbres dans le navigateur, 405 espèces, 8 niveaux de détail, export GLB | conditions maison datées du 31/12/2026 : modèles exportés libres, y compris à la vente ; aucun droit sur le code ni sur les textures d'origine ; modifiables à tout moment ; aucune garantie de non-contrefaçon | **ne pas reprendre ses fichiers** : licence hors de notre liste, éditeur anonyme, origine des photos de feuilles et d'écorce inconnue |
| `github.com/SamG-Coder/ProcThreeTree` (TreeGen Studio), vers lequel le site précédent renvoie | Générateur procédural d'arbres et de plantes, 2 277 modèles, niveaux de détail, vent, greffon Godot 4.5+ | **MIT**, code et plantes produites ; 2 300 étoiles, 1 115 commits | **la seule piste reprenable**, code comme modèles, avec la licence MIT jointe et une ligne dans `THIRD_PARTY.md` |

Le lien entre `freetreegenerator.com` et ProcThreeTree n'est pas établi : le premier affiche seulement un lien vers le second.

## Sécurité

`freetreegenerator.com` : une page, un seul script servi par son propre domaine, aucun téléchargement déclenché à l'ouverture, génération faite dans le navigateur. Un export GLB est une donnée, pas un programme. Rien de suspect vu, mais le site a un jour, son éditeur ne se nomme pas, et seule la lecture a été faite.

## Ce que cela vaut pour nous

Nos arbres sont fabriqués par notre propre code (`godot/landscape/trees/tree_forms.gd`, `species.gd`, `forest.gd`, `tree_far.gdshader`) à partir d'une essence et d'un tirage, semés par `core_sim::woods`. Trois façons de se servir de ProcThreeTree, de la plus sûre à la plus lourde :

1. **Lire son code et reprendre des techniques** dans `tree_forms.gd` : la pousse des branches, les grappes de feuilles en volume à côté des plans de feuilles, la cible de triangles par niveau de détail (environ 5 000 au troisième), l'âge et la décomposition (arbre sain, vétéran, chandelle, tombé). Reste procédural, aucune installation.
2. **Importer quelques modèles GLB** pour des pièces rares (un vieil arbre isolé, une souche). Cela rompt la règle « tout est procédural par défaut » : un arbre importé ne suit ni l'essence, ni le tirage, ni la saison. Demande un téléchargement, donc l'accord de Tom.
3. **Installer son greffon Godot.** C'est un plugin : accord de Tom obligatoire, et il double notre propre chaîne.

**Recommandation** : la voie 1. Avant tout, une image : un de nos arbres et le même arbre fait par TreeGen, au même point de vue du monde ouvert. Si le nôtre tient la comparaison, on ne reprend que l'âge et la décomposition.

## Pas vérifié

Les deux vidéos des tweets n'ont pas été regardées, seulement leur texte. Aucun arbre n'a été exporté ni comparé aux nôtres. Le coût en images par seconde n'est pas connu.
