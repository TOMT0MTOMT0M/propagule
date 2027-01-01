extends RefCounted
## Du mouvement donné par la simulation (position, vitesse, cap) à la pose de tous les os.
## Aucune animation : pieds posés par lancer de rayon, corps porté par des ressorts au-dessus de
## ses appuis, colonne qui suit les ceintures, queue et cou qui traînent leur inertie.
## Purement visuel : rien d'ici n'est synchronisé, deux clients peuvent différer d'un pas.

## La patte qui pose se lit dans `footfall_leg` pendant le signal.
signal footfall(at: Vector3, normal: Vector3, yaw: float, radius: float)

const Plan := preload("body_plan.gd")
const Gait := preload("gait.gd")
const Motor := preload("motor.gd")
const JointDrive := preload("joint_drive.gd")
const Flesh := preload("flesh.gd")
const WingPose := preload("wing_pose.gd")
const Clock := preload("clock.gd")
## Chasseurs de la rive, placés par la règle sans que leur corps avance : leur pose reste ici.
const PLACED := "res://shore/beast_motor.gd"
## Rangs de `BodyRig.frame` : les nombres d'un corps, puis ses tonus, puis neuf valeurs par pas.
const TOLD := 15
const TONES := 80
## Au-dessus, en vol, les pattes ne cherchent plus le sol (voir `_high_above`).
const AIRBORNE_HIPS := 3.0
const LANDING_S := 0.6
const HEAD_YAW := 1.25
## Cou relevé d'où la nuque du nageur suit tout à fait le tronc penché, en radians.
const CREST_FULL := 0.1
## Le cou relevé du nageur se partage : part prise par le haut du dos, part rendue par la tête, qui
## lève un peu le nez, et creux du cou en S (0 : droit). Sinon tout casse au garrot et à la nuque.
const CREST_BACK := 0.35
const CREST_SKULL := 0.20
const CREST_CURVE := 0.60
## Part de sa portée où une patte qui rame tient son pied.
const PADDLE_REACH := 0.86
## Penché du mât vers ce qu'il fixe, en radians.
const MAST_LEAN := 0.14
## Part du regard que garde le bout du tronc d'un corps à mât.
const MAST_BODY_SHARE := 0.12
## Une patte réelle ne se tend jamais tout à fait et ne se replie pas à plat. Entre le début de la
## zone et sa borne, la distance hanche-cheville est amortie : le genou n'a ni butée ni claquement.
const TAUT_FROM := 0.84
const TAUT := 0.955
const FOLD_FROM := 0.74
const FOLD := 0.58
## Pli du genou, en radians, sous lequel une patte restée en arrière quitte le sol.
const TOE_OFF := 0.60
## Bête redressée : de combien on prévoit ce pli, en secondes. Compté en images, le pied partait d'autant plus tôt que le
## jeu était lent, et manquait des appuis.
const TAUT_AHEAD := 1.0 / 120.0
## Plus longue image jouée d'un seul pas pour une bête, en secondes ; au-delà, deux pas.
const LONGEST := 1.0 / 55.0
## Fréquence propre d'un ressort × pas de temps, au plus.
const STEP_LIMIT := 1.2
## Écart d'un os porté à sa pose rigide, en radians, au plus.
const CARRIED_SWAY := 0.09
## Patte au repos, en parts de sa longueur : écart à sa place qui la fait repartir, puis écart à
## ce qu'elle peut atteindre sous lequel elle est arrivée ; le corps qui bouge d'autant la libère.
const REST_FROM := 0.10
const REST_TO := 0.05
## À l'arrêt, ce que le tronc descend vers une patte tendue avant qu'elle ne se replace, en part
## de la hauteur.
const REST_SINK := 0.25
## Vrai pas (`footfall`) : chemin parcouru, en part de la foulée, et vitesse, en part de
## racine(g x hauteur). En dessous, à l'arrêt, c'est un recalage : ni son, ni trace.
const STEP_WAY := 0.20
const STEP_IMPACT := 0.07
## Prise à la bouche, en radians : pli de chaque vertèbre libre devant les pattes avant, puis
## tangage du tronc.
const REACH_SPINE := 0.40
const REACH_PITCH := 0.80
## Puis descente du tronc entier, en hauteurs de hanche, pour qui a la bouche trop haut perchée.
const REACH_DROP := 0.60
## Une bête à pattes articulées penche au plus d'autant, puis plie ses pattes, genoux en l'air : elle
## garde l'abdomen bas.
const REACH_SQUAT_PITCH := 0.26
## Patte la plus pliée, en part de cuisse + jambe ; vide gardé sous le ventre, en hauteurs de hanche.
const REACH_FOLD := 0.42
## La même, pour une patte écartée : le genou levé au-dessus de l'épaule la laisse se plier plus.
const SPREAD_FOLD := 0.32
const REACH_CLEAR := 0.02
## Métapode couché quand la patte n'a plus rien à plier : hauteur de cheville gardée, en part de sa
## longueur.
const REACH_LAID := 0.25
## Tête : pli par articulation du cou, en radians, et penchant à piquer plus raide que la ligne qui
## mène à la cible (1 : pas plus).
const HEAD_BEND := 1.0
const HEAD_STEEP := 0.3
## Cou : écart à son port par articulation, en radians ; longueur la plus courte, en part de la
## sienne ; mou gardé avant d'appeler le tronc.
const NECK_BEND := 0.50
const NECK_FOLD := 0.70
const NECK_SLACK := 0.04
## Pattes avant écartées avant de descendre : distance à plat du pied à l'épaule descendue, en part
## de cuisse + jambe, et sens depuis l'avant, en radians ; report de côté du tronc entre elles, puis
## écart de la cible qui fait choisir d'autres appuis, en hauteurs de hanche.
const SPREAD_FAR := 0.55
const SPREAD_OUT := 0.95
const SPREAD_ASIDE := 0.08
const SPREAD_ANEW := 0.15
## Un corps écarte ses pattes si, serrées, ses métapodes devaient se coucher de plus que cette part.
const SPREAD_NEED := 0.5
## Descente de plus qu'il gagne alors, en part de cou + tête.
const SPREAD_DEEPER := 0.25
## Force qui lève le genou d'une patte écartée sous un tronc descendu, et qui l'abaisse debout ; 1 :
## autant que sa charnière.
const KNEE_RAISE := 2.5
const KNEE_DROP := 0.8
## Ce que l'omoplate glisse dans chaque sens, en hauteurs de hanche.
const SHOULDER_SLIDE := 0.045
## Course d'un pied dressé en l'air : mêmes valeurs et mêmes raisons que `rig/feet.rs`.
const RAMP := 0.16
const ASTRIDE := 1.25
## Cuisse d'une patte dressée, genou devant, dans le plan du tronc : angle depuis la verticale, vers
## l'avant, au plus haut. Mêmes valeurs et mêmes raisons que `rig/legs.rs`.
const THIGH_MOST := 55.0
const THIGH_OVER_REST := 20.0
const THIGH_GALLOP := 15.0
const THIGH_SOFT := 20.0
const THIGH_FLEX := 0.45
const HOCK_LAID := [0.45, 0.95]
## Organes autour de la bouche, ouverts : angle depuis l'axe de la tête, en radians, et part gardée
## de leur azimut, compté depuis le dessus (ceux du dessous passent sur les côtés).
const CROWN_BACK := 2.25
const CROWN_ROUND := 0.60
## Un organe dont l'os s'écarte de l'axe de la tête de moins que cet angle cache la bouche.
const CROWN_HIDES := 1.40
## Retard du dernier organe sur le premier, en part du geste ; durées d'ouverture, de fermeture (s).
const CROWN_LAG := 0.45
const CROWN_OPEN := 0.50
const CROWN_CLOSE := 1.30
## Vide gardé sous un organe ouvert, en hauteurs de hanche : le sol n'est connu que sous les pieds.
const CROWN_CLEAR := 0.20
## Relief au plus que la cible fait supposer devant les pieds, en hauteurs de hanche.
const CROWN_HILL := 0.35


class Foot:
	var planted := true
	## Point d'appui sous l'articulation des doigts, fixe dans le monde tant que la patte porte.
	var spot := Vector3.ZERO
	var normal := Vector3.UP
	var yaw := 0.0
	var from := Vector3.ZERO
	var goal := Vector3.ZERO
	var goal_normal := Vector3.UP
	var progress := 0.0
	var clearance := 0.0
	var load := 1.0
	var heel := 0.0
	var curl := 0.0
	var heel_rate := 0.0
	var curl_rate := 0.0
	var excess := 0.0
	var contact := Vector3.ZERO
	## Vitesse du pied au départ du pas, puis sol survolé, lissé : une pierre ne le fait pas sauter.
	var launch := Vector3.ZERO
	var level := 0.0
	## Durée imposée du pas de réception ; 0 pour un pas ordinaire.
	var brief := 0.0
	## Déjà replacée depuis l'arrêt : elle ne repart plus tant que le corps n'a pas bougé.
	var rested := false
	## Sans appui : place du pied depuis la hanche, sa vitesse, inclinaison du pied avec le corps.
	var loose := false
	var hang := Vector3.ZERO
	var hang_rate := Vector3.ZERO
	var tilt := Vector2.ZERO
	## Pli du genou (0 : tendu) et sa vitesse, puis les mêmes à l'instant du lever : le pas prévoit
	## son pli de bout en bout au lieu de le subir.
	var flex := 0.0
	var flex_rate := 0.0
	var flex_from := 0.0
	var flex_push := 0.0
	var duration := 0.3
	## Ce que dure ce pas, en part d'un pas ordinaire : plus d'un quand le pied a quitté le sol avant l'heure.
	var stretch := 1.0
	## Écart qui garde le pied levé hors du tronc, lissé.
	var aside := Vector3.ZERO
	## Sol à dégager sous le pied levé.
	var clear := 0.0
	## Place écartée pour une prise basse (x, z depuis le corps), `INF` : la place ordinaire ; puis
	## part, lissée, dont cette patte est tenue écartée.
	var spread := Vector2.INF
	var open := 0.0

	func is_spread() -> bool:
		return spread != Vector2.INF


class Support:
	## Une ceinture : hauteur portée par ressort, bascule, rotation et report du poids.
	var height := 0.0
	var velocity := 0.0
	## Élan des pas posés, rendu en quelques images et non d'un coup.
	var shock := 0.0
	var ground := 0.0
	var ground_velocity := 0.0
	var yaw := 0.0
	var roll := 0.0
	var sway := 0.0


class Petal:
	## Un organe porté autour de la bouche : sens de l'os ouvert, au repos du corps, et rang dans le
	## geste, de 0 à 1.
	var open := Vector3.UP
	var rank := 0.0


class Reach:
	## Une prise à la bouche, le temps d'une image (voir `_reach_mouth`).
	var goal := Vector3.ZERO
	var side := Vector3.RIGHT
	var ahead := Vector3.BACK
	var heading := 0.0
	## Os qui porte la bouche : la tête, un os du cou, ou -1 si c'est le tronc ; puis le cou qui y mène.
	var tip := -1
	var chain := PackedInt32Array()
	## De la base de cet os à la bouche, au repos ; longueur, pente, et sens où s'ouvre la bouche.
	var arm := Vector3.ZERO
	var size := 0.0
	var slope := 0.0
	var face := 0.0
	## Longueurs permises du cou.
	var long := 0.0
	var short := 0.0
	## Tronc avant la prise : pivot, vertèbres libres et leurs charnières, bout d'où part le cou.
	var pivot := Vector3.ZERO
	var free := PackedInt32Array()
	var joints := PackedVector3Array()
	var chest_pitch := 0.0
	var port := Vector3.BACK
	## Part dont les métapodes peuvent se coucher sous un tronc qui descend.
	var laid := 0.0
	## Limites : hanche, cheville, place la plus basse de celle-ci, longueurs permises de chaque patte
	## posée ; bouts des os du tronc et garde au sol de chacun.
	var legs := PackedInt32Array()
	var hips := PackedVector3Array()
	var ankles := PackedVector3Array()
	var lows := PackedVector3Array()
	var spans := PackedVector2Array()
	var ends := PackedVector3Array()
	var clear := PackedFloat32Array()
	var floor_at := Vector3.ZERO
	var floor_up := Vector3.UP
	## Ce que rend `_fit` : cap depuis celui du corps, tangage, nuque.
	var yaw := 0.0
	var pitch := 0.0
	var nape := Vector3.ZERO


static var _asked := false
static var _on_rust := true
## `--rig=both` : les deux calculs à la même image, écart imprimé (`RIGDIFF`).
static var _both := false

var plan: Plan
## Allure et pieds : avec le pont, relus dans `rust` seulement quand un script les demande.
var gait := Gait.new():
	get:
		if _gait_due:
			_take_gait()
		return gait
var feet: Array[Foot] = []:
	get:
		if _feet_due:
			_take_feet()
		return feet
## Pose monde voulue pour chaque os, puis pose affichée une fois passée par `drive`. Avec le pont,
## une seule et même liste, relue elle aussi à la demande : à chaque image, `root_at` et `eye_point`
## suffisent.
var pose: Array[Transform3D] = []:
	get:
		if _pose_due:
			_take_pose()
		return pose
var shown: Array[Transform3D] = []:
	get:
		if _pose_due:
			_take_pose()
		return shown
## Source du mouvement des articulations, remplaçable (modèle musculaire à venir).
var drive := JointDrive.new()
## Volumes du corps, donnés avant `setup` par la créature : les voiles s'y appuient.
## Avec le pont, ses places et celles des ailes sont relues à la demande (`catch_wings`).
var flesh := Flesh.new():
	get:
		if _wings_due:
			catch_wings()
		return flesh
var wings := WingPose.new():
	get:
		if _wings_due:
			catch_wings()
		return wings
var look_target := Vector3.INF
## Marche redressée (décision 325), donnée avant `setup` par la créature (`creature.gd`).
var stands_tall := false
## Genou et jarret arrière liés (décision 344), donné de même.
var links_hocks := false
## Bouche (spec 015, lot 3) : sa place au repos, l'os qui la porte (-1 : la tête), le point du monde
## où elle doit aller et avec quelle force (0 : la pose ordinaire).
var mouth_rest := Vector3.ZERO
var mouth_bone := -1
var mouth_target := Vector3.INF
var mouth_weight := 0.0
## Prépare la descente : un corps haut perché écarte ses pattes avant, une à la fois ; `mouth_ready`
## dit quand il est prêt.
var mouth_brace := false
var mouth_ready := false
## Pas que le repas impose au corps sans changer son cap, en m/s (x, z du monde).
var mouth_step := Vector2.ZERO
## Où elle est cette image, et ce qui la sépare de sa cible (`INF` sans cible).
var mouth_at := Vector3.ZERO
var mouth_gap := INF
## Enregistreur de référence (`rig_trace.gd`), nul hors des bancs lancés avec `--trace`.
var trace: RefCounted
## La même pose calculée en Rust (`BodyRig` du pont), ou nul : alors tout se calcule ici. Le quitter
## relit d'abord ce qui ne l'a pas été.
var rust: RefCounted:
	set(value):
		if value == null:
			_catch_up()
		rust = value
var space: PhysicsDirectSpaceState3D

## Mesures : glissement d'un pied posé, sauts d'angle, pour juger sans voir bouger.
var worst_slip := 0.0
var worst_knee_step := 0.0
var overreach_frames := 0
## Images où une cuisse tourne à plus de 1500 degrés par seconde.
var knee_spikes := 0
var frames := 0
var steps := 0
## Rang de la patte du pas annoncé par `footfall`, dans l'ordre de `plan.legs`. -1 : inconnu (DLL plus ancienne).
var footfall_leg := -1
## Poses de patte où le genou, le bas du membre ou le pied entre dans le tronc.
var clip_poses := 0
var worst_clip := 0.0
## Écartement du genou ou du coude hors du tronc, par patte.
var _swivel := PackedFloat32Array()

var _supports: Array[Support] = []
var _turned: Array[Basis] = []
var _tail_at := PackedVector3Array()
var _tail_velocity := PackedVector3Array()
var _pitch := 0.0
var _pitch_velocity := 0.0
var _roll := 0.0
var _roll_velocity := 0.0
var _bend := 0.0
var _gaze := Vector2.ZERO
var _gaze_velocity := Vector2.ZERO
var _gaze_goal := Vector2.ZERO
var _steady_height := 0.0
var _neck_lift := 0.0
var _gasp := 0.0
var _time := 0.0
var _moving := 0.0
## Secondes depuis l'arrêt, puis place (x, z) et cap du corps à cet arrêt.
var _still := 0.0
var _still_at := Vector3.INF
## Place du corps et hauteur du sol à l'image d'avant ; `INF` : pas encore d'image d'ici.
var _came := Vector3.INF
var _came_floor := 0.0
var _velocity := Vector3.ZERO
var _ground_pitch := 0.0
var _ground_roll := 0.0
var _knees := PackedVector3Array()
var _load := PackedFloat32Array()
## En l'air ou dans l'eau : aucun pied ne porte.
var _flying := false
## Part de nage et de vol porté, de 0 à 1, puis phase des gestes de nage, en tours.
var _wet := 0.0
## Cou relevé du nageur en surface, en radians.
var _crest := 0.0
var _soaring := 0.0
## Vrai tant que le choix entre le pont et le calcul d'ici reste à faire.
var _hiring := false
## Un sol a été trouvé : la hauteur du corps en vient. Un vrai drapeau, un sol peut être à 0 m pile.
var _landed := false
## Vrai si le pont reçoit le mouvement par `lead`, au lieu de le lire dans le corps.
var _led := false
## Ce que le pont sait de cette image et qu'aucun script n'a encore demandé.
var _pose_due := false
var _wings_due := false
var _gait_due := false
var _feet_due := false
## L'image du pont en nombres (`BodyRig.frame`), et ses places, tenues à part : `rebase.gd` les
## déplace. Racine du tronc ; os du regard, sa place et son axe.
var _told := PackedFloat32Array()
var _winged := false
var _root := Vector3.ZERO
var _eye_bone := -1
var _eye := Vector3.ZERO
var _eye_up := Vector3.UP
var _stroke := 0.0
## Part de la colonne dans la nage : faible chez qui rame.
var _sinuous := 0.3
var _tail_root := Vector3.ZERO
## Part dont les métapodes se couchent sous un tronc descendu pour la bouche (0 : pose ordinaire).
var _crouch := 0.0
## Part dont les genoux se lèvent quand ce tronc passe plus bas qu'eux.
var _knees_up := 0.0
## Cible pour laquelle le corps s'est préparé (`INF` : aucune), et tronc fléchi, de 0 à 1, pendant
## que ses pattes avant s'écartent.
var _braced_for := Vector3.INF
var _squat := 0.0
## Part, lissée, dont un corps aux pattes écartées se porte au-dessus de sa cible.
var _over := 0.0
## Organes autour de la bouche (os -> `Petal`), os de la bouche pour lequel ils ont été lus, et leur
## ouverture, de 0 à 1.
var _crown := {}
var _crown_of := -2
var _flare := 0.0
## Os et rotations avant la prise ; vides sans prise.
var _idle_pose: Array[Transform3D] = []
var _idle_turned: Array[Basis] = []
## Affaissement de chaque ceinture pour qu'aucune patte portante ne soit tendue à bout.
var _sink := PackedFloat32Array()
## Sortie des pattes avant le sol, de 0 à 1 ; ballant dû aux accélérations du corps.
var _reach_out := 0.0
var _dangle := Vector3.ZERO
var _dangle_rate := Vector3.ZERO
var _last_velocity := Vector3.ZERO
## Réception : force de l'arrivée, puis temps écoulé depuis.
var _brace := 0.0
var _since_landing := INF
var _aloft := false
var _fall := 0.0
## Repos : côté qui porte (-1 à 1), puis coups d'œil.
var _lean := 0.0
## Os portés : écart du bout à sa pose rigide et sa vitesse, puis place et vitesse de ce bout.
var _sway_off := PackedVector3Array()
var _sway_rate := PackedVector3Array()
var _sway_at := PackedVector3Array()
var _sway_speed := PackedVector3Array()
var _glance := Vector2.ZERO
var _glance_left := 0.0
var _whim := RandomNumberGenerator.new()
## Un seul rayon, réutilisé par toutes les pattes.
var _ray := PhysicsRayQueryParameters3D.new()


