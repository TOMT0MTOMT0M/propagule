//! Ce qu'on voit en naissant : chaque lieu a un sujet (mer, embouchure, glace, relief, volcan, lac)
//! tout près, en vue, et un cap de départ vers lui.
//!
//! `births.rs` choisit les places qui ont leur sujet à portée ; ici on dégage le sol entre les deux,
//! puis on vérifie la vue sur le sol fini, détail compris.

use super::grid::{column_gap, disc, COLUMNS, ROWS};
use super::height::Ground;
use super::relief::Continents;
use super::shore::lowest_mm;
use super::{cell_at, center_of, WorldMap, DEPTH_MM, WIDTH_MM};
use crate::Vec2;
use creature_core::cell::angle::{cos, sin, UNIT};

/// Le sujet d'un lieu de naissance.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Subject {
    Sea,
    /// Un grand cours d'eau à son embouchure.
    Mouth,
    Ice,
    /// Un versant qui domine le lieu.
    Slope,
    Volcano,
    Lake,
}

/// Le sujet d'un lieu, sa place, et le cap pour le voir en naissant.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Outlook {
    pub subject: Subject,
    pub at: Vec2,
    /// En degrés, de 0 à 359, depuis l'est vers le sud.
    pub heading: i32,
}

/// Hauteur des yeux à la naissance.
const EYE_MM: i32 = 1_500;
/// Le sol dégagé reste sous la ligne de vue d'autant ; plus bas devant l'eau, qu'une bosse cache.
const SPARE_MM: i32 = 1_500;
const SHORE_SPARE_MM: i32 = 3_000;
/// Le sol dégagé devant une embouchure reste au-dessus du fleuve.
const BESIDE_BED_MM: i32 = 1_600;

/// La case à `far` centièmes de case dans une direction.
pub fn beyond(from: usize, angle: u16, far: i32) -> usize {
    let step = |part: i32| {
        let mm = i64::from(part) * i64::from(far);
        let half = i64::from(UNIT) * 50;
        (mm + half).div_euclid(half * 2) as i32
    };
    shifted(from, step(cos(angle)), step(sin(angle)))
}

/// La case décalée d'autant de colonnes et de rangées.
pub fn shifted(from: usize, dx: i32, dy: i32) -> usize {
    let column = ((from % COLUMNS) as i32 + dx).rem_euclid(COLUMNS as i32) as usize;
    let row = ((from / COLUMNS) as i32 + dy).clamp(1, ROWS as i32 - 2) as usize;
    row * COLUMNS + column
}

fn toward(from: usize, to: usize) -> (i32, i32) {
    let dx = column_gap(from % COLUMNS, to % COLUMNS);
    (dx, (to / COLUMNS) as i32 - (from / COLUMNS) as i32)
}

/// Les cases d'un segment, ses deux bouts compris.
pub fn line(from: usize, to: usize) -> Vec<usize> {
    let (dx, dy) = toward(from, to);
    let steps = dx.abs().max(dy.abs()).max(1);
    let part = |whole: i32, k: i32| (2 * whole * k + steps).div_euclid(2 * steps);
    (0..=steps)
        .map(|k| shifted(from, part(dx, k), part(dy, k)))
        .collect()
}

/// Le cap (degrés, de l'est vers le sud) d'une case vers une autre.
pub fn heading(from: usize, to: usize) -> i32 {
    let (dx, dy) = toward(from, to);
    let ahead = |degrees: &i32| {
        let angle = (degrees * 65_536 / 360) as u16;
        cos(angle) * dx + sin(angle) * dy
    };
    (0..360).max_by_key(|d| (ahead(d), -d)).unwrap_or(0)
}

/// Abaisse le sol entre chaque lieu et son sujet, en vallon. Rend les cases à garder dégagées, sans
/// ravine, lac ni paroi. Les lacs, pas encore creusés, attendent [`open_banks`].
pub fn open_lanes(
    height: &mut [i32],
    world: &Continents,
    cells: &[usize; 10],
    views: &[(Subject, usize); 10],
) -> Vec<usize> {
    let mut lanes = Vec::new();
    for (&cell, &(subject, view)) in cells.iter().zip(views) {
        let lane = line(cell, view);
        let end = match subject {
            Subject::Sea | Subject::Mouth => 0,
            _ => height[view],
        };
        // Près d'un lac, la rive elle-même ; ailleurs, jusqu'au sujet.
        let kept = match subject {
            Subject::Lake => 1,
            Subject::Volcano | Subject::Slope => lane.len() / 2,
            _ => lane.len() - 1,
        };
        if subject != Subject::Lake {
            let (spare, least) = match subject {
                Subject::Sea => (SHORE_SPARE_MM, i32::MIN),
                // Plus bas que le lit, le vallon prendrait l'eau du fleuve.
                Subject::Mouth => (SPARE_MM, BESIDE_BED_MM),
                _ => (SPARE_MM, i32::MIN),
            };
            lower_lane(height, world, &lane, end, spare, least);
        }
        lanes.extend(lane[..=kept].iter().filter(|&&at| world.land[at]));
    }
    lanes
}

