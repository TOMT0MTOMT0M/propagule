# La voix des créatures

Mis à jour le 22/12/2026.

Chaque créature a une voix **déduite de son corps** : la masse donne la hauteur, le cou et la tête la résonance, des graines l'identité. Le cri est calculé au moment voulu, sans enregistrement. La science et les choix de départ sont dans [references/voix-creatures.md](../references/voix-creatures.md). Retour à [la vue d'ensemble](README.md).

## Utiliser

```gdscript
const Voice := preload("res://audio/voice/creature_voice.gd")

var voice := Voice.new()
add_child(voice)
voice.setup_from_body({"mass_kg": 19.0, "neck_m": 0.2, "head_m": 0.18}, 4012, 1)
voice.set_state({"fear": 1.0})
voice.cry("call")
```

`creature_voice.gd` est un `AudioStreamPlayer`. `setup(corps)` prend un corps déjà fabriqué.

## Les mesures (`voice_body.gd`, `VoiceBody.from_body(measures, species_seed, own_seed)`)

Toutes les clés sont facultatives.

| Clé | Sens | Défaut |
|---|---|---|
| `mass_kg` | masse, donne la hauteur | 10 |
| `neck_m`, `head_m` | cou et tête ; conduit = cou + 0,8 tête | sinon `tract_m`, sinon déduit de la masse |
| `tract_m` | longueur du conduit | 0 (déduite) |
| `mouth_open` | ouverture de 0 à 1 | sinon `mouth_m` / `head_m`, sinon préréglage, sinon 0,7 |
| `mouth_m` | longueur de la fente de la bouche | |
| `diet` | `"herbivore"`, `"mele_tout"`, `"omnivore"`, `"carnivore"` ou 0 à 1 | 0,3 |
| `plan` | `biped`, `quadruped`, `hexapod`, `octopod`, `flyer`, `swimmer` | |
| `legs`, `wings` | nombre de pattes, ailes (si pas de `plan`) | |
| `source` | impose `folds`, `syrinx`, `stridulation`, `clicks` | déduite du plan |
| `sac_litres` | sac résonant | 0 |
| `genre` | genre de chasseur | aucun |
| `is_young` | le corps est déjà un petit | faux |
| `preset` | ancien `look["voice"]`, lu pour ce qui manque | |

**Source sonore** : nageur ou sans pattes : clics ; volant ou ailé : syrinx ; huit pattes ou plus, ou six pattes sous 15 kg : stridulation ; sinon cordes vocales. Sans `plan`, `legs` ni `wings` : le préréglage, sinon cordes.

**Hauteur** : 820 × masse^-0,4 Hz (× 1,7 pour la syrinx), ajustée par le régime et la graine, bornée de 22 à 3 600 Hz. Mesuré : 1143, 390, 205, 170, 73 Hz pour 0,5, 5, 19, 60 et 300 kg.

## Graines

`species_seed` fixe l'espèce (hauteur, résonance, accent, rythme) ; `own_seed` ajoute un petit écart individuel. Mêmes graines et mêmes mesures : même voix, même fichier.

Les quatre appels des troupeaux (`herd_contact`, `herd_alert`, `herd_flight`, `herd_threat`) sont d'autres gestes de la même synthèse, avec un registre plafonné (`ceiling_hz`, `carrier_top`) : voir [voix-des-troupeaux.md](voix-des-troupeaux.md).

## Genres de chasseurs (`hunter_trait(genre)`)

Depuis le lot 12B (`8a7f169`) chaque genre a sa partition rythmique, ses formants et son registre, et **remplace le type de source du cri** : `runner` en clics, `sky` et `fan` en syrinx, `raider` en stridulation ; la hauteur vient toujours de la masse. Un cri de chasseur dure 1,7 à 2,8 s. Mesuré : distance spectrale minimale entre genres 3,3 → 8,9 dB, corrélation d'enveloppe maximale 0,95 → 0,45. Pas fait : l'accident propre à chaque genre (sous-harmonique, saut, modulation). Non écouté ; `runner` pourrait sonner comme une crécelle.

| Genre (alias français) | Signature |
|---|---|
| `runner` (`coureuse`) | roulement de clics qui accélère |
| `ambush` (`affut`) | râle grave pulsé |
| `sky` (`aplomb`) | sifflement montant |
| `fan` (`eventail`) | double voix |
| `raider` (`pilleuse`) | hoquet à deux hauteurs |
| `rival` (`rivale`) | trois coups de gorge |

## État et gestes

`set_state({"hunger", "cold", "fear", "fatigue"})`, de 0 à 1, appliqué par paliers de 0,25 : la peur monte et raucit, la fatigue baisse et ralentit, le froid hache et ajoute du souffle.

Gestes de `cry()` (`Gestures.NAMES`) : `call`, `alert`, `fear`, `pain`, `content`, `courtship`, `brood` (trois petits qui se répondent), `chosen` (un petit, appel doux qui monte). Plus `motif` : le chant des quatre notes à l'aube.

## Ce que le jeu fait aujourd'hui

- `locomotion/creature.gd`, `_build_voice()` : passe `mass_kg`, `neck_m`, `head_m`, `preset`, et les graines `species_seed`, `individual_seed`. Le régime, le plan du corps, la bouche et le sac viennent donc encore du **préréglage**.
- Le volume suit la distance à la caméra (-6 dB à 5 m ou moins, puis il baisse). Un saut crie `alert`.
- `set_voice_state(d)` est appelé par la rive pour le corps du joueur (faim, froid, fatigue, peur).
- Le genre est posé après coup sur `_voice.body.genre` : `runner` (`shore_stage.gd`), `ambush` et `sky` (`shore_cast.gd`). `fan`, `raider`, `rival` ne sont posés nulle part.
- La portée crie `brood` puis `chosen`.

## Coût

La synthèse tourne dans un fil de travail au premier cri : il peut y avoir un léger retard. Quatre variantes par émotion et par état sont gardées en mémoire (48 au plus). Le prototype mesurait environ 44 ms de calcul par seconde de son ; des couches ont été ajoutées depuis, non remesuré.

## Exporter des essais

```bash
godot --headless --path godot res://scenes/voice_proof.tscn -- --export
```

Écrit `voix_*.wav` et `voix_params.json` dans `out/studio/son/wav/`. Sans `--export` (avec fenêtre), un bouton par créature et par émotion.

## Limites connues

- Jamais écoutée. Doutes : sifflement du `sky` très pur (électronique ?), beaucoup de grave sous 90 Hz pour les gros corps, petits d'une portée proches en hauteur.
- Timbres en cours de correction (lot 12B) au 22/12/2026.
- Branchement contrôlé par lecture et par un cri sans erreur dans le log, pas en jouant.
