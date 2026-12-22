//! Trois recettes d'exemple au format 2 : quadrupède coureur, bipède, six pattes. Elles servent à
//! la preuve de locomotion et aux contrôles visuels, comme l'éditeur en écrira plus tard.
//!
//! Chaque patte part d'un segment soudé (bassin, omoplate) qui l'écarte de la colonne : c'est lui
//! qui fait la hanche et l'épaule, et qui loge les muscles de la cuisse.

use creature_core::cell::{presets, CellRecipe, CellStats};
use creature_core::part::PART_SIZE_RANGE;
use creature_core::tissue::{Claws, Foot, Joint, Muscle};
use creature_core::{Direction, Part, Recipe, RecipeError, Segment, SegmentKind, Tissue};

/// Taille de l'héritière et de la Coureuse, en millièmes des modèles.
const HEIR_SIZE: i32 = 340;
const HUNTER_SIZE: u32 = 480;

/// Directions en millièmes, longueurs et rayons en mm.
pub(crate) struct Draft {
    pub segments: Vec<Segment>,
    pub push: Muscle,
    pub pull: Muscle,
    bone: u8,
}

impl Draft {
    pub fn new(push: Muscle, pull: Muscle, bone: u8) -> Self {
        Self {
            segments: Vec::new(),
            push,
            pull,
            bone,
        }
    }

    pub fn add(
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

    pub fn axis(&mut self, on: (usize, u8), rise: i32, length: u16, radii: (u16, u16)) -> usize {
        self.add(SegmentKind::Axis, on, [0, rise, 1_000], length, radii)
    }

    /// Queue qui s'affine, portée puis tombante.
    pub fn tail(&mut self, on: usize, count: usize, length: u16, radii: (u16, u16), rise: i32) {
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
    pub fn limb(&mut self, on: (usize, u8), parts: &[([i32; 3], u16, (u16, u16))], foot: Foot) {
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

pub(crate) const fn muscle(bulk: u8, lever: u8, fast: u8, tendon: u8) -> Muscle {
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
            // L'épaule sort du poitrail, qui fait 0,21 à 0,26 m de rayon.
            ([1_000, -420, 230], 200, (150, 128)),
            ([60, -1_000, -800], 445, (124, 70)),
            ([-20, -1_000, 330], 528, (70, 45)),
            ([-20, -1_000, 300], 180, (45, 41)),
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

/// Proportions d'un corps, en millièmes de celles du modèle.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Build {
    pub trunk: u32,
    pub girth: u32,
    pub legs: u32,
    /// Masse des muscles qui poussent.
    pub drive: u32,
    /// Part de fibres rapides.
    pub fast: u32,
}

impl Build {
    pub const fn uniform(size: u32) -> Self {
        Self {
            trunk: size,
            girth: size,
            legs: size,
            drive: 1_000,
            fast: 1_000,
        }
    }
}

/// Le même plan, à d'autres proportions.
pub fn rebuilt(model: &Recipe, build: &Build) -> Result<Recipe, RecipeError> {
    let scale = |v: u16, pm: u32, low: u16| {
        let value = (u32::from(v) * pm + 500) / 1_000;
        value.clamp(low.into(), 4_000) as u16
    };
    let share = |v: u8, pm: u32| (u32::from(v) * pm / 1_000).min(255) as u8;
    let parts = model.parts().iter().map(|p| Part {
        size: scale(p.size, build.girth, PART_SIZE_RANGE.0).min(PART_SIZE_RANGE.1),
        ..*p
    });
    let segments = model.segments().iter().map(|s| {
        let mut s = *s;
        let limb = s.kind == SegmentKind::Limb;
        let long = if limb { build.legs } else { build.trunk };
        // Une patte plus longue ne grossit qu'à moitié.
        let thick = if limb {
            (build.girth + build.legs) / 2
        } else {
            build.girth
        };
        s.length = scale(s.length, long, 20);
        s.radius_start = scale(s.radius_start, thick, 3);
        s.radius_end = scale(s.radius_end, thick, 3);
        s.tissue.push.bulk = share(s.tissue.push.bulk, build.drive);
        s.tissue.push.fast = share(s.tissue.push.fast, build.fast);
        if let Some(claws) = &mut s.tissue.claws {
            claws.length_mm = scale(claws.length_mm.into(), build.legs, 4).min(255) as _;
            claws.width_mm = scale(claws.width_mm.into(), build.legs, 2).min(255) as _;
        }
        if let Some(veil) = &mut s.tissue.veil {
            veil.width_start = scale(veil.width_start, long, 0);
            veil.width_end = scale(veil.width_end, long, 0);
        }
        s
    });
    Recipe::with_parts(segments.collect(), parts.collect(), model.diet())
}

/// Ce que la cellule laisse à la créature (spec 008, « Héritage ») : elle colore le corps, elle
/// ne le condamne pas. Fonction pure : même cellule, même corps.
pub fn heir(cell: &CellRecipe) -> Result<Recipe, RecipeError> {
    let (own, model) = (CellStats::of(cell), CellStats::of(&presets::player()));
    // Écart au modèle, en millièmes, rabattu à `reach`.
    let lean = |own: i32, model: i32, reach: i32| {
        let ratio = i64::from(own) * 1_000 / i64::from(model.max(1));
        (ratio as i32 - 1_000).clamp(-1_000, 3_000) * reach / 3_000
    };
    let thrust = |s: &CellStats| s.beaters.iter().map(|b| b.strength).sum::<i32>();
    let slim = |s: &CellStats| s.drag_side * 1_000 / s.drag_forward.max(1);
    let long = (slim(&own) - slim(&model)).clamp(-400, 400) / 4;
    let legs = lean(thrust(&own), thrust(&model), 120);
    let torso = lean(own.reserve, model.reserve, 120);
    let fast = lean(own.ember, model.ember, 250);
    let part = |pm: i32| (HEIR_SIZE * (1_000 + pm) / 1_000) as u32;
    rebuilt(
        &quadruped()?,
        &Build {
            trunk: part(long),
            girth: part(torso - long / 2),
            legs: part(legs),
            drive: (1_000 + legs * 2) as u32,
            fast: (1_000 + fast) as u32,
        },
    )
}

/// La Coureuse : deux pattes, plus rapide que l'héritière, moins longtemps.
pub fn hunter() -> Result<Recipe, RecipeError> {
    rebuilt(&biped()?, &Build::uniform(HUNTER_SIZE))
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
