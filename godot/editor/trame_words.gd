extends RefCounted
## La phrase du haut : la conséquence du geste, sans chiffre inutile, quel que soit le corps hérité
## (museau ou non, un, deux ou cinq yeux). Tout vient des sens rendus par le pont.


static func diet(choice: int) -> String:
	if choice == 1:
		return "Brouteur : les plantes te nourrissent bien. Ni œufs, ni proies, ni charogne."
	return "Mêle-tout : tu manges presque tout. La charogne peut te rendre malade."


static func mouth(senses: Dictionary, inherited: Dictionary) -> String:
	if not senses["head_down"]:
		return "Tu manges sans baisser la tête : tu guettes même en mangeant."
	if float(senses["mouth_reach"]) > float(inherited["mouth_reach"]) * 1.02:
		return "Bouche en avant : tu attrapes de plus loin, mais tu baisses la tête."
	return "Plus bas : tu guettes en mangeant. En avant : tu atteins plus loin."


## `eyes` : nombre d'yeux du corps montré.
static func eyes(senses: Dictionary, count: int) -> String:
	var field := roundi(rad_to_deg(float(senses["field"])))
	if count == 1:
		return "Un seul œil au milieu : %d° de vue, et rien n'est vu à deux yeux." % field
	if field >= 250:
		return "Des yeux sur les côtés : tu la verras venir, tu jugeras mal ton saut."
	if rad_to_deg(float(senses["overlap"])) >= 90.0:
		return "Des yeux devant : tu juges bien la distance, mais derrière toi, rien."
	return "Fais glisser tes yeux : sur les côtés pour veiller, devant pour viser."
