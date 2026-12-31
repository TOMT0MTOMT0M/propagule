# Petits objets du monde

Le semis de `godot/props/` dans la vallée de naissance (`godot/landscape/props_sow.gd`). Décor seulement : aucune règle n'en lit rien, sauf les solides (`collisions-du-decor.md`).

## Ce qu'il fait

Deux couches. D'abord de **petites scènes composées**, lisibles à hauteur de créature, dans les 25 à 45 m autour du départ et le long de la grève ; puis un semis épars, plus léger, qui se range autour.

| Scène | Porte sur | Contenu |
|---|---|---|
| `foot` | pied d'arbre | racines, cônes, branche, plume, coussins de mousse du paysage |
| `wrack` | laisse de crue | branches mortes, coquilles, cordon de brindilles et de feuilles du paysage |
| `rubble` | pan de ruine | béton éboulé, cinq ou six briques en tas contre un bloc, coussins de mousse |
| `dry` | pierre | lichens, galets, cônes, plume, carapace |

`STAGING` donne la suite des scènes de chaque lieu ; un objet que le lieu n'a pas dans `SITES` est sauté. Chaque scène prend la place libre la plus proche du départ (une berge raide compte pour plus loin), à 4,5 m au moins d'une autre, tourne ses objets vers celui qui arrive et ouvre l'herbe autour (0,8 m seulement sur la rive : la roselière reste debout). Dans une laisse, deux objets voisins à moins d'un mètre ne sont jamais la même variante. L'épars n'entre pas dans une scène.

### Le semis épars

À la fin du sous-bois (`undergrowth.build`), une liste par lieu dit combien de **groupes** de chaque objet poser. Chaque groupe s'attache à une niche :

| Niche | Où |
|---|---|
| `tree`, `pine` | au pied d'un arbre debout (pin seulement pour les cônes) |
| `flood` | la laisse de crue : 10 à 28 cm au-dessus de l'eau, par anses et non en liseré |
| `rock` | contre une pierre de 0,2 à 1,6 m, du côté de l'ombre |
| `open` | un découvert : clairières des plantes à manger, haut de la grève, trouées du pré |
| `ruin` | autour des solides `&"ruine"` du lieu ; sans ruine, rien |

