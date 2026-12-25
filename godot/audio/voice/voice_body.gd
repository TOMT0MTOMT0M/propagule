extends RefCounted
## Anatomie sonore d'une créature, déduite du corps par `from_body(mesures, graine_espèce,
## graine_individu)`. Clés des mesures, toutes facultatives (défaut entre parenthèses) :
##   mass_kg (10)        masse du moteur ; donne la hauteur.
##   neck_m, head_m      longueurs du cou et de la tête ; conduit = cou + 0,8 tête
##                       (sinon tract_m, sinon déduit de la masse).
##   mouth_m             longueur de la fente de la bouche, rapportée à head_m ;
##                       ou mouth_open (0 à 1). Sinon préréglage, sinon 0,7.
##   diet                "herbivore", "mele_tout"/"omnivore", "carnivore", ou 0 à 1 (0,3).
##   plan                "biped", "quadruped", "hexapod", "octopod", "flyer", "swimmer" ;
##                       à défaut legs (int) et wings (bool). Donne le type de source.
##   source              impose la source : "folds", "syrinx", "stridulation", "clicks".
##   sac_litres (0)      sac résonant.
##   genre               genre de chasseur (`hunter_trait`).
##   is_young (false)    le corps mesuré est déjà un petit.
##   preset              ancien `look["voice"]`, lu seulement pour ce qui manque.
## Aucun tirage global : l'identité sort de RandomNumberGenerator à graine explicite.

enum Source { FOLDS, SYRINX, STRIDULATION, CLICKS }

const SOUND_SPEED := 350.0

const PROPS: Array[String] = [
	"label",
	"mass_kg",
	"tract_m",
	"mouth",
	"sac",
	"sac_litres",
	"source",
	"roughness",
	"diet",
	"individual",
	"tune",
	"timbre_seed",
	"individual_seed",
	"formant_scale",
	"second_ratio",
	"oblique",
	"tempo",
	"accent",
	"call_notes",
	"genre",
	"young",
	"hunger",
	"cold",
	"fear",
	"fatigue",
]

const DIETS := {"herbivore": 0.1, "omnivore": 0.5, "mele_tout": 0.5, "carnivore": 0.9}
const SOURCES := {
	"folds": Source.FOLDS,
	"syrinx": Source.SYRINX,
	"stridulation": Source.STRIDULATION,
	"clicks": Source.CLICKS,
}

