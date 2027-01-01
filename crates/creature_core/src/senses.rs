//! Sens d'un corps : ce que voient ses yeux, ce qu'atteint sa bouche. Mesurés en entiers sur les
//! capsules de la pose de repos, jamais sur le maillage.
//!
//! # Vue
//!
//! On échantillonne l'horizon : [`RAYS`] directions horizontales, une tous les 3°. Un œil voit une
//! direction si elle est dans son cône et si aucune capsule du corps ne la barre. Les capsules
//! sont remplacées par des boules posées le long de leur axe, au plus à un rayon l'une de l'autre.
//!
//! L'orbite regarde vers l'extérieur de la peau, à demi redressée vers l'horizon, et s'ouvre vers
//! l'avant à mesure que l'œil avance sur la tête, comme sur un crâne ovoïde : la capsule seule,
//! presque un cylindre, ne donnerait que des yeux de côté. Pour la même raison, le museau devant
//! l'œil ne barre pas la vue : le regard passe au-dessus. Un œil posé au pied d'un pédoncule est au
//! bout du pédoncule, comme sur la peau ; et la chair soudée à l'os de l'œil (pédoncules, croissant,
//! rayons) ne le gêne pas non plus : le globe en dépasse.
//!
//! Tout cela ne vaut que sur un crâne, l'os qui finit l'axe. Sur le cou ou le tronc, l'œil n'a pas
//! avancé d'un pas sur la tête, où qu'il soit sur son os : il regarde de côté, et la chair devant
//! lui barre la vue.

use crate::fixed::{cos_turn, icbrt, sin_turn, UNIT};
use crate::layout::{Layout, PlacedSegment};
use crate::part::{dot, unit, worn, Diet, Frame, Part, PartKind, Place, Spot, UNDER};
use crate::recipe::{Recipe, SegmentKind};
use crate::stats::Support;
use crate::tissue::Joint;
use crate::tuning::*;

/// Directions de l'horizon.
const RAYS: usize = 120;
const DEGREES_PER_RAY: u64 = 360 / RAYS as u64;
/// Boules par capsule, au plus.
const MAX_BALLS: i32 = 24;
/// Cosinus, en %, sous lequel un membre ne pousse plus dans le sens de l'œil.
const STALK_ALIGN_PC: i64 = 97;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Senses {
    /// Part de l'horizon vue par un œil au moins, en degrés.
    pub field_deg: u64,
    /// Part vue à la fois par un œil gauche et un œil droit, en degrés.
    pub overlap_deg: u64,
    /// Arc aveugle d'un seul tenant autour de l'arrière, en degrés.
    pub blind_rear: u64,
    /// Hauteur de l'œil le plus haut au-dessus du sol, au repos.
    pub eye_height_mm: u64,
    /// Portée de vue de nuit, en millièmes de celle de jour.
    pub night_pm: u64,
    /// Jusqu'où la bouche va devant l'appui avant (l'épaule), cou tendu vers une plante.
    pub mouth_reach_mm: u64,
    /// Masse d'une bouchée, en millièmes de celle du corps.
    pub bite_pm: u64,
    /// Il faut baisser la tête pour manger : la bouche n'est pas sous la tête.
    pub head_down: bool,
    /// `None` : la recette n'en dit rien.
    pub diet: Option<Diet>,
}

struct Ball {
    /// Segment de la recette, et distance le long de son axe.
    source: usize,
    along: i32,
    center: [i64; 3],
    radius: i64,
}