- Tout vient de la graine du lieu, par un générateur à part : le reste du décor ne bouge pas. Seule l'herbe s'écarte autour des objets posés (carte des clairières).
- Pose sur le triangle de terrain dessiné, penché comme lui, descendu jusqu'à ce que tous ses points d'appui touchent, puis enfoncé d'une part de sa hauteur. Pente trop forte, sol trop bossu, eau, place prise : on essaie ailleurs, sept fois au plus.
- Rien à moins de 1,7 m du départ. Le gîte, posé après, efface ce qui le gêne par `remains.clear` (l'objet part avec son solide). Aucun solide qui arrête dans la bande où `den.gd` cherche sa place, pour ne pas la déplacer.
- Matières du paysage : `prop.gdshader` (couleur du sommet, grain, mousse, pierre) ou `solid.gdshader` (écorce, terre, béton). Mouillé, neige, givre et terre au pied viennent avec. Une exception, `lichen` : `lichen.gdshader`, avec une texture et une découpe calculées (`props/tools/lichen_textures.py`) ; c'est la seule matière dont la conversion garde les UV du modèle.
- L'acier exposé a disparu à la date du jeu : les barres de `beton_arme` sont retirées à la conversion. `tole_rouillee` n'est semée qu'à `iridescent_slick`, où des ferrailles existent déjà.
- Portée d'affichage : 150 fois la largeur, de 9 à 110 m. Ombre coupée sous 12 cm de haut. Les objets de moins de 40 cm s'éteignent avec la litière quand la créature devient géante.

## Réglages

`godot/props/_sow_table.gd`. `THINGS` (un objet) : `niche`, `skin`, `size`, `many` et `spread` (grappe), `sink`, `tone`, `fade`, `gloss`, `glade`, `solid`, `foot`, `stops`, `tilt`, `along`, `radial`, `upright`, `lying`. `SITES` (un lieu) : objet → nombre de groupes. Changer le modèle d'un objet, sa couleur ou sa matière refait son cache tout seul ; changer la conversion demande d'augmenter `CONVERSION`.

Les maillages se préparent dans quatre fils à part (`props/_sow_bake.gd`), lancés dès `remains.setup` et repris au sous-bois : deux variantes par objet (quatre pour les branches, coquilles et briques), seulement ceux du lieu, niveaux de détail au-dessus de 30 cm. Ils passent au cache disque (`user://cache/petits_objets/`). Pas `WorkerThreadPool` : ces fils attendent parfois une réponse du rendu et bloqueraient ceux des autres étapes. `--props=0` ne sème rien, pour comparer.

Chargement, mesuré le 23/12/2026 à `low_streets` (petite fenêtre, machine partagée, deux passages par cas, durée totale du paysage sans semis puis avec) :

| Cache | Sans semis | Avec semis |
|---|---|---|
| plein | 2,1 et 2,6 s | 2,2 et 2,5 s |
| objets vides, le reste plein | (même référence) | 2,4 et 2,7 s |
| tout vide | 2,7 et 5,0 s | 3,8 et 3,9 s |

L'écart se perd dans la variation d'un passage à l'autre. Ce que le semis prend lui-même au fil principal : 70 à 160 ms par lieu, jusqu'à 330 ms dans le vrai jeu sur machine chargée, aucune attente des fils, plus long bloc 8 à 13 ms.

## Contrôle

```
godot --path godot --resolution 480x270 --script res://props/_sow_proof.gd -- --site=brine
```

Nombre et triangles par objet, durées, puis eau, gîte, entrée, départ et jour sous chaque objet (moins de 3 cm). Chaque objet est vérifié sous ses points bas et sous ses quatre côtés (ses deux bouts s'il est long). `--shots=<dossier> [--only=brique_erodee,plume]` : un gros plan par objet. `--scenes=<dossier>` : une image par scène composée (caméras gardées en JSON, relues avec `--cams=<dossier>`, et `--props=0` pour le même cadre sans semis). `--load` : durée du chargement seule. `--cost` : coût par image, avec et sans semis en alternance. Verdict : `SOW: PASS`.

## Limites

- Ce semis n'existe que sur la rive (`landscape/props_sow.gd`) : le monde ouvert n'en montre rien, et `_sow_proof.gd` ne prouve plus un lot (décision 291).
- `lichen_buisson` (refait le 23/12) : le juge lui donne 8/10 ; lobes encore un peu plats, bouts rosés du vrai lichen absents, neige creusée au pied. Coût en images par seconde jamais mesuré.
- Dans le pré haut, ce qui fait moins de 30 cm ne se voit que de près ou dans une clairière : le gain se lit surtout sur la grève, au pied des arbres et près des ruines.
- Tailles : plumes, coquilles et lichens sont agrandis jusqu'à deux ou trois fois le modèle (grands animaux, grandes espèces) ; à leur taille d'origine, l'herbe et le relief du sol les cachent.
- Retirés du semis, le modèle reste dans `props/` (les sept premières lignes sur avis du juge, les autres à nos propres images) :
  - `bois_flotte` : l'air d'un gros galet beige, puis d'un fût trop lisse une fois refait ;
  - `terrier` : monticule de terre sans raison visible ;
  - `crosses_fougere` : spirales trop nettes et trop vertes ;
  - `nid`, `oeuf_eclos` : coquilles blanches découpées comme un jouet, nid illisible au sol ;
  - `souche` et sa scène `stump` : couronne en pointes de carton ; à refaire (pointes trois fois plus basses, plus nombreuses, irrégulières) avant de la semer ;
  - `coussin_fleuri` : œuf vert lisse à fleurs de jouet ;
  - `racine_affleurante`, à `red_pit` seulement : jaune sous cette lumière, elle se lit comme une bête couchée ;
  - `mousse_coussin` : gris-vert à facettes ; les coussins du paysage font mieux ;
  - `tas_feuilles_mortes` : pliages rouges vus de près ; la litière du sol fait mieux ;
  - `os_blanchis` : têtes rondes de jouet ;
  - `champignons` : le sous-bois en fait de meilleurs ;
  - `glace_echouee` : les lieux froids ont déjà leur glace ;
  - `flaque_gelee` : bord de terre brun qui ne se raccorde à aucun sol ;
  - `a_refaire/pelote_rejection` : illisible.
- Le triangle dessiné est celui de la maille de 37,5 cm : à grande distance le terrain se simplifie, l'objet peut alors s'y enfoncer ou en sortir de quelques centimètres.
- `coquillages` et `verre_poli` sont grisés : leurs couleurs d'origine sont trop vives.
- Aucun objet ne bouge ni ne se ramasse.
