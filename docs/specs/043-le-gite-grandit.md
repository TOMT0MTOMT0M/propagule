# Spec 043 : le gîte grandit avec le corps

**Statut (27/12/2026) :** validée par `dir-jeu`, rien de codé. Décisions 256 à 260. S'appuie sur la [spec 026](026-vivre-dans-le-monde-ouvert.md) (gîte, mort, sommeil) et la [spec 040](040-couvee-du-monde-ouvert.md) (on change de corps à l'aube). **[P]** : chiffre provisoire, à régler en jouant.

## But

Un corps devenu trop grand pour son trou dort au pied de sa souche, dans une couche qu'il a tassée. Il se voit en entier, il voit le pays, et il reste chez lui. **Jalon :** phase créature (5).

## Ce qui est mesuré

- Vue nette au gîte jusqu'à 186 kg ; à 217 kg l'œil entre dans la paroi (`den_camera_proof.gd`, lot confort).
- **C'est la longueur qui compte, pas le poids.** L'œil se tient à une demi-longueur plus 0,3 m du corps. À 186 kg, la demi-longueur est de 1,07 m. Un autre corps d'essai, plus haut et plus léger, a déjà 0,95 m à 62 kg : il buterait vers 90 kg [calcul].
- Une vie ne grossit pas : le corps ne change qu'en devenant un petit, de 65 à 115 % du poids de la mère. Le corps de départ (16 kg, 0,71 m, relevé le 23/12) atteint donc la limite vers 55 kg, après neuf portées au plus vite, soit deux à trois heures de jeu [calcul]. La Trame permet déjà 50 kg (décision 235) : un corps long peut en être tout près dès la naissance.

## Ce que fait le réel

