extends RefCounted
## La partition : pour une scène et une mesure, les notes à jouer. Aucun son ici. Les temps sont
## comptés depuis le début de la mesure (une note peut déborder sur la suivante). Beaucoup de
## mesures restent vides : le silence fait partie de l'écriture.

const Motif := preload("res://audio/music/motif.gd")

## Longueur du cycle en mesures ; 0 : la pièce se joue une fois puis se tait.
const CYCLES := {
	&"silence": 1,
	&"menu": 10,
	&"globe": 10,
	&"germ": 6,
	&"emergence": 0,
	&"day": 16,
	&"dusk": 8,
	&"night": 12,
	&"den": 10,
	&"danger": 2,
	&"charge": 1,
	&"flight": 8,
	&"under": 6,
	&"dawn": 0,
	&"death": 0,
}


## `tier` : palier de la cellule, pour le germe. `roam` : le corps explore (couche en plus).
## `turn` : numéro du cycle, pour que deux tours ne soient pas identiques.
static func bar(scene: StringName, index: int, turn: int, tier: int, roam: bool) -> Array:
	var cycle: int = CYCLES[scene]
	var at := index if cycle == 0 else index % cycle
	match scene:
		&"menu":
			return _menu(at, turn)
		&"globe":
			return _globe(at)
		&"germ":
			return _germ(at, turn, tier)
		&"emergence":
			return _emergence(at)
		&"day":
			return _day(at, turn, roam)
		&"dusk":
			return _dusk(at)
		&"night":
			return _night(at, turn)
		&"den":
			return _den(at)
		&"danger":
			return _danger(at, turn)
		&"charge":
			return _charge()
		&"flight":
			return _flight(at, turn)
		&"under":
			return _under(at)
		&"dawn":
			return _dawn(at)
		&"death":
			return _death(at)
	return []


## L'exposition : la harpe seule, puis le souffle à l'octave, et de longs vides.
static func _menu(at: int, turn: int) -> Array:
	match at:
		0:
			return Motif.phrase("harp", 0.0, -9.0)
		2:
			return [Motif.note("bow", 1.0, -12, -17.0, 6.0)]
		4:
			var out := [Motif.note("harp", 0.0, -24, -13.0), Motif.note("harp", 2.0, -17, -15.0)]
			out.append_array(Motif.phrase("flute", 0.0, -13.0, 12 if turn % 2 == 1 else 0))
			return out
		6:
			return [Motif.note("harp", 0.0, -19, -15.0), Motif.note("glass", 2.0, 21, -23.0)]
		7:
			# L'écho au bois : les deux dernières notes seulement.
			return [Motif.note("wood", 0.0, 9, -17.0), Motif.note("wood", 2.0, 7, -19.0)]
	return []


## Le globe : le même motif à la harpe, deux fois plus lent, seul, avec de larges vides.
static func _globe(at: int) -> Array:
	match at:
		0:
			return Motif.phrase("harp", 0.0, -12.0, 0, 2.0)
		4:
			return [Motif.note("glass", 0.0, 19, -24.0)]
		7:
			return [Motif.note("harp", 0.0, -24, -16.0)]
	return []


## Dans la goutte, le motif n'est pas né : une note d'eau, puis deux.
static func _germ(at: int, turn: int, tier: int) -> Array:
	# La cellule naît au palier 3 : une note d'abord, deux à partir du palier 5, jamais plus.
	var count := 1 if tier < 5 else 2
	if at == 0:
		return Motif.phrase("water", 0.0, -13.0, 0, 1.0, Motif.NOTES, count)
	if at == 3 and turn % 2 == 0:
		return [Motif.note("glass", 2.0, 7 if tier < 5 else 14, -24.0)]
	if at == 4 and turn % 2 == 1:
		return [Motif.note("water", 1.0, -12, -15.0), Motif.note("water", 1.5, -10, -17.0)]
	return []


