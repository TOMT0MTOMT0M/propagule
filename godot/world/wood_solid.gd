extends "res://landscape/obstacles.gd".Solid
## Un bois du monde ouvert dans la table des solides. Un tronc couché suit la pente, alors que le
## dessus d'un solide est de niveau : le sien monte de `rise` par mètre le long de `axis`. `base` et
## `top` valent à son milieu ; `open_trunks.gd` donne à la règle, qui ne lit que `top`, la hauteur à
## côté du corps.

const Obstacles := preload("res://landscape/obstacles.gd")

var rise := 0.0


## La place de son axe la plus proche de `spot` (m, depuis le milieu).
func along(spot: Vector2) -> float:
	return clampf((spot - at).dot(axis), -half.x, half.x)


## Son dessus à cette place.
func top_at(spot: Vector2) -> float:
	return top + rise * along(spot)


## Son dessus au-dessus de `spot`, en dôme vers le bord.
func over(spot: Vector2, table: Obstacles) -> float:
	return table.height_over(self, spot) + rise * along(spot)
