//! Quatre corps de banc bâtis sur des mesures de mammifères réels : un coureur à sabots, un lourd
//! sur des colonnes, un pisteur sur les doigts et un fouisseur sur la plante. Ils servent à juger la chair de [`crate::anatomy`] sur des os aux bons angles ; aucun n'entre dans
//! le jeu.
//!
//! Un corps se décrit par la place de ses articulations, en millièmes de sa hauteur au garrot :
//! c'est ainsi qu'on les lit sur une photo de profil. Les angles et les longueurs en découlent.
//! Références et écarts : `docs/systemes/creatures-chair.md`.

use crate::samples::{muscle, Draft};
use creature_core::tissue::{Claws, Foot};
use creature_core::{Recipe, RecipeError, SegmentKind};

/// Un point de l'axe du corps dans le plan médian : hauteur, avancée, rayon.
type Knot = (i32, i32, i32);
/// Une articulation : écart au plan médian, hauteur, avancée ; puis rayons de l'os qui y mène.
type Joining = ([i32; 3], (i32, i32));

/// Le squelette d'un quadrupède, en millièmes de la hauteur au garrot.
struct Frame {
    /// Hauteur au garrot, en mm.
    height: i32,
    /// De la croupe à la nuque.
    spine: &'static [Knot],
    /// Bout du museau.
    muzzle: Knot,
    /// Bouts des vertèbres de la queue, depuis la croupe.
    tail: &'static [Knot],
    /// Avancée du point de la colonne d'où partent bassin et omoplate.
    sockets: [i32; 2],
    /// Hanche, genou, talon, doigts, bout du pied. Une plante n'a pas de métapode : son dernier os
    /// va du talon aux doigts.
    hind: &'static [Joining],
    /// Épaule, coude, poignet, doigts, bout du pied.
    fore: &'static [Joining],
    foot: Foot,
    /// Doigts et griffes, derrière puis devant.
    claws: [Claws; 2],
}

const RUNNER: Frame = Frame {
    height: 800,
    spine: &[
        (850, -420, 82),
        (856, -250, 116),
        (848, -20, 122),
        (824, 200, 141),
        (848, 372, 114),
        (948, 474, 90),
        (1_082, 556, 62),
        (1_216, 612, 54),
    ],
    muzzle: (1_120, 838, 27),
    tail: &[(842, -515, 20), (800, -575, 17), (715, -605, 11)],
    sockets: [-360, 300],
    hind: &[
        ([98, 800, -345], (100, 100)),
        ([104, 618, -205], (112, 58)),
        ([84, 405, -430], (56, 24)),
        ([80, 26, -400], (25, 23)),
        ([82, 20, -330], (25, 17)),
    ],
    fore: &[
        ([92, 750, 418], (90, 78)),
        ([98, 640, 308], (68, 44)),
        ([82, 352, 302], (42, 24)),
        ([78, 26, 306], (25, 23)),
        ([80, 20, 376], (25, 17)),
    ],
    foot: Foot::Unguligrade,
    claws: [claws(3, 40, 30, 20); 2],
};

const HEAVY: Frame = Frame {
    height: 1_250,
    spine: &[
        (755, -510, 150),
        (718, -340, 218),
        (695, -40, 250),
        (708, 280, 262),
        (742, 500, 208),
        (780, 670, 165),
        (780, 800, 140),
    ],
    muzzle: (580, 1_110, 72),
    tail: &[(735, -668, 26), (640, -722, 21), (470, -738, 14)],
    sockets: [-470, 330],
    hind: &[
        ([190, 705, -425], (190, 180)),
        ([205, 410, -255], (190, 112)),
        ([180, 215, -370], (108, 78)),
        ([178, 78, -355], (82, 84)),
        ([182, 66, -255], (84, 70)),
    ],
    fore: &[
        ([200, 625, 520], (170, 150)),
        ([205, 405, 362], (140, 100)),
        ([185, 180, 376], (98, 78)),
        ([183, 78, 376], (80, 84)),
        ([186, 66, 476], (86, 72)),
    ],
    foot: Foot::Digitigrade,
    claws: [claws(3, 60, 90, 10); 2],
};

