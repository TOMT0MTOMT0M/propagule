extends RefCounted
## Anatomie sonore d'une créature. Tout vient du corps ; `individual` distingue deux animaux
## d'une même espèce.

enum Source { FOLDS, SYRINX, STRIDULATION, CLICKS }

const SOUND_SPEED := 350.0

var label := "creature"
var mass_kg := 10.0
## Longueur du conduit vocal (gorge et cou compris), en mètres. 0 : déduite de la masse.
var tract_m := 0.0
## Ouverture maximale de la bouche, 0 à 1.
var mouth := 0.7
var sac := false
var sac_litres := 0.0
var source: int = Source.FOLDS
var roughness := 0.2
## 0 : herbivore, 1 : carnivore. Teinte : plus rauque et plus bas quand il monte.
var diet := 0.3
var individual := 1


static func make(values: Dictionary) -> RefCounted:
	var body: RefCounted = load("res://audio/voice/voice_body.gd").new()
	for key: String in values:
		body.set(key, values[key])
	return body


func tract_length() -> float:
	if tract_m > 0.0:
		return tract_m
	return 0.17 * pow(mass_kg / 70.0, 0.33)


## Fondamentale de repos (Hz) : f = k * M^-0,4 (Fletcher 2004), calée sur 150 Hz à 70 kg.
func base_pitch() -> float:
	var hz := 820.0 * pow(mass_kg, -0.4)
	if source == Source.SYRINX:
		hz *= 1.7
	hz *= lerpf(1.08, 0.88, diet)
	return clampf(hz, 22.0, 3600.0)


func key() -> String:
	return "%s|%s|%s|%s|%s|%s|%s|%s|%s|%s" % [
		mass_kg, tract_m, mouth, sac, sac_litres, source, roughness, diet, individual, label
	]
