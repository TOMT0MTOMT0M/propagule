//! Le contrôle d'anatomie d'une espèce sauvage (spec 045, règles 6 à 8), sur le corps fini : contre son bâti,
//! puis contre ce que les vertébrés vivants tolèrent (`docs/references`, note 2, § 6). Tout en entiers.
//!
//! Les arthropodes n'y passent pas : ces bornes ont été mesurées sur des vertébrés.

use super::frame::Frame;
use super::{Front, Measured, Quirk, Stature};
use creature_core::tissue::VeilKind;
use creature_core::{Layout, PlacedSegment, Recipe, SegmentKind};

/// Une proportion ou une limite qu'un corps ne tient pas.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Fault {
    /// Pas le squelette d'un bâti.
    Shape,
    /// Loin du bâti : patte, tronc, cuisse, patte sur tronc.
    Leg,
    Trunk,
    Thigh,
    LegOnTrunk,
    /// Patte trop courte ou trop longue pour la masse.
    Reach,
    /// Fémur trop fin.
    Bone,
    /// Cou de plus d'une fois et demie la patte.
    Neck,
    /// Tête trop lourde pour le cou.
    Head,
    /// Envergure, charge et allongement des ailes.
    Span,
    WingLoad,
    Aspect,
    /// Trop lourd pour voler, pour creuser, pour marcher les pattes écartées.
    Flyer,
    Digger,
    Sprawl,
    /// Trop lourd pour deux pattes.
    Biped,
}

/// Écart admis au bâti, en millièmes (règle 6).
const KEPT_PM: (i64, i64) = (750, 1_330);
/// Longueur de la patte arrière sur la racine cubique de la masse, en cm et en kg, sur quatre pattes dressées.
const REACH: (i128, i128) = (8, 22);
/// La même au plus, au-delà d'une tonne : un géant est un pilier.
const GIANT_REACH: i128 = 13;
/// La même au moins, chez un fouisseur ou un cuirassé.
const SHORT_REACH: i128 = 7;
/// Quatre bâtis plus bas sur pattes que tous les mammifères mesurés : la borne y serait fausse, pas le corps.
/// Ces trois bornes et cette absence de borne sont un jugement, pas une mesure.
/// La loutre et le tatou cachent leur cuisse dans le flanc, l'hippopotame est un tonneau, et une tortue pèse sa
/// carapace.
const LOW_FRAMES: [(&str, i128); 4] =
    [("otter", 5), ("tatou", 5), ("wallower", 5), ("tortoise", 0)];
/// Os du fémur sur sa longueur, au moins, en millièmes.
const LEAST_BONE_PM: i64 = 70;
const MOST_NECK_PM: i64 = 1_500;
/// Charge de la nuque, au plus : part de la tête, en %, fois la longueur du cou en troncs. En millièmes.
const MOST_LOAD_PM: i128 = 7_950;
/// Envergure attendue à 1 kg, en mm, et écart admis (deux écarts types), en millièmes.
const SPAN_MM: u128 = 1_120;
const SPAN_PM: (u128, u128) = (672, 1_488);
/// Charge alaire au plus, en N/m² ; allongement.
const MOST_WING_LOAD: u64 = 245;
const ASPECT: (u64, u64) = (3, 15);
/// Le plus lourd oiseau volant, le plus lourd fouisseur, la plus lourde bête aux pattes écartées, en grammes.
const MOST_FLYER_G: u64 = 20_000;
const MOST_DIGGER_G: u64 = 80_000;
const MOST_SPRAWL_G: u64 = 100_000;
/// La plus lourde bête sur deux pattes : une grande autruche. Le `strider` n'y est pas tenu : sa longue queue
/// raide fait balancier, comme chez l'Utahraptor.
const MOST_BIPED_G: u64 = 160_000;
const BALANCED: &str = "strider";
/// Ventre d'une bête aux pattes écartées, au-dessus du sol, en millièmes de la profondeur du tronc.
const MOST_SPRAWL_PM: i64 = 500;

/// Ce que le contrôle doit savoir du plan, en plus du corps.
pub(super) struct Told {
    pub quirk: Quirk,
    pub front: Front,
    pub upright: bool,
    pub winged: bool,
    pub swims: bool,
}