const STALKER: Frame = Frame {
    height: 520,
    spine: &[
        (882, -440, 92),
        (888, -260, 122),
        (868, -20, 128),
        (846, 200, 152),
        (872, 380, 126),
        (962, 500, 98),
        (1_064, 610, 80),
    ],
    muzzle: (990, 900, 34),
    tail: &[
        (850, -570, 31),
        (700, -740, 28),
        (500, -850, 21),
        (330, -940, 10),
    ],
    sockets: [-370, 290],
    hind: &[
        ([98, 800, -370], (105, 104)),
        ([106, 540, -240], (112, 60)),
        ([90, 262, -462], (54, 32)),
        ([90, 38, -404], (32, 36)),
        ([95, 28, -334], (38, 28)),
    ],
    fore: &[
        ([94, 742, 412], (90, 80)),
        ([100, 545, 300], (72, 46)),
        ([90, 196, 318], (44, 34)),
        ([92, 40, 344], (34, 38)),
        ([97, 30, 418], (40, 30)),
    ],
    foot: Foot::Digitigrade,
    claws: [claws(4, 13, 6, 50), claws(4, 17, 7, 60)],
};

const DIGGER: Frame = Frame {
    height: 340,
    spine: &[
        (770, -560, 150),
        (790, -370, 215),
        (780, -40, 238),
        (780, 260, 232),
        (800, 470, 190),
        (815, 650, 145),
        (815, 790, 124),
    ],
    muzzle: (650, 1_170, 46),
    tail: &[(720, -720, 60), (620, -860, 48), (500, -960, 26)],
    sockets: [-470, 330],
    hind: &[
        ([170, 690, -430], (180, 170)),
        ([190, 400, -270], (175, 100)),
        ([172, 82, -400], (108, 90)),
        ([184, 42, -190], (82, 42)),
    ],
    fore: &[
        ([176, 640, 470], (165, 145)),
        ([192, 400, 340], (135, 98)),
        ([172, 82, 370], (94, 80)),
        ([180, 42, 550], (82, 42)),
    ],
    foot: Foot::Plantigrade,
    claws: [claws(5, 13, 6, 35), claws(5, 32, 7, 45)],
};

const fn claws(count: u8, length_mm: u8, width_mm: u8, curve: u8) -> Claws {
    Claws {
        count,
        length_mm,
        width_mm,
        curve,
    }
}

fn build(frame: &Frame, mut d: Draft) -> Result<Recipe, RecipeError> {
    let mm = |v: i32| v * frame.height / 1_000;
    let gap = |a: [i32; 3], b: [i32; 3]| -> [i32; 3] { std::array::from_fn(|k| mm(b[k] - a[k])) };
    let long = |v: [i32; 3]| v.iter().map(|c| c * c).sum::<i32>().isqrt() as u16;
    let thick = |a: i32, b: i32| (mm(a) as u16, mm(b) as u16);
    let axis = |d: &mut Draft, on: (usize, u8), from: Knot, to: Knot| {
        let way = gap([0, from.0, from.1], [0, to.0, to.1]);
        d.add(SegmentKind::Axis, on, way, long(way), thick(from.2, to.2))
    };

    let mut at = (0, 0);
    let mut trunk = Vec::new();
    for pair in frame.spine.windows(2) {
        at = (axis(&mut d, at, pair[0], pair[1]), 255);
        trunk.push((at.0, pair[0], pair[1]));
    }
    axis(&mut d, at, frame.spine[frame.spine.len() - 1], frame.muzzle);
    let (mut at, mut from) = ((0, 0), frame.spine[0]);
    from.2 = frame.tail[0].2 * 9 / 8;
    for to in frame.tail {
        at = (axis(&mut d, at, from, *to), 255);
        from = *to;
    }

    let legs = [(frame.hind, frame.claws[0]), (frame.fore, frame.claws[1])];
    for (socket, (joints, claws)) in frame.sockets.into_iter().zip(legs) {
        // Le point de la colonne à cette avancée, et l'os qui le porte.
        let holds = |(_, a, b): &&(usize, Knot, Knot)| (a.1..=b.1).contains(&socket);
        let Some((bone, a, b)) = trunk.iter().find(holds) else {
            return Err(RecipeError::BadRoot);
        };
        let along = (socket - a.1) * 255 / (b.1 - a.1);
        let mut from = [0, a.0 + (b.0 - a.0) * along / 255, socket];
        let mut parts = Vec::new();
        for (to, (start, end)) in joints {
            let way = gap(from, *to);
            parts.push((way, long(way), thick(*start, *end)));
            from = *to;
        }
        d.limb((*bone, along as u8), &parts, frame.foot);
        if let Some(foot) = d.segments.last_mut() {
            foot.tissue.claws = Some(claws);
        }
    }
    Recipe::new(d.segments)
}

