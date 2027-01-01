# 007 — Déblocages : premier lot de la Strate

**Statut :** fait côté Godot, 22/12/2026. **Source :** `docs/propositions/progression.md`.

## But

Six dépôts gagnés en jouant, gardés d'une partie à l'autre, à partir des seuls événements du pont (spec 004). Aucune règle de jeu : la Strate ne donne que des parures et des titres, jamais de puissance.

## Les six dépôts

| Dépôt (id) | Condition | Débloque |
|---|---|---|
| Stries de rescapée (`stripes`) | 3 frôlements en une partie | Stries de flanc, titre « Lignée Rescapée » |
| Mouchetures de suie (`soot`) | Être mangée une fois | Mouchetures de membrane |
| Braise d'eau (`ember`) | Série de 12 en une partie | Halo turquoise très léger |
| Orient pâle (`nacre`) | 10 perles, cumulées | Reflet nacré sur la membrane |
| Soupir d'étranglement (`sigh`) | 10 divisions, cumulées | Cri grave à chaque division |
| Liseré des sœurs (`sisters`) | Recroiser une sœur vivante | Liseré pâle, titre « Lignée Fidèle » |

Une sœur est recroisée quand, après avoir été vue puis s'être éloignée (plus de 8 rayons, ou hors de vue), elle revient à moins de 3 rayons.

**Paliers annoncés** (indices, hors du pourcentage) : Pourpre de fond, Anneaux de veille, Voile cyan, Grenier perlé, Sous la dalle.

## Parures

Le joueur reste **ambre** et reconnaissable d'un coup d'œil : aucune parure ne change la teinte du corps, ni ne ressemble à un marqueur de jeu. Liseré, motif, reflet et halo suivent le contour réel de la cellule, en traits discrets. Ni rouge-orangé (danger) ni jaune (objectifs). Une parure par place (motif, halo, reflet, voix, titre) ; la première obtenue se porte d'elle-même.

## En partie

- **Annonce :** une goutte de verre au bord droit, hors des 60 % centraux, son `draft_pick`. Elle attend le calme (pas de menace, de voile de mort ni d'ébauches), une toutes les 15 s au plus.
- **Rappel :** « encore N » au-dessus du HUD, à mi-chemin ou à 3 pas, 4 s.
- **À la mort :** titre, actes de la partie, dépôts de la partie, le plus proche.

## Écran « Strate »

Depuis la pause, et sur le globe (bouton, touche C, Select). Carotte à cinq couches (seule « Parures » est ouverte), les six dépôts avec compteur ou parure portée, pourcentage sur les six, aperçu de sa cellule, choix du titre, statistiques de toutes les vies. Clavier, souris, manette.

## Profil

`user://strate.cfg`, écrit par `SaveFile` comme une partie, à l'âge `strate` : somme, relecture, copies `.bak` et `.bak2` ; dedans `counts`, `unlocked`, `prefs`, et ce que cette version ne connaît pas, gardé (spec 046, règles 10 à 13). Un fichier texte d'avant (`strate 1`) est mis de côté sous `.illisible` et le profil repart neuf. Le fichier est commun à toutes les lignées : avant d'écrire, on relit et on réunit avec ce qu'un autre jeu a pu y mettre ; ce qui est compté depuis la dernière écriture s'y ajoute. Une parure portée d'office (`offer`) ne remplace pas un choix écrit par l'autre jeu, et une copie d'avant ne reprend aucun choix. Tenu par un autre programme, il n'est ni mis de côté ni recouvert. Écriture à chaque dépôt, division, mort et à la sortie.

**Écart à la proposition :** le profil est tenu par Godot, pas par le serveur ; à reprendre dans `core_sim` avec les événements `Trace` et `Unlocked`.

## Débogage

`--strate-echelle=0.3` abaisse les seuils et écrit dans `user://strate-essai.cfg`. `--autoplay` seul ne lit, n'écrit, n'annonce et ne porte rien. `--strate-profil=<chemin>`, `--strate-fin=N` et `--strate-globe` servent aux captures.

## Vérification

Deux parties de suite à seuils abaissés (le profil persiste), captures sous `out/essaim/deblocages/`, journal sans `SCRIPT ERROR`, `gdformat` et `gdlint` propres.
