# 13. Réalisme de la lumière et du ciel

- **Rayons dans la brume** — des faisceaux de soleil traversent la brume et les embruns au-dessus des lacs et des deltas. Technique : rayons radiaux en espace écran (flou radial depuis la position du soleil, une dizaine d'échantillons), modulé par une densité de brume bon marché. Effet en jeu : décor seulement, et la lisibilité des zones d'ombre gagne en profondeur. Coût : faible. Phase : les deux.

- **Heure dorée** — au lever et au coucher, la lumière vire à l'ambre et les ombres s'allongent. Technique : LUT de correction colorimétrique 3D interpolée selon l'angle du soleil, plus une courbe de lumière ambiante. Effet en jeu : décor seulement. Coût : faible. Phase : les deux.

- **Ombres de nuages qui passent** — des ombres floues glissent sur le sol et les falaises, et la lumière revient par plages. Technique : masque de nuages scrollé en texture et projeté comme cookie de lumière directionnelle, sans calcul de nuage volumétrique. Effet en jeu : décor seulement, et la visibilité change par zones. Coût : faible. Phase : créature.

- **Étoiles sans pollution** — un ciel nocturne très riche, puisqu'il n'y a plus d'éclairage humain depuis quatre mille ans. Technique : environ 9 000 étoiles (catalogue simplifié de magnitude réelle) rendues en points dans une cubemap précalculée, tournée selon la latitude du joueur. Effet en jeu : décor seulement, et la nuit reste lisible. Coût : faible. Phase : créature.

- **Voie lactée** — la bande laiteuse traverse le ciel, avec un centre plus dense vers le sagittaire. Technique : panorama HDR ou cubemap additive sur le ciel, orienté selon la saison pour rester cohérent. Effet en jeu : décor seulement. Coût : faible. Phase : créature.

- **Lune réelle** — la phase et la position suivent une éphéméride simplifiée, avec les mers et les cratères visibles. Technique : billboard à texture de disque lunaire, halo en shader additif, et lumière directionnelle bleutée de faible intensité. Effet en jeu : la lumière de nuit change d'un cycle à l'autre. Coût : faible. Phase : créature.

- **Aurores boréales** — des rideaux verts et rouges ondulent au-dessus des hautes latitudes, comme l'oxygène réel le montre. Technique : bande procédurale sur une sphère, bruit de Perlin animé le long de l'axe vertical, couleurs fixées sur les raies de l'oxygène. Effet en jeu : décor seulement, mais utile à l'orientation de nuit. Coût : moyen. Phase : créature.

- **Halos atmosphériques** — un anneau pâle à 22 degrés du soleil, parfois des faux soleils de chaque côté, apparaissent quand il y a des cristaux de glace dans l'air. Technique : anneau en shader additif sur le ciel, actif seulement quand la zone est glacée. Effet en jeu : décor seulement, et annonce le gel. Coût : faible. Phase : créature.

- **Lumière à travers les feuilles** — le soleil traverse les feuilles fines et les colore de vert clair ou de jaune. Technique : terme de translucidité dans le shader de feuillage (éclairage enveloppé, couleur transmise), piloté par une texture d'épaisseur. Effet en jeu : décor seulement, et les zones forestières paraissent vivantes. Coût : faible. Phase : créature.

- **Caustiques sur le fond** — des filets de lumière dansent sur le fond peu profond. Technique : deux textures de caustiques scrollées et additionnées, projetées sur le sol immergé. Effet en jeu : décor seulement, et la surface de l'eau se devine. Coût : faible. Phase : les deux.

- **Lumière du vivant** — des organismes luisants éclairent leurs alentours dans le noir, sans ombre portée. Technique : lumières ponctuelles à faible portée sans ombres, à intensité pulsée lentement et couleur bleu-vert. Effet en jeu : petite source de lumière et de repérage pour le joueur. Coût : faible. Phase : les deux.

- **Brume basse sur l'eau** — une nappe de brume reste collée à la surface au lever du jour. Technique : brouillard exponentiel dont la densité dépend de la hauteur, avec un bruit lent pour le mouvement. Effet en jeu : la visibilité change selon l'altitude. Coût : faible. Phase : créature.

- **Vapeur des sources chaudes à contre-jour** — la vapeur des sources s'illumine quand le soleil est derrière. Technique : billboards de particules semi-transparentes, éclairage simulé par un terme de rétro-éclairage dans le shader, sans lumière dynamique. Effet en jeu : décor seulement. Coût : faible à moyen. Phase : les deux.

- **Éclairs lointains** — un orage à l'horizon éclaire les nuages par à-coups. Technique : flash de lumière ambiante très bref, lumière directionnelle courte et luminance de nuage modifiée par shader. Effet en jeu : décor seulement, et annonce un danger. Coût : faible. Phase : créature.

- **Arc-en-ciel après la pluie** — une bande spectrale apparaît quand le soleil est bas et qu'il vient de pleuvoir. Technique : bande en shader sur le ciel, positionnée à 42 degrés du point antisolaire, opacité liée à l'humidité du moment. Effet en jeu : décor seulement. Coût : faible. Phase : créature.

- **Ciel précalculé selon l'angle du soleil** — le dégradé du ciel passe du bleu au rouge sans à-coup. Technique : lookup texture de ciel précalculée une fois (modèle de diffusion de Rayleigh simplifié), indexée par l'angle solaire. Effet en jeu : décor seulement. Coût : faible. Phase : créature.

- **Distorsion de la chaleur** — l'air au-dessus des roches chaudes ondule légèrement. Technique : décalage des coordonnées de l'écran par un bruit lent, dans une passe de post-traitement sans nouveau rendu. Effet en jeu : décor seulement, et les zones chaudes se repèrent. Coût : faible. Phase : créature.

- **Reflets du ciel sur l'eau calme** — la surface reflète le ciel et le soleil quand elle est lisse. Technique : cubemap du ciel réfléchie avec un Fresnel, et un spéculaire qui s'éteint quand les vagues montent. Effet en jeu : décor seulement, et l'état de la surface se lit. Coût : faible. Phase : les deux.

- **Lumière qui s'éteint sous l'eau** — les couleurs disparaissent avec la profondeur, le rouge d'abord. Technique : absorption exponentielle par canal selon la profondeur (loi de Beer-Lambert), couleur de brouillard bleu-vert. Effet en jeu : la profondeur se lit sans indicateur. Coût : faible. Phase : les deux.

- **Poussière dans les rayons** — de fines particules flottent et ne brillent que dans les rayons de soleil. Technique : particules GPU dont l'alpha est modulé par le masque du cône de lumière (lecture de la shadow map), sans éclairage propre. Effet en jeu : décor seulement. Coût : faible à moyen. Phase : créature.

## Mes 5 préférées

1. **Rayons dans la brume** : l'effet le plus visible pour un coût de quelques échantillons en espace écran.
2. **Lumière à travers les feuilles** : un simple terme de shader, et la forêt gagne en vie immédiatement.
3. **Caustiques sur le fond** : deux textures scrollées suffisent pour une eau peu profonde crédible.
4. **Ciel précalculé selon l'angle du soleil** : une seule texture calculée une fois, pour tout le cycle jour et nuit.
5. **Lumière du vivant** : cohérente avec le ton de la Jachère, et elle sert aussi de repère au joueur dans le noir.