## Vrai si la pose se calcule en Rust : par défaut dès que le pont porte `BodyRig`, sinon tout se
## calcule ici. `--rig=gdscript` garde le calcul d'ici, `--rig=both` fait les deux et imprime
## l'écart (`RIGDIFF`).
static func wants_rust() -> bool:
	if not _asked:
		_asked = true
		for argument in OS.get_cmdline_user_args():
			if argument == "--rig=rust":
				_on_rust = true
			elif argument == "--rig=gdscript":
				_on_rust = false
			elif argument == "--rig=both":
				_on_rust = true
				_both = true
	return _on_rust and ClassDB.class_exists("BodyRig")


func setup(body: Plan, motor: Motor, world: PhysicsDirectSpaceState3D) -> void:
	plan = body
	space = world
	if trace:
		trace.motion("Z", motor, 0.0, look_target, _mouth_order())
	_whim.seed = body.bones.size() * 7919 + body.legs.size()
	var reach := INF
	var spread := 0.0
	for leg in plan.legs:
		reach = minf(reach, leg.reach)
		spread = maxf(spread, absf(leg.contact.x - plan.bones[leg.upper].head.x))
	gait.setup(plan.girdles.size(), plan.hip_height, reach, spread)
	# Quatre pattes en éventail (la mante) courent en trot.
	gait.gallop_from = INF if plan.shelled else motor.gallop_from
	# Patte articulée d'arthropode : elle garde sa loi.
	if not plan.shelled:
		gait.fit(motor.mass, [_span(0), _span(plan.girdles.size() - 1)])
	_sinuous = 0.3 if motor.swim_mode == "Paddle" else 1.0
	gait.tall = stands_tall
	gait.cycle = 0.55
	pose.resize(plan.bones.size())
	_turned.resize(plan.bones.size())
	_turned.fill(Basis.IDENTITY)
	for girdle in plan.girdles:
		_supports.append(Support.new())
	_sink.resize(plan.girdles.size())
	feet.resize(plan.legs.size())
	_plant(motor)
	_knees.resize(feet.size())
	_swivel.resize(feet.size())
	_load.resize(plan.bones.size())
	_reset_sway()
	drive.setup(plan)
	if flesh.count == 0:
		flesh.setup(plan, {})
	wings.setup(plan)
	_winged = not wings.folds.is_empty()
	for i in _supports.size():
		var support := _supports[i]
		support.ground = _ground_under(i, motor)
		support.height = support.ground + plan.girdles[i].stand
	_steady_height = _mean_height()
	_pose_spine(motor)
	_pose_rest()
	for i in plan.tail:
		_tail_at.append(motor_point(motor, plan.bones[i].tail))
		_tail_velocity.append(Vector3.ZERO)
	_tail_root = pose[plan.trunk[0]].origin
	shown = pose
	_feel_mouth()
	rust = null
	_hiring = wants_rust()


## Vrai tant que le corps n'a pas calculé sa première image : on ne sait pas encore si le pont le prend,
## et `foresee` passerait par le calcul d'ici, des dizaines de fois plus lent.
func is_unhired() -> bool:
	return _hiring


## Confie la pose au pont, si le corps s'y prête. Décidé après la première image calculée ici :
## c'est elle qui dit si la rive a dû rapiécer des os oubliés (`orphan_drive.gd`). Restent ici :
## un corps dont le mouvement ne vient pas de `CreatureBody` (chasseur que la règle place
## elle-même), un corps rapiécé, un corps enregistré (la trace décrit le calcul d'ici), un corps
## que le pont refuse. Un moteur qui retouche ce que le corps a rendu (`Crouching`, la faune) passe
## par `lead` ; un pont dont `lead` ignore `crest` baisserait le cou d'un nageur : il reste ici.
func _hire(motor: Motor) -> void:
	_hiring = false
	var why := ""
	_led = motor.get_script() != Motor
	if trace != null or motor.body() == null or motor.get_script().resource_path == PLACED:
		why = "mouvement hors du corps"
	elif not ClassDB.class_has_method("BodyRig", "frame"):
		why = "pont plus ancien"
	elif drive.has_meta(&"orphans") and not drive.get(&"_twins").is_empty():
		why = "os rapiécés"
	else:
		var made: RefCounted = ClassDB.instantiate("BodyRig")
		if made.call("setup", motor.body(), flesh.thick, flesh.taper):
			rust = made
			# Un pont plus ancien ne connaît que la loi d'avant.
			if made.has_method(&"stand_tall"):
				made.call(&"stand_tall", stands_tall)
			if made.has_method(&"link_hocks"):
				made.call(&"link_hocks", links_hocks)
			_lead(motor)
			made.call("reset", space)
		else:
			why = "refus du pont"
	if _both:
		print("RIGHIRE bones=%d %s" % [plan.bones.size(), "rust" if why.is_empty() else why])


## Une image calculée par le pont : la pose, et ce que le reste du jeu lit dans ce squelette.
func _advance_rust(motor: Motor, delta: float) -> bool:
	if (motor.get_script() != Motor) != _led:
		# Le moteur a changé de nature en route : retour au calcul d'ici, qui n'a rien suivi depuis.
		rust = null
		_recover(motor)
		return false
	var told := _frame_rust(motor, delta)
	if told.is_empty():
		push_warning("Rig: BodyRig refused a frame, back to GDScript")
		rust = null
		_recover(motor)
		return false
	_told = told
	_pose_due = true
	_gait_due = true
	_feet_due = true
	_wings_due = _winged
	mouth_at = Vector3(told[0], told[1], told[2])
	mouth_gap = told[3]
	mouth_ready = told[4] != 0.0
	_root = Vector3(told[5], told[6], told[7])
	_eye = Vector3(told[8], told[9], told[10])
	_eye_up = Vector3(told[11], told[12], told[13])
	_eye_bone = int(told[14])
	for k in range(TOLD + TONES, told.size(), 9):
		steps += 1
		footfall_leg = int(told[k + 8])
		footfall.emit(
			Vector3(told[k], told[k + 1], told[k + 2]),
			Vector3(told[k + 3], told[k + 4], told[k + 5]),
			told[k + 6],
			told[k + 7]
		)
	return true


## Le seul appel du pont par image de pose.
func _frame_rust(motor: Motor, delta: float) -> PackedFloat32Array:
	return rust.call(
		&"frame",
		delta,
		look_target,
		space,
		mouth_rest,
		mouth_bone,
		mouth_target,
		mouth_weight,
		mouth_brace,
		mouth_step,
		_lead_values(motor) if _led else PackedFloat64Array()
	)


func _take_pose() -> void:
	_pose_due = false
	pose = rust.call(&"pose")
	shown = pose


## Les ailes et les capsules de cette image. Qui garde une aile ou `flesh` sans repasser par ici
## (les voiles) appelle d'abord.
func catch_wings() -> void:
	if not _wings_due:
		return
	_wings_due = false
	var folds: Array = rust.call(&"folds")
	for i in mini(folds.size(), wings.folds.size()):
		var fold := wings.folds[i]
		var read: Dictionary = folds[i]
		for key: String in read:
			fold.set(key, read[key])
	flesh.from = rust.call(&"flesh_from")
	flesh.axis = rust.call(&"flesh_axis")


func _take_gait() -> void:
	_gait_due = false
	var stride: Dictionary = rust.call(&"gait")
	gait.cycle = stride["cycle"]
	gait.stride = stride["stride"]
	gait.frequency = stride["frequency"]
	gait.run = stride["run"]
	gait.called = stride["name"]


func _take_feet() -> void:
	_feet_due = false
	var read: PackedFloat64Array = rust.call(&"feet_flat")
	var k := 0
	for foot in feet:
		if k + 8 > read.size():
			return
		foot.planted = read[k] != 0.0
		foot.spot = Vector3(read[k + 1], read[k + 2], read[k + 3])
		foot.load = read[k + 4]
		foot.normal = Vector3(read[k + 5], read[k + 6], read[k + 7])
		k += 8


## Relit tout ce que le pont savait encore seul.
func _catch_up() -> void:
	if rust == null:
		return
	_soaring = soaring()
	if not _told.is_empty():
		drive.tone = rust.call(&"tone")
		_told.clear()
	catch_wings()
	if _pose_due:
		_take_pose()
	if _gait_due:
		_take_gait()
	if _feet_due:
		_take_feet()


## Part de vol porté, de 0 à 1, en fondu : pour une caméra qui prend du champ.
func soaring() -> float:
	return rust.call(&"soaring") if rust != null and not _both else _soaring


## Le pont, s'il tient la pose montrée ; nul quand elle est calculée ici.
func bridge() -> RefCounted:
	return null if _both else rust


## Racine du tronc dans le monde (`pose[0].origin`), sans relire la pose.
func root_at() -> Vector3:
	return _root if _pose_due else pose[0].origin


## Les yeux, ou le bout du mât qui les porte.
func eye_point() -> Vector3:
	var bone := plan.mast if plan.mast >= 0 else plan.head
	var known := _pose_due and bone == _eye_bone
	var at := _eye if known else pose[bone].origin
	if plan.mast < 0:
		return at
	var up := _eye_up if known else pose[bone].basis.y
	return at + up * plan.bones[bone].length() * 0.82


## Tonus de 0 à 1 par os ; avec le pont, toujours `TONES` valeurs, un tableau neuf à chaque image.
func tone() -> PackedFloat32Array:
	return drive.tone if _told.is_empty() else _told.slice(TOLD, TOLD + TONES)


## Point de la pose de repos, porté par la position et le cap de la simulation.
func motor_point(motor: Motor, rest: Vector3) -> Vector3:
	var local := rest - Vector3(0, plan.center.y, plan.center.z)
	var flat := Vector3(motor.position.x, _mean_height(), motor.position.y)
	return flat + Basis(Vector3.UP, motor.heading) * local


func advance(motor: Motor, delta: float) -> void:
	if trace:
		trace.motion("M", motor, delta, look_target, _mouth_order())
	_time += delta
	frames += 1
	# Un corps que la rive peut rapiécer attend sa première image d'ici (voir `_hire`).
	if _hiring and (frames > 1 or not drive.has_meta(&"orphans")):
		_hire(motor)
	if not _landed and (rust == null or _both) and is_finite(_find_ground(motor)):
		_recover(motor)
	var twin: Array[Transform3D] = []
	if rust != null and _both:
		if not _frame_rust(motor, delta).is_empty():
			twin = rust.call(&"pose")
	elif rust != null and _advance_rust(motor, delta):
		_came = Vector3.INF
		Clock.mark(&"rig.rust")
		return
	var place := Vector3(motor.position.x, motor.height, motor.position.y)
	if links_hocks and delta > LONGEST and _came.is_finite():
		_tick_halfway(motor, delta * 0.5)
		_tick(motor, delta * 0.5)
	else:
		_tick(motor, delta)
	_came = place
	_came_floor = motor.floor_height
	if trace:
		trace.shown(shown)
	if not twin.is_empty():
		_compare(twin, motor, delta)
	if not _sound():
		push_warning("Rig: non-finite pose, reset")
		_recover(motor)
	_feel_mouth()
	Clock.mark(&"rig.sound")


## Première moitié d'une image longue : le corps à mi-chemin. Le genou arrière s'écrasait à la pose, faute d'un pas entre deux.
func _tick_halfway(motor: Motor, half: float) -> void:
	var there := motor.position
	var heading := motor.heading
	var height := motor.height
	var floor_height := motor.floor_height
	var mid := _came.lerp(Vector3(there.x, height, there.y), 0.5)
	motor.position = Vector2(mid.x, mid.z)
	motor.height = mid.y
	motor.floor_height = lerpf(_came_floor, floor_height, 0.5)
	motor.heading = heading - motor.turn_rate * half
	_time -= half
	_tick(motor, half)
	_time += half
	motor.position = there
	motor.height = height
	motor.floor_height = floor_height
	motor.heading = heading


## Un pas de temps, d'un seul tenant.
func _tick(motor: Motor, delta: float) -> void:
	var flat := motor.forward() * motor.speed + mouth_step
	_velocity = Vector3(flat.x, _velocity.y, flat.y)
	var afloat := motor.swimming or motor.under
	_flying = motor.air == Motor.Air.FLIGHT or afloat
	_wet = move_toward(_wet, 1.0 if afloat else 0.0, delta * 2.5)
	_crest = move_toward(_crest, motor.crest, delta * 1.2)
	_soaring = move_toward(_soaring, 1.0 if motor.flying else 0.0, delta * 2.5)
	_stroke += delta * (0.35 + 1.5 * motor.speed / motor.dive_speed) / pow(plan.hip_height, 0.4)
	# Tourner sur place demande aussi des pas : la vitesse des pieds compte, pas celle du corps.
	var pace := maxf(motor.speed, absf(motor.turn_rate) * plan.hip_height * 0.55)
	pace = maxf(pace, mouth_step.length())
	var walking := pace > 0.12 and not motor.flying and not afloat
	_moving = move_toward(_moving, 1.0 if walking else 0.0, delta * 4.0)
	if not _flying:
		var way := Vector3(sin(motor.heading), 0, cos(motor.heading))
		var grade := minf(absf(_climb(_normals(), way)), 0.6)
		gait.grade = lerpf(gait.grade, grade, 1.0 - exp(-4.0 * delta))
		gait.advance(pace, delta)
	_feel_landing(motor, delta)
	Clock.mark(&"rig.gait")
	_advance_feet(motor, walking, delta)
	Clock.mark(&"rig.feet")
	_advance_supports(motor, delta)
	Clock.mark(&"rig.supports")
	_pose_spine(motor)
	_clear_ground(motor)
	_relieve(motor, walking, delta)
	Clock.mark(&"rig.spine")
	# La tête avant les pattes : pour porter la bouche à sa cible, le tronc peut encore descendre.
	_pose_head(motor, delta)
	_reach_mouth(motor, delta)
	Clock.mark(&"rig.head")
	_pose_legs(delta)
	Clock.mark(&"rig.legs")
	_pose_arms()
	_pose_tail(motor, delta)
	Clock.mark(&"rig.tail")
	_pose_carried(plan.carried, delta)
	Clock.mark(&"rig.carried")
	if not wings.folds.is_empty():
		flesh.follow(pose)
		wings.pose(motor, _turned, pose, flesh, delta)
	_pose_carried(plan.wing_carried, delta)
	Clock.mark(&"rig.wings")
	for i in feet.size():
		for bone in plan.legs[i].bones:
			_load[bone] = feet[i].load
	shown = drive.resolve(plan, pose, _load, delta)
	Clock.mark(&"rig.drive")


## Écart entre la pose d'ici et celle du pont, à la même image (`--rig=both`).
func _compare(twin: Array[Transform3D], motor: Motor, delta: float) -> void:
	var worst := 0.0
	var where := 0
	# Cou, tête, mât et ce qu'ils portent : les coups d'œil sont tirés par deux générateurs.
	var gazing := {}
	for i in plan.bones.size():
		var parent := plan.bones[i].parent
		if i == plan.head or i == plan.mast or i in plan.neck or gazing.has(parent):
			gazing[i] = true
	for i in mini(twin.size(), shown.size()):
		if gazing.has(i):
			continue
		var off := twin[i].origin.distance_to(shown[i].origin)
		if off > worst:
			worst = off
			where = i
	if worst > 0.002:
		var theirs: Dictionary = rust.call("gait")
		print(
			(
				"RIGDIFF bones=%d image=%d dt=%.4f os=%d ecart=%.1f mm ici=%s/%.3f pont=%s/%.3f"
				% [
					shown.size(),
					frames,
					delta,
					where,
					worst * 1000.0,
					gait.name(),
					gait.cycle,
					theirs["name"],
					theirs["cycle"]
				]
			),
			" v=%.2f air=%d vol=%s eau=%s" % [motor.speed, motor.air, motor.flying, motor.swimming]
		)


## Aucune valeur non finie dans ce qui passe d'une image à l'autre.
func _sound() -> bool:
	var sum := _pitch + _roll + _pitch_velocity + _roll_velocity + _bend + _gaze.x + _gaze.y
	for support in _supports:
		sum += support.height + support.velocity + support.ground + support.shock
	for foot in feet:
		sum += foot.spot.length() + foot.hang.length() + foot.heel + foot.curl + foot.flex
	for at in _tail_at:
		sum += at.length()
	return is_finite(sum) and pose[plan.head].is_finite()


## Dernier recours : tout repart de la pose de repos, à la place donnée par la simulation.
func _recover(motor: Motor) -> void:
	for value: String in ["_pitch", "_pitch_velocity", "_roll", "_roll_velocity", "_bend"]:
		set(value, 0.0)
	_velocity = Vector3.ZERO
	_last_velocity = Vector3.ZERO
	_dangle = Vector3.ZERO
	_dangle_rate = Vector3.ZERO
	_gaze = Vector2.ZERO
	_gaze_velocity = Vector2.ZERO
	_sink.fill(0.0)
	_swivel.fill(0.0)
	_reset_sway()
	for i in _supports.size():
		_supports[i] = Support.new()
	_plant(motor)
	for i in _supports.size():
		_supports[i].ground = _ground_under(i, motor)
		_supports[i].height = _supports[i].ground + plan.girdles[i].stand
	_steady_height = _mean_height()
	_pose_spine(motor)
	_pose_rest()
	for k in plan.tail.size():
		_tail_at[k] = motor_point(motor, plan.bones[plan.tail[k]].tail)
		_tail_velocity[k] = Vector3.ZERO
	_tail_root = pose[plan.trunk[0]].origin


## Retour vers `goal` sans dépassement ni cassure de vitesse (ressort critique, solution exacte).
## Rend la valeur puis sa vitesse.
static func _settle(value: float, rate: float, goal: float, w: float, delta: float) -> Vector2:
	var off := value - goal
	var pull := (rate + w * off) * delta
	var fade := exp(-w * delta)
	return Vector2(goal + (off + pull) * fade, (rate - w * pull) * fade)


## Ressort amorti, solution exacte sur la durée du pas : stable à toute taille et à tout pas de
## temps. `w` : fréquence propre (rad/s), bornée pour que le mouvement reste lisible d'une image à
## l'autre ; `damping` : 1 sans rebond. Rend l'écart à la cible puis sa vitesse.
## Scalaire ou vecteur.
static func _spring(off: Variant, rate: Variant, w: float, damping: float, delta: float) -> Array:
	w = minf(w, STEP_LIMIT / delta)
	var decay := w * minf(damping, 0.999)
	var turn := sqrt(w * w - decay * decay)
	var fade := exp(-decay * delta)
	var c := fade * cos(turn * delta)
	var s := fade * sin(turn * delta) / turn
	return [off * (c + decay * s) + rate * s, rate * (c - decay * s) - off * (w * w * s)]


## Le plus grand des deux, arrondi sur `soft` autour de l'égalité.
static func _above(a: float, b: float, soft: float) -> float:
	var near := maxf(soft - absf(a - b), 0.0) / soft
	return maxf(a, b) + near * near * soft * 0.25


## Plafonne en douceur : inchangé sous `from`, jamais au-dessus de `most`.
static func _soft_cap(value: float, from: float, most: float) -> float:
	if value <= from:
		return value
	return from + (most - from) * (1.0 - exp((from - value) / (most - from)))


