//! Constantes des capacités, réunies ici pour être réglées. Sources : « B » =
//! `docs/references/biomecanique.md`, « P » = `docs/propositions/corps-et-competences.md`,
//! « à régler » = choix de jeu sans source. Suffixe `_PM` : en millièmes.

// --- Matière (g/cm³ en millièmes, donc mg pour 1 000 mm³) ---

/// Muscle 1,06 (B §5.3).
pub const MUSCLE_DENSITY_PM: u64 = 1_060;
/// Os compact 1,8 (B §5.3).
pub const BONE_DENSITY_PM: u64 = 1_800;
/// Le reste : viscères, sang, graisse (0,9). À régler.
pub const SOFT_DENSITY_PM: u64 = 970;
/// Cuirasse 1,8 (P §2.3).
pub const ARMOR_DENSITY_PM: u64 = 1_800;
/// Kératine d'une griffe, environ 1,3.
pub const CLAW_DENSITY_PM: u64 = 1_300;
/// Une voile pèse 150 g/m². À régler.
pub const VEIL_MG_PER_1000_MM2: u64 = 150;
/// Air des poumons, en part du volume du corps : environ 60 ml/kg chez les mammifères.
pub const LUNG_AIR_PM: u64 = 60;
/// Place réservée aux viscères dans un segment d'axe, et aux tendons et vaisseaux dans un
/// membre, en 255es du volume. Le muscle qui ne tient pas est réduit. À régler.
pub const AXIS_VISCERA: u64 = 60;
pub const LIMB_VISCERA: u64 = 20;

// --- Muscle ---

/// Tension spécifique 250 mN/mm² (B §3.1 : 200 à 300).
pub const MUSCLE_TENSION_MN_MM2: u64 = 250;
/// Un muscle penné a des fibres courtes et nombreuses : sa section utile vaut plusieurs fois la
/// coupe de l'enveloppe (B §3.1). Pour la force seulement, pas pour la puissance. À régler.
pub const PENNATION: u64 = 4;
/// Bras de levier de 5 % à 30 % de l'os (P §2.2).
pub const LEVER_MIN_PM: u64 = 50;
pub const LEVER_SPAN_PM: u64 = 250;
/// Puissance soutenue à 1 kg de corps : 100 W/kg de muscle, × M^-0,17 (P §3.1).
pub const SUSTAINED_MW_PER_KG: u64 = 100_000;
/// Puissance de pointe sur puissance soutenue (P §3.1).
pub const PEAK_PM: u64 = 2_500;
/// Effet des fibres rapides : ± 30 % sur la pointe, l'inverse sur le soutenu (P §3.1).
pub const FAST_SWING_PM: u64 = 300;
/// Rendement du muscle, énergie de la nourriture vers travail (B §3.2 : 20 à 25 %).
pub const MUSCLE_EFFICIENCY_PM: u64 = 250;

// --- Course ---

/// Froude au sprint (en millièmes) selon la masse en grammes (P §3.2, à régler).
pub const SPRINT_FROUDE: [(u64, u64); 6] = [
    (10, 15_000),
    (1_000, 40_000),
    (30_000, 50_000),
    (100_000, 45_000),
    (600_000, 15_000),
    (5_000_000, 3_000),
];
/// Plafond du Froude au sprint : `Fr = brut · plafond / (brut + plafond)`, où `brut` est la courbe
/// ci-dessus fois muscle, levier, posture et cuirasse. Les corps lents changent peu, les rapides
/// beaucoup, l'ordre reste à pattes égales. Choix de jeu (décision 95), sous les vrais coureurs de même masse :
/// `docs/systemes/creatures-pose-et-allures.md`, « Vitesse de pointe ».
pub const SPRINT_FROUDE_CEILING_PM: u64 = 18_000;
/// Froude de la marche confortable, du passage au trot ou à la course, du galop (B §1.2).
pub const WALK_FROUDE_PM: u64 = 250;
pub const TROT_FROUDE_PM: u64 = 500;
pub const GALLOP_FROUDE_PM: u64 = 2_500;
/// Part de muscle d'appui de référence et bornes de son effet (P §3.2).
pub const STANCE_REFERENCE_PM: u64 = 200;
pub const STANCE_RANGE_PM: (u64, u64) = (400, 1_500);
/// Effet du levier : référence 10 % (coureur, B §3.3), bornes à régler.
pub const RUN_LEVER_PM: u64 = 100;
pub const RUN_LEVER_RANGE_PM: (u64, u64) = (600, 1_250);
/// Posture : la moitié pour un corps écarté (P §3.2).
pub const SPRAWLED_PM: u64 = 500;
/// Au-delà, les os d'appui interdisent galop et saut. Poids au repos sur section d'os. À régler.
pub const BONE_LIMIT_KPA: u64 = 2_000;
/// Longueur de patte utile selon le pied : plante, doigts, sabot. À régler.
pub const FOOT_LENGTH_PM: [u64; 3] = [1_000, 1_050, 1_100];
/// Reptation : Froude sur la longueur du corps, et part de muscle d'axe de référence. À régler.
pub const CRAWL_FROUDE_PM: u64 = 100;
pub const CRAWL_REFERENCE_PM: u64 = 250;

