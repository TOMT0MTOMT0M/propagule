//! Conduite des cellules sauvages : fuir plus gros, chasser plus petit, sinon se nourrir.

use crate::grid::Grid;
use crate::rules::percent;
use crate::world::{hunts, Cell, Food};
use crate::{Rng, Vec2, UNITS_PER_UM};

/// Une cellule sauvage décide tous les `THINK_PERIOD` pas.
pub const THINK_PERIOD: u32 = 6;
/// Perceptions, au-delà de sa propre membrane : une part fixe et une part selon le rayon.
/// La nourriture se sent de loin, une proie de plus près, un danger au dernier moment : on
/// voit donc venir un chasseur, et une proie se laisse approcher.
const SENSE_BASE: i32 = 40 * UNITS_PER_UM;
const SENSE_PER_RADIUS: i32 = 5;
const HUNT_BASE: i32 = 20 * UNITS_PER_UM;
const HUNT_PER_RADIUS: i32 = 1;
const ALARM_BASE: i32 = 20 * UNITS_PER_UM;
/// En dessous de cette part de son rayon, une proie ne vaut pas la poursuite.
const WORTHWHILE: i32 = 3;
const WANDER: i32 = 70;
const FORAGE: i32 = 105;
/// Un chasseur ne va pas à pleine poussée : une proie qui réagit peut le distancer.
const HUNT: i32 = 65;
const HURRY: i32 = 127;
/// Une cellule sauvage qui fuit ne donne pas tout : un poursuivant décidé la rattrape.
const FLEE: i32 = 100;

/// Caractère d'une espèce sauvage.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Temperament {
    #[default]
    Plain,
    Shy,
    Opportunist,
    Ambusher,
    Gregarious,
}

/// Conduite d'une espèce sauvage : son caractère, et trois réglages en pour cent de l'ordinaire.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Manner {
    pub temperament: Temperament,
    /// Distance où elle remarque un danger.
    pub vigilance: i32,
    /// Distance où elle part en chasse.
    pub reach: i32,
    /// Allure, en toute occasion.
    pub pace: i32,
}

impl Default for Manner {
    fn default() -> Self {
        Temperament::Plain.into()
    }
}

impl From<Temperament> for Manner {
    fn from(temperament: Temperament) -> Self {
        Self {
            temperament,
            vigilance: 100,
            reach: 100,
            pace: 100,
        }
    }
}

impl Manner {
    /// Une intention, à l'allure de l'espèce.
    pub fn paced(&self, wish: Vec2) -> Vec2 {
        if self.pace == 100 {
            return wish;
        }
        wish.with_length(percent(wish.length(), self.pace).min(HURRY))
    }

    /// Longueurs de l'intention en fuite et en chasse.
    pub fn flight_and_hunt(&self) -> (i32, i32) {
        let hunt = match self.temperament {
            Temperament::Ambusher => HURRY,
            _ => HUNT,
        };
        let paced = |wish| percent(wish, self.pace).min(HURRY);
        (paced(FLEE), paced(hunt))
    }
}

/// Ce qui règle la décision d'une cellule.
pub struct Mind<'a> {
    pub manner: Manner,
    pub sated: bool,
    /// Sous un quart d'énergie.
    pub starving: bool,
    /// Essoufflée par une poursuite : ne chasse pas.
    pub winded: bool,
    /// Perceptions, en pour cent.
    pub light: i32,
    /// Fenêtre des bouches active.
    pub window: bool,
    /// Cellules en surcroît, qu'on sent de plus loin. Trié.
    pub glowing: &'a [u32],
}

