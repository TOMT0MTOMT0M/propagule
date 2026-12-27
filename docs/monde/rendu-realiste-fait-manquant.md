# Rendu réaliste : fait et manquant

État du **monde ouvert** le 27/12/2026 à 3 h (commit `3886e17`), établi en lisant le code et les planches du lot 2, sans rien lancer. Ce qui ne marche que sur l'ancienne rive est compté manquant.

- **La colonne « Coût » (temps d'image) est vide exprès** : Tom ne veut aucune mesure avant la fin du jeu.
- **En cours** : vu ou écrit dans le lot 2, pas commité (`out/essaim/dir-monde/lot2/SUIVI.md`).
- **Œil** : ce que ça changerait à l'image, de 1 (peu) à 3 (beaucoup). « – » : rien à faire.
- Chemins sous `godot/`, fiches sous `docs/references/`, planches sous `out/essaim/dir-monde/lot2/images/`.

**La cause la plus fréquente** : le monde ouvert hérite de la lumière, du ciel et de l'image finale de la rive, mais remplace ses pierres, ses vestiges, son sous-bois et sa rivière par des coquilles vides (`world/open_land.gd:143-151`) et ne crée pas la météo (`:189`).

## Lumière et ombres

| Le réel (fiche) | Monde ouvert | Preuve | Œil | Lot | Dépend de | Coût |
|---|---|---|---|---|---|---|
| Soleil et lune qui tournent, ombres nettes au contact (`paysage`) | Fait ; rien ne porte ombre au-delà de 190 m en « élevé » | `world/open_light.gd`, `landscape/landscape_proof.gd:55` | 1 | moyen | – | |
| La lumière rebondit sous les arbres (`passes-de-rendu`) | En partie : les arbres sont hors de la lumière rebondie, une carte de couvert compense | `landscape/trees/tree_pool.gd:223`, `world/open_shade.gd` | 2 | moyen | – | |
| On voit à 50-100 km par air sec, 10-20 par air humide (`science-du-monde` 8.3) | Manquant : le même air partout, celui d'un seul lieu de la rive | `world/open_land.gd:124` | 3 | petit | – | |
| Nappes de brume, rayons entre les troncs (`effet-waouh`) | Manquant : la brume en nappes est retirée | `world/open_land.gd:178` | 3 | moyen | air par pays, météo | |
| L'œil s'habitue à l'ombre (`grottes-et-merveilles` 3.2) | Manquant : l'exposition suit l'heure seule | `shore/day_light.gd:116` | 1 | petit | grottes | |

## Ciel et nuages

| Le réel (fiche) | Monde ouvert | Preuve | Œil | Lot | Dépend de | Coût |
|---|---|---|---|---|---|---|
| Crépuscule, lune à phases, Voie lactée (`science-du-monde` 8.4) | Fait | `d213e31`, `b061b1d`, `planche-aube.jpg` | – | – | – | |
| Les nuages avancent (`effet-waouh` 4) | En cours ; immobiles dans le jeu commité | spec 036, `rendu/nuages-2` | 3 | gros | – | |
| Chaque jour a son ciel | Manquant : mêmes nuages à toute graine, trop couvrants | `docs/systemes/nuages.md`, « Les limites » | 2 | moyen | nuages qui avancent | |
| L'ombre au sol est celle du nuage | En partie : un bruit sans lien avec le ciel | `landscape/shaders/cloud_light.gdshaderinc:15` | 2 | moyen | nuages qui avancent | |
| Nuit lisible sans lune, sans paliers (`science-du-monde` 8.4) | En cours : premier plan noir, corrigé, pas encore vu ; paliers du ciel à l'essai | `rendu/nuit-3`, `rendu/nuit/etalonnage.patch` | 2 | petit | – | |
| Étoiles qui tournent, aurore, étoiles filantes | Manquant : ciel fixe ; aurore sur la rive seule | spec 037 étape 3, `shore/night_sky.gd:71` | 1 | petit | nuit | |

## Eau

| Le réel (fiche) | Monde ouvert | Preuve | Œil | Lot | Dépend de | Coût |
|---|---|---|---|---|---|---|
| Lac qui reflète ciel et rives, vue sous l'eau (`ciel-dans-leau`) | Fait ; traînée du soleil en rubans, correctif en cours | `493ebfd`, `a815932`, `rendu/reflet` | – | – | – | |
| Bord mouillé, fond de galets et d'algues (`fonds-d-eau-basse`) | En cours, vus bons | `rendu/fonds`, `planche-bords.jpg` | 2 | petit | – | |
| Mailles de lumière au fond, plantes d'eau (`fonds-d-eau-basse`) | Manquant : rive seule pour les mailles, aucune plante d'eau | `landscape/shaders/water.gdshader:189` | 2 | moyen | fonds | |
| Mer : vagues, écume, ressac | Manquant : un plan plat ; reflet du vrai ciel et ondes en cours | `world/open_sea.gd:2-3`, `planche-mer3.jpg` | 3 | gros | – | |
| L'eau réagit au corps | Fait aux lacs ; gerbe refusée (« seau blanc »), à refaire | `ff408bd`, `planche-gerbe.jpg` | 2 | moyen | – | |
| Rivières, courant, chutes (`science-du-monde` 2) | Manquant : elles n'existent que dans la carte en Rust | `world/shaders/open_ground.gdshaderinc:236` | 3 | gros | lits creusés en Rust | |
| Petites vasques | En cours, acceptées en image | `rendu/vasques`, `planche-vasques2.jpg` | 1 | petit | – | |

## Sol

| Le réel (fiche) | Monde ouvert | Preuve | Œil | Lot | Dépend de | Coût |
|---|---|---|---|---|---|---|
| Matières selon le pays, relief de près, empreintes (`textures`, `traces-au-sol`) | Fait ; plaine encore uniforme ; boue et galets en cours | `ac50701`, `49d2abd`, `planche-galets2.jpg` | 2 | moyen | – | |
| Blocs, éboulis au pied des pentes (`science-du-monde` 1.1, `terrain-photorealiste`) | Manquant : les seules pierres sont celles du gîte | `world/open_land.gd:143`, `world/open_den.gd:37` | 3 | moyen | – | |
| Cailloux, brindilles, os, cônes (`sol-de-pres`) | Manquant : environ 25 objets prêts, semés sur la rive seule | `props/`, `world/open_land.gd:151` | 3 | moyen | – | |
| Falaises, surplombs, grottes, arches (`reliefs-raides`) | Manquant : le sol ne sait pas surplomber | ADR 0006 | 3 | gros | accord de Tom, relief 3a | |
| Crêtes bleutées jusqu'à l'horizon (`science-du-monde` 8.3) | Manquant : plus de sol au-delà d'environ 1,1 km | `world/open_ground.gd:32-34` | 3 | moyen | air par pays | |
| Terre craquelée ; ruines (`ruines-abri`) | Manquant | `world/soil.gd:10-11`, `world/open_land.gd:143` | 2 | moyen | spec des lieux | |

## Plantes

| Le réel (fiche) | Monde ouvert | Preuve | Œil | Lot | Dépend de | Coût |
|---|---|---|---|---|---|---|
| Bois avec sous-bois, troncs couchés, vent (`arbres`) | Fait ; feuilles lisses de près, buissons en boule | `80eceab`, `6934c3a`, `planche-lacs.jpg` | 2 | moyen | – | |
| Chaque pays a ses arbres | En partie : taïga, tempérée, maquis ; ailleurs, essences provisoires | `landscape/trees/species.gd:34` | 3 | gros | – | |
| Herbe en touffes irrégulières, fleurs (`paysage`) | En partie : touffes en rangs, bords brusques, aucune fleur | `1451d77`, `world/open_cover.gd:52` | 2 | moyen | – | |
| Tout plie au passage du corps | En partie : herbe couchée, frondes qui s'écartent ; pas les buissons | `4ad3819`, `landscape/shaders/foliage.gdshader:91` | 1 | moyen | – | |
| Insectes, oiseaux, pollen dans la lumière (`effet-waouh`) | Manquant : rive seule | `landscape/undergrowth.gd:808` | 2 | moyen | – | |
| Le pays change avec les années | En cours, posé sans être branché | `rendu/annees` | 1 | petit | jeu de Tom | |

## Neige et temps qu'il fait

| Le réel (fiche) | Monde ouvert | Preuve | Œil | Lot | Dépend de | Coût |
|---|---|---|---|---|---|---|
| Pluie, sol mouillé, flaques, brouillard, orage, vent qui forcit | Manquant : toujours au sec, vent constant ; règle Rust en cours | `world/open_land.gd:189`, `world/open_shader.gd:78`, spec 028 | 3 | gros | spec 028 étape 1 | |
| Neige épaisse, congères, branches chargées (`science-du-monde` 4.1) | Manquant : un sol blanc avec empreintes | `world/soil.gd:126`, `shore/shore_stage.gd:53` | 3 | gros | spec 028 | |
| Lacs gelés, glace bleue (`front-glaciaire`) | Manquant | `world/soil.gd:10-11` | 2 | moyen | neige | |

## Peau et créatures

| Le réel (fiche) | Monde ouvert | Preuve | Œil | Lot | Dépend de | Coût |
|---|---|---|---|---|---|---|
| Lumière dans la chair, muscles, œil vivant (`yeux`) | Fait | `creature/shaders/skin.gdshader:624`, `7af5f89` | – | – | – | |
| Robe entière, motif fin (`robes-et-raccords`) | En partie : « fait jouet », gros aplats ; en cours chez `dir-creatures` | décisions 186 et 207, `planche-eau3.jpg` | 3 | gros | – | |
| Pelage par région, crinières, plumes (`pieces-de-surface`) | En partie : duvet court au dos et à la nuque | `creature/scripts/living_skin.gd` | 3 | gros | robes | |
| Poil mouillé en mèches (`pelage-et-cuir-mouilles`) | En partie : la peau fonce et brille après la nage | `locomotion/creature.gd:290` | 1 | moyen | pelage, météo | |

## Image finale

| Le réel (fiche) | Monde ouvert | Preuve | Œil | Lot | Dépend de | Coût |
|---|---|---|---|---|---|---|
| Tons de film, flou, halo, grain (`objectif`) | Fait (`juge` 8,5) | `landscape/grade.gd`, `lens.gd`, `optics.gd` | – | – | – | |
| Chaque pays a ses couleurs | Manquant : même contraste, même saturation partout | `landscape/landscape_proof.gd:687` | 2 | petit | air par pays | |

## Les dix manques qui changeraient le plus l'image

1. **Le temps qu'il fait** : sans pluie, sol mouillé ni brouillard, tous les jours se ressemblent.
2. **Pierres, éboulis et petits objets** : le sol est une peau nue ; les objets existent, il reste à les semer.
3. **L'horizon** : sans relief au-delà d'un kilomètre, le monde paraît petit.
4. **L'air de chaque pays, brume et rayons** : le lot le moins cher pour séparer désert, marais et taïga.
5. **Les nuages** : qui avancent (en cours), qui changent, et qui portent leur propre ombre.
6. **La mer** : vagues, écume et ressac, à la place d'un plan plat.
7. **Rivières et chutes** : la carte les connaît, l'œil jamais.
8. **Peaux et pelage** : la créature est toujours au centre de l'image, et fait encore jouet (en cours).
9. **Les plantes de chaque pays** : savane, forêt humide et désert empruntent les arbres des autres ; ni fleurs ni insectes.
10. **La neige épaisse** : au sol et sur les branches, à la place d'une couleur blanche.

Les falaises et les grottes pèsent autant, mais attendent l'accord de Tom (ADR 0006).

## Lignes de `CHECKLIST.md` dont l'état semble faux

| Ligne | Écrit | Bon état | Pourquoi |
|---|---|---|---|
| 126 | ✅ | 🟧 | caustiques : rive seule |
| 128 | ✅ | 🟧 | reflets du ciel : lacs oui, mer en cours |
| 129 | ✅ | 🟧 | sol mouillé, boueux : rive seule ; boue du monde ouvert en cours |
| 130 | ✅ | 🟧 | ondes sous les pas : oui ; pluie : non |
| 131 | ✅ | 🟧 | ombres sans lien avec les nuages visibles |
| 160 | ✅ | 🟧 | nuages immobiles, pas de relief lointain |
| 256 | ✅ | 🟧 | brume retirée du monde ouvert |
| 328 | ✅ | 🟧 | rivière : rive seule |
| 376, 377, 740 | ✅ | 🟧 | pluie fine, neige en relief, neige volumétrique : rive seule |
| 623 | ✅ | 🟧 | la ligne dit elle-même « pas dans le monde ouvert » |
| 764, 807 | 🟧 « en cours » | 🟧 « à voir en jeu » | correction commitée (`37af205`), prouvée sans fenêtre |
| 774 | ⬜ | ✅ | c'est cette page (coût laissé vide) |

États bons, preuves à corriger : 140 (le commit est `ac50701`, pas `2498bce`), 254 (`landscape/shaders/terrain_body.gdshaderinc:866`) et 297 (`landscape/trees/open_understory.gd`, `6934c3a`).
