extends RefCounted
## Les mots du guide sur la rive. `rank` : 1 conseil, 2 événement, 3 danger ; `times` : au plus.
## {act}, {run}, {jump}, {crouch}, {bite} : la touche ou le bouton réellement assignés
## (`ui/bindings.gd`), clavier ou manette selon le dernier périphérique utilisé.

const Bindings := preload("res://ui/bindings.gd")
const ACTIONS := {
	"act": "creature_act",
	"run": "creature_run",
	"jump": "creature_jump",
	"crouch": "creature_crouch",
	"bite": "creature_bite",
}
## Les noms écrits d'avance par l'affichage (`shore_hud.gd`) et l'action qu'ils désignent.
const CAPS := {
	"E": "creature_act",
	"Maj": "creature_run",
	"Espace": "creature_jump",
	"Ctrl": "creature_crouch",
	"F": "creature_bite",
}
## En toutes lettres dans une phrase.
const SPOKEN := {"LT": "la gâchette gauche", "RT": "la gâchette droite"}

const LINES := {
	"welcome":
	{"rank": 2, "times": 1, "text": "La terre ferme. Trouve à manger et un gîte avant la nuit."},
	"resumed": {"rank": 2, "times": 1, "text": "Te revoilà au bord de l'eau."},
	"again": {"rank": 2, "text": "La rive de départ. Le soir n'est pas encore là."},
	"new_day": {"rank": 2, "text": "Un nouveau jour. Il fera plus froid cette nuit."},
	"eat": {"rank": 1, "times": 3, "text": "Une plante mûre : maintiens {act} pour manger."},
	"drink": {"rank": 1, "times": 3, "text": "L'eau est à portée : maintiens {act} pour boire."},
	"dig": {"rank": 1, "times": 3, "text": "Une motte soulevée : maintiens {act} pour déterrer."},
	"dug": {"rank": 2, "times": 3, "text": "Un gros tubercule : de quoi manger, et un peu boire."},
	"rest": {"rank": 1, "times": 3, "text": "Te voilà à l'abri. Maintiens {act} pour dormir."},
	"early":
	{"rank": 1, "times": 2, "text": "Le gîte est bon. Mange et bois encore avant la nuit."},
	"run":
	{
		"rank": 1,
		"times": 1,
		"text": "{run} pour courir, {jump} pour sauter. Courir s'entend de loin."
	},
	"crouch":
	{"rank": 1, "times": 1, "text": "{crouch} pour te faire petite : on t'entend à peine."},
	"den":
	{
		"rank": 1,
		"times": 2,
		"text": "Le soir vient. Le repère jaune montre un gîte, sur l'autre rive."
	},
	"current":
	{
		"rank": 1,
		"times": 2,
		"text": "Le courant t'emporte vers l'aval. Vise plus haut que l'autre rive."
	},
	"swim": {"rank": 1, "times": 2, "text": "Nager use le souffle. Immobile, tu le reprends."},
	"hungry":
	{
		"rank": 1,
		"times": 3,
		"text": "Ton ventre est vide. Baies, pousses et champignons se mangent."
	},
	"thirsty": {"rank": 1, "times": 3, "text": "Ta gorge est sèche. La rivière suffit."},
	"cold": {"rank": 2, "times": 3, "text": "Le froid te prend. Un gîte, vite."},
	"drown": {"rank": 3, "text": "À bout de souffle. Fais la planche, puis gagne la berge."},
	"wet": {"rank": 1, "times": 2, "text": "Mouillée, tu perds ta chaleur deux fois plus vite."},
	"dusk": {"rank": 2, "text": "Le soleil descend. Il reste une minute avant le froid."},
	"night": {"rank": 2, "text": "La nuit est là."},
	"warned": {"rank": 3, "text": "Une chasseuse t'a trouvée. L'eau profonde ou un gîte l'arrête."},
	"warned_ambush": {"rank": 3, "text": "Quelque chose est tapi au bord. Écarte-toi."},
	"warned_sky":
	{"rank": 3, "text": "Une ombre tombe sur toi. Un couvert ou un écart la trompent."},
	"charged": {"rank": 3, "text": "Elle charge ! {run} pour fuir, {jump} pour éviter la morsure."},
	"escaped": {"rank": 2, "text": "Elle renonce. Reprends ton souffle."},
	"bitten": {"rank": 3, "text": "Blessée. Une seconde morsure serait la dernière."},
	"spared": {"rank": 3, "text": "Pour cette fois, tu te relèves."},
	"fell":
	{"rank": 3, "text": "Mauvaise chute. Une plaie ralentit, et ce corps n'en supporte pas deux."},
	"scorched": {"rank": 3, "text": "Tu brûles. L'ombre d'un arbre ou l'eau te rafraîchit."},
	"stale": {"rank": 2, "text": "Cette eau a mauvais goût."},
	"sickened":
	{"rank": 3, "text": "Tu tombes malade. Des pousses ou du repos au gîte te soigneront."},
	"cured": {"rank": 2, "text": "Guérie. Tes petits y résisteront mieux."},
	"washed": {"rank": 2, "text": "L'eau vive a lavé ta plaie."},
	"unwashed": {"rank": 1, "times": 2, "text": "Ta plaie est sale. Lave-la dans la rivière."},
	"sick": {"rank": 1, "times": 2, "text": "Malade : mange deux pousses, ou dors au gîte."},
	"sheltered": {"rank": 2, "times": 2, "text": "Un gîte. Rien de grand n'entre ici."},
	"resting": {"rank": 2, "times": 1, "text": "Tu dors. La nuit passe."},
	"wings":
	{
		"rank": 2,
		"times": 2,
		"text": "Tes voiles portent. Prends ton élan avec {run}, puis saute avec {jump}."
	},
	"flap": {"rank": 2, "times": 3, "text": "Maintiens {jump} pour battre des ailes et monter."},
	"glide": {"rank": 2, "times": 2, "text": "Relâche {jump} pour planer : le souffle revient."},
	"stoop": {"rank": 2, "times": 2, "text": "En l'air, {crouch} pour piquer."},
	"spent": {"rank": 2, "times": 3, "text": "Souffle court. Plane, ou pose-toi."},
	"foul": {"rank": 2, "times": 2, "text": "La pluie alourdit tes voiles : voler essouffle vite."},
	"dive": {"rank": 2, "times": 2, "text": "{crouch} pour plonger."},
	"under": {"rank": 2, "times": 3, "text": "{jump} pour remonter. Ton air est compté."},
	"sail":
	{
		"rank": 2,
		"times": 3,
		"text": "Cours avec {run}, saute avec {jump}, puis garde {jump} pour planer."
	},
	"meal_carrion":
	{"rank": 2, "text": "Ce corps ne mange que des plantes. La charogne, c'est pour un omnivore."},
	"meal_eggs":
	{"rank": 2, "text": "Ce corps ne mange que des plantes. Les œufs, c'est pour un omnivore."},
	"meal_bare":
	{"rank": 2, "text": "Plus rien sur cette plante aujourd'hui. Cherches-en une autre."},
	"meal_far": {"rank": 2, "text": "Trop loin : approche ta bouche."},
	"meal_footing": {"rank": 2, "text": "Pose-toi sur la terre ferme pour manger."},
	"meal_spent": {"rank": 2, "text": "Il ne reste rien de cette carcasse."},
	"meal_big": {"rank": 2, "text": "Grande bouche : tu vides une plante en deux bouchées."},
	"meal_small": {"rank": 2, "text": "Petite bouche : quatre bouchées par plante."},
	"meal_grazer":
	{"rank": 2, "text": "Brouteur : les plantes te nourrissent mieux, mais elles seules."},
	"meal_omnivore":
	{"rank": 2, "text": "Omnivore : les plantes nourrissent moins, la charogne se mange aussi."},
}


static func text(id: String, pad: bool) -> String:
	var names := {}
	for short: String in ACTIONS:
		var action: String = ACTIONS[short]
		if pad:
			var button := Bindings.pad_name(action)
			names[short] = SPOKEN.get(button, button)
		else:
			names[short] = Bindings.key_name(action)
	if not pad and _clicks("creature_act"):
		names["act"] += " ou clic"
	var words: String = LINES[id]["text"].format(names)
	return words.left(1).to_upper() + words.substr(1)


static func _clicks(action: String) -> bool:
	for event in InputMap.action_get_events(action):
		if event is InputEventMouseButton:
			return true
	return false