## Hors de l'eau, pour la première fois, les quatre notes.
static func _emergence(at: int) -> Array:
	match at:
		0:
			var out := Motif.phrase("water", 0.0, -10.0)
			out.append(Motif.note("bow", 0.0, -24, -15.0, 8.0))
			return out
		1:
			return [Motif.note("bow", 0.0, -17, -17.0, 4.0)]
		2:
			var out := Motif.phrase("harp", 0.0, -9.0)
			out.append_array(Motif.phrase("flute", 0.0, -13.0, 12))
			out.append(Motif.note("bow", 0.0, -12, -15.0, 8.0))
			out.append(Motif.note("skin", 0.0, -24, -14.0))
			return out
		4:
			return [Motif.note("glass", 0.0, 19, -20.0), Motif.note("harp", 0.0, -24, -13.0)]
	return []


## Le jour : le bois marche, la harpe répond, l'archet passe. Six mesures sur seize sont pleines.
static func _day(at: int, turn: int, roam: bool) -> Array:
	var out := []
	match at:
		1:
			out = Motif.phrase("wood", 0.0, -13.0)
		4:
			out = [Motif.note("harp", 0.0, -12, -13.0), Motif.note("harp", 1.5, -5, -16.0)]
		7:
			if turn % 2 == 0:
				# La tête du motif, puis une autre chute : sol, au lieu de la.
				out = Motif.phrase("harp", 0.0, -11.0, 0, 1.0, Motif.NOTES, 3)
				out.append(Motif.note("harp", 4.0, 5, -12.0, 4.0))
			else:
				out = Motif.phrase("flute", 0.0, -15.0)
		9:
			out = [Motif.note("bow", 0.0, -5, -20.0, 6.0)]
		12:
			# Le motif repris une quarte plus haut, sans sa fin.
			out = Motif.phrase("wood", 0.0, -15.0, 5, 1.0, Motif.NOTES, 3)
		14:
			out = [Motif.note("harp", 2.0, 7, -17.0)]
	if roam:
		# La découverte : un pas de bois grave et des cordes courtes entrent dessous.
		if at % 2 == 0:
			out.append(Motif.note("wood", 0.0, -12, -18.0, 1.0))
			out.append(Motif.note("wood", 2.5, -5, -21.0, 1.0))
		if at % 4 == 3:
			out.append(Motif.note("harp", 1.0, 2, -17.0))
			out.append(Motif.note("harp", 1.5, 9, -18.0))
			out.append(Motif.note("harp", 2.0, 14, -19.0))
	return out


## Le crépuscule : le motif deux fois plus lent, à l'archet, sous l'octave.
static func _dusk(at: int) -> Array:
	match at:
		0:
			return Motif.phrase("bow", 0.0, -15.0, -12, 2.0)
		5:
			return [Motif.note("flute", 0.0, 3, -19.0, 4.0), Motif.note("harp", 2.0, -12, -15.0)]
		6:
			return [Motif.note("flute", 0.0, 2, -20.0, 4.0)]
	return []


## La nuit : verre rare, souffle bas, le si est devenu si bémol.
static func _night(at: int, turn: int) -> Array:
	match at:
		0:
			return Motif.phrase("flute", 0.0, -17.0, 0, 2.0, Motif.SHADOW)
		3:
			return [Motif.note("glass", 1.0, 19, -23.0)]
		6:
			return [Motif.note("bow", 0.0, -24, -19.0, 8.0)]
		8:
			return Motif.phrase("glass", 2.0, -24.0, 12, 1.0, Motif.SHADOW, 2 + turn % 2)
	return []


## Au gîte : la harpe revient, lente, le si retrouvé.
static func _den(at: int) -> Array:
	match at:
		0:
			return Motif.phrase("harp", 0.0, -14.0, -12, 2.0)
		5:
			return [Motif.note("flute", 0.0, -5, -20.0, 6.0)]
		7:
			return [Motif.note("glass", 0.0, 14, -25.0)]
	return []


## Le danger enlève la musique : un coeur de peau, et de loin en loin la tête du motif, coupée.
static func _danger(at: int, turn: int) -> Array:
	var out := [Motif.note("skin", 0.0, -24, -12.0), Motif.note("skin", 0.75, -24, -18.0)]
	if at == 1 and turn % 2 == 1:
		out.append_array(Motif.phrase("wood", 2.0, -17.0, -12, 1.0, Motif.NOTES, 2))
	return out