## Le corps quitte le sol ou le retrouve : la réception fléchit selon la vitesse de chute.
func _feel_landing(motor: Motor, delta: float) -> void:
	_since_landing += delta
	var air := motor.air == Motor.Air.FLIGHT
	if air:
		_fall = maxf(-motor.rise, 0.0)
	elif _aloft and not _flying:
		_brace = clampf(0.08 + 0.05 * _fall / sqrt(plan.hip_height), 0.10, 0.22)
		_since_landing = 0.0
		# Arrivé lancé, il se reçoit sur une diagonale et court déjà sur l'autre.
		var running := plan.girdles.size() == 2 and motor.speed > gait.speed_at(0.15)
		if running:
			gait.cycle = 0.0
		for i in feet.size():
			var leg := plan.legs[i]
			var first := (leg.side > 0) == (leg.girdle == 0)
			feet[i].brief = 0.11 * sqrt(plan.hip_height) * (1.0 + 0.5 * leg.girdle)
			if running and not first:
				feet[i].brief = clampf(0.5 / maxf(gait.frequency, 0.1), 0.12, 0.45)
	_aloft = air


## Enfoncement du tronc après la réception, en part de la hauteur : il descend, puis remonte.
func _bracing() -> float:
	if _since_landing > 2.0:
		return 0.0
	var t := _since_landing / (0.13 * sqrt(plan.hip_height))
	return _brace * t * exp(1.0 - t)


# --- Pieds ---


## Ce que balaie cette paire de pattes.
func _span(pair: int) -> Gait.Span:
	var girdle := plan.girdles[pair]
	var leg := plan.legs[girdle.legs[0]]
	var hip := plan.bones[leg.upper].head
	var span := Gait.Span.new()
	span.reach = leg.stretch
	span.height = girdle.stand - 0.85 * plan.bones[leg.paw].radius_head
	span.spread = absf(leg.contact.x - hip.x) - leg.widen
	span.ahead = leg.contact.z - hip.z
	span.slide = SHOULDER_SLIDE * plan.hip_height if pair > 0 and leg.metapod >= 0 else 0.0
	if leg.metapod >= 0:
		# Un très gros animal marche presque tendu.
		var stout := plan.bones[leg.paw].radius_head / plan.hip_height
		var under := -plan.bones[leg.upper].direction().y
		span.column = smoothstep(0.095, 0.125, stout) * smoothstep(0.5, 0.75, under)
	return span


## Où la patte voudrait se poser, `ahead` secondes plus tard, pour un appui de durée `stance`.
func _home(leg: Plan.Leg, motor: Motor, ahead: float, stance: float) -> Vector3:
	var time := ahead + stance * 0.5
	var local := leg.contact - plan.center
	# Lancé, un corps haut sur pattes ramène ses appuis sous lui.
	if leg.metapod >= 0:
		# Les antérieurs se rapprochent plus que les postérieurs : les pieds d'un même flanc
		# se suivent sur deux voies et ne se heurtent pas sous le ventre.
		local.x *= lerpf(1.0, 0.78, gait.run)
	# Au galop, les postérieurs se posent loin sous le ventre, les antérieurs loin devant.
	var throw := plan.hip_height * (0.28 if leg.girdle == 0 else 0.12)
	local.z += gait.gallop * minf(throw, gait.room(leg.girdle))
	if gait.fitted():
		# En marche, l'appui se centre sous la hanche : la patte balaie autant devant que derrière.
		local.z -= (leg.contact.z - plan.bones[leg.upper].head.z) * gait.centred
	var yaw := motor.heading + motor.turn_rate * time
	var middle := motor.heading + motor.turn_rate * time * 0.5
	var travel := Vector3(sin(middle), 0, cos(middle)) * motor.speed * time
	travel += Vector3(mouth_step.x, 0, mouth_step.y) * time
	var base := Vector3(motor.position.x, 0.0, motor.position.y)
	return base + travel + Basis(Vector3.UP, yaw) * Vector3(local.x, 0, local.z)


## `_home`, ou la place écartée qu'une prise basse donne à ce pied.
func _place_for(foot: Foot, leg: Plan.Leg, motor: Motor, ahead: float, stance: float) -> Vector3:
	if not foot.is_spread():
		return _home(leg, motor, ahead, stance)
	var base := Vector3(motor.position.x, 0.0, motor.position.y)
	return base + Basis(Vector3.UP, motor.heading) * Vector3(foot.spread.x, 0, foot.spread.y)


func _advance_feet(motor: Motor, walking: bool, delta: float) -> void:
	var airborne := 0
	for foot in feet:
		airborne += 0 if foot.planted else 1
	var swing := gait.swing_time()
	var scale := minf(plan.hip_height, 1.0)
	var soon_taut := lerpf(2.0 * delta, TAUT_AHEAD, gait.upright_share())
	_watch_rest(motor, walking, delta)
	if _flying:
		_fly_feet(motor, delta)
		return
	var stray := _most_astray(motor, scale) if not walking and airborne == 0 else -1
	for i in feet.size():
		var foot := feet[i]
		var leg := plan.legs[i]
		var phase := gait.phase(leg.girdle, leg.side)
		if foot.planted:
			var lift := false
			if walking:
				var into := (phase - gait.duty) / (1.0 - gait.duty)
				lift = into > 0.0 and into < 0.6
				# Patte tendue à bout : elle part en avance plutôt que de déraper.
				# Sauf si le pied est devant : le corps s'en rapproche.
				var back := foot.spot - pose[leg.upper].origin
				var behind := back.x * _velocity.x + back.z * _velocity.z <= 0.02
				var late := foot.excess > 0.05 * scale and phase > gait.duty * 0.4
				lift = lift or (foot.excess > 0.015 * scale and behind) or late
				# Presque tendue derrière lui, elle quitte le sol avant que le genou ne claque.
				lift = (
					lift
					or (
						behind
						and foot.flex + foot.flex_rate * soon_taut < TOE_OFF
						# Posé un peu tôt, un pied passe derrière la hanche bien avant la fin.
						and phase > gait.duty * (0.2 if gait.fitted() else 0.55)
					)
				)
			if lift or i == stray:
				_lift(foot, Vector3.ZERO)
				foot.rested = not walking
		elif foot.loose:
			# Retour du vol ou de l'eau : le pied file vers son appui avec sa vitesse acquise.
			_lift(foot, foot.hang_rate + _velocity)
		if not foot.planted:
			if foot.progress == 0.0:
				# Parti avant l'heure, il se pose à l'heure. Au bout d'un pas ordinaire il retomberait dans le temps du
				# lever, qui le relève aussitôt : l'appui suivant serait sauté.
				var late := maxf((1.0 - phase) / (1.0 - gait.duty), 1.0)
				foot.stretch = lerpf(1.0, late, gait.upright_share())
			_swing(foot, leg, motor, swing * foot.stretch if walking else _rest_step(), delta)
		_shape_foot(foot, leg, phase, walking, delta)


## Durée d'un replacement à l'arrêt.
func _rest_step() -> float:
	return 0.42 * sqrt(plan.hip_height)


## Secondes après l'arrêt où les pattes finissent de se replacer, une à une : le temps que chacune
## fasse son pas, après celle qui était en l'air. Ensuite, plus aucune ne bouge.
func _rest_window() -> float:
	return _rest_step() * (plan.legs.size() + 1)


## Compte le temps d'arrêt ; il repart de zéro, et les pattes sont libérées, dès que le corps
## marche, quitte le sol, ou s'est écarté de l'endroit où il s'était arrêté.
func _watch_rest(motor: Motor, walking: bool, delta: float) -> void:
	if plan.legs.is_empty():
		return
	var at := Vector3(motor.position.x, 0.0, motor.position.y)
	var away := at.distance_to(Vector3(_still_at.x, 0.0, _still_at.z))
	var reach := plan.legs[0].reach
	var turned := absf(angle_difference(_still_at.y, motor.heading)) * reach
	if walking or _flying or not (away + turned <= REST_TO * reach):
		_still = 0.0
		_still_at = Vector3(at.x, motor.heading, at.z)
		for foot in feet:
			foot.rested = false
	if not walking and not _flying:
		_still += delta


## La patte la plus mal posée d'un corps arrêté, si elle a de quoi se replacer ; -1 sinon.
func _most_astray(motor: Motor, scale: float) -> int:
	var found := -1
	var worst := 0.0
	for i in feet.size():
		var foot := feet[i]
		var leg := plan.legs[i]
		var home := _place_for(foot, leg, motor, 0.0, 0.0)
		var off := home - foot.spot
		var far := Vector2(off.x, off.z).length() / leg.reach
		if far <= worst or (far <= REST_FROM and foot.excess <= 0.03 * scale):
			continue
		if foot.is_spread() and _squat < 1.0:
			# Le tronc fléchit d'abord : sinon la patte n'irait pas jusqu'à sa place écartée.
			foot.level = foot.spot.y
			var short := _within_reach(foot, leg, motor, 0.0, 0.0) - home
			if Vector2(short.x, short.z).length() > REST_TO * leg.reach:
				continue
		if _may_resettle(foot, leg, motor):
			found = i
			worst = far
	return found


## À l'arrêt, une patte ne se replace qu'une fois, juste après l'arrêt, et seulement si elle y
## gagne : sa place peut être hors de portée (pente, patte étalée), elle s'en approcherait sinon
## sans fin.
func _may_resettle(foot: Foot, leg: Plan.Leg, motor: Motor) -> bool:
	if foot.rested or _still + _rest_step() > _rest_window():
		return false
	foot.level = foot.spot.y
	var gain := _within_reach(foot, leg, motor, 0.0, 0.0) - foot.spot
	return Vector2(gain.x, gain.z).length() > REST_TO * leg.reach


func _lift(foot: Foot, launch: Vector3) -> void:
	foot.planted = false
	foot.loose = false
	foot.from = foot.spot
	foot.launch = launch
	foot.level = foot.spot.y
	foot.progress = 0.0
	foot.clearance = -INF
	foot.excess = 0.0
	foot.flex_from = foot.flex
	foot.flex_push = clampf(foot.flex_rate, -9.0, 9.0)


func _swing(foot: Foot, leg: Plan.Leg, motor: Motor, duration: float, delta: float) -> void:
	if foot.brief > 0.0:
		# Les postérieurs touchent d'abord, les antérieurs juste après.
		duration = foot.brief
	foot.duration = duration
	foot.progress = minf(foot.progress + delta / duration, 1.0)
	var t := foot.progress
	if t < 0.62 or foot.clearance == -INF:
		# Au-delà, l'appui est choisi : le pied n'en change plus à la dernière image.
		var left := (1.0 - t) * duration
		var moves := motor.speed > 0.1 or mouth_step != Vector2.ZERO
		var stance := gait.stance_time() if moves else 0.0
		_cast(foot, _within_reach(foot, leg, motor, left, minf(stance, 2.0)))
		foot.yaw = lerp_angle(
			foot.yaw, motor.heading + motor.turn_rate * left, 1.0 - exp(-13.0 * delta)
		)
	if foot.clearance == -INF:
		# Obstacle entre le départ et l'arrivée : le pied passe par-dessus.
		var probe := Foot.new()
		_cast(probe, foot.from.lerp(foot.goal, 0.55))
		foot.clearance = maxf(probe.goal.y - maxf(foot.from.y, foot.goal.y), 0.0)
	# Le pied part de l'arrêt et y revient : aucune cassure de vitesse au lever ni à la pose, donc
	# aucun à-coup dans le genou.
	var along := smoothstep(0.0, 1.0, pow(t, 0.94))
	var fast := gait.run if gait.fitted() and foot.brief == 0.0 else 0.0
	along = lerpf(along, _fetch(t, RAMP), fast)
	var arc := pow(sin(PI * pow(t, 0.86)), 2.0)
	var lift := plan.hip_height * lerpf(0.11, 0.18, clampf(gait.froude, 0.0, 1.0))
	if gait.upright() and leg.girdle > 0:
		# Au pas et au trot, une patte avant ne se lève pas comme à la course.
		lift = plan.hip_height * lerpf(0.11, 0.18, smoothstep(0.6, 1.2, gait.froude))
	if leg.metapod < 0:
		# Arthropode : pas rasants, un peu plus hauts lancé.
		lift = plan.hip_height * lerpf(0.13, 0.22, smoothstep(0.05, 1.0, gait.froude))
	if foot.brief > 0.0:
		lift = 0.0
	foot.spot = foot.from.lerp(foot.goal, along)
	foot.level = lerpf(foot.level, foot.goal.y, 1.0 - exp(-4.0 * delta / duration))
	var over := lerpf(foot.level, foot.goal.y, smoothstep(0.6, 1.0, t))
	# Une longue foulée traverse la pente : le pied suit le sol, sans retard.
	var follow := 0.0
	if gait.fitted() and foot.brief == 0.0:
		follow = maxf(fast, smoothstep(0.02, 0.1, gait.grade))
	over = lerpf(over, foot.goal.y, follow)
	foot.spot.y = lerpf(foot.from.y, over, along)
	foot.clear = foot.spot.y + arc * (lift * 0.35 + foot.clearance)
	foot.spot.y += arc * (lift * (1.0 + 0.5 * gait.gallop) + foot.clearance)
	# Vitesse acquise au départ, éteinte à l'arrivée (terme de Hermite).
	foot.spot += foot.launch * duration * t * (1.0 - t) * (1.0 - t)
	if gait.gallop > 0.01:
		# Les postérieurs finissent leur ruade derrière, les antérieurs se lancent loin devant.
		var ahead := Vector3(sin(motor.heading), 0, cos(motor.heading))
		var throw := -0.12 * pow(sin(PI * minf(t / 0.7, 1.0)), 2.0) if leg.girdle == 0 else 0.0
		if leg.girdle > 0:
			throw = 0.14 * pow(sin(PI * clampf((t - 0.3) / 0.7, 0.0, 1.0)), 2.0)
		foot.spot += ahead * throw * gait.gallop * (1.0 - fast) * plan.hip_height
		# En plein vol, les pieds quittent franchement le sol avec le corps.
		foot.spot.y += gait.flight() * 0.20 * plan.hip_height * pow(sin(PI * t), 2.0)
	if fast > 0.0:
		var ahead := Vector3(sin(motor.heading), 0, cos(motor.heading))
		var hip := pose[leg.upper].origin + _velocity * delta
		var off := (foot.spot - hip).dot(ahead)
		var half := maxf(0.5 * gait.stride * gait.duty, 0.1 * leg.reach)
		var near := _soft_cap(absf(off), half, ASTRIDE * half) * signf(off)
		var held := fast * smoothstep(0.0, 0.2, t) * (1.0 - smoothstep(0.8, 1.0, t))
		var back := ahead * (near - off) * held
		back.y = _climb(foot.normal, back)
		foot.spot += back
		foot.clear += back.y
	foot.normal = foot.normal.lerp(foot.goal_normal, 1.0 - exp(-12.0 * delta)).normalized()
	if t >= 1.0:
		var way := foot.from.distance_to(foot.goal)
		var brisk := way > STEP_IMPACT * sqrt(Gait.GRAVITY * plan.hip_height) * duration
		# Un pas de marche ou une réception s'entend toujours ; un replacement à l'arrêt, seulement
		# s'il est ample.
		var real := not foot.rested or (way > STEP_WAY * gait.stride and brisk)
		foot.planted = true
		foot.brief = 0.0
		foot.launch = Vector3.ZERO
		foot.spot = foot.goal
		foot.normal = foot.goal_normal
		foot.contact = foot.spot
		steps += 1
		# Le poids arrive : la ceinture encaisse.
		var support := _supports[leg.girdle]
		var fresh := smoothstep(0.0, 0.4, _since_landing)
		support.shock += fresh * 0.12 * sqrt(plan.hip_height) * (0.6 + minf(gait.froude, 2.0))
		if real:
			footfall_leg = feet.find(foot)
			footfall.emit(foot.spot, foot.normal, foot.yaw, plan.bones[leg.paw].radius_head)


## De combien monte un sol de normale `normal` sur ce trajet à plat.
static func _climb(normal: Vector3, way: Vector3) -> float:
	return -(normal.x * way.x + normal.z * way.z) / maxf(normal.y, 0.2)


## De 0 à 1 à vitesse constante, sauf une rampe de `ramp` à chaque bout.
static func _fetch(t: float, ramp: float) -> float:
	var from := t if t < 0.5 else 1.0 - t
	var part := (from - 0.5 * ramp) / (1.0 - ramp)
	if from < ramp:
		part = from * from / (2.0 * ramp * (1.0 - ramp))
	return part if t < 0.5 else 1.0 - part


## Même point, ramené à ce que la patte pourra toucher en arrivant (descente, virage serré).
func _within_reach(foot: Foot, leg: Plan.Leg, motor: Motor, ahead: float, stance: float) -> Vector3:
	var at := _place_for(foot, leg, motor, ahead, stance)
	var hip := pose[leg.upper].origin + _velocity * ahead
	var drop := pose[leg.upper].origin.y - foot.level
	var span := Vector2(at.x - hip.x, at.z - hip.z)
	var most := sqrt(
		maxf(pow(leg.safe_reach * 0.93, 2.0) - drop * drop, 0.01 * leg.reach * leg.reach)
	)
	if gait.fitted():
		# Hanche au-dessus de son propre sol ; le pied se pose devant, plus bas en descente.
		var now := pose[leg.upper].origin
		var last := foot.spot if foot.planted else foot.from
		var high := now.y - last.y - _climb(foot.normal, now - last)
		high -= 0.85 * plan.bones[leg.paw].radius_head
		var fall := -_climb(foot.normal, Vector3(span.x, 0, span.y).normalized())
		most = maxf(
			Gait.Span.farthest(leg.stretch * leg.stretch, high, fall), 0.1 * leg.reach
		)
	span = span.limit_length(most)
	return Vector3(hip.x + span.x, at.y, hip.z + span.y)


## Sans appui, le pied se place depuis la hanche : il suit le corps sans traîner derrière lui.
## Saut : la patte pousse jusqu'à l'extension, se replie, puis cherche le sol. Vol porté : elle
## traîne le long du ventre et ne sort que dans la dernière demi-seconde.
func _fly_feet(motor: Motor, delta: float) -> void:
	var fall := motor.height - motor.floor_height
	var left := (motor.rise + sqrt(maxf(motor.rise * motor.rise + 19.62 * fall, 0.0))) / 9.81
	var open := 1.0 - smoothstep(0.06, 0.26, left)
	var afloat := motor.swimming or motor.under
	if motor.flying:
		left = motor.altitude / maxf(-motor.rise, 0.05)
		open = 1.0 - smoothstep(0.16, 0.55, left)
		_reach_out = lerpf(_reach_out, open, 1.0 - exp(-14.0 * delta))
		open = _reach_out
	elif afloat:
		open = 0.0
	if not motor.flying:
		_reach_out = 0.0
	_swing_loose(motor, delta)
	var trail := motor.flying or afloat
	var w := (15.0 if trail else 21.0) / pow(plan.hip_height, 0.4)
	for i in feet.size():
		var foot := feet[i]
		var leg := plan.legs[i]
		var hip := pose[leg.upper].origin
		if foot.planted and foot.excess <= 0.0 and motor.rise > motor.jump_speed * 0.55:
			_bend_foot(foot, 0.9, foot.curl, delta)
			continue
		if not foot.loose:
			foot.planted = false
			foot.excess = 0.0
			foot.loose = true
			foot.hang = foot.spot - hip
			foot.hang_rate = -_velocity
		var goal := _home(leg, motor, lerpf(-0.05, 0.06, open), 0.0) - hip
		goal.y = -plan.girdles[leg.girdle].stand * lerpf(0.60, 0.94, open)
		if trail:
			goal = _loose_leg(leg, motor, afloat, open)
			goal += _dangle * leg.reach * (1.0 - open) * (1.0 if leg.girdle == 0 else 0.6)
		for axis in 3:
			var eased := _settle(foot.hang[axis], foot.hang_rate[axis], goal[axis], w, delta)
			foot.hang[axis] = eased.x
			foot.hang_rate[axis] = eased.y
		foot.spot = hip + foot.hang
		if afloat or _high_above(motor):
			foot.goal = foot.spot
			foot.goal_normal = Vector3.UP
		else:
			_cast(foot, foot.spot)
			if foot.spot.y < foot.goal.y:
				foot.spot.y = foot.goal.y
				foot.hang.y = foot.spot.y - hip.y
		var tucked := 1.0 - open
		var settle := 1.0 - exp(-9.0 * delta)
		foot.normal = foot.normal.lerp(Vector3.UP, settle).normalized()
		foot.yaw = lerp_angle(foot.yaw, motor.heading, 1.0 - exp(-13.0 * delta))
		foot.tilt = foot.tilt.lerp(Vector2(_pitch, _roll) * (tucked if trail else 0.0), settle)
		if motor.flying:
			# Pied allongé vers l'arrière, dans le prolongement de la jambe.
			_bend_foot(foot, lerpf(0.0, 1.35, tucked), lerpf(-0.25, 2.75, tucked), delta)
		elif afloat:
			_paddle_foot(foot, leg, delta)
		else:
			_bend_foot(foot, lerpf(0.0, 0.8, tucked), lerpf(0.0, 0.9, tucked), delta)
		foot.load = lerpf(foot.load, 0.0, 1.0 - exp(-14.0 * delta))


