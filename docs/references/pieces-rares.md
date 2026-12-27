# Pièces rares : les animaux réels, et ce que le code en a déjà

Éclaireur de `dir-creatures`, 27/12/2026. Pour les pièces de `docs/specs/pieces-et-traits.md`. Rien n'a été codé, compilé ni regardé en image. Aucune photo téléchargée ni regardée.

**Marques.** [L] page ouverte, chiffre tiré de son texte. [R] résultat de recherche, page non ouverte. [C] calculé ici. [K] lu dans notre code. [S] supposé, ou connaissance générale non vérifiée. Le coût de jeu est toujours une proposition.

**À 15 m**, un pixel vaut environ 16 mm (1080p, champ de 60° supposé, `pieces-de-surface.md` § 1). Une forme se lit à partir de 8 cm environ, soit cinq pixels.

## Ce qui vaut pour toutes

- **Tout corps né d'une cellule porte déjà branchies, antennes, bulbes et leurre** [K] : `grow_heritage` (`godot/creature/scripts/organs_heritage.gd:14`) les pose sans condition ; seule la crête a un seuil. Le monde ouvert prend la même robe (`trame_stage.gd:728`, `trame_passage.gd:75`).
- **Le noyé du jeu est un épuisé** [K] : la noyade se compte quand on nage sans souffle d'effort (`vitals.rs:597`, `winded`). L'air des poumons est une autre jauge (`walker.rs`, `lungs`) : vide, elle fait remonter.
- **Le joueur n'a pas d'ouïe** dans les règles du monde ouvert [K, par recherche] : on n'y trouve que le bruit qu'il fait (`wild.rs:354`).
- **Le froid de la nuit joue déjà** [K] : `chill` et `frost` (`vitals.rs`), appelés par `wild.rs:398`. La spec dit « le froid ne coûte rien » (n° 18) : à corriger. Un prix en froid est donc possible.
- **Les bêtes à pattes nombreuses sont fermées au tirage** (décision 202, `Breed::drawn`) et **aucune zone irradiée n'est posée** (spec 042, hors périmètre) : deux actes de la spec sont impossibles aujourd'hui.

**Décidé avec `dir-jeu` (27/12)** : les branchies quittent le corps de départ dans le lot où la pièce existe, pas avant. L'ordre des dix est dans [pieces-et-traits](../specs/pieces-et-traits.md).

## 1. Damier : girafe réticulée (peau, rare)

**Réel.** Taches polygonales à bord net, brun-roux, séparées de fines lignes claires. Chez la girafe d'Afrique du Sud, taches rondes, plus petites vers le bas des pattes. Chaque dessin est unique, en partie hérité de la mère [L1]. Sous chaque tache, une artère centrale et un anneau de vaisseaux [R1], et de plus grosses glandes à sueur [R2] : elles aideraient à perdre la chaleur. Chez les petits, des taches plus grandes ou plus rondes vont avec une meilleure survie [R3]. *Pas trouvé : nombre et surface moyens des taches (article fermé à la lecture).*
**Préciser l'animal** : « girafe réticulée ». Les autres ont des taches rondes ou en étoile, proches de nos « Taches ».
**À 15 m** : mailles de 8 à 12 cm [C], six à huit sur le flanc d'une bête de 20 kg [S]. Va sur tout corps ; sur une aile, le shader ne sait que des bandes [K, `trame_robe.gd` `_veil`].
**Chez nous** : `PATTERNS` et `apply` (`godot/editor/trame_robe.gd`). « Marbrures » est déjà un filet sombre à mailles claires : **fond et marque échangés**, c'est un filet clair à mailles sombres, donc presque la girafe [S, à voir en image]. Si les bords restent mous : `cells()`, déjà dans `skin.gdshader`. Hors lot. **Petit.**
**Coût** : aucun (règle 34).

## 2. Voix frottée : porc-épic à crête, pas tenrec (voix, rare)

