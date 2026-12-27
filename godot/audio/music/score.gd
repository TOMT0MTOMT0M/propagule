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
	&"open_day": 48,
	&"open_dusk": 32,
	&"open_night": 40,
	&"open_den": 28,
	&"open_alarm": 2,
}

## Signatures écrites en notes de la partition (les quatre courtes sont dans `instruments.gd`).
const SIGNATURES: Array[StringName] = [&"brood", &"chosen", &"first_breath"]
## Sous la forte pluie, ces scènes ne jouent qu'une phrase sur deux, au grave.
const THINNED: Array[StringName] = [&"day", &"dusk", &"night", &"den"]

## Scènes où la même note d'archet revient en quelques secondes : un coup d'archet sur deux y est
## l'autre (`Instruments.SECOND_STROKES`).
const RETURNING: Array[StringName] = [&"day", &"dusk", &"night", &"den", &"flight"]

const HEAVY_TRIM_DB := 5.3

## Une main ne tombe jamais deux fois au même endroit : retard (en noires) et recul (dB) au plus.
const LOOSE_BEATS := 0.07
const LOOSE_DB := 2.0


## `wait` : secondes avant la première note. `hush` : secondes pendant lesquelles la partition se
## tait, comptées depuis l'appel. Temps des `notes` en noires.
static func signature(name: StringName) -> Dictionary:
	match name:
		&"brood":
			# La portée : ré mi au verre, à l'octave, puis le la dans l'eau. Après son cri.
			var soft := [
				Motif.note("glass", 0.0, 12, -13.0),
				Motif.note("glass", 0.6, 14, -14.0),
				Motif.note("water", 1.5, 7, -11.0),
			]
			return {"wait": 1.4, "hush": 4.4, "notes": soft}
		&"chosen":
			# Le motif entier, une fois, à la harpe. Il reste sur le la.
			return {
				"wait": 1.2,
				"hush": 1.2 + 10.0 * Motif.BEAT,
				"notes": Motif.phrase("harp", 0.0, -8.0)
			}
		&"first_breath":
			# Une mesure de silence pour le souffle, puis le motif terrestre : archet et bois.
			var notes := Motif.phrase("bow", 0.0, -10.0)
			notes[3].beats = 6.0
			notes.append_array(Motif.phrase("wood", 0.0, -14.0))
			notes.append(Motif.note("bow", 0.0, -12, -18.0, 8.0))
			notes.append(Motif.note("skin", 0.0, -24, -15.0))
			var bar := Motif.BAR_BEATS * Motif.BEAT
			return {"wait": bar, "hush": bar + 10.0 * Motif.BEAT, "notes": notes}
	return {}


## Une phrase réécrite pour percer le moins mal sous l'averse : les timbres fins se taisent, le
## reste passe à la corde frottée, plus bas, avec un coup de peau. Vide si rien ne reste.
static func heavy(notes: Array) -> Array:
	var out := []
	for note: Dictionary in notes:
		if note.inst == "glass" or note.inst == "water":
			continue
		var low := note.duplicate()
		if low.inst != "skin":
			low.inst = "bow"
			# Une note tenue sonne bien plus fort qu'une note pincée de même niveau.
			low.db -= HEAVY_TRIM_DB
			if low.midi >= Motif.TONIC - 2:
				low.midi -= 12
		out.append(low)
	if not out.is_empty():
		var first: float = out[0].beat
		out.append(Motif.note("skin", first, -24, -18.0))
	return out


## `tier` : palier de la cellule, pour le germe. `roam` : le corps explore (couche en plus).
## `turn` : numéro du cycle, pour que deux tours ne soient pas identiques.
# gdlint: disable=max-returns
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
		&"open_day":
			return _loosen(_open_day(at, turn), at + 100 * turn)
		&"open_dusk":
			return _loosen(_open_dusk(at), at + 100 * turn)
		&"open_night":
			return _loosen(_open_night(at), at + 100 * turn)
		&"open_den":
			return _loosen(_open_den(at), at + 100 * turn)
		&"open_alarm":
			return _open_alarm(at, turn)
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


