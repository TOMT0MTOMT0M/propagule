//! Conduite des cellules sauvages : fuir plus gros, chasser plus petit, sinon se nourrir.

use crate::grid::Grid;
use crate::rules::percent;
use crate::world::{hunts, Cell, Food};
use crate::{Body, Rng, Vec2, UNITS_PER_UM};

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
/// Allure d'une meneuse : ses suiveuses peuvent la rattraper.
const LEAD: i32 = 75;
/// Une suiveuse à plus de cette distance de son poste vit sa vie.
const STRAY: i32 = 260 * UNITS_PER_UM;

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

/// Façon de se tenir d'une petite espèce (spec 021, règle 6 bis).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord)]
pub enum Grouping {
    /// Une grande espèce : chacune pour soi, sans place.
    #[default]
    Alone,
    Loose,
    Pairs,
    Files,
    Packs,
}

impl Grouping {
    /// Cellules par groupe.
    pub fn size(self) -> u32 {
        match self {
            Self::Alone | Self::Loose => 1,
            Self::Pairs => 2,
            Self::Files => 5,
            Self::Packs => 7,
        }
    }

    /// Une file se suit de proche en proche ; ailleurs, chacune se règle sur la meneuse.
    pub(crate) fn chained(self) -> bool {
        self == Self::Files
    }

    /// Poste de la cellule de rang `rank` (1 et plus) dans son groupe, d'après celle qu'elle
    /// suit. `reach` : somme de leurs deux rayons.
    pub(crate) fn post(self, rank: u32, guide: &Body, reach: i32) -> Vec2 {
        let (distance, angle) = match self {
            // Flanc à flanc : les corps étroits se touchent presque, les ronds se poussent.
            Self::Alone | Self::Loose | Self::Pairs => {
                (reach * 4 / 5, guide.angle().wrapping_add(1 << 14))
            }
            Self::Files => (reach * 11 / 10, guide.angle().wrapping_add(1 << 15)),
            // Une couronne qui ne tourne pas avec la meneuse, sans régularité de cristal.
            Self::Packs => {
                let uneven = (rank * 7 % 5) as i32;
                let angle = rank * 65_536 / (self.size() - 1) + rank * 2_654 % 5_000;
                (reach * (18 + uneven) / 20, angle as u16)
            }
        };
        let arm = Vec2 { x: distance, y: 0 }.rotated(angle);
        Vec2 {
            x: guide.pos.x + arm.x,
            y: guide.pos.y + arm.y,
        }
    }
}

/// Conduite d'une espèce sauvage : son caractère, son groupement, et trois réglages en pour cent
/// de l'ordinaire.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Manner {
    pub temperament: Temperament,
    pub grouping: Grouping,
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
            grouping: Grouping::Alone,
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
    /// Sous la moitié d'énergie : une suiveuse va chercher sa nourriture plus loin.
    pub hungry: bool,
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
    /// Poste à tenir et intention de celle qu'on suit ; `None` pour une meneuse ou une isolée.
    pub post: Option<Post>,
}

/// Ce qu'une suiveuse sait de son groupe.
pub struct Post {
    pub at: Vec2,
    /// Place et intention de celle qu'elle suit.
    pub guide: Vec2,
    pub wish: Vec2,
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
        let away = flee(me.pos, from, size);
        // Un groupe fuit d'un même côté : chacune penche vers la fuite de celle qu'elle suit.
        let guide = mind.post.as_ref().map(|p| p.guide);
        if let Some(guide) = guide.filter(|at| me.pos.to(*at).length() < STRAY) {
            let along = flee(guide, from, size);
            let both = Vec2 {
                x: away.x + along.x,
                y: away.y + along.y,
            };
            if both.length() >= FLEE {
                return (both.with_length(FLEE), 0);
            }
        }
        return (away, 0);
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
    if let Some(wish) = follow(me, food, food_grid, mind) {
        return (wish, 0);
    }
    if kind == Temperament::Ambusher && !mind.starving {
        return (Vec2::default(), 0);
    }
    if sated {
        return (wander(me.pos, cells[index].wish, size, rng), 0);
    }
    let grouped = mind.manner.grouping.size() > 1;
    let forage = if grouped && !mind.hungry {
        LEAD
    } else {
        FORAGE
    };
    if let (Temperament::Gregarious, false, Some((gap, _, at))) = (kind, grouped, mate) {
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
            return (me.pos.to(at).with_length(forage), 0);
        }
    }
    (wander(me.pos, cells[index].wish, size, rng), 0)
}

/// Tient son poste dans le groupe, en prenant au passage ce qui est tout près. `None` pour qui
/// n'a personne à suivre, est trop loin, ou n'a plus que la faim en tête.
fn follow(me: &Body, food: &[Food], food_grid: &Grid, mind: &Mind) -> Option<Vec2> {
    let post = mind.post.as_ref().filter(|_| !mind.hungry)?;
    let to = me.pos.to(post.at);
    let away = to.length();
    if away > STRAY {
        return None;
    }
    let leash = me.radius * 2;
    if !mind.sated && away < leash {
        let bite = food_grid
            .near(me.pos, leash)
            .map(|i| (me.pos.dist_sq(food[i].pos), food[i].id, food[i].pos))
            .min_by_key(|&(dist, id, _)| (dist, id));
        if let Some((_, _, at)) = bite.filter(|(dist, ..)| *dist <= i64::from(leash).pow(2)) {
            return Some(me.pos.to(at).with_length(LEAD));
        }
    }
    if away <= me.radius / 2 {
        return Some(post.wish.with_length(post.wish.length().min(LEAD)));
    }
    Some(to.with_length((LEAD / 2 + 20 * away / me.radius).min(FLEE)))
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
