//! Le squelette et la chair que le joueur façonne (la Trame, temps 1 et 2) : une recette déjà
//! valide, d'autres proportions. En entiers.
//!
//! Tout est relatif au corps hérité : le cran du milieu le laisse tel quel, les deux autres s'en
//! écartent. L'ordre des segments ne change pas, donc les places des pièces non plus.

use crate::brood::Parts;
use crate::samples::{rebuilt, Build};
use creature_core::tissue::Joint;
use creature_core::{Body, Layout, Recipe, RecipeError, Segment, SegmentKind};

/// Un choix de la Trame et ses codes, figés par la sauvegarde. 0 n'est jamais pris : il veut dire
/// « hérité ».
macro_rules! choice_enum {
    ($(#[$doc:meta])* $name:ident { $($variant:ident = $code:literal),+ $(,)? }) => {
        $(#[$doc])*
        #[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
        #[repr(u8)]
        pub enum $name { $($variant = $code),+ }

        impl $name {
            pub const ALL: &'static [Self] = &[$(Self::$variant),+];

            pub fn code(self) -> u8 {
                self as u8
            }

            pub fn from_code(code: u8) -> Option<Self> {
                Self::ALL.iter().copied().find(|v| v.code() == code)
            }
        }
    };
}
pub(crate) use choice_enum;

choice_enum!(
    /// Taille du corps entier.
    Size { Small = 1, Medium = 2, Large = 3 }
);
choice_enum!(
    /// Longueur des pattes d'appui. Les ailes ne changent pas.
    Legs { Short = 1, Medium = 2, Long = 3 }
);
choice_enum!(
    /// Muscles qui poussent, et l'épaisseur des cuisses et des épaules.
    Brawn { Lean = 1, Medium = 2, Strong = 3 }
);
choice_enum!(
    /// Épaisseur du tronc. La tête garde la sienne.
    Flesh { Dry = 1, Medium = 2, Round = 3 }
);
choice_enum!(
    /// Cuir : il protège et il pèse.
    Leather { Bare = 1, Thick = 2, Plated = 3 }
);

/// Valeur d'un cran, en millièmes de l'hérité ; sans choix, 1 000.
fn notch(code: Option<u8>, [low, high]: [u32; 2]) -> u32 {
    match code {
        Some(1) => low,
        Some(3) => high,
        _ => 1_000,
    }
}

/// À régler. Le premier cran puis le dernier, en millièmes du corps hérité.
pub const SIZE_PM: [u32; 2] = [700, 1_350];
/// Hauteur des hanches aux pieds.
pub const LEGS_PM: [u32; 2] = [650, 1_400];
/// Masse des muscles qui poussent, puis épaisseur du haut des pattes.
pub const DRIVE_PM: [u32; 2] = [700, 1_400];
pub const THIGH_PM: [u32; 2] = [700, 1_450];
/// Rayon du tronc.
pub const FLESH_PM: [u32; 2] = [750, 1_350];
/// Cuirasse du tronc et du haut des pattes, en mm, pour un corps de taille moyenne : cuir épais,
/// puis plaques.
pub const LEATHER_MM: [u32; 2] = [2, 4];

/// Garde au sol que des pattes courtes laissent toujours, en part de la hauteur du corps : un
/// corps déjà bas ne se pose ni sur son ventre ni sur ses rayons.
const CLEARANCE_SHARE: i32 = 6;
/// Charge des os d'appui, en kPa, à partir de laquelle ils épaississent. Sous
/// [`creature_core::tuning::BONE_LIMIT_KPA`], le corps n'est jamais fragile.
const BONE_LOAD_KPA: u64 = 1_500;

/// Ce que [`shaped`] change ; tout à `None` : rien.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Shape {
    pub size: Option<Size>,
    pub legs: Option<Legs>,
    pub brawn: Option<Brawn>,
    pub flesh: Option<Flesh>,
    pub leather: Option<Leather>,
}

pub fn shaped(body: &Recipe, shape: &Shape) -> Result<Recipe, RecipeError> {
    let size = notch(shape.size.map(Size::code), SIZE_PM);
    let drive = notch(shape.brawn.map(Brawn::code), DRIVE_PM);
    let sized = rebuilt(
        body,
        &Build {
            drive,
            ..Build::uniform(size)
        },
    )?;
    let mut segments = sized.segments().to_vec();
    let plan = Plan::of(&sized);
    plan.fatten(&mut segments, notch(shape.flesh.map(Flesh::code), FLESH_PM));
    plan.brace(&mut segments, notch(shape.brawn.map(Brawn::code), THIGH_PM));
    // La garde au sol se mesure ventre fait.
    let plan = Plan::of(&Recipe::with_parts(segments.clone(), Vec::new(), None)?);
    plan.stretch(&mut segments, notch(shape.legs.map(Legs::code), LEGS_PM));
    if let Some(leather) = shape.leather {
        let mm = match leather {
            Leather::Bare => 0,
            Leather::Thick => LEATHER_MM[0],
            Leather::Plated => LEATHER_MM[1],
        };
        plan.cover(&mut segments, (mm * size / 1_000) as u8);
    }
    let made = Recipe::with_parts(segments, sized.parts().to_vec(), sized.diet())?;
    if *shape == Shape::default() {
        return Ok(made);
    }
    braced(made)
}

/// Une bête lourde a des os plus gros : ceux qui portent suivent la charge.
pub(crate) fn braced(body: Recipe) -> Result<Recipe, RecipeError> {
    // Au-delà, l'os est au plus épais de toute façon.
    let load = Body::without_senses(&body)
        .bone_stress_kpa
        .min(BONE_LOAD_KPA * 1_000_000);
    if load <= BONE_LOAD_KPA {
        return Ok(body);
    }
    let more = (load * 1_000_000 / BONE_LOAD_KPA).isqrt() as u32;
    let mut segments = body.segments().to_vec();
    let plan = Plan::of(&body);
    for i in plan.legs.iter().flat_map(|l| l.hip.iter().chain(&l.bones)) {
        let bone = &mut segments[*i].tissue.bone;
        *bone = (u32::from(*bone) * more / 1_000).min(255) as u8;
    }
    Recipe::with_parts(segments, body.parts().to_vec(), body.diet())
}

/// Les os d'axe qui comptent : de la racine à la tête, tête comprise, puis la queue, du bassin
/// vers le bout.
pub(crate) fn axis_of(body: &Recipe) -> (Vec<usize>, Vec<usize>) {
    let segments = body.segments();
    let parent = |i: usize| segments[i].parent.map(usize::from);
    let layout = Layout::of(body);
    let head = layout.segments()[layout.head()].source;
    let mut spine: Vec<usize> = std::iter::successors(Some(head), |i| parent(*i)).collect();
    spine.reverse();
    let next = |of: usize| {
        let own = |i: &usize| {
            parent(*i) == Some(of) && segments[*i].kind == SegmentKind::Axis && !spine.contains(i)
        };
        (0..segments.len()).find(own)
    };
    let tail = std::iter::successors(next(spine[0]), |i| next(*i)).collect();
    (spine, tail)
}

fn by(v: u16, pm: u32) -> u16 {
    ((u32::from(v) * pm + 500) / 1_000).clamp(3, 4_000) as u16
}

/// La moitié de l'écart.
fn half(pm: u32) -> u32 {
    (1_000 + pm) / 2
}

/// Une patte d'appui.
pub(crate) struct Leg {
    /// Os soudé qui écarte la patte du tronc.
    pub hip: Option<usize>,
    /// Os articulés, de la hanche au pied.
    pub bones: Vec<usize>,
    /// Du haut du premier os articulé au bout du pied, en mm.
    pub drop: i32,
    /// Hauteur du bout du pied, en mm.
    pub sole: i32,
    /// Os du tronc qui la porte.
    pub root: Option<usize>,
    /// Place de son attache le long du corps, en mm, tête vers les valeurs hautes.
    pub along: i32,
}

/// Ce que ces pattes peuvent perdre de hauteur avant que le ventre ne gêne, en mm.
fn spare(layout: &Layout, parts: &Parts, legs: &[Leg]) -> i32 {
    let lowest = |of: &dyn Fn(usize) -> bool| {
        let own = layout.segments().iter().filter(|s| of(s.source));
        let bottom = own.map(|s| (s.start[1] - s.radius_start).min(s.end[1] - s.radius_end));
        bottom.min().unwrap_or(0)
    };
    let walks = |i: usize| {
        legs.iter()
            .any(|l| l.hip == Some(i) || l.bones.contains(&i))
    };
    let clearance = lowest(&|i| !walks(i) && !parts.wing[i]) - lowest(&|i| parts.foot[i]);
    let (low, high) = layout.bounds();
    (clearance - (high[1] - low[1]) / CLEARANCE_SHARE).max(0)
}

/// Rôle des segments, lu sur l'arbre.
pub(crate) struct Plan {
    /// De la racine à la tête, tête comprise.
    pub spine: Vec<usize>,
    /// Du bassin vers le bout.
    pub tail: Vec<usize>,
    pub legs: Vec<Leg>,
    /// Chair soudée sur les flancs du tronc ; ce qui pousse sur la tête n'en est pas.
    pub lobes: Vec<usize>,
    /// Os du tronc d'où partent les ailes : ils logent les muscles du vol.
    pub chests: Vec<usize>,
    /// Ce que les pattes peuvent perdre de hauteur, en mm.
    spare: i32,
}

impl Plan {
    pub fn of(body: &Recipe) -> Self {
        let segments = body.segments();
        let parent = |i: usize| segments[i].parent.map(usize::from);
        let axis = |i: usize| segments[i].kind == SegmentKind::Axis;
        let layout = Layout::of(body);
        let head = layout.segments()[layout.head()].source;
        let (spine, tail) = axis_of(body);

        let parts = Parts::of(segments);
        let height = |i: usize, end: bool| {
            let placed = layout.segments().iter().find(|s| s.source == i);
            placed.map_or(0, |s| if end { s.end[1] } else { s.start[1] })
        };
        let fused = |i: usize| segments[i].tissue.joint == Joint::Fused;
        let legs: Vec<Leg> = (0..segments.len())
            .filter(|i| parts.foot[*i])
            .map(|foot| {
                let limb = std::iter::successors(Some(foot), |i| parent(*i).filter(|p| !axis(*p)));
                let (hip, mut bones): (Vec<_>, Vec<_>) = limb.partition(|i| fused(*i));
                bones.reverse();
                let top = hip.last().copied().unwrap_or(bones[0]);
                let placed = layout.segments().iter().find(|s| s.source == top);
                Leg {
                    root: parent(top),
                    along: placed.map_or(0, |s| s.start[2]),
                    hip: hip.first().copied(),
                    drop: height(bones[0], false) - height(foot, true),
                    sole: height(foot, true),
                    bones,
                }
            })
            .collect();
        let hip = |i: &usize| legs.iter().any(|l| l.hip == Some(*i));
        let on_trunk = |i: usize| parent(i).is_some_and(|p| p != head && axis(p));
        let lobes = (0..segments.len())
            .filter(|i| !axis(*i) && fused(*i) && on_trunk(*i) && !hip(i))
            .collect();
        let chests = (spine.iter().copied())
            .filter(|i| (0..segments.len()).any(|w| parts.wing[w] && parent(w) == Some(*i)))
            .collect();
        let spare = spare(&layout, &parts, &legs);
        Self {
            spine,
            tail,
            legs,
            lobes,
            chests,
            spare,
        }
    }

    /// Retire des pattes d'appui celles qui ne touchent pas le sol, les bras d'un bipède, et les
    /// rend. Ce que les pattes peuvent perdre de hauteur se remesure sans elles.
    pub fn part_arms(&mut self, body: &Recipe) -> Vec<Leg> {
        let low = self.legs.iter().map(|l| l.sole).min().unwrap_or(0);
        let tall = self.legs.iter().map(|l| l.drop).max().unwrap_or(0);
        let all = std::mem::take(&mut self.legs);
        let (arms, legs) = all.into_iter().partition(|l| l.sole > low + tall / 3);
        self.legs = legs;
        self.spare = spare(&Layout::of(body), &Parts::of(body.segments()), &self.legs);
        arms
    }

    /// Le tronc grossit, la tête non : l'os qui la porte fait le raccord, comme la queue de sa
    /// base à sa pointe. Les hanches s'écartent d'autant.
    fn fatten(&self, segments: &mut [Segment], pm: u32) {
        let last = self.spine.len() - 1;
        for (k, i) in self.spine[..last].iter().enumerate() {
            let s = &mut segments[*i];
            s.radius_start = by(s.radius_start, pm);
            if k + 1 < last {
                s.radius_end = by(s.radius_end, pm);
            }
        }
        let count = self.tail.len() as u32;
        for (k, i) in (0..).zip(&self.tail) {
            let fade = |k: u32| (pm * (count - k) + 1_000 * k) / count;
            let s = &mut segments[*i];
            s.radius_start = by(s.radius_start, fade(k));
            s.radius_end = by(s.radius_end, fade(k + 1));
        }
        for i in &self.lobes {
            let s = &mut segments[*i];
            s.length = by(s.length, half(pm)).max(20);
            s.radius_start = by(s.radius_start, pm);
            s.radius_end = by(s.radius_end, pm);
        }
        for i in self.legs.iter().filter_map(|l| l.hip) {
            let s = &mut segments[i];
            s.length = by(s.length, pm).max(20);
            s.radius_start = by(s.radius_start, half(pm));
            s.radius_end = by(s.radius_end, half(pm));
        }
    }

    /// Cuisses, épaules et poitrail des ailes ; le bas de la patte ne prend rien.
    fn brace(&self, segments: &mut [Segment], pm: u32) {
        for i in &self.chests {
            segments[*i].radius_start = by(segments[*i].radius_start, half(pm));
            segments[*i].radius_end = by(segments[*i].radius_end, half(pm));
        }
        for leg in &self.legs {
            if let Some(hip) = leg.hip {
                segments[hip].radius_start = by(segments[hip].radius_start, pm);
                segments[hip].radius_end = by(segments[hip].radius_end, pm);
            }
            let upper = &mut segments[leg.bones[0]];
            upper.radius_start = by(upper.radius_start, pm);
            upper.radius_end = by(upper.radius_end, half(pm));
            if let [_, lower, _, ..] = leg.bones[..] {
                segments[lower].radius_start = by(segments[lower].radius_start, half(pm));
            }
        }
    }

    /// Toutes les pattes finissent sur le même sol, d'où qu'elles partent. Une patte ne grossit que
    /// de la moitié de ce qu'elle gagne.
    pub fn stretch(&self, segments: &mut [Segment], pm: u32) {
        if pm == 1_000 || self.legs.is_empty() {
            return;
        }
        let mean =
            |of: fn(&Leg) -> i32| self.legs.iter().map(of).sum::<i32>() / self.legs.len() as i32;
        let ground = mean(|l| l.sole);
        let gain = mean(|l| l.drop) * (pm as i32 - 1_000) / 1_000;
        let gain = gain.max(-self.spare);
        for leg in &self.legs {
            let own = (1_000 + (gain + leg.sole - ground) * 1_000 / leg.drop.max(1))
                .clamp(300, 3_000) as u32;
            for i in &leg.bones {
                let s = &mut segments[*i];
                s.length = by(s.length, own).max(20);
                s.radius_start = by(s.radius_start, half(own));
                s.radius_end = by(s.radius_end, half(own));
            }
        }
    }

    /// Le tronc, la queue, les hanches et les cuisses. Ni la tête, ni les voiles, ni les pieds.
    fn cover(&self, segments: &mut [Segment], mm: u8) {
        let trunk = &self.spine[..self.spine.len() - 1];
        let thighs = (self.legs.iter()).flat_map(|l| l.hip.into_iter().chain([l.bones[0]]));
        let own = trunk.iter().chain(&self.tail).chain(&self.lobes).copied();
        for i in own.chain(thighs) {
            segments[i].tissue.armor_mm = mm;
        }
    }
}