## Signature audible par genre de chasseur, posée sur le corps tiré. Les trois premiers sont
## écrits dans `shore/beasts.rs` ; les trois autres sont annoncés par la spec 012.
## `score` : le rythme du cri, une ligne par syllabe [début s, durée s, force, hauteur de départ,
## hauteur d'arrivée, attaque (0 arche, 1 coup sec, 2 montée, 3 tenue)].
## `formants` : déplacement du conduit ; `band` : [passe-haut, passe-bas] en Hz pour 40 kg
## (0 : rien) ; `source` : remplace celle du corps pour le cri seulement, la hauteur restant donnée
## par la masse ; `prelude` : silence de voix (s) que remplit la couche du genre.
const HUNTER_TRAITS := {
	&"runner":
	{
		"name": "roulement de clics qui accélère",
		"layer": &"roll",
		"source": Source.CLICKS,
		"formants": 1.25,
		"band": [1500.0, 0.0],
		"score":
		[
			[0.0, 0.035, 1.0, 1.5, 1.5, 1],
			[0.3, 0.035, 0.95, 1.55, 1.55, 1],
			[0.56, 0.035, 0.9, 1.6, 1.6, 1],
			[0.77, 0.035, 0.85, 1.7, 1.7, 1],
			[0.94, 0.035, 0.75, 1.75, 1.75, 1],
			[1.07, 0.035, 0.7, 1.85, 1.85, 1],
			[1.17, 0.035, 0.65, 1.9, 1.9, 1],
			[1.25, 0.035, 0.6, 2.0, 2.0, 1],
			[1.32, 0.035, 0.55, 2.0, 2.0, 1],
			[1.39, 0.2, 0.6, 2.2, 2.4, 1],
		],
	},
	&"ambush":
	{
		"name": "râle grave pulsé",
		"layer": &"growl",
		"pitch": 0.47,
		"rough": 0.25,
		"open": 0.6,
		"am_hz": 8.5,
		"am_depth": 0.92,
		"formants": 0.75,
		"band": [0.0, 650.0],
		"score": [[0.0, 2.7, 1.0, 0.92, 1.08, 2]],
	},
	&"sky":
	{
		"name": "sifflement montant",
		"layer": &"whistle",
		"prelude": 1.35,
		"source": Source.SYRINX,
		"formants": 1.2,
		"band": [1000.0, 3900.0],
		"score": [[0.0, 0.2, 0.9, 1.6, 0.9, 1]],
	},
	&"fan":
	{
		"name": "double voix",
		"layer": &"twin",
		"centre": 1.05,
		"source": Source.SYRINX,
		"formants": 0.9,
		"band": [420.0, 2300.0],
		"score":
		[
			[0.0, 0.13, 0.9, 1.0, 1.05, 0],
			[0.21, 0.13, 0.9, 1.15, 1.2, 0],
			[1.05, 0.9, 1.0, 1.35, 0.8, 0],
		],
	},
	&"raider":
	{
		"name": "hoquet à deux hauteurs",
		"layer": &"hoot",
		"source": Source.STRIDULATION,
		"band": [260.0, 0.0],
		"score":
		[
			[0.0, 0.15, 1.0, 0.8, 0.8, 3],
			[0.19, 0.25, 0.9, 1.75, 1.75, 3],
			[0.62, 0.15, 1.0, 0.8, 0.8, 3],
			[0.81, 0.25, 0.9, 1.75, 1.75, 3],
			[1.5, 0.17, 1.0, 0.8, 0.8, 3],
			[1.71, 0.34, 0.9, 1.75, 1.75, 3],
		],
	},
	&"rival":
	{
		"name": "trois coups de gorge",
		"layer": &"knocks",
		"prelude": 1.45,
		"formants": 0.78,
		"band": [130.0, 1300.0],
		"score": [[0.0, 0.64, 0.95, 0.85, 0.62, 0]],
	},
}
const GENRE_ALIASES := {
	&"coureuse": &"runner",
	&"affut": &"ambush",
	&"aplomb": &"sky",
	&"eventail": &"fan",
	&"pilleuse": &"raider",
	&"rivale": &"rival",
}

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
## Préréglages seulement ; reste à 0 pour un corps mesuré.
var individual := 1
## Traits d'espèce et d'individu.
var tune := 1.0
var timbre_seed := 0
var individual_seed := 0
var formant_scale := 1.0
var second_ratio := 0.0
var oblique := 0.0
var tempo := 1.0
var accent := PackedFloat32Array()
var call_notes := 0
## Registre des appels de troupeau (`herd_voices.gd`) : fondamentale la plus haute (Hz) et porteuse
## la plus haute d'une râpe. 0 : rien. Hors de `PROPS`, pour ne changer aucune voix existante.
var ceiling_hz := 0.0
var carrier_top := 0.0
## Forme d'un appel de troupeau : {notes, voice} (voir `Gestures.figured`). Vide : rien.
var figure := {}
var genre := &""
var young := false
## État du moment, 0 à 1.
var hunger := 0.0
var cold := 0.0
var fear := 0.0
var fatigue := 0.0


static func _blank() -> RefCounted:
	return load("res://audio/voice/voice_body.gd").new()


static func make(values: Dictionary) -> RefCounted:
	var body := _blank()
	for key: String in values:
		body.set(key, values[key])
	return body


## Fabrique la voix d'un individu : `species_seed` fixe l'espèce, `own_seed` l'écart individuel.
static func from_body(measures: Dictionary, species_seed: int, own_seed: int = 0) -> RefCounted:
	var body := _blank()
	body._read(measures)
	body._draw(species_seed, own_seed)
	return body


static func hunter_trait(wanted: StringName) -> Dictionary:
	var known: StringName = GENRE_ALIASES.get(wanted, wanted)
	return HUNTER_TRAITS.get(known, {})


func _read(measures: Dictionary) -> void:
	var preset: Dictionary = measures.get("preset", {})
	label = "body"
	individual = 0
	mass_kg = maxf(float(measures.get("mass_kg", 10.0)), 0.005)
	young = bool(measures.get("is_young", false))
	genre = StringName(measures.get("genre", &""))
	var head_m := float(measures.get("head_m", 0.0))
	if head_m > 0.0 or measures.has("neck_m"):
		tract_m = float(measures.get("neck_m", 0.0)) + 0.8 * head_m
	else:
		tract_m = float(measures.get("tract_m", 0.0))
	var eats: Variant = measures.get("diet", preset.get("diet", 0.3))
	if eats is String or eats is StringName:
		diet = DIETS.get(String(eats), 0.3)
	else:
		diet = clampf(float(eats), 0.0, 1.0)
	if measures.has("mouth_open"):
		mouth = clampf(float(measures["mouth_open"]), 0.2, 1.0)
	elif measures.has("mouth_m") and head_m > 0.0:
		mouth = clampf(0.35 + 0.7 * float(measures["mouth_m"]) / head_m, 0.3, 1.0)
	else:
		mouth = float(preset.get("mouth", 0.7))
	if measures.has("diet") or not preset.has("roughness"):
		roughness = 0.1 + 0.22 * diet
	else:
		roughness = float(preset["roughness"])
	sac_litres = float(measures.get("sac_litres", preset.get("sac_litres", 0.0)))
	sac = sac_litres > 0.0
	source = _source_of(measures, preset)


