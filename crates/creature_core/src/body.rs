//! Bilan du corps : masses, sections, leviers, surfaces. Tout ce dont les capacités ont besoin,
//! et rien d'autre. En entiers.
//!
//! La masse fait foi pour le jeu ; celle de [`crate::Stats`] est l'ancienne estimation, sans os,
//! muscles ni cuirasse.

use crate::layout::{Layout, PlacedSegment, Side};
use crate::part::{implied, Diet, Part, PartKind, Place, Spot};
use crate::recipe::{Recipe, SegmentKind};
use crate::senses::Senses;
use crate::stats::{leaves, raw_skin, raw_volume, supports, GRAVITY, PI_DEN, PI_NUM};
use crate::tissue::{Joint, Muscle, OrganKind, VeilKind};
use crate::tuning::*;

/// Muscles réunis par usage. Un même muscle peut servir à plusieurs usages.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct MusclePool {
    pub mass_mg: u64,
    fast: u64,
    tendon: u64,
    lever: u64,
}

impl MusclePool {
    fn add(&mut self, mass_mg: u64, gene: &Muscle) {
        self.mass_mg += mass_mg;
        self.fast += mass_mg * u64::from(gene.fast);
        self.tendon += mass_mg * u64::from(gene.tendon);
        self.lever += mass_mg * u64::from(gene.lever);
    }

    /// Moyennes des gènes, pesées par la masse, de 0 à 255.
    pub fn fast(&self) -> u64 {
        self.fast.checked_div(self.mass_mg).unwrap_or(128)
    }

    pub fn tendon(&self) -> u64 {
        self.tendon / self.mass_mg.max(1)
    }

    /// Bras de levier moyen, en millièmes de l'os.
    pub fn lever_pm(&self) -> u64 {
        LEVER_MIN_PM + LEVER_SPAN_PM * (self.lever / self.mass_mg.max(1)) / 255
    }
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Body {
    pub mass_g: u64,
    pub volume_mm3: u64,
    /// Densité poumons pleins, eau = 1000.
    pub density_pm: u64,
    pub center_of_mass_mm: [i32; 3],
    pub armor_g: u64,
    /// Longueur cumulée de l'axe, tête et queue comprises.
    pub axis_length_mm: u64,
    /// Rayon le plus fort de l'axe.
    pub girth_mm: u64,
    /// Assez d'articulations dans l'axe pour galoper.
    pub flexible_spine: bool,

    pub leg_count: u32,
    pub leg_length_mm: u64,
    /// 1000 = pattes sous le corps ; bas = pattes écartées.
    pub upright_pm: u64,
    /// Flexion moyenne des pattes, en degrés.
    pub leg_flexion: u64,
    /// Du talon le plus en arrière au doigt le plus en avant, en Z.
    pub stance_z_mm: (i32, i32),
    /// Poids sur la section des os d'appui.
    pub bone_stress_kpa: u64,

    /// Tous les muscles.
    pub muscle: MusclePool,
    /// Pousseurs des pattes d'appui.
    pub stance: MusclePool,
    /// Pousseurs des ailes libres : une aile qui porte le corps ne bat pas.
    pub flight: MusclePool,
    /// Muscles de l'axe : reptation, ondulation, queue.
    pub axial: MusclePool,
    /// Pousseurs des membres palmés, des membres à nageoire.
    pub paddle: MusclePool,
    pub fin_limb: MusclePool,
    /// Pousseurs des membres griffus, qui creusent.
    pub dig: MusclePool,
    /// Tous les muscles des membres griffus, et des membres à pelotes, qui grimpent.
    pub clawed: MusclePool,
    pub padded: MusclePool,

    /// Voiles paires de vol, les deux côtés.
    pub wing_area_mm2: u64,
    pub wing_span_mm: u64,
    pub tail_fin: bool,

    /// Meilleure pression d'une patte griffue sur le sol.
    pub claw_pressure_kpa: u64,
    /// Surface des griffes qui déblaie, courbure déduite.
    pub shovel_mm2: u64,
    /// Force de prise des membres à griffes crochues, usure et rupture comprises.
    pub claw_grip_mn: u64,
    pub pad_mm2: u64,

    pub gills: bool,
    /// Muscle de la poche à réaction.
    pub jet_mg: u64,

    pub senses: Senses,
}

struct Limb {
    /// Du bout vers le tronc.
    chain: Vec<usize>,
    length: u64,
}

fn limbs(segments: &[PlacedSegment], is_leaf: &[bool]) -> Vec<Limb> {
    let is_tip = |i: &usize| is_leaf[*i] && segments[*i].kind == SegmentKind::Limb;
    let tips = (0..segments.len()).filter(is_tip);
    tips.map(|tip| {
        let mut chain = vec![tip];
        let mut length = segments[tip].length as u64;
        let mut s = &segments[tip];
        while let Some(p) = s.parent.filter(|p| segments[*p].kind == SegmentKind::Limb) {
            chain.push(p);
            length += (segments[p].length * s.attach / 255) as u64;
            s = &segments[p];
        }
        Limb { chain, length }
    })
    .collect()
}

impl Body {
    pub fn of(recipe: &Recipe) -> Self {
        Self::measured(recipe, true)
    }

