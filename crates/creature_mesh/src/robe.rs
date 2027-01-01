//! La robe et l'œil d'une espèce (spec 045, règles 24 et 25) : quelles teintes, quel motif, où.
//!
//! Un poil ne porte que ce qu'un poil sait porter : du noir au blanc, par le brun, le roux, le fauve et
//! le gris. Une peau à écailles, à mucus ou nue a plus de choix, en teintes sourdes. Une couleur vive ne
//! se pose qu'à la gorge, chez quelques-unes. Le motif est de la teinte du fond, plus sombre ou plus
//! clair ; ce qu'on en lit de loin vient de la niche et du pays ([`crate::looks`]), ses formes sont dans
//! [`crate::markings`].
//!
//! [`dress`] remplit les champs de la fiche ([`crate::sheet`]). [`Robe::of`] en déduit le reste (motif,
//! dos, gorge, œil) : rien de plus à garder, une espèce relue a la même robe.
//!
//! Tout en entiers : même graine, même robe. Toutes les constantes sont à régler.
//! Réel : `docs/references/robes-et-raccords.md`, `yeux.md`.

use crate::fauna::{cube_scale, pick, rgb, Hide, Motif, Stature, Tail};
use crate::habitat::Habitat;
use crate::looks::{is_cold, is_wooded, may_be_belted, ranked, Far, Lands, Look, Tier, BELTED};
use crate::markings::{Marks, Plan};
use crate::species::{is_grassy, is_hidden, lightness, Cover, Grain, Species, LIGHTEST};
use creature_core::SplitMix64;

/// Bornes de teinte (degrés), de saturation et de valeur (%).
type Tone = ((i32, i32), (i32, i32), (i32, i32));

// Sombres : clarté de 30 à 64 sur 255 ([`Tier`]).
const BLACK: Tone = ((20, 32), (18, 30), (15, 21));
const SOOT: Tone = ((24, 40), (6, 12), (15, 24));
const UMBER: Tone = ((20, 28), (32, 42), (22, 30));
const BAY: Tone = ((19, 25), (42, 50), (24, 32));
// Moyens : de 86 à 108. Un roux de cerf ou de renard d'hiver est un brun chaud, pas un orange.
const RUFOUS: Tone = ((21, 27), (32, 39), (41, 48));
const FAWN: Tone = ((29, 35), (30, 38), (42, 49));
const TAUPE: Tone = ((24, 34), (18, 28), (39, 46));
const ASH: Tone = ((28, 44), (4, 8), (35, 42));
// Clairs : à partir de 130.
const SAND: Tone = ((34, 40), (27, 37), (57, 65));
// Au soleil, un clair moins saturé que celui-ci se lit crème : S03, vue le 01/01.
const DUN: Tone = ((29, 37), (26, 33), (57, 61));
const SILVER: Tone = ((36, 46), (5, 10), (56, 60));
const CREAM: Tone = ((37, 44), (17, 25), (65, 71));
const WHITE: Tone = ((40, 46), (6, 10), (71, 76));

/// Les poils et les plumes d'un milieu à cette clarté ; une teinte plus fréquente y revient. Blanc et crème
/// sur la neige seule ([`is_cold`]), sable au sec, roux et bruns sous les arbres.
fn pelts(habitat: Habitat, tier: Tier) -> &'static [Tone] {
    use Habitat::*;
    match (tier, habitat) {
        (Tier::Dark, Ice | Tundra | Littoral) => &[SOOT, UMBER, BLACK],
        (Tier::Dark, Rainforest | Volcanic) => &[BLACK, UMBER, BAY, SOOT],
        (Tier::Dark, _) => &[UMBER, BAY, UMBER, BLACK],
        (Tier::Mid, Ice) => &[ASH, ASH, TAUPE],
        (Tier::Mid, Tundra | Littoral) => &[ASH, TAUPE, FAWN],
        (Tier::Mid, Volcanic) => &[ASH, TAUPE],
        (Tier::Mid, Desert) => &[FAWN, FAWN, TAUPE],
        (Tier::Mid, Taiga) => &[RUFOUS, TAUPE, ASH],
        (Tier::Mid, Maquis) => &[TAUPE, FAWN, ASH, RUFOUS],
        (Tier::Mid, _) => &[RUFOUS, FAWN, TAUPE],
        (Tier::Light, Ice) => &[WHITE, WHITE, SILVER, CREAM],
        (Tier::Light, Tundra) => &[SILVER, SILVER, CREAM, WHITE, DUN],
        (Tier::Light, Taiga | Littoral) => &[DUN],
        (Tier::Light, Desert) => &[SAND, SAND, DUN],
        (Tier::Light, _) => &[SAND, DUN],
    }
}

/// Ce que tous ses milieux portent ; s'ils se contredisent, un brun gris qui va partout.
fn common_pelts(lands: Lands, tier: Tier) -> Vec<Tone> {
    let mut each = lands.iter().map(|habitat| pelts(habitat, tier));
    let mut kept = each.next().unwrap_or_default().to_vec();
    each.for_each(|own| kept.retain(|tone| own.contains(tone)));
    if kept.is_empty() {
        kept.push(match tier {
            Tier::Dark => UMBER,
            Tier::Mid => TAUPE,
            Tier::Light => DUN,
        });
    }
    kept
}

/// Ce que la peau sait porter comme couleur.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Matter {
    /// Poil ou plume.
    Pelt,
    /// Cuir nu.
    Bare,
    /// Écailles, mucus, verrues.
    Skin,
    /// Carapace, cuticule.
    Shell,
}

impl Matter {
    fn of(cover: Cover) -> Self {
        match cover {
            Cover::Down => Self::Pelt,
            Cover::Leather => Self::Bare,
            Cover::Scales | Cover::Slick | Cover::Warts => Self::Skin,
            Cover::Plates => Self::Shell,
        }
    }

    /// Avant que le milieu n'ait choisi : `None` si ce bâti peut porter plusieurs matières. Sa robe ne se
    /// connaît alors qu'une fois le corps bâti.
    pub(crate) fn of_kin(covers: &[Cover]) -> Option<Self> {
        let first = Self::of(*covers.first()?);
        covers
            .iter()
            .all(|cover| Self::of(*cover) == first)
            .then_some(first)
    }
}

/// Vert et bleu d'une peau : une nuance, pas une peinture ; et un brun sans orange. Le poil n'en a pas du tout.
fn muted(hue: i32) -> i32 {
    match hue {
        50..=115 => 26,
        116..=340 => 17,
        _ => 24,
    }
}

/// Un pays où presque rien n'est vert.
fn is_dry(habitat: Habitat) -> bool {
    use Habitat::*;
    matches!(habitat, Desert | Savanna | Maquis | Volcanic)
}

fn within(rng: &mut SplitMix64, (low, high): (i32, i32)) -> i32 {
    rng.range(low, high)
}