| Animal | Où il dort | Source |
|---|---|---|
| Wombat, 35 kg | terrier ; souvent cité comme le plus gros mammifère fouisseur | [WWF](https://www.worldwildlife.org/news/magazine/summer-2024/meet-the-bare-nosed-wombat-the-worlds-largest-burrowing-mammal/) |
| Ours brun | tanière creusée, sous des racines ou un rocher ; chambre de 1,3 × 1,1 × 0,6 m en moyenne : à peine le corps | [Suède](https://zenodo.org/records/7768998/files/report-sweden22.pdf), [Alberta](https://friresearch.ca/wp-content/uploads/2023/09/Corrected_HWP_Grizzly_Bear_Den_Brochure_v1-1.pdf) (extraits de recherche, fichiers non lus) |
| Phacochère, hyène | dans le terrier d'un autre | [Animal Diversity](https://animaldiversity.org/accounts/orycteropus_afer/) (extrait) |
| Bison | sol nu tassé en cuvette, 3 m environ (il s'y roule) | [Conservation de la nature Canada](https://natureconservancy.ca/en/blog/archive/wallowing-more-than.html) (extrait) |
| Éléphant, 3 t | nulle part : dort surtout debout, change de place presque chaque nuit | [étude, Botswana](https://pmc.ncbi.nlm.nih.gov/articles/PMC5382951) (lue) |

Retenu : au-delà de l'ours, plus de trou ; un sol tassé contre quelque chose de solide. Écart voulu : l'éléphant n'a pas de chez-lui, notre joueur en garde un (décision 86).

## Règles

**Deux formes, un seul lieu**
1. **Le creux** : le gîte d'aujourd'hui (racines, ou glace), à sa taille d'aujourd'hui, pour tout corps qui y tient. Un petit corps y est au large, comme dans le terrier d'un autre.
2. **La couche** : un rond de terre nue et d'herbe couchée, au pied du même gîte, qui sert de dos. Ni toit, ni paroi. Son rayon est de 1,5 demi-longueur du corps, 1,6 m au moins [P] : 1,6 m à 186 kg, 2,5 m à 730 kg, 4,5 m à 4 t.
3. **Qui a quoi.** Le corps tient dans le creux si sa demi-longueur est de 1 070 mm au plus **et** sa hauteur de 1 250 mm au plus [P, la hauteur n'est pas mesurée]. Sinon, la couche. Pas de forme entre les deux, pas de trou agrandi.
4. **Rust décide**, en entiers, à partir de la recette seule (`Layout::bounds`) : même recette, même forme, même rayon. Ni la masse, ni une liste de pièces, ni une mesure prise dans Godot. L'envergure ne compte pas.

**Quand il change, et ce qu'on voit**
5. La forme suit le corps. Elle ne change donc qu'à l'instant où l'on devient un petit (040, règle 10), jamais pendant une vie ni pendant le sommeil. **Rien n'apparaît ni ne disparaît** : la souche reste, le creux aussi.
6. **La couche se fait en s'en servant.** Avant la première nuit, le sol est intact. Quand on s'y couche, l'herbe plie et la terre se dénude sous le corps, en 6 s [P]. Elle reste ensuite. À la relecture d'une partie, elle est déjà faite.
7. **Le creux se ferme** à un corps qui n'y tient pas : il bute contre l'entrée comme contre une paroi. S'il se trouve dedans (menu de debug, partie relue), on le pose sur sa couche.
8. **On le dit une fois**, au premier crépuscule : « Tu ne tiens plus dans ton creux. Couche-toi à son pied. » Le repère « Gîte », l'invite « Dormir » et le réveil après une mort mènent à la couche.
9. **On peut redevenir petit** : un descendant qui tient dans le creux y retourne le soir même.

**Même abri partout**
10. Creux ou couche, la règle est la même : aucun coup, les bêtes renoncent (026, règle 11), on ne mord pas, ni froid, ni pluie, ni soleil. Grandir ne doit pas coûter sa nuit. On est au gîte à 2,6 m du milieu, ou au rayon de la couche s'il est plus grand.

**Où elle se pose**
11. Milieu à 4 m plus un rayon du centre du creux [P]. Huit caps essayés, celui de l'entrée d'abord. Le rond doit être : au sec, à 1 m de toute vasque ; à moins de 25 m du lieu de naissance, rayon compris (aucun arbre n'y pousse déjà) ; pas plus haut ni plus bas au bord que 0,35 rayon (19°). On garde le plus plat ; à 5 cm près, le plus proche de l'entrée.
12. **Aucun cap ne convient** : le rond le plus plat et le plus sec dans ces 25 m, sans dos. Toujours rien : devant l'entrée, quelle que soit la pente. Il y a toujours une couche. Bois mort, souches et fougères s'effacent dessous (`clear_brush`).
13. Un gîte d'ailleurs (ruine, 042) suit la même règle : le trop grand dort à son pied. Le lieu garantit alors le sol libre.

**La caméra**
14. Dans le creux, rien ne change. À la couche, c'est la caméra du dehors, jamais le cadrage serré.
15. **Posée** (au repos ou endormi) : tout le corps dans l'image, 80 % de ses os visibles au moins ; l'œil à 2,5 demi-longueurs plus 1 m [P], du côté de la souche, tourné vers le large. On voit par où l'on part et ce qui vient. Rien entre l'œil et le corps ; sinon l'œil essaie les autres caps, puis monte.
16. Jamais d'image dans une paroi, un tronc ou le sol, ni de corps perdu plus de 0,25 s, de 5,8 kg à 4 t.

**La couvée**
17. À la couche, les petits sortent du creux et se rangent à 1 m du bord du rond, côté entrée. Les 15 m de paix et les 60 m de départ (040, règles 11 et 15) se comptent depuis la place où l'on dort.

**À plusieurs**
18. Chaque vie a sa forme, tirée de son corps. Deux amis peuvent dormir au même gîte : le petit dans le creux, le grand à son pied. Deux grands : le second prend le meilleur cap encore libre. La règle reçoit la liste des couches déjà prises, vide en solo. Être sur la couche d'un ami abrite aussi.

**Sauvegarde**
19. **Rien de neuf.** La vie garde déjà la place du creux et son corps ; la forme, le rayon et la place de la couche s'en déduisent. Dormir à la couche garde le creux comme gîte, pas la couche. Aucune version montée.

## Hors périmètre

Creuser soi-même ; choisir ou déplacer son gîte ; un trou à l'échelle des corps de quelques grammes ; trou agrandi entre 186 et 400 kg (à rouvrir si Tom regrette le toit) ; pose couchée, je n'en ai pas trouvé pour un corps vivant ; pluie visible sur le dos ; gîtes des bêtes ; tout réseau.

## Lots d'une heure

Après les trois lots en cours, tous commités : **horloge** (`wild.rs`, pont), puis **decor** (`open_den.gd`, `den_walls.gd`, `obstacles.gd`), puis **confort** (`open_camera.gd`, `open_den_room.gd`). G1 ne touche rien d'existant et part tout de suite.

| Lot | Contenu | Fichiers | Agent |
|---|---|---|---|
| G1 | La règle seule : forme, rayon, place, couches prises (2 à 4, 11 à 13, 18). Le sol et l'eau lui sont passés en fonctions | `core_sim/src/lair.rs`, `core_sim/tests/lair.rs` (neufs) ; une ligne de `lib.rs` | `sim-dev`, tout de suite |
| G2 | Dans la vie : abri, dormir, réveil, gîte gardé (8 à 10, 19) ; pont : la recette entre à `open`, l'état rend `lair` (forme, place, rayon, cap) | `core_sim/src/wild.rs`, `tests/wild.rs`, `godot_bridge/src/wild.rs` | `sim-dev`, après G1 et l'horloge ; pas en même temps que C2, C3 (040) ni S3 (041) |
| G3 | L'image et la caméra : sol tassé, herbe couchée, creux fermé, cadrage posé, phrase, repère (5 à 8, 14 à 16) | `godot/world/open_bed.gd`, `open_bed_proof.gd` (neufs) ; `open_den.gd`, `open_camera.gd`, `open_life.gd`, `open_mark.gd`, `den_camera_proof.gd` ; `landscape/obstacles.gd` ; `world/shaders/open_grass.gdshaderinc` | `godot-dev`, après G2, decor et confort |

G3 est le plus gros. S'il déborde, le tassement progressif (règle 6) attend : la couche est alors déjà faite la première fois. La règle 17 se pose avec C4 et C5 de la spec 040. DLL : posée par `dir-technique`, avec les scripts de G3.

Pages à mettre à jour : `vivre-dans-le-monde.md` (G2, puis la limite des 186 kg retirée en G3), `camera-de-la-rive.md` (G3).

**Aligner ailleurs** : spec 040, règles 7, 11 et 15 (place des petits, distances depuis la place où l'on dort) ; spec 042, règle 14 (« un corps trop grand ne s'y voit pas proposer de dormir » devient « dort à son pied »), avec `dir-monde`.

## Preuves de fin

- **Barreau 0** : même recette, même gîte ; 1 070 et 1 071 mm ; un corps léger et long a la couche, un lourd ramassé garde le creux ; 200 naissances, aux corps de 0,2, 0,7 et 4 t : aucune couche dans l'eau, part des couches sans dos et des pentes de plus de 19° **comptées et écrites** ; deux grands au même gîte, deux ronds disjoints ; mourir, dormir, relire : même place ; aucun coup à la couche.
- **Barreau 2** : `BED: PASS` sans fenêtre. Grandir, buter à l'entrée, dormir au pied, se relever là après une mort, redevenir petit et rentrer.
- **Banc de la caméra** : 5,8, 46, 186, 217, 730 kg, 1,7 t et 4 t, plus un corps haut sur pattes. `DEN CAMERA: PASS`, sans `LIMIT`. Il fixe aussi la hauteur de la règle 3. Essai à 0,6 kg dans le creux : relevé, sans bloquer.
- **Barreau 5** : la couche avant, pendant et après la première nuit, de jour et à l'aube ; herbe, sable et glace ; 217 kg et 1,7 t, vue du joueur. Au `juge`, sans texte : « où dort cette bête ? »
- **Ronde** (nuit et aube), puis trois `reviewer` (règle de jeu).

## Supposé, à vérifier dans le premier lot qui y touche

- La boîte de `Layout::bounds` et la demi-longueur lue par la caméra sur les os affichés concordent à 5 % près. Sinon, on corrige le seuil, pas la règle.
- Une territoriale qui menace un joueur à l'abri ne marche pas sur la couche : aucune paroi ne l'arrête plus. Si elle y entre, `herds/mind.rs` devra la tenir au bord.
- Le shader de l'herbe accepte un rond écrasé sans coût visible.

## Ce qui dépend de Tom

| Question | Pris en attendant |
|---|---|
| Un grand corps perd son toit : acceptable ? | oui ; le creux reste là, vide |
| Aussi protégé dehors que dedans ? | oui (règle 10) |
| Un gîte qui rapetisse pour les tout petits ? | non, tant que l'image tient |