    /// Le même bilan, `senses` laissé à zéro : pour qui pèse des milliers de corps à la suite.
    pub fn without_senses(recipe: &Recipe) -> Self {
        Self::measured(recipe, false)
    }

    fn measured(recipe: &Recipe, senses: bool) -> Self {
        let layout = Layout::of(recipe);
        let placed = layout.segments();
        let count = placed.len();
        let genes: Vec<_> = placed
            .iter()
            .map(|s| recipe.segments()[s.source].tissue)
            .collect();
        let is_leaf = leaves(placed);
        let mut body = Self::default();

        // Place disponible pour le muscle dans chaque segment, et ce que les gènes réclament.
        let volumes: Vec<u64> = (0..count)
            .map(|i| raw_volume(&placed[i], is_leaf[i]) * PI_NUM / (6 * PI_DEN))
            .collect();
        let bone = |i: usize| u64::from(genes[i].bone).pow(2) / 255;
        let organ = |i: usize| {
            let size = genes[i].organ.map_or(0, |o| u64::from(o.size));
            size.min(255 - bone(i))
        };
        let mut demand = vec![0u64; count];
        for (s, g) in placed.iter().zip(&genes) {
            if let Some(host) = s.parent.filter(|_| g.joint != Joint::Fused) {
                demand[host] += u64::from(g.push.bulk) + u64::from(g.pull.bulk);
            }
        }
        // (masse en mg, section utile en mm²) d'un groupe de l'articulation `i`.
        let muscle = |i: usize, gene: &Muscle| -> (u64, u64) {
            let Some(host) = placed[i].parent.filter(|_| genes[i].joint != Joint::Fused) else {
                return (0, 0);
            };
            let viscera = match placed[host].kind {
                SegmentKind::Axis => AXIS_VISCERA,
                SegmentKind::Limb => LIMB_VISCERA,
            };
            let room = 255u64.saturating_sub(bone(host) + organ(host) + viscera);
            let wanted = demand[host].max(1);
            let volume = volumes[host] * u64::from(gene.bulk) * wanted.min(room) / (wanted * 255);
            let mass = volume * MUSCLE_DENSITY_PM / 1_000;
            (mass, volume * PENNATION / placed[host].length as u64)
        };

        // Masses et surfaces, segment par segment.
        let mut mass_mg = 0u64;
        let mut armor_mg = 0u64;
        let mut moment = [0i128; 3];
        let mut axis_joints = 0;
        for (i, s) in placed.iter().enumerate() {
            let g = &genes[i];
            let gas = matches!(g.organ, Some(o) if o.kind == OrganKind::GasSac);
            let organ_density = if gas { 0 } else { SOFT_DENSITY_PM };
            let soft = 255 - bone(i) - organ(i);
            let mix = bone(i) * BONE_DENSITY_PM + organ(i) * organ_density + soft * SOFT_DENSITY_PM;
            let armor =
                raw_skin(s) * PI_NUM / PI_DEN * u64::from(g.armor_mm) * ARMOR_DENSITY_PM / 1_000;
            let veil = g.veil.map_or(0, |v| veil_area(s, v));
            let claws = g.claws.map_or(0, |c| {
                // Cône : π/12 · largeur² · longueur.
                let one = u64::from(c.width_mm).pow(2) * u64::from(c.length_mm) * 262 / 1_000;
                one * u64::from(c.count)
            });
            let mut own = volumes[i] * mix / 255_000
                + armor
                + veil * VEIL_MG_PER_1000_MM2 / 1_000
                + claws * CLAW_DENSITY_PM / 1_000;
            for gene in [&g.push, &g.pull] {
                let (mass, _) = muscle(i, gene);
                body.muscle.add(mass, gene);
                // Le muscle remplace de la chair molle : seul l'écart de densité s'ajoute.
                own += mass * (MUSCLE_DENSITY_PM - SOFT_DENSITY_PM) / MUSCLE_DENSITY_PM;
                if s.kind == SegmentKind::Axis {
                    body.axial.add(mass, gene);
                }
            }
            mass_mg += own;
            armor_mg += armor;
            body.volume_mm3 += volumes[i] + armor * 1_000 / ARMOR_DENSITY_PM;
            for (axis, m) in moment.iter_mut().enumerate() {
                *m += i128::from(own) * i128::from(s.start[axis] + s.end[axis]);
            }
            if s.kind == SegmentKind::Axis {
                body.axis_length_mm += s.length as u64;
                body.girth_mm = body.girth_mm.max(s.radius_start.max(s.radius_end) as u64);
                axis_joints += u32::from(s.parent.is_some() && g.joint != Joint::Fused);
                body.tail_fin |= g.veil.is_some_and(|v| v.kind == VeilKind::Fin);
            }
            if let Some(o) = g.organ {
                let organ_mg = volumes[i] * organ(i) / 255;
                body.gills |= o.kind == OrganKind::Gills;
                if o.kind == OrganKind::JetPouch {
                    // La moitié de la poche est de l'eau.
                    body.jet_mg += organ_mg / 2;
                }
            }
        }
        // Une tête ordinaire pèse déjà sa bouche et ses yeux : l'écart peut être négatif.
        let (own, own_moment) = parts_mass(recipe, &layout);
        let own_volume = own * 1_000 / SOFT_DENSITY_PM as i64;
        mass_mg = mass_mg.saturating_add_signed(own);
        body.volume_mm3 = body.volume_mm3.saturating_add_signed(own_volume);
        for (m, part) in moment.iter_mut().zip(own_moment) {
            *m += part;
        }
        if recipe.diet() == Some(Diet::Grazer) {
            // Les boyaux sont dans le segment d'axe le plus gros.
            let gut = mass_mg * GRAZER_GUT_PM / 1_000;
            let axis = (0..count).filter(|i| placed[*i].kind == SegmentKind::Axis);
            if let Some(s) = axis.max_by_key(|i| volumes[*i]).map(|i| &placed[i]) {
                for (axis, m) in moment.iter_mut().enumerate() {
                    *m += i128::from(gut) * i128::from(s.start[axis] + s.end[axis]);
                }
            }
            mass_mg += gut;
            body.volume_mm3 += gut * 1_000 / SOFT_DENSITY_PM;
        }
        body.mass_g = (mass_mg / 1_000).max(1);
        body.armor_g = armor_mg / 1_000;
        body.center_of_mass_mm = moment.map(|m| (m / (2 * i128::from(mass_mg.max(1)))) as i32);
        body.density_pm =
            body.mass_g * 1_000_000 / (body.volume_mm3 * (1_000 + LUNG_AIR_PM) / 1_000).max(1);
        body.flexible_spine = axis_joints >= 2;

        // Appuis.
        let feet = supports(&layout, &is_leaf);
        body.leg_count = feet.len() as u32;
        let mut bears = vec![false; count];
        if !feet.is_empty() {
            let n = feet.len() as u64;
            let mut bone_section = 0;
            let mut flexion = (0, 0);
            let soles = feet
                .iter()
                .map(|f| (placed[f.tip].start[2], placed[f.tip].end[2]));
            body.stance_z_mm = soles.fold((i32::MAX, i32::MIN), |(lo, hi), (a, b)| {
                (lo.min(a).min(b), hi.max(a).max(b))
            });
            for foot in &feet {
                let shape = usize::from(genes[foot.tip].foot.code());
                body.leg_length_mm += foot.length * FOOT_LENGTH_PM[shape] / 1_000;
                body.upright_pm += foot.drop * 1_000 / foot.length.max(1);
                let mut thinnest = u64::MAX;
                let mut at = Some(foot.tip);
                while let Some(i) = at.filter(|i| placed[*i].kind == SegmentKind::Limb) {
                    let s = &placed[i];
                    let radius = s.radius_start.min(s.radius_end) as u64;
                    thinnest = thinnest.min(radius * u64::from(genes[i].bone));
                    if genes[i].joint != Joint::Fused {
                        flexion = (flexion.0 + u64::from(genes[i].flexion), flexion.1 + 1);
                    }
                    bears[i] = true;
                    at = s.parent;
                }
                bone_section += thinnest * thinnest * PI_NUM / PI_DEN;
            }
            body.leg_length_mm /= n;
            body.upright_pm = (body.upright_pm / n).min(1_000);
            body.leg_flexion = flexion.0 / u64::max(flexion.1, 1);
            body.bone_stress_kpa = body.weight_mn() * 255 * 255 / bone_section.max(1);
        }

        // Usages des membres. On marque les segments, pour ne pas compter deux fois la cuisse
        // d'un membre qui se divise.
        let doubled = |i: usize| {
            let twin = |s: &PlacedSegment| s.source == placed[i].source && s.side == Side::Mirror;
            placed.iter().any(twin)
        };
        let is_wing = |v: VeilKind| matches!(v, VeilKind::Membrane | VeilKind::Plumage);
        let mut flaps = vec![false; count];
        let mut webbed = vec![false; count];
        let mut finned = vec![false; count];
        let mut clawed = vec![false; count];
        let mut padded = vec![false; count];
        let mut clawed_limbs = 0;
        let mut claw_section = 0;
        let mut hooks = vec![false; count];
        let all_limbs = limbs(placed, &is_leaf);
        for limb in &all_limbs {
            let has =
                |test: &dyn Fn(usize) -> bool| -> bool { limb.chain.iter().any(|i| test(*i)) };
            let veil = |i: usize| genes[i].veil.map(|v| v.kind);
            let mark = |set: &mut Vec<bool>| limb.chain.iter().for_each(|i| set[*i] = true);
            if has(&|i| veil(i).is_some_and(is_wing) && doubled(i)) {
                body.wing_span_mm = body.wing_span_mm.max(2 * limb.length);
                if !has(&|i| bears[i]) {
                    mark(&mut flaps);
                }
            }
            if has(&|i| veil(i) == Some(VeilKind::Web)) {
                mark(&mut webbed);
            }
            if has(&|i| veil(i) == Some(VeilKind::Fin)) {
                mark(&mut finned);
            }
            if has(&|i| genes[i].organ.is_some_and(|o| o.kind == OrganKind::Pads)) {
                mark(&mut padded);
            }
            let Some(c) = limb.chain.iter().find_map(|i| genes[*i].claws) else {
                continue;
            };
            mark(&mut clawed);
            let (n, width) = (u64::from(c.count), u64::from(c.width_mm));
            let force = push_force(limb, placed, |i| {
                (genes[i].joint != Joint::Fused)
                    .then(|| (muscle(i, &genes[i].push).1, genes[i].push.lever))
            });
            body.claw_pressure_kpa = body
                .claw_pressure_kpa
                .max(force / (n * width * CLAW_EDGE_MM));
            let straight = u64::from(180 - c.curve);
            body.shovel_mm2 += n * width * u64::from(c.length_mm) * straight / 180;
            if u64::from(c.curve) >= HOOK_DEGREES {
                clawed_limbs += 1;
                claw_section += n * width * width;
                mark(&mut hooks);
            }
        }
        for (i, s) in placed.iter().enumerate() {
            if s.kind == SegmentKind::Axis {
                continue;
            }
            let g = &genes[i];
            if let Some(v) = g.veil.filter(|v| is_wing(v.kind) && doubled(i)) {
                body.wing_area_mm2 += veil_area(s, v);
            }
            if let Some(o) = g.organ.filter(|o| o.kind == OrganKind::Pads) {
                // Le dessous du pied : deux fois la section du bout.
                let sole = 2 * (s.radius_end as u64).pow(2) * PI_NUM / PI_DEN;
                body.pad_mm2 += sole * u64::from(o.size) / 255;
            }
            let ((push, _), (pull, pull_section)) = (muscle(i, &g.push), muscle(i, &g.pull));
            for (used, pool) in [
                (bears[i], &mut body.stance),
                (flaps[i], &mut body.flight),
                (webbed[i], &mut body.paddle),
                (finned[i], &mut body.fin_limb),
                (clawed[i], &mut body.dig),
            ] {
                if used {
                    pool.add(push, &g.push);
                }
            }
            for (used, pool) in [(clawed[i], &mut body.clawed), (padded[i], &mut body.padded)] {
                if used {
                    pool.add(push, &g.push);
                    pool.add(pull, &g.pull);
                }
            }
            if hooks[i] {
                body.claw_grip_mn += pull_section * MUSCLE_TENSION_MN_MM2 * GRIP_YIELD_PM / 1_000;
            }
        }
        // En grimpant, la moitié des membres tient pendant que l'autre avance.
        body.claw_grip_mn = body.claw_grip_mn.min(claw_section * CLAW_LOAD_MN_MM2);
        if clawed_limbs > 1 {
            body.claw_grip_mn /= 2;
        }
        if senses {
            body.senses = Senses::measure(recipe, &layout, &feet, body.mass_g);
        }
        body
    }

