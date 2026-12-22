extends RefCounted
## Tous les mots du guide, à un seul endroit pour les réécrire et les traduire (`tr`).
##
## `rank` : 0 ambiance, 1 conseil, 2 événement, 3 naissance, 4 choix d'ébauche, 5 danger, 6 mort.
## `texts` : commentaire, qui reste et varie. `tips` : conseil, dit tant que le geste `learned`
## n'a pas été fait trois fois, de plus en plus espacé ; ensuite viennent les `texts`, s'il y en a.
## `while` : fait qui doit rester vrai, sinon la ligne est retirée sur le champ. `state` : la ligne
## se propose tant que ce fait dure. `waits` : elle patiente tant que ce fait dure.
## `gap` : secondes avant de redire ; `times` : au plus.
##
## Touches, selon le périphérique : {burst}, {divide}, {choose}.

const AMBIENT := 0
const HINT := 1
const EVENT := 2
const BIRTH := 3
const DRAFT := 4
const DANGER := 5
const DEATH := 6

const KEYS := {
	false: {"burst": "Espace", "divide": "la touche F", "choose": "1, 2 ou 3"},
	true: {"burst": "A ou RT", "divide": "le bouton Y", "choose": "la croix directionnelle"},
}

const LINES := {
	"welcome":
	{
		"rank": BIRTH,
		"while": "protected",
		"waits": true,
		"texts":
		[
			"Mange, grandis, évite plus large que toi",
			"Commence petit. Mange ce qui passe, évite les grandes",
			"Te voilà née. Nourris-toi tant que le répit dure",
		]
	},
	"welcome_site":
	{
		"rank": BIRTH,
		"while": "protected",
		"waits": true,
		"texts":
		[
			"{site}.  Mange, grandis, évite plus large que toi",
			"{site}.  Ton eau commence ici. Nourris-toi",
			"{site}.  Personne ne te voit encore. Mange",
		]
	},
	"reborn":
	{
		"rank": BIRTH,
		"while": "protected",
		"waits": true,
		"gap": 0.0,
		"texts":
		[
			"Te revoilà, dans une eau calme. Prends des forces",
			"Nouveau départ. Le répit te couvre un instant",
			"Tu repars au calme. Mange avant de t'éloigner",
		]
	},
	"born_sister":
	{
		"rank": BIRTH,
		"while": "protected",
		"waits": true,
		"gap": 0.0,
		"texts":
		[
			"Tu continues dans le corps d'une sœur",
			"Ta sœur prend le relais. Prends des forces",
			"La même lignée, un autre corps. Repars",
		]
	},
	"shield_over":
	{
		"rank": HINT,
		"gap": 60.0,
		"texts":
		["Fin du répit. Ouvre l'œil", "Le répit est passé", "Désormais, les grandes te voient"]
	},
	"food_0":
	{
		"rank": HINT,
		"times": 1,
		"texts":
		[
			"Des miettes. Peu à la fois, mais il y en a partout",
			"Une miette. Enchaîne-les",
			"Première miette. Les autres ne sont pas loin",
		]
	},
	"food_1":
	{
		"rank": HINT,
		"times": 1,
		"texts":
		[
			"Une fibre. Elle nourrit un peu plus qu'une miette",
			"Des fibres. De quoi tenir",
			"Cette fibre vaut le détour",
		]
	},
	"food_2":
	{
		"rank": HINT,
		"times": 1,
		"texts":
		[
			"Une goutte. Elle nourrit bien",
			"Les gouttes valent deux miettes",
			"Une goutte, bonne prise"
		]
	},
	"food_3":
	{
		"rank": EVENT,
		"times": 1,
		"texts":
		[
			"Une perle. Rien ne nourrit autant",
			"La perle est à toi. Elle vaut cinq miettes",
			"Belle prise. Les perles sont rares",
		]
	},
	"food_4":
	{
		"rank": EVENT,
		"gap": 45.0,
		"texts":
		[
			"Une proie avalée. Elle te portera loin",
			"Tu as mangé une plus petite que toi",
			"Prise entière. Rien ne nourrit plus vite",
			"Elle est en toi maintenant",
		]
	},
	"pearl_seen":
	{
		"rank": HINT,
		"state": true,
		"while": "pearl",
		"gap": 45.0,
		"texts":
		[
			"Une perle luit tout près. Va la chercher",
			"Il y a une perle en vue",
			"Regarde, une perle. Elle en vaut la peine",
		]
	},
	"prey":
	{
		"rank": HINT,
		"state": true,
		"while": "prey",
		"gap": 25.0,
		"learned": "prey",
		"tips":
		[
			"Plus petite que toi : touche-la pour la manger",
			"Celle-ci tient dans ta membrane. Rattrape-la",
			"Une proie. {burst} pour la rattraper",
		],
		"texts": ["Une proie passe", "Il y a de quoi chasser", "Celle-là ne peut rien contre toi"]
	},
	"rival_small":
	{
		"rank": HINT,
		"state": true,
		"while": "rival_small",
		"gap": 45.0,
		"texts":
		[
			"La lignée {name} est plus petite que toi",
			"{name} passe, à ta portée",
			"Une de la lignée {name}. Tu peux la prendre",
		]
	},
	"rival_big":
	{
		"rank": EVENT,
		"state": true,
		"while": "rival_big",
		"gap": 45.0,
		"texts":
		[
			"La lignée {name} est plus large que toi",
			"{name} rôde, plus grande que toi",
			"Une de la lignée {name}. Garde tes distances",
		]
	},
	"streak_rise":
	{
		"rank": AMBIENT,
		"while": "streak",
		"gap": 30.0,
		"texts": ["La série monte", "Bien. Continue sans traîner", "Une bouchée après l'autre"]
	},
	"streak":
	{
		"rank": HINT,
		"while": "appetite",
		"gap": 25.0,
		"texts":
		[
			"En appétit : tu digères plus vite",
			"L'appétit est là. Ne le laisse pas retomber",
			"Ta digestion s'accélère",
		]
	},
	"streak_long":
	{
		"rank": AMBIENT,
		"while": "appetite",
		"gap": 30.0,
		"texts": ["Belle série", "Tu ne laisses rien derrière toi", "L'eau se vide autour de toi"]
	},
	"gut_full":
	{
		"rank": HINT,
		"while": "gut_full",
		"gap": 30.0,
		"learned": "full",
		"texts":
		["Panse pleine : le surplus est perdu", "Digère un peu avant de reprendre", "Tu es pleine"]
	},
	"energy_low":
	{
		"rank": EVENT,
		"state": true,
		"while": "energy_low",
		"gap": 25.0,
		"texts":
		[
			"Énergie basse : mange, garde tes efforts",
			"Tu faiblis. Cherche de quoi manger",
			"Il te reste peu de force. Nourris-toi",
		]
	},
	"threat":
	{
		"rank": DANGER,
		"state": true,
		"while": "threat",
		"gap": 12.0,
		"learned": "burst",
		"tips":
		[
			"Plus large que toi, tout près. {burst} pour filer",
			"Elle approche. {burst} pour t'échapper",
			"Trop grande pour toi. {burst}, et pars",
		],
		"texts": ["Une grande, tout près", "Elle est sur toi. File", "Trop près. Change de cap"]
	},
	"threat_tired":
	{
		"rank": DANGER,
		"state": true,
		"while": "threat_tired",
		"gap": 14.0,
		"texts":
		[
			"Danger, et ton effort revient à peine. Éloigne-toi",
			"Pas d'effort pour l'instant. Contourne-la",
			"Elle approche. Nage droit à l'opposé",
		]
	},
	"touched":
	{
		"rank": DANGER,
		"while": "danger",
		"gap": 10.0,
		"texts": ["Elle t'a touchée. Pars", "Sa membrane t'a frôlée. Fuis", "Elle te tient presque"]
	},
	"grazed":
	{
		"rank": EVENT,
		"gap": 8.0,
		"texts":
		[
			"Frôlée de peu : un peu d'énergie rendue",
			"C'était juste. Tu reprends des forces",
			"Échappée de justesse",
		]
	},
	"burst_hint":
	{
		"rank": HINT,
		"state": true,
		"while": "burst_idle",
		"gap": 40.0,
		"learned": "burst",
		"tips":
		[
			"{burst} : un effort, pour fuir ou rattraper",
			"Ton effort est prêt. {burst} pour le sentir",
			"Essaie {burst}. Tu fileras un instant",
		]
	},
	"burst_rest":
	{
		"rank": AMBIENT,
		"while": "recharging",
		"gap": 45.0,
		"texts": ["Effort épuisé : il revient vite", "Souffle un instant", "L'effort se recharge"]
	},
	"burst_ready":
	{
		"rank": AMBIENT,
		"while": "ready",
		"gap": 45.0,
		"texts": ["Ton effort est revenu", "Tu peux forcer à nouveau", "Le souffle est là"]
	},
	"tier_near":
	{
		"rank": HINT,
		"state": true,
		"while": "tier_near",
		"gap": 40.0,
		"texts":
		[
			"Encore quelques bouchées, et tu changes de taille",
			"Tu y es presque",
			"Ton corps se tend. Encore un peu",
		]
	},
	"tier_up":
	{
		"rank": EVENT,
		"texts": ["Tu as grandi. Le monde rapetisse", "Te voilà plus large", "Une taille de plus"]
	},
	"ripe":
	{
		"rank": HINT,
		"state": true,
		"while": "ripe",
		"gap": 20.0,
		"learned": "divide",
		"tips":
		[
			"Tu peux te diviser : {divide}, et ce palier est à l'abri",
			"Prête à transmettre. Presse {divide}",
			"Divise-toi avec {divide}, ou mange encore pour un choix de plus",
		],
		"texts":
		[
			"Prête à te diviser",
			"Ce palier n'est pas encore à l'abri",
			"Transmettre, ou pousser plus loin"
		]
	},
	"surplus":
	{
		"rank": EVENT,
		"state": true,
		"while": "surplus",
		"gap": 25.0,
		"learned": "divide",
		"tips":
		[
			"Le surcroît est là : trois ébauches. Presse {divide}",
			"Tu as poussé assez. Presse {divide} pour trois choix",
			"Trois ébauches t'attendent. Presse {divide}",
		],
		"texts":
		[
			"Trois ébauches au bout de la division",
			"Le surcroît est là",
			"Plus rien à gagner à attendre"
		]
	},
	"divided":
	{
		"rank": EVENT,
		"texts":
		[
			"Progrès à l'abri. Une sœur part vivre sa vie",
			"Tu t'es divisée. Ce palier reste à ta lignée",
			"Deux corps, une lignée. Le palier est gardé",
		]
	},
	"drafts":
	{
		"rank": DRAFT,
		"state": true,
		"while": "drafting",
		"gap": 0.0,
		"learned": "draft",
		"tips":
		[
			"Palier à l'abri. Choisis ton nouveau corps : {choose}",
			"Une forme t'attend. {choose} pour la garder",
			"Tu peux nager en choisissant : {choose}",
		],
		"texts":
		["Choisis ce que ton corps devient", "À l'abri. Choisis sa forme", "Que garde ta lignée ?"]
	},
	"drafted":
	{
		"rank": EVENT,
		"texts":
		["Ton corps a changé. Essaie-le", "La forme est prise", "Sens la différence en nageant"]
	},
	"not_ready":
	{
		"rank": EVENT,
		"gap": 3.0,
		"texts":
		[
			"Pas encore prête à se diviser",
			"Il te manque de la matière pour te diviser",
			"Mange encore avant de te diviser",
		]
	},
	"died":
	{
		"rank": DEATH,
		"gap": 0.0,
		"texts":
		["Ta lignée continue", "La lignée ne s'arrête pas là", "Une autre prendra la suite"]
	},
}