**Réel.** Le tenrec rayé est le seul mammifère connu qui stridule : 7 à 16 piquants au milieu du dos, pour 125 à 280 g. Mais ce son est donné comme **trop aigu pour l'oreille humaine** [L2] ; une source parle de 2 à 200 kHz [R4], une autre de basse fréquence [R5]. Le joueur ne l'entendrait pas.
**Meilleur choix : le porc-épic à crête**, 13 à 27 kg, 60 à 83 cm, la taille de nos corps. Au bout de sa queue courte, des piquants au bout creux et mince ; secoués, ils font un crépitement sifflant proche du serpent à sonnette [L3]. Pour le grincement lui-même : la vipère *Echis* frotte ses écailles à dents de scie, « comme de l'eau sur une plaque chaude » [R6] ; le manakin à ailes blanches frotte deux plumes et tient une note de 1 500 Hz [R7]. *Pas trouvé : fréquence du porc-épic ni de la vipère.*
**À 15 m** : c'est un son. Le geste aide : un frisson du dos ou de la queue au cri [S]. Va sur tout corps.
**Chez nous** : `_source_of` (`godot/audio/voice/voice_body.gd`) accepte déjà `measures["source"] = "stridulation"` ; `_build_voice` (`godot/locomotion/creature.gd:915`) ne passe jamais cette clé. Rien d'autre à écrire pour l'entendre. Hors lot. **Petit**, puis une écoute par Tom.
**Coût** : aucun.

## 3. Dos moussu : paresseux à trois doigts (peau, rare)

**Réel.** Algues vertes dans un poil creusé de fentes ou de sillons qui boivent l'eau ; trouvées sur 52 échantillons sur 71 [R8]. Poil couché à l'envers des autres mammifères, pour égoutter la pluie. Métabolisme : moitié de celui d'un mammifère de ce poids [L4]. Camouflage souvent cité, peu prouvé [R8]. Les algues sont grasses et digestes, le paresseux en mangerait sans doute [R9]. *Pas trouvé : masse d'algues par bête.*
**À 15 m** : dos vert sur flancs bruns, contour irrégulier. Mal sur un nageur (lavé) [S] et un corps ailé (les voiles se couchent sur le dos) [K] : pour eux, la croûte seule, sans frondes.
**Chez nous, le plus avancé de tous** : croûte dans `skin.gdshader` (`lichen`, `lichen_size`, `lichen_color`, limitée au dos), frondes dans `_grow_lichen` (`organs_heritage.gd:368`), et un préréglage qui porte les deux (`skin_presets.gd:190`). Manque : `apply` ne pose ni l'un ni l'autre ; ôter fleurs luisantes et barbillons, faits pour une autre bête. Hors lot ; frondes après `organes.patch` (lot 1). **Petit.**
**Coût** : aucun.

## 4. Voile dorsale : basilic vert pour la forme, Dimetrodon pour l'usage (dos, rare)

**Réel.** Basilic vert : 90 cm au plus ; quatre crêtes chez le mâle, presque rien chez la femelle [L5] ; c'est surtout une parade [R10]. *Hauteur de crête : pas trouvée.* Triton crêté : 1,5 cm au plus [R11]. Dimetrodon : 1,7 à 5 m, 28 à 250 kg ; voile tendue sur les épines des vertèbres, qui dépassait peut-être la peau [L6].
**La surprise** : une telle voile **réchauffe bien et refroidit mal** (un modèle de 1986 et un autre de 1997) [L6, R12] ; une étude de 2010 y voit d'abord une parade. « Rend la chaleur », dans la spec, est à l'envers.
**Mouvement** : chez le Dimetrodon et le basilic elle ne se replie pas [S]. Un anolis dresse la sienne, en la gonflant de liquide, sans muscle [R13] : c'est le geste de la révélation.
**À 15 m** : 1,4 à 2 fois le rayon du tronc, plafonnée à 1,6 fois sa grosseur là où elle pousse [K], soit une vingtaine de centimètres [C]. La plus lisible des dix, de profil. **Pas** sur un corps ailé, ni avec la cuirasse, ni avec la crête héritée ; épaules larges refusées [K, `Quirk::suits`].
**Chez nous** : `sail` (`crates/creature_mesh/src/fauna.rs:1920`), réservé à une seule stature, `Sprawled` ; il lit un bâti de la faune, pas une recette du joueur. **Piège** [K, effet non essayé] : ses six traverses sont des os d'axe ; `axis_length_mm` (`body.rs:215`) les additionne, et cette longueur décide si le corps nage en ondulant (`capabilities.rs:567`). Pas compté comme une aile : `Parts::of` ne regarde que les membres. Aucun lot ne la porte. **Moyen.**
**Coût** : 8 % de faim. Proposé : au soleil, on sèche et on se réchauffe deux fois plus vite ; en échange, le coup de chaleur vient plus tôt (`stew_in_the_sun`). La prise au vent n'a pas de règle au sol : à ne pas annoncer.

