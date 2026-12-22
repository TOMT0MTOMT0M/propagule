# Retours de Tom, essai du 22 décembre au soir

Essai à la main, vers 22 h 30, sur l'arbre principal (commit `041dbdd`, donc avec le lot d'herbe `503acc6` qui inondait la console d'erreurs ; annulé depuis par `45d8812`). Créature jouée : quadrupède de 18,4 kg, sprint à 13,8 m/s.

Ordre voulu par Tom : **finir la passe d'optimisation d'abord** (herbe, plans, etc.), puis traiter ce qui suit.

## Ce qui va

- Le ressenti général est bon : « on est sur la bonne voie ».

## Éditeur de créature (la Trame) — à refaire dans cet ordre

1. **Le squelette d'abord**, guidé et simple : queue ou non et où, taille des pattes, forme des jambes, taille du corps, bipède ou quadrupède.
2. **Ensuite seulement** les muscles et la peau se construisent sur ce squelette.
3. **Puis le placement libre** des yeux et de la bouche sur le corps. Aujourd'hui tout traverse le corps et on ne peut pas vraiment choisir l'endroit.
4. **Puis la couleur** et davantage de personnalisation.
- L'éditeur actuel est jugé buggé.

## Déplacement et collisions

- **Trop rapide** : le quadrupède court trop vite (sprint à 13,8 m/s, soit 50 km/h, pour 18 kg). Agréable mais excessif.
- **On traverse la montagne** à grande vitesse : le joueur se retrouve sous le relief et prend des dégâts de chute.
- **Les chasseurs passent aussi sous la montagne** et attaquent par-dessous.
- **Collisions sur tous les objets du décor** : trouver une règle procédurale — on passe par-dessus, on monte dessus ou on est arrêté, selon l'espèce et sa taille.
- **Murs invisibles** rencontrés ; Tom ne sait pas si c'est voulu.

## Pattes et sons de pas (ajout de Tom, 23 h 20)

- **Les pattes tressautent** : à l'arrêt, une patte bouge sans cesse en cherchant à se caler sur le sol. Il faut une règle qui la laisse posée (zone morte, patte verrouillée tant que le corps ne bouge pas ou que l'écart reste petit).
- **Chaque tressautement joue un son de pas** : la patte « tape » en boucle. Le son ne doit partir que pour un vrai pas.
- **Sons des mouvements trop aigus et saturés.** Poser des garde-fous : volume et aigus plafonnés, délai minimal entre deux pas d'une même patte, pas de son sous une vitesse d'impact donnée, limite de voix simultanées.

## Caméra (ajout de Tom, 23 h 25)

- **La caméra traverse le décor** : dans les refuges, ou quand on se colle à un mur ou au sol, elle passe dans le sol et on voit à travers les refuges. Il faut une caméra qui ne traverse rien : elle se rapproche du corps quand un obstacle est entre elle et lui, ne descend jamais sous le terrain, et gère l'intérieur des gîtes (cadrage serré ou parois qui s'effacent proprement).

## Séquence de sortie de l'eau (ajout de Tom, 23 h 30)

- **À refaire** : aujourd'hui on voit une énorme bactérie, grande comme un océan, sortir de l'eau, ce qui casse le réalisme.
- **Voulu** : une toute petite créature qu'on ne distingue pas. Juste un mouvement flou sous la surface et son sillage dans l'eau, qui file vers la berge et la rejoint. On ne voit pas ce que c'est : une part de mystère, à l'échelle juste.

## Rendu en « ultra » (ajout de Tom, 23 h 35)

- **Il manque les effets d'objectif d'un rendu réaliste** : profondeur de champ, flou de mouvement, aberration chromatique, et « un peu de tout ce qu'il y a » de ce genre (à examiner aussi : vignettage, grain, halo des hautes lumières, reflets d'objectif). Joué en « ultra », Tom ne les a pas perçus.
- À vérifier d'abord : lesquels existent déjà et sont trop discrets (la profondeur de champ figure au classement des coûts), lesquels manquent. Puis les régler pour qu'ils se voient sans gêner le jeu, avec un réglage dans les options vidéo pour chacun (certains joueurs coupent le flou de mouvement et l'aberration).
- **Consigne de Tom : repartir des recherches déjà faites, et intégrer directement optimisé.** Les comptes rendus existent dans `docs/references/` : `effet-waouh.md`, `passes-de-rendu.md`, `veille-textures-eclairage.md`, `terrain-photorealiste.md`, `textures.md`, `paysage.md`, `sol-de-pres.md`, `ciel-dans-leau.md`. Avant tout lot de rendu : dresser depuis ces fiches la liste de ce qu'un rendu réaliste demande, cocher ce qui est fait, et poser chaque élément manquant avec son coût mesuré dès le premier commit (file de `docs/studio/perf.md`, méthode de `docs/optimisation/methode-grands-studios.md`), pas optimisé après coup.

## Monde

- **Trop vide** : très peu de créatures, peu de choses à faire.

## Animations

- **Manger et boire** à refaire, plus réalistes.

## Console de la session

- 69 939 lignes, presque toutes la même erreur : `The object does not have any 'meta' values with the key 'tile'` dans `landscape/cover.gd:506` (`_sift_collect`), à chaque image. Cause : le lot d'herbe `503acc6`, jamais passé par un parcours. Annulé.
- Cette inondation a effacé le reste du journal : les autres erreurs de la session ne sont plus lisibles. À la prochaine session, écrire la console dans un fichier.
- À la fermeture : 1 objet d'interface et 30 objets non libérés (fuites connues, non bloquantes).
- La sauvegarde de la rive est écrite très souvent (des dizaines de fois dans la session) : à vérifier.
