//! Trois recettes d'exemple au format 2 : quadrupède coureur, bipède, six pattes. Elles servent à
//! la preuve de locomotion et aux contrôles visuels, comme l'éditeur en écrira plus tard.
//!
//! Chaque patte part d'un segment soudé (bassin, omoplate) qui l'écarte de la colonne : c'est lui
//! qui fait la hanche et l'épaule, et qui loge les muscles de la cuisse.

use creature_core::tissue::{Claws, Foot, Joint, Muscle};
use creature_core::{Direction, Recipe, RecipeError, Segment, SegmentKind, Tissue};

/// Directions en millièmes, longueurs et rayons en mm.
struct Draft {
    segments: Vec<Segment>,
    push: Muscle,
    pull: Muscle,
    bone: u8,
}

impl Draft {
    fn new(push: Muscle, pull: Muscle, bone: u8) -> Self {
        Self {
            segments: Vec::new(),
            push,
            pull,
            bone,
        }
    }

    fn add(
        &mut self,
        kind: SegmentKind,
        (parent, attach): (usize, u8),
        direction: [i32; 3],
        length: u16,
        (radius_start, radius_end): (u16, u16),
    ) -> usize {
        let root = self.segments.is_empty();
        let mut tissue = Tissue::default_for(kind);
        tissue.bone = self.bone;
        let forward = Direction::from_vector([0, 0, 1]).expect("non-zero vector");
        self.segments.push(Segment {
            parent: (!root).then_some(parent as u8),
            kind,
            mirrored: false,
            attach,
            direction: Direction::from_vector(direction).unwrap_or(forward),
            length,
            radius_start,
            radius_end,
            tissue,
        });
        self.segments.len() - 1
    }

    fn axis(&mut self, on: (usize, u8), rise: i32, length: u16, radii: (u16, u16)) -> usize {
        self.add(SegmentKind::Axis, on, [0, rise, 1_000], length, radii)
    }

    /// Queue qui s'affine, portée puis tombante.
    fn tail(&mut self, on: usize, count: usize, length: u16, radii: (u16, u16), rise: i32) {
        let mut at = (on, 0);
        let radius = |i: usize| {
            let t = (i as f32 / count as f32).powf(0.8);
            (f32::from(radii.0) + (f32::from(radii.1) - f32::from(radii.0)) * t) as u16
        };
        for i in 0..count {
            let way = [0, rise - 8 * i as i32, -1_000];
            let next = (radius(i), radius(i + 1));
            at = (self.add(SegmentKind::Axis, at, way, length, next), 255);
        }
    }

    /// Membre dédoublé : bassin soudé, puis les segments articulés bout à bout.
    fn limb(&mut self, on: (usize, u8), parts: &[([i32; 3], u16, (u16, u16))], foot: Foot) {
        let mut at = on;
        for (k, (way, length, radii)) in parts.iter().enumerate() {
            let i = self.add(SegmentKind::Limb, at, *way, *length, *radii);
            let (push, pull) = (self.push, self.pull);
            let segment = &mut self.segments[i];
            segment.mirrored = k == 0;
            segment.tissue.push = push;
            segment.tissue.pull = pull;
            segment.tissue.foot = foot;
            segment.tissue.joint = match k {
                0 => Joint::Fused,
                1 => Joint::Ball,
                _ => Joint::Hinge,
            };
            if k + 1 == parts.len() {
                segment.tissue.claws = Some(Claws {
                    count: 3,
                    length_mm: 30,
                    width_mm: 14,
                    curve: 35,
                });
            }
            at = (i, 255);
        }
    }
}

const fn muscle(bulk: u8, lever: u8, fast: u8, tendon: u8) -> Muscle {
    Muscle {
        bulk,
        lever,
        fast,
        tendon,
    }
}

