# Idée : PhotoSkin, des surfaces écrites en nombres et en shader

Note du producteur, 01/01/2027, sur un tweet envoyé par Tom. Lu : le tweet et la page du dépôt `github.com/EddizEge/photoskin`. Pas lu : le code. Rien d'installé, rien de lancé.

**Ce que c'est.** Un skill pour Claude Code, sous licence MIT, publié le jour même (un seul commit, 58 étoiles, marqué expérimental). Il prend un modèle 3D nu affiché par three.js, demande à un générateur d'images (Google Gemini, par l'outil `agy`, forfait Google payant conseillé) de dessiner la « photo » de ce rendu, mesure l'écart, puis écrit la surface en tables de nombres et en shader. Aucune image n'est livrée. Plusieurs états (brûlé, gelé, mouillé, vieilli, rayé) se mêlent endroit par endroit pendant que la page tourne.

**Pourquoi ce n'est pas un outil pour nous.**
- three.js et WebGL seulement : ni Godot, ni moteur de jeu, ni import ou export de modèle.
- Son gain est le poids du téléchargement d'une page web (33 Mo ramenés à 1,2). Il ne gagne rien en mémoire vidéo, son auteur le dit. Pour un jeu Steam, ce gain ne compte pas.
- Il envoie des vues de nos modèles à Google et demande un forfait payant ; c'est un skill à installer, donc l'accord de Tom.
- La matière est inventée par un générateur d'images, pas prise au réel. Notre règle : la référence est le monde réel.
- Nos peaux sont déjà des shaders sans image (`skin_body.gdshaderinc`), et la plaie de la carcasse (spec 054) est déjà un état peint sur le corps.

**Deux idées à garder.**
1. **Des états peints sur le même corps, mêlés par endroit** : mouillé, boueux, enneigé, brûlé, vieux, sur le modèle de la plaie de la spec 054. Une seule table d'états par corps, lue par le shader de peau.
2. **Régler un shader sur une image de référence par la mesure** : rendre la bête sous le même angle qu'une photo réelle (nos fiches de `docs/references`), mesurer l'écart de teinte, de grain et de direction du poil, et corriger les réglages. Aujourd'hui c'est le `juge` qui le fait à l'œil.

**Avis** : travail sérieux et honnête sur ses limites, mais fait pour le web. À ne pas installer. Les deux idées sont à reprendre le jour où l'on refait les peaux.