/// Dégage la rive des deux lacs qui font face à un lieu, sans descendre sous leur eau.
pub fn open_banks(
    height: &mut [i32],
    world: &Continents,
    cells: &[usize; 10],
    views: &[(Subject, usize); 10],
    basins: &[Basin],
) {
    for (&cell, &(_, view)) in cells.iter().zip(views) {
        let Some(basin) = basins.iter().find(|basin| basin.cells.contains(&view)) else {
            continue;
        };
        let mut lane = line(cell, view);
        let dry = lane.iter().position(|at| basin.cells.contains(at));
        lane.truncate(dry.unwrap_or(lane.len() - 1) + 1);
        let least = basin.rim + 300;
        lower_lane(height, world, &lane, basin.rim, SHORE_SPARE_MM, least);
    }
}

/// Une cuvette de lac : ses cases et le bord le plus bas, où sera l'eau.
pub struct Basin {
    pub cells: Vec<usize>,
    pub rim: i32,
}

/// Abaisse le sol sous le regard, du début de `lane` à sa fin, qui est à la hauteur `end`.
fn lower_lane(
    height: &mut [i32],
    world: &Continents,
    lane: &[usize],
    end: i32,
    spare: i32,
    least: i32,
) {
    let (cell, view) = (lane[0], lane[lane.len() - 1]);
    let (steps, eye) = (lane.len() as i32 - 1, height[cell] + EYE_MM);
    for (k, &at) in lane.iter().enumerate().skip(1) {
        let roof = eye + (end - eye) / steps.max(1) * k as i32 - spare;
        for (near, far) in disc(at, 2) {
            let low = lowest_mm(world.reach[near].max(0)).max(20).max(least);
            if world.land[near] && near != cell && near != view && height[near] > low {
                height[near] = height[near].min((roof + 2_500 * far).max(low));
            }
        }
    }
}

/// Un point du sol fini que l'on voit d'un lieu.
pub struct Glimpse {
    /// Distance aux pieds, en mètres.
    pub metres: i32,
    /// Hauteur du sol ou de l'eau au-dessus des pieds.
    pub above_mm: i32,
    pub cell: usize,
    pub at: Vec2,
    pub water: bool,
}

/// Les yeux d'un nouveau-né, là où il se tient sur le sol fini.
pub struct Eyes<'a> {
    ground: &'a Ground<&'a WorldMap>,
    cell: usize,
    feet: Vec2,
    level: i32,
}

impl<'a> Eyes<'a> {
    pub fn at(ground: &'a Ground<&'a WorldMap>, cell: usize) -> Self {
        let feet = ground.landing(center_of(cell));
        let level = ground.height_mm(feet.x.into(), feet.y.into());
        Self {
            ground,
            cell,
            feet,
            level,
        }
    }

    /// Le premier point qui convient, vu en regardant vers une case, à `reach` mètres au plus.
    pub fn first(&self, to: usize, reach: i32, fits: impl Fn(&Glimpse) -> bool) -> Option<i32> {
        const PACE: i32 = 5;
        let angle = (heading(self.cell, to) * 65_536 / 360) as u16;
        let (east, south) = (i64::from(cos(angle)), i64::from(sin(angle)));
        // La plus haute visée jusqu'ici : hauteur sur distance.
        let mut over = (i64::MIN / 1_000, 1);
        for metres in (PACE..=reach).step_by(PACE as usize) {
            let far = i64::from(metres);
            let x = i64::from(self.feet.x) + east * far * 1_000 / i64::from(UNIT);
            let y = i64::from(self.feet.y) + south * far * 1_000 / i64::from(UNIT);
            let at = Vec2 {
                x: x.rem_euclid(i64::from(WIDTH_MM)) as i32,
                y: y.clamp(0, i64::from(DEPTH_MM) - 1) as i32,
            };
            let cell = cell_at(at);
            let bed = self.ground.height_mm(x, y);
            let surface = self.ground.relief().lake_level_mm(cell).unwrap_or(0).max(0);
            let above_mm = bed.max(surface) - self.level;
            let rise = i64::from(above_mm - EYE_MM);
            if rise * over.1 <= over.0 * far {
                continue;
            }
            over = (rise, far);
            let glimpse = Glimpse {
                metres,
                above_mm,
                cell,
                at,
                water: bed < surface,
            };
            if fits(&glimpse) {
                return Some(glimpse.metres);
            }
        }
        None
    }
}

/// La meilleure case à `far` au plus qui convient : la plus petite clé.
pub fn best<K: Ord>(
    from: usize,
    far: i32,
    fits: impl Fn(usize) -> bool,
    key: impl Fn(usize, i32) -> K,
) -> Option<usize> {
    disc(from, far)
        .filter(|&(near, _)| near != from && fits(near))
        .min_by_key(|&(near, away)| (key(near, away), near))
        .map(|(near, _)| near)
}
