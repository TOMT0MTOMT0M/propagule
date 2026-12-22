# Réalisme cellules

- **Courants du cytoplasme** — des grains pâles dérivent lentement en boucles, comme dans une cellule végétale qui se brasse toute seule. Effet en jeu : décor seulement. Coût : faible. Phase : cellule.
  Technique : champ de bruit à rotationnel (curl noise) qui advecte des particules de grains ; pas de simulation de fluide.
- **Organites en dérive** — mitochondries, granules et petites vacuoles glissent sur les courants et tremblent en mouvement brownien. Effet en jeu : décor seulement. Coût : faible. Phase : cellule.
  Technique : une seule texture-atlas dans un MultiMesh ; vitesse = le même champ de flux que les grains, avec un petit bruit aléatoire et un recyclage en bord de cellule.
- **Vacuole qui respire** — une grosse vacuole se gonfle lentement puis se vide par cycles réguliers, avec un liseré clair au bord. Effet en jeu : la taille de la vacuole reflète la réserve d'eau, lisible d'un coup d'œil. Coût : faible. Phase : cellule.
  Technique : un disque dessiné en shader, rayon = base + amplitude × sin(temps) ; un seul uniform pour la réserve.
- **Membrane qui frémit** — le contour ondule doucement et se tend à l'approche d'un autre corps, puis reprend sa forme. Effet en jeu : signale le contact sans HUD. Coût : moyen. Phase : cellule.
  Technique : rayon du polygone modulé par bruit basse fréquence ; une impulsion locale stockée dans un tableau de 8 points passé en uniform, avec décroissance exponentielle.
- **Pseudopodes** — la membrane pousse une ou deux extensions courtes vers la nourriture, puis les rétracte. Effet en jeu : décor, ou indice visuel de capture si le jeu le permet. Coût : moyen. Phase : cellule.
  Technique : polygone à rayon polaire modulé par des lobes animés (deux ou trois sinus) ; aucune physique, juste la géométrie recalculée à chaque image.
- **Cellule affamée** — la teinte pâlit, le cytoplasme se densifie en granules sombres et la membrane se resserre. Effet en jeu : la faim se lit à l'œil, sans jauge. Coût : faible. Phase : cellule.
  Technique : un uniform « satiété » de 0 à 1 qui interpole la palette du shader et le rayon de base ; aucun nouvel asset.
- **Cellule repue** — elle gonfle doucement, le halo devient translucide et les granules se dispersent vers la périphérie. Effet en jeu : confirme qu'une bouchée a été bien assimilée. Coût : faible. Phase : cellule.
  Technique : même uniform que la cellule affamée, avec un léger scale et une dispersion des granules par décalage radial.
- **Liseré de lumière** — un fin reflet spéculaire glisse sur le bord de la membrane selon la source de lumière du milieu. Effet en jeu : décor seulement. Coût : faible. Phase : cellule.
  Technique : anneau dessiné avec un fresnel approximé sur la normale du bord ; bruit scrollé pour casser la régularité.
- **Lueur interne** — quelques points lumineux pulsent lentement dans le cytoplasme, chacun avec sa phase. Effet en jeu : décor seulement ; dans le noir, c'est le vivant qui éclaire. Coût : faible. Phase : cellule.
  Technique : sprites additifs avec un dégradé radial, alpha = 0,5 + 0,5 × sin(temps + phase aléatoire), mêmes textures réutilisées.
- **Caustiques sur la membrane** — un motif de lumière ondulante se pose sur la cellule, comme au fond d'une eau agitée. Effet en jeu : décor seulement. Coût : faible. Phase : cellule.
  Technique : texture de caustique animée en mode additif, masquée par le disque de la cellule ; deux couches décalées suffisent.
- **Granules qui décantent** — au repos, les granules denses descendent lentement vers un bord, puis reviennent quand la cellule bouge. Effet en jeu : décor seulement. Coût : faible. Phase : cellule.
  Technique : particules avec une gravité orientée vers une direction fixe et une traînée amortie ; pas de collision.