/// Le coureur : une quarantaine de kilos, pattes longues et sèches, ventre remonté.
pub fn runner() -> Result<Recipe, RecipeError> {
    build(
        &RUNNER,
        Draft::new(muscle(110, 40, 150, 170), muscle(40, 60, 128, 80), 118),
    )
}

/// Le lourd : une tonne à peu près, coffre profond, pattes courtes, garrot haut.
pub fn heavy() -> Result<Recipe, RecipeError> {
    build(
        &HEAVY,
        Draft::new(muscle(130, 60, 90, 60), muscle(60, 60, 90, 40), 140),
    )
}

/// Le pisteur : une quinzaine de kilos, sur les doigts, des griffes courtes.
pub fn stalker() -> Result<Recipe, RecipeError> {
    build(
        &STALKER,
        Draft::new(muscle(110, 50, 140, 130), muscle(50, 60, 120, 70), 120),
    )
}

/// Le fouisseur : une quinzaine de kilos, bas et large, la plante au sol, de longues griffes devant.
pub fn digger() -> Result<Recipe, RecipeError> {
    build(
        &DIGGER,
        Draft::new(muscle(125, 80, 90, 60), muscle(70, 70, 90, 40), 130),
    )
}

/// Une encolure et une tête de 25 cm, pour juger les têtes seules.
pub fn bust() -> Result<Recipe, RecipeError> {
    let mut d = Draft::new(muscle(110, 40, 128, 128), muscle(40, 60, 128, 80), 120);
    let mut at = (0, 0);
    for (way, length, radii) in [
        ([0, 60, 200], 210, (112, 96)),
        ([0, 170, 95], 200, (96, 68)),
        ([0, 175, 60], 180, (68, 50)),
        ([0, -75, 238], 250, (50, 25)),
    ] {
        at = (d.add(SegmentKind::Axis, at, way, length, radii), 255);
    }
    Recipe::new(d.segments)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::Skeleton;
    use creature_core::{Body, Capabilities, Side};

    /// Les articulations tombent où les références les placent, malgré les directions quantifiées ;
    /// un vrai quadrupède, du poids voulu, qui marche.
    #[test]
    fn bench_bodies_keep_the_joints_read_on_the_references() {
        for (recipe, frame, kilos) in [
            (runner().unwrap(), RUNNER, 30..=60),
            (heavy().unwrap(), HEAVY, 300..=1_500),
            (stalker().unwrap(), STALKER, 8..=25),
            (digger().unwrap(), DIGGER, 6..=25),
        ] {
            let mass = Body::of(&recipe).mass_g / 1_000;
            assert!(kilos.contains(&mass), "{mass} kg");
            let able = Capabilities::of(&recipe);
            assert!(able.ground.legs == 4 && !able.ground.fragile, "{able:?}");
            let skeleton = Skeleton::of(&recipe);
            // Le tronc naît en (0, 0) : on compare d'une articulation à l'autre.
            let origin = frame.spine[0];
            let bones = || skeleton.bones.iter().filter(|b| b.side == Side::Original);
            for (joint, _) in frame.hind.iter().chain(frame.fore) {
                let want = [joint[0], joint[1] - origin.0, joint[2] - origin.1]
                    .map(|v| (v * frame.height) as f32 * 1e-6);
                let near = bones().map(|b| b.tail.distance(want.into()));
                let off = near.fold(f32::MAX, f32::min) / frame.height as f32 * 1e3;
                assert!(off < 0.015, "{joint:?} is {off} heights away");
            }
        }
    }
}