# --- Le monde ouvert ---
# Le monde ouvert (`docs/son/musique.md`) : rien au-dessus du si 3 (247 Hz), jamais plus de deux
# timbres à la fois, et une quarantaine de secondes de silence entre deux phrases. Chaque scène
# s'ouvre sur du silence : le monde sonne d'abord.


## Le jour : trois passages en deux minutes et demie. Le motif au bois grave et deux cordes qui
## restent ; un archet au plancher et la tête du motif ; deux coups de peau et deux pas de bois.
static func _open_day(at: int, turn: int) -> Array:
	var first := turn % 2 == 0
	match at:
		3:
			if first:
				return Motif.phrase("wood", 0.0, -13.0, -12)
			return Motif.phrase("harp", 0.0, -13.0, -12, 2.0)
		5:
			if first:
				return [Motif.note("harp", 0.0, -24, -14.0), Motif.note("harp", 1.5, -17, -17.0)]
		19:
			return [Motif.note("bow", 0.0, -24, -20.0, 8.0)]
		20:
			if first:
				# La tête du motif tombe sur le sol grave au lieu du la.
				var out := Motif.phrase("harp", 0.0, -13.0, -12, 1.0, Motif.NOTES, 3)
				out.append(Motif.note("harp", 4.0, -19, -14.0))
				return out
			return [Motif.note("wood", 2.0, -5, -16.0), Motif.note("wood", 3.5, -12, -17.0)]
		35:
			return [Motif.note("skin", 0.0, -24, -16.0), Motif.note("skin", 1.5, -24, -20.0)]
		36:
			if first:
				return Motif.phrase("wood", 0.0, -16.0, -12, 1.0, Motif.NOTES, 2)
			return [Motif.note("harp", 0.0, -24, -15.0)]
	return []


## Le soir : le motif deux fois plus lent à l'archet grave, puis fa et mi, qui ne concluent pas.
static func _open_dusk(at: int) -> Array:
	match at:
		2:
			return Motif.phrase("bow", 0.0, -18.0, -12, 2.0)
		17:
			return [Motif.note("bow", 0.0, -9, -20.0, 4.0)]
		18:
			return [Motif.note("bow", 0.0, -10, -21.0, 4.0), Motif.note("harp", 1.0, -24, -16.0)]
	return []


## La nuit : l'ombre du motif aux cordes les plus graves ; une peau seule ; un archet au plancher
## sous deux pas de bois.
static func _open_night(at: int) -> Array:
	match at:
		4:
			return Motif.phrase("harp", 0.0, -14.0, -24, 2.0, Motif.SHADOW)
		17:
			return [Motif.note("skin", 0.0, -24, -18.0), Motif.note("skin", 5.0, -24, -22.0)]
		27:
			return [Motif.note("bow", 0.0, -24, -20.0, 8.0)]
		28:
			return [Motif.note("wood", 1.0, -12, -19.0), Motif.note("wood", 2.5, -10, -21.0)]
	return []


## Au gîte : le motif lent à la harpe, le si retrouvé ; bien plus tard, une corde et deux bois.
static func _open_den(at: int) -> Array:
	match at:
		1:
			return Motif.phrase("harp", 0.0, -15.0, -12, 2.0)
		15:
			return [Motif.note("bow", 0.0, -17, -21.0, 6.0)]
		17:
			return [Motif.note("wood", 0.0, -3, -19.0), Motif.note("wood", 2.0, -5, -20.0)]
	return []


## Une bête charge : un seul coup de peau par mesure, jamais le double battement d'un cœur. Le
## premier vient 1,25 s après le départ : on entend d'abord la bête.
static func _open_alarm(at: int, turn: int) -> Array:
	var out := [Motif.note("skin", 1.5, -24, -12.0)]
	if at == 1 and turn % 2 == 1:
		out.append_array(Motif.phrase("wood", 2.5, -17.0, -12, 1.0, Motif.NOTES, 2))
	return out


## Le jeu d'une main : chaque note un peu en retard et un peu moins forte, toujours pareil pour la
## même mesure du même tour (la partition reste une fonction pure).
static func _loosen(notes: Array, bar_seed: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(bar_seed)
	for note: Dictionary in notes:
		note.beat += rng.randf() * LOOSE_BEATS
		note.db -= rng.randf() * LOOSE_DB
	return notes