## En vol, le sol est hors de portée des pattes : plus de `AIRBORNE_HIPS` hauteurs de hanche, et
## encore plus de `LANDING_S` secondes avant de le toucher.
func _high_above(motor: Motor) -> bool:
	if not motor.flying or motor.altitude <= AIRBORNE_HIPS * plan.hip_height:
		return false
	return motor.altitude > LANDING_S * -motor.rise


## Ce que les à-coups du corps donnent aux pattes libres, en part de leur longueur : elles
## restent en arrière quand il accélère, descendent quand il monte.
func _swing_loose(motor: Motor, delta: float) -> void:
	var whole := Vector3(_velocity.x, motor.rise, _velocity.z)
	var push := ((whole - _last_velocity) / delta).limit_length(14.0)
	_last_velocity = whole
	# Chaque battement secoue aussi le tronc.
	push.y += 5.0 * wings.opened() * motor.flap * cos(TAU * motor.beat)
	var w := 8.0 / sqrt(plan.hip_height)
	var hung := -push * 0.55 / (w * w)
	var eased := _spring(_dangle - hung, _dangle_rate, w, 0.35, delta)
	_dangle = (hung + eased[0] as Vector3).limit_length(0.12)
	_dangle_rate = eased[1]


## Patte sans appui, depuis la hanche : traînée sous le ventre en vol, elle rame dans l'eau.
func _loose_leg(leg: Plan.Leg, motor: Motor, afloat: bool, open: float) -> Vector3:
	var stand := plan.girdles[leg.girdle].stand
	var out := leg.contact.x - plan.bones[leg.upper].head.x
	# Postérieurs presque allongés sous la queue, antérieurs couchés contre la poitrine.
	var local := Vector3(out * 0.35, -0.14 * leg.reach, -0.80 * leg.reach)
	if leg.girdle > 0:
		local = Vector3(out * 0.60, -0.30 * leg.reach, -0.64 * leg.reach)
	if afloat:
		var phase := _paddle_phase(leg)
		if _sinuous < 0.5:
			# La rame pousse en arrière patte basse et ouverte, puis revient pliée sous le ventre.
			var back := maxf(sin(phase), 0.0) - 0.75 * maxf(-sin(phase), 0.0)
			local = Vector3(out + 0.05 * stand, -_paddle_depth(leg, motor, out), 0.04 * stand)
			local.z += 0.40 * cos(phase) * stand
			local.y -= 0.18 * back * stand
		else:
			# Qui nage de la queue range ses pattes le long du corps ; elles ne font que frémir.
			# Presque tendues et plus basses que la hanche : pliées, leurs genoux sortiraient de l'eau.
			local = Vector3(out * 0.45, -0.30 * stand, -0.90 * leg.reach)
			local.y += 0.05 * cos(phase) * stand
	var body := Basis(Vector3.RIGHT, _pitch) * Basis(Vector3.BACK, _roll)
	var reaching := Vector3(out, -0.92 * stand, 0.20 * stand)
	var turned := (body * local).lerp(reaching, open)
	# Du ventre vers l'avant, le pied passe par le bas, en arc.
	turned.y -= 0.10 * stand * sin(PI * open)
	return Basis(Vector3.UP, motor.heading) * turned


## À quelle profondeur sous la hanche le pied rame. Une patte étalée, bien plus longue que le corps
## n'est haut, s'étend sous le corps au lieu d'arquer le genou hors de l'eau, mais jamais dans le fond.
func _paddle_depth(leg: Plan.Leg, motor: Motor, out: float) -> float:
	var stand := plan.girdles[leg.girdle].stand
	var free := maxf(motor.height - motor.floor_height, 0.0)
	var long := PADDLE_REACH * leg.reach
	var low := sqrt(maxf(long * long - out * out, 0.0))
	return clampf(low, 0.66 * stand, 0.66 * stand + free)


## Phase de rame d'une patte : de 0 à PI elle pousse, puis elle revient.
func _paddle_phase(leg: Plan.Leg) -> float:
	return TAU * (_stroke * 1.2 + (0.5 if leg.side > 0 else 0.0) + 0.25 * leg.girdle)


## Pied à plat contre l'eau quand il pousse, replié quand il revient ; allongé s'il ne rame pas.
func _paddle_foot(foot: Foot, leg: Plan.Leg, delta: float) -> void:
	if _sinuous > 0.5:
		_bend_foot(foot, 1.35, 2.75, delta)
		return
	var push := 0.5 + 0.5 * sin(_paddle_phase(leg))
	_bend_foot(foot, lerpf(0.95, 0.35, push), lerpf(1.7, 0.5, push), delta)


func _bend_foot(foot: Foot, heel: float, curl: float, delta: float) -> void:
	var w := 34.0 / pow(plan.hip_height, 0.4)
	var eased := _settle(foot.heel, foot.heel_rate, heel, w, delta)
	foot.heel = eased.x
	foot.heel_rate = eased.y
	eased = _settle(foot.curl, foot.curl_rate, curl, w, delta)
	foot.curl = eased.x
	foot.curl_rate = eased.y


func _shape_foot(foot: Foot, leg: Plan.Leg, phase: float, walking: bool, delta: float) -> void:
	var heel := 0.0
	var curl := 0.0
	var load := 1.0
	if not foot.planted:
		var t := foot.progress
		heel = lerpf(0.72, 1.05, smoothstep(0.0, 0.35, t)) * (1.0 - smoothstep(0.42, 0.92, t))
		curl = lerpf(0.5, 1.15, smoothstep(0.0, 0.25, t)) * (1.0 - smoothstep(0.35, 0.8, t))
		curl -= 0.22 * smoothstep(0.6, 0.85, t) * (1.0 - smoothstep(0.93, 1.0, t))
		load = 0.0
	elif walking:
		var s := clampf(phase / gait.duty, 0.0, 1.0) if phase < gait.duty else 1.0
		# Le talon se lève avant le départ : le genou commence à plier pied encore au sol.
		heel = 0.72 * smoothstep(0.45, 1.0, s) - 0.10 * (1.0 - smoothstep(0.0, 0.25, s))
		load = sin(PI * clampf(s, 0.04, 0.96))
	else:
		# Au repos, la patte déchargée se détend : talon levé, bout du pied au sol.
		var spare := smoothstep(0.35, 0.9, -_lean * leg.side) * (1.0 - _moving)
		load = 1.0 - 0.8 * spare
		heel = 0.34 * spare if leg.girdle == 0 and plan.legs.size() == 4 else 0.0
	var small := 0.35 if leg.metapod < 0 else 1.0
	# Le poignet plie moins que le jarret : la patte avant reste une colonne sous l'épaule.
	if leg.girdle > 0 and leg.metapod >= 0:
		heel *= 0.65
	if foot.brief > 0.0:
		heel = 0.0
		curl = -0.15
	_bend_foot(foot, heel * small, curl * small, delta)
	foot.tilt *= exp(-14.0 * delta)
	foot.load = lerpf(foot.load, load, 1.0 - exp(-14.0 * delta))


## Un rayon vers le sol part d'autant au-dessus du corps et finit d'autant au-dessous, en mètres :
## plus que tout relief. Parti du corps, il commençait sous une pente raide et touchait le plan
## d'eau ; trop court, il manquait la descente. En l'air, il s'arrête à portée de pattes. Un toit
## solide sort du masque de ces rayons.
const CAST_REACH := 100.0
## D'où partent les premiers rayons d'un corps qui n'a pas encore de hauteur (m), et portée, dans les
## deux sens, de celui qui cherche le sol quand ils le manquent : plus que tout relief du monde.
const BIRTH_TOP := 40.0
const SKY_REACH := 9000.0


## Pose tous les pieds sans rien savoir de la hauteur du sol : naissance, déplacement, `_recover`.
## Tant qu'aucun sol n'est là (terrain pas encore chargé), `_landed` reste faux et chaque image cherche.
func _plant(motor: Motor) -> void:
	_landed = _plant_from(motor, BIRTH_TOP)
	if _landed:
		return
	var tall := _find_ground(motor)
	if is_finite(tall):
		_plant_from(motor, tall)
		_landed = true


## Vrai si chaque pied a trouvé le sol.
func _plant_from(motor: Motor, top: float) -> bool:
	var whole := true
	for i in feet.size():
		var foot := Foot.new()
		foot.yaw = motor.heading
		whole = _cast(foot, _home(plan.legs[i], motor, 0.0, 0.0), top) and whole
		foot.spot = foot.goal
		foot.normal = foot.goal_normal
		foot.contact = foot.spot
		feet[i] = foot
	return whole


## Hauteur du sol sous le corps, si loin qu'il soit ; `INF` s'il n'y en a pas.
func _find_ground(motor: Motor) -> float:
	_ray.from = Vector3(motor.position.x, BIRTH_TOP + SKY_REACH, motor.position.y)
	_ray.to = Vector3(motor.position.x, BIRTH_TOP - SKY_REACH, motor.position.y)
	var hit := space.intersect_ray(_ray)
	if trace:
		trace.cast(_ray.from, _ray.to, hit)
	return hit.position.y if hit else INF


## `top` : hauteur d'où chercher, celle du corps par défaut. Vrai si le rayon a touché.
func _cast(foot: Foot, at: Vector3, top := _mean_height()) -> bool:
	_ray.from = Vector3(at.x, top + CAST_REACH, at.z)
	_ray.to = Vector3(at.x, top - (4.0 * plan.hip_height if _flying else CAST_REACH), at.z)
	var hit := space.intersect_ray(_ray)
	if trace:
		trace.cast(_ray.from, _ray.to, hit)
	foot.goal = hit.position if hit else Vector3(at.x, top - plan.hip_height, at.z)
	# Un rayon parti de l'intérieur d'un volume rend une normale nulle : on la remplace.
	var sound := hit and (hit.normal as Vector3).length_squared() > 0.5
	foot.goal_normal = hit.normal if sound else Vector3.UP
	return not hit.is_empty()


# --- Corps ---


func _mean_height() -> float:
	var sum := 0.0
	for support in _supports:
		sum += support.height
	return sum / maxi(_supports.size(), 1)


## Normale moyenne du sol sous les pieds.
func _normals() -> Vector3:
	var sum := Vector3.ZERO
	for foot in feet:
		sum += foot.normal
	return sum.normalized()


func _ground_under(index: int, motor: Motor) -> float:
	var sum := 0.0
	var legs := plan.girdles[index].legs
	for i in legs:
		sum += _floor_under(i, motor) / legs.size()
	return sum


## Sol que cette patte connaît, sous sa hanche. En marche sur une pente, un pied se pose loin
## devant, donc plus bas ou plus haut : le tronc ne doit pas y aller d'avance.
func _floor_under(index: int, motor: Motor) -> float:
	var foot := feet[index]
	var floor_height := foot.spot.y if foot.planted else foot.goal.y
	if not gait.fitted():
		return floor_height
	var hip := motor_point(motor, plan.bones[plan.legs[index].upper].head)
	var below := foot.spot.y + _climb(foot.normal, hip - foot.spot)
	if not foot.planted:
		var way := foot.goal - foot.from
		var off := hip - foot.from
		var at := (off.x * way.x + off.z * way.z) / maxf(way.x * way.x + way.z * way.z, 1e-6)
		below = lerpf(foot.from.y, foot.goal.y, clampf(at, 0.0, 1.0))
	return lerpf(floor_height, below, gait.centred)


func _advance_supports(motor: Motor, delta: float) -> void:
	var stiffness := 13.0 / pow(plan.hip_height, 0.4)
	if motor.air == Motor.Air.COIL:
		stiffness *= 1.7
	var blend := 1.0 - exp(-10.0 * delta)
	if _flying:
		_fly_supports(motor, delta)
		return
	var coil := smoothstep(0.0, 0.7, motor.coil) if motor.air == Motor.Air.COIL else 0.0
	_shift_weight(delta)
	# Pattes écartées, pour une prise basse ou de nature, le corps se porte au-dessus de sa cible au lieu de se balancer.
	var aside := 0.0
	if _over > 0.0 and mouth_target.is_finite():
		aside = _aside(motor, mouth_target)
	var squat := smoothstep(0.0, 1.0, _squat)
	# Le sol lissé traînerait derrière une pente prise vite : il avance avec elle.
	var rising := _climb(_normals(), _velocity) * gait.centred if gait.fitted() else 0.0
	for i in _supports.size():
		var support := _supports[i]
		var girdle := plan.girdles[i]
		var before := support.ground
		support.ground += rising * delta
		support.ground = lerpf(support.ground, _ground_under(i, motor), 1.0 - exp(-9.0 * delta))
		support.ground_velocity = lerpf(
			support.ground_velocity, (support.ground - before) / delta, blend
		)
		var carried := 0.0
		var vault := 0.0
		var excess := 0.0
		var lean := 0.0
		var twist := 0.0
		var height := girdle.stand
		var ceiling := INF
		var room := INF
		for k in girdle.legs:
			var foot := feet[k]
			var side := plan.legs[k].side
			var phase := gait.phase(i, side)
			carried += foot.load
			lean += side * foot.load
			twist -= side * cos(TAU * phase) * _moving
			excess = maxf(excess, foot.excess)
			# Pendule inversé : au pas, le corps culmine quand la patte est verticale.
			var joint := plan.bones[plan.legs[k].upper].head
			if gait.fitted():
				joint += _shoulder_slide(plan.legs[k], foot)
			var hip := motor_point(motor, joint)
			var out := Vector2(hip.x - foot.spot.x, hip.z - foot.spot.z).length()
			var low := support.ground + (1.0 - REST_SINK) * height - foot.spot.y
			room = minf(room, _sway_room(plan.legs[k], out, low))
			out = maxf(out - _rest_offset(plan.legs[k]), 0.0)
			if foot.planted:
				# Hauteur au-delà de laquelle cette patte serait tendue à bout.
				var limit := plan.legs[k].stretch if gait.fitted() else plan.legs[k].safe_reach
				# Cette portée va jusqu'à l'articulation des doigts, au-dessus de l'appui.
				var sole := (
					0.85 * plan.bones[plan.legs[k].paw].radius_head if gait.fitted() else 0.0
				)
				# Un peu en avance : le corps descend avant que la patte arrière ne se tende, mais
				# pas pour une patte vers laquelle il avance.
				var soon := Vector2(_velocity.x, _velocity.z) * 0.07
				soon = soon.limit_length(0.10 * plan.hip_height)
				var flat := (Vector2(hip.x - foot.spot.x, hip.z - foot.spot.z) + soon).length()
				ceiling = minf(
					ceiling,
					foot.spot.y + sole + sqrt(maxf(limit * limit - flat * flat, 0.01 * limit * limit))
				)
			vault += (
				foot.load
				* (sqrt(maxf(height * height - out * out, 0.01 * height * height)) - height)
			)
		vault *= 0.55 / maxf(carried, 0.6)
		# À la course, c'est l'inverse : la patte se comprime, le corps est au plus bas à l'appui.
		var bounce := 0.075 * height * (0.55 - minf(carried, 1.2))
		var breath := sin(_time * 1.7) * 0.004 * height
		var crouch := lerpf(0.985, 0.95, clampf(gait.froude * 0.6, 0.0, 1.0))
		crouch = minf(crouch, gait.low if gait.fitted() else gait.low + 0.07)
		if gait.sprawled():
			# Arthropode : haut sur ses pattes, sinon les coudes dépassent du dos en boules.
			crouch = lerpf(0.96, 1.08, smoothstep(0.05, 0.9, gait.froude))
		var goal := support.ground + height * crouch + breath - excess * 1.2
		goal += lerpf(vault, bounce, gait.run)
		goal -= (coil * 0.32 + _bracing()) * height
		goal -= squat * (0.08 if i == 0 else 0.16) * height
		goal = maxf(minf(goal, ceiling), support.ground + height * lerpf(0.70, 0.52, coil))
		# Après une réception, les pattes amortissent sans rebond.
		var damping := lerpf(1.0, 0.62, smoothstep(0.35, 0.8, _since_landing))
		var blow := support.shock * (1.0 - exp(-26.0 * delta))
		support.shock -= blow
		# L'amortisseur suit le sol : à vitesse de sol égale, le corps ne traîne pas derrière.
		var lead := 2.0 * damping * support.ground_velocity / stiffness
		var eased := _spring(
			support.height - goal - lead, support.velocity, stiffness, damping, delta
		)
		support.height = goal + lead + eased[0]
		support.velocity = eased[1] - blow
		var width := absf(plan.legs[girdle.legs[0]].contact.x)
		support.yaw = lerpf(support.yaw, twist * 0.5 * 0.20, blend)
		support.roll = lerpf(support.roll, clampf(lean, -1.0, 1.0) * 0.085, blend)
		# Au repos, le poids passe lentement d'un côté à l'autre.
		var idle := _lean * width * 0.30 * (1.0 - _moving) * (1.0 if i == 0 else 0.6)
		var sway := lean * width * 0.16 * (1.0 - 0.6 * gait.run) + idle
		sway = lerpf(sway, aside, _over)
		if _still > 0.0:
			sway = clampf(sway, -room, room)
		support.sway = lerpf(support.sway, sway, blend)
	_advance_attitude(motor, delta)
	_steady_height = lerpf(_steady_height, _mean_height(), 1.0 - exp(-4.0 * delta))


## Au repos, le poids passe d'un côté à l'autre et y reste un moment, comme un animal debout.
func _shift_weight(delta: float) -> void:
	var goal := tanh(3.0 * sin(_time * 0.55 + 0.8 * sin(_time * 0.23))) * (1.0 - _moving)
	_lean = lerpf(_lean, goal, 1.0 - exp(-2.2 * delta))


## Le corps suit la parabole de la simulation ; les ceintures finissent de s'étendre.
func _fly_supports(motor: Motor, delta: float) -> void:
	for i in _supports.size():
		var support := _supports[i]
		var goal := motor.height + plan.girdles[i].stand
		var eased := _spring(
			support.height - goal, support.velocity - motor.rise, 13.0, 0.77, delta
		)
		support.height = goal + eased[0]
		support.velocity = eased[1] + motor.rise
		support.ground = motor.height
		support.ground_velocity = 0.0
		support.yaw = lerpf(support.yaw, 0.0, 1.0 - exp(-6.0 * delta))
		support.roll = lerpf(support.roll, 0.0, 1.0 - exp(-6.0 * delta))
	var w := 8.0 / sqrt(plan.hip_height)
	var goal_pitch := clampf(-motor.rise * 0.085, -0.34, 0.26)
	var goal_roll := 0.0
	if motor.flying:
		goal_pitch = -motor.pitch
		goal_roll = -motor.bank
	elif motor.swimming or motor.under:
		goal_pitch = -motor.pitch + 0.03 * sin(TAU * _stroke)
		goal_roll = clampf(-motor.turn_rate * 0.4, -0.7, 0.7)
	_bend = lerpf(_bend, clampf(motor.turn_rate * 0.45, -0.6, 0.6) * _wet, 1.0 - exp(-5.0 * delta))
	var nod := _spring(_pitch - goal_pitch, _pitch_velocity, w, 0.8, delta)
	_pitch = goal_pitch + nod[0]
	_pitch_velocity = nod[1]
	_roll = lerpf(_roll, goal_roll, 1.0 - exp(-(9.0 if motor.flying else 4.0) * delta))
	_steady_height = lerpf(_steady_height, _mean_height(), 1.0 - exp(-9.0 * delta))


