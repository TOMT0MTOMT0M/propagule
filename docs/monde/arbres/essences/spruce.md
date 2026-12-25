# Épicéa (`spruce`, taïga, 55 %)

**Allure réelle.** Flèche pointue, cône étroit, un étage de branches par an ; elles tombent puis se relèvent au bout, avec un rideau de rameaux dessous. Vert sombre neutre, creux presque noirs. En forêt serrée, tronc nu sur près de la moitié.

**Réglages** (`species.gd`) : port `cone`, style `spray`, cinq branches par étage (`whorl`), portée inégale d'un étage à l'autre. Rayon 2,3 m en forêt, 3,2 m en lisière pour 20 à 23 m. Rameaux de 0,95 m, teinte neutre.
Chaque branche porte un toit de deux rameaux penchés et un rideau ; à partir de 20 m, cinq cartes par branche (`Plant.far`), trois de sa longueur et deux plus courtes contre le tronc, faites pour ce rang.

**Images** : `out/essaim/dir-son/couronnes/img/final/taiga-{5m,50m,500m}-eleve.png`.

**Défauts connus** : étages encore un peu réguliers sur les plus hauts ; de très près, le rameau est une carte plate .

## L'épicéa à l'ombre

Le bas des épicéas, jeunes et grands, sortait noir à l'ombre. Un essai au banc (ciel clair, sol sombre, sans soleil, une piste à la fois) a donné la cause :

- **la normale des cartes** part du milieu de la couronne : sur un cône qui descend au sol, tout le bas regardait la terre et ne recevait rien du ciel ;
- **le cœur** (`COLOR.r`, lu comme une occlusion par `foliage.gdshader`) couvrait presque toute une couronne étroite ;
- **la teinte** de la photo, la plus sombre de toutes, aggravait le reste ;
- la transmission n'y change rien sans soleil.

Corrigé dans la recette (`species.gd`), lue par `tree_forms.gd` ; une essence sans ces clés ne change pas. `foliage.gdshader` n'est pas modifié.

| Clé | Valeur | Effet |
|---|---|---|
| `sky` | 0,45 | part minimale de ciel dans la normale : plus haut, bas plus clair |
| `heart` | 0,48 | lumière minimale au cœur (0 : noir, 1 : aucun creux) |
| `leaf`, teinte | 1,50 / 1,62 / 1,36 | 1,3 fois l'ancienne ; les jeunes pousses du sous-bois encore 1,3 fois plus claires |

Les photographies lointaines se calculent au chargement depuis ces mêmes maillages et matières. Pas encore regardé en jeu : le relais de près à loin, et l'allure au soleil.
