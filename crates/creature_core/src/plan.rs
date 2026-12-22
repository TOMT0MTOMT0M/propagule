//! Plans de corps : quelques mesures lisibles, dépliées en recette. Sert aux trois créatures de
//! référence, aux créatures tirées d'une graine et aux tests.

use crate::random::SplitMix64;
use crate::recipe::{Direction, Recipe, RecipeError, Segment, SegmentKind};
use crate::tissue::{Claws, Joint, Muscle, Organ, OrganKind, Tissue, Veil, VeilKind};

/// Longueurs et rayons en mm.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Plan {
    /// Segments du tronc (2 au moins : bassin et poitrine), longueur et rayon de chacun.
    pub trunk: (u8, u16, u16),
    pub tail_segments: u8,
    /// Hauteur de la nageoire de queue ; 0 = aucune.
    pub tail_fin: u16,
    pub leg_pairs: u8,
    pub leg_length: u16,
    pub leg_radius: u16,
    /// Écartement des pattes : 0 = sous le corps, 127 = à 45°.
    pub splay: u8,
    pub leg_flexion: u8,
    pub leg_push: Muscle,
    pub leg_pull: Muscle,
    /// Muscles de l'axe, chaque côté.
    pub axis_bulk: u8,
    pub claws: Option<Claws>,
    /// Palmure (nage) ou membrane (plané) le long des pattes, et sa largeur.
    pub leg_veil: Option<(VeilKind, u16)>,
    pub pads: u8,
    pub wings: Option<Wings>,
    pub bone: u8,
    pub armor_mm: u8,
    /// Organe de la poitrine.
    pub organ: Option<Organ>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Wings {
    pub length: u16,
    pub radius: u16,
    /// Largeur moyenne de l'aile.
    pub chord: u16,
    pub push: u8,
}

const fn muscle(bulk: u8, lever: u8, tendon: u8) -> Muscle {
    Muscle {
        bulk,
        lever,
        fast: 128,
        tendon,
    }
}

impl Plan {
    pub fn build(&self) -> Result<Recipe, RecipeError> {
        use SegmentKind::{Axis, Limb};
        let mut out: Vec<Segment> = Vec::new();
        let (count, length, radius) = self.trunk;
        let count = count.max(2);
        let segment =
            |parent: Option<usize>, kind, attach, direction, length: u16, a: u16, b: u16| {
                let mut tissue = Tissue::default_for(kind);
                tissue.bone = self.bone;
                if kind == Axis {
                    tissue.push.bulk = self.axis_bulk;
                    tissue.pull.bulk = self.axis_bulk;
                    tissue.armor_mm = self.armor_mm;
                }
                Segment {
                    parent: parent.map(|p| p as u8),
                    kind,
                    mirrored: false,
                    attach,
                    direction: Direction::from_vector(direction)
                        .unwrap_or(Direction::from_vector([0, 0, 1]).expect("non-zero vector")),
                    length: length.clamp(20, 4000),
                    radius_start: a.max(3),
                    radius_end: b.max(3),
                    tissue,
                }
            };
        for i in 0..usize::from(count) {
            let attach = if i == 0 { 0 } else { 255 };
            out.push(segment(
                i.checked_sub(1),
                Axis,
                attach,
                [0, 0, 1],
                length,
                radius,
                radius,
            ));
        }
        let chest = usize::from(count) - 1;
        out[chest].tissue.organ = self.organ;
        out.push(segment(
            Some(chest),
            Axis,
            255,
            [0, 1, 3],
            radius * 3 / 2,
            radius * 3 / 5,
            radius * 2 / 5,
        ));

        let mut from = (0, 0, radius * 3 / 5);
        for i in 0..self.tail_segments {
            let next = from.2 * 2 / 3;
            let mut s = segment(Some(from.0), Axis, from.1, [0, 0, -1], length, from.2, next);
            if i + 1 == self.tail_segments && self.tail_fin > 0 {
                s.tissue.veil = Some(Veil {
                    kind: VeilKind::Fin,
                    width_start: self.tail_fin / 3,
                    width_end: self.tail_fin,
                });
            }
            out.push(s);
            from = (out.len() - 1, 255, next);
        }

        for pair in 0..usize::from(self.leg_pairs) {
            let slot = pair * chest / (usize::from(self.leg_pairs) - 1).max(1);
            let r = self.leg_radius;
            let down = [i32::from(self.splay), -127, 0];
            for lower in [false, true] {
                let mut s = if lower {
                    let on = Some(out.len() - 1);
                    segment(on, Limb, 255, down, self.leg_length / 2, r * 3 / 4, r / 2)
                } else {
                    segment(
                        Some(slot),
                        Limb,
                        128,
                        down,
                        self.leg_length / 2,
                        r,
                        r * 3 / 4,
                    )
                };
                s.mirrored = !lower;
                s.tissue.joint = if lower { Joint::Hinge } else { Joint::Ball };
                s.tissue.flexion = self.leg_flexion;
                s.tissue.push = self.leg_push;
                s.tissue.pull = self.leg_pull;
                s.tissue.veil = self.leg_veil.map(|(kind, width)| Veil {
                    kind,
                    width_start: width,
                    width_end: width,
                });
                if lower {
                    s.tissue.claws = self.claws;
                    s.tissue.organ = (self.pads > 0).then_some(Organ {
                        kind: OrganKind::Pads,
                        size: self.pads,
                    });
                }
                out.push(s);
            }
        }

        if let Some(w) = self.wings {
            for outer in [false, true] {
                let r = w.radius;
                let mut s = if outer {
                    let on = Some(out.len() - 1);
                    segment(on, Limb, 255, [127, 0, -20], w.length / 2, r * 3 / 4, r / 2)
                } else {
                    segment(
                        Some(chest),
                        Limb,
                        200,
                        [127, 10, 0],
                        w.length / 2,
                        r,
                        r * 3 / 4,
                    )
                };
                s.mirrored = !outer;
                s.tissue.push = muscle(w.push, 51, 0);
                s.tissue.pull = muscle(w.push / 8, 51, 0);
                s.tissue.veil = Some(Veil {
                    kind: VeilKind::Membrane,
                    width_start: w.chord,
                    width_end: w.chord,
                });
                out.push(s);
            }
        }
        Recipe::new(out)
    }