/// L'envergure attendue à cette masse, en mm : 1,12 m par kg^0,35.
fn expected_span(mass_g: u64) -> u128 {
    // (m^7)^(1/4), puis la racine cinquième : m^0,35, cent fois pour garder deux décimales.
    let seventh = u128::from(mass_g.min(200_000)).pow(7);
    let wanted = seventh.isqrt().isqrt() * 100u128.pow(5);
    let (mut low, mut high) = (0u128, 20_000);
    while low + 1 < high {
        let middle = (low + high) / 2;
        if middle.pow(5) <= wanted {
            low = middle;
        } else {
            high = middle;
        }
    }
    // 1 000^0,35 = 11,220.
    low * SPAN_MM / 1_122
}

/// La patte arrière, de la hanche au bout du pied : la chaîne d'os la plus en arrière qui ne porte pas de voile.
fn hind(recipe: &Recipe, all: &[PlacedSegment]) -> Option<Vec<usize>> {
    let is_limb = |i: &usize| all[*i].kind == SegmentKind::Limb;
    let ends = (0..all.len()).filter(is_limb).filter(|i| {
        let mut children = all.iter().filter(|b| b.parent == Some(*i));
        !children.any(|b| b.kind == SegmentKind::Limb)
    });
    let chains = ends.map(|end| {
        let mut chain: Vec<usize> = std::iter::successors(Some(end), |i| all[*i].parent)
            .take_while(is_limb)
            .collect();
        chain.reverse();
        chain
    });
    // Une palmure n'est pas une aile.
    let bare = |i: &usize| {
        let veil = recipe.segments()[all[*i].source].tissue.veil;
        veil.is_none_or(|v| v.kind == VeilKind::Web)
    };
    chains
        .filter(|c| c.len() >= 4 && c.iter().all(bare))
        .min_by_key(|c| (all[c[0]].start[2], c[0]))
}

/// La première faute de ce corps, ou rien.
pub(super) fn fault(frame: &Frame, made: &Measured, told: &Told) -> Option<Fault> {
    measured(frame, made, told).err()
}