/// Teinte, saturation et valeur d'un fond.
fn tone(
    matter: Matter,
    (habitat, lands): (Habitat, Lands),
    tier: Tier,
    rng: &mut SplitMix64,
) -> (i32, i32, i32) {
    let of = match matter {
        Matter::Pelt | Matter::Bare => pick(rng, &common_pelts(lands, tier)),
        Matter::Skin | Matter::Shell => {
            // Du vert sous la forêt et dans l'eau ; du sable, de l'ocre, du brun ou du gris en pays sec.
            let grounds = habitat.milieu().grounds.iter().copied();
            let dry = lands.iter().any(is_dry);
            let mut own: Vec<_> = grounds
                .filter(|(hue, _, _)| !dry || !(55..195).contains(&hue.0))
                .collect();
            if own.is_empty() {
                own.push(TAUPE);
            }
            pick(rng, &own)
        }
    };
    let found = (within(rng, of.0), within(rng, of.1), within(rng, of.2));
    let (low, high) = tier.bounds();
    let (hue, rich, light) = match matter {
        Matter::Pelt => (found.0, found.1, lightness(rgb(found.0, found.1, found.2))),
        // Le cuir nu est un gris brun : le poil d'à côté, délavé.
        Matter::Bare => (
            found.0,
            found.1 * 45 / 100,
            within(rng, (low, high.min(150))),
        ),
        // Une peau garde sa teinte ; sa case dit sa clarté.
        Matter::Skin | Matter::Shell => {
            let light = within(rng, (low, high.min(170)));
            // Un brun rouge éclairci est rose : claire, une peau est de sable.
            let rosy = tier == Tier::Light && !(28..330).contains(&found.0);
            let hue = if rosy { 30 } else { found.0 };
            (hue, found.1.min(muted(hue)), light)
        }
    };
    let mut value = value_at(hue, rich, light.clamp(low, high));
    // Une valeur entière tombe parfois juste à côté.
    let at = |value: i32| lightness(rgb(hue, rich, value));
    value += i32::from(at(value) < low) - i32::from(at(value) > high);
    (hue, rich, value)
}

/// La valeur qui donne cette clarté (sur 255) à cette teinte.
fn value_at(hue: i32, saturation: i32, light: i32) -> i32 {
    let far = |value: &i32| (lightness(rgb(hue, saturation, *value)) - light).abs();
    (3..=96).min_by_key(far).unwrap_or(50)
}

/// Le fond de la robe, dû à la graine, à la matière, au milieu, au niveau et à sa case : le tirage écarte
/// une robe déjà prise avant de bâtir le corps. Une petite proie a le droit de se fondre dans l'herbe ; une
/// égale ou une plus forte s'y voit.
pub(crate) fn ground(
    matter: Matter,
    home: (Habitat, Lands),
    level: i32,
    seed: u64,
    look: Look,
) -> (i32, i32, i32) {
    let mut rng = SplitMix64::new(seed ^ 0xD7E5_5000);
    let lost = |(h, s, v): (i32, i32, i32)| level >= 0 && is_grassy(rgb(h, s, v));
    let mut found = tone(matter, home, look.tier(), &mut rng);
    for _ in 0..12 {
        if !lost(found) {
            break;
        }
        found = tone(matter, home, look.tier(), &mut rng);
    }
    // Une palette toute verte : la même teinte à la même clarté, grisée jusqu'à sortir de l'herbe.
    let light = lightness(rgb(found.0, found.1, found.2));
    while lost(found) && found.1 > 0 {
        found.1 -= 1;
        found.2 = value_at(found.0, found.1, light);
    }
    found
}

/// Clarté la plus forte d'une marque ou d'un ventre hors du froid : la raie d'une mouffette, jamais un blanc pur.
const FAIR: i32 = 190;

/// Une couleur de cette teinte, de cette saturation et de cette clarté (sur 255), sous `most`.
fn shade(hue: i32, saturation: i32, light: i32, most: i32) -> [u8; 3] {
    let own = |value: i32| lightness(rgb(hue, saturation, value));
    let allowed = (3..=96).filter(|value| own(*value) <= most);
    let near = |value: &i32| (own(*value) - light).abs();
    rgb(hue, saturation, allowed.min_by_key(near).unwrap_or(50))
}

impl Species {
    /// La même bête dans la robe de cette case, à la gamme de tous ses milieux : pour les espèces d'un même pays
    /// ([`crate::looks::deal`]).
    pub fn wear(&mut self, look: Look, lands: Lands) {
        dress(self, self.hide.motif, look, lands);
    }

    /// La case de sa robe.
    pub fn look(&self) -> Look {
        Look::from_code(self.hide.seed)
    }

    /// Son motif, tel qu'il se lit à cinquante mètres.
    pub fn far(&self) -> Far {
        marks(self).plan.far()
    }
}

/// Remplit la robe et la matière de la fiche. `motif` : la famille de la graine, que l'aperçu et les
/// cuticules lisent encore. La graine de la robe porte sa case : la fiche n'a rien de plus à garder.
pub(crate) fn dress(s: &mut Species, motif: Motif, look: Look, lands: Lands) {
    let rng = &mut SplitMix64::new(s.seed ^ 0x6472_6573_7300);
    let matter = Matter::of(s.cover);
    let milieu = s.climate.habitat.milieu();
    let (hue, saturation, value) =
        ground(matter, (s.climate.habitat, lands), s.level, s.seed, look);
    let most = if lands.is_cold() { LIGHTEST } else { FAIR };
    let base = rgb(hue, saturation, value);
    let light = lightness(base);

    let [feed, kill, axis] = motif.ranges();
    let relief = match s.cover {
        Cover::Slick => (80, 200),
        Cover::Down => (150, 350),
        Cover::Leather => (350, 600),
        Cover::Scales => (500, 750),
        Cover::Warts | Cover::Plates => (700, 950),
    };
    let density = match (s.cover, s.climate.fur) {
        (Cover::Down, 0 | 1) => (80, 300),
        (Cover::Down, 2) => (500, 720),
        (Cover::Down, _) => (800, 1_000),
        _ => (0, 1_000),
    };
    let mut part = |bounds| within(rng, bounds) as u32;
    s.hide = Hide {
        base,
        accent: base,
        motif,
        feed_ppm: part(feed),
        kill_ppm: part(kill),
        axis_pm: part(axis),
        // Avec sa case, encore sous `i32::MAX` : la fiche ne garde pas plus.
        seed: part((1, i32::MAX - Look::COUNT as i32)),
        relief_pm: part(relief),
        down: s.cover == Cover::Down,
    };
    s.hide.seed = s.hide.seed / Look::COUNT * Look::COUNT + look.code();
    s.grain = Grain {
        grain_pm: part((0, 1_000)),
        depth_pm: part((0, 1_000)),
        gloss_pm: part((0, 1_000)),
        density_pm: part(density),
    };

    // La marque : la teinte du fond, un cran plus sombre ; plus claire si le motif est de ceux qui
    // éclairent, ou si le fond est déjà sombre, comme chez le bongo.
    let marks = marks(s);
    let mut mark = || {
        let turn = hue + within(rng, (-4, 4));
        // Ni rose, ni vert olive : la marque d'un poil reste dans sa gamme.
        let turn = match matter {
            Matter::Pelt | Matter::Bare => turn.clamp(16, 44),
            _ => turn.rem_euclid(360),
        };
        let rich = saturation + within(rng, (-6, 4));
        let far = match matter {
            Matter::Pelt if is_loud(marks) => within(rng, (80, 110)),
            Matter::Pelt => within(rng, (62, 95)),
            Matter::Bare => within(rng, (48, 64)),
            _ => within(rng, milieu.contrast).max(45),
        };
        if is_pale(marks, look.tier()) {
            // Un poil blanchit en perdant sa couleur, et tire vers la crème : un brun roux éclairci est rose.
            let turn = creamy(matter, turn);
            shade(turn, (rich / 2).max(4), (light + far).min(most), most)
        } else {
            shade(turn, rich.max(5), (light - far).max(16), most)
        }
    };
    let mut accent = mark();
    for _ in 0..16 {
        if s.level < 0 || !is_hidden(base, accent) {
            break;
        }
        accent = mark();
    }
    // Un fond vert que tout motif sombre rend à l'ombre de l'herbe : la marque s'éclaircit.
    let mut lit = light + 24;
    while s.level >= 0 && lit < most && is_hidden(base, accent) {
        lit += 6;
        accent = shade(creamy(matter, hue), saturation / 2, lit, most);
    }
    s.hide.accent = accent;

    // Le dessous, plus clair que le dos, sauf sous une carapace : presque blanc chez les bêtes d'eau.
    let lighter = match matter {
        Matter::Pelt if look.tier() == Tier::Dark => 24,
        Matter::Pelt => 48,
        Matter::Bare => 18,
        Matter::Skin => 34,
        Matter::Shell => 14,
    };
    let lit = (light + lighter.max(milieu.belly)).min(most);
    s.belly = shade(creamy(matter, hue), saturation / 2, lit, most);
}

