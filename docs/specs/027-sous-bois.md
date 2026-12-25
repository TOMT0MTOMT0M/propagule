# 027 : le sous-bois du monde ouvert

Écrite le 25/12/2026 par `dir-son` (végétation), sur demande du producteur et proposition de `dir-monde`. Suit la [spec 022](022-arbres-sur-le-ruban.md) (arbres). Matière : [vegetation-du-monde-ouvert.md](../monde/vegetation-du-monde-ouvert.md).

## But

Entre les troncs, le sol est nu. À hauteur de bête, une forêt doit avoir un étage bas : on y voit des fougères, de jeunes arbres et du bois mort, et une forêt tempérée ne ressemble pas à une taïga même sans lever la tête.

## Règles

1. **Seulement sous des arbres semés.** L'essence dominante à 15 m et le couvert viennent des plantes réelles du morceau (`open_woods.gd`), jamais du biome. Une clairière garde l'herbe et les jeunes pousses.
2. **Ce qui pousse** :

| Couvert dominant | Ombre | Trouée, lisière | Au sol partout |
|---|---|---|---|
| hêtre, chêne, noisetier | fougères en touffes larges, par nappes | jeunes hêtres et chênes, fougères plus hautes et plus claires | troncs couchés, branches, souches moussues, champignons sur le bois |
| épicéa, pin, bouleau | peu de chose : petites fougères rares, rameaux secs tombés | jeunes épicéas et bouleaux serrés | beaucoup de bois mort à tous les stades, souches, galettes de racines |
| chêne vert, pin d'Alep | presque rien | jeunes chênes verts bas | branches sèches grises, rares |

3. **Par nappes, jamais réparti à égalité** : des plaques de 4 à 15 m, des vides francs entre elles, un passage libre toujours lisible. Le bois mort est au pied des arbres et en travers, posé sur le sol et suivant sa pente, un peu enfoncé.
4. **Quantités de départ, par hectare de forêt** : 12 troncs couchés, 6 souches, 3 galettes de racines, 60 branches ; fougères sur 15 à 35 % du sol en forêt tempérée, moins de 8 % en taïga ; jeunes arbres surtout dans les trouées. Un quart du bois mort en maquis et en marais.
5. **Rien** sur sable, galets, vase, laisse, roche, dans l'eau, ni sur plus de 40° (`godot/world/soil.gd`, lu, jamais modifié). Rien non plus dans un tronc.
6. **Même graine, même sous-bois**, quel que soit l'ordre des morceaux ; rien ne bouge ni ne change au recentrage de l'origine.
7. **Selon la taille du joueur** : visible jusqu'où cela compte (petites plantes 45 m, gros bois 120 m), en fondu, sans apparition nette ; au-delà, non calculé.
8. Matières du projet : bois et feuillage par les shaders existants des arbres et des objets, l'éclairage et le vent des arbres. Bois mort : écorce de l'essence voisine, mousse du côté de l'ombre et du haut selon l'humidité, bois gris et sec au maquis.
9. C'est un décor : aucune règle de jeu, aucune collision dans ce lot. Les gros bois fournissent leur place et leur rayon comme les troncs.

## Partage

- `dir-son` : `godot/landscape/trees/open_understory.gd` et ses formes, son appel dans `open_woods.gd`.
- `dir-monde` : l'herbe, y compris sous les arbres, la litière et la mousse du sol ; `soil.gd`, `cover.gd`, `godot/landscape/shaders/`.

## Hors périmètre

Herbe, litière du sol, lianes, forêt humide, collision, choses à manger, mesure du coût (décision 119).

## Preuves de fin

- Forêt tempérée et taïga vues du sol, au même point, avant et après, « élevé », 1080p, 15 h ; plus un gros plan à 3 m d'une souche et d'une fougère. Vues par le `juge`.
- Images avant et après un recentrage : identiques à l'écart d'une image à l'autre.
- `--ribbon=walk` PASS et `shore-check.sh` PASS, aucune ligne `ERROR` nouvelle.
- Même graine, même semis : empreinte de deux chargements dans un ordre différent.