## 5. Cuirasse : tatou à neuf bandes (dos et flancs, rare)

**Réel.** 5,5 kg, 75 cm. La cuirasse fait **16 % du poids** : un bouclier d'épaules, un de croupe, 8 à 11 bandes entre eux. Elle garde mal la chaleur : il tremble sous 22 °C, et son corps ne tient que 30 à 35 °C. Il sprinte sur de courtes distances et retient son souffle six minutes [L7]. Son métabolisme de repos est environ moitié du normal [R14] : le vrai prix est **le poids et le froid, pas la faim**. Découpe, bord, couleur : `tatou-et-tortue.md` (lot 1, pas encore dans `docs/`).
**À 15 m** : dôme lisse, bord droit bas sur le flanc, bandes en travers. Attention : sur la planche du 27/12, les bandes se voient à peine à 12 m (`matiere/R4-tatou-loin.jpg`) ; c'est le contour qui parle. Mal sur un nageur, non sur un corps ailé ; un bipède n'a guère de modèle réel [S].
**Chez nous** : dessin `shields(plan, 1, …)` de `cuticle.gd` et `skin.gdshader` (`R4-matiere-et-cuticule.patch`, lot 1, pas commité) ; il lit un plan de corps, donc sans doute celui du joueur aussi [S], mais n'est branché que sur la stature `armoured`. Anneaux en volume : `Frame::ring` (`fauna/frame.rs:195`), bâti seulement. `armor_mm` pèse (`body.rs:188`), ne protège pas. Manque : le brancher sur le joueur et une ligne dans `bite()` (`vitals.rs`), où une seconde morsure tue tant que la plaie est ouverte. **Moyen**, après le lot 1.
**Coût** : 6 % de faim, le poids réel, la nuit plus froide (`frost`, un quart de plus). Gain : la plaie se ferme deux fois plus vite.

## 6. Queue grasse : gecko léopard (queue, rare)

**Réel.** La queue fait **22 à 25 % du poids** [L8, L9] ; c'est sa réserve de graisse. Le petit lémurien *Cheirogaleus medius* fait mieux : jusqu'à 40 % au début de l'hibernation, dont il vit des mois [R15]. Perdre la queue avance le centre de gravité de 13 % de la longueur du corps, écarte les pattes, mais **ne change pas la vitesse** mesurée [L8]. La queue bat de côté, portée au-dessus du sol [L9].
**À 15 m** : fuseau court, plus large que la croupe au tiers. Pas sur un nageur à queue en lame ni sur un corps ailé (poids en arrière) ; à essayer d'abord sur bipède et petit corps, à cause de l'équilibre.
**Chez nous** : `Frame::fatten` (`fauna/frame.rs:218`), pour la faune. Pour le joueur, `retailed` (`tail.rs:70`) sait remplacer une queue et vérifie sol et équilibre : il lui manque une forme grasse. Côté faim, aucune réserve : à zéro, on meurt en 90 s (`STARVE_LIMIT`). Hors lot, après `portees.patch` (lot 2). **Moyen.**
**Coût** : 6 % de faim, le poids, un virage plus lourd. Gain : 180 s au lieu de 90 à jeun. Dire « plus lourde », pas « l'animal court moins vite ».