impl Senses {
    pub(crate) fn measure(recipe: &Recipe, layout: &Layout, feet: &[Support], mass_g: u64) -> Self {
        let mut senses = Self {
            diet: recipe.diet(),
            ..Self::default()
        };
        let ground = layout.bounds().0[1];
        let parts = worn(recipe, layout);
        senses.look(recipe, layout, &parts, ground);
        let mouth = parts.iter().find(|p| p.kind == PartKind::Mouth);
        if let Some((mouth, spot)) = mouth.and_then(|m| Some((m, Spot::of(layout, m.place)?))) {
            senses.mouth_reach_mm = reach(layout, feet, mouth.place, &spot, ground);
            // La bouchée : longueur de fente au carré, sur la largeur que la tête permet.
            // Ce que le crâne ne montre pas ne mord pas.
            let most = crate::head::full_mouth_mm(recipe, mouth).unwrap_or(mouth.size);
            let size = u64::from(mouth.size.min(most));
            let volume = size * size * size.min(2 * spot.radius as u64);
            let bite_mg = volume * BITE_FILL_PM / 1_000;
            senses.bite_pm = bite_mg / mass_g.max(1);
            let index = layout.segments().iter();
            let tip = (index.enumerate()).any(|(i, s)| {
                s.source == usize::from(mouth.place.segment) && layout.is_axis_tip(i)
            });
            let ahead = (spot.reach - spot.along) * 1_000 / spot.reach;
            let under = mouth.place.angle == UNDER && (!tip || ahead >= LOW_MOUTH_PM);
            senses.head_down = !under;
        }
        senses
    }

    fn look(&mut self, recipe: &Recipe, layout: &Layout, parts: &[Part], ground: i32) {
        let balls = balls(layout);
        // Vu par un œil gauche, droit, ou médian.
        let mut seen = [[false; RAYS]; 3];
        for eye in parts.iter().filter(|p| p.kind == PartKind::Eye) {
            for angle in eye.angles() {
                let place = Place { angle, ..eye.place };
                let Some(spot) = Spot::of(layout, place) else {
                    continue;
                };
                let side = match angle {
                    0 | UNDER => 2,
                    a if a < UNDER => 0,
                    _ => 1,
                };
                let stalk = stalk(layout, place, &spot);
                let position = stalk.map_or(spot.position, |s| s.end);
                let height = (position[1] - ground).max(0) as u64;
                self.eye_height_mm = self.eye_height_mm.max(height);
                // La lumière captée croît comme la surface de l'œil ; la portée, moins vite.
                let bright = icbrt(u128::from(eye.size).pow(2) * 1_000_000_000);
                let night = (bright * NIGHT_SIGHT_PM / 1_000).min(1_000);
                self.night_pm = self.night_pm.max(night);
                let skull = on_skull(layout, place);
                let ahead = advance(layout, place);
                let gaze = gaze(layout, place);
                let cone = cos_turn(half_angle_deg(ahead), 180);
                let from = position.map(i64::from);
                let snout =
                    |b: &&Ball| b.source == usize::from(place.segment) && b.along > spot.along;
                let own = |b: &&Ball| welded(recipe, b.source, usize::from(place.segment));
                let body = balls.iter().filter(|b| !skull || (!snout(b) && !own(b)));
                let body: Vec<Screen> = body.filter_map(|b| Screen::of(b, from)).collect();
                for (ray, seen) in seen[side].iter_mut().enumerate() {
                    *seen |= sees((gaze, cone), ray, &body);
                }
            }
        }
        let [left, right, median] = seen;
        let any = |ray: usize| left[ray] || right[ray] || median[ray];
        let degrees = |count: usize| count as u64 * DEGREES_PER_RAY;
        self.field_deg = degrees((0..RAYS).filter(|r| any(*r)).count());
        self.overlap_deg = degrees((0..RAYS).filter(|r| left[*r] && right[*r]).count());
        let rear = RAYS / 2;
        let blind = |rays: &mut dyn Iterator<Item = usize>| rays.take_while(|r| !any(*r)).count();
        self.blind_rear = degrees(if any(rear) {
            0
        } else {
            // De l'arrière vers la gauche, puis vers la droite.
            let one = blind(&mut (0..=rear).rev());
            one + blind(&mut (rear + 1..RAYS))
        });
    }
}

