//! Valeurs de règles de la phase cellule. Provisoires : à régler en jouant.

use creature_core::cell::angle::UNIT;
use creature_core::cell::CellStats;

use crate::UNITS_PER_UM;

/// Rayon d'une cellule adulte à chaque palier, en micromètres.
pub const TIER_RADIUS_UM: [i32; 8] = [8, 11, 15, 20, 27, 36, 49, 66];
pub const MAX_TIER: u8 = TIER_RADIUS_UM.len() as u8 - 1;
/// Palier d'un joueur qui entre en jeu.
pub const PLAYER_START_TIER: u8 = 3;
/// Un joueur ne renaît jamais plus petit que cela.
pub const PLAYER_MIN_TIER: u8 = 1;

/// Rayon d'une particule de nourriture.
pub const FOOD_RADIUS: i32 = 2 * UNITS_PER_UM;
/// Matière d'une particule de nourriture.
pub const FOOD_MATTER: i32 = 60_000;

/// Une cellule en mange une autre si son rayon est au moins 5/4 du sien.
pub fn can_eat(eater_radius: i32, prey_radius: i32) -> bool {
    i64::from(eater_radius) * 4 >= i64::from(prey_radius) * 5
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
    (square_um(tier_radius(tier)) * 3_600) as i32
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

/// Matière que les cornues transforment en un pas.
pub fn digestion_rate(stats: &CellStats, radius: i32) -> i32 {
    (square_um(radius) * i64::from(stats.digestion) * 80 / i64::from(UNIT)) as i32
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
