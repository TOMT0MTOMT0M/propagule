//! Le contrôle d'anatomie d'une espèce sauvage (spec 045, règles 6 à 8), sur le corps fini : contre son bâti,
//! puis contre ce que les vertébrés vivants tolèrent (`docs/references/bornes-des-vertebres.md`). Tout en
//! entiers.
//!
//! Chaque borne dit d'où elle vient : « mesure » (lue dans une étude), « dérivée » (calculée sur des mesures),
//! ou « jugement » (choisie par nous). Les arthropodes n'y passent pas : ces bornes viennent de vertébrés.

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
    /// Avant-bras trop court ou trop long pour l'humérus.
    Forearm,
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

/// Écart admis au bâti, en millièmes (règle 6). Jugement : aucune étude ne dit de combien une espèce s'écarte de
/// ses parents proches.
const KEPT_PM: (i64, i64) = (750, 1_330);
/// Longueur de la patte arrière sur la racine cubique de la masse, en cm et en kg, sur quatre pattes dressées.
/// Dérivée de 49 mammifères mesurés (Garland et Janis 1993) : du rhinocéros, 8, au renne, 22.
const REACH: (i128, i128) = (8, 22);
/// La même au plus, au-delà d'une tonne : un géant est un pilier. Jugement, sur peu d'espèces.
const GIANT_REACH: i128 = 13;
/// Le seul géant haut sur pattes : la girafe, 15,6 dans la même étude. Il garde la borne des autres.
const LOFTY: &str = "sloper";
/// La même au moins, chez un fouisseur ou un cuirassé. Jugement : le blaireau et la mouffette font 11.
const SHORT_REACH: i128 = 7;
/// Quatre bâtis plus bas sur pattes que tous les mammifères mesurés : la borne y serait fausse, pas le corps.
/// Jugement : ces trois bornes et cette absence de borne ne viennent d'aucune mesure.
/// La loutre et le tatou cachent leur cuisse dans le flanc, l'hippopotame est un tonneau, et une tortue pèse sa
/// carapace.
const LOW_FRAMES: [(&str, i128); 4] =
    [("otter", 5), ("tatou", 5), ("wallower", 5), ("tortoise", 0)];
/// Avant-bras sur humérus, en millièmes, chez une bête à quatre pattes : de l'oryctérope et des pangolins (630) aux
/// petites antilopes (1 170), avec un jeu de 15 %, qui est un jugement.
const FOREARM_PM: (i64, i64) = (550, 1_350);
/// Os du fémur sur sa longueur, au moins, en millièmes. Dérivée : 86 à 97 en moyenne sur 234 espèces (Campione et
/// Evans 2012) ; la marge d'un cinquième est un jugement.
const LEAST_BONE_PM: i64 = 70;
/// Longueur du cou sur celle de la patte, au plus, à terre. Jugement : la bête doit boire et brouter.
const MOST_NECK_PM: i64 = 1_500;
/// Charge de la nuque, au plus : part de la tête, en %, fois la longueur du cou en troncs. En millièmes.
/// Jugement : le double d'un cheval, environ 4 d'après la masse mesurée de sa tête et de son cou.
const MOST_LOAD_PM: i128 = 7_950;
/// Envergure attendue à 1 kg, en mm, et écart admis (deux écarts types), en millièmes. Dérivée de 130 oiseaux
/// mesurés en vol (Alerstam et al. 2007).
const SPAN_MM: u128 = 1_120;
const SPAN_PM: (u128, u128) = (672, 1_488);
/// Charge alaire au plus, en N/m² : repère publié, 25 kg/m² ; le plus chargé des 130 oiseaux fait 209.
const MOST_WING_LOAD: u64 = 245;
/// Allongement d'une aile d'oiseau : mesure.
const ASPECT: (u64, u64) = (3, 15);
/// Le plus lourd oiseau volant, en grammes : l'outarde kori, jusqu'à 19 kg.
const MOST_FLYER_G: u64 = 20_000;
/// Le plus lourd fouisseur : l'oryctérope, 60 à 80 kg.
const MOST_DIGGER_G: u64 = 80_000;
/// La plus lourde bête aux pattes écartées. Jugement : un grand dragon de Komodo reste en dessous.
const MOST_SPRAWL_G: u64 = 100_000;
/// La plus lourde bête sur deux pattes : une grande autruche, environ 150 kg.
const MOST_BIPED_G: u64 = 160_000;
/// La même borne pour un bâti dont la longue queue raide fait balancier, comme chez l'Utahraptor (300 à 500 kg).
const BALANCED: (&str, u64) = ("strider", 400_000);
/// Ventre d'une bête aux pattes écartées, au-dessus du sol, en millièmes de la profondeur du tronc.
/// Jugement.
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