/// L'os de cette place finit l'axe : la tête, ou un mât qui porte des yeux.
pub fn on_skull(layout: &Layout, place: Place) -> bool {
    let source = usize::from(place.segment);
    let at = layout.segments().iter().position(|s| s.source == source);
    at.is_some_and(|i| layout.is_axis_tip(i))
}

/// Avancée de l'œil sur la tête, de 0 (la nuque) à 255 ; nulle ailleurs que sur un crâne.
pub fn advance(layout: &Layout, place: Place) -> u8 {
    if on_skull(layout, place) {
        place.attach
    } else {
        0
    }
}

/// Avancée sur la tête (de 0, la nuque, à 255) à la puissance sixième, en millièmes.
fn sixth_pm(ahead: u8) -> i64 {
    i64::from(ahead).pow(6) * 1_000 / 255i64.pow(6)
}

/// Demi-ouverture du cône, plus étroite à mesure que l'œil passe à l'avant de la tête.
fn half_angle_deg(ahead: u8) -> i64 {
    let (side, front) = EYE_HALF_ANGLE_DEG;
    side - (side - front) * sixth_pm(ahead).min(FRONT_EYE_PM) / FRONT_EYE_PM
}

/// Chair sans articulation portée par ce segment d'axe, directement ou de proche en proche.
fn welded(recipe: &Recipe, mut at: usize, axis: usize) -> bool {
    let segments = recipe.segments();
    while segments[at].kind == SegmentKind::Limb && segments[at].tissue.joint == Joint::Fused {
        let Some(parent) = segments[at].parent else {
            return false;
        };
        at = usize::from(parent);
        if at == axis {
            return true;
        }
    }
    false
}

/// Le membre qui pousse à la place de l'œil et dans son sens, s'il y en a un : il le porte.
fn stalk<'a>(layout: &'a Layout, place: Place, spot: &Spot) -> Option<&'a PlacedSegment> {
    let placed = layout.segments();
    placed.iter().find(|s| {
        let Some(parent) = s.parent.map(|p| &placed[p]) else {
            return false;
        };
        let base = parent.length * s.attach / 255;
        s.kind == SegmentKind::Limb
            && parent.source == usize::from(place.segment)
            && (base - spot.along).abs() <= s.radius_start
            && dot(Frame::of(s).axis, Frame::of(parent).radial(place.angle)) * 100
                >= STALK_ALIGN_PC * UNIT * UNIT
    })
}

/// Direction du regard d'un œil, en [`UNIT`], selon son avancée sur la tête. La peau affichée s'y
/// tient (`creature_mesh::coat`).
pub fn gaze(layout: &Layout, place: Place) -> [i64; 3] {
    let advance = advance(layout, place);
    let source = usize::from(place.segment);
    let Some(s) = layout.segments().iter().find(|s| s.source == source) else {
        return [0; 3];
    };
    let frame = Frame::of(s);
    let mut out = frame.radial(place.angle);
    out[1] /= 2;
    // L'avant du regard est à l'horizon, même quand la tête pend.
    let mut ahead = unit([frame.axis[0], 0, frame.axis[2]]);
    if ahead == [0; 3] {
        ahead = [0, 0, UNIT];
    }
    let cube = i64::from(advance).pow(3);
    let tilt = GAZE_TILT_PM.0
        + GAZE_TILT_PM.1 * cube / 255i64.pow(3)
        + GAZE_TILT_PM.2 * sixth_pm(advance) / 1_000;
    unit(std::array::from_fn(|k| out[k] + ahead[k] * tilt / 1_000))
}

/// Boules qui tiennent lieu de capsules.
fn balls(layout: &Layout) -> Vec<Ball> {
    let mut balls = Vec::new();
    for s in layout.segments() {
        let count = (s.length / s.radius_start.min(s.radius_end) + 1).min(MAX_BALLS);
        for k in 0..=count {
            let center = |a: usize| s.start[a] + (s.end[a] - s.start[a]) * k / count;
            balls.push(Ball {
                source: s.source,
                along: s.length * k / count,
                center: std::array::from_fn(|a| i64::from(center(a))),
                radius: i64::from(s.radius_start + (s.radius_end - s.radius_start) * k / count),
            });
        }
    }
    balls
}