## 7. Branchies : axolotl (gorge, rare)

**Réel.** Trois tiges par côté derrière la tête, bordées de filaments ; elles brassent l'eau. Adulte de 15 à 45 cm, 23 le plus souvent. Il a aussi des poumons et gobe de l'air. S'il devient terrestre, il **les perd** [L10]. *Longueur des tiges : pas trouvée.*
**Limite du réel** : je n'ai trouvé aucun adulte terrestre à branchies en panache. Le périophtalme, qui marche, garde l'eau dans une chambre fermée et doit rester mouillé [R16]. C'est donc une invention sur base réelle. Proposé : panaches couchés et ternes au sec, ouverts dans l'eau.
**À 15 m** : seulement si les tiges font 15 cm et plus, claires sur un cou sombre. Le moins lisible des dix à terre. Mal avec oreilles ou cornes.
**Chez nous** : dessin `_gills` (`organs_heritage.gd:163`), mieux en lot 1 (`plume`, `welt` dans `organes.patch`) ; effet `OrganKind::Gills` : l'air ne baisse plus (`capabilities.rs:614`, `walker.rs:113`). Manque : relier les deux, un terme de soif à terre (`Around::thirst` existe), et **ôter les branchies que tout corps porte déjà**, sinon la rare ne se remarque pas. **Moyen.**
**Coût** : 8 % de faim, soif d'un quart plus vite au sec. Dire « tu restes sous l'eau », jamais « tu ne te noies plus » : l'épuisement tue encore.

## 8. Robe noire : panthère noire (peau, exceptionnelle)

