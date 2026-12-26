//! Deux corps de banc bâtis sur des mesures de mammifères réels : un coureur et un lourd. Ils
//! servent à juger la chair de [`crate::anatomy`] sur des os aux bons angles ; aucun n'entre dans
//! le jeu.
//!
//! Un corps se décrit par la place de ses articulations, en millièmes de sa hauteur au garrot :
//! c'est ainsi qu'on les lit sur une photo de profil. Les angles et les longueurs en découlent.
//! Références et écarts : `docs/systemes/creatures-chair.md`.

use crate::samples::{muscle, Draft};
use creature_core::tissue::Foot;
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
    /// Hanche, genou, talon, doigts, bout du pied.
    hind: [Joining; 5],
    /// Épaule, coude, poignet, doigts, bout du pied.
    fore: [Joining; 5],
    foot: Foot,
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
    tail: &[(830, -500, 26), (760, -545, 20), (680, -560, 12)],
    sockets: [-360, 300],
    hind: [
        ([98, 800, -345], (100, 100)),
        ([104, 618, -205], (112, 58)),
        ([84, 405, -430], (56, 24)),
        ([80, 26, -400], (25, 23)),
        ([82, 20, -330], (25, 17)),
    ],
    fore: [
        ([92, 750, 418], (90, 78)),
        ([98, 640, 308], (68, 44)),
        ([82, 352, 302], (42, 24)),
        ([78, 26, 306], (25, 23)),
        ([80, 20, 376], (25, 17)),
    ],
    foot: Foot::Unguligrade,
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
    tail: &[(700, -640, 34), (570, -680, 26), (430, -690, 16)],
    sockets: [-470, 330],
    hind: [
        ([190, 705, -425], (190, 180)),
        ([205, 410, -255], (190, 112)),
        ([180, 215, -370], (108, 78)),
        ([178, 78, -355], (82, 84)),
        ([182, 66, -255], (84, 70)),
    ],
    fore: [
        ([200, 625, 520], (170, 150)),
        ([205, 405, 362], (140, 100)),
        ([185, 180, 376], (98, 78)),
        ([183, 78, 376], (80, 84)),
        ([186, 66, 476], (86, 72)),
    ],
    foot: Foot::Digitigrade,
};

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
    from.2 = frame.tail[0].2 * 3 / 2;
    for to in frame.tail {
        at = (axis(&mut d, at, from, *to), 255);
        from = *to;
    }

    for (socket, joints) in frame.sockets.into_iter().zip([&frame.hind, &frame.fore]) {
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
        ] {
            let mass = Body::of(&recipe).mass_g / 1_000;
            assert!(kilos.contains(&mass), "{mass} kg");
            let able = Capabilities::of(&recipe);
            assert!(able.ground.legs == 4 && !able.ground.fragile, "{able:?}");
            let skeleton = Skeleton::of(&recipe);
            // Le tronc naît en (0, 0) : on compare d'une articulation à l'autre.
            let origin = frame.spine[0];
            let bones = || skeleton.bones.iter().filter(|b| b.side == Side::Original);
            for (joint, _) in frame.hind.iter().chain(&frame.fore) {
                let want = [joint[0], joint[1] - origin.0, joint[2] - origin.1]
                    .map(|v| (v * frame.height) as f32 * 1e-6);
                let near = bones().map(|b| b.tail.distance(want.into()));
                let off = near.fold(f32::MAX, f32::min) / frame.height as f32 * 1e3;
                assert!(off < 0.015, "{joint:?} is {off} heights away");
            }
        }
    }
}
