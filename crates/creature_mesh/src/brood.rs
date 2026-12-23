//! La ponte (spec 008, critère 8) : trois petits, chacun avec **une** différence de corps. Le gain
//! et le prix ne sont écrits nulle part : [`Capabilities`] les lit sur le corps du parent et sur
//! celui du petit. Fonction pure : même parent, même graine, même vécu, mêmes petits.
//!
//! Valeurs provisoires (spec 010).

use creature_core::capabilities::Flight;
use creature_core::tissue::{Claws, Joint, Organ, OrganKind, Veil, VeilKind};
use creature_core::{Capabilities, Recipe, Segment, SegmentKind, SplitMix64};

pub const LITTER: usize = 3;
/// Un petit gagne au moins ça sur ce qu'il annonce, et perd au moins ça ailleurs, en millièmes.
pub const GAIN_PM: i64 = 100;
pub const COST_PM: i64 = 25;
/// Une variation est poussée d'autant de crans qu'il faut pour se sentir, jamais plus.
const NOTCHES: u32 = 12;
/// Un corps déjà poussé à bout se contente d'un écart moindre, plutôt que d'une portée réduite.
const EASED: i64 = 3;
/// Au fil des générations, le corps reste jouable.
const MASS_G: (u64, u64) = (8_000, 45_000);
const SPRINT_FLOOR: u64 = 4_500;
const SWIM_FLOOR: u64 = 450;
const JUMP_FLOOR: u64 = 150;
/// Au-delà, allonger encore les pattes ou les tendons n'est plus proposé.
const SPRINT_CEILING: u64 = 17_000;
const JUMP_CEILING: u64 = 1_800;

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Trait {
    /// Pattes plus longues.
    Legs = 0,
    /// Palmures entre les doigts.
    Webs = 1,
    /// Tendons et muscles du bond.
    Springs = 2,
    /// Torse plus large : plus de souffle.
    Chest = 3,
    /// Voiles plus amples.
    Veils = 4,
    /// Vessie de gaz : un corps plus léger en vol.
    Bladder = 5,
    /// Queue en lame plus haute.
    Blade = 6,
    /// Griffes de fouisseur.
    Claws = 7,
    /// Corps affiné : il mange moins.
    Slim = 8,
}

const TRAITS: [Trait; 9] = [
    Trait::Legs,
    Trait::Webs,
    Trait::Springs,
    Trait::Chest,
    Trait::Veils,
    Trait::Bladder,
    Trait::Blade,
    Trait::Claws,
    Trait::Slim,
];

/// Ce qui se compare d'un corps à l'autre ; plus grand est toujours mieux.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Measure {
    /// mm/s.
    Sprint = 0,
    /// Durée du sprint, ms.
    Wind = 1,
    /// Hauteur du bond, mm.
    Jump = 2,
    /// Nage en surface, mm/s.
    Swim = 3,
    /// Vitesse sous l'eau, mm/s.
    Dive = 4,
    /// Durée du vol battu, ms.
    Flap = 5,
    /// Finesse, millièmes.
    Glide = 6,
    /// Terre remuée, mm/s.
    Dig = 7,
    /// Frugalité : l'inverse de la dépense au repos, en unités libres.
    Thrift = 8,
}

pub const MEASURES: [Measure; 9] = [
    Measure::Sprint,
    Measure::Wind,
    Measure::Jump,
    Measure::Swim,
    Measure::Dive,
    Measure::Flap,
    Measure::Glide,
    Measure::Dig,
    Measure::Thrift,
];

impl Measure {
    /// 0 : ce corps n'en est pas capable, ou n'a pas de limite.
    pub fn of(self, c: &Capabilities) -> i64 {
        let value = match self {
            Self::Sprint => c.ground.sprint_mm_s,
            Self::Wind => c.ground.sprint_ms.unwrap_or(0),
            Self::Jump => c.jump.height_mm,
            Self::Swim => c.swim.surface_mm_s,
            Self::Dive => c.swim.dive_mm_s,
            Self::Flap => c.wings.flap_ms.unwrap_or(0),
            Self::Glide => c.wings.soar_ratio_pm,
            Self::Dig => c.dig.speed_mm_s[0],
            Self::Thrift => 1_000_000_000 / c.endurance.rest_mw.max(1),
        };
        value as i64
    }
}

/// Ce que la vie du parent a le plus demandé au corps, dans n'importe quelle unité commune.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Habits {
    pub run: u32,
    pub swim: u32,
    pub jump: u32,
    pub fly: u32,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Change {
    pub measure: Measure,
    pub before: i64,
    pub after: i64,
}

