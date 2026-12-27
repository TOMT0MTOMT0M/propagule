# Spec 010 : assemblage, un seul jeu

But : lancer `scenes/game.tscn` et jouer d'un bout à l'autre, avec une seule partie qui passe d'un âge
au suivant.

## Parcours

Menu, choix du lieu, ouverture, âge de la cellule, bilan, sortie de l'eau, première nuit de la
créature, aube ou mort, puis un jour de plus.

## Lancer

- Jouer : `godot --path godot` (scène principale).
- Démonstration : `-- --autoplay --haste --shots=<dossier absolu>` joue tout seul en abrégeant les âges.
- Sauter à un âge : `--start=menu|globe|opening|play|creature`, avec `--site=<id>` et `--seed=N`.
- `--save=<fichier>` choisit la sauvegarde ; une démonstration écrit toujours dans un fichier d'essai.

## Qui fait quoi

- `godot/game/game.gd` enchaîne les écrans et sauvegarde ; aucune règle.
- `godot/game/save_file.gd` : une partie, texte JSON avec empreinte, écriture par renommage, copie
  `.bak`. Un fichier abîmé est mis de côté (`.illisible`), la copie prend le relais.
- `PropaguleBridge.start_game` : la partie du jeu, règles de la spec 009 allumées (`Complements::ALL`,
  modificateurs du site). `start_solo*` ne changent pas : les essais s'appuient dessus.
- Le bilan, le surcroît, le classement et les caractères sont lus dans le monde local
  (`Solo::insight`). En ligne, il faudra les faire passer par le protocole.
- Reprise de la cellule : graine, lieu, forme et palier de la lignée, bilan cumulé. La place exacte et
  les autres cellules ne sont pas gardées.

## La première nuit

- Règles : `crates/core_sim/src/shore.rs` (entiers, pas fixe, graine), exposées par `ShoreSim`. Faim,
  soif, froid, noyade, chasseuse, gîte, aube. `godot/shore/shore_stage.gd` dessine et transmet.
- Corps : `CreatureBody.heir(cellule)`, la forme de la cellule règle la créature. Marche, course, saut
  et nage en surface viennent de `walker.rs`.
- Journée : crépuscule à 6 min 30, nuit à 7 min 30, aube à 10 min. Au gîte, la nuit passe en 20 s.
- Chasseuse : rien pendant 90 s, puis elle s'annonce avant de charger. Première morsure : blessée ;
  la seconde tue. L'eau profonde et le gîte l'arrêtent.
- Mort : retour à la rive de départ. Aube : « un jour de plus », plus froid.
- Sauvegarde : au départ, puis aux moments sûrs, en pause et en quittant.
- Trois dépôts de Strate : Anneaux de veille, Boue de fuyarde, Limon d'en face.
- Essais : `--sky=clear|rain|snow|thunder`, `--hour=N` (1 crépuscule, 2 nuit), `--prowl` (chasseuse
  tout près), `--resume`.

## Vol et plongée sur la rive

Valeurs provisoires, personne n'a encore joué à la main.