static func _charge() -> Array:
	var out := []
	for beat in 4:
		out.append(Motif.note("skin", beat, -24, -10.0 if beat == 0 else -13.0))
		out.append(Motif.note("skin", beat + 0.5, -17, -19.0))
	return out


## Le vol, la joie du jeu : la harpe roule en croches, l'archet chante le motif, le souffle le
## double à l'octave, et la phrase finit par monter au ré aigu. Le fa# éclaire tout.
static func _flight(at: int, turn: int) -> Array:
	var roots := [-12, -12, -7, -7, -12, -10, -5, -12]
	var root: int = roots[at]
	var shape := [0, 7, 12, 16, 19, 16, 12, 7] if root == -12 else [0, 7, 12, 14, 19, 14, 12, 7]
	var out := []
	for i in shape.size():
		out.append(Motif.note("harp", i * 0.5, root + shape[i], -17.0 if i % 4 else -14.0, 1.0))
	out.append(Motif.note("skin", 0.0, -24, -17.0))
	out.append(Motif.note("skin", 2.5, -17, -22.0))
	match at:
		0:
			out.append_array(Motif.phrase("bow", 0.0, -10.0, 0))
		2:
			# Le même dessin parti du sol.
			out.append_array(Motif.phrase("bow", 0.0, -10.0, 5))
		4:
			out.append_array(Motif.phrase("bow", 0.0, -9.0, 0))
			out.append_array(Motif.phrase("flute", 0.0, -12.0, 12))
		6:
			out.append(Motif.note("bow", 0.0, 7, -10.0, 1.5))
			out.append(Motif.note("bow", 1.5, 9, -10.0, 0.5))
			out.append(Motif.note("bow", 2.0, 12, -8.0, 6.0))
			out.append(Motif.note("flute", 2.0, 16 if turn % 2 == 0 else 19, -13.0, 6.0))
			out.append(Motif.note("glass", 2.0, 24, -19.0))
	if at % 2 == 1:
		out.append(Motif.note("glass", 3.0, 19 if at % 4 == 1 else 21, -22.0))
	return out


## Sous l'eau : presque rien, l'eau et le verre. Le filtre du monde étouffe le reste.
static func _under(at: int) -> Array:
	match at:
		0:
			return Motif.phrase("water", 0.0, -13.0, -12, 2.0, Motif.NOTES, 3)
		3:
			return [Motif.note("bow", 0.0, -17, -19.0, 6.0)]
	return []


## L'aube réussie. La créature chante d'abord (voir conductor.gd) ; la harpe répond, le souffle
## reprend à l'octave, et pour la seule fois du jeu le motif se résout sur le ré aigu.
static func _dawn(at: int) -> Array:
	match at:
		0:
			return [Motif.note("bow", 0.0, -24, -20.0, 8.0)]
		2:
			var out := Motif.phrase("harp", 0.0, -8.0)
			out.append(Motif.note("bow", 0.0, -12, -15.0, 8.0))
			return out
		4:
			var out := Motif.phrase("flute", 0.0, -11.0, 12)
			out.append_array(Motif.phrase("harp", 0.0, -13.0))
			out.append(Motif.note("bow", 0.0, -5, -15.0, 8.0))
			return out
		6:
			return [
				Motif.note("flute", 0.0, 24, -12.0, 6.0),
				Motif.note("bow", 0.0, 12, -12.0, 8.0),
				Motif.note("harp", 0.0, -12, -12.0),
				Motif.note("harp", 0.25, -5, -13.0),
				Motif.note("harp", 0.5, 0, -12.0),
				Motif.note("glass", 1.0, 24, -18.0),
			]
		9:
			return Motif.phrase("wood", 0.0, -18.0)
	return []


static func _death(at: int) -> Array:
	if at == 0:
		return Motif.phrase("bow", 1.0, -13.0, -12, 1.5, Motif.BROKEN, 3)
	return []
