# 15 - Réalisme de la végétation (effets peu gourmands)

Chaque idée donne la technique peu coûteuse en sous-ligne (« Technique »). Le coût est celui d'une version tenue sur RTX 3060 Ti.

- **Vent à plusieurs échelles** — les cimes se balancent lentement par rafales, les branches fines tremblent, les feuilles frémissent à leur fréquence propre. Effet en jeu : décor seulement, lecture du vent pour les créatures (les herbes couchées indiquent la direction). Coût : faible. Phase : les deux.
  Technique : shader de sommet, trois termes sinus à fréquences différentes pondérés par la couleur de sommet (R = poids de la branche, G = poids de la feuille) ; rafale globale échantillonnée dans une texture de bruit qui défile avec le vent global.

- **Rosée du matin** — gouttes brillantes en bord de feuille, bruine qui s'évapore à mesure que le soleil monte. Effet en jeu : décor seulement. Coût : faible. Phase : les deux.
  Technique : dans le fragment, un masque de Voronoi à petite échelle modifie la rugosité et ajoute un reflet spéculaire ; un paramètre global « humidité » fait varier le masque au cours de la journée, sans instance supplémentaire.

- **Feuilles qui tombent** — quelques feuilles se détachent lors d'une rafale, planent en oscillant puis se posent au sol. Effet en jeu : décor seulement ; une feuille posée peut signaler une zone calme. Coût : faible. Phase : les deux.
  Technique : GPUParticles3D bornées (quelques dizaines par zone), trajectoire pilotée par une courbe de vent et une oscillation sinusoïdale par particule ; pas de collision, arrêt sur un plan au sol.

- **Pollen en suspension** — poussière jaune-vert qui dérive dans les rayons de lumière, surtout en fin de journée. Effet en jeu : décor seulement. Coût : faible. Phase : créature.
  Technique : GPUParticles3D très peu nombreuses, sprites additifs, éclairage par la lumière directionnelle en contre-jour pour qu'elles scintillent quand elles sont traversées par le soleil.

- **Graines en aigrette qui dérivent** — des graines à aigrette ou samares tournent et glissent dans l'air, puis se déposent. Effet en jeu : décor seulement. Coût : faible. Phase : créature.
  Technique : MultiMeshInstance3D ; la position est calculée analytiquement (base + vent × t + hélice de faible amplitude) dans le shader, sans simulation physique. Le dépôt au sol se fait en fondu.

- **Feuilles grignotées** — des feuilles portent des encoches et des trous, faits par des animaux ou des insectes, ce qui raconte une présence vivante. Effet en jeu : nourriture possible pour certaines créatures. Coût : faible. Phase : créature.
  Technique : trois à quatre variantes de mesh (encoches dessinées dans la texture) choisies par hash de position ; le trou est un seuil sur un masque de bruit en alpha test, sans recalculer le mesh à l'exécution.

- **Translucidité des feuilles** — la lumière traverse les feuilles fines en teinte vert-jaune quand le soleil est derrière. Effet en jeu : décor seulement. Coût : faible. Phase : les deux.
  Technique : terme « back-light » ajouté dans le fragment : produit scalaire entre la normale inversée et la direction de la lumière, multiplié par une texture d'épaisseur et la couleur de la feuille. Méthode faux SSS, bien moins chère que le SSS complet.