    /// Poids en mN.
    pub fn weight_mn(&self) -> u64 {
        self.mass_g * GRAVITY / 1_000
    }

    /// Part d'un groupe de muscles dans la masse, en millièmes.
    pub fn share_pm(&self, pool: &MusclePool) -> u64 {
        pool.mass_mg / self.mass_g
    }
}

/// Chair de la bouche et des yeux écrits, moins celle de la bouche et des yeux d'office qu'ils
/// remplacent : (masse en mg, moment doublé, comme celui des segments).
fn parts_mass(recipe: &Recipe, layout: &Layout) -> (i64, [i128; 3]) {
    let written = recipe.parts();
    let replaced = implied(layout);
    let replaced = replaced
        .iter()
        .filter(|p| written.iter().any(|w| w.kind == p.kind));
    let (mut total, mut moment) = (0, [0i128; 3]);
    for (sign, part) in (written.iter().map(|p| (1, p))).chain(replaced.map(|p| (-1, p))) {
        for angle in part.angles() {
            let Some(spot) = Spot::of(
                layout,
                Place {
                    angle,
                    ..part.place
                },
            ) else {
                continue;
            };
            let mass = sign * part_mass(part, &spot) as i64;
            total += mass;
            for (m, p) in moment.iter_mut().zip(spot.position) {
                *m += 2 * i128::from(mass) * i128::from(p);
            }
        }
    }
    (total, moment)
}

/// En mg. La mâchoire suit la largeur de la tête là où elle s'ouvre ; l'œil est une boule.
fn part_mass(part: &Part, spot: &Spot) -> u64 {
    let size = u64::from(part.size);
    let volume = match part.kind {
        PartKind::Mouth => size * (spot.radius as u64).pow(2) * PI_NUM / PI_DEN * JAW_PM / 1_000,
        PartKind::Eye => size.pow(3) * PI_NUM / (6 * PI_DEN),
        PartKind::Nostril | PartKind::Ear => 0,
    };
    volume * SOFT_DENSITY_PM / 1_000
}

fn veil_area(s: &PlacedSegment, v: crate::tissue::Veil) -> u64 {
    s.length as u64 * (u64::from(v.width_start) + u64::from(v.width_end)) / 2
}

/// Force au bout du membre en mN : moyenne, sur ses articulations, de
/// `tension × section × levier / distance au bout`.
fn push_force(
    limb: &Limb,
    placed: &[PlacedSegment],
    joint: impl Fn(usize) -> Option<(u64, u8)>,
) -> u64 {
    let (mut reach, mut sum, mut joints) = (0, 0, 0);
    for i in &limb.chain {
        let length = placed[*i].length as u64;
        reach += length;
        if let Some((section, lever)) = joint(*i) {
            let lever_pm = LEVER_MIN_PM + LEVER_SPAN_PM * u64::from(lever) / 255;
            sum += MUSCLE_TENSION_MN_MM2 * section * lever_pm * length / (reach * 1_000);
            joints += 1;
        }
    }
    sum / u64::max(joints, 1)
}