func _rest_offset(leg: Plan.Leg) -> float:
	var hip := plan.bones[leg.upper].head
	return Vector2(hip.x - leg.contact.x, hip.z - leg.contact.z).length()


## Ce dont la hanche, à `flat` du pied à plat, peut s'écarter à l'arrêt sans tendre la patte à
## bout : presque rien pour une patte étalée ou en contrebas, dont le pied serait tiré.
func _sway_room(leg: Plan.Leg, flat: float, low: float) -> float:
	low = maxf(low, 0.0)
	return maxf(sqrt(maxf(leg.safe_reach * leg.safe_reach - low * low, 0.0)) - flat, 0.0)


func _advance_attitude(motor: Motor, delta: float) -> void:
	# Pente et dévers lus sur les pieds, jamais sur le terrain directement.
	var right := 0.0
	var left := 0.0
	var width := 0.0
	for i in feet.size():
		var height := _floor_under(i, motor)
		if plan.legs[i].side > 0:
			left += height
		else:
			right += height
		width += absf(plan.legs[i].contact.x) * 2.0
	var tilt := atan2((left - right) * 2.0, width) if width > 0.0 else 0.0
	_ground_roll = lerpf(_ground_roll, clampf(tilt, -0.5, 0.5), 1.0 - exp(-5.0 * delta))
	var bank := atan(motor.speed * motor.turn_rate / Gait.GRAVITY)
	var goal_roll := _ground_roll * 0.42 - bank * 0.85
	var goal_pitch := clampf(-motor.acceleration * 0.022, -0.09, 0.13)
	if _supports.size() > 1:
		var last := _supports.size() - 1
		var rest := plan.girdles[last].stand - plan.girdles[0].stand
		var rise := _supports[last].height - _supports[0].height - rest
		goal_pitch -= atan2(rise, plan.footing())
	else:
		# Un bipède se penche dans l'effort et hoche à chaque pas.
		goal_pitch += 0.10 * gait.run + 0.03 * sin(2.0 * TAU * gait.cycle) * _moving
	var w := 11.0 / sqrt(plan.hip_height)
	var nod := _spring(_pitch - goal_pitch, _pitch_velocity, w, 0.7, delta)
	_pitch = goal_pitch + nod[0]
	_pitch_velocity = nod[1]
	var list := _spring(_roll - goal_roll, _roll_velocity, w, 0.7, delta)
	_roll = goal_roll + list[0]
	_roll_velocity = list[1]
	# Le corps se courbe dans le virage, comme un quadrupède qui tourne.
	var length := plan.bones[plan.trunk[-1]].tail.z - plan.bones[plan.trunk[0]].head.z
	var curve := motor.turn_rate / maxf(motor.speed, 0.9) * length
	_bend = lerpf(_bend, clampf(curve, -0.6, 0.6) * 0.6, 1.0 - exp(-5.0 * delta))


## Orientation du corps à la cote `z` du repos : les ceintures imposent, la colonne interpole.
func _twist_at(z: float) -> Vector3:
	var first := plan.girdles[0].point.z
	var last := plan.girdles[-1].point.z
	var yaw := _supports[0].yaw
	var roll := _supports[0].roll
	var along := 0.0
	if _supports.size() > 1:
		var at := clampf((z - first) / (last - first), 0.0, 1.0) * (_supports.size() - 1)
		var i := mini(int(at), _supports.size() - 2)
		var t := smoothstep(0.0, 1.0, at - i)
		yaw = lerpf(_supports[i].yaw, _supports[i + 1].yaw, t)
		roll = lerpf(_supports[i].roll, _supports[i + 1].roll, t)
		along = clampf((z - first) / (last - first), -0.4, 1.4) - 0.5
	# Au galop la colonne se ferme quand les postérieurs passent sous le corps, puis se détend.
	var flex := gait.gallop * 0.52 * cos(TAU * (gait.cycle - 0.93)) * _moving
	# Au pas, le dos ondule aussi de haut en bas : une vague par appui, de la croupe au garrot.
	var wave := sin(2.0 * TAU * gait.cycle - along * 3.4) * 0.055 * _moving * (1.0 - gait.gallop)
	flex += wave * (0.0 if _supports.size() < 2 else 2.0)
	yaw += sin(TAU * gait.cycle - along * 3.0) * 0.05 * _moving * (1.0 - gait.gallop)
	# Dans l'eau, une onde de côté descend la colonne et grandit vers la queue.
	yaw += _wet * _sinuous * 0.24 * (0.55 - 0.6 * along) * sin(TAU * _stroke + along * 2.4)
	return Vector3(along * flex, yaw + along * _bend, roll)


func _pose_spine(motor: Motor) -> void:
	var middle := Vector3.ZERO
	# Galop : le corps bascule d'un train sur l'autre et s'élève quand plus aucun pied ne porte.
	var rock := 0.0 if _flying else -0.09 * gait.gallop * cos(TAU * (gait.cycle - 0.20)) * _moving
	var soar := 0.0 if _flying else gait.flight() * 0.10 * plan.hip_height * _moving
	# Le corps monte quand les voiles descendent.
	soar -= 0.10 * plan.hip_height * wings.opened() * motor.flap * cos(TAU * motor.beat)
	for i in plan.trunk:
		var bone := plan.bones[i]
		var middle_z := (bone.head.z + bone.tail.z) * 0.5
		var twist := _twist_at(middle_z)
		_turned[i] = (
			Basis(Vector3.UP, motor.heading + twist.y)
			* Basis(Vector3.RIGHT, _pitch + rock + twist.x - _crested(middle_z))
			* Basis(Vector3.BACK, _roll + twist.z)
		)
		var at := Vector3.ZERO
		if i != plan.trunk[0]:
			at = _carried(bone.parent, bone.head)
		pose[i] = Transform3D(_turned[i] * bone.rest.basis, at)
	var sway := 0.0
	for g in plan.girdles.size():
		middle += _carried(plan.girdles[g].bone, plan.girdles[g].point) / plan.girdles.size()
		sway += _supports[g].sway / plan.girdles.size()
	var goal := Vector3(motor.position.x, _mean_height() + soar, motor.position.y)
	goal += Basis(Vector3.UP, motor.heading) * Vector3(sway, 0, 0)
	for i in plan.trunk:
		pose[i].origin += goal - middle


## Le bassin ne passe jamais sous le relief : lancé dans une pente raide ou contre une marche, le
## corps suit ses pieds avec un temps de retard. Un saut aussi peut rencontrer la pente ; ni la nage
## ni le vol ailé.
func _clear_ground(motor: Motor) -> void:
	if motor.swimming or motor.under or motor.flying:
		return
	var hips := pose[plan.trunk[0]].origin
	var under := Foot.new()
	_cast(under, hips)
	var lift := under.goal.y + 0.1 * plan.hip_height - hips.y
	if lift > 0.0:
		for i in plan.trunk:
			pose[i].origin.y += lift


## Avant la première image calculée, tout ce que porte la colonne est à sa place de repos : un corps
## montré sans avoir encore bougé ne laisse aucun os à l'origine du monde.
func _pose_rest() -> void:
	for i in plan.bones.size():
		var bone := plan.bones[i]
		if not plan.trunk.has(i):
			_turned[i] = _turned[bone.parent]
			pose[i] = Transform3D(_turned[i] * bone.rest.basis, _carried(bone.parent, bone.head))


## Point du repos `rest`, porté par l'os `bone` déjà posé.
func _carried(bone: int, rest: Vector3) -> Vector3:
	return pose[bone].origin + _turned[bone] * (rest - plan.bones[bone].head)


# --- Membres ---


## Hanche ou épaule d'une patte, bassin ou omoplate posé au passage.
func _hip(leg: Plan.Leg, foot: Foot) -> Vector3:
	var base := _turned[leg.trunk]
	var hip := _carried(leg.trunk, plan.bones[leg.upper].head) + base * _shoulder_slide(leg, foot)
	if leg.root >= 0:
		# Le bassin suit la colonne ; l'omoplate pivote pour suivre l'épaule qui glisse.
		var hinge := plan.bones[leg.root]
		var socket := _carried(leg.trunk, hinge.head)
		var rest_way := base * hinge.direction()
		var swing := Basis(Quaternion(rest_way, (hip - socket).normalized()))
		_turned[leg.root] = swing * base
		pose[leg.root] = Transform3D(_turned[leg.root] * hinge.rest.basis, socket)
		hip = _carried(leg.root, hinge.tail)
	return hip


## Cheville voulue pour un pied dont les doigts s'articulent en `ball`.
func _ankle(leg: Plan.Leg, foot: Foot, hip: Vector3, ball: Vector3) -> Vector3:
	if leg.metapod < 0:
		return ball
	var whole := plan.bones[leg.upper].length() + plan.bones[leg.lower].length()
	var shank := plan.bones[leg.metapod]
	var up := shank.head - shank.tail
	var ankle := ball + _foot_frame(foot) * Basis(Vector3.RIGHT, foot.heel) * up
	var far_off := ankle.distance_to(hip)
	var wanted := _soft_cap(far_off, whole * TAUT_FROM, whole * TAUT)
	if far_off > wanted:
		# Près de l'extension, le métapode se redresse vers la hanche, juste ce qu'il faut : le
		# talon se lève, le genou garde sa réserve. L'appui, lui, ne bouge pas.
		var leaned := (ankle - ball).normalized()
		var straight := (hip - ball).normalized()
		var near := 0.0
		var far := 1.0
		for k in 13:
			var half := (near + far) * 0.5
			ankle = ball + leaned.slerp(straight, half) * up.length()
			if ankle.distance_to(hip) > wanted:
				near = half
			else:
				far = half
	return ankle


## Orientation du pied : son cap, et l'inclinaison du corps quand rien ne porte.
func _foot_frame(foot: Foot) -> Basis:
	return (
		Basis(Vector3.UP, foot.yaw)
		* Basis(Vector3.RIGHT, foot.tilt.x)
		* Basis(Vector3.BACK, foot.tilt.y)
	)


func _ball(leg: Plan.Leg, foot: Foot) -> Vector3:
	return foot.spot + foot.normal * plan.bones[leg.paw].radius_head * 0.85


## Une patte portante ne s'étire pas et ne glisse pas : la ceinture descend un peu vers elle. Si
## cela ne suffit pas, le pied se lève tout de suite ; à l'arrêt, seulement s'il a le droit de se
## replacer et qu'aucun autre n'est en l'air.
func _relieve(motor: Motor, walking: bool, delta: float) -> void:
	var need := PackedFloat32Array()
	need.resize(_supports.size())
	# Lancé, une patte à bout de course décolle : le tronc ne plonge pas pour elle.
	var cap := lerpf(0.11, 0.03, smoothstep(0.3, 1.5, gait.froude)) * plan.hip_height
	if not walking:
		cap = REST_SINK * plan.hip_height
	var all_down := feet.all(func(foot: Foot) -> bool: return foot.planted)
	if not _flying:
		for i in feet.size():
			var foot := feet[i]
			var leg := plan.legs[i]
			if not foot.planted:
				continue
			var hip := _hip(leg, foot)
			var ankle := _ankle(leg, foot, hip, _ball(leg, foot))
			var most := (plan.bones[leg.upper].length() + plan.bones[leg.lower].length()) * 0.965
			if ankle.distance_to(hip) <= most:
				continue
			var flat := Vector2(hip.x - ankle.x, hip.z - ankle.z).length()
			var drop := hip.y - ankle.y - sqrt(maxf(most * most - flat * flat, 0.0))
			var taut := flat >= most or drop > cap
			if taut and (walking or (all_down and _may_resettle(foot, leg, motor))):
				_lift(foot, Vector3.ZERO)
				foot.rested = not walking
				all_down = false
			else:
				need[leg.girdle] = maxf(need[leg.girdle], minf(drop, cap))
	# Descente immédiate (le besoin grandit de lui-même sans à-coup), remontée douce.
	for g in _sink.size():
		_sink[g] = maxf(need[g], _sink[g] * exp(-9.0 * delta))
	_lower(_sink)


## Abaisse le tronc, d'une ceinture à l'autre en interpolant.
func _lower(sink: PackedFloat32Array) -> void:
	var first := plan.girdles[0].point.z
	var span := plan.girdles[-1].point.z - first
	for i in plan.trunk:
		var bone := plan.bones[i]
		var drop := sink[0]
		if sink.size() > 1:
			var at := clampf((bone.head.z - first) / span, 0.0, 1.0) * (sink.size() - 1)
			var k := mini(int(at), sink.size() - 2)
			drop = lerpf(sink[k], sink[k + 1], at - k)
		pose[i].origin.y -= drop


func _pose_legs(delta: float) -> void:
	for i in feet.size():
		var foot := feet[i]
		var leg := plan.legs[i]
		var upper := plan.bones[leg.upper]
		var lower := plan.bones[leg.lower]
		var paw := plan.bones[leg.paw]
		var base := _turned[leg.trunk]
		var hip := _hip(leg, foot)
		var yaw := _foot_frame(foot)
		var ball := _ball(leg, foot)
		# Part des corrections du pied levé : nulle au lever et à la pose, sinon la patte saute.
		var free := 0.0 if foot.planted else 1.0
		if not foot.planted and not foot.loose:
			free = (
				smoothstep(0.0, 0.25, foot.progress) * (1.0 - smoothstep(0.65, 1.0, foot.progress))
			)
		var a := upper.length()
		var b := lower.length()
		var most := (a + b) * 0.985
		var ankle := _ankle(leg, foot, hip, ball)
		if _crouch > 0.0 and foot.planted and not foot.is_spread() and leg.metapod >= 0:
			ankle = _crouched(leg, hip, ankle, ball, base)
		var linked := _linked(leg)
		var plain := ball
		if not foot.planted and not foot.loose and foot.brief == 0.0:
			var moved := _planned(foot, leg, hip, ankle, ball)
			ball += moved - ankle
			ankle = moved
		elif free > 0.0:
			var low := _unfolded(ankle, hip, a + b) * free
			ball.y -= low
			ankle.y -= low
		# Un pied ramené sous le corps passe sous le ventre ou à côté, jamais au travers.
		var aside := _out_of_trunk(ball, paw.radius_head * 2.0) if free > 0.0 else Vector3.ZERO
		foot.aside = foot.aside.lerp(aside, 1.0 - exp(-16.0 * delta))
		ball += foot.aside * free
		ankle += foot.aside * free
		# Le pied suit la cuisse retenue presque tout le temps qu'il est en l'air.
		var trailing := free
		if not foot.planted and not foot.loose:
			trailing = (
				smoothstep(0.0, 0.15, foot.progress) * (1.0 - smoothstep(0.80, 1.0, foot.progress))
			)
		var tucked := _tucked(leg, hip, ankle, ball, base, trailing, foot.normal)
		ankle = tucked[0]
		ball = tucked[1]
		if linked > 0.0:
			var down := ball
			if not foot.planted and not foot.loose:
				down = ball.lerp(plain + foot.aside * free, linked)
			var shank := _reciprocal(leg, hip, down, base * leg.pole) - down
			# Arrêtée, la patte déchargée garde son talon levé ; il revient et s'en va avec le pas, sinon la patte saute.
			var spare := foot.heel * (1.0 - free) * (1.0 - _moving) * (1.0 - _crouch)
			shank = yaw * (Basis(Vector3.RIGHT, spare) * (yaw.transposed() * shank))
			ankle = down + (ankle - ball).slerp(shank, linked)
			ball = down
		var span := ankle - hip
		var excess := maxf(span.length() - most, 0.0)
		foot.excess = excess if foot.planted else 0.0
		var line := span.normalized()
		var least := absf(a - b) + 0.01 * (a + b)
		var d := clampf(span.length(), least, most)
		# Tronc descendu entre des pattes écartées : le genou monte à mesure que la patte se couche.
		# Debout, il se tient bas et la cuisse reste droite.
		var up := foot.open * lerpf(-KNEE_DROP, KNEE_RAISE, _knees_up)
		var pole := base * leg.pole + Vector3(0, up, 0)
		pole = (pole - line * pole.dot(line)).normalized()
		var flex := acos(clampf((d * d - a * a - b * b) / (2.0 * a * b), -1.0, 1.0))
		foot.flex_rate = (flex - foot.flex) / delta
		foot.flex = flex
		var x := (a * a - b * b + d * d) / (2.0 * d)
		var bow := sqrt(maxf(a * a - x * x, 0.0))
		var reached := hip + line * d
		# Le genou ou le coude tourne autour de la ligne hanche-cheville, vers l'extérieur, juste
		# ce qu'il faut pour que le membre reste hors du tronc. Longueurs et appui inchangés.
		var out := base.x * leg.side
		out = (out - line * out.dot(line)).normalized()
		var wanted := 0.0
		while wanted < 1.4:
			var tried := pole.slerp(out, wanted / 1.4)
			var at := hip + line * x + tried * bow
			if _limb_depth(at, reached, lower.radius_head * 1.8) <= 0.0:
				break
			wanted += 0.05
		_swivel[i] = lerpf(
			_swivel[i], wanted, 1.0 - exp((-18.0 if wanted > _swivel[i] else -6.0) * delta)
		)
		pole = pole.slerp(out, clampf(_swivel[i] / 1.4, 0.0, 1.0))
		pole = (pole - line * pole.dot(line)).normalized()
		var knee := hip + line * x + pole * bow
		var depth := _limb_depth(knee, reached, lower.radius_head)
		depth = maxf(depth, _out_of_trunk(ball, paw.radius_head * 0.5).length())
		if frames > 10:
			worst_clip = maxf(worst_clip, depth)
			if depth > 0.02 * plan.hip_height:
				clip_poses += 1
		_measure(i, foot, excess, (knee - hip).normalized(), delta)
		_aim(leg.upper, hip, knee, pole, leg.pole)
		_aim(leg.lower, knee, reached, pole, leg.pole)
		var shift := reached - ankle
		if leg.metapod >= 0:
			_aim(leg.metapod, reached, ball + shift, yaw * Vector3.BACK, Vector3.BACK)
		var level := Basis(Quaternion(Vector3.UP, foot.normal)) * yaw
		var curl := foot.curl
		if not foot.planted and not foot.loose:
			curl = _toes_up(foot, leg, ball + shift)
		_turned[leg.paw] = level * Basis(Vector3.RIGHT, curl)
		pose[leg.paw] = Transform3D(_turned[leg.paw] * paw.rest.basis, ball + shift)


## Pli des doigts d'un pied levé, articulés en `at` : retenu juste assez pour que leur bout ne passe
## pas sous le sol visé. Près du sol ils restent à plat ; plus haut ils pendent, et une fois
## l'articulation à plus de leur longueur ils se replient librement.
func _toes_up(foot: Foot, leg: Plan.Leg, at: Vector3) -> float:
	var paw := plan.bones[leg.paw]
	var high := maxf(((at - foot.goal).dot(foot.normal) - paw.radius_tail) / paw.length(), -0.5)
	# Un angle égal au sinus permis reste au-dessus du sol, sans l'à-coup d'un arc sinus.
	var most := asin(high) if high < 0.0 else high + 2.0 * maxf(high - 1.0, 0.0)
	var way := Basis(Vector3.RIGHT, foot.curl) * paw.direction()
	return foot.curl - maxf(atan2(-way.y, way.z) - most, 0.0)


