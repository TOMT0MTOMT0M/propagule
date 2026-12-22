# Polices (22/12/2026)

Source de toutes : le dépôt officiel `google/fonts` (`ofl/<nom>/`). Licence lue dans `METADATA.pb` (`license: "OFL"`) et `OFL.txt` : SIL Open Font License 1.1 pour les onze. Accents français, œ, Œ, æ, « », ’ et tirets vérifiés avec fontTools. Aucune n'a les flèches ◄ ▲ ► : la police de Godot les complète. Date entre parenthèses : arrivée sur Google Fonts.

Jeu : **Bricolage Grotesque + Atkinson Hyperlegible Next**. Essayer une autre paire : `PAIR` dans `godot/ui/fonts.gd`, ou `-- --fonts=youngserif` / `unbounded` au lancement. Planche : `res://ui/fonts/specimen.tscn` (`-- --fonts=<paire>` ou `-- --sheet`), captures dans `out/essaim/polices/`.

## Titres

- **Bricolage Grotesque** (2023), gardée, retenue. Pièges à encre et corps optique : un air de planche scientifique vivante. Défaut : très serrée en gros. https://github.com/google/fonts/tree/main/ofl/bricolagegrotesque
- **Young Serif** (2023), gardée. Empattements charnus, organiques. Défaut : une seule graisse, ton plus « livre ». https://github.com/google/fonts/tree/main/ofl/youngserif
- **Unbounded** (2022), gardée. Large et ronde comme une vésicule, très moderne. Défaut : prend beaucoup de place, fichier de 780 Ko. https://github.com/google/fonts/tree/main/ofl/unbounded
- **Fraunces** (2020), écartée. Sérif douce réglable. Défaut : la plus ancienne, aspect éditorial, sans chiffres tabulaires. https://github.com/google/fonts/tree/main/ofl/fraunces
- **Gloock** (2023), écartée. Contraste élégant. Défaut : déliés fragiles, « VI » et « III » se collent en petit. https://github.com/google/fonts/tree/main/ofl/gloock
- **Kalnia** (2023), écartée. Silhouette rare. Défaut : contraste extrême, les finesses disparaissent en petit. https://github.com/google/fonts/tree/main/ofl/kalnia

## Texte

- **Atkinson Hyperlegible Next** (2025), gardée, retenue. Faite pour la lisibilité : I, l, 1 et 0 bien distincts, variable. Défaut : dessin un peu sec. https://github.com/google/fonts/tree/main/ofl/atkinsonhyperlegiblenext
- **Onest** (2023), gardée. Ronde, calme, variable. Défaut : moins de caractère, chiffre 1 très détaché. https://github.com/google/fonts/tree/main/ofl/onest
- **Instrument Sans** (2023), écartée. Fine et actuelle. Défaut : « % » et espaces serrés à 18 px. https://github.com/google/fonts/tree/main/ofl/instrumentsans
- **Figtree** (2022), écartée. Très propre. Défaut : banale. https://github.com/google/fonts/tree/main/ofl/figtree
- **Host Grotesk** (2024), écartée. Chiffres tabulaires d'office. Défaut : trait d'union aussi large qu'un tiret (« là-bas »). https://github.com/google/fonts/tree/main/ofl/hostgrotesk

## Hiérarchie (tailles dans `membrane_theme.tres`)

| Variation | Police | Taille | Usage |
|---|---|---|---|
| `ScreenTitle` | titre | 66 | titre d'écran (« Absorbée ») |
| `CardTitle` | titre | 33 | carte, menu, chiffre du palier (44 dans la lentille) |
| `Lead` | texte | 26 | cause de la mort |
| `Label` | texte 450 | 24 | texte courant |
| `Value` | texte 650 | 24 | gain d'une ébauche, nom d'une lignée |
| `Detail` | texte 500 | 20 | coût, ligne secondaire |
| `Small` | texte 500 | 18 | détail d'un bouton |

Chiffres à chasse fixe (`tnum`) sur tout le texte, interligne +4 px, approche −1 px sur le titre d'écran.
