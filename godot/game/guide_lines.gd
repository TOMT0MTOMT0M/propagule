extends RefCounted
## Tous les mots du guide, à un seul endroit pour les réécrire et les traduire (`tr`).
## `rank` 0 commentaire, 1 conseil, 2 événement, 3 urgence ; `gap` secondes avant de le redire ;
## `learned` : geste qui espace le conseil (le délai double à chaque fois) ; `times` : au plus.

const LINES := {
	"welcome": {"text": "Mange, grandis, évite plus large que toi", "rank": 2},
	"welcome_site": {"text": "{site}.  Mange, grandis, évite plus large que toi", "rank": 2},
	"shield_over": {"text": "Fin du répit. Ouvre l'œil", "rank": 1, "gap": 60.0},
	"first_bite": {"text": "Bien. Enchaîne les bouchées", "rank": 2, "times": 1},
	"streak":
	{"text": "En appétit : tu digères plus vite", "rank": 1, "gap": 25.0, "learned": "streak"},
	"gut_full":
	{"text": "Panse pleine : le surplus est perdu", "rank": 1, "gap": 30.0, "learned": "full"},
	"energy_low": {"text": "Énergie basse : mange, garde tes efforts", "rank": 2, "gap": 25.0},
	"threat":
	{
		"text": "Plus large que toi, tout près. Espace ou RT pour filer",
		"rank": 3,
		"gap": 12.0,
		"learned": "burst"
	},
	"threat_tired":
	{"text": "Danger, et l'effort se recharge. Éloigne-toi", "rank": 3, "gap": 18.0},
	"touched": {"text": "Elle t'a touchée. Pars", "rank": 3, "gap": 10.0},
	"grazed": {"text": "Frôlée de peu : un peu d'énergie rendue", "rank": 2, "gap": 8.0},
	"burst":
	{
		"text": "Espace ou RT : un effort, pour fuir ou rattraper",
		"rank": 1,
		"gap": 45.0,
		"learned": "burst"
	},
	"burst_rest":
	{"text": "Effort épuisé : il revient vite", "rank": 0, "gap": 20.0, "learned": "burst"},
	"tier_near":
	{"text": "Encore quelques bouchées, et tu changes de taille", "rank": 1, "gap": 40.0},
	"tier_up": {"text": "Tu as grandi. Le monde rapetisse", "rank": 2},
	"ripe":
	{
		"text": "Divise-toi, F ou Y, pour mettre ce palier à l'abri",
		"rank": 1,
		"gap": 20.0,
		"learned": "divide"
	},
	"divided": {"text": "Progrès à l'abri. Une sœur part vivre sa vie", "rank": 2},
	"drafts": {"text": "Choisis ce que ton corps devient", "rank": 2},
	"drafted": {"text": "Ton corps a changé. Essaie-le", "rank": 2},
	"not_ready": {"text": "Pas encore prête à se diviser", "rank": 2, "gap": 3.0},
	"died": {"text": "Ta lignée continue", "rank": 3},
	"reborn": {"text": "Te revoilà. Prends des forces", "rank": 2},
	"rival_big": {"text": "La lignée {name} est plus large que toi", "rank": 2, "gap": 40.0},
}
