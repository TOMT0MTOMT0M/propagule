extends RefCounted
## Corps d'essai : les grandeurs portent les noms de `Capabilities` (creature_core) et sortent
## des mêmes formules (capabilities.rs, tuning.rs), en flottants. Aucune case « sait voler » :
## le mode de vol se lit sur les puissances.

const GRAVITY := 9.81
const AIR_DENSITY := 1.2
const LIFT_MAX := 1.5
const OSWALD := 0.8
const FLIGHT_CRUISE := 1.45
const FLAP_EFFICIENCY := 0.7
const FLIGHT_BONUS := 1.2
const BREATH_SECONDS := 8.0

var label := ""
var note := ""
# Entrées : ce que la recette donnera.
var mass_kg := 1.0
var wing_area_m2 := 0.0
var span_m := 0.0
var base_drag := 0.03
var flight_muscle_kg := 0.0
var all_muscle_kg := 0.3
var swim_muscle_kg := 0.1
var swim_mode := "paddle"
var swim_efficiency := 0.33
var swim_drag := 0.02
var density_kg_m3 := 900.0
var run_speed := 4.0
var jump_speed := 3.0
var length_m := 0.4
# Dérivées.
var wing_loading := 0.0
var aspect := 1.0
var min_speed := 0.0
var cruise_speed := 0.0
var glide_ratio := 0.0
var sink_speed := 0.0
var cruise_power_w := 0.0
var hover_power_w := 0.0
var sustained_power_w := 0.0
var peak_power_w := 0.0
var breath_j := 0.0
var surface_speed := 0.0
var dive_speed := 0.0
var swim_power_w := 0.0
var breath_hold_s := 45.0


func weight() -> float:
	return mass_kg * GRAVITY


func derive() -> void:
	var per_kg := 100.0 * pow(mass_kg, -0.17)
	sustained_power_w = flight_muscle_kg * per_kg * FLIGHT_BONUS
	peak_power_w = sustained_power_w * 2.5
	breath_j = all_muscle_kg * per_kg * 2.5 * BREATH_SECONDS
	swim_power_w = swim_muscle_kg * per_kg
	breath_hold_s = 45.0 * pow(mass_kg, 0.25)
	var wetted := 0.1 * pow(mass_kg, 2.0 / 3.0) + wing_area_m2 * 0.5
	dive_speed = pow(2.0 * swim_efficiency * swim_power_w / (1000.0 * wetted * swim_drag), 1.0 / 3.0)
	surface_speed = pow(2.0 * swim_efficiency * swim_power_w / (1000.0 * wetted * 0.05), 1.0 / 3.0)
	if wing_area_m2 <= 0.0 or span_m <= 0.0:
		return
	wing_loading = weight() / wing_area_m2
	aspect = span_m * span_m / wing_area_m2
	min_speed = sqrt(2.0 * wing_loading / (AIR_DENSITY * LIFT_MAX))
	cruise_speed = min_speed * FLIGHT_CRUISE
	var slender := PI * OSWALD * aspect
	glide_ratio = 0.5 * sqrt(slender / base_drag)
	var lift := LIFT_MAX / (FLIGHT_CRUISE * FLIGHT_CRUISE)
	sink_speed = cruise_speed * (base_drag + lift * lift / slender) / lift
	cruise_power_w = weight() * sink_speed / FLAP_EFFICIENCY
	var disc := PI * span_m * span_m / 4.0
	hover_power_w = sqrt(pow(weight(), 3.0) / (2.0 * AIR_DENSITY * disc)) / FLAP_EFFICIENCY


func flight_mode() -> String:
	if wing_area_m2 <= 0.0 or wing_loading > 200.0:
		return "aucun"
	if sustained_power_w >= hover_power_w:
		return "stationnaire"
	if sustained_power_w >= cruise_power_w:
		return "battu"
	if peak_power_w >= cruise_power_w * 1.5:
		return "par à-coups"
	return "plané"


static func presets() -> Array:
	var script: GDScript = load("res://flight/body.gd")
	var list := []
	for data: Dictionary in [
		{
			"label": "Vif-argent", "note": "petit, battements rapides",
			"mass_kg": 0.16, "wing_area_m2": 0.026, "span_m": 0.5, "base_drag": 0.035,
			"flight_muscle_kg": 0.036, "all_muscle_kg": 0.07, "swim_muscle_kg": 0.036,
			"swim_mode": "wings", "swim_efficiency": 0.7, "swim_drag": 0.015,
			"density_kg_m3": 880.0, "run_speed": 4.0, "jump_speed": 3.4, "length_m": 0.28,
		},
		{
			"label": "Grand-voilier", "note": "lourd au départ, roi du plané",
			"mass_kg": 9.0, "wing_area_m2": 0.78, "span_m": 3.3, "base_drag": 0.026,
			"flight_muscle_kg": 1.35, "all_muscle_kg": 3.2, "swim_muscle_kg": 0.8,
			"swim_mode": "paddle", "swim_efficiency": 0.33, "swim_drag": 0.02,
			"density_kg_m3": 860.0, "run_speed": 7.0, "jump_speed": 3.2, "length_m": 1.15,
		},
		{
			"label": "Voile-lanterne", "note": "membrane de l'an 6200",
			"mass_kg": 2.6, "wing_area_m2": 0.46, "span_m": 2.1, "base_drag": 0.045,
			"flight_muscle_kg": 0.42, "all_muscle_kg": 1.0, "swim_muscle_kg": 0.6,
			"swim_mode": "ray", "swim_efficiency": 0.7, "swim_drag": 0.015,
			"density_kg_m3": 990.0, "run_speed": 4.5, "jump_speed": 3.6, "length_m": 0.9,
		},
		{
			"label": "Fuseau des lacs", "note": "nageur : queue en lame",
			"mass_kg": 7.0, "flight_muscle_kg": 0.0, "all_muscle_kg": 3.0, "swim_muscle_kg": 2.6,
			"swim_mode": "tail", "swim_efficiency": 0.8, "swim_drag": 0.012,
			"density_kg_m3": 1005.0, "run_speed": 2.5, "jump_speed": 1.8, "length_m": 1.3,
		},
	]:
		var body: RefCounted = script.new()
		for key: String in data:
			body.set(key, data[key])
		body.derive()
		list.append(body)
	return list
