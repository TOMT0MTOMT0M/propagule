# Mordre et manger, dans le monde ouvert

Jet « geste du joueur » du chantier de la morsure (1/01/2027). Règles : [spec 054](../specs/054-la-carcasse-entamee.md) et [spec 026](../specs/026-vivre-dans-le-monde-ouvert.md). **État : intention écrite, code à écrire.** Cette page deviendra celle du système à l'entrée du jet.

## L'intention

Mots de Tom : « si le joueur ou une créature sauvage mange un corps mort on voit les morceaux qui s'enlèvent, tout procédural, **au même endroit que la bouche touche**, avec résistance des tissus » ; « pour la taille de la morsure il faut que ce soit en corrélation avec la taille de la bouche, la forme ».

### Temps par temps

1. **J'approche une bête.** Quand mes dents peuvent l'atteindre, l'invite dit « Mordre », avec ma touche. Elle se tait après trois morsures qui ont porté : j'ai compris.
2. **Je mords** (F, clic droit, RB ; un appui, une morsure). Le corps recule d'un rien puis se jette, la gueule s'ouvre en grand et claque. La caméra, derrière moi, avance un peu et plonge avec le coup : je sens la morsure même sans voir ma gueule. Le tout dure une demi-seconde, et je reste maître de mes pas.
3. **Je comprends l'issue sans lire un mot.** Les dents prennent : arrêt net de la caméra, bruit mat, la bête sursaute du côté du coup et crie. Elles glissent sur plus fort que moi : choc sec, la bête ne bronche pas. Elles ratent : claquement dans le vide, la caméra revient mollement.
4. **Je tue.** À la morsure de trop, la bête s'abat sur le flanc, là où elle est, avec son poids. Elle ne bouge plus. Ma gueule finit son geste, puis l'invite devient « Manger ».
5. **Je mange** (la touche de manger, tenue). Ma tête descend **là où je suis** : je me tiens à la cuisse, je mords la cuisse ; au cou, le cou. Les dents touchent la peau : là seulement la prise commence. La peau résiste et s'étire, je tire en reculant la tête par à-coups, le corps mort suit un peu ; puis ça cède d'un coup, et il manque un morceau à cet endroit, de la largeur de ma gueule. Le morceau pend de ma gueule ; je mâche, j'avale, et si je tiens toujours la touche la tête redescend à côté.
6. **Ma faim remonte quand la chair cède**, d'une marche à chaque morceau, jamais pendant que je tire pour rien. D'un creux au ventre plein : une vingtaine de secondes.
7. **Je lâche la touche, ou l'on me frappe** : la gueule lâche tout de suite, la tête remonte sans finir son geste, il ne reste que la marque des dents. Je peux fuir dans l'instant.
8. **La carcasse est vide** : l'invite disparaît, la tête se relève. Rien ne dit « vide » à l'écran : on le voit sur le corps.

### Les cas qui décident de la qualité

- **La gueule ne mord jamais le vide ni l'air au-dessus du corps** : si la tête n'arrive pas à la place visée, elle en prend une autre à sa portée ; si aucune ne convient, le corps se décale par petits pas ou l'invite se tait. Jamais un repas mimé à côté.
- **Un refus de la règle ne se voit pas et ne s'entend pas** : ni son, ni secousse, ni message.
- **Un corps qui ne mange pas de chair** peut mordre et tuer ; l'invite « Manger » ne lui est jamais montrée sur une carcasse.
- **Juste après la morsure qui tue**, tenir la touche de manger suffit : la tête descend dès que la gueule est libre, sans réappuyer.
- **Mordre en mangeant** lâche la carcasse et mord.
- **Au gîte, en vol, en nageant, couché, mort** : la touche ne fait rien.
- **Dans l'eau, on ne mord pas sans risque** : là où une bête ne peut pas venir me frapper, je ne peux pas la mordre non plus. La règle le tient, bête par bête ([troupeaux.md](troupeaux.md), « Le joueur dans l'eau ») : une courte sur pattes ne me suit que jusqu'à une demi-patte d'eau, et de plus profond ma morsure sur elle manque. Le geste suit `may_bite`, et l'invite demande aussi `HerdSim.can_reach(espèce)` ; aucun seuil à lui.

### Ce qu'on ne fait pas

Ni jet de sang, ni flaque, ni chiffre, ni barre de vie, ni viseur, ni ralenti. Pas de carcasse traînée ou emportée. Pas de son de repas en double : les anciens bruits de bouchée se taisent pour la chair. Pas de bête qui en tue une autre. Pas de règle dans Godot : il montre ce que la règle répond.

### Les réglages du joueur

La touche « Mordre » se change dans « Touches » (le clic droit reste en plus). « Mouvement réduit » : la caméra ne bouge plus du tout avec la morsure.