fn measured(frame: &Frame, made: &Measured, told: &Told) -> Result<(), Fault> {
    let (read, stature) = (frame.as_read(), frame.breed.stature);
    let layout = Layout::of(&made.recipe);
    let all = layout.segments();
    let mass_g = made.body.mass_g;

    let is_axis = |i: &usize| all[*i].kind == SegmentKind::Axis;
    let tip = (0..all.len())
        .filter(is_axis)
        .max_by_key(|i| all[*i].end[2])
        .ok_or(Fault::Shape)?;
    let mut spine: Vec<usize> = std::iter::successors(Some(tip), |i| all[*i].parent).collect();
    spine.reverse();
    // Chaque anneau coupe un os du tronc en deux.
    let trunk_bones = read.bones.0 * if told.quirk == Quirk::Rings { 2 } else { 1 };
    // Une trompe ajoute deux maillons.
    let nose = if told.front == Front::Siphon { 2 } else { 0 };
    if spine.len() != trunk_bones + read.bones.1 + 1 + nose {
        return Err(Fault::Shape);
    }
    let (trunk, rest) = spine.split_at(trunk_bones);
    let (neck, head) = rest.split_at(read.bones.1);
    let long = |bones: &[usize]| bones.iter().map(|i| i64::from(all[*i].length)).sum::<i64>();
    let wide = |i: &usize| i64::from(all[*i].radius_start.max(all[*i].radius_end));
    let girth = trunk.iter().map(wide).max().unwrap_or(1).max(1);
    let trunk_long = long(trunk).max(1);

    let leg = hind(&made.recipe, all).ok_or(Fault::Shape)?;
    let femur = &all[leg[1]];
    let leg_long = long(&leg[1..leg.len().min(4)]).max(1);
    let thick = i64::from(femur.radius_start + femur.radius_end);

    // Contre le bâti, dans son unité : le plus fort rayon du tronc.
    let kept = |own: i64, read: i32| own * 1_000_000 / girth / i64::from(read.max(1));
    let within = |pm: i64, fault: Fault| {
        if (KEPT_PM.0..=KEPT_PM.1).contains(&pm) {
            Ok(())
        } else {
            Err(fault)
        }
    };
    let leg_pm = kept(leg_long, read.hind.iter().sum());
    let trunk_pm = kept(trunk_long, read.trunk);
    within(leg_pm, Fault::Leg)?;
    within(trunk_pm, Fault::Trunk)?;
    within(kept(thick, 2 * read.thigh), Fault::Thigh)?;
    within(leg_pm * 1_000 / trunk_pm, Fault::LegOnTrunk)?;

    // Contre le vivant.
    let unless = |bad: bool, fault: Fault| if bad { Err(fault) } else { Ok(()) };
    if frame.breed.legs.len() == 2 && told.upright {
        // Le rapport au cube : des mm au cube par gramme.
        let cube = |r: i128| r.pow(3) * i128::from(mass_g);
        let own = i128::from(leg_long).pow(3);
        let digs = matches!(stature, Stature::Digger | Stature::Armoured);
        let low = LOW_FRAMES
            .iter()
            .find(|(name, _)| *name == frame.breed.name);
        let least = match low {
            Some((_, least)) => *least,
            None if digs => SHORT_REACH,
            None => REACH.0,
        };
        let most = if mass_g > 1_000_000 {
            GIANT_REACH
        } else {
            REACH.1
        };
        unless(own < cube(least) || own > cube(most), Fault::Reach)?;
    }
    let bone = i64::from(made.recipe.segments()[femur.source].tissue.bone);
    let bone_pm = thick * bone * 1_000 / 255 / i64::from(femur.length.max(1));
    unless(bone_pm < LEAST_BONE_PM, Fault::Bone)?;
    let neck_long = long(neck);
    unless(
        !told.swims && neck_long * 1_000 > leg_long * MOST_NECK_PM,
        Fault::Neck,
    )?;

    // Tête et cou en part de la chair, à volume égal : ce que la nuque porte.
    let volume = |b: &PlacedSegment| {
        let (a, z) = (i128::from(b.radius_start), i128::from(b.radius_end));
        i128::from(b.length) * (a * a + a * z + z * z)
    };
    let sum = |bones: &[usize]| bones.iter().map(|i| volume(&all[*i])).sum::<i128>();
    let whole = all.iter().map(volume).sum::<i128>().max(1);
    let load_pm = (2 * sum(head) + sum(neck)) * 50 * i128::from(neck_long) * 1_000
        / (whole * i128::from(trunk_long));
    unless(load_pm > MOST_LOAD_PM, Fault::Head)?;

    if told.winged && made.body.wing_area_mm2 > 0 {
        let (span, area) = (made.body.wing_span_mm, made.body.wing_area_mm2);
        let share = u128::from(span) * 1_000 / expected_span(mass_g).max(1);
        unless(!(SPAN_PM.0..=SPAN_PM.1).contains(&share), Fault::Span)?;
        unless(mass_g * 9_810 > MOST_WING_LOAD * area, Fault::WingLoad)?;
        let square = span * span;
        unless(
            square < ASPECT.0 * area || square > ASPECT.1 * area,
            Fault::Aspect,
        )?;
        unless(mass_g > MOST_FLYER_G, Fault::Flyer)?;
    }
    unless(
        stature == Stature::Digger && mass_g > MOST_DIGGER_G,
        Fault::Digger,
    )?;
    let two = frame.breed.legs.len() == 1 && frame.breed.name != BALANCED;
    unless(two && mass_g > MOST_BIPED_G, Fault::Biped)?;
    if !told.upright {
        let low = |i: &usize| {
            let b = &all[*i];
            (b.start[1] - b.radius_start).min(b.end[1] - b.radius_end)
        };
        let floor = layout.bounds().0[1];
        let belly = i64::from(trunk.iter().map(low).min().unwrap_or(floor) - floor);
        let high = belly * 1_000 > 2 * girth * MOST_SPRAWL_PM;
        unless(high || mass_g > MOST_SPRAWL_G, Fault::Sprawl)?;
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_expected_span_follows_the_law() {
        for (kg, wanted) in [(1u64, 1_120i64), (4, 1_819), (9, 2_416), (20, 3_195)] {
            let own = expected_span(kg * 1_000) as i64;
            assert!((own - wanted).abs() < 20, "{kg} kg: {own} mm for {wanted}");
        }
    }
}
