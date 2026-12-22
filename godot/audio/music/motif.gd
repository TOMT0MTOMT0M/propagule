extends RefCounted
## Le motif de PROPAGULE (décision 50). Quatre notes, en ré, à 72 à la noire, deux mesures à 4/4 :
##
##   ré4 (noire pointée)  mi4 (croche)  si4 (blanche)  la4 (ronde)
##
## Un pas, un grand saut de quinte vers le haut, un ton qui redescend et reste ouvert sur la quinte :
## rien n'est résolu, la lignée continue. Sans tierce ni septième, le motif se recolore : clair
## (vol, fa#) ou sombre (nuit, si bémol à la place du si). Il ne se résout au ré aigu qu'à l'aube.

const BPM := 72.0
const BEAT := 60.0 / BPM
const BAR_BEATS := 4
## Ré 4, numéro MIDI.
const TONIC := 62

## [temps de départ, demi-tons depuis le ré, durée en temps]
const NOTES := [[0.0, 0, 1.5], [1.5, 2, 0.5], [2.0, 9, 2.0], [4.0, 7, 4.0]]
## Nuit : la même courbe, le saut n'atteint que le si bémol.
const SHADOW := [[0.0, 0, 1.5], [1.5, 2, 0.5], [2.0, 8, 2.0], [4.0, 7, 4.0]]
## Mort : le saut retombe à la quinte et la quatrième note ne vient pas.
const BROKEN := [[0.0, 0, 1.5], [1.5, 2, 0.5], [2.0, -5, 4.0]]


static func hz(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)


## Le motif, ou ses `count` premières notes, à partir du temps `beat`, joué par `inst`.
## `stretch` allonge le rythme, `shift` transpose en demi-tons.
static func phrase(
	inst: String,
	beat: float,
	db: float,
	shift := 0,
	stretch := 1.0,
	notes: Array = NOTES,
	count := 4
) -> Array:
	var out := []
	for i in mini(count, notes.size()):
		var note: Array = notes[i]
		(
			out
			. append(
				{
					"beat": beat + note[0] * stretch,
					"inst": inst,
					"midi": TONIC + note[1] + shift,
					"db": db,
					"beats": note[2] * stretch,
				}
			)
		)
	return out


static func note(inst: String, beat: float, semitones: int, db: float, beats := 2.0) -> Dictionary:
	return {"beat": beat, "inst": inst, "midi": TONIC + semitones, "db": db, "beats": beats}
