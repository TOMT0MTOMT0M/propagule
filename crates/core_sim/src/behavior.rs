//! Conduite des cellules sauvages : fuir plus gros, chasser plus petit, sinon se nourrir.

use crate::grid::Grid;
use crate::rules::can_eat;
use crate::world::{Cell, Food};
use crate::{Rng, Vec2, UNITS_PER_UM};

/// Une cellule sauvage décide tous les `THINK_PERIOD` pas.
pub const THINK_PERIOD: u32 = 6;
/// Perception, au-delà de sa propre membrane : une part fixe et une part selon le rayon.
const SENSE_BASE: i32 = 40 * UNITS_PER_UM;
const SENSE_PER_RADIUS: i32 = 5;
/// En dessous de cette part de son rayon, une proie ne vaut pas la poursuite.
const WORTHWHILE: i32 = 3;
const WANDER: i32 = 70;
const FORAGE: i32 = 105;
const HURRY: i32 = 127;

/// Nouvelle intention de `cells[index]`. Une cellule repue (`sated`) laisse les
/// particules, mais chasse encore.
#[allow(clippy::too_many_arguments)]
pub fn think(
    index: usize,
    cells: &[Cell],
    cell_grid: &Grid,
    food: &[Food],
    food_grid: &Grid,
    sated: bool,
    size: i32,
    rng: &mut Rng,
) -> Vec2 {
    let me = &cells[index].body;
    let sense = SENSE_BASE + SENSE_PER_RADIUS * me.radius;
    // Distance de membrane à membrane ; les plus grandes cellules se sentent de plus loin.
    let reach = sense + me.radius + crate::rules::tier_radius(u8::MAX);
    let (mut threat, mut prey) = (None, None);
    for i in cell_grid.near(me.pos, reach) {
        let other = &cells[i].body;
        let gap = me.pos.to(other.pos).length() - me.radius - other.radius;
        if i == index || gap > sense {
            continue;
        }
        let candidate = Some((gap, cells[i].id, other.pos));
        if can_eat(other.radius, me.radius) {
            if threat.is_none() || candidate < threat {
                threat = candidate;
            }
        } else if can_eat(me.radius, other.radius)
            && other.radius * WORTHWHILE >= me.radius
            && (prey.is_none() || candidate < prey)
        {
            prey = candidate;
        }
    }
    if let Some((_, _, from)) = threat {
        return flee(me.pos, from, size);
    }
    if let Some((_, _, at)) = prey {
        return me.pos.to(at).with_length(HURRY);
    }
    if sated {
        return wander(me.pos, cells[index].wish, size, rng);
    }
    let close = food_grid
        .near(me.pos, sense)
        .map(|i| (me.pos.dist_sq(food[i].pos), food[i].id, food[i].pos))
        .min_by_key(|&(dist, id, _)| (dist, id));
    if let Some((dist, _, at)) = close {
        if dist <= i64::from(sense).pow(2) {
            return me.pos.to(at).with_length(FORAGE);
        }
    }
    wander(me.pos, cells[index].wish, size, rng)
}

/// Droit à l'opposé, en glissant le long des bords.
fn flee(pos: Vec2, from: Vec2, size: i32) -> Vec2 {
    let mut away = from.to(pos);
    let margin = 10 * UNITS_PER_UM;
    let blocked = |at: i32, d: i32| (at < margin && d < 0) || (at > size - margin && d > 0);
    let center = Vec2 {
        x: size / 2,
        y: size / 2,
    };
    let inward = pos.to(center);
    if blocked(pos.x, away.x) {
        away = Vec2 {
            x: 0,
            y: if away.y == 0 { inward.y } else { away.y },
        };
    }
    if blocked(pos.y, away.y) {
        away.y = 0;
        if away.x == 0 {
            away.x = inward.x;
        }
    }
    away.with_length(HURRY)
}

/// Garde son cap, en change de temps en temps, et revient toujours vers l'intérieur.
fn wander(pos: Vec2, wish: Vec2, size: i32, rng: &mut Rng) -> Vec2 {
    let margin = size / 16;
    let outside = |v: i32| v < margin || v > size - margin;
    if wish != Vec2::default() && !outside(pos.x) && !outside(pos.y) && rng.below(12) != 0 {
        return wish.with_length(WANDER);
    }
    let goal = Vec2 {
        x: rng.range(margin, size - margin),
        y: rng.range(margin, size - margin),
    };
    pos.to(goal).with_length(WANDER)
}