**Réel.** Environ 11 % des léopards, surtout en forêt humide et sombre. Les taches sont là, cachées par l'excès de pigment [L11]. Rainettes de Tchernobyl : peau **43,6 % moins claire** en moyenne dans la zone, sur 189 mâles, liée à l'irradiation d'origine et non à l'actuelle, sans coût de santé mesuré [L12]. (La presse écrit « 44 % des rainettes » : c'est faux.)
**À 15 m** : silhouette noire, lisible sur l'herbe et la neige, perdue à l'ombre. Va sur tout corps.
**Chez nous** : une ligne de `TINTS`. **Piège déjà rencontré** : la teinte « Charbon » a été retirée le 23/12, « illisible à l'ombre » (`docs/systemes/la-trame.md`), et une peau trempée perd les quatre cinquièmes de sa clarté. Il faut des marques qui se lisent par la **brillance**, pas par la clarté : `skin.gdshader` n'a pas de rugosité par marque. Hors lot ; `skin.gdshader` est tenu par le lot 1. **Petit à moyen**, échec possible.
**Coût** : aucun.

## 9. Voix empruntée : oiseau-lyre superbe (voix, exceptionnelle)

**Réel.** 0,9 à 1,1 kg ; 70 à 80 % des sons du mâle sont des imitations, apprises d'abord des aînés [L13] ; 20 à 25 espèces d'oiseaux [R17]. Il imite même une troupe entière qui houspille un prédateur, sans prédateur [R18]. *Portée de l'appel : pas trouvée.*
**À 15 m** : un son, et la surprise que la bête regardée réponde. Va sur tout corps.
**Chez nous** : `body_of(entry)` (`godot/audio/voice/herd_voices.gd:189`) fabrique la voix d'une espèce ; `setup` (`creature_voice.gd`) la donnerait au joueur. Manque : savoir quelle espèce on regarde, préparer la voix d'avance (la mémoire de cris se vide à chaque changement), revenir à la sienne. Hors lot. **Moyen.**
**Coût** : aucun. Si elle attire ou calme des bêtes, elle donne un gain : contraire à la règle 34.

## 10. Grandes oreilles : fennec (tête, rare)

**Réel.** 86 à 97 mm pour un corps de 333 à 395 mm [L14], soit **environ le quart** (22 à 29 % [C]), pas la moitié comme on le lit parfois. 0,8 à 1,9 kg. Stress de froid dès 10 à 20 °C ; bulles osseuses de l'oreille agrandies [L14]. Refroidir est le mieux prouvé, sur le lièvre : à 30 °C, l'air qui passe sur les oreilles peut emporter **toute** la chaleur produite [L15] ; au frais, le sang s'en retire [R19].
**À 15 m** : une vingtaine de centimètres sur un corps de 90 cm [C]. Excellent, de face et de dos. Pas sur nageur (elles se réduisent, `anatomie-aquatique.md`), reptile, oiseau, ni sous des cornes.
**Chez nous** : `ears.rs`, `part.rs`, `stock.rs` de `cornes.patch` (lot 3) : écrits, pas compilés. **Aucun os par oreille** : elles ne s'orientent pas, donc pas de geste à la révélation. L'éditeur efface les pièces neuves (`faced`, `creature_mesh/src/trame.rs`). **Gros.**
**Coût** : 6 % de faim, froid de nuit d'un quart de plus. Gain jouable **sans ouïe** : on chauffe moins vite au soleil (`stew_in_the_sun`). L'inverse exact de la voile : une bonne paire.

# Les remplaçantes

## 11. Cornes : mouflon d'Europe (tête, rare)

**Réel.** 71 à 80 cm le long de la courbe, 23 à 24 cm de tour à la base (514 béliers) [L16], soit 7,5 cm d'épaisseur [C] ; bélier de 35 à 55 kg, 1,20 m au plus [R20]. Chez le mouflon d'Amérique, environ 10 % du poids [R21]. **Le vrai prix est le froid** : à −10 °C, les cornes perdraient 29 % du métabolisme de repos du mâle, 20 % de la femelle [R22].
**À 15 m** : la meilleure silhouette de toutes. Table du lot 3 : enroulées pour les bêtes à sabots seulement ; ni carnivore, ni nageur, ni oiseau. Lourd devant pour un bipède ou un petit corps.
**Chez nous** : même lot que les oreilles, mêmes blocages ; plus fines que nature (`cornes/A-POSER.md` § 5). L'acte **et** l'effet attendent « se montrer » (spec 041), pas codé : interdites au tirage d'ici là (règle 35). **Gros.**
**Coût** : 8 % de faim, tête lourde, froid de nuit.

## 12. Trompe : tapir (tête, rare)

**Réel.** Nez et lèvre soudés, tout en muscle, sans os sur sa moitié avant ; il manipule pousses et branches. Il se tord et se lève mais **ne s'allonge presque pas** [L17]. Tapir de Malaisie : 250 à 320 kg, 1,8 à 2,5 m [L18]. *Longueur : pas trouvée.*
**À 15 m** : profil cassé, nez tombant ; moyen. Pas avec bec ni crocs.
**Chez nous** : `Front::Siphon` (`fronts.rs`), deux maillons quand il en faut cinq ou six (`batis/A-POSER.md` § 5), et cet avant-là n'a pas de tête. La portée de bouche est déjà lue (`Body::mouth_reach`, `vitals.rs:212`). **Moyen à gros.**
**Coût** : 6 % de faim, bouchées plus petites. Gain : mange un peu plus loin et plus haut.

## 13. Piquants : porc-épic à crête (dos, rare)

**Réel.** Piquants de 35 cm sur les flancs et la moitié arrière, cernés de clair et de sombre, mal attachés ; crête dressée sur la tête, la nuque et le dos. Il s'élargit, tape du pied, puis charge à reculons [L3].
**À 15 m** : éventail rayé ; excellent dressé, moyen couché. Pas sur nageur ni corps ailé, ni avec cuirasse ou voile.
**Chez nous** : pointes de la faune, deux à cinq grosses épines (`Gear::spikes`, `fauna.rs:2096`), pas un tapis. `bristle` (`organs.gd:238`) sait des brins raides. L'effet demande qu'une bête qui mord soit blessée. **Gros.**
**Coût** : 8 % de faim, plus lourd.

# Sources

**Ouvertes [L]** : L1 https://en.wikipedia.org/wiki/Giraffe (début) · L2 https://en.wikipedia.org/wiki/Lowland_streaked_tenrec et https://animaldiversity.org/accounts/Hemicentetes_semispinosus/ · L3 https://en.wikipedia.org/wiki/Crested_porcupine · L4 https://en.wikipedia.org/wiki/Sloth (début) · L5 https://nationalzoo.si.edu/node/10001 · L6 https://en.wikipedia.org/wiki/Dimetrodon (début) · L7 https://animaldiversity.org/accounts/Dasypus_novemcinctus · L8 https://biomechanics.ucr.edu/Jagnandan_etal_2014.pdf (texte extrait) · L9 https://pmc.ncbi.nlm.nih.gov/articles/PMC5589804 · L10 https://en.wikipedia.org/wiki/Axolotl (début) · L11 https://en.wikipedia.org/wiki/Black_panther · L12 https://pmc.ncbi.nlm.nih.gov/articles/PMC9488684 · L13 https://en.wikipedia.org/wiki/Superb_lyrebird · L14 https://ielc.libguides.com/sdzg/factsheets/fennec-fox/characteristics · L15 https://pmc.ncbi.nlm.nih.gov/articles/PMC1484105 (résumé) · L16 https://pmc.ncbi.nlm.nih.gov/articles/PMC7042679/ · L17 https://sites.ohio.edu/witmerl/Downloads/1999_Witmer_et_al_tapir_nose.pdf (texte extrait) · L18 https://en.wikipedia.org/wiki/Malayan_tapir

**Résultats de recherche [R]** : R1 https://pursuit.unimelb.edu.au/articles/why-giraffes-have-spots · R2 https://informahealthcare.com/doi/abs/10.1080/00359190409519170 · R3 https://peerj.com/articles/5690 (accès refusé) · R4 https://animaldiversity.org/accounts/Hemicentetes_nigriceps/ · R5 https://link.springer.com/article/10.1007/s42991-024-00454-y (indisponible) · R6 https://en.wikipedia.org/wiki/Echis · R7 https://www.nature.com/news/2005/050725/full/news050725-11.html · R8 https://pmc.ncbi.nlm.nih.gov/articles/PMC2858742 · R9 https://pmc.ncbi.nlm.nih.gov/articles/PMC3906947 (bloquée) · R10 https://www.torontozoo.com/animals/Green%20Crested%20Basilisk · R11 https://en.wikipedia.org/wiki/Northern_crested_newt · R12 Bailey 1997, cité dans la recherche « Dimetrodon sail thermoregulation » · R13 https://www.anoleannals.org/2015/01/04/sicb-2015-what-causes-dorsal-crest-erections-in-anoles/ · R14 https://sicb.org/?p=25135 · R15 https://lemur.duke.edu/discover/meet-the-lemurs/fat-tailed-dwarf-lemur/ · R16 https://en.wikipedia.org/wiki/Mudskipper · R17 https://par.nsf.gov/servlets/purl/10298787 · R18 https://www.sciencenews.org/article/lyrebird-mimic-entire-flock-deception-male-mating-call · R19 https://scilit.com/publications/b32344fa195d0c19d69b6848770d94e0 · R20 https://en.wikipedia.org/wiki/European_mouflon · R21 https://cpw.state.co.us/species/rocky-mountain-bighorn-sheep · R22 https://bvbvf1.bib-bvb.de/vufind/PrimoRecord/cdi_proquest_miscellaneous_16701820 (Picard et coll. 1994)