/// Une chasseuse : la part de chair de son régime, comme au tirage de sa tête.
fn hunts(s: &Species) -> bool {
    s.traits.flesh >= 24
}

/// Une bête à plumes : elle porte le duvet sans être de celles qui ont du poil.
fn is_feathered(s: &Species) -> bool {
    let bird = matches!(s.stature, Stature::Winged | Stature::Wader | Stature::Biped);
    s.cover == Cover::Down && bird
}

/// Un signe franc sur une robe unie : masque, face claire, queue annelée ou croupion clair.
fn has_sign(marks: Marks) -> bool {
    marks.plan == Plan::Plain && (marks.mask || marks.rump || marks.rings || marks.face)
}

/// Une marque d'une seule masse : la plus franche.
fn is_loud(marks: Marks) -> bool {
    marks.plan.is_bold() || has_sign(marks)
}

/// La teinte d'une peau éclaircie : un brun tire vers le sable, jamais vers le rose. Une écaille verte ou
/// bleue garde la sienne.
fn creamy(matter: Matter, hue: i32) -> i32 {
    match matter {
        Matter::Pelt | Matter::Bare => hue.max(33),
        _ if (0..33).contains(&hue) || hue >= 340 => 33,
        _ => hue,
    }
}

/// La marque est plus claire que le fond : toujours sur un fond sombre, jamais sur un fond clair.
fn is_pale(marks: Marks, tier: Tier) -> bool {
    match tier {
        Tier::Dark => true,
        Tier::Mid => marks.plan.is_pale() || marks.rump,
        Tier::Light => false,
    }
}

/// Parts des motifs d'une même case.
type Shares = &'static [(Plan, i32)];

/// Ce qu'une peau porte dans sa case de loin, selon sa niche. Le poil sait tout porter ; une peau à
/// écailles, des bandes, un réticulé ou un dos sombre, jamais un semis de pastilles ; un cuir nu, une seule
/// masse.
fn shares(s: &Species, matter: Matter, look: Look) -> Shares {
    let habitat = s.climate.habitat;
    let (wooded, hunts, feathered) = (is_wooded(habitat), hunts(s), is_feathered(s));
    let kilos = s.mass_g / 1_000;
    // Sur une petite bête, rayures et taches fondent à cinquante mètres : une seule masse, le plus souvent.
    let small = kilos < 9;
    // Le faon, l'axis, le paca ; la pintade et le butor.
    let fawn = !hunts && wooded || feathered;
    let heavy = matches!(
        s.stature,
        Stature::Massive | Stature::Hump | Stature::Digger
    );
    match (look.far(), matter) {
        (Far::Plain, _) => &[(Plan::Plain, 1)],
        // Le filet suit les joints d'assez près ; de grandes plaques se battaient avec les écussons.
        (Far::Dotted, _) if s.breed == "tortoise" => &[(Plan::Net, 1)],
        // Le tapir de Malaisie, et lui seul : `deal` n'en laisse qu'un par monde.
        (Far::Banded, Matter::Pelt | Matter::Bare)
            if heavy && look == BELTED && may_be_belted(&s.traits, habitat) =>
        {
            &[(Plan::Belt, 1)]
        }
        (Far::Banded, Matter::Skin | Matter::Shell) => &[(Plan::Stripes, 1)],
        // Sur un fond sombre la marque est claire : des plaques en couvriraient les deux tiers du corps.
        (Far::Dotted, Matter::Skin | Matter::Bare | Matter::Shell) if look.tier() == Tier::Dark => {
            &[(Plan::Net, 1)]
        }
        (Far::Dotted, Matter::Skin | Matter::Bare | Matter::Shell) => &[(Plan::Patches, 1)],
        (Far::Mantled, Matter::Skin | Matter::Bare | Matter::Shell) => &[(Plan::Saddle, 1)],
        (Far::Banded, Matter::Bare) => &[(Plan::Stripes, 60), (Plan::Side, 40)],
        // La bande de flanc suit un tronc couché : jamais sur une bête dressée.
        (Far::Banded, _) if matches!(s.stature, Stature::Biped | Stature::Hopper) => {
            &[(Plan::Stripes, 1)]
        }
        // Un oiseau est barré : l'aile hacherait une bande de flanc.
        (Far::Banded, _) if feathered => &[(Plan::Lines, 50), (Plan::Stripes, 50)],
        // Davantage de rayures, et elles passeraient le sixième de toutes les bêtes (`no_motif_is_the_signature_of_the_draw`).
        (Far::Banded, _) if small => &[(Plan::Stripes, 50), (Plan::Side, 50)],
        (Far::Banded, _) if hunts => &[(Plan::Stripes, 50), (Plan::Side, 50)],
        (Far::Banded, _) if wooded => &[(Plan::Lines, 50), (Plan::Stripes, 35), (Plan::Side, 15)],
        (Far::Banded, _) => &[(Plan::Stripes, 40), (Plan::Lines, 32), (Plan::Side, 28)],
        (Far::Dotted, _) => match look.tier() {
            Tier::Light if small => &[(Plan::Patches, 60), (Plan::Spots, 40)],
            Tier::Light if hunts && kilos >= 25 => &[(Plan::Rosettes, 65), (Plan::Spots, 35)],
            Tier::Light if !wooded && !hunts && kilos >= 60 => &[(Plan::Patches, 1)],
            Tier::Light => &[(Plan::Spots, 1)],
            // Le chat marsupial, sombre à taches claires.
            Tier::Dark if fawn && small => &[(Plan::Flecks, 50), (Plan::Spots, 50)],
            Tier::Dark if fawn => &[(Plan::Flecks, 80), (Plan::Spots, 20)],
            Tier::Dark => &[(Plan::Spots, 1)],
            _ if fawn && small => &[(Plan::Flecks, 50), (Plan::Patches, 50)],
            _ if fawn => &[(Plan::Flecks, 80), (Plan::Patches, 20)],
            // Une rosace demande de la place : petite, elle se referme en tache.
            _ if hunts && kilos >= 25 => &[(Plan::Rosettes, 65), (Plan::Spots, 35)],
            _ if hunts => &[(Plan::Spots, 1)],
            _ if kilos >= 60 => &[(Plan::Patches, 1)],
            _ => &[(Plan::Spots, 60), (Plan::Patches, 40)],
        },
        (Far::Mantled, _) => match look.tier() {
            Tier::Dark => &[(Plan::Cape, 1)],
            Tier::Mid if s.traits.flesh >= 17 => &[(Plan::Saddle, 60), (Plan::Cape, 40)],
            _ => &[(Plan::Saddle, 1)],
        },
    }
}

