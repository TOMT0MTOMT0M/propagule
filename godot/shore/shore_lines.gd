extends RefCounted
## Les mots du guide sur la rive. `rank` : 1 conseil, 2 événement, 3 danger ; `times` : au plus.
## Touches selon le périphérique : {act}, {run}, {jump}, {crouch}.

const KEYS := {
	false: {"act": "E ou clic", "run": "Maj", "jump": "Espace", "crouch": "Ctrl"},
	true: {"act": "X", "run": "la gâchette droite", "jump": "A", "crouch": "la gâchette gauche"},
}

const LINES := {
	"welcome": {"rank": 2, "times": 1, "text": "La terre ferme. Trouve à manger et un gîte avant la nuit"},
	"resumed": {"rank": 2, "times": 1, "text": "Te revoilà au bord de l'eau"},
	"again": {"rank": 2, "text": "La rive de départ. Le soir n'est pas encore là"},
	"new_day": {"rank": 2, "text": "Un nouveau jour. Il fera plus froid cette nuit"},
	"eat": {"rank": 1, "times": 3, "text": "Une plante mûre : maintiens {act} pour manger"},
	"drink": {"rank": 1, "times": 3, "text": "L'eau est à portée : maintiens {act} pour boire"},
	"rest": {"rank": 1, "times": 3, "text": "Te voilà à l'abri. Maintiens {act} pour dormir"},
	"early": {"rank": 1, "times": 2, "text": "Le gîte est bon. Mange et bois encore avant la nuit"},
	"run": {"rank": 1, "times": 1, "text": "{run} pour courir, {jump} pour sauter. Courir s'entend de loin"},
	"crouch": {"rank": 1, "times": 1, "text": "{crouch} pour te faire petite : on t'entend à peine"},
	"den": {"rank": 1, "times": 2, "text": "Le soir vient. Le repère jaune montre un gîte, sur l'autre rive"},
	"current": {"rank": 1, "times": 2, "text": "Le courant t'emporte vers l'aval. Vise plus haut que l'autre rive"},
	"swim": {"rank": 1, "times": 2, "text": "Tu nages, et ton souffle s'use. Ne t'attarde pas"},
	"hungry": {"rank": 1, "times": 3, "text": "Ton ventre est vide. Baies, pousses et champignons se mangent"},
	"thirsty": {"rank": 1, "times": 3, "text": "Ta gorge est sèche. La rivière suffit"},
	"cold": {"rank": 2, "times": 3, "text": "Le froid te prend. Un gîte, vite"},
	"wet": {"rank": 1, "times": 2, "text": "Mouillée, tu perds ta chaleur deux fois plus vite"},
	"dusk": {"rank": 2, "text": "Le soleil descend. Il reste une minute avant le froid"},
	"night": {"rank": 2, "text": "La nuit est là"},
	"warned": {"rank": 3, "text": "Une chasseuse t'a trouvée. L'eau profonde ou un gîte l'arrête"},
	"charged": {"rank": 3, "text": "Elle charge ! {run} pour fuir, {jump} pour éviter la morsure"},
	"escaped": {"rank": 2, "text": "Elle renonce. Reprends ton souffle"},
	"bitten": {"rank": 3, "text": "Blessée. Une seconde morsure serait la dernière"},
	"sheltered": {"rank": 2, "times": 2, "text": "Un gîte. Rien de grand n'entre ici"},
	"resting": {"rank": 2, "times": 1, "text": "Tu dors. La nuit passe"},
}