- Vue (`shore/shore_camera.gd`, voir [la page caméra](../systemes/camera-de-la-rive.md)) : en vol elle recule (envergure), s'ouvre avec la vitesse (champ + 3 à 14°), garde l'horizon droit (décision 74, pas de gîte en virage) et se recale derrière le corps après 1,5 s sans toucher au regard. En plongée elle passe sous la surface (`shore/underwater.gd`).
- Arbres : en vol, les houppiers (72 % de leur largeur) et les troncs se contournent d'eux-mêmes au dernier moment, sinon se heurtent et coûtent jusqu'à 60 % de la vitesse. Le relief ne se traverse pas.
- Chasseuse (`core_sim::shore`) : elle ne suit pas une proie portée par ses voiles. Elle va la guetter sur la berge la plus proche (7 m en retrait), puis à 8 m de l'entrée du gîte, en changeant toutes les 25 s. Une charge cesse au décollage et compte comme une fuite réussie.
- On se pose pour manger, boire et dormir (aucune action en l'air). Battre coûte du souffle ; à sec dans l'eau, on se noie.
- Gros temps : pluie au-delà de 0,3 et vent au-delà de 3 m/s gênent le vol (le battement coûte jusqu'à 2,2 fois plus, planer repose moins, rafales et air qui descend).
- Guide : une leçon à la fois, avec la touche et le bouton en bas (élan et saut, battre, planer, piquer, souffle court, plonger, remonter).
- Essai : `--start=creature --autoplay --flight --shots=<dossier>` (envol, bosquet, piqué, plongée, sortie, pose).

## Organes hérités

Purement visuel (`creature/scripts/organs.gd`). La force de chaque famille d'organites est la somme
des tailles de la cellule rapportée à celle de la cellule de départ (1). Valeurs provisoires.

| Organite | Sur le corps | Seuil |
|---|---|---|
| Battant | antennes et barbillons (plus longs), puis voile d'échine | voile au-delà de 1,05 |
| Cornue | branchies externes au cou, puis poche à la gorge | poche à partir de 1,15 |
| Grenier | bulbes de réserve luisants (2 à 9) | toujours |
| Braise | leurre lumineux dressé devant le front, avec sa lueur | toujours |

La chasseuse a son échine rouge-orangé et des antennes à braises. Un corps ailé garde le dos libre :
la voile reste sur le cou, les bulbes sur les flancs. Essais : `--organs=battant,cornue,grenier,braise`,
`--family=0..3`.

## Ciel de nuit

`landscape/shaders/sky.gdshader` dessine la nuit (étoiles, voie lactée, lune, nuages éclairés par la
lune) et les phénomènes de `weather/shaders/sky_phenomena.gdshaderinc` ; `shore/night_sky.gd` lui
passe l'heure et les tirages du directeur météo. Quand la nuit du jeu n'est pas la nuit
astronomique, il tire avec les mêmes chances. Étoile filante : une toutes les 14 à 38 s par temps
clair. La météorite est doublée d'un bolide dans le ciel ; son choc s'entend comme un tonnerre ; les
autres phénomènes sont silencieux. La lumière d'ambiance ne change pas. Essai :
`--hour=2 --sky=clear --event=aurora|shooting_star|meteor_shower|meteorite`.

## Besoins à l'écran (décision 45)

Le souffle est toujours affiché. Un anneau (ventre, eau, chaleur) n'apparaît que sous 40 %, en
fondu, et se retire au-dessus de 43 % ; rouge-orangé sous 15 %. Avant cela le corps le montre : il
grelotte sous 65 % de chaleur, halète sous 60 % d'eau, ses lueurs pâlissent sous 60 % de nourriture
(`shore_stage.gd`, `locomotion/creature.gd`).

## Noyade (valeurs provisoires)

- Nager vide le souffle en 40 s ; presque immobile à flot, il se refait en 25 s, et le corps n'est
  plus à bout de souffle à 10 %.
- À bout de souffle dans l'eau, il reste 15 s (`core_sim::shore::DROWN_LIMIT`) ; la marge se refait
  trois fois plus vite qu'elle ne s'use. La noyade n'entame plus la chaleur. La marge n'est pas
  sauvegardée.
- En plongée, le corps remonte de lui-même sous 20 % d'air ou à bout de souffle, et ne replonge
  qu'au-dessus de 70 %.
- À l'écran : « Tu te noies. Arrête de nager », bord rouge-orangé, barre de marge, cri et
  éclaboussure toutes les 2 s. Le souffle reste une jauge ambre ; l'air de plongée, des bulles.

## Aube gagnée

Après une nuit réussie, 7 s avant le bilan : le soleil monte de 13 degrés, doré, à travers une brume
qui passe (`day_light.gd`, `apply(hour, rise)`). Au gîte, la lueur d'appoint du corps est presque
éteinte : plus de halo orangé sous la dalle.

## Portée à l'aube (valeurs provisoires)

- La créature pond en entrant au gîte ; à l'aube, trois petits se tiennent devant (`brood_view.gd`).
  Stick ou flèches comparent (1, 2, 3 directement), « agir » ou « bondir » garde. Le petit gardé est le
  corps du jour suivant et reste dans la sauvegarde (`body`).
- Règle `creature_mesh::brood` : neuf natures (chiffres revus le 27/12, qui remplacent ceux d'ici : [portees.md](../systemes/portees.md)) ; un gain d'au moins 10 %, un prix d'au moins 2,5 %,
  trois gains différents. Le premier petit répond à ce que la vie a demandé (courir, nager, bondir,
  voler). Bornes : 8 à 45 kg, pointe 17 m/s, bond 1,8 m ; qui vole vole encore.
- À l'écran, les écarts sont en pour cent, la valeur brute en petit.

## Allures, courbe des jours, première mort (valeurs provisoires)

- Pas, trot, course : faim et soif à 85, 110, 220 % (arrêt 70 %) ; entendu à 8, 14, 25 m (accroupi 2 m).
- Jour 1 : la Coureuse seule, 82 % de sa pointe, avertit 2,6 s, charge 7 s. Jour 2 : maladie, avertit
  2,2 s. Jour 3 : chaleur, 1,9 s. Ensuite 1,7 s. Jamais moins de 1,6 s ; deux menaces à la fois au plus.
- Calme, Vive, Rude : écrites dans la règle (`shore/curve.rs`), aucun menu ne les propose encore.
- La première mort de la partie est rattrapée sur place : réserves à moitié, plaie refermée, 30 s de
  répit, la cause est dite.

## Chute, chaleur, maladie (valeurs provisoires)

- Chute : le corps encaisse une hauteur tirée de ses pattes, de son bond et de sa masse
  (`safe_fall_mm`) ; au-delà il est blessé, au-delà de trois fois il meurt. On tombe d'un aplomb.
- Chaleur : au-delà de 34 °C ressentis (soleil +7, course +8, mouillé −16). Brûlant à 70 % : plus lent,
  deux fois plus de soif ; à 100 %, 25 s pour trouver l'ombre ou l'eau.
- Maladie : une plaie jamais lavée à l'eau vive. Plus lent, une fois et demie plus de besoins, mortelle
  en 4 min ; deux pousses ou 12 s de repos au gîte la guérissent, et la portée y résiste. L'eau
  croupie est dans la règle, mais aucune mare n'est encore posée.
- L'Affût (dalle, au fond de l'eau) et l'Aplomb (éventail, pique du ciel, aussi sur ce qui vole) sont
  écrits et testés (`shore/beasts.rs`), mais **endormis** : ils ne sont pas dessinés, et rien
  d'invisible ne mord. Pour les réveiller : `pools` et `open_sky` dans `ShoreSim.begin`.
- Creuser une motte : écrit dans la règle, non affiché, aucune motte posée.

## Reste à faire

- Toutes les valeurs sont provisoires : personne n'a encore joué à la main.
- Le relief est le même pour tous les lieux ; seuls le climat et le ciel changent.
- `experience` et `touch_loss` sont lus par le pont mais pas affichés.
- Dessiner l'Affût et l'Aplomb, poser les eaux croupies et les mottes, un choix d'allure au menu.
- En vol, la chasseuse ne tente rien d'autre que le guet : pas d'attaque au décollage.
- Voiles sans rayons (planeur à patagium) : dessinées, pas déployées.
- En ligne : le bilan et la rive ne passent pas par le protocole.
