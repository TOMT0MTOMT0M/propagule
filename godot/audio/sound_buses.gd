extends RefCounted
## Crée les bus par code, sans toucher à `project.godot`, et porte la table des niveaux du mixage.
## Music, Ambience, Sfx, Ui, Voice et les bus d’`ambience_mix.gd` vont dans Game, puis Master, qui
## porte le limiteur (voix et vent de vol compris).
## La partition a son bus, `Score` (voir `music/conductor.gd`) ; `Music` reste pour l’ouverture.

const GAME := &"Game"
const MUSIC := &"Music"
const AMBIENCE := &"Ambience"
const SFX := &"Sfx"
const UI := &"Ui"
## Les voix des créatures, rangées là par le chef d'orchestre.
const VOICE := &"Voice"

# --- Table des niveaux (dB). Repères mesurés par `mix_proof.gd`, en LUFS intégrés. ---

## Niveau de chaque bus.
const LEVELS := {
	&"Game": 3.5,  # gain d'ensemble, devant le limiteur
	&"Music": 0.0,  # porte de l'ouverture, aucun son aujourd'hui
	&"Score": -1.0,  # partition : menu vers -24 LUFS
	&"Ambience": 0.0,  # eau de la cellule (le directeur y ajoute calme et danger)
	&"Sfx": 0.0,  # événements de la cellule et de la partie
	&"Ui": 0.0,  # interface
	&"Voice": -5.5,  # créatures : crête courte vers -10 dBFS à 5 m
	&"World": -3.5,  # rive : vent, pluie, pas, faune ; calme vers -26 LUFS
	&"WorldRiver": -3.5,  # rivière, comme le reste de la rive
	&"WorldBody": -7.0,  # plongée et sous l'eau, déjà assez présents
	&"OpeningAir": 0.0,  # ouverture, l'air
	&"OpeningWater": 0.0,  # ouverture, l'eau
}
## Correction par scène de la partition (les autres : 0).
const SCENE_TRIM_DB := {
	&"day": 3.5,  # le jour vers -24 LUFS
	&"globe": 0.0,  # seul et clairsemé : vers -27 LUFS
}
const NOTE_DB := 2.0  # ajouté à chaque note de la partition
const SIGNATURE_DB := -9.0  # signatures (division, organite, gisement)
const PAUSE_DB := -8.0  # musique en pause et dans les options
const MUSIC_DUCK_DB := -5.0  # musique sous un cri et en danger
const VOICE_DUCK_DB := -2.5  # ambiance sous un cri
const DUCK_ATTACK_S := 0.2
const DUCK_RELEASE_S := 1.5
const DANGER_DUCK := 7.0  # événements de la cellule qui reculent devant le danger
const AMBIENCE_DANGER_DB := -4.0  # eau de la cellule au danger maximal
const WATER_LOOP_DB := -17.5  # boucle d'eau de la cellule
const SWELL_LOOP_DB := -19.0  # houle de la cellule
const CEILING_DB := -1.0  # crête finale
## Coupe l’infra-grave de la cellule (eau, chocs) sans toucher au grave audible.
const SUB_CUT_HZ := 32.0

## Effacement de l'ambiance en cours (0 à VOICE_DUCK_DB), posé par le chef d'orchestre.
static var voice_duck_db := 0.0
## Filtre piloté par le directeur.
static var ambience_filter: AudioEffectLowPassFilter


static func ensure() -> void:
	if AudioServer.get_bus_index(GAME) != -1:
		return
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = CEILING_DB
	limiter.release = 0.2
	AudioServer.add_bus_effect(0, limiter)
	_add(GAME, &"Master", [])
	ambience_filter = _low_pass(2500.0)
	# Eau peu profonde : des réflexions courtes et inégales, pas une grande salle lisse.
	_add(MUSIC, GAME, [])
	_add(
		AMBIENCE,
		GAME,
		[ambience_filter, _echoes(41.0, 113.0, -15.0), _reverb(0.4, 0.75, 0.08), _sub_cut()]
	)
	_add(SFX, GAME, [_echoes(29.0, 67.0, -17.0), _reverb(0.3, 0.7, 0.07), _sub_cut()])
	_add(UI, GAME, [])
	_add(VOICE, GAME, [])


static func set_gain(bus: StringName, db: float) -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus), db)


static func _add(bus: StringName, target: StringName, effects: Array) -> void:
	var index := AudioServer.bus_count
	AudioServer.add_bus(index)
	AudioServer.set_bus_name(index, bus)
	AudioServer.set_bus_send(index, target)
	AudioServer.set_bus_volume_db(index, LEVELS.get(bus, 0.0))
	for effect: AudioEffect in effects:
		AudioServer.add_bus_effect(index, effect)


static func _low_pass(cutoff: float) -> AudioEffectLowPassFilter:
	var filter := AudioEffectLowPassFilter.new()
	filter.cutoff_hz = cutoff
	filter.resonance = 0.4
	return filter


static func _sub_cut() -> AudioEffectHighPassFilter:
	var filter := AudioEffectHighPassFilter.new()
	filter.cutoff_hz = SUB_CUT_HZ
	filter.resonance = 0.5
	filter.db = AudioEffectFilter.FILTER_6DB
	return filter


static func _reverb(room: float, damping: float, wet: float) -> AudioEffectReverb:
	var reverb := AudioEffectReverb.new()
	reverb.room_size = room
	reverb.damping = damping
	reverb.wet = wet
	reverb.dry = 0.85
	reverb.hipass = 0.12
	return reverb


static func _echoes(first_ms: float, second_ms: float, db: float) -> AudioEffectDelay:
	var delay := AudioEffectDelay.new()
	delay.tap1_delay_ms = first_ms
	delay.tap1_level_db = db
	delay.tap1_pan = -0.55
	delay.tap2_delay_ms = second_ms
	delay.tap2_level_db = db - 5.0
	delay.tap2_pan = 0.45
	delay.feedback_active = false
	return delay