- **Branches qui plient au passage** — une créature qui frôle un buisson le fait plier, puis il revient doucement. Effet en jeu : oui, le mouvement signale la présence et sert de repère. Coût : faible. Phase : créature.
  Technique : tableau de positions (jusqu'à huit) passé en paramètre global au shader de sommet ; déplacement pondéré par la distance et la hauteur (poids de couleur de sommet), avec ressort amorti côté CPU sur quelques objets proches seulement.

- **Herbe couchée par les pas** — l'herbe et les fougères se couchent sous les traces. Effet en jeu : signale le passage et le chemin emprunté. Coût : moyen. Phase : créature.
  Technique : texture de « piétinement » orthographique (RenderTarget ou SubViewport) mise à jour à chaque pas, échantillonnée dans le shader d'herbe pour aplatir les brins ; le fondu de la trace est un décroissement dans le temps.

- **Mousse et lichen qui varient** — teintes et densités changent d'un endroit à l'autre, avec un liseré plus clair au sommet des pierres. Effet en jeu : décor seulement. Coût : faible. Phase : les deux.
  Technique : triplanar avec un bruit basse fréquence multiplié par la couleur de sommet ; pas de texture supplémentaire, juste un paramètre de teinte par zone.

- **Lumière qui se glisse entre les feuilles** — taches de lumière mouvantes au sol et sur les troncs, qui suivent le vent. Effet en jeu : décor seulement. Coût : faible. Phase : les deux.
  Technique : projecteur de texture (gobo) animé sur la lumière directionnelle ou une lumière spot, texture de bruit qui défile avec le vent global ; pas de lancer de rayons.

- **Feuilles mortes au sol** — un tapis de feuilles sèches et de brindilles, plus sombre quand il pleut. Effet en jeu : décor seulement ; bruit de pas différent dessus. Coût : faible. Phase : les deux.
  Technique : MultiMesh de petites feuilles semées par zone, couleur et rugosité pilotées par le paramètre « humidité » global.

- **Gouttes qui tombent du feuillage** — quand la rosée s'accumule ou qu'un animal frôle une branche, une goutte se détache et tombe. Effet en jeu : décor, et petit indice sonore. Coût : faible. Phase : créature.
  Technique : GPUParticles3D ponctuelles déclenchées par événement (contact ou seuil de rosée), gouttes en sprites étirés le long de la vitesse.

- **Feuilles qui se referment au contact** — certaines plantes replient leurs feuilles à l'arrivée d'une créature, puis se rouvrent lentement. Effet en jeu : réaction visible à la présence. Coût : faible. Phase : créature.
  Technique : angle de repli par instance stocké dans une texture de données ou un uniform ; interpolation dans le shader de sommet, durée fixée par une constante, sans calcul CPU par feuille.

- **Feuillage qui jaunit et se fane** — teintes ocre et brunes sur les feuilles en fin de cycle, quelques feuilles déjà tombées. Effet en jeu : décor seulement ; marque l'âge de la zone. Coût : faible. Phase : les deux.
  Technique : une teinte par instance (dans un attribut ou la couleur de sommet) mélangée à la couleur de base, avec un seuil de bruit pour les taches.

- **Buée et vapeur de sol** — une fine brume blanche se lève des mares et des sous-bois au lever du soleil. Effet en jeu : décor seulement, réduit la visibilité au lointain. Coût : faible. Phase : les deux.
  Technique : quelques sprites de brume à faible opacité (ou fog volumétrique très bas, si le budget le permet), animés par bruit ; couleur calée sur la lumière du matin.

- **Sève et résine qui perlent** — des gouttes brillantes et collantes sur l'écorce des arbres blessés. Effet en jeu : décor seulement ; la résine peut retenir une petite créature. Coût : faible. Phase : créature.
  Technique : masque d'écorce en couleur de sommet, reflet de Fresnel plus brillant et rugosité réduite ; pas de géométrie en plus.

- **Son du feuillage** — bruissement des feuilles qui suit la force du vent, craquement des branches sèches quand elles plient, gouttes qui tombent sur les feuilles. Effet en jeu : signal sonore. Coût : faible. Phase : les deux.
  Technique : couches audio en boucle dont le volume et le filtre passe-bas suivent le paramètre de vent ; événements ponctuels pour les craquements, déclenchés par la courbe de pliage.

- **Chute d'impact sur le feuillage** — quand une goutte de pluie ou un animal touche une feuille, elle vibre un instant. Effet en jeu : décor seulement. Coût : moyen. Phase : les deux.
  Technique : impulsion d'amplitude décroissante dans le shader de sommet, déclenchée par une liste d'impacts courte (quelques entrées par frame), sans physique.

## Mes 5 préférées

1. **Vent à plusieurs échelles** : l'effet le plus visible du tout pour le moins cher, et il sert de base à presque toutes les autres idées (feuilles, graines, lumière).
2. **Branches qui plient au passage** : un mouvement qui donne la présence d'une créature sans aucune animation supplémentaire, pour une dépense de shader quasi nulle.
3. **Lumière qui se glisse entre les feuilles** : une seule texture animée sur la lumière principale transforme tout le sol et l'éclairage, sans lancer de rayons.
4. **Translucidité des feuilles** : un terme dans le fragment qui fait gagner beaucoup de réalisme au feuillage sous un soleil bas.
5. **Herbe couchée par les pas** : lie le décor aux créatures et aux traces de pas, avec un seul render target de faible résolution.
