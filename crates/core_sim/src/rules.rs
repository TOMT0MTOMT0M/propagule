//! Valeurs de règles de la phase cellule. Provisoires : à régler en jouant.

use creature_core::cell::angle::UNIT;
use creature_core::cell::CellStats;

use crate::UNITS_PER_UM;

/// Rayon d'une cellule adulte à chaque palier, en micromètres.
pub const TIER_RADIUS_UM: [i32; 8] = [8, 11, 15, 20, 27, 36, 49, 66];
pub const MAX_TIER: u8 = TIER_RADIUS_UM.len() as u8 - 1;
/// Palier d'un joueur qui entre en jeu.
pub const PLAYER_START_TIER: u8 = 3;

/// Rayon d'une particule de nourriture.
pub const FOOD_RADIUS: i32 = 2 * UNITS_PER_UM;
/// Sortes de nourriture, de la plus courante à la plus rare.
pub const FOOD_CRUMB: u8 = 0;
pub const FOOD_FIBER: u8 = 1;
pub const FOOD_DROP: u8 = 2;
pub const FOOD_PEARL: u8 = 3;
pub const FOOD_KINDS: u8 = FOOD_MATTER.len() as u8;
/// Matière d'un grain de chaque sorte.
const FOOD_MATTER: [i32; 4] = [45_000, 65_000, 100_000, 240_000];

/// Pas au plus entre deux bouchées d'une même série (1,6 s).
pub const STREAK_WINDOW: u32 = 48;
/// À partir de cette bouchée, la cellule est en appétit.
pub const APPETITE_STREAK: u32 = 5;

/// Poussée pendant l'effort, en [`UNIT`].
pub const BURST_VIGOR: i32 = UNIT * 8 / 5;
/// Pas entre la fin d'un effort et le suivant.
pub const BURST_RECHARGE: u32 = 90;

/// Une poursuite de la même proie s'arrête au bout de ce temps (4 s) : le chasseur est essoufflé.
/// Sa poussée baisse peu à peu jusque-là.
pub const CHASE_LIMIT: u32 = 120;
/// Pas d'essoufflement (6 s) : une cellule sauvage ne chasse plus, un joueur nage moins fort.
pub const WINDED: u32 = 180;
/// Poussée d'une cellule essoufflée, hors effort, en [`UNIT`].
pub const WINDED_VIGOR: i32 = UNIT * 3 / 5;

/// Un même prédateur ne récompense un frôlement qu'une fois dans ce délai (une minute).
pub const GRAZE_MEMORY: u32 = 1_800;

/// Le surcroît est atteint à cette fraction du palier suivant (un demi).
pub const SURPLUS_SHARE: i32 = 2;

pub fn food_matter(kind: u8) -> i32 {
    FOOD_MATTER[usize::from(kind.min(FOOD_KINDS - 1))]
}

/// Poussée hors effort après `chase` pas de poursuite, en [`UNIT`]. La même pour tous.
pub fn breath(chase: u32, winded: bool) -> i32 {
    if winded {
        return WINDED_VIGOR;
    }
    UNIT - (UNIT - WINDED_VIGOR) * chase.min(CHASE_LIMIT) as i32 / CHASE_LIMIT as i32
}

/// Digestion d'un pas : un quart plus vite en appétit, sans cumul.
pub fn appetite(rate: i32, streak: u32) -> i32 {
    if streak >= APPETITE_STREAK {
        rate + rate / 4
    } else {
        rate
    }
}

/// Énergie tirée de la matière digérée. Le corps d'un joueur, toujours en croissance, en garde
/// l'essentiel pour grandir ; une cellule sauvage en vit, sinon elle viderait le milieu.
pub fn energy_from(digested: i32, player: bool) -> i32 {
    if player {
        digested / 3
    } else {
        digested
    }
}

/// Durée d'un effort, en pas : la braise la règle (1 à 2,5 s).
pub fn burst_ticks(stats: &CellStats) -> u32 {
    (stats.ember / 4).clamp(30, 75) as u32
}

/// Énergie d'un pas d'effort, en plus de la nage.
pub fn burst_cost(capacity: i32) -> i32 {
    capacity / 250
}

/// Énergie sans laquelle l'effort ne part pas.
pub fn burst_floor(capacity: i32) -> i32 {
    capacity / 10
}

/// Énergie rendue par un frôlement.
pub fn graze_reward(capacity: i32) -> i32 {
    capacity / 10
}

/// Énergie que la sœur emporte à la division.
pub fn drains_to_sister(energy: i32) -> i32 {
    energy / 3
}

/// Ébauches proposées à la division ; le surcroît en ajoute une.
pub fn drafts_for(surplus: bool) -> u8 {
    2 + u8::from(surplus)
}