// --- Endurance ---

/// Plafond aérobie : 10 × le repos (B §1.4), × 1,5 (fibres lentes) à 0,7 (rapides) (P §3.3).
pub const AEROBIC_SCOPE: u64 = 10;
pub const AEROBIC_SLOW_PM: u64 = 1_500;
pub const AEROBIC_FAST_PM: u64 = 700;
/// Coût de course à 1 kg : 10,7 J/kg/m, × M^-0,32 (Taylor 1982, B §1.4).
pub const RUN_COST_MJ_PER_KG_M: u64 = 10_700;
/// Réserve de souffle : 8 s de tous les muscles à leur pointe (P §3.3, à régler).
pub const BREATH_SECONDS: u64 = 8;

// --- Saut ---

/// Travail d'une contraction : 70 J/kg (B §3.1 : 50 à 80).
pub const JUMP_WORK_J_PER_KG: u64 = 70;
/// Puissance maximale du muscle : 250 W/kg (Weis-Fogh et Alexander 1977, B §3.2).
pub const JUMP_POWER_W_PER_KG: u64 = 250;
/// Amplification d'un tendon plein : 1 + 3 (P §3.4).
pub const TENDON_GAIN_PM: u64 = 3_000;
/// Part de la vitesse de sprint gardée dans un saut avec élan. À régler.
pub const RUN_UP_PM: u64 = 500;

// --- Vol ---

/// Coup de pouce sur la puissance de vol (P §3.5).
pub const FLIGHT_BONUS_PM: u64 = 1_200;
/// Muscle de vol utile, au plus un quart de la masse : ordre de grandeur haut chez l'oiseau
/// (de mémoire, à vérifier). Au-delà, le muscle pèse sans aider. Ajout à la proposition.
pub const FLIGHT_MUSCLE_MAX_PM: u64 = 250;
/// Charge alaire au-delà de laquelle une voile ne porte plus : 200 N/m² (P §3.5).
pub const MAX_WING_LOADING_MN_M2: u64 = 200_000;
/// Masse volumique de l'air 1,2 kg/m³, portance maximale 1,5, coefficient d'Oswald 0,8 (B §4.1).
pub const AIR_DENSITY_PM: u64 = 1_200;
pub const LIFT_MAX_PM: u64 = 1_500;
pub const OSWALD_PM: u64 = 800;
/// Traînée sans portance d'une vraie aile (P §3.5), et d'une membrane tendue entre des pattes
/// d'appui : donne une finesse proche de 2 comme chez les phalangers (B §4.7).
pub const WING_DRAG_PM: u64 = 30;
pub const PATAGIUM_DRAG_PM: u64 = 150;
/// Croisière à 1,45 × la vitesse minimale (P §3.5).
pub const FLIGHT_CRUISE_PM: u64 = 1_450;
/// Rendement de l'aile battue (P §3.5).
pub const FLAP_EFFICIENCY_PM: u64 = 700;
/// Voler par à-coups demande de monter, pas seulement de tenir : pointe ≥ 1,5 × la croisière.
/// Ajout à la proposition, à régler.
pub const BURST_MARGIN_PM: u64 = 1_500;

/// Traînée du corps en vol : 0,0055 m² × M^(2/3) (`docs/references/vol-et-nage.md`).
pub const BODY_DRAG_MM2: u64 = 5_500;
/// 1,08 · √9,81 · 1,2^(-1/3) (Pennycuick 1990, B §4.3), ramené aux mm et aux millihertz.
pub const BEAT_FACTOR: u128 = 100_656_000;

// --- Nage : (rendement, traînée en profondeur) en millièmes (P §3.6) ---

pub const PADDLE_WEBBED: (u64, u64) = (330, 20);
/// Pattes sans palmure. À régler.
pub const PADDLE_BARE: (u64, u64) = (180, 20);
pub const UNDULATION: (u64, u64) = (600, 20);
pub const TAIL_BLADE: (u64, u64) = (800, 12);
pub const UNDERWATER_WINGS: (u64, u64) = (700, 15);
pub const JET: (u64, u64) = (300, 15);
/// En surface, la traînée de vague l'emporte (P §3.6, B §5.3).
pub const SURFACE_DRAG_PM: u64 = 50;
/// Longueur du corps sur son rayon à partir de laquelle il ondule. À régler.
pub const SLENDER_RATIO: u64 = 14;
/// Densité entre laquelle on se tient entre deux eaux.
pub const NEUTRAL_DENSITY_PM: (u64, u64) = (980, 1_030);
/// Apnée à 1 kg, × M^0,25 (réserve ∝ M, dépense ∝ M^0,75). À régler.
pub const BREATH_HOLD_MS: u64 = 45_000;