/// Nouvelle intention de `cells[index]`. Une cellule repue (`sated`) ne mange ni ne
/// chasse. Les chasseurs s'écartent d'un joueur qui vient de naître. Rend aussi la proie
/// poursuivie, 0 sans poursuite.
#[allow(clippy::too_many_arguments)]
pub fn think(
    index: usize,
    cells: &[Cell],
    cell_grid: &Grid,
    food: &[Food],
    food_grid: &Grid,
    mind: &Mind,
    size: i32,
    rng: &mut Rng,
) -> (Vec2, u32) {
    let me = &cells[index].body;
    let (sated, kind) = (mind.sated, mind.manner.temperament);
    let sense = percent(SENSE_BASE + SENSE_PER_RADIUS * me.radius, mind.light);
    // Distance de membrane à membrane ; les plus grandes cellules se sentent de plus loin.
    let far = if mind.glowing.is_empty() {
        sense
    } else {
        sense * 3 / 2
    };
    let reach = far + me.radius + crate::rules::tier_radius(u8::MAX);
    let mut hunt = percent(HUNT_BASE + HUNT_PER_RADIUS * me.radius, mind.light);
    let mut alarm = percent(ALARM_BASE + me.radius, mind.light);
    match kind {
        Temperament::Shy => (alarm, hunt) = (alarm * 3, hunt / 2),
        Temperament::Opportunist => alarm /= 2,
        Temperament::Plain | Temperament::Ambusher | Temperament::Gregarious => {}
    }
    alarm = percent(alarm, mind.manner.vigilance);
    hunt = percent(hunt, mind.manner.reach);
    let mut mate = None;
    let (mut threat, mut prey, mut newborn) = (None, None, None);
    for i in cell_grid.near(me.pos, reach) {
        let other = &cells[i].body;
        let gap = me.pos.to(other.pos).length() - me.radius - other.radius;
        let glows = mind.glowing.binary_search(&cells[i].id).is_ok();
        if i == index || gap > if glows { sense * 3 / 2 } else { sense } {
            continue;
        }
        let candidate = Some((gap, cells[i].id, other.pos));
        if cells[i].species == cells[index].species
            && cells[i].owner.is_none()
            && (mate.is_none() || candidate < mate)
        {
            mate = candidate;
        }
        if hunts(mind.window, &cells[i], &cells[index]) {
            if gap <= alarm && (threat.is_none() || candidate < threat) {
                threat = candidate;
            }
        } else if !hunts(mind.window, &cells[index], &cells[i]) {
            continue;
        } else if cells[i].shield > 0 {
            if newborn.is_none() || candidate < newborn {
                newborn = candidate;
            }
        } else if !sated
            && !mind.winded
            && gap <= if glows { hunt * 3 / 2 } else { hunt }
            && other.radius * WORTHWHILE >= me.radius
            && (prey.is_none() || candidate < prey)
        {
            prey = candidate;
        }
    }
    if let Some((_, _, from)) = threat.or(newborn) {
        return (flee(me.pos, from, size), 0);
    }
    if let Some((gap, id, at)) = prey {
        // L'opportuniste prend ce qui est le plus près.
        let grain_nearer = kind == Temperament::Opportunist
            && food_grid
                .near(me.pos, sense)
                .any(|i| me.pos.dist_sq(food[i].pos) < i64::from(gap + me.radius).pow(2));
        if !grain_nearer {
            let speed = if kind == Temperament::Ambusher {
                HURRY
            } else {
                HUNT
            };
            return (me.pos.to(at).with_length(speed), id);
        }
    }
    if kind == Temperament::Ambusher && !mind.starving {
        return (Vec2::default(), 0);
    }
    if sated {
        return (wander(me.pos, cells[index].wish, size, rng), 0);
    }
    if let (Temperament::Gregarious, Some((gap, _, at))) = (kind, mate) {
        if gap > sense / 3 {
            return (me.pos.to(at).with_length(FORAGE), 0);
        }
    }
    let close = food_grid
        .near(me.pos, sense)
        .map(|i| (me.pos.dist_sq(food[i].pos), food[i].id, food[i].pos))
        .min_by_key(|&(dist, id, _)| (dist, id));
    if let Some((dist, _, at)) = close {
        if dist <= i64::from(sense).pow(2) {
            return (me.pos.to(at).with_length(FORAGE), 0);
        }
    }
    (wander(me.pos, cells[index].wish, size, rng), 0)
}

/// Proie qu'une cellule de joueur poursuit, 0 sans poursuite : la plus proche de celles vers
/// qui elle nage, à portée de chasse. Un joueur s'essouffle comme une cellule sauvage.
pub fn pursued(index: usize, cells: &[Cell], grid: &Grid, window: bool) -> u32 {
    let (me, wish) = (&cells[index].body, cells[index].wish);
    let range = HUNT_BASE + HUNT_PER_RADIUS * me.radius;
    let ahead = |to: Vec2| {
        let along = i64::from(to.x) * i64::from(wish.x) + i64::from(to.y) * i64::from(wish.y);
        // À moins de 45° environ du cap voulu.
        along * 10 > i64::from(to.length()) * i64::from(wish.length()) * 7
    };
    grid.near(me.pos, range + 2 * me.radius)
        .filter(|&i| i != index && cells[i].shield == 0 && hunts(window, &cells[index], &cells[i]))
        .map(|i| (me.pos.to(cells[i].body.pos), &cells[i]))
        .map(|(to, prey)| (to.length() - me.radius - prey.body.radius, prey.id, to))
        .filter(|&(gap, _, to)| gap <= range && ahead(to))
        .min_by_key(|&(gap, id, _)| (gap, id))
        .map_or(0, |(_, id, _)| id)
}

/// Le chasseur à bout de souffle se détourne de sa proie.
pub fn give_up(pos: Vec2, quarry: Vec2) -> Vec2 {
    quarry.to(pos).with_length(WANDER)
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
    away.with_length(FLEE)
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