## Cheville d'une patte levée. La direction vient du chemin du pied, la longueur du pli du genou,
## prévu du lever à la pose : il se ferme, s'ouvre et arrive prêt à porter. Près de l'extension,
## une erreur d'un centimètre sur la longueur ferait claquer le genou de dix degrés.
func _planned(foot: Foot, leg: Plan.Leg, hip: Vector3, ankle: Vector3, ball: Vector3) -> Vector3:
	var a := plan.bones[leg.upper].length()
	var b := plan.bones[leg.lower].length()
	var t := foot.progress
	var left := (1.0 - t) * foot.duration
	var hip_then := hip + Vector3(_velocity.x, 0, _velocity.z) * left
	var arrival := foot.goal + foot.goal_normal * plan.bones[leg.paw].radius_head * 0.85
	if leg.metapod >= 0:
		var shank := plan.bones[leg.metapod]
		arrival += _foot_frame(foot) * (shank.head - shank.tail)
	var far := minf(arrival.distance_to(hip_then), (a + b) * TAUT)
	var landing := acos(clampf((far * far - a * a - b * b) / (2.0 * a * b), -1.0, 1.0))
	var fold := lerpf(0.50, 0.62, smoothstep(0.1, 1.2, gait.froude))
	fold = lerpf(fold, 0.85, gait.gallop) * (0.75 if leg.metapod < 0 else 1.0)
	var peak := _soft_cap(maxf(foot.flex_from, landing) + fold, 1.25, 1.65)
	if gait.sprawled():
		# Étalée, elle passe par-dessus : l'arc du pied plie déjà le genou.
		peak = maxf(foot.flex_from, landing) + 0.15
	const PEAK_AT := 0.42
	var bend: float
	if t < PEAK_AT:
		var u := t / PEAK_AT
		var u3 := u * u * u
		bend = lerpf(foot.flex_from, peak, u3 * (10.0 - 15.0 * u + 6.0 * u * u))
		# Vitesse acquise au lever, éteinte au pli le plus fort.
		bend += (
			foot.flex_push
			* PEAK_AT
			* foot.duration
			* (u - 6.0 * u3 + 8.0 * u3 * u - 3.0 * u3 * u * u)
		)
	else:
		var u := (t - PEAK_AT) / (1.0 - PEAK_AT)
		bend = lerpf(peak, landing, u * u * u * (10.0 - 15.0 * u + 6.0 * u * u))
	# Fondus nuls au lever : le premier instant du pas prolonge exactement l'appui.
	var start := smoothstep(0.0, 0.35, t)
	if gait.sprawled():
		var far_now := clampf(ankle.distance_to(hip), absf(a - b) + 0.01 * (a + b), a + b)
		var asked := acos(clampf((far_now * far_now - a * a - b * b) / (2.0 * a * b), -1.0, 1.0))
		# Plus plié, le genou crèverait la peau par-dessus le dos.
		asked = _soft_cap(asked, 1.6, 1.95)
		bend = _above(bend, asked, 0.01 + 0.5 * start)
	var long := sqrt(maxf(a * a + b * b + 2.0 * a * b * cos(bend), 0.0001))
	var at := hip + (ankle - hip).normalized() * long
	# Le pied dégage le sol et ses pierres : il remonte s'il le faut, sans cassure.
	var under := foot.clear + ball.y - foot.spot.y - (ball.y + at.y - ankle.y)
	if gait.fitted():
		# Repoussé en amont, il trouve le sol plus haut.
		under += _climb(foot.normal, at - ankle)
	at.y += _above(0.0, under, (0.002 + 0.08 * start) * plan.hip_height)
	var held := 1.0 - smoothstep(0.60, 1.0, t)
	if gait.sprawled():
		# Au pas lent, l'arc du pied suffit.
		held *= smoothstep(0.15, 0.7, gait.froude)
	at = ankle.lerp(at, held)
	# Jamais tendue à bout quand elle cherche le sol.
	var span := at - hip
	var capped := _soft_cap(span.length(), 0.89 * (a + b), 0.968 * (a + b))
	return hip + span.normalized() * lerpf(span.length(), capped, smoothstep(0.42, 0.62, t))


## De combien abaisser la cheville d'une patte sans appui pour que le coude ne sorte pas par-dessus
## le dos. Abaissée et non repoussée, sinon la cuisse fouette.
func _unfolded(ankle: Vector3, hip: Vector3, whole: float) -> float:
	var fold := FOLD * whole
	var from := FOLD_FROM * whole
	var near := ankle.distance_to(hip)
	if near >= from:
		return 0.0
	var wanted := fold + (from - fold) * exp((near - from) / (from - fold))
	var flat := Vector2(hip.x - ankle.x, hip.z - ankle.z).length_squared()
	return maxf(ankle.y - hip.y + sqrt(maxf(wanted * wanted - flat, 0.0)), 0.0)


## De combien déplacer un point pour qu'il sorte du tronc, `margin` compris. Le tronc est pris
## comme une suite de tubes à section ovale, les mêmes que ceux de la peau.
func _out_of_trunk(point: Vector3, margin: float) -> Vector3:
	var push := Vector3.ZERO
	for i in plan.trunk:
		var bone := plan.bones[i]
		var from := pose[i].origin
		var axis := _turned[i] * (bone.tail - bone.head)
		var t := (point - from).dot(axis) / axis.length_squared()
		if t < -0.05 or t > 1.05:
			continue
		t = clampf(t, 0.0, 1.0)
		var away := point - (from + axis * t)
		var radius := lerpf(bone.radius_head, bone.radius_tail, t)
		var side := _turned[i].x
		var x := away.dot(side)
		var rest := away - side * x
		var oval := Vector2(x / (radius * 0.86 + margin), rest.length() / (radius * 1.05 + margin))
		var inside := 1.0 - oval.length()
		if inside > 0.0:
			var out := away / maxf(oval.length(), 0.05) - away
			if out.length() > push.length():
				push = out
	return push


## Pénétration la plus forte du bas du membre (genou, tibia, cheville) dans le tronc.
func _limb_depth(knee: Vector3, ankle: Vector3, radius: float) -> float:
	var depth := 0.0
	for t: float in [0.0, 0.35, 0.7, 1.0]:
		depth = maxf(depth, _out_of_trunk(knee.lerp(ankle, t), radius * 0.5).length())
	return depth


## L'épaule n'est pas soudée au tronc : elle glisse vers l'avant avec la patte et remonte sous
## la charge. Le bassin, lui, ne bouge qu'avec la colonne.
func _shoulder_slide(leg: Plan.Leg, foot: Foot) -> Vector3:
	var wide := Vector3(leg.widen * leg.side, 0, 0)
	if leg.girdle == 0 or leg.metapod < 0:
		return wide
	var swing := gait.sway(leg.girdle, leg.side) * _moving
	if _flying:
		swing = 0.0
	return wide + Vector3(0, 0.030 * (foot.load - 0.4), SHOULDER_SLIDE * swing) * plan.hip_height


## Angle d'un os dans le plan du tronc : 0 sous lui, positif vers l'avant.
static func _forward_angle(way: Vector3) -> float:
	return atan2(way.z, -way.y)


## De 0 à 1 : cette patte se tient-elle sous le corps, genou devant ? Une patte étalée, un coude ou
## une patte articulée ne sont pas des cuisses de flanc.
func _thigh_share(leg: Plan.Leg) -> float:
	if plan.shelled or gait.sprawled():
		return 0.0
	var rest := plan.bones[leg.upper].direction()
	return smoothstep(0.35, 0.75, leg.pole.z) * (1.0 - smoothstep(0.35, 0.60, absf(rest.x)))


## Part de `_reciprocal` dans la pose de cette patte : toute patte arrière dressée d'une bête, à l'arrêt, à toute allure et
## bouche au sol. À la nage et en plané, rien.
func _linked(leg: Plan.Leg) -> float:
	if not links_hocks or leg.metapod < 0:
		return 0.0
	return _thigh_share(leg) * (1.0 - _wet) * (1.0 - _soaring)


## Cheville d'une patte arrière dont le jarret suit le genou, comme les lient les tendons d'un ongulé : le pli du jarret vaut
## toujours la même part de celui du genou, prise debout. Une seule forme par écart de la hanche au pied : le jarret garde
## sa pointe en arrière, et rien ne change au moment où le pied touche.
func _reciprocal(leg: Plan.Leg, hip: Vector3, ball: Vector3, pole: Vector3) -> Vector3:
	var upper := plan.bones[leg.upper]
	var lower := plan.bones[leg.lower]
	var shank := plan.bones[leg.metapod]
	var a := upper.length()
	var b := lower.length()
	var c := shank.length()
	var knee := maxf(upper.direction().angle_to(lower.direction()), 0.1)
	var part := clampf(lower.direction().angle_to(shank.direction()) / knee, 0.3, 1.1)
	var way := ball - hip
	var square := way.length_squared() - a * a - b * b - c * c
	var near := 0.0
	var far := 2.7
	for _i in 16:
		var half := 0.5 * (near + far)
		var long := (
			a * b * cos(half) + b * c * cos(part * half) + a * c * cos((1.0 - part) * half)
		)
		if 2.0 * long > square:
			near = half
		else:
			far = half
	var bend := 0.5 * (near + far)
	# Repère de la cuisse : elle à l'angle nul, l'avant positif.
	var rise := part * bend - bend
	var out := c * sin(rise) - b * sin(bend)
	var down := a + b * cos(bend) + c * cos(rise)
	var line := way.normalized()
	var ahead := (pole - line * pole.dot(line)).normalized()
	var shin := rise - atan2(out, down)
	return ball - (line * cos(shin) + ahead * sin(shin)) * c


## Point à `r` de `p` et à `s` de `q`, le plus proche de `near`. Trop loin ou trop près : sur la
## ligne, à `r` de `p`.
static func _meet(p: Vector3, q: Vector3, r: float, s: float, near: Vector3) -> Vector3:
	var d := maxf(p.distance_to(q), 1e-6)
	var axis := (q - p) / d
	var along := clampf((d * d + r * r - s * s) / (2.0 * d), -r, r)
	var off := near - p
	var side := (off - axis * off.dot(axis)).normalized()
	return p + axis * along + side * sqrt(maxf(r * r - along * along, 0.0))


## La cuisse reste prise dans la peau du flanc : au-delà de sa borne, elle descend, et la cheville
## recule avec le genou. Pied posé, l'appui ne bouge pas : c'est le canon qui se couche. Pied levé
## (`free`), il suit la cheville. Rend la cheville et l'articulation des doigts.
func _tucked(
	leg: Plan.Leg,
	hip: Vector3,
	ankle: Vector3,
	ball: Vector3,
	base: Basis,
	free: float,
	normal: Vector3
) -> PackedVector3Array:
	# Bouche au sol, nage et vol ont leur propre pli.
	var share := _thigh_share(leg) * (1.0 - _crouch) * (1.0 - _wet) * (1.0 - _soaring)
	if share <= 0.0:
		return PackedVector3Array([ankle, ball])
	var a := plan.bones[leg.upper].length()
	var b := plan.bones[leg.lower].length()
	var line := (ankle - hip).normalized()
	var d := clampf(hip.distance_to(ankle), absf(a - b) + 0.01 * (a + b), (a + b) * 0.985)
	var x := (a * a - b * b + d * d) / (2.0 * d)
	var pole := base * leg.pole
	pole = (pole - line * pole.dot(line)).normalized()
	var thigh := line * x + pole * sqrt(maxf(a * a - x * x, 0.0))
	var inward := base.transposed()
	var angle := _forward_angle(inward * thigh)
	var rest := rad_to_deg(_forward_angle(plan.bones[leg.upper].direction()))
	var most := maxf(rest + THIGH_OVER_REST, THIGH_MOST) + THIGH_GALLOP * gait.gallop
	var from := deg_to_rad(most - THIGH_SOFT)
	if angle <= from:
		return PackedVector3Array([ankle, ball])
	var wanted := lerpf(angle, _soft_cap(angle, from, deg_to_rad(most)), share)
	var knee := hip + base * (Basis(Vector3.RIGHT, angle - wanted) * (inward * thigh))
	# La jambe garde sa pente, mais le genou reste plié : la cheville ne passe pas devant.
	var shin := (ankle - knee).normalized() * b
	var ahead := _forward_angle(inward * shin) - (wanted - THIGH_FLEX)
	# Part nulle au seuil : la retenue commence sans à-coup.
	var held := 1.0 - exp(-(angle - wanted) / 0.1)
	var back := maxf(ahead, 0.0) * held
	shin = base * (Basis(Vector3.RIGHT, back) * (inward * shin))
	var near := knee + shin
	# Le pied levé suit, sans redescendre vers le sol, qui peut monter derrière lui.
	var moved := (near - ankle) * free
	moved.y = maxf(maxf(moved.y, 0.0), _climb(normal, moved))
	var ball_now := ball + moved
	if leg.metapod < 0:
		return PackedVector3Array([ankle + moved, ball_now])
	var shank := ankle - ball
	var met := _meet(knee, ball_now, b, shank.length(), near)
	var leaned := (met - ball_now).normalized() * shank.length()
	var turn := shank.angle_to(leaned)
	var kept := minf(_soft_cap(turn, HOCK_LAID[0], HOCK_LAID[1]) / maxf(turn, 1e-6), 1.0)
	# Jamais au bout de la patte : le pied posé serait tiré.
	var far := maxf(0.965 * (a + b), hip.distance_to(ankle))
	if hip.distance_to(ball_now + shank.slerp(leaned, kept)) > far:
		var least := 0.0
		var too_much := kept
		for _i in 10:
			var half := 0.5 * (least + too_much)
			if hip.distance_to(ball_now + shank.slerp(leaned, half)) > far:
				too_much = half
			else:
				least = half
		kept = least
	return PackedVector3Array([ball_now + shank.slerp(leaned, kept), ball_now])


func _measure(i: int, foot: Foot, excess: float, thigh: Vector3, delta: float) -> void:
	if foot.planted and not _flying:
		worst_slip = maxf(worst_slip, foot.spot.distance_to(foot.contact) + excess)
		if excess > 0.005:
			overreach_frames += 1
	if frames > 10:
		var rate := _knees[i].angle_to(thigh) / delta
		worst_knee_step = maxf(worst_knee_step, rate)
		if rate > deg_to_rad(1500.0):
			knee_spikes += 1
	_knees[i] = thigh


## Oriente un os d'un point à l'autre en gardant sa charnière : pas de vrille parasite.
func _aim(index: int, from: Vector3, to: Vector3, pole: Vector3, rest_pole: Vector3) -> void:
	var bone := plan.bones[index]
	var turned := _frame((to - from).normalized(), pole)
	_turned[index] = turned * _frame(bone.direction(), rest_pole).transposed()
	pose[index] = Transform3D(_turned[index] * bone.rest.basis, from)


func _frame(along: Vector3, hint: Vector3) -> Basis:
	var side := along.cross(hint)
	if side.length_squared() < 0.0001:
		side = along.cross(Vector3.RIGHT if absf(along.x) < 0.9 else Vector3.BACK)
	side = side.normalized()
	return Basis(side, along, side.cross(along))


func _pose_arms() -> void:
	for chain in plan.arms:
		var side := plan.bones[chain[0]].side
		var beat := sin(TAU * gait.phase(0, -side)) * _moving
		for k in chain.size():
			var i := chain[k]
			var bone := plan.bones[i]
			var joint := k - (1 if plan.bones[chain[0]].fused else 0)
			var angle := (
				beat * (0.16 - 0.05 * joint) - 0.35 * gait.run * (1.0 if joint == 1 else 0.0)
			)
			angle += sin(_time * 0.9 + joint + side) * 0.03
			if bone.fused:
				angle = 0.0
			_turned[i] = _turned[bone.parent] * Basis(Vector3.RIGHT, angle)
			var at := _carried(bone.parent, bone.head)
			if plan.shelled and _flare > 0.0 and not bone.fused:
				# Bouche au sol, pinces et faux restent au-dessus.
				var way := (_turned[i] * bone.direction()).normalized()
				_turned[i] = Basis(Quaternion(way, _off_the_floor(i, at, way))) * _turned[i]
			pose[i] = Transform3D(_turned[i] * bone.rest.basis, at)


# --- Os portés ---


func _reset_sway() -> void:
	for list: PackedVector3Array in [_sway_off, _sway_rate, _sway_at, _sway_speed]:
		list.resize(plan.bones.size())
		list.fill(Vector3.ZERO)
	_sway_at.fill(Vector3.INF)


## Mât, pédoncule, rayon, croissant : l'os suit son parent d'un bloc, et son bout cède un peu aux
## accélérations. L'orientation du parent est lue dans sa pose affichée, pas supposée.
func _pose_carried(list: PackedInt32Array, delta: float) -> void:
	for i in list:
		var bone := plan.bones[i]
		var support := pose[bone.parent]
		var base := support.basis * plan.bones[bone.parent].rest.basis.transposed()
		var from := support.origin + base * (bone.head - plan.bones[bone.parent].head)
		var arm := base * (bone.tail - bone.head)
		if i == plan.mast:
			# Le mât prend le regard : il tourne autour de la verticale et se penche vers la cible.
			var lean := Basis(base.x.normalized(), MAST_LEAN - _gaze.y)
			var watch := Basis(Vector3.UP, _gaze.x) * lean
			base = watch * base
			arm = watch * arm
		var flared := _flared(i, base, arm)
		if flared != Vector3.ZERO:
			base = Basis(Quaternion(arm.normalized(), flared)) * base
			arm = flared * bone.length()
		var tip := from + arm
		var speed := _sway_speed[i]
		# Première image ou téléportation : aucun élan.
		if _sway_at[i].is_finite() and tip.distance_to(_sway_at[i]) < 80.0 * delta:
			speed = (tip - _sway_at[i]) / delta
			_sway_rate[i] -= (speed - _sway_speed[i]).limit_length(60.0 * delta)
		_sway_at[i] = tip
		_sway_speed[i] = speed
		var w := 26.0 / pow(maxf(bone.length(), 0.02) / 0.3, 0.4)
		var eased := _spring(_sway_off[i], _sway_rate[i], w, 0.45, delta)
		_sway_off[i] = (eased[0] as Vector3).limit_length(CARRIED_SWAY * bone.length())
		_sway_rate[i] = eased[1]
		var held := (arm + _sway_off[i]).normalized()
		if flared != Vector3.ZERO:
			held = _off_the_floor(i, from, held)
		_turned[i] = Basis(Quaternion(arm.normalized(), held)) * base
		pose[i] = Transform3D(_turned[i] * bone.rest.basis, from)


# --- Queue et tête ---


func _pose_tail(motor: Motor, delta: float) -> void:
	var floor_height := _supports[0].ground
	if motor.flying or motor.swimming or motor.under:
		floor_height = motor.floor_height if motor.flying else -INF
	var borne := maxf(_wet, _soaring)
	var root := pose[plan.trunk[0]].origin
	_velocity.y = lerpf(_velocity.y, (root.y - _tail_root.y) / delta, 1.0 - exp(-20.0 * delta))
	_tail_root = root
	# La queue vise un port propre au corps, et non la suite de chaque vertèbre précédente : les
	# écarts ne se cumulent pas (ni crochet ni plongeon). Elle fait balancier : la croupe bascule,
	# elle ne suit que d'un cinquième.
	var beat := cos(TAU * (gait.cycle - 0.55)) * gait.gallop + 0.25 * sin(2.0 * TAU * gait.cycle)
	var carry := (
		Basis(Vector3.UP, atan2(_turned[plan.trunk[0]].z.x, _turned[plan.trunk[0]].z.z))
		* Basis(Vector3.RIGHT, lerpf(0.2, 0.9, borne) * _pitch + 0.10 * beat * _moving)
	)
	var before := Vector3.ZERO
	for k in plan.tail.size():
		var bone := plan.bones[plan.tail[k]]
		var along := float(k + 1) / plan.tail.size()
		var from := _carried(bone.parent, bone.head)
		var sway := -_supports[0].yaw * 0.55 * sin(PI * along)
		sway += sin(_time * 0.8 - k * 0.55) * 0.05 * along - _bend * 0.5 * along
		var lazy := sin(_time * 0.61) + 0.6 * sin(_time * 1.37 - k * 0.4)
		sway += lazy * 0.10 * along * (1.0 - _moving) * (1.0 - borne)
		# Au repos, la queue fouette par moments.
		var flick := pow(maxf(sin(_time * 0.53), 0.0), 14.0) * (1.0 - _moving)
		sway += sin(_time * 9.0 - k * 0.8) * 0.22 * along * flick
		sway += _wet * _sinuous * 0.62 * along * sin(TAU * _stroke - 1.5 - k * 0.7)
		var aim := (carry * Basis(Vector3.UP, sway) * bone.direction()).normalized()
		var goal := from + aim * bone.length()
		var w := lerpf(18.0, 9.0, along) / pow(plan.hip_height, 0.4)
		var drift := _tail_velocity[k] - _velocity
		# Repère qui avance avec le corps : la queue traîne son inertie, pas la vitesse.
		var eased := _spring(_tail_at[k] + _velocity * delta - goal, drift, w, 1.0, delta)
		var at: Vector3 = goal + eased[0]
		at.y = maxf(at.y, floor_height + bone.radius_tail * 1.2)
		var free := (at - from).normalized()
		# Limites d'angle : autour du port voulu, puis d'une vertèbre à la suivante.
		var most := lerpf(0.10, 0.34, along)
		var fold := aim.angle_to(free)
		if fold > most:
			free = aim.slerp(free, most / fold)
		if k > 0:
			var bend := before.angle_to(free)
			var supple := lerpf(0.14, 0.34, _wet)
			if bend > supple:
				free = before.slerp(free, supple / bend)
		else:
			# La base part de la croupe, sans coude.
			var rump := (_turned[bone.parent] * bone.direction()).normalized()
			free = rump.slerp(free, 0.6)
		before = free
		at = from + free * bone.length()
		_tail_velocity[k] = (at - _tail_at[k]) / delta
		_tail_at[k] = at
		var i := plan.tail[k]
		_turned[i] = (
			Basis(Quaternion((_turned[bone.parent] * bone.direction()).normalized(), free))
			* _turned[bone.parent]
		)
		pose[i] = Transform3D(_turned[i] * bone.rest.basis, from)