/// Une cellule en mange une autre si son rayon est au moins 5/4 du sien.
pub fn can_eat(eater_radius: i32, prey_radius: i32) -> bool {
    i64::from(eater_radius) * 4 >= i64::from(prey_radius) * 5
}

/// Palier transmis qui termine la phase : le quatrième.
pub const PHASE_GOAL_TIER: u8 = 6;

/// Fenêtre des bouches : sous un cinquième du rayon du mangeur, une proie est trop petite.
/// Les plus petites proies restent donc prenables jusqu'au palier qui termine la phase.
pub fn too_small(eater_radius: i32, prey_radius: i32) -> bool {
    i64::from(prey_radius) * 5 < i64::from(eater_radius)
}

/// Pourquoi une cellule n'en avale pas une autre. Les codes sont stables, 0 = elle peut.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum MealRefusal {
    /// Trop grosse : son rayon dépasse les quatre cinquièmes de celui du mangeur.
    TooBig = 1,
    /// Trop petite : elle file hors de la bouche (fenêtre des bouches).
    TooSmall = 2,
    /// Même lignée : une sœur.
    Kin = 3,
    /// Répit de naissance.
    Shielded = 4,
}

/// Ce que la taille seule interdit. `window` : fenêtre des bouches active.
pub fn size_refusal(window: bool, eater_radius: i32, prey_radius: i32) -> Option<MealRefusal> {
    if !can_eat(eater_radius, prey_radius) {
        Some(MealRefusal::TooBig)
    } else if window && too_small(eater_radius, prey_radius) {
        Some(MealRefusal::TooSmall)
    } else {
        None
    }
}

/// Énergie perdue au contact d'un prédateur qui n'avale pas.
pub fn touch_cost(capacity: i32) -> i32 {
    capacity / 20 * 3
}

/// `percent` pour cent de `value`.
pub fn percent(value: i32, percent: i32) -> i32 {
    (i64::from(value) * i64::from(percent) / 100) as i32
}

/// Rayon en unités pour un palier.
pub fn tier_radius(tier: u8) -> i32 {
    TIER_RADIUS_UM[usize::from(tier.min(MAX_TIER))] * UNITS_PER_UM
}

/// Carré du rayon, en µm² : échelle de tout ce qui dépend de l'aire.
fn square_um(radius: i32) -> i64 {
    i64::from(radius).pow(2) / i64::from(UNITS_PER_UM).pow(2)
}

/// Matière à digérer pour quitter ce palier.
pub fn growth_needed(tier: u8) -> i32 {
    (square_um(tier_radius(tier)) * 4_200) as i32
}

/// Matière que rend une cellule mangée.
pub fn matter_of(radius: i32) -> i32 {
    (square_um(radius) * 1_000) as i32
}

/// Énergie maximale : le corps, et surtout les greniers.
pub fn energy_capacity(stats: &CellStats, radius: i32) -> i32 {
    let per_square = i64::from(stats.area) * 300 + i64::from(stats.reserve) * 6_000;
    (square_um(radius) * per_square / i64::from(UNIT)) as i32
}

/// Matière avalée en attente ; ce qui dépasse est perdu.
pub fn gut_capacity(stats: &CellStats, radius: i32) -> i32 {
    (square_um(radius) * i64::from(stats.area) * 400 / i64::from(UNIT)) as i32
}

/// Matière transformée en un pas : par les cornues, et un peu par le corps lui-même. Une petite
/// cornue digère ainsi toujours plus que l'entretien et la nage ne coûtent.
pub fn digestion_rate(stats: &CellStats, radius: i32) -> i32 {
    let power = i64::from(stats.digestion) * 72 + i64::from(stats.area);
    (square_um(radius) * power / i64::from(UNIT)) as i32
}

/// Coût d'entretien d'un pas : la membrane (proportionnelle au rayon) et les organites.
pub fn upkeep(stats: &CellStats, radius: i32) -> i32 {
    let surface = i64::from(stats.perimeter) + i64::from(stats.organelles) * 6;
    (i64::from(radius) * surface / (i64::from(UNITS_PER_UM) * i64::from(UNIT))) as i32
}

/// Coût d'un pas de nage pour un effort donné (somme des tailles au carré actives, en `UNIT`).
/// Une grosse braise le réduit.
pub fn swim_cost(stats: &CellStats, radius: i32, effort: i64) -> i32 {
    let burn = i64::from(UNIT) + i64::from(stats.ember) * 10;
    (i64::from(radius) * effort * 50 / (i64::from(UNITS_PER_UM) * burn)) as i32
}
