# Vivre dans le monde ouvert : besoins, danger, mort, gîte

État au 25/12/2026 : règles écrites et testées en Rust. Jouable dans le monde ouvert (« En jeu », plus bas). Règle : [spec 026](../specs/026-vivre-dans-le-monde-ouvert.md), lots V1 et V2 ; décisions 133 et 136. Code : `crates/core_sim/src/vitals.rs` (le corps), `wild.rs` et `wild/save.rs` (la vie dans le monde).

## Ce que ça fait

- **Le corps, une seule fois** (`vitals`). Faim, soif, chaleur, jeûne, noyade, mouillé, blessure, chute, coup de chaleur, maladie, bouchée, gorgée, coût et bruit des allures, mort et première mort rattrapée. La rive et le monde ouvert appellent les mêmes fonctions avec les mêmes valeurs. La rive garde ses chasseurs, ses plantes et ses mottes, ses présages, son horloge qui finit à l'aube et le format de sa sauvegarde.
- **Le jour tourne en rond.** Crépuscule à 6 min 30, nuit à 7 min 30, aube à 10 min, puis le jour d'après, sans écran. Dormir au gîte dès le crépuscule fait passer la nuit en vingt-cinq secondes environ.
- **Une bête touche.** Le premier coup blesse (60 s), un second avant que la plaie se ferme tue. Après un coup qui blesse, aucun autre ne porte pendant 2 s. À +2, la première blessure fait aussi boiter 20 s (30 points d'allure en moins). Aucun coup ne porte au gîte, dans le répit, en l'air, ni dans l'eau (nage, ou plus de 0,55 m) si la bête est à +1 ou moins. Là, les bêtes elles-mêmes renoncent : une territoriale menace, sans charger ni poursuivre, même attaquée (`fauna::react`).
- **Manger et boire.** L'appelant dit le repas et l'eau à portée ; le corps décide s'il digère, à quel rythme, et ce qu'il en tire. L'eau douce désaltère ; croupie, elle rend malade dès le deuxième jour. La mer ne désaltère pas et double la soif pendant une minute après la dernière gorgée ; l'événement `Salted` ne vient qu'une fois par partie.
- **Au gîte.** Le jour, manger et boire ce qui est à portée passent d'abord ; dès le crépuscule, dormir. On est à l'abri dans les deux cas.
- **Mourir.** La cause est toujours dite, avec le numéro de l'espèce si une bête a tué. On se relève au dernier gîte où l'on dormait quand l'aube est venue ; y passer ne suffit pas. Réserves à moitié au moins, l'heure ramenée une minute et demie avant le crépuscule si elle était plus tardive, le jour gardé, 30 s de répit. La première mort est rattrapée sur place, une fois.
- **Dehors la nuit.** Tapi, au sec et sous un couvert, le froid du lieu est plafonné à 100 % : qui a chaud au crépuscule finit la nuit avec 10 % de chaleur, partout. Debout ou mouillé, on meurt de froid avant l'aube, même au froid ordinaire ; tapi au sec mais à découvert, on ne survit qu'à moins de 110 %.

## En jeu

Lancer : `godot --path godot -- --world=open --seed=1`. Code : `godot/world/open_life.gd` (tout ce qui suit), `open_table.gd` (la bouche), `open_den.gd` (le gîte), `open_light.gd` (le jour qui recommence) ; `open_world.gd` n'a que les appels. Pont : `crates/godot_bridge/src/wild.rs`, classe `WildSim`. Sans `WildSim`, un avertissement, et le monde ouvert reste celui d'avant.

- **Écran** : l'affichage de la rive (`shore_hud.gd`). Souffle toujours ; faim, soif et chaleur sous 40 % ; cadran du jour ; repère « Eau » quand la soif passe sous 45 %, « Gîte » dès la fin de l'après-midi.
- **Action** (E, ou X à la manette), maintenue : manger, boire, dormir, avec les gestes de la rive.
- **Plantes** : semées à 90 m autour du joueur, un carré par image ; une plante vidée disparaît, et revient quand la règle la fait repousser.
- **Eau** : lacs et rivières. Une rivière n'est pas dessinée : seul le mot « Boire » la dit, et le corps boit au sol.
- **Jour et nuit** : le soleil va d'est en ouest, la nuit est celle de la rive (lune, sans ciel de nuit propre).
- **Gîte de naissance** : posé sur le sol sec le plus plat, de 7 à 25 m du lieu de naissance (`WildSim.den_site`). Racines, ou glace sur la banquise.
- **Mort** : voile, cause, puis l'action pour se relever au gîte. Une bête est dite par ses pattes et son poids : les espèces n'ont pas de nom.
- **Coups** : signal `struck` de `open_herds.gd`, s'il existe.
- **Sauvegarde** : clé `life` (base64) de `partie-monde.sav`. Une sauvegarde sans elle se lit encore ; une vie illisible est copiée dans `partie-monde.sav.abimee` avant d'en commencer une neuve.
- **Preuve** : `--life=<dossier>` joue seul manger, boire, la nuit, la sauvegarde, la mort et la reprise, dépose des images et écrit `LIFE: PASS`.

Manque en jeu : les parois du gîte n'arrêtent pas le corps, creuser une racine n'a pas de geste, boiterie sans animation propre, ciel de nuit, météo (toujours clair), menu de pause.

## Pour le pont

```rust
let config = WildConfig { home, temper, mercy, body: Body { walk, cruise, safe_fall, hardy, senses, upkeep } };
// Une vie neuve seulement sans sauvegarde. Des octets abîmés, ou d'une version plus récente, rendent
// `None` : garder le fichier à part et le dire, ne jamais l'écraser.
let mut wild = if bytes.is_empty() { Wild::new(config) } else { Wild::load(config, &bytes)? };
herds.set_day(wild.day()); // dès l'ouverture, pas seulement à l'aube

// À chaque image, un appel par coup reçu, même s'il n'y a pas de pas de règle à cette image :
for beast in herds.step(delta, &[wild.prey(&senses, radius_mm)], &mut terrain) {
    if beast.strikes {
        wild.strike(Blow { species: beast.species, gap: gap_of(beast.species) });
    }
}
// Trente fois par seconde (TICK_HZ) :
wild.step(&senses);      // place, allure, eau, chute, air ; repas, eau et gîte à portée
for event in wild.drain_events() {
    // Dawn { day } : herds.set_day(day). Died { cause, by } : la phrase, avec le nom de l'espèce `by`.
}
// Après la mort, au choix du joueur :
if let Some(den) = wild.retry() { /* poser le corps à `den` */ herds.arrive(); }
```

- **Le répit et le gîte, côté bêtes.** Rien à faire : `prey` dit `sheltered` au gîte comme pendant le répit, et aucune bête ne charge ni ne chasse. Une territoriale continue de menacer ; si l'on reste à ses pieds, elle part dès que le répit finit. Le montrer (`respite()`).
- `senses.fall` ne vaut qu'un pas : le garder jusqu'au prochain, comme `ShoreSim`.
- « À portée » : `wild.vitals().body().mouth_reach()` pour la bouche, 2,6 m pour un gîte. Le gîte de naissance et le dernier où l'on a dormi sont connus de la règle ; `senses.den` ne sert que pour les autres.
- Un repas refusé par le régime : `body().digests(kind)` est faux. Le geste passe alors à l'eau, s'il y en a.
- L'événement `Ate` dit une bouchée ; vider la plante est à l'appelant (`bites_per_plant()`), en attendant le lot V3.
- À lire : `vitals()` (réserves, plaie, maladie, noyade, chaleur), `pace()`, `clock()`, `day()`, `den()`, `limping()`, `salted()`, `death()`, `target(&senses)`.
- **Sauvegarde.** `save()` écrit des paires (numéro de champ, valeur) et une somme. Un champ absent garde sa valeur de départ, un numéro inconnu est ignoré, une version plus récente ou des octets abîmés sont refusés (`None`). La mort est sauvegardée : relancer le jeu ne la rattrape pas. Le lot V3 ajoutera ses plantes vidées par de nouveaux numéros.

## Où régler

| Quoi | Où |
|---|---|
| Faim, soif, froid, noyade, plaie, chute, chaleur, maladie, heures du jour, répit | `vitals.rs`, en tête (change aussi la rive : refaire les empreintes de `shore_prints.rs`) |
| Écart entre deux coups, boiterie, eau de mer, froid quand on est tapi, eau qui arrête une bête | `wild.rs`, en tête |
| Dangers par jour (chaleur au troisième, maladie au deuxième), bruit selon l'allure de jeu | `shore/curve.rs` |

## Preuves

| Preuve | Commande |
|---|---|
| La rive n'a pas bougé : 130 vies tirées au hasard, sauvegarde, état et événements relevés chaque seconde sur le code d'avant l'extraction ; l'épreuve exige que chaque cause de mort et chaque événement y passe | `cargo test --release -p core_sim --test shore_prints` |
| Règles 1, 2, 8 à 15 et 17 (la 16 est de l'écran) ; un vrai `Herds` (une territoriale, une chasseuse) contre `Wild` sur sol plat : blessure, mort, reprise, répit, danger qui revient, gîte | `cargo test -p core_sim --test wild` |
| Réactions au gîte et dans l'eau | `cargo test -p core_sim --test fauna reactions` |

## Limites

- Le plafond du froid suppose un corps qui a chaud et sec au crépuscule : mouillé ou déjà transi, on peut mourir quand même.
- Il faut tenir l'action jusqu'à l'aube pour qu'un gîte devienne le sien.
- Une territoriale attirée jusqu'au gîte y menace sans se lasser, puis charge à la sortie : `herds/mind.rs` doit la faire rentrer (lot des espèces fortes, en cours).
- Un couvert arrête la pluie ici ; sur la rive, elle mouille même dessous.
- La chaleur n'accable qu'à partir du troisième jour et l'eau croupie qu'au deuxième, même pour qui naît au désert : ce sont les jours de la rive.
- Hors de ces lots : nourriture semée et lacs (V3), pont et scène (V4), étoffe non dépensée de la Trame (`Shore::stock`), abris du monde, météo.

## Pas prouvé

- Rien n'a été joué : durées, boiterie et prix de la mer sont à régler en jeu.
- `Wild` et `Herds` n'ont tourné ensemble que sur sol plat, avec des corps d'essai qui tournent sur place.
