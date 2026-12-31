# Relire les textes du jeu

But : passer en revue tout ce que le joueur lit, repérer les tournures toutes faites, corriger, et reporter les corrections dans le code sans les recopier à la main. Demande de Tom du 31/12/2026 (décision 289).

## Les trois gestes

1. **Relever** : `python scripts/textes.py extract` écrit `out/textes/textes.json` : chaque texte des scripts et scènes de `godot/`, avec son fichier, sa ligne et une clé stable. Le relevé est large exprès : une chaîne technique de trop s'ignore, un texte oublié ne se voit pas. Scènes de preuve, bancs et outils sont écartés.
2. **Relire** : la page `scripts/textes-page/index.html`, mise en ligne comme artefact privé de Tom avec `textes.json` à côté d'elle. Elle affiche chaque texte, souligne les tournures suspectes, et propose « Corriger » ou « Bon comme ça ». Les corrections sont enregistrées dans la base de l'artefact (collection `corrections`, un document par texte), que le producteur lit ; sans base, elles restent sur l'appareil et le bouton « Copier les corrections » en donne la liste.
3. **Reporter** : `python scripts/textes.py apply corrections.json` (ajouter `--dry` pour un essai). Une correction dont l'ancien texte n'est plus à sa place est refusée, jamais devinée. Ensuite : `bash scripts/headless-check.sh`, puis commit.

## Ce qui souligne

- **La police Slop Sans** (Context.dev, sur les tracés d'Inter) trace elle-même un trait rouge sous les clichés, à la frappe. Elle ne connaît que l'**anglais** (ses auteurs l'ont réglée sur des phrases anglaises) : sur nos textes français elle ne souligne rien. Elle servira telle quelle le jour d'une version anglaise.
- **Le détecteur de la page**, écrit pour le français : tiret long, opposition « pas X, mais Y », mots d'emphase, formules toutes faites, remplissage, accroches (rouge) ; listes par trois, adverbes d'emphase, images abstraites (jaune). C'est une liste de motifs dans `index.html` (`RULES`) : on l'allonge quand on trouve une tournure qu'elle a laissée passer.
- Un souligné est un indice. Un texte creux sans cliché ne sera pas souligné : l'onglet « Tous » sert à lire le reste.

## La police n'entre pas dans le dépôt

Elle est prise à la demande dans `out/textes/police/` (dépôt `context-dot-dev/slopsans`, commit `af4222c`, fichier `dist/SlopSans.woff2`, avec `OFL.txt` et `EcoGPT-LICENSE.txt` gardés à côté d'elle et mis en ligne avec la page). Tracés sous SIL Open Font License 1.1 ; la notice demande de garder aussi la licence d'attribution d'EcoGPT, citée dans la page. Elle ne sert qu'à l'outil : elle n'est ni dans le jeu ni dans `THIRD_PARTY.md`.

## Limites

- Les repères techniques (`%s`, `{act}`, `\n`) doivent rester identiques : la page refuse une correction qui les change.
- Les textes composés de plusieurs morceaux dans le code apparaissent morceau par morceau.
- Premier relevé, 31/12/2026 : 1 511 textes, 13 soulignés par le détecteur français, presque tous de faux signaux (noms dans les crédits, « Sans limite » pour les images par seconde).
