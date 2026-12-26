# 033 : la planète s'entend

Écrite le 26/12/2026 par `dir-son`, demande du producteur (bilan du film, rang 5) : la planète du choix du lieu et la vue satellite n'ont que la musique, donc rien quand elle se tait.

## But

Regarder la planète doit donner l'impression qu'il y a un monde là-dessous : de très haut, presque rien ; plus près, l'air ; tout près, le lieu.

## Règles

1. **La hauteur commande.** Vue de loin : un souffle d'altitude rare et à peine audible. En approchant : le vent prend du corps. Au plus près, ou sur un lieu désigné : une trace du lieu (vagues, vent de glace, sable, feuillage), choisie d'après ce que l'écran montre déjà.
2. **Des matières, pas une nappe.** Aucun accord, aucune hauteur tenue, aucune boucle qui se reconnaît. Le vent vient par bouffées inégales, de 4 à 12 s, séparées de creux ; vue de loin, au moins 40 % du temps sous -55 LUFS.
3. **Bas** : -40 à -34 LUFS intégrés au plus près, moins de loin ; 6 dB au moins sous la musique du globe (-27) quand elle joue. Aigus : moins de 3 % d'énergie au-dessus de 4 kHz.
4. **Rien de brusque** : entrée en 2 s, changement de lieu en 1,5 à 3 s, sortie en 1 s au plus sans clic. Le passage vers la descente (`opening_soundtrack.gd`) et vers le monde ouvert ne fait ni trou ni doublon de vent.
5. **On réutilise** les recettes et la banque d'ambiance existantes ; une recette neuve seulement si la mesure montre qu'aucune ne convient. Rien ne retarde l'ouverture de l'écran : un son pas prêt entre quand il l'est. Au menu, aucune boucle de plus en mémoire.
6. **Les réglages du joueur** s'appliquent (groupe `world`). `--no-music` ne coupe pas ces sons.
7. **Aucune règle, aucun état écrit** : le nœud lit la hauteur et le lieu, il ne décide de rien. Sans appel, il se tait.

## Hors périmètre

La musique du globe, la vue satellite comme écran, le son des clics (déjà là), le monde ouvert.

## Preuves

Mesure hors ligne de chaque règle chiffrée, avec un tableau ; `headless-check` PASS (le parcours passe par le globe) ; branché aux deux écrans, ou point de branchement exact déposé chez le propriétaire ; extrait `out/studio/son/planete.mp3` : de loin, approche, trois lieux, départ. **Personne n'a écouté.**
