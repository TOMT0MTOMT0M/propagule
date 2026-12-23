# Rive : sens et régime du corps composé

Ce que les choix de la Trame (régime, bouche, yeux) changent sur la rive, et où c'est affiché. La règle est dans `crates/core_sim/src/shore/build.rs` (sens du joueur, repas) et `crates/core_sim/src/shore.rs` (chasse de la Coureuse) ; Godot n'affiche que ce que `ShoreSim` dit.

## Ce que le joueur perçoit (`godot/shore/shore_senses.gd`)

- `drain_sightings()` : à chaque nouvelle rencontre, une phrase (« Tu aperçois une chasseuse à ta gauche », « Tu entends des pas derrière toi »), un cri, et un coup d'œil de la caméra si le chasseur vu est hors cadre (`shore_camera.gd`, `glance` ; jamais en vol, en plongée, ni si la main tient le regard).
- À l'avertissement (`WARNED`) puis à la charge (`CHARGED`) : regard par-dessus l'épaule (`shore_camera.gd`, `peek` et `peek_at`). La vue seule tourne vers le chasseur (laissé à 0,3 rad de l'axe pour que le corps du joueur ne le cache pas) et se resserre selon sa distance (pas sous 60 % du champ), 2,8 s puis 2,2 s, puis revient. Les commandes gardent `yaw` : le joueur court où il courait. La souris l'annule après 1 s. `seen_yaw()` donne le lacet de l'image aux chevrons et aux phrases. Jamais en vol, en plongée ni au repos.
- `sightings()` et `sight(kind)` : un chevron pâle au bord de l'écran, plein si le chasseur est vu, en pointillé s'il est seulement entendu ; il grossit quand il approche (`shore_hud.gd`, `perceive`). Le rouge-orangé reste à l'avertissement et à la charge.
- `spotting()` : distance d'où l'on juge les choses, 30 m pour un corps ordinaire, plus loin avec des yeux qui se recouvrent. Le repère « Gîte » reste toujours visible en fin de jour ; sa distance n'est dite que dans cette portée, puis toujours à partir du crépuscule. Ventre sous 40 % : la pousse la plus proche est pointée si elle est dans cette portée.
- Sans corps composé (partie sans Trame), `sightings()` est vide : aucune marque, aucun changement.

## Le repas (`godot/shore/shore_meal.gd`, textes dans `shore_lines.gd`)

- `bite_pace()` et `bites_per_plant()` : anneau ambre à crans au-dessus de l'invite, un cran par bouchée, coche à la fin. Au premier repas après la Trame, une phrase dit l'effet de la bouche et du régime.
- Refus dits à l'écran, au plus une fois toutes les 8 s par cause : régime (`refused()` : œufs ou charogne pour un brouteur), plante vide (`bare()`), trop loin (`mouth_reach()`), pas sur la terre ferme, carcasse finie (`picked()`).
- La charogne de l'événement « carcasse échouée » est donnée à la règle par `TramePassage.apply(..., carrion)`.

## Ce que la Coureuse perçoit (règle, décision 87)

Elle entend (4 m immobile, 8 m au pas, 14 m au trot, 25 m en courant, 2 m baissé) et elle voit : 16 m de jour, 7 m de nuit, moitié moins pour un corps baissé. Sorties du joueur : un couvert, l'eau (sous la surface, ou profonde), le gîte, se baisser dans l'herbe haute, ne pas rester là où elle l'a vu. Piste perdue : elle se replie.

## L'herbe autour du corps (`godot/shore/shore_contact.gd`)

Avant chaque `tick`, la rive dit `ShoreSim.look(cap, herbe)` : le cap du corps et la hauteur de l'herbe sous lui, en mètres, avec les poids et la vigueur de `grass.gdshader` (grands brins : 0,34 m fois la vigueur du lieu ; roseaux : 0,95 m ; clairières, neige et site compris). Zéro dans l'eau, en vol, sur la roche, sous plus de 6 cm de neige, dans un pré clairsemé. La règle s'en sert deux fois :

- **Se cacher** (`shore.rs`, `hidden`) : baissé dans au moins 0,30 m d'herbe, le corps est invisible à la Coureuse. Ne demande pas de corps composé. Seuil fixe : la taille du corps n'y entre pas.
- **Voir** (`build.rs`, `sees`) : si l'œil est plus bas que l'herbe, le joueur ne voit pas la Coureuse au-delà de 12 m. N'agit qu'avec un corps composé (`set_build`, posé par `TramePassage.apply` après la Trame).

Autour du départ (graine 7, bas-fonds, carré de 80 m) : 35 % sans herbe, 20 % sous 0,30 m, 43 % de 0,30 à 0,60 m, 2 % au-delà. Corps baissé à 6 m d'une chasseuse, 90 s de règle : avec 0,34 m elle ne l'a jamais repéré ; à découvert elle avertit et charge.

`--trace-senses` écrit dans le journal la hauteur dite et le compte des sons branchés (`SENSES:`), toutes les 10 s.

## Limites connues

- La vue de la Coureuse n'est dans le jeu qu'après reconstruction de la DLL du pont (`docs/studio/pont.md`).
- L'anneau compte les bouchées depuis l'événement `Ate` : il repart de zéro après une reprise de sauvegarde. Sa durée est estimée (3 s divisées par l'allure et le nombre de bouchées).
- Nids toujours vides, tubercules non posés : `dug()` et le refus des œufs ne se rencontrent pas encore. La carcasse n'a pas de dessin vérifié.
- `field()` n'est pas montré à l'écran.