/// Les pattes, de la hanche au bout du pied : les chaînes d'os qui ne portent pas de voile.
fn chains<'a>(
    recipe: &'a Recipe,
    all: &'a [PlacedSegment],
) -> impl Iterator<Item = Vec<usize>> + 'a {
    let is_limb = |i: &usize| all[*i].kind == SegmentKind::Limb;
    let ends = (0..all.len()).filter(is_limb).filter(move |i| {
        let mut children = all.iter().filter(|b| b.parent == Some(*i));
        !children.any(|b| b.kind == SegmentKind::Limb)
    });
    let chains = ends.map(move |end| {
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
    chains.filter(move |c| c.len() >= 4 && c.iter().all(bare))
}

/// La patte arrière : la chaîne la plus en arrière.
fn hind(recipe: &Recipe, all: &[PlacedSegment]) -> Option<Vec<usize>> {
    chains(recipe, all).min_by_key(|c| (all[c[0]].start[2], c[0]))
}

/// Humérus et avant-bras : la chaîne d'os la plus en avant, bras et voiles exclus.
fn fore(recipe: &Recipe, all: &[PlacedSegment]) -> Option<[usize; 2]> {
    let chain = chains(recipe, all).max_by_key(|c| (all[c[0]].start[2], c[0]))?;
    Some([chain[1], chain[2]])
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
    if frame.breed.legs.len() == 2 {
        let [humerus, radius] = fore(&made.recipe, all).ok_or(Fault::Shape)?;
        let own_pm = i64::from(all[radius].length) * 1_000 / i64::from(all[humerus].length.max(1));
        let read_pm = i64::from(read.fore[1]) * 1_000 / i64::from(read.fore[0].max(1));
        within(own_pm * 1_000 / read_pm.max(1), Fault::Forearm)?;
        if !(FOREARM_PM.0..=FOREARM_PM.1).contains(&own_pm) {
            return Err(Fault::Forearm);
        }
    }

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
        let most = if mass_g > 1_000_000 && frame.breed.name != LOFTY {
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
    let most_g = if frame.breed.name == BALANCED.0 {
        BALANCED.1
    } else {
        MOST_BIPED_G
    };
    let two = frame.breed.legs.len() == 1;
    unless(two && mass_g > most_g, Fault::Biped)?;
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
    use super::super::breeds::named;
    use super::*;
    use creature_core::{Body, Capabilities, Direction, Segment, Tissue};

    #[test]
    fn the_expected_span_follows_the_law() {
        for (kg, wanted) in [(1u64, 1_120i64), (4, 1_819), (9, 2_416), (20, 3_195)] {
            let own = expected_span(kg * 1_000) as i64;
            assert!((own - wanted).abs() < 20, "{kg} kg: {own} mm for {wanted}");
        }
    }

    /// Un corps écrit à la main, aux proportions de son bâti, puis ce qu'on y fausse, en millièmes.
    #[derive(Clone, Copy, Debug)]
    struct Beast {
        breed: &'static str,
        grams: u64,
        /// Longueur de la patte sur la racine cubique de la masse ; elle donne sa taille au corps.
        reach: f64,
        leg: i32,
        trunk: i32,
        thigh: i32,
        forearm: i32,
        neck: i32,
        head: i32,
        bone: u8,
        /// Envergure en mm et surface en mm², comptées à part.
        wings: Option<(u64, u64)>,
        sprawled: bool,
        upright: bool,
        headless: bool,
    }

    const fn beast(breed: &'static str, grams: u64) -> Beast {
        Beast {
            breed,
            grams,
            reach: 12.0,
            leg: 1_000,
            trunk: 1_000,
            thigh: 1_000,
            forearm: 1_000,
            neck: 1_000,
            head: 1_000,
            bone: 200,
            wings: None,
            sprawled: false,
            upright: true,
            headless: false,
        }
    }

    impl Beast {
        fn fault(&self) -> Option<Fault> {
            let frame = Frame::of(named(self.breed).unwrap());
            let read = frame.as_read();
            let whole: i32 = read.hind.iter().sum();
            // Le plus fort rayon du tronc, en mm.
            let girth = self.reach * 10.0 * (self.grams as f64 / 1_000.0).cbrt() * 1_000.0
                / f64::from(whole);
            let mm = |v: i32, by: i32| {
                (f64::from(v) * girth / 1_000.0 * f64::from(by) / 1_000.0).round() as u16
            };
            let mut all: Vec<Segment> = Vec::new();
            let mut add = |parent, kind, attach, way, length: u16, radius: u16| {
                let mut tissue = Tissue::default_for(kind);
                tissue.bone = self.bone;
                all.push(Segment {
                    parent,
                    kind,
                    mirrored: false,
                    attach,
                    direction: Direction::from_vector(way).unwrap(),
                    length: length.max(20),
                    radius_start: radius.max(3),
                    radius_end: radius.max(3),
                    tissue,
                });
                Some(all.len() as u8 - 1)
            };
            let ahead = [0, 0, 1];
            let mut tip = None;
            for k in 0..read.bones.0 + read.bones.1 {
                let trunk = k < read.bones.0;
                let (long, by, count, wide) = if trunk {
                    (read.trunk, self.trunk, read.bones.0, 1_000)
                } else {
                    (read.neck, self.neck, read.bones.1, 300)
                };
                let attach = if k == 0 { 0 } else { 255 };
                let long = mm(long / count as i32, by);
                tip = add(tip, SegmentKind::Axis, attach, ahead, long, mm(wide, 1_000));
            }
            if !self.headless {
                add(
                    tip,
                    SegmentKind::Axis,
                    255,
                    ahead,
                    mm(900, 1_000),
                    mm(300, self.head),
                );
            }
            let way = if self.sprawled {
                [12, -1, 0]
            } else {
                [0, -1, 0]
            };
            for at in 0..frame.breed.legs.len() {
                let on = if at == 0 { 0 } else { read.bones.0 as u8 - 1 };
                let mut top = add(
                    Some(on),
                    SegmentKind::Limb,
                    if at == 0 { 0 } else { 255 },
                    way,
                    20,
                    mm(200, 1_000),
                );
                let mut bones = read.hind;
                if at == 1 {
                    [bones[0], bones[1]] = [read.fore[0], read.fore[1] * self.forearm / 1_000];
                }
                for (k, long) in bones.into_iter().enumerate() {
                    let wide = if k == 0 {
                        mm(read.thigh, self.thigh)
                    } else {
                        mm(80, 1_000)
                    };
                    top = add(top, SegmentKind::Limb, 255, way, mm(long, self.leg), wide);
                }
            }
            for s in &mut all {
                let on_axis = |p: u8| usize::from(p) < read.bones.0;
                s.mirrored = s.kind == SegmentKind::Limb && s.parent.is_some_and(on_axis);
            }
            let recipe = Recipe::new(all).unwrap();
            let mut body = Body::of(&recipe);
            body.mass_g = self.grams;
            if let Some((span, area)) = self.wings {
                (body.wing_span_mm, body.wing_area_mm2) = (span, area);
            }
            let able = Capabilities::from_body(&body);
            let made = Measured { recipe, body, able };
            let told = Told {
                quirk: Quirk::Plain,
                front: Front::Snout,
                upright: self.upright,
                winged: self.wings.is_some(),
                swims: false,
            };
            fault(&frame, &made, &told)
        }
    }

    /// Un corps fautif par borne, et son voisin sans faute : aucune borne ne se tait, aucune ne refuse un corps
    /// ordinaire.
    #[test]
    fn every_bound_refuses_its_own_fault() {
        let hound = beast("hound", 30_000);
        let badger = Beast {
            reach: 9.0,
            ..beast("badger", 12_000)
        };
        let monitor = Beast {
            upright: false,
            sprawled: true,
            ..beast("monitor", 40_000)
        };
        let soarer = Beast {
            wings: Some((1_967, 553_000)),
            ..beast("soarer", 5_000)
        };
        let ratite = beast("ratite", 90_000);
        for (told, sound) in [
            ("hound", hound),
            ("badger", badger),
            ("monitor", monitor),
            ("soarer", soarer),
            ("ratite", ratite),
            (
                "a digger's short leg",
                Beast {
                    reach: 7.5,
                    ..badger
                },
            ),
            (
                "a heavy hound",
                Beast {
                    grams: 990_000,
                    reach: 14.0,
                    ..hound
                },
            ),
            (
                "a giraffe",
                Beast {
                    reach: 15.6,
                    ..beast("sloper", 1_100_000)
                },
            ),
            (
                "a low armadillo",
                Beast {
                    reach: 5.5,
                    ..beast("tatou", 6_000)
                },
            ),
            (
                "a tortoise",
                Beast {
                    reach: 3.0,
                    ..beast("tortoise", 60_000)
                },
            ),
            ("a balanced biped", beast("strider", 400_000)),
        ] {
            assert_eq!(sound.fault(), None, "{told}");
        }
        for (bad, fault) in [
            (
                Beast {
                    headless: true,
                    ..hound
                },
                Fault::Shape,
            ),
            (
                Beast {
                    leg: 1_400,
                    ..hound
                },
                Fault::Leg,
            ),
            (Beast { leg: 700, ..hound }, Fault::Leg),
            (
                Beast {
                    trunk: 1_400,
                    ..hound
                },
                Fault::Trunk,
            ),
            (
                Beast {
                    trunk: 700,
                    ..hound
                },
                Fault::Trunk,
            ),
            (
                Beast {
                    thigh: 1_400,
                    ..hound
                },
                Fault::Thigh,
            ),
            (
                Beast {
                    thigh: 700,
                    ..hound
                },
                Fault::Thigh,
            ),
            (
                Beast {
                    leg: 850,
                    trunk: 1_250,
                    ..hound
                },
                Fault::LegOnTrunk,
            ),
            (
                Beast {
                    forearm: 1_400,
                    ..hound
                },
                Fault::Forearm,
            ),
            (
                Beast {
                    forearm: 700,
                    ..badger
                },
                Fault::Forearm,
            ),
            // Près de son bâti, mais plus long que chez aucun animal lu.
            (
                Beast {
                    forearm: 1_280,
                    ..beast("courser", 30_000)
                },
                Fault::Forearm,
            ),
            (
                Beast {
                    reach: 7.5,
                    ..hound
                },
                Fault::Reach,
            ),
            (
                Beast {
                    reach: 23.0,
                    ..hound
                },
                Fault::Reach,
            ),
            (
                Beast {
                    reach: 6.5,
                    ..badger
                },
                Fault::Reach,
            ),
            (
                Beast {
                    grams: 1_010_000,
                    reach: 14.0,
                    ..hound
                },
                Fault::Reach,
            ),
            (
                Beast {
                    reach: 4.5,
                    ..beast("tatou", 6_000)
                },
                Fault::Reach,
            ),
            (Beast { bone: 15, ..hound }, Fault::Bone),
            (
                Beast {
                    neck: 5_000,
                    ..hound
                },
                Fault::Neck,
            ),
            (
                Beast {
                    neck: 1_600,
                    head: 5_000,
                    ..hound
                },
                Fault::Head,
            ),
            (
                Beast {
                    wings: Some((3_000, 1_200_000)),
                    ..soarer
                },
                Fault::Span,
            ),
            (
                Beast {
                    wings: Some((1_280, 234_000)),
                    ..soarer
                },
                Fault::Span,
            ),
            (
                Beast {
                    grams: 15_000,
                    wings: Some((2_890, 590_000)),
                    ..soarer
                },
                Fault::WingLoad,
            ),
            (
                Beast {
                    grams: 2_000,
                    wings: Some((1_427, 127_000)),
                    ..soarer
                },
                Fault::Aspect,
            ),
            (
                Beast {
                    grams: 2_000,
                    wings: Some((1_427, 750_000)),
                    ..soarer
                },
                Fault::Aspect,
            ),
            (
                Beast {
                    grams: 21_000,
                    wings: Some((3_250, 1_500_000)),
                    ..soarer
                },
                Fault::Flyer,
            ),
            (
                Beast {
                    grams: 81_000,
                    ..badger
                },
                Fault::Digger,
            ),
            (
                Beast {
                    grams: 101_000,
                    ..monitor
                },
                Fault::Sprawl,
            ),
            (
                Beast {
                    sprawled: false,
                    leg: 1_300,
                    ..monitor
                },
                Fault::Sprawl,
            ),
            (
                Beast {
                    grams: 161_000,
                    ..ratite
                },
                Fault::Biped,
            ),
            (beast("strider", 401_000), Fault::Biped),
        ] {
            assert_eq!(bad.fault(), Some(fault), "{bad:?}");
        }
    }
}