func _advance_gaze(motor: Motor, from: Vector3, delta: float) -> void:
	var goal := Vector2(clampf(motor.turn_rate * 0.45, -0.7, 0.7), 0.0)
	if look_target != Vector3.INF:
		var to := look_target - from
		var yaw := wrapf(atan2(to.x, to.z) - motor.heading, -PI, PI)
		if absf(yaw) < 2.2:
			var up := atan2(to.y, Vector2(to.x, to.z).length())
			var focus := 1.0 - 0.6 * gait.run
			goal = goal.lerp(
				Vector2(clampf(yaw, -HEAD_YAW, HEAD_YAW), clampf(up, -0.6, 0.5)), focus
			)
	# Au calme, la tête va d'un point à un autre par petites saccades, avec des pauses.
	_glance_left -= delta
	if _glance_left < 0.0:
		_glance_left = _whim.randf_range(0.7, 3.2)
		var wide := 0.55 if _whim.randf() < 0.3 else 0.22
		_glance = Vector2(_whim.randf_range(-wide, wide), _whim.randf_range(-0.16, 0.12))
		if trace:
			trace.put("W", PackedFloat64Array([_glance_left, _glance.x, _glance.y]))
	goal += _glance * (1.0 - _moving) * (1.0 - maxf(_wet, _soaring))
	goal.x = clampf(goal.x, -HEAD_YAW, HEAD_YAW)
	# Le regard tient sa cible puis saute : la tête ne suit pas les petits écarts.
	if goal.distance_to(_gaze_goal) > 0.14:
		_gaze_goal = goal
	_gaze_goal = _gaze_goal.lerp(goal, 1.0 - exp(-0.8 * delta))
	var w := lerpf(12.5, 7.5, _moving) / sqrt(plan.hip_height)
	var turned := _spring(_gaze - _gaze_goal, _gaze_velocity, w, 0.85, delta)
	_gaze = _gaze_goal + turned[0]
	_gaze_velocity = turned[1]


func _pose_head(motor: Motor, delta: float) -> void:
	var skull := plan.bones[plan.head]
	var chest := plan.trunk[-1]
	var root := _carried(chest, plan.bones[chest].tail)
	var from := root
	if plan.mast >= 0:
		from = _carried(plan.bones[plan.mast].parent, plan.bones[plan.mast].tail)
	_advance_gaze(motor, from, delta)
	# Avec un mât, le bout du tronc n'est pas une tête : il ne pivote presque pas.
	var look := _gaze * (MAST_BODY_SHARE if plan.mast >= 0 else 1.0)
	# À bout de souffle, le cou tombe et la tête hoche au rythme du halètement.
	_gasp = lerpf(_gasp, clampf((0.85 - motor.breath) / 0.6, 0.0, 1.0), 1.0 - exp(-3.0 * delta))
	# La tête garde son assiette dans le monde : ni le tangage ni le roulis du corps n'y arrivent.
	var steady := (
		Basis(Vector3.UP, motor.heading + look.x)
		* Basis(
			Vector3.RIGHT,
			(
				-look.y
				+ _pitch * lerpf(0.15, 0.6, maxf(_wet, _soaring))
				+ _gasp * (0.16 + 0.09 * sin(_time * 9.0))
				- CREST_SKULL * _crest
			)
		)
		# Au calme, la tête se penche de temps en temps, comme pour écouter.
		* Basis(
			Vector3.BACK,
			_roll * 0.25 - look.x * 0.10 + pow(sin(_time * 0.29), 7.0) * 0.30 * (1.0 - _moving)
		)
	)
	if not plan.neck.is_empty():
		_pose_neck(motor, root, chest, skull, look)
		_roll_neck(plan.neck, steady)
	var at := _carried(skull.parent, skull.head)
	_turned[plan.head] = steady
	pose[plan.head] = Transform3D(steady * skull.rest.basis, at)


## De combien le dos se relève à la cote `z` du repos pour porter la tête du nageur.
func _crested(z: float) -> float:
	var rear := plan.bones[plan.trunk[0]].head.z
	var front := plan.bones[plan.trunk[-1]].tail.z
	return CREST_BACK * _crest * smoothstep(0.4, 1.0, (z - rear) / (front - rear))


## Le roulis passe d'un os du cou au suivant, sans repère fixe : un cou dressé franchit la verticale
## sans se retourner. Ce qui manque pour rejoindre l'assiette `steady` de ce que porte `chain` se
## partage entre toutes les articulations. Aucun os ne change de direction.
func _roll_neck(chain: PackedInt32Array, steady: Basis) -> void:
	if chain.is_empty():
		return
	var turned := _turned[plan.trunk[-1]]
	for i in chain:
		var along := plan.bones[i].direction()
		var from := (turned * along).normalized()
		turned = Basis(Quaternion(from, (_turned[i] * along).normalized())) * turned
		_turned[i] = turned
	var last := plan.bones[chain[-1]].direction()
	var left := _twist_about(turned.transposed() * steady, last)
	for k in chain.size():
		var i := chain[k]
		var way := (_turned[i] * plan.bones[i].direction()).normalized()
		_turned[i] = Basis(way, left * (k + 1) / (chain.size() + 1)) * _turned[i]
		pose[i].basis = _turned[i] * plan.bones[i].rest.basis


## Part de la rotation `turn` qui se fait autour de `axis`, de -PI à PI.
static func _twist_about(turn: Basis, axis: Vector3) -> float:
	var q := turn.get_rotation_quaternion()
	return wrapf(2.0 * atan2(Vector3(q.x, q.y, q.z).dot(axis), q.w), -PI, PI)


## Place les os du cou, sans leur roulis.
func _pose_neck(motor: Motor, root: Vector3, chest: int, skull: Plan.Bone, look: Vector2) -> void:
	var rest_root := plan.bones[chest].tail
	var arm := skull.head - rest_root
	# Position voulue de la nuque : celle du corps sans ses secousses, un peu tournée vers la cible.
	var calm := Vector3(motor.position.x, _steady_height, motor.position.y)
	var ahead := rest_root - plan.center
	# Un nageur en surface porte la tête : le cou se relève, le garrot est celui du tronc penché.
	var risen := Basis(Vector3.RIGHT, _pitch * minf(_crest / CREST_FULL, 1.0))
	calm += Basis(Vector3.UP, motor.heading) * (risen * Vector3(0, ahead.y, ahead.z))
	var swing := Basis(Vector3.UP, motor.heading + look.x * 0.45)
	var lowered := Basis(Vector3.RIGHT, 0.28 * gait.run - look.y * 0.35 + 0.22 * _gasp - _crest)
	var stable := calm + swing * lowered * arm
	var held := _crested((plan.bones[chest].head.z + plan.bones[chest].tail.z) * 0.5)
	var rigid := root + _turned[chest] * Basis(Vector3.RIGHT, held - _crest) * arm
	# La nuque reste à portée du garrot : au saut, la tête part avec le corps.
	var goal := (
		rigid
		+ ((stable - rigid) * 0.78).limit_length(arm.length() * lerpf(0.30, 0.48, gait.gallop))
	)
	# Un cou se tend ou s'incline, il ne se tasse pas.
	var line := goal - root
	goal = root + line.normalized() * clampf(line.length(), arm.length() * 0.94, arm.length())
	# FABRIK sur la chaîne du cou, reparti de la pose rigide à chaque image : déterministe.
	var points := PackedVector3Array([root])
	var curved := Vector3.ZERO
	for k in plan.neck.size():
		# Nageur : le cou part bas, se relève en son milieu et revient vers la tête.
		var bone := plan.bones[plan.neck[k]]
		var along := (k + 0.5) / plan.neck.size()
		var curl := CREST_CURVE * _crest * (0.5 * PI * sin(PI * along) - 1.0)
		curved += Basis(Vector3.RIGHT, -curl) * (bone.tail - bone.head) - (bone.tail - bone.head)
		points.append(root + swing * lowered * (bone.tail - rest_root + curved))
	# La chaîne vise d'abord sa cible d'un bloc : sinon ses derniers os, courts, se replient seuls.
	var reach := (points[-1] - root).normalized()
	var toward := Basis(Quaternion(reach, line.normalized()))
	for k in points.size():
		points[k] = root + toward * (points[k] - root)
	for pass_index in 4:
		points[-1] = goal
		for k in range(points.size() - 2, -1, -1):
			var length := plan.bones[plan.neck[k]].length()
			points[k] = points[k + 1] + (points[k] - points[k + 1]).normalized() * length
		points[0] = root
		for k in range(1, points.size()):
			var length := plan.bones[plan.neck[k - 1]].length()
			points[k] = points[k - 1] + (points[k] - points[k - 1]).normalized() * length
	for k in plan.neck.size():
		var i := plan.neck[k]
		var way := (points[k + 1] - points[k]).normalized()
		_turned[i] = Basis(Quaternion(plan.bones[i].direction(), way))
		pose[i] = Transform3D(_turned[i] * plan.bones[i].rest.basis, points[k])


# --- Bouche ---


## La cible de la bouche telle que la trace et le pont la reçoivent : place au repos, os, cible,
## poids, pattes à écarter, pas du repas.
func _mouth_order() -> PackedFloat64Array:
	var to := mouth_target
	var order := PackedFloat64Array(
		[mouth_rest.x, mouth_rest.y, mouth_rest.z, mouth_bone, to.x, to.y, to.z, mouth_weight]
	)
	order.append_array([1.0 if mouth_brace else 0.0, mouth_step.x, mouth_step.y])
	return order


## L'ordre de la bouche hors d'une image, pour une question (`foresee`).
func _order_rust() -> void:
	rust.call(&"reach", mouth_rest, mouth_bone, mouth_target, mouth_weight)
	rust.call(&"stance", mouth_brace, mouth_step)


## Le mouvement de `motor`, dans l'ordre de `BodyRig.lead` : place, champs `MOTION` de `rig_trace.gd`
## jusqu'à `under`, cou relevé. Glissade et pente, le pont les prend dans le mouvement du corps.
func _lead(motor: Motor) -> void:
	if _led:
		rust.call(&"lead", _lead_values(motor))


func _lead_values(motor: Motor) -> PackedFloat64Array:
	return PackedFloat64Array(
		[
			motor.position.x,
			motor.position.y,
			motor.heading,
			motor.speed,
			motor.turn_rate,
			motor.acceleration,
			motor.air,
			motor.height,
			motor.rise,
			motor.floor_height,
			motor.coil,
			motor.breath,
			float(motor.winded),
			float(motor.swimming),
			float(motor.flying),
			motor.bank,
			motor.pitch,
			motor.airspeed,
			motor.stall,
			motor.flap,
			motor.beat,
			motor.tuck,
			motor.brake,
			motor.load,
			motor.altitude,
			float(motor.under),
			motor.crest
		]
	)


## L'origine du monde change : ce que le pont garde comme place bouge de `by`. Les places d'ici sont
## déplacées par `rebase.gd`.
func shift_origin(by: Vector3) -> void:
	if rust != null:
		rust.call(&"shift", by)


## Où irait la bouche pour cette cible, à poids 1, sans que rien ne bouge. Un corps haut perché est
## compté pattes avant écartées.
func foresee(motor: Motor, target: Vector3) -> Vector3:
	if rust != null and not _both:
		_lead(motor)
		_order_rust()
		return rust.call("foresee", target)
	var kept_pose := pose.duplicate()
	var kept_turned := _turned.duplicate()
	if not _idle_pose.is_empty():
		pose.assign(_idle_pose)
		_turned.assign(_idle_turned)
	var r := _reach_of(motor, target)
	var bow := _solved(r)
	var shift := Vector3.ZERO
	if gait.sprawled() or _straddles(r):
		# Pattes écartées, le corps se porte de côté au-dessus de sa cible (`_aside`) : autant la rapprocher.
		var now := 0.0
		for support in _supports:
			now += support.sway / _supports.size()
		shift = r.side * (_aside(motor, target) - now)
		r = _reach_of(motor, target - shift)
		bow = _solved(r)
	_fit(r, bow)
	_bow(r, bow, 1.0)
	var at := _mouth_of(pose) + shift
	pose = kept_pose
	_turned = kept_turned
	return at


## Ce corps écarterait-il ses pattes avant pour cette cible ? `foresee` est alors moins sûr, la pose
## écartée n'étant pas encore prise.
func would_spread(motor: Motor, target: Vector3) -> bool:
	if rust != null and not _both:
		_lead(motor)
		return rust.call(&"would_spread", target)
	var r := _reach_of(motor, target)
	_solved(r)
	return _straddles(r)


func _mouth_of(frames_of: Array[Transform3D]) -> Vector3:
	var i := mouth_bone if mouth_bone >= 0 and mouth_bone < frames_of.size() else plan.head
	var turned := frames_of[i].basis * plan.bones[i].rest.basis.transposed()
	return frames_of[i].origin + turned * (mouth_rest - plan.bones[i].head)


## Où est la bouche dans la pose affichée, et ce qui la sépare de sa cible.
func _feel_mouth() -> void:
	mouth_ready = _braced_for != Vector3.INF and not _spreading()
	mouth_at = _mouth_of(shown)
	mouth_gap = mouth_at.distance_to(mouth_target) if mouth_target.is_finite() else INF


## Porte la bouche vers sa cible. Chacun ne prend que ce que le précédent n'a pas pu : tête et cou,
## vertèbres libres devant les pattes avant, tangage du tronc autour de l'arrière-train (la ceinture
## avant s'abaisse, ses pattes plient), descente du tronc entier si la bouche reste trop haut
## perchée. Sans mémoire ni ressort : même cible, même pose ; une cible qui tremble n'est ni lissée
## ni dépassée. Le poids mêle les angles, os par os, de la pose ordinaire à la prise.
func _reach_mouth(motor: Motor, delta: float) -> void:
	_crouch = 0.0
	_knees_up = 0.0
	if _crown_of != mouth_bone:
		_read_crown()
	_brace_front(motor, delta)
	var taking := mouth_weight > 0.0 and mouth_target.is_finite()
	_flare = move_toward(
		_flare, 1.0 if taking else 0.0, delta / (CROWN_OPEN if taking else CROWN_CLOSE)
	)
	if not taking:
		_idle_pose.clear()
		return
	_idle_pose.assign(pose)
	_idle_turned.assign(_turned)
	var weight := minf(mouth_weight, 1.0)
	var r := _reach_of(motor, mouth_target)
	var bow := _solve(r)
	if not _flying:
		_crouch = r.laid * minf(weight * 5.0, 1.0)
		_knees_up = r.laid * weight
	_fit(r, bow)
	_bow(r, bow, weight)


## Ce que donne le tronc : pli des vertèbres libres, tangage, descente (m).
func _solve(r: Reach) -> Vector3:
	var bow := Vector3.ZERO
	if not r.free.is_empty():
		bow = _give(r, bow, Vector3(REACH_SPINE, 0, 0))
	if plan.shelled and not _flying:
		bow = _give(r, bow, Vector3(0, REACH_SQUAT_PITCH, 0))
		bow = _give(r, bow, Vector3(0, 0, REACH_DROP * plan.hip_height))
	elif not _flying:
		bow = _give(r, bow, Vector3(0, REACH_PITCH, 0))
		bow = _give(r, bow, Vector3(0, 0, _perched(r, bow)))
	return bow


## Le même, mais un corps haut perché, pattes avant encore à leur place, est résolu comme si elles
## étaient écartées.
func _solved(r: Reach) -> Vector3:
	var bow := _solve(r)
	if not _straddles(r):
		return bow
	for k in range(r.legs.size() - 1, -1, -1):
		if plan.legs[r.legs[k]].girdle == plan.girdles.size() - 1:
			for list: Variant in [r.legs, r.hips, r.ankles, r.lows, r.spans]:
				list.remove_at(k)
	for k in r.lows.size():
		r.lows[k] = r.ankles[k]
	return _solve(r)


## Vrai si cette prise demande d'écarter les pattes avant.
func _straddles(r: Reach) -> bool:
	return r.laid > SPREAD_NEED and plan.girdles.size() > 1 and not gait.sprawled()


## Ce que le tronc se porte de côté, entre ses pattes écartées, pour être au-dessus de sa cible.
func _aside(motor: Motor, target: Vector3) -> float:
	var off := target - Vector3(motor.position.x, 0.0, motor.position.y)
	var most := SPREAD_ASIDE * plan.hip_height
	return clampf(off.dot(Basis(Vector3.UP, motor.heading).x), -most, most)


## Une patte avant doit encore gagner sa place écartée.
func _spreading() -> bool:
	for foot in feet:
		if foot.is_spread() and not (foot.planted and foot.rested):
			return true
	return false


## Pattes avant d'un corps haut perché : écartées et avancées une à une avant la descente, ramenées
## après. Le tronc fléchit tant qu'un pied doit gagner sa place.
func _brace_front(motor: Motor, delta: float) -> void:
	var goal := Vector3.INF
	if mouth_brace and not _flying and _moving == 0.0 and mouth_target.is_finite():
		goal = mouth_target
	var same := goal == _braced_for
	if goal != Vector3.INF and _braced_for != Vector3.INF:
		same = mouth_weight > 0.0
		same = same or goal.distance_to(_braced_for) < SPREAD_ANEW * plan.hip_height
	if not same:
		_braced_for = goal
		var freed := false
		for foot in feet:
			freed = freed or foot.is_spread()
			foot.spread = Vector2.INF
		if goal != Vector3.INF and _spread(motor, goal):
			freed = true
		if freed:
			# Les pattes sont libérées, comme si le corps avait bougé.
			_still_at = Vector3.INF
			for foot in feet:
				foot.rested = false
	_squat = move_toward(_squat, 1.0 if _spreading() else 0.0, delta * 2.2 / sqrt(plan.hip_height))
	var wide := gait.sprawled()
	for foot in feet:
		foot.open = lerpf(foot.open, 1.0 if foot.is_spread() else 0.0, 1.0 - exp(-6.0 * delta))
		wide = wide or foot.is_spread()
	var over := 1.0 if _braced_for != Vector3.INF and wide else 0.0
	_over = lerpf(_over, over, 1.0 - exp(-6.0 * delta))