    /// Créature A de la proposition : 0,3 kg, deux pattes à griffes fines, deux ailes.
    pub const SMALL_FLYER: Self = Self {
        trunk: (2, 56, 23),
        tail_segments: 0,
        tail_fin: 0,
        leg_pairs: 1,
        leg_length: 80,
        leg_radius: 7,
        splay: 15,
        leg_flexion: 135,
        leg_push: muscle(58, 51, 170),
        leg_pull: muscle(14, 51, 0),
        axis_bulk: 4,
        claws: Some(Claws {
            count: 3,
            length_mm: 8,
            width_mm: 1,
            curve: 120,
        }),
        leg_veil: None,
        pads: 0,
        wings: Some(Wings {
            length: 330,
            radius: 4,
            chord: 91,
            push: 60,
        }),
        bone: 70,
        armor_mm: 0,
        organ: None,
    };

    /// Créature B : 25 kg, quatre pattes palmées et griffues.
    pub const MEDIUM_DIGGER: Self = Self {
        trunk: (2, 300, 88),
        tail_segments: 1,
        tail_fin: 0,
        leg_pairs: 2,
        leg_length: 500,
        leg_radius: 36,
        splay: 15,
        leg_flexion: 108,
        leg_push: muscle(32, 51, 85),
        leg_pull: muscle(18, 102, 0),
        axis_bulk: 12,
        claws: Some(Claws {
            count: 4,
            length_mm: 35,
            width_mm: 5,
            curve: 70,
        }),
        leg_veil: Some((VeilKind::Web, 60)),
        pads: 0,
        wings: None,
        bone: 80,
        armor_mm: 0,
        organ: None,
    };

    /// Créature C : 600 kg, quatre pattes en colonne, cuirassée.
    pub const LARGE_ARMORED: Self = Self {
        trunk: (2, 800, 225),
        tail_segments: 1,
        tail_fin: 0,
        leg_pairs: 2,
        leg_length: 1300,
        leg_radius: 115,
        splay: 5,
        leg_flexion: 83,
        leg_push: muscle(22, 51, 0),
        leg_pull: muscle(8, 51, 0),
        axis_bulk: 8,
        claws: Some(Claws {
            count: 4,
            length_mm: 60,
            width_mm: 80,
            curve: 20,
        }),
        leg_veil: None,
        pads: 0,
        wings: None,
        bone: 100,
        armor_mm: 12,
        organ: None,
    };
}

