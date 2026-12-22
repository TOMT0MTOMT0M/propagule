extends RefCounted
## Niveaux de la musique, les mêmes en jeu et dans les démos. Les volumes sont dans la table de
## `sound_buses.gd`.

const Buses := preload("res://audio/sound_buses.gd")

const MASTER_DB := Buses.NOTE_DB
const SIGNATURE_DB := Buses.SIGNATURE_DB
## Vitesse d'extinction de ce qui sonne quand le danger arrive.
const CUT_DB_PER_S := 30.0
## Entrée en fondu de la toute première phrase.
const FADE_FROM_DB := -14.0
const FADE_IN_DB_PER_S := 7.0