## Choisit où poser les pattes avant sous le tronc qui sera descendu vers `goal`. Faux si le corps
## n'en a pas besoin.
func _spread(motor: Motor, goal: Vector3) -> bool:
	var r := _reach_of(motor, goal)
	var bow := _solved(r)
	if not _straddles(r):
		return false
	var back := Basis(Vector3.UP, -motor.heading)
	for i in plan.girdles[-1].legs:
		var leg := plan.legs[i]
		if leg.metapod < 0:
			continue
		var hip := _bowed(r, bow, _hip(leg, feet[i]), 0)
		var whole := plan.bones[leg.upper].length() + plan.bones[leg.lower].length()
		var far := SPREAD_FAR * whole
		var under := back * (hip - Vector3(motor.position.x, 0.0, motor.position.y))
		# Depuis l'axe du corps, pas depuis le côté où il se repose.
		var socket := plan.bones[leg.upper].head.x + leg.widen * leg.side
		feet[i].spread = Vector2(
			socket + sin(SPREAD_OUT) * leg.side * far, under.z + cos(SPREAD_OUT) * far
		)
	return true


## Les organes portés par la tête (ou l'os de la bouche) qui passent devant la bouche, et comment
## chacun s'ouvre : relevé, rabattu vers l'arrière, en couronne.
func _read_crown() -> void:
	_crown_of = mouth_bone
	_crown.clear()
	var mouth := mouth_bone if mouth_bone >= 0 and mouth_bone < plan.bones.size() else plan.head
	var axis := plan.bones[mouth].direction()
	var above := (Vector3.UP - axis * axis.y).normalized()
	var side := above.cross(axis)
	for i in plan.carried:
		var bone := plan.bones[i]
		var way := bone.direction()
		if bone.parent != plan.head and bone.parent != mouth:
			continue
		if i == plan.mast or not bone.petal or way.angle_to(axis) >= CROWN_HIDES:
			continue
		var turned := atan2(way.dot(side), way.dot(above))
		var out := above * cos(turned * CROWN_ROUND) + side * sin(turned * CROWN_ROUND)
		var petal := Petal.new()
		petal.open = axis * cos(CROWN_BACK) + out * sin(CROWN_BACK)
		petal.rank = absf(turned) / PI
		_crown[i] = petal


## Sens d'un organe porté quand il s'ouvre autour de la bouche ; nul si l'os n'est pas de ceux qui
## s'ouvrent, ou reste fermé. `arm` est l'os rigide, `base` tourne du repos au monde.
func _flared(i: int, base: Basis, arm: Vector3) -> Vector3:
	if _flare <= 0.0 or not _crown.has(i):
		return Vector3.ZERO
	var petal: Petal = _crown[i]
	var turn := smoothstep(0.0, 1.0, _flare * (1.0 + CROWN_LAG) - CROWN_LAG * petal.rank)
	return arm.normalized().slerp((base * petal.open).normalized(), turn)


## `way`, sens d'un os porté parti de `from`, relevé s'il entrait dans le sol des pieds avant.
func _off_the_floor(i: int, from: Vector3, way: Vector3) -> Vector3:
	var bone := plan.bones[i]
	var front := plan.girdles[-1]
	var under := Vector3.ZERO
	var up := Vector3.ZERO
	for k in front.legs:
		up += feet[k].normal
		under += feet[k].spot / front.legs.size()
	up = up.normalized()
	under.y = _supports[-1].ground
	var clear := bone.radius_tail + CROWN_CLEAR * plan.hip_height
	# Une cible plus haute que ce sol dit qu'il monte devant les pieds.
	var hill := 0.0
	if mouth_target.is_finite():
		hill = (mouth_target - under).dot(up) - CROWN_CLEAR * plan.hip_height
		hill = clampf(hill, 0.0, CROWN_HILL * plan.hip_height)
	var least := clampf((clear + hill - (from - under).dot(up)) / bone.length(), -1.0, 0.95)
	var rise := way.dot(up)
	if rise >= least:
		return way
	var raised := (way - up * rise).normalized() * sqrt(1.0 - least * least) + up * least
	return way.slerp(raised, minf(_flare * 6.0, 1.0))


## De combien le tronc peut descendre pour une bouche trop haut perchée ; 0 si un pas en avant y
## suffirait. Les métapodes ont alors le droit de se coucher.
func _perched(r: Reach, bow: Vector3) -> float:
	var high := _root_at(r, bow).y - r.goal.y - 0.9 * (r.size + r.long)
	high = clampf(high, 0.0, REACH_DROP * plan.hip_height)
	r.laid = smoothstep(0.0, 0.1 * plan.hip_height, high)
	for i in r.legs.size():
		var leg := plan.legs[r.legs[i]]
		if leg.metapod >= 0 and r.laid > 0.0 and not feet[r.legs[i]].is_spread():
			var ball := _ball(leg, feet[r.legs[i]])
			var up := r.ankles[i] - ball
			r.lows[i] = ball + up.slerp(_lying(leg, up, _turned[leg.trunk]), r.laid)
	if _straddles(r):
		# Entre des pattes écartées, il descend assez pour une bouche qui n'est pas à l'aplomb.
		high += SPREAD_DEEPER * (r.size + r.long) * smoothstep(SPREAD_NEED, 1.0, r.laid)
	return high


## Ajoute à `bow` le moins de `more` qui suffise au cou et à la tête ; à défaut, ce qui approche le
## plus la bouche sans rien traverser. Une cible trop proche ne le regarde pas : le corps recule.
func _give(r: Reach, bow: Vector3, more: Vector3) -> Vector3:
	if _missing(r, bow) <= 0.0 or more == Vector3.ZERO:
		return bow
	var most := 1.0
	if not _may_bow(r, bow + more):
		var over := 1.0
		most = 0.0
		for k in 16:
			var half := (most + over) * 0.5
			if _may_bow(r, bow + more * half):
				most = half
			else:
				over = half
	# L'écart passe par un seul creux le long du chemin.
	var low := 0.0
	var high := most
	for k in 18:
		var half := (low + high) * 0.5
		if _nears(r, bow + more * half, more):
			low = half
		else:
			high = half
	if _missing(r, bow + more * high) <= 0.0:
		low = 0.0
		for k in 18:
			var half := (low + high) * 0.5
			if _missing(r, bow + more * half) <= 0.0:
				high = half
			else:
				low = half
	return bow + more * high


## Vrai si donner encore un peu de `more` approche la bouche de sa cible.
func _nears(r: Reach, bow: Vector3, more: Vector3) -> bool:
	var root := _root_at(r, bow)
	var arm := (root - _bowed(r, bow, r.pivot, 0)) * more.y
	for k in r.free.size():
		arm += (root - _bowed(r, bow, r.joints[k], k)) * more.x
	var way := r.side.cross(arm) - Vector3(0, more.z, 0)
	return way.y < 0.0 if r.tip < 0 else way.dot(root - r.goal) < 0.0


## Ce qui manque au cou et à la tête tendus vers la cible, pour un tronc donné.
func _missing(r: Reach, bow: Vector3) -> float:
	var to := r.goal - _root_at(r, bow)
	if r.tip < 0:
		# Portée par le tronc, la bouche descend à la bonne hauteur ; le reste est à la marche.
		return -to.y
	return to.length() - r.size - r.long * (1.0 - NECK_SLACK)


func _reach_of(motor: Motor, goal: Vector3) -> Reach:
	var r := Reach.new()
	r.goal = goal
	r.heading = motor.heading
	r.side = Basis(Vector3.UP, motor.heading).x
	r.ahead = Basis(Vector3.UP, motor.heading).z
	r.pivot = _carried(plan.girdles[0].bone, plan.girdles[0].point)
	# Une bouche sur un os porté suit la tête, le cou ou le tronc d'où il part.
	var holder := mouth_bone if mouth_bone >= 0 and mouth_bone < plan.bones.size() else plan.head
	while holder != plan.head and not plan.neck.has(holder) and not plan.trunk.has(holder):
		holder = plan.bones[holder].parent
	var chest := plan.trunk[-1]
	var root := _carried(holder, mouth_rest)
	if plan.trunk.has(holder):
		chest = holder
	else:
		_read_tip(r, holder, chest)
		var from := plan.bones[holder].head if r.chain.is_empty() else plan.bones[chest].tail
		root = _carried(chest, from)
	var loaded := 0
	for leg in plan.legs:
		loaded = maxi(loaded, plan.trunk.find(leg.trunk))
	r.free = plan.trunk.slice(loaded + 1, maxi(plan.trunk.find(chest), loaded) + 1)
	for i in r.free:
		r.joints.append(pose[i].origin)
	r.joints.append(root)
	var ahead := _turned[chest].z
	r.chest_pitch = atan2(-ahead.y, Vector2(ahead.x, ahead.z).length())
	_read_limits(r)
	return r


## La tête, ou l'os du cou qui porte la bouche, et le cou qui le mène.
func _read_tip(r: Reach, tip: int, chest: int) -> void:
	var bone := plan.bones[tip]
	r.tip = tip
	r.chain = plan.neck if tip == plan.head else plan.neck.slice(0, plan.neck.find(tip))
	r.port = _turned[chest] * (bone.head - plan.bones[chest].tail).normalized()
	for i in r.chain:
		r.long += plan.bones[i].length()
	r.short = r.long * (NECK_FOLD if r.chain.size() > 1 else 1.0)
	r.arm = mouth_rest - bone.head
	r.size = maxf(Vector2(r.arm.y, r.arm.z).length(), 0.001)
	r.slope = atan2(-r.arm.y, r.arm.z)
	# Bouche au bout du museau : elle s'ouvre vers l'avant ; dessous : vers le bas.
	var axis := bone.tail - bone.head
	# Sous un crâne, le museau finit où finit sa chair, pas son os (`opening`, `rig/mouth.rs`).
	# Sa lèvre est toujours sous l'axe, parfois d'un centième de la tête seulement : d'où le petit seuil.
	var most := 1.0
	var least := 0.02
	if tip == plan.head and plan.skull:
		least = 0.002
		var far := (plan.muzzle - bone.head).dot(axis) / axis.length_squared()
		most = maxf(1.0, far) + bone.radius_tail / bone.length()
	var along := clampf(r.arm.dot(axis) / axis.length_squared(), 0.0, most)
	var out := r.arm - axis * along
	r.face = atan2(-out.y, maxf(out.z, 0.0)) if out.length() > least * r.size else r.slope


## Ce que le tronc ne doit pas franchir. Ce qui dépasse déjà sans la prise ne s'aggrave pas.
func _read_limits(r: Reach) -> void:
	for i in feet.size():
		var foot := feet[i]
		if not foot.planted:
			continue
		var leg := plan.legs[i]
		var hip := _hip(leg, foot)
		var ankle := _ankle(leg, foot, hip, _ball(leg, foot))
		var whole := plan.bones[leg.upper].length() + plan.bones[leg.lower].length()
		var now := hip.distance_to(ankle)
		r.legs.append(i)
		r.hips.append(hip)
		r.ankles.append(ankle)
		r.lows.append(ankle)
		var fold := SPREAD_FOLD if feet[i].is_spread() or plan.shelled else REACH_FOLD
		r.spans.append(Vector2(minf(whole * fold, now), maxf(whole * 0.965, now)))
	var front := plan.girdles[-1]
	var up := Vector3.ZERO
	for k in front.legs:
		up += feet[k].normal
		r.floor_at += feet[k].spot / front.legs.size()
	r.floor_up = up.normalized()
	r.floor_at.y = _supports[-1].ground
	for i in plan.trunk:
		var bone := plan.bones[i]
		var end := _carried(i, bone.tail)
		r.ends.append(end)
		var girth := bone.radius_tail * 1.05 + REACH_CLEAR * plan.hip_height
		r.clear.append(minf(girth, (end - r.floor_at).dot(r.floor_up)))


## Métapode couché : la cheville s'éloigne de la hanche, du côté où elle est au repos ; sous elle,
## à l'opposé du genou.
func _lying(leg: Plan.Leg, up: Vector3, base: Basis) -> Vector3:
	var out := plan.bones[leg.metapod].head - plan.bones[leg.upper].head
	if Vector2(out.x, out.z).length() < 0.05 * leg.reach:
		out = -leg.pole
	var away := base * out
	away.y = 0.0
	var flat := away.normalized() * sqrt(1.0 - REACH_LAID * REACH_LAID)
	return (flat + Vector3(0, REACH_LAID, 0)) * up.length()


## Cheville d'une patte pliée à fond sous un tronc descendu : le métapode se couche, juste ce qu'il
## faut. L'appui ne bouge pas.
func _crouched(leg: Plan.Leg, hip: Vector3, ankle: Vector3, ball: Vector3, base: Basis) -> Vector3:
	var whole := plan.bones[leg.upper].length() + plan.bones[leg.lower].length()
	var least := whole * REACH_FOLD * _crouch
	if ankle.distance_to(hip) >= least:
		return ankle
	var up := ankle - ball
	var low := _lying(leg, up, base)
	var near := 0.0
	var far := 1.0
	for k in 13:
		var half := (near + far) * 0.5
		ankle = ball + up.slerp(low, half)
		if ankle.distance_to(hip) < least:
			near = half
		else:
			far = half
	return ankle


## Où va un point du tronc quand il donne `bow` ; `free` : rang de la vertèbre libre qui le porte, à
## partir de 1 ; 0 pour le reste du tronc.
func _bowed(r: Reach, bow: Vector3, point: Vector3, free: int) -> Vector3:
	var from := r.pivot
	var at := r.pivot - Vector3(0, bow.z, 0)
	for k in free:
		at += Basis(r.side, bow.y + bow.x * k) * (r.joints[k] - from)
		from = r.joints[k]
	return at + Basis(r.side, bow.y + bow.x * free) * (point - from)


func _root_at(r: Reach, bow: Vector3) -> Vector3:
	return _bowed(r, bow, r.joints[-1], r.free.size())


## Pattes ni tendues à bout ni pliées à plat, ventre au-dessus du sol.
func _may_bow(r: Reach, bow: Vector3) -> bool:
	const LOOSE := 0.00001
	for k in r.hips.size():
		var hip := _bowed(r, bow, r.hips[k], 0)
		var span := hip.distance_to(r.ankles[k])
		if span > r.spans[k].y + LOOSE:
			return false
		if span < r.spans[k].x - LOOSE and hip.distance_to(r.lows[k]) < r.spans[k].x - LOOSE:
			return false
	for k in r.ends.size():
		var free := maxi(k + 1 - plan.trunk.find(r.free[0]), 0) if not r.free.is_empty() else 0
		var end := _bowed(r, bow, r.ends[k], mini(free, r.free.size()))
		if (end - r.floor_at).dot(r.floor_up) < r.clear[k] - LOOSE:
			return false
	return true


## Angle entre la ligne du garrot à la cible et la tête, vu de la cible, quand le cou mesure `neck`.
static func _corner(far: float, size: float, neck: float) -> float:
	return acos(clampf((far * far + size * size - neck * neck) / (2.0 * far * size), -1.0, 1.0))


## Tête et cou pour un tronc donné : remplit `yaw`, `pitch` et `nape`.
func _fit(r: Reach, bow: Vector3) -> void:
	if r.tip < 0:
		return
	var root := _root_at(r, bow)
	var goal := r.goal
	# Trop près ou sous le garrot : elle vise devant, à la même hauteur, et n'entre pas dans le sol.
	# Ce qui reste est au corps, qui recule.
	var to := goal - root
	var near := maxf(r.size - r.short * 0.5, 0.0)
	var beside := Vector2(to.y, to.dot(r.side)).length()
	near = sqrt(maxf(near * near - beside * beside, 0.0))
	goal += r.ahead * maxf(near - to.dot(r.ahead), 0.0)
	to = goal - root
	r.yaw = clampf(atan2(to.dot(r.side), maxf(to.dot(r.ahead), 0.3 * r.size)), -HEAD_YAW, HEAD_YAW)
	var flat := to.dot(Basis(Vector3.UP, r.heading + r.yaw).z)
	var far := maxf(Vector2(flat, to.y).length(), 0.001)
	var line := atan2(-to.y, flat)
	# Elle pique plus raide que la ligne du garrot à la cible, d'autant que la bouche est au bout du
	# museau ; dessous, la tête reste plus à plat. Toujours du même côté : jamais de bascule.
	var dive := atan2(-to.y, maxf(HEAD_STEEP * flat, 0.1 * r.size)) - r.face + r.slope - line
	var turn := 1.0 if r.face < 0.8 else -1.0
	var off := (
		turn * clampf(turn * dive, _corner(far, r.size, r.short), _corner(far, r.size, r.long))
	)
	var bent := bow.x * r.free.size() + bow.y
	var bend := minf(HEAD_BEND * (r.chain.size() + 1), 2.0)
	r.pitch = clampf(line + off - r.slope, r.chest_pitch + bent - bend, r.chest_pitch + bent + bend)
	r.nape = root
	if not r.chain.is_empty():
		var way := goal - _tip_frame(r) * r.arm - root
		var aim := way.normalized()
		var port := Basis(r.side, bent) * r.port
		var angle := port.angle_to(aim)
		var supple := NECK_BEND * (r.chain.size() + 1)
		if angle > supple:
			aim = port.slerp(aim, supple / angle)
		r.nape += aim * clampf(way.length(), r.short, r.long)


func _tip_frame(r: Reach) -> Basis:
	return Basis(Vector3.UP, r.heading + r.yaw) * Basis(Vector3.RIGHT, r.pitch)


## Pose le tronc, puis le cou et la tête, à `weight` du chemin vers la prise.
func _bow(r: Reach, bow: Vector3, weight: float) -> void:
	var aims := _neck_aims(r, _root_at(r, bow))
	bow *= weight
	for i in plan.trunk:
		var free := r.free.find(i) + 1
		if free == 0 and not r.free.is_empty() and plan.trunk.find(i) > plan.trunk.find(r.free[-1]):
			free = r.free.size()
		var at := _bowed(r, bow, pose[i].origin, free)
		_turned[i] = Basis(r.side, bow.y + bow.x * free) * _turned[i]
		pose[i] = Transform3D(_turned[i] * plan.bones[i].rest.basis, at)
	var carry := Basis(r.side, bow.y + bow.x * r.free.size())
	for k in r.chain.size():
		var i := r.chain[k]
		var before := carry * _turned[i]
		var along := (before * plan.bones[i].direction()).normalized()
		_turned[i] = Basis(Quaternion(along, along.slerp(aims[k], weight).normalized())) * before
		_hang(i)
	if r.tip >= 0:
		_turned[r.tip] = _turned[r.tip].orthonormalized().slerp(_tip_frame(r), weight)
		_roll_neck(r.chain, _turned[r.tip])
	# Le reste du cou et la tête, au-delà de la bouche, gardent leur assiette.
	for i in plan.neck:
		if not r.chain.has(i):
			_hang(i)
	_hang(plan.head)


## Raccroche un os de l'axe à celui qui le porte, sans changer son assiette.
func _hang(i: int) -> void:
	var bone := plan.bones[i]
	pose[i] = Transform3D(_turned[i] * bone.rest.basis, _carried(bone.parent, bone.head))


## Sens de chaque os du cou, du garrot `root` à la nuque : un arc régulier, bombé vers le haut,
## d'autant plus courbe que la nuque est proche.
func _neck_aims(r: Reach, root: Vector3) -> PackedVector3Array:
	var aims := PackedVector3Array()
	if r.chain.is_empty():
		return aims
	var way := r.nape - root
	var aim := way.normalized()
	var side := Basis(Vector3.UP, r.heading + r.yaw).x
	side = (side - aim * side.dot(aim)).normalized()
	var angles := PackedFloat32Array()
	angles.resize(r.chain.size())
	var flat := 0.0
	var tight := 4.0
	var chord := Vector2.ZERO
	for pass_index in 18:
		var curl := (flat + tight) * 0.5
		chord = Vector2.ZERO
		var along := 0.0
		for k in r.chain.size():
			var long := plan.bones[r.chain[k]].length()
			angles[k] = curl * ((along + long * 0.5) / r.long - 0.5)
			chord += Vector2(cos(angles[k]), sin(angles[k])) * long
			along += long
		if chord.length() > way.length():
			flat = curl
		else:
			tight = curl
	var lean := chord.angle()
	for angle in angles:
		aims.append(Basis(side, angle - lean) * aim)
	return aims