/// Une boule qui peut barrer l'horizon d'un œil : sa place vue de l'œil, à plat, et le carré de sa
/// demi-épaisseur à cette hauteur. Rien ici ne dépend du rayon : calculé une fois par œil.
struct Screen {
    x: i64,
    z: i64,
    slice: i64,
}

impl Screen {
    /// `None` : trop haute ou trop basse pour le regard, ou elle contient l'œil (celle d'un segment
    /// voisin noyé dans la tête).
    fn of(ball: &Ball, from: [i64; 3]) -> Option<Self> {
        let to: [i64; 3] = std::array::from_fn(|k| ball.center[k] - from[k]);
        let slice = ball.radius * ball.radius - to[1] * to[1];
        let inside = to[0] * to[0] + to[2] * to[2] <= slice;
        (slice > 0 && !inside).then_some(Self {
            x: to[0],
            z: to[2],
            slice,
        })
    }
}

/// Le rayon 0 part droit devant, puis on tourne vers la gauche.
fn sees((gaze, cone): ([i64; 3], i64), ray: usize, screens: &[Screen]) -> bool {
    let half = RAYS as i64 / 2;
    let (x, z) = (sin_turn(ray as i64, half), cos_turn(ray as i64, half));
    if dot([x, 0, z], gaze) < cone * UNIT {
        return false;
    }
    screens.iter().all(|s| {
        let along = (s.x * x + s.z * z) / UNIT;
        let across = (s.x * z - s.z * x) / UNIT;
        along <= 0 || across * across >= s.slice
    })
}

/// De l'épaule à la bouche, cou tendu vers une plante : le cou descend d'autant que l'épaule
/// est haute, mais sans piquer au-delà de [`REACH_DROP_PM`] de sa longueur.
fn reach(layout: &Layout, feet: &[Support], mouth: Place, spot: &Spot, ground: i32) -> u64 {
    let placed = layout.segments();
    // Racine de chaque patte, et le segment d'axe qui la porte.
    let hips: Vec<(usize, &PlacedSegment)> = (feet.iter())
        .filter_map(|foot| {
            let mut limb = &placed[foot.tip];
            loop {
                let p = limb.parent?;
                if placed[p].kind == SegmentKind::Axis {
                    return Some((p, limb));
                }
                limb = &placed[p];
            }
        })
        .collect();
    let source = usize::from(mouth.segment);
    let mut at = placed.iter().position(|s| s.source == source);
    let mut leave = spot.along;
    let mut neck = 0;
    let mut pivot = None;
    let mut last = [0; 3];
    while let Some(i) = at {
        let s = &placed[i];
        let gap = |limb: &PlacedSegment| leave - s.length * limb.attach / 255;
        let nearest = hips.iter().filter(|h| h.0 == i);
        if let Some((_, limb)) = nearest.min_by_key(|h| gap(h.1).abs()) {
            // Une bouche derrière l'épaule ne va pas devant elle.
            pivot = Some(((neck + gap(limb)).max(0), limb.start));
            break;
        }
        neck += leave;
        last = s.start;
        at = s.parent;
        if let Some(p) = at {
            leave = placed[p].length * s.attach / 255;
        }
    }
    // Sans patte devant, tout le corps jusqu'à la racine sert de cou.
    let (neck, shoulder) = pivot.unwrap_or((neck, last));
    let neck = i64::from(neck);
    let height = i64::from(shoulder[1] - ground).max(0);
    let drop = height.min(neck * REACH_DROP_PM / 1_000);
    (neck * neck - drop * drop).isqrt() as u64
}