/// Le motif d'une case, par [`ranked`] : chaque motif a son nombre, le même quelle que soit la clarté.
fn drawn(shares: Shares, seed: u64) -> Plan {
    let mut weights = [0; 13];
    for (plan, share) in shares {
        weights[*plan as usize] = *share as u32;
    }
    Marks::from_code(ranked(seed, 0x504C_414E, &weights)[0] as u32).plan
}

/// La graine de la robe sans sa case : changer de clarté ne retire ni le motif, ni l'œil, ni la gorge.
fn own_seed(s: &Species) -> u64 {
    u64::from(s.hide.seed / Look::COUNT)
}

/// Une robe unie sur deux porte un signe franc.
const SIGNED_PC: i32 = 50;

/// Le motif d'une espèce, dû à sa fiche seule.
fn marks(s: &Species) -> Marks {
    let matter = Matter::of(s.cover);
    let look = s.look();
    let mut rng = SplitMix64::new(own_seed(s) ^ 0x4D61_726B_0000);
    let plan = drawn(shares(s, matter, look), own_seed(s));
    // Un élément mesure quinze centimètres si le corps le permet, soit près de trois pixels à cinquante
    // mètres : une petite bête en porte peu, une grosse davantage, sans jamais devenir un semis. Le tronc : un peu plus de
    // deux fois le côté d'un cube d'eau de la même masse.
    let trunk_mm = (cube_scale(s.mass_g.max(1), 1) / 100 * 21 / 10) as i32;
    let (least_mm, few, many) = match plan {
        // Moins de cinq, une rayure claire se lit comme une ceinture.
        Plan::Stripes | Plan::Lines => (148, 5, 10),
        Plan::Spots => (148, 4, 11),
        // Serrées sur leur rangée : de loin, c'est la rangée qu'on lit.
        Plan::Flecks => (95, 11, 16),
        Plan::Rosettes => (155, 4, 10),
        Plan::Patches | Plan::Net => (190, 2, 7),
        _ => (120, 4, 8),
    };
    let across = (trunk_mm / least_mm).clamp(few, many);
    let scale_pm = (1_000 / across * rng.range(88, 112) / 100) as u32;
    let mut made = Marks {
        plan,
        scale_pm,
        ..Marks::default()
    };
    if matter != Matter::Pelt {
        made.rings = matter == Matter::Skin && plan == Plan::Stripes;
        return made;
    }
    let mut also = |percent: i32| rng.chance(percent);
    let (signed, turn, socks, line) = (
        also(SIGNED_PC),
        also(50),
        also(if is_cold(s.climate.habitat) { 70 } else { 40 }),
        also(24),
    );
    match plan {
        Plan::Plain if is_vivid(s) => {}
        Plan::Plain if signed => sign(s, look.tier(), turn, &mut made),
        Plan::Plain => (made.socks, made.line) = (socks, line),
        Plan::Stripes | Plan::Lines | Plan::Spots | Plan::Rosettes => made.rings = true,
        Plan::Saddle | Plan::Side => made.socks = socks,
        _ => {}
    }
    made
}

/// Bec, face nue ou gorge d'une couleur franche : une bête unie sur deux, à plumes ou à peau nue. C'est
/// alors son seul signe.
fn is_vivid(s: &Species) -> bool {
    let bare = is_feathered(s) || Matter::of(s.cover) == Matter::Skin;
    let mut rng = SplitMix64::new(own_seed(s) ^ 0x5649_5644_0000);
    bare && s.look().far() == Far::Plain && rng.chance(50)
}

/// Un seul signe par bête : croupion clair de l'herbivore qui fuit, masque du fouisseur et de l'omnivore,
/// queue annelée du chasseur. `turn` : le second choix de la niche.
fn sign(s: &Species, tier: Tier, turn: bool, made: &mut Marks) {
    let masked = s.stature == Stature::Digger || (17..40).contains(&s.traits.flesh);
    let tailed = s.tail == Tail::Long && !is_feathered(s);
    // Un croupion clair ne se lit pas sur une robe claire.
    let rumped = tier != Tier::Light && !hunts(s);
    if tailed && (hunts(s) != turn) && !masked {
        made.rings = true;
    } else if rumped && !(masked && turn) {
        made.rump = true;
    } else if tier == Tier::Dark {
        made.face = true;
    } else {
        made.mask = true;
    }
}

/// Ce que la fiche ne dit pas de la robe, et qu'elle suffit à retrouver.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Robe {
    pub marks: Marks,
    /// De combien le dos est plus sombre que le flanc, en millièmes.
    pub back_pm: u32,
    /// La seule couleur franche d'une bête unie : le bec et la face nue d'un oiseau, la gorge d'une peau
    /// nue ou à écailles. Jamais sur du poil.
    pub throat: Option<[u8; 3]>,
    pub eye: Gaze,
}

/// L'œil : iris brun, ambre, jaune ou noir, jamais vert, bleu ni rose.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Gaze {
    pub iris: [u8; 3],
    /// Demi-largeur et demi-hauteur de la pupille au jour, en millièmes du rayon de l'œil.
    pub pupil_pm: [u32; 2],
    /// Rayon de l'iris, de même : assez grand pour qu'aucun blanc ne se voie.
    pub iris_pm: u32,
}