/// Créature complète tirée d'une graine, de quelques dizaines de grammes à plusieurs tonnes :
/// marcheurs, volants, planeurs, nageurs, fouisseurs, serpents, bêtes à pattes en surnombre,
/// avec parfois un organe étrange.
pub fn random_creature(seed: u64) -> Recipe {
    let mut rng = SplitMix64::new(seed);
    let mut plan = random_plan(&mut rng);
    // Trop grand pour le format : on réduit l'ensemble. Finit toujours par passer.
    loop {
        match plan.build() {
            Ok(recipe) => return recipe,
            Err(_) => shrink(&mut plan),
        }
    }
}

fn shrink(plan: &mut Plan) {
    let shorter = |v: &mut u16| *v = *v / 4 * 3;
    shorter(&mut plan.trunk.1);
    shorter(&mut plan.trunk.2);
    shorter(&mut plan.leg_length);
    shorter(&mut plan.leg_radius);
    shorter(&mut plan.tail_fin);
    if let Some((_, width)) = &mut plan.leg_veil {
        shorter(width);
    }
    if let Some(w) = &mut plan.wings {
        shorter(&mut w.length);
        shorter(&mut w.radius);
        shorter(&mut w.chord);
    }
}

fn random_plan(rng: &mut SplitMix64) -> Plan {
    let radius = (12 << rng.range(0, 4)) * rng.range(100, 199) / 100;
    let of = |rng: &mut SplitMix64, lo: i32, hi: i32| (radius * rng.range(lo, hi) / 100) as u16;
    let gene = |rng: &mut SplitMix64, lo: i32, hi: i32| rng.range(lo, hi) as u8;
    let group = |rng: &mut SplitMix64, lo: i32, hi: i32| Muscle {
        bulk: gene(rng, lo, hi),
        lever: gene(rng, 0, 200),
        fast: gene(rng, 30, 225),
        tendon: gene(rng, 0, 220),
    };
    let mut plan = Plan {
        trunk: (gene(rng, 2, 4), of(rng, 180, 320), radius as u16),
        tail_segments: gene(rng, 0, 3),
        tail_fin: 0,
        leg_pairs: 2,
        leg_length: of(rng, 250, 560),
        leg_radius: of(rng, 22, 42),
        splay: gene(rng, 0, 90),
        leg_flexion: gene(rng, 70, 150),
        leg_push: group(rng, 15, 45),
        leg_pull: group(rng, 6, 20),
        axis_bulk: gene(rng, 5, 20),
        claws: None,
        leg_veil: None,
        pads: 0,
        wings: None,
        bone: gene(rng, 55, 100),
        armor_mm: 0,
        organ: None,
    };
    let claw = |rng: &mut SplitMix64, width: (i32, i32), curve: (i32, i32)| Claws {
        count: gene(rng, 2, 5),
        length_mm: (radius * rng.range(20, 45) / 100).clamp(3, 250) as u8,
        width_mm: (radius * rng.range(width.0, width.1) / 100).clamp(1, 120) as u8,
        curve: gene(rng, curve.0, curve.1),
    };
    match rng.range(0, 6) {
        0 => plan.armor_mm = (radius * rng.range(0, 8) / 100) as u8,
        1 => {
            plan.leg_pairs = 1;
            plan.wings = Some(Wings {
                length: of(rng, 1000, 1600),
                radius: of(rng, 14, 22),
                chord: of(rng, 300, 480),
                push: gene(rng, 30, 70),
            });
            plan.claws = Some(claw(rng, (3, 6), (90, 150)));
        }
        2 => {
            plan.leg_veil = Some((VeilKind::Membrane, of(rng, 200, 450)));
            plan.splay = 110;
            plan.claws = Some(claw(rng, (3, 6), (90, 150)));
        }
        3 => {
            plan.tail_segments = 3;
            plan.tail_fin = of(rng, 150, 350);
            plan.axis_bulk = gene(rng, 30, 60);
            plan.leg_veil = Some((VeilKind::Web, of(rng, 40, 90)));
        }
        4 => {
            plan.leg_length = of(rng, 120, 220);
            plan.leg_push.lever = 220;
            plan.claws = Some(claw(rng, (6, 14), (0, 40)));
        }
        5 => {
            plan.leg_pairs = 0;
            plan.trunk.0 = 8;
            plan.tail_segments = 4;
            plan.axis_bulk = gene(rng, 30, 70);
        }
        _ => {
            plan.leg_pairs = gene(rng, 3, 4);
            plan.pads = gene(rng, 0, 255);
        }
    }
    if rng.chance(45) {
        let kind = OrganKind::ALL[rng.range(0, OrganKind::ALL.len() as i32 - 1) as usize];
        plan.organ = Some(Organ {
            kind,
            size: gene(rng, 20, 90),
        });
    }
    plan
}