/// Coureur à quatre pattes, sur les doigts, dos souple.
pub fn quadruped() -> Result<Recipe, RecipeError> {
    let mut d = Draft::new(muscle(105, 40, 150, 150), muscle(40, 60, 128, 60), 118);
    let hips = d.axis((0, 0), 300, 330, (172, 206));
    let loin = d.axis((hips, 255), 100, 300, (206, 214));
    let ribs = d.axis((loin, 255), -80, 330, (214, 262));
    let chest = d.axis((ribs, 255), 20, 330, (262, 212));
    let mut nape = d.axis((chest, 255), 360, 200, (206, 158));
    nape = d.axis((nape, 255), 800, 200, (158, 124));
    nape = d.axis((nape, 255), 750, 190, (124, 112));
    d.axis((nape, 255), -340, 430, (134, 60));
    d.tail(hips, 7, 165, (132, 14), -80);
    d.limb(
        (hips, 90),
        &[
            ([1_000, -150, 0], 120, (128, 122)),
            ([60, -1_000, 720], 440, (158, 90)),
            ([0, -1_000, -780], 460, (88, 45)),
            ([-20, -1_000, 100], 280, (46, 41)),
            ([30, -50, 1_000], 130, (50, 36)),
        ],
        Foot::Digitigrade,
    );
    d.limb(
        (chest, 110),
        &[
            ([720, -640, 260], 165, (150, 128)),
            ([60, -1_000, -520], 405, (124, 70)),
            ([-20, -1_000, 130], 480, (70, 45)),
            ([-20, -1_000, 300], 165, (45, 41)),
            ([30, -50, 1_000], 130, (50, 36)),
        ],
        Foot::Digitigrade,
    );
    Recipe::new(d.segments)
}

/// Deux pattes, la queue en balancier, de petits bras.
pub fn biped() -> Result<Recipe, RecipeError> {
    let mut d = Draft::new(muscle(150, 45, 170, 190), muscle(45, 60, 128, 60), 150);
    let hips = d.axis((0, 0), 100, 420, (185, 212));
    let back = d.axis((hips, 255), 220, 360, (212, 212));
    let chest = d.axis((back, 255), 420, 340, (215, 160));
    let mut nape = d.axis((chest, 255), 1_100, 205, (146, 114));
    nape = d.axis((nape, 255), 1_700, 200, (114, 96));
    nape = d.axis((nape, 255), 1_500, 190, (96, 86));
    d.axis((nape, 255), -160, 400, (114, 48));
    d.tail(hips, 8, 235, (180, 14), 60);
    d.limb(
        (hips, 110),
        &[
            ([1_000, -100, 0], 135, (138, 130)),
            ([60, -1_000, 420], 520, (168, 94)),
            ([-20, -1_000, -620], 540, (90, 49)),
            ([-40, -1_000, 340], 360, (49, 44)),
            ([40, -40, 1_000], 215, (50, 34)),
        ],
        Foot::Digitigrade,
    );
    d.limb(
        (chest, 130),
        &[
            ([850, -500, 200], 130, (78, 62)),
            ([180, -1_000, -100], 230, (60, 40)),
            ([-50, -550, 1_000], 210, (40, 25)),
            ([-100, -700, 800], 80, (25, 15)),
        ],
        Foot::Plantigrade,
    );
    Recipe::new(d.segments)
}

/// Six pattes étalées, ventre bas.
pub fn hexapod() -> Result<Recipe, RecipeError> {
    let mut d = Draft::new(muscle(120, 60, 110, 90), muscle(60, 60, 110, 60), 130);
    let first = d.axis((0, 0), 50, 330, (180, 222));
    let second = d.axis((first, 255), 40, 330, (222, 236));
    let third = d.axis((second, 255), 20, 330, (236, 222));
    let fourth = d.axis((third, 255), 0, 320, (222, 172));
    let mut nape = d.axis((fourth, 255), 220, 170, (168, 136));
    nape = d.axis((nape, 255), 120, 160, (136, 126));
    d.axis((nape, 255), -120, 400, (156, 76));
    d.tail(first, 9, 180, (150, 12), 120);
    for (on, way) in [((first, 100), -420), ((third, 0), 0), ((fourth, 130), 420)] {
        d.limb(
            on,
            &[
                ([1_000, -80, way / 2], 200, (112, 96)),
                ([1_000, 400, way], 400, (94, 60)),
                ([420, -1_000, way * 2 / 5], 740, (62, 34)),
                ([750, -50, 550 + way], 125, (38, 26)),
            ],
            Foot::Plantigrade,
        );
    }
    Recipe::new(d.segments)
}

pub fn all() -> Result<[Recipe; 3], RecipeError> {
    Ok([quadruped()?, biped()?, hexapod()?])
}

#[cfg(test)]
mod tests {
    use super::*;
    use creature_core::Capabilities;

    #[test]
    fn samples_run_and_jump() {
        for (recipe, legs) in all().unwrap().iter().zip([4, 2, 6]) {
            let c = Capabilities::of(recipe);
            assert_eq!(c.ground.legs, legs);
            assert!(!c.ground.fragile && c.jump.height_mm > 100, "{c:?}");
            assert!(c.ground.walk_mm_s < c.ground.sprint_mm_s, "{c:?}");
        }
    }
}