impl Robe {
    pub fn of(s: &Species) -> Self {
        let mut rng = SplitMix64::new(own_seed(s) ^ 0x526F_6265_0000);
        let matter = Matter::of(s.cover);
        // Unie et claire, une bête sans ombre sur le dos se lit comme une planche posée dans l'herbe.
        let flat = s.look() == Look::new(Far::Plain, Tier::Light);
        let back = match matter {
            Matter::Pelt if flat => (460, 560),
            Matter::Pelt => (330, 520),
            Matter::Bare if flat => (300, 400),
            Matter::Bare => (100, 200),
            Matter::Skin if flat => (460, 560),
            Matter::Skin => (180, 340),
            Matter::Shell => (0, 0),
        };
        let back_pm = within(&mut rng, back) as u32;
        // Corne orangée, jaune citron, rouge sombre ou bleu : le calao, le vautour, la grue, le casoar, le
        // lézard à gorge vive. Toutes hors des teintes du danger et de l'objectif (`is_reserved`).
        let tones: [Tone; 4] = [
            ((34, 42), (46, 48), (72, 82)),
            ((60, 63), (52, 60), (66, 76)),
            ((4, 12), (66, 76), (37, 42)),
            ((205, 218), (50, 60), (46, 58)),
        ];
        let tone = pick(&mut rng, &tones);
        let throat = rgb(
            within(&mut rng, tone.0),
            within(&mut rng, tone.1),
            within(&mut rng, tone.2),
        );
        Self {
            marks: marks(s),
            back_pm,
            throat: is_vivid(s).then_some(throat),
            eye: gaze(s, matter, &mut rng),
        }
    }
}

fn is_jointed(stature: Stature) -> bool {
    matches!(
        stature,
        Stature::Crown | Stature::Hexapod | Stature::Myriapod
    )
}

const EYE_BLACK: Tone = ((20, 30), (30, 45), (7, 11));
const EYE_BROWN: Tone = ((20, 28), (60, 72), (17, 28));
const EYE_HAZEL: Tone = ((26, 34), (58, 70), (32, 44));
const EYE_AMBER: Tone = ((30, 37), (68, 80), (50, 64));
const EYE_YELLOW: Tone = ((41, 47), (58, 70), (60, 72));