func _source_of(measures: Dictionary, preset: Dictionary) -> int:
	if measures.has("source"):
		var forced: Variant = measures["source"]
		return SOURCES.get(String(forced), Source.FOLDS) if forced is String else int(forced)
	if not (measures.has("plan") or measures.has("legs") or measures.has("wings")):
		return int(preset.get("source", Source.FOLDS))
	var plan := String(measures.get("plan", ""))
	var legs := int(measures.get("legs", -1))
	if plan == "swimmer" or legs == 0:
		return Source.CLICKS
	if plan == "flyer" or bool(measures.get("wings", false)):
		return Source.SYRINX
	# Beaucoup de pattes et un petit corps : une râpe plutôt qu'une gorge.
	if plan == "octopod" or legs >= 8 or ((plan == "hexapod" or legs == 6) and mass_kg < 15.0):
		return Source.STRIDULATION
	return Source.FOLDS


func _draw(species_seed: int, own_seed: int) -> void:
	var species := RandomNumberGenerator.new()
	species.seed = hash("voice species %d" % species_seed)
	var own := RandomNumberGenerator.new()
	own.seed = hash("voice individual %d %d" % [species_seed, own_seed])
	timbre_seed = 1 + (hash("voice timbre %d" % species_seed) & 0x7fffffff)
	individual_seed = own_seed
	tune = pow(2.0, species.randf_range(-0.22, 0.22))
	formant_scale = species.randf_range(0.91, 1.1)
	roughness = clampf(roughness + species.randf_range(-0.07, 0.09), 0.02, 0.8)
	second_ratio = species.randf_range(1.19, 1.53)
	oblique = species.randf_range(-1.0, 1.0)
	tempo = species.randf_range(0.82, 1.22)
	call_notes = species.randi_range(1, 2)
	accent = PackedFloat32Array()
	for i in 6:
		accent.append(species.randf_range(0.87, 1.15))
	tune *= pow(2.0, own.randf_range(-0.07, 0.07))
	formant_scale *= own.randf_range(0.97, 1.03)
	roughness = clampf(roughness + own.randf_range(-0.03, 0.03), 0.02, 0.8)
	tempo *= own.randf_range(0.94, 1.06)


func copy() -> RefCounted:
	var other: RefCounted = get_script().new()
	for prop in PROPS:
		other.set(prop, get(prop))
	return other


## Un petit de la même espèce : 5 à 10 % de la masse, sans sac ni trait de chasseur.
func young_one(rng: RandomNumberGenerator) -> RefCounted:
	var small := copy()
	if not young:
		var ratio := rng.randf_range(0.05, 0.1)
		small.mass_kg = mass_kg * ratio
		small.tract_m = tract_length() * pow(ratio, 0.33)
		small.young = true
	small.sac = false
	small.roughness = roughness * 0.4
	small.diet = diet * 0.4
	small.tune = tune * rng.randf_range(0.92, 1.1)
	small.formant_scale = formant_scale * rng.randf_range(0.96, 1.04)
	small.genre = &""
	return small


## Parameters that fully define the voice, for determinism checks.
func params() -> Dictionary:
	var out := {}
	for prop in PROPS:
		out[prop] = get(prop)
	return out


func tract_length() -> float:
	if tract_m > 0.0:
		return tract_m
	return 0.17 * pow(mass_kg / 70.0, 0.33)


## Fondamentale de repos (Hz) : f = k * M^-0,4 (Fletcher 2004), calée sur 150 Hz à 70 kg.
func base_pitch() -> float:
	var hz := 820.0 * pow(mass_kg, -0.4)
	if source == Source.SYRINX:
		hz *= 1.7
	hz *= lerpf(1.08, 0.88, diet) * tune
	return clampf(hz, 22.0, 3600.0)


func key() -> String:
	return str(params().values())