impl Change {
    /// Écart en millièmes de l'ancienne valeur ; une capacité neuve compte double.
    pub fn share_pm(&self) -> i64 {
        if self.before == 0 {
            return if self.after > 0 { 1_000 } else { 0 };
        }
        (self.after - self.before) * 1_000 / self.before
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Hatchling {
    pub nature: Trait,
    pub recipe: Recipe,
    pub gain: Change,
    pub cost: Change,
}

/// Trois petits de natures différentes. Le premier répond à ce que le parent a le plus fait.
pub fn litter(parent: &Recipe, habits: Habits, seed: u64) -> Vec<Hatchling> {
    let mut rng = SplitMix64::new(seed ^ 0xB200_D5ED);
    let mut order = TRAITS;
    for i in (1..order.len()).rev() {
        order.swap(i, rng.range(0, i as i32) as usize);
    }
    let mut wanted = favourites(habits);
    wanted.extend(order);
    let mut litter: Vec<Hatchling> = Vec::new();
    // Le vécu ne donne qu'un petit : les deux autres ouvrent d'autres voies.
    let (first, others) = wanted.split_at(wanted.len() - order.len());
    for nature in first {
        if litter.is_empty() {
            litter.extend(hatch(parent, *nature, 1));
        }
    }
    for ease in [1, EASED] {
        for nature in others {
            let known = litter.iter().any(|h| h.nature == *nature);
            if litter.len() < LITTER && !known {
                litter.extend(hatch(parent, *nature, ease));
            }
        }
    }
    litter
}

fn favourites(h: Habits) -> Vec<Trait> {
    let mut uses = [
        (h.run, 3, &[Trait::Legs, Trait::Chest][..]),
        (h.swim, 2, &[Trait::Webs, Trait::Blade][..]),
        (h.jump, 1, &[Trait::Springs][..]),
        (h.fly, 0, &[Trait::Veils, Trait::Bladder][..]),
    ];
    uses.sort_by(|a, b| b.cmp(a));
    let used = uses.iter().filter(|(use_, ..)| *use_ > 0);
    used.flat_map(|(_, _, natures)| natures.iter().copied())
        .collect()
}

/// `None` si cette variation ne donne rien à ce corps, ou le rend injouable.
fn hatch(parent: &Recipe, nature: Trait, ease: i64) -> Option<Hatchling> {
    let before = Capabilities::of(parent);
    (1..=NOTCHES).find_map(|notch| {
        let recipe = vary(parent, nature, notch)?;
        let after = Capabilities::of(&recipe);
        if !playable(&before, &after) {
            return None;
        }
        let change = |measure: Measure| Change {
            measure,
            before: measure.of(&before),
            after: measure.of(&after),
        };
        let gain = change(promise(nature, &before));
        // Un corps qui perd toute limite de souffle n'annonce pas « 0 s ».
        if gain.after == 0 || gain.share_pm() < GAIN_PM / ease {
            return None;
        }
        // Creuser moins bien n'est pas un prix : peu de corps creusent.
        let losses =
            (MEASURES.into_iter().map(change)).filter(|c| c.after > 0 && c.measure != Measure::Dig);
        let cost = losses.min_by_key(|c| (c.share_pm(), c.measure))?;
        (cost.share_pm() <= -COST_PM / ease).then_some(Hatchling {
            nature,
            recipe,
            gain,
            cost,
        })
    })
}

/// La capacité qu'une nature annonce.
fn promise(nature: Trait, parent: &Capabilities) -> Measure {
    match nature {
        Trait::Legs => Measure::Sprint,
        Trait::Webs => Measure::Swim,
        Trait::Springs => Measure::Jump,
        Trait::Chest if parent.wings.flap_ms.is_some() => Measure::Flap,
        Trait::Chest => Measure::Wind,
        Trait::Veils => Measure::Glide,
        Trait::Bladder => Measure::Flap,
        Trait::Blade => Measure::Dive,
        Trait::Claws => Measure::Dig,
        Trait::Slim => Measure::Thrift,
    }
}

fn playable(before: &Capabilities, after: &Capabilities) -> bool {
    let flies = |c: &Capabilities| c.flight.mode >= Flight::Burst;
    // Un plancher ne condamne pas un corps déjà dessous : il lui interdit d'empirer.
    let below = |old: u64, new: u64, ceiling: u64| new <= ceiling.max(old);
    let holds = |old: u64, new: u64, floor: u64| new >= floor.min(old);
    !after.ground.fragile
        && (MASS_G.0..=MASS_G.1).contains(&after.mass_g)
        && holds(
            before.ground.sprint_mm_s,
            after.ground.sprint_mm_s,
            SPRINT_FLOOR,
        )
        && holds(
            before.swim.surface_mm_s,
            after.swim.surface_mm_s,
            SWIM_FLOOR,
        )
        && holds(before.jump.height_mm, after.jump.height_mm, JUMP_FLOOR)
        && below(
            before.ground.sprint_mm_s,
            after.ground.sprint_mm_s,
            SPRINT_CEILING,
        )
        && below(before.jump.height_mm, after.jump.height_mm, JUMP_CEILING)
        && (flies(after) || !flies(before))
}

/// Rôle de chaque segment dans la marche et le vol, lu sur l'arbre.
pub(crate) struct Parts {
    /// Fait partie d'un membre à voile (aile), bras compris.
    pub wing: Vec<bool>,
    /// Bout de membre porteur.
    pub foot: Vec<bool>,
}

impl Parts {
    pub fn of(segments: &[Segment]) -> Self {
        let sail = |s: &Segment| {
            let kind = s.tissue.veil.map(|v| v.kind);
            s.kind == SegmentKind::Limb
                && matches!(kind, Some(VeilKind::Membrane | VeilKind::Plumage))
        };
        let limb = |i: usize| segments[i].kind == SegmentKind::Limb;
        let parent = |i: usize| segments[i].parent.map(usize::from);
        let mut wing: Vec<bool> = segments.iter().map(sail).collect();
        let mut leaf = vec![true; segments.len()];
        // Un parent précède toujours ses enfants.
        for i in (0..segments.len()).rev() {
            if let Some(p) = parent(i) {
                leaf[p] = false;
                wing[p] |= wing[i] && limb(p);
            }
        }
        for i in 0..segments.len() {
            wing[i] |= parent(i).is_some_and(|p| wing[p] && limb(p));
        }
        let lobe = |i: usize| segments[i].tissue.joint == Joint::Fused;
        let foot = (0..segments.len())
            .map(|i| leaf[i] && limb(i) && !wing[i] && !lobe(i))
            .collect();
        Self { wing, foot }
    }
}

fn vary(parent: &Recipe, nature: Trait, notch: u32) -> Option<Recipe> {
    let mut segments = parent.segments().to_vec();
    let parts = Parts::of(&segments);
    let grow = |v: u16, pm: u32| {
        let value = (u32::from(v) * (1_000 + pm * notch) + 500) / 1_000;
        value.min(4_000) as u16
    };
    let shrink =
        |v: u16, pm: u32| (u32::from(v) * (1_000 - (pm * notch).min(900)) / 1_000).max(3) as u16;
    let more = |v: u8, by: u32| (u32::from(v) + by * notch).min(255) as u8;
    let less = |v: u8, pm: u32| (u32::from(v) * (1_000 - (pm * notch).min(900)) / 1_000) as u8;
    let reach = Capabilities::of(parent).ground.leg_length_mm as u32;
    for (i, s) in segments.iter_mut().enumerate() {
        let limb = s.kind == SegmentKind::Limb;
        let leg = limb && !parts.wing[i];
        match nature {
            Trait::Legs if leg && s.tissue.joint != Joint::Fused => {
                s.length = grow(s.length, 60);
            }
            // Une patte faite pour ramer : bras de levier long, foulée lente.
            Trait::Webs if leg => {
                s.tissue.push.bulk = more(s.tissue.push.bulk, 5);
                s.tissue.push.lever = more(s.tissue.push.lever, 9);
                if parts.foot[i] {
                    let old = s.tissue.veil.map_or(0, |v| v.width_end);
                    let wide = u32::from(old) + reach * notch / 14;
                    s.tissue.veil = Some(Veil {
                        kind: VeilKind::Web,
                        width_start: (wide / 3) as u16,
                        width_end: wide.min(4_000) as u16,
                    });
                }
            }
            // Le muscle quitte le dos pour les pattes.
            Trait::Springs if leg => {
                s.tissue.push.tendon = more(s.tissue.push.tendon, 24);
                s.tissue.push.bulk = more(s.tissue.push.bulk, 6);
            }
            Trait::Springs if !limb => {
                s.tissue.push.bulk = less(s.tissue.push.bulk, 90);
                s.tissue.pull.bulk = less(s.tissue.pull.bulk, 90);
            }
            Trait::Chest if !limb => {
                s.radius_start = grow(s.radius_start, 14);
                s.radius_end = grow(s.radius_end, 14);
                s.tissue.push.bulk = more(s.tissue.push.bulk, 8);
                s.tissue.pull.bulk = more(s.tissue.pull.bulk, 8);
            }
            Trait::Slim if !limb => {
                s.radius_start = shrink(s.radius_start, 18);
                s.radius_end = shrink(s.radius_end, 18);
            }
            Trait::Veils if parts.wing[i] => {
                s.length = grow(s.length, 35);
                if let Some(veil) = &mut s.tissue.veil {
                    veil.width_start = grow(veil.width_start, 10);
                    veil.width_end = grow(veil.width_end, 10);
                }
            }
            Trait::Bladder if !limb => {
                if let Some(organ) = &mut s.tissue.organ {
                    organ.size = more(organ.size, 12);
                }
            }
            // Et l'inverse du bond : le muscle va des pattes vers la queue.
            Trait::Blade if !limb => {
                if let Some(veil) = &mut s.tissue.veil {
                    veil.width_start = grow(veil.width_start, 60);
                    veil.width_end = grow(veil.width_end, 60);
                    s.radius_start = grow(s.radius_start, 40);
                    s.radius_end = grow(s.radius_end, 40);
                }
                for muscle in [&mut s.tissue.push, &mut s.tissue.pull] {
                    muscle.bulk = more(muscle.bulk, 8);
                    // Des fibres lentes, qui tiennent.
                    muscle.fast = less(muscle.fast, 90);
                }
            }
            Trait::Blade if leg => {
                s.tissue.push.bulk = less(s.tissue.push.bulk, 70);
                s.tissue.pull.bulk = less(s.tissue.pull.bulk, 70);
            }
            Trait::Claws if leg => {
                s.tissue.push.lever = more(s.tissue.push.lever, 9);
                if parts.foot[i] {
                    let old = s.tissue.claws.map_or(0, |c| u32::from(c.length_mm));
                    let long = (old + reach * notch / 60).clamp(12, 90);
                    s.tissue.claws = Some(Claws {
                        count: 3,
                        length_mm: long as u8,
                        width_mm: (long / 6).max(3) as u8,
                        curve: 40,
                    });
                }
            }
            _ => {}
        }
    }
    if nature == Trait::Bladder && !segments.iter().any(is_bladder) {
        return None;
    }
    // Le petit garde la bouche, les yeux et le régime de son parent.
    Recipe::with_parts(segments, parent.parts().to_vec(), parent.diet()).ok()
}

fn is_bladder(s: &Segment) -> bool {
    matches!(
        s.tissue.organ,
        Some(Organ {
            kind: OrganKind::GasSac,
            ..
        })
    )
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::families;
    use creature_core::cell::{presets, random_cell};

    /// Six générations de suite, sur toutes les formes d'héritière : toujours trois petits
    /// différents, un vrai gain, un vrai prix, et la même portée pour la même graine.
    #[test]
    fn every_litter_offers_three_real_choices() {
        let cells = std::iter::once(presets::player()).chain((0..12).map(random_cell));
        for (line, cell) in cells.enumerate() {
            let mut body = families::heir(&cell).unwrap().1;
            for birth in 0..6u64 {
                let habits = Habits {
                    run: 3,
                    swim: 1,
                    ..Habits::default()
                };
                let seed = line as u64 * 100 + birth;
                let young = litter(&body, habits, seed);
                assert_eq!(young, litter(&body, habits, seed));
                assert_eq!(young.len(), LITTER, "line {line}, birth {birth}");
                // Les trois premières portées : 10 % au moins sur ce qui est annoncé (critère 8).
                let ease = if birth < 3 { 1 } else { EASED };
                for h in &young {
                    let (gain, cost) = (h.gain.share_pm(), h.cost.share_pm());
                    let told = format!("line {line}, birth {birth}: {h:?}");
                    assert!(gain >= GAIN_PM / ease && cost <= -COST_PM / ease, "{told}");
                }
                body = young[birth as usize % LITTER].recipe.clone();
            }
        }
    }

    #[test]
    fn the_first_hatchling_answers_the_life_of_its_parent() {
        let body = families::slab().unwrap();
        let body = crate::samples::rebuilt(&body, &crate::samples::Build::uniform(440)).unwrap();
        let first = |habits| litter(&body, habits, 7)[0].nature;
        let swimmer = Habits {
            swim: 9,
            run: 2,
            ..Habits::default()
        };
        let runner = Habits {
            run: 9,
            swim: 2,
            ..Habits::default()
        };
        assert!([Trait::Webs, Trait::Blade].contains(&first(swimmer)));
        assert!([Trait::Legs, Trait::Chest].contains(&first(runner)));
    }
}