fn gaze(s: &Species, matter: Matter, rng: &mut SplitMix64) -> Gaze {
    let hunts = hunts(s);
    let irises: &[Tone] = match matter {
        Matter::Shell if is_jointed(s.stature) => &[EYE_BLACK],
        Matter::Shell => &[EYE_BLACK, EYE_BROWN, EYE_HAZEL],
        Matter::Skin if hunts => &[EYE_AMBER, EYE_YELLOW, EYE_HAZEL],
        Matter::Skin => &[EYE_AMBER, EYE_HAZEL, EYE_BROWN],
        _ if is_feathered(s) => &[EYE_BROWN, EYE_BLACK, EYE_AMBER, EYE_YELLOW],
        _ if hunts => &[EYE_AMBER, EYE_HAZEL, EYE_YELLOW, EYE_BROWN],
        _ => &[EYE_BROWN, EYE_BROWN, EYE_BLACK, EYE_HAZEL],
    };
    let tone = pick(rng, irises);
    let iris = rgb(
        within(rng, tone.0),
        within(rng, tone.1),
        within(rng, tone.2),
    );
    // Barre couchée du brouteur de plaine, qui surveille l'horizon ; fente de la petite chasseuse basse,
    // qui bondit ; rond chez la grande, l'oiseau et le fouisseur (`yeux.md`).
    let small = s.mass_g < 30_000;
    let grazes = matches!(
        s.stature,
        Stature::Runner | Stature::Tall | Stature::Withers | Stature::Massive | Stature::Rump
    );
    // De jour, mesuré sur photos (`yeux.md`) : 27 à 53 % de l'iris pour un rond, une barre longue de 60 %,
    // une fente large de 8 à 10 %. Plus grande, la pupille mange l'iris et l'œil est une bille noire.
    let wide = within(rng, (30, 38)) as u32 * 10;
    let pupil_pm = match matter {
        Matter::Shell => [wide, wide],
        Matter::Skin if hunts => [100, 520],
        Matter::Skin if s.cover == Cover::Slick => [560, 340],
        _ if is_feathered(s) => [wide, wide],
        _ if hunts && small => [100, 500],
        _ if !hunts && grazes => [580, 260],
        _ => [wide, wide],
    };
    Gaze {
        iris,
        pupil_pm,
        iris_pm: within(rng, (930, 1_000)) as u32,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::families;
    use crate::looks::{deal, Lands, Life};
    use crate::species::{species, Climate, Reference, LEAST_PELT_LIGHT};
    use fast_surface_nets::glam::Vec3;
    use std::cmp::Ordering;

    /// Teinte, part de couleur en %, clarté.
    fn read(color: [u8; 3]) -> (i32, i32, i32) {
        let [r, g, b] = color.map(i32::from);
        let (hi, lo) = (r.max(g).max(b), r.min(g).min(b));
        let span = (hi - lo).max(1);
        let turn = match hi {
            _ if hi == r => 60 * (g - b) / span,
            _ if hi == g => 120 + 60 * (b - r) / span,
            _ => 240 + 60 * (r - g) / span,
        };
        (
            turn.rem_euclid(360),
            (hi - lo) * 100 / hi.max(1),
            lightness(color),
        )
    }

    /// Du noir au blanc par le brun, le roux, le fauve et le gris : rien hors de l'orangé, sauf si la
    /// couleur ne se voit pas.
    fn is_hair(color: [u8; 3]) -> bool {
        let (turn, rich, light) = read(color);
        rich <= 9 || light <= 22 || (10..=50).contains(&turn)
    }

    const ALL: std::ops::RangeInclusive<u8> = 0..=12;

    /// Le fond ne demande aucun corps : toutes les graines, tous les milieux et toutes leurs paires, toutes les
    /// cases. Ni blanc ni crème dès qu'une province n'est pas froide.
    #[test]
    fn no_pelt_ground_leaves_the_range_of_hair() {
        for seed in 0..2_000 {
            for code in ALL {
                let habitat = Habitat::from_code(code).unwrap();
                let other = Habitat::from_code((seed % 13) as u8).unwrap();
                let lands = Lands::of(habitat).with(other);
                let look = Look::from_code(seed as u32 / 3);
                for level in -1..=1 {
                    let (h, s, v) = ground(Matter::Pelt, (habitat, lands), level, seed, look);
                    let color = rgb(h, s, v);
                    let light = lightness(color);
                    let (low, high) = look.tier().bounds();
                    assert!(is_hair(color), "{seed} {habitat:?}: {color:?}");
                    assert!((low..=high).contains(&light), "{seed} {look:?}: {color:?}");
                    assert!(
                        light < 155 || is_cold(habitat) && is_cold(other),
                        "{seed} {habitat:?} {other:?}: {color:?}"
                    );
                }
            }
        }
    }

    /// Pixels par mètre à cinquante mètres : 1080 lignes, champ de 58° (`walker.gd`), en millièmes.
    const PIXELS: i32 = 19_500;

    /// Une couleur de la fiche en lumière linéaire, comme Godot l'habille : `_coat` (`skin_presets.gd`) relève la
    /// saturation, puis `lift` (`coat_tones.gd`) éclaircit ce qui serait plus noir que du vrai poil.
    fn lifted(color: [u8; 3], richest: f32, least: f32) -> [f32; 3] {
        let color = color.map(|c| f32::from(c) / 255.0);
        let (top, low) = (
            color.iter().copied().fold(0.0, f32::max),
            color.iter().copied().fold(1.0, f32::min),
        );
        let rich = (top - low) / top.max(1e-6);
        let more = (rich * 1.15).min(richest) / rich.max(1e-6);
        let line = color.map(|c| {
            let c = top - (top - c) * more;
            if c <= 0.04045 {
                c / 12.92
            } else {
                ((c + 0.055) / 1.055).powf(2.4)
            }
        });
        let had = line[0] * 0.2126 + line[1] * 0.7152 + line[2] * 0.0722;
        if had >= least * 1.5 {
            return line;
        }
        let wanted = least + had / 3.0;
        let gain = (wanted / had.max(1e-6)).min(4.0);
        line.map(|c| c * gain + wanted - had * gain)
    }

    /// Le fond, puis la marque telle que la peau la mêle au fond (`mark_amount` de chaque matière ; les cuirasses
    /// ont la leur, et aucun compte ne les lit).
    fn shown(s: &Species) -> [[u8; 3]; 2] {
        let amount = match s.cover {
            Cover::Down => 0.92,
            Cover::Leather => 0.75,
            Cover::Scales => 1.0,
            _ => 0.8,
        };
        let back = lifted(s.hide.base, 1.0, 0.04);
        let mark = lifted(s.hide.accent, 0.55, 0.02);
        let mixed = std::array::from_fn(|k| back[k] + (mark[k] - back[k]) * amount);
        [back, mixed].map(|color: [f32; 3]| {
            color.map(|c| {
                let c = if c <= 0.003_130_8 {
                    c * 12.92
                } else {
                    1.055 * c.powf(1.0 / 2.4) - 0.055
                };
                (c * 255.0).round().clamp(0.0, 255.0) as u8
            })
        })
    }

    /// `shown` suit `coat_tones.gd` : ses deux planchers sont ceux de Godot, et les matières aussi.
    #[test]
    fn a_shown_color_follows_the_game() {
        let tones = include_str!("../../../godot/creature/scripts/coat_tones.gd");
        for line in ["LEAST_COAT := 0.04", "LEAST_MARK := 0.02", "RICHEST := 4.0"] {
            assert!(tones.contains(line), "{line}");
        }
        let looks = include_str!("../../../godot/creature/scripts/skin_presets.gd");
        let coats = looks.split("const COVERS := {").nth(1).unwrap();
        for (name, amount) in [("down", "0.92"), ("leather", "0.75"), ("scales", "1.0")] {
            let own = coats.split(&format!("\"{name}\":")).nth(1).unwrap();
            let told = own.split("\"mark_amount\": ").nth(1).unwrap();
            assert!(told.starts_with(amount), "{name}");
        }
        // Un noir de fiche devient un brun très sombre ; une couleur claire ne bouge presque pas.
        let of = |c: [u8; 3]| {
            let line = lifted(c, 1.0, 0.04);
            line[0] * 0.2126 + line[1] * 0.7152 + line[2] * 0.0722
        };
        assert!((0.04..0.05).contains(&of([30, 30, 30])));
        assert!((of([150, 150, 150]) - 0.305).abs() < 0.01);
    }

    /// Motif net à cinquante mètres : un élément de deux pixels et demi au moins, ou une seule masse, et
    /// quarante-cinq points de clarté entre la marque et le fond, tels que l'écran les montre. La contre-ombre ne
    /// compte pas.
    fn is_clear(s: &Species) -> bool {
        let marks = Robe::of(s).marks;
        let trunk_mm = (cube_scale(s.mass_g, 1) / 100 * 21 / 10) as i32;
        let pixels = trunk_mm * marks.scale_pm as i32 / 1_000 * PIXELS / 1_000;
        let seen = marks.plan.is_bold() || pixels >= 2_500;
        let [back, mark] = shown(s).map(lightness);
        let sharp = (back - mark).abs() >= 45;
        marks.plan != Plan::Plain && marks.plan != Plan::Raw && seen && sharp
    }

    /// Toutes les espèces de 2 000 graines, un milieu après l'autre.
    #[test]
    fn a_robe_is_one_an_animal_wears() {
        let player = Reference::of(&families::stilts().unwrap());
        let (mut met, mut clear, mut signed, mut touched) = (0, 0, 0, 0);
        let mut worn = std::collections::BTreeMap::new();
        for seed in 0..2_000u64 {
            let habitat = Habitat::from_code((seed % 13) as u8).unwrap();
            let climate = Climate::draw(habitat, &mut SplitMix64::new(seed));
            let level = (seed / 13 % 3) as i32 - 1;
            let Some(s) = species(seed, climate, level, &player) else {
                continue;
            };
            let (told, robe) = (format!("{seed} {} {:?}", s.breed, s.hide), Robe::of(&s));
            let plan = robe.marks.plan;
            if s.cover == Cover::Down {
                met += 1;
                clear += i32::from(is_clear(&s));
                signed += i32::from(has_sign(robe.marks) || robe.throat.is_some());
                *worn.entry(format!("{plan:?}")).or_insert(0) += 1;
                for color in [s.hide.base, s.hide.accent, s.belly] {
                    assert!(is_hair(color), "{told}: {color:?}");
                    let fair = lightness(color) <= FAIR || is_cold(habitat);
                    assert!(fair, "{told}: {color:?}");
                }
            }
            assert_eq!(plan.far(), s.look().far(), "{told}");
            if let Some(vivid) = robe.throat {
                assert!(!has_sign(robe.marks) && plan == Plan::Plain, "{told}");
                assert!(is_feathered(&s) || !s.hide.down, "{told}");
                assert!(!crate::species::is_reserved(vivid), "{told}: {vivid:?}");
                touched += 1;
            }
            if matches!(Matter::of(s.cover), Matter::Skin | Matter::Shell) && is_dry(habitat) {
                let (turn, rich, _) = read(s.hide.base);
                assert!(rich < 8 || !(60..190).contains(&turn), "{told}");
            }
            if s.cover != Cover::Plates {
                let (back, under) = (lightness(s.hide.base), lightness(s.belly));
                assert!(under > back || back > LIGHTEST - 24, "{told}: {under}");
                assert!(robe.back_pm > 0, "{told}");
                // Une peau à écailles n'a plus de semis de pastilles.
                let dotted = matches!(plan, Plan::Raw | Plan::Spots | Plan::Flecks);
                assert!(s.cover == Cover::Down || !dotted, "{told}: {plan:?}");
            }
            // Un signe franc, jamais deux, jamais sur un motif.
            let signs = [robe.marks.mask, robe.marks.rump, robe.marks.face];
            let signs = signs.iter().filter(|on| **on).count();
            assert!(signs <= usize::from(plan == Plan::Plain), "{told}");
            // Brun, ambre, jaune ou noir.
            let (turn, rich, light) = read(robe.eye.iris);
            assert!((15..=52).contains(&turn) || light <= 25, "{told}: {robe:?}");
            assert!(rich >= 25 && light <= 190, "{told}: {robe:?}");
            let [wide, high] = robe.eye.pupil_pm;
            // En centièmes du diamètre de l'iris, entre des bornes prises sur photos (`yeux.md`) : ronde, barre, fente.
            let [across, along] = [wide, high].map(|half| half * 100 / robe.eye.iris_pm);
            let fits = match wide.cmp(&high) {
                Ordering::Equal => (27..=45).contains(&across),
                Ordering::Greater => (55..=65).contains(&across) && (25..=40).contains(&along),
                Ordering::Less => (8..=10).contains(&across) && (48..=58).contains(&along),
            };
            assert!(fits, "{told}: a pupil {across} by {along} % of the iris");
            // Même graine, même robe ; et la fiche seule la rend.
            let again = species(seed, climate, level, &player).unwrap();
            assert!(again.hide == s.hide && Robe::of(&again) == robe, "{told}");
        }
        println!("{met} pelts, {clear} clear at fifty metres, {signed} signs, {touched} bright, {worn:?}");
        assert!(met > 700, "{met}");
        assert!(clear * 2 >= met, "{clear} of {met}");
        assert!(
            (13..=28).contains(&(signed * 100 / met)),
            "{signed} of {met}"
        );
        assert!(worn.len() >= 10, "{worn:?}");
    }

    /// Huit bêtes du pays d'un monde, chacune dans la robe que `deal` lui donne. Comme dans le jeu, deux sur trois
    /// vivent aussi dans un autre milieu, et quelques mangeuses de chair vivent de charogne.
    fn country(world: u64, player: &Reference) -> (Habitat, Vec<Species>) {
        let habitat = Habitat::LAND[world as usize % Habitat::LAND.len()];
        let first = SplitMix64::new(world ^ 0x5041_5953).next_u64() >> 16;
        let mut group: Vec<Species> = (first..)
            .filter_map(|seed| {
                let climate = Climate::draw(habitat, &mut SplitMix64::new(seed));
                species(seed, climate, (seed % 3) as i32 - 1, player)
            })
            .take(8)
            .collect();
        let lands = |s: &Species| {
            let other = Habitat::LAND[(s.seed >> 8) as usize % Habitat::LAND.len()];
            let home = Lands::of(habitat);
            if s.seed.is_multiple_of(3) {
                home
            } else {
                home.with(other)
            }
        };
        let life = |s: &Species| Life {
            seed: s.seed,
            traits: s.traits,
            habitat,
            lands: lands(s),
            scavenges: s.traits.flesh >= 17 && s.seed.is_multiple_of(6),
            fars: crate::looks::worn_by(s.breed),
        };
        let dealt = deal(&group.iter().map(life).collect::<Vec<_>>(), |_, _| true);
        assert_eq!(dealt.doubles, 0);
        for (s, look) in group.iter_mut().zip(dealt.looks) {
            s.wear(look, lands(s));
            assert_eq!(s.look(), look);
        }
        (habitat, group)
    }

    /// Les taches ont la taille du corps complet, celui qu'on rencontre : l'ébauche n'a que deux ou trois arêtes par
    /// petite tache, et en perd le bord. Le reste s'y mesure aussi bien, pour bien moins cher.
    fn body_of(plan: Plan) -> crate::Quality {
        if plan.is_dotted() {
            crate::Quality::Baked
        } else {
            crate::Quality::Preview
        }
    }

    /// Part de la peau d'une espèce que pèse `weigh` (côtés d'un triangle) sous la marque.
    fn marked_pm(s: &Species, quality: crate::Quality, weigh: impl Fn(Vec3) -> f32) -> i32 {
        let mesh = crate::build(&s.recipe, quality).unwrap();
        let pattern = crate::Pattern {
            feed: 0.03,
            kill: 0.06,
            axis: 1.0,
            steps: 1,
            seed: s.hide.seed.into(),
        };
        let grown = crate::coat::grow_marked(mesh, &pattern, marks(s), &Default::default());
        let body = grown.unwrap().wear(s.recipe.parts());
        let (mut whole, mut lit) = (0.0, 0.0);
        for three in body.mesh.indices.as_chunks::<3>().0 {
            let [a, b, c] = three.map(|k| body.mesh.positions[k as usize]);
            let area = weigh((b - a).cross(c - a));
            whole += area;
            let mean = three.map(|k| body.coat[k as usize].pattern);
            lit += if mean.iter().sum::<f32>() > 1.5 {
                area
            } else {
                0.0
            };
        }
        (lit * 1_000.0 / whole) as i32
    }

    /// Un motif couvre de 18 à 54 % du flanc (spec 045, règle 24) : en dessous on ne le voit pas, au-dessus c'est lui
    /// le fond. Et une bête à poil sur deux au moins porte un motif net, sur les corps bâtis de quarante mondes.
    #[test]
    fn a_motif_shows_on_the_flank() {
        let player = Reference::of(&families::stilts().unwrap());
        let one = |world: u64| {
            let (habitat, group) = country(world, &player);
            let of = |s: &Species| {
                let plan = marks(s).plan;
                let side = |way: Vec3| way.x.abs();
                let share = (plan != Plan::Plain).then(|| marked_pm(s, body_of(plan), side));
                (
                    habitat,
                    plan,
                    share,
                    s.cover == Cover::Down,
                    is_clear(s),
                    s.breed,
                )
            };
            group.iter().map(of).collect::<Vec<_>>()
        };
        let found: Vec<_> = std::thread::scope(|scope| {
            let each = |k: u64| scope.spawn(move || (k..40).step_by(8).flat_map(one).collect());
            let hands: Vec<std::thread::ScopedJoinHandle<Vec<_>>> = (0..8).map(each).collect();
            hands
                .into_iter()
                .flat_map(|hand| hand.join().unwrap())
                .collect()
        });
        let mut plans = std::collections::BTreeMap::<String, Vec<i32>>::new();
        let mut lands = std::collections::BTreeMap::<String, (u32, u32)>::new();
        let (mut met, mut clear) = (0, 0);
        for (habitat, plan, share, pelt, sharp, _) in &found {
            if let Some(share) = share {
                plans
                    .entry(format!("{plan:?}"))
                    .or_default()
                    .push(*share / 10);
            }
            if *pelt {
                let own = lands.entry(format!("{habitat:?}")).or_default();
                let seen = u32::from(*sharp && share.is_some());
                *own = (own.0 + seen, own.1 + 1);
                (met, clear) = (met + 1, clear + seen);
            }
        }
        println!("FLANK: {clear} pelts of {met} with a clear motif, by land {lands:?}");
        println!("FLANK: % of the flank {plans:?}");
        for (habitat, plan, share, _, _, breed) in &found {
            let fits = share.is_none_or(|share| (180..=540).contains(&share));
            assert!(fits, "{habitat:?} {breed} {plan:?}: {share:?}");
        }
        assert!(clear * 2 >= met, "{clear} of {met}");
    }

    /// Les taches ne sautent pas quand le corps complet remplace l'ébauche : mêmes milieux, et presque partout la
    /// même couleur.
    #[test]
    fn a_dot_stays_when_the_full_body_comes() {
        let player = Reference::of(&families::stilts().unwrap());
        let dotted = |s: &Species| marks(s).plan.is_dotted();
        let beasts: Vec<Species> = (0..13)
            .flat_map(|world| country(world, &player).1.into_iter().find(dotted))
            .collect();
        assert!(beasts.len() >= 6, "{}", beasts.len());
        for s in beasts {
            let (marks, seed) = (marks(&s), s.hide.seed.into());
            let [draft, full] = [crate::Quality::Preview, crate::Quality::Baked]
                .map(|quality| crate::build(&s.recipe, quality).unwrap());
            let own = crate::coat::centres(&draft, marks, seed);
            assert!(
                own.len() >= 8,
                "{} {:?}: {}",
                s.breed,
                marks.plan,
                own.len()
            );
            assert_eq!(own, crate::coat::centres(&full, marks, seed), "{}", s.breed);
            let pattern = crate::Pattern {
                feed: 0.03,
                kill: 0.06,
                axis: 1.0,
                steps: 1,
                seed,
            };
            let [draft, full] = [draft, full].map(|mesh| {
                let grown = crate::coat::grow_marked(mesh, &pattern, marks, &Default::default());
                let body = grown.unwrap().wear(&[]);
                let lit: Vec<bool> = body.coat.iter().map(|c| c.pattern > 0.5).collect();
                (body.mesh.positions, lit)
            });
            let skin = (full.0.iter().zip(&full.1)).step_by(29);
            let (mut same, mut all) = (0, 0);
            for (place, lit) in skin {
                let far = |k: &usize| draft.0[*k].distance_squared(*place);
                let near = (0..draft.0.len()).min_by(|a, b| far(a).total_cmp(&far(b)));
                (same, all) = (same + u32::from(draft.1[near.unwrap()] == *lit), all + 1);
            }
            let (breed, plan, share) = (s.breed, marks.plan, same * 100 / all);
            println!(
                "DOTS: {breed} {plan:?}, {} dots, {share} % alike",
                own.len()
            );
        }
    }

    /// Huit espèces d'un même pays, dans quarante mondes : aucune ne se confond avec une autre à cinquante
    /// mètres, et une bête à poil sur deux au moins porte un motif net, dans presque tous les mondes.
    #[test]
    fn eight_beasts_of_a_country_never_look_alike() {
        let player = Reference::of(&families::stilts().unwrap());
        let (mut poor, mut shares) = (0, Vec::new());
        for world in 0..40u64 {
            let (_, group) = country(world, &player);
            for (i, a) in group.iter().enumerate() {
                for b in &group[..i] {
                    let light = (lightness(a.hide.base) - lightness(b.hide.base)).abs();
                    let told = format!("{world}: {} {}", a.breed, b.breed);
                    assert!(light >= LEAST_PELT_LIGHT || a.far() != b.far(), "{told}");
                }
            }
            let plans: Vec<Plan> = group.iter().map(|s| marks(s).plan).collect();
            let belts = plans.iter().filter(|plan| **plan == Plan::Belt).count();
            assert!(belts <= 1, "{world}: {belts} belts");
            let pelts: Vec<&Species> = group.iter().filter(|s| s.cover == Cover::Down).collect();
            let clear = pelts.iter().filter(|s| is_clear(s)).count();
            poor += u32::from(clear * 2 < pelts.len());
            shares.push(format!("{clear}/{}", pelts.len()));
        }
        println!("clear robes by world {shares:?}, {poor} under half");
        assert!(poor <= 4, "{poor}: {shares:?}");
    }

    /// Aucun motif, l'uni excepté, ne devient la signature du générateur : un sixième des bêtes au plus. Compté sur
    /// 4 800 bêtes, où le hasard du tirage (trois écarts types) pèse 1,6 point : sur 320, il en pesait six.
    #[test]
    fn no_motif_is_the_signature_of_the_draw() {
        const WORLDS: u64 = 600;
        let player = Reference::of(&families::stilts().unwrap());
        let count = |from: u64| {
            let mut own = [0_u32; 13];
            for world in (from..WORLDS).step_by(8) {
                let (_, group) = country(world, &player);
                group.iter().for_each(|s| own[marks(s).plan as usize] += 1);
            }
            own
        };
        let worn = std::thread::scope(|scope| {
            let hands = [0, 1, 2, 3, 4, 5, 6, 7].map(|from| scope.spawn(move || count(from)));
            let each = hands.map(|hand| hand.join().unwrap());
            each.iter().fold([0; 13], |sum: [u32; 13], own| {
                std::array::from_fn(|k| sum[k] + own[k])
            })
        });
        let whole: u32 = worn.iter().sum();
        for (code, count) in (0_u32..).zip(worn) {
            let plan = Marks::from_code(code).plan;
            let share = f64::from(count) / f64::from(whole);
            let luck = 3.0 * (share * (1.0 - share) / f64::from(whole)).sqrt();
            println!(
                "MOTIF: {plan:?} {:.1} % +- {:.1}",
                share * 100.0,
                luck * 100.0
            );
            let fits = plan == Plan::Plain || share + luck <= 1.0 / 6.0;
            assert!(fits, "{plan:?}: {count} of {whole}");
        }
    }

    /// Part de la peau sous une marque claire, sur des corps bâtis : un tiers au plus, sauf des rayures et la
    /// ceinture du tapir.
    #[test]
    fn a_pale_mark_covers_a_third_of_the_body_at_most() {
        let player = Reference::of(&families::stilts().unwrap());
        let mut found = std::collections::BTreeMap::<String, Vec<i32>>::new();
        for seed in 0..1200u64 {
            let habitat = Habitat::from_code((seed % 13) as u8).unwrap();
            let climate = Climate::draw(habitat, &mut SplitMix64::new(seed));
            let Some(s) = species(seed, climate, (seed / 13 % 3) as i32 - 1, &player) else {
                continue;
            };
            let marks = marks(&s);
            let pale = lightness(s.hide.accent) > lightness(s.hide.base);
            let own = found.entry(format!("{:?}", marks.plan)).or_default();
            if !pale || own.len() >= 8 {
                continue;
            }
            own.push(marked_pm(&s, body_of(marks.plan), Vec3::length) / 10);
        }
        println!("PALE: {found:?} % of the skin");
        for (plan, shares) in &found {
            let striped = ["Stripes", "Lines", "Belt"].contains(&plan.as_str());
            assert!(
                striped || shares.iter().all(|share| *share <= 33),
                "{plan}: {shares:?}"
            );
        }
    }
}