- **Traînée de mucus** — la cellule laisse derrière elle un film pâle qui s'estompe en quelques secondes. Effet en jeu : décor seulement, ou marque de passage visible par les autres. Coût : faible. Phase : cellule.
  Technique : tampon circulaire de positions récentes, rendu en ligne ou en ruban dont l'alpha décroît avec l'âge.
- **Flagelle qui bat** — un long filament se courbe en ondes qui remontent de la base vers la pointe. Effet en jeu : décor, ou vitesse de nage liée à la fréquence du battement. Coût : moyen. Phase : cellule.
  Technique : Line2D de 10 à 12 points ; l'angle de chaque point = amplitude × sin(temps − index × k), recalculé chaque image.
- **Cils qui balaient** — une rangée de cils au bord bat en vague coordonnée, déplaçant le milieu à côté. Effet en jeu : décor, ou léger courant qui pousse les petits objets. Coût : moyen. Phase : cellule.
  Technique : segments courts dont l'angle suit une sinusoïde déphasée d'un cil à l'autre (onde métachronale) ; une seule boucle de dessin.
- **Noyau qui respire** — le noyau se déforme doucement, comme s'il gonflait et se détendait avec le reste de la cellule. Effet en jeu : décor seulement. Coût : faible. Phase : cellule.
  Technique : ellipse dont les deux axes suivent un sinus lent et opposé, amplitude de quelques pour cent.
- **Fuseau de division** — de fines fibres lumineuses se forment, s'alignent entre deux pôles, puis se raccourcissent. Effet en jeu : annonce la division quelques secondes avant. Coût : faible. Phase : cellule.
  Technique : lignes dessinées avec alpha et positions interpolés selon une progression de 0 à 1 ; aucun nouvel asset.
- **Sillon de division** — la cellule s'étire, un étranglement se creuse au centre, puis deux cellules se séparent avec un léger rebond. Effet en jeu : naissance d'un nouvel individu, sans coupure brutale. Coût : élevé. Phase : cellule.
  Technique : deux polygones dont le rayon se réduit au centre par un masque de shader ; tween sur la progression, pas de physique.
- **Blessure qui se referme** — une déchirure sombre apparaît sur la membrane, puis un fil de cytoplasme se resserre et la plaie se referme en quelques secondes. Effet en jeu : la cicatrisation prend plus de temps quand les réserves sont basses. Coût : moyen. Phase : cellule.
  Technique : masque de disque en shader dont le rayon diminue, plus une polyligne fine dont la largeur se réduit ; quelques grains qui se posent sur la fente.
- **Fuite de granules** — après une blessure, quelques granules s'échappent et dérivent avant de se dissiper. Effet en jeu : lecture immédiate d'un dégât, sobre. Coût : faible. Phase : cellule.
  Technique : petit burst de particules à faible durée de vie, couleur tirée de la palette existante, sans sang ni rouge vif.
- **Ondes de choc osmotiques** — quand l'eau entre ou sort brusquement, la membrane vibre une fois puis s'amortit. Effet en jeu : retour physique d'un changement de milieu. Coût : faible. Phase : cellule.
  Technique : amortissement sinusoïdal sur le rayon, déclenché par un événement ; deux paramètres, pas de simulation.

## Mes 5 préférées

1. **Courants du cytoplasme** — la plus grande différence visuelle pour un coût de shader très bas ; un seul champ de bruit fait vivre toute la cellule.
2. **Vacuole qui respire** — un seul disque animé, et il sert en plus d'information de jeu (réserve d'eau).
3. **Cellule affamée / repue** — un seul uniform partagé qui raconte l'état de la cellule sans aucun HUD.
4. **Blessure qui se referme** — le retour de régénération le plus parlant du lot, pour un coût moyen bien maîtrisé.
5. **Membrane qui frémit** — le contact devient lisible, et le tableau d'impulsions reste petit à passer au shader.