// --- Fouissage ---

/// Résistance des sols en kPa : meuble, terre, argile, roche (P §3.7, incertain dans B §7).
pub const SOIL_KPA: [u64; 4] = [300, 1_000, 3_000, 10_000];
/// Épaisseur du tranchant d'une griffe, en mm. À régler.
pub const CLAW_EDGE_MM: u64 = 2;
/// Rendement (B §7 : 0,1 à 0,3) d'une pelle de référence, et bornes de l'effet de la pelle.
pub const DIG_EFFICIENCY_PM: u64 = 200;
pub const SHOVEL_RANGE_PM: (u64, u64) = (250, 1_500);
/// Une patte gratte pendant que l'autre ramène. À régler.
pub const DIG_DUTY_PM: u64 = 500;
/// Surface des griffes sur section du tunnel, pour la pelle de référence. À régler.
pub const SHOVEL_REFERENCE_PM: u64 = 80;
/// Temps de jeu : on creuse 100 fois plus vite que nature (P §3.7).
pub const DIG_TIME_SCALE: u64 = 100;

// --- Grimpe ---

/// Force de prise sur poids, au moins (P §3.8).
pub const GRIP_MARGIN: u64 = 2;
/// Part de la force des tireurs qui serre vraiment. À régler.
pub const GRIP_YIELD_PM: u64 = 200;
/// Courbure à partir de laquelle une griffe accroche, en degrés. À régler.
pub const HOOK_DEGREES: u64 = 60;
/// Ce que porte une griffe, par mm² de section. À régler.
pub const CLAW_LOAD_MN_MM2: u64 = 8_000;
/// Pelotes : 0,1 N/mm² (P §3.8).
pub const PAD_ADHESION_MN_MM2: u64 = 100;
/// Part de la puissance qui fait monter (P §3.8).
pub const CLIMB_YIELD_PM: u64 = 500;

// --- Pièces de surface et sens (spec 011) ---

/// Place d'office des yeux, sur la longueur de la tête, et leur angle depuis le dessus (256 pas).
/// Celle de `creature_mesh::coat` : la changer déplacerait les yeux des corps existants.
pub const IMPLIED_EYE_ALONG_PM: i32 = 400;
pub const IMPLIED_EYE_ANGLE: u8 = 48;
/// Fente d'office, sur la longueur de la tête. Même remarque.
pub const IMPLIED_MOUTH_PM: i32 = 620;
/// Angle de la ligne haute des yeux. À régler.
pub const CROWN_ANGLE: u8 = 20;
/// Demi-ouverture du cône d'un œil de côté, puis d'un œil tourné vers l'avant, dont l'orbite plus
/// profonde rétrécit le champ. À régler.
pub const EYE_HALF_ANGLE_DEG: (i64, i64) = (80, 68);
/// Ouverture de l'orbite vers l'avant : à l'arrière de la tête, puis ce qui s'ajoute au museau,
/// comme le cube de l'attache et comme sa puissance sixième. Le dernier terme ne touche que les
/// yeux franchement en avant. À régler.
pub const GAZE_TILT_PM: (i64, i64, i64) = (250, 2_500, 7_000);
/// Puissance sixième de l'attache à partir de laquelle l'œil est tout à fait en avant (attache
/// d'environ 198, la plus avancée des lignes de trame). À régler.
pub const FRONT_EYE_PM: i64 = 210;
/// Portée de vue de nuit d'un œil de 1 mm ; elle croît comme le diamètre à la puissance 2/3 :
/// 45 % de la portée de jour pour 20 mm. À régler.
pub const NIGHT_SIGHT_PM: u64 = 61;
/// Masse d'une bouchée, sur le volume de la gueule (mg par mm³, en millièmes). À régler.
pub const BITE_FILL_PM: u64 = 1_000;
/// Part de la tête qui dépasse devant une bouche dite basse. À régler.
pub const LOW_MOUTH_PM: i32 = 250;
/// Le cou tendu vers le sol pique au plus de cette part de sa longueur. À régler.
pub const REACH_DROP_PM: i64 = 700;
/// Chair d'une mâchoire, sur le cylindre de la fente et du crâne. À régler.
pub const JAW_PM: u64 = 400;
/// Boyaux longs du brouteur, en part de la masse du corps (spec 011 §4). À régler.
pub const GRAZER_GUT_PM: u64 = 60;
