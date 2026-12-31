//! La robe et l'œil d'une espèce (spec 045, règles 24 et 25) : quelles teintes, quel motif, où.
//!
//! Un poil ne porte que ce qu'un poil sait porter : du noir au blanc, par le brun, le roux, le fauve et
//! le gris. Une peau à écailles, à mucus ou nue a plus de choix, en teintes sourdes. Une couleur vive ne
//! se pose qu'à la gorge, chez quelques-unes. Le motif est de la teinte du fond, plus sombre ou plus
//! clair ; ses familles et leurs parts sont dans [`MARKED`], ses formes dans [`crate::markings`].
//!
//! [`dress`] remplit les champs de la fiche ([`crate::sheet`]). [`Robe::of`] en déduit le reste (motif,
//! dos, gorge, œil) : rien de plus à garder, une espèce relue a la même robe.
//!
//! Tout en entiers : même graine, même robe. Toutes les constantes sont à régler.
//! Réel : `docs/references/robes-et-raccords.md`, `yeux.md`.

use crate::fauna::{pick, rgb, Hide, Motif, Stature};
use crate::habitat::Habitat;
use crate::markings::{Marks, Plan};
use crate::species::{is_grassy, is_hidden, lightness, Cover, Grain, Species, LIGHTEST};
use creature_core::SplitMix64;

/// Bornes de teinte (degrés), de saturation et de valeur (%).
type Tone = ((i32, i32), (i32, i32), (i32, i32));

const BLACK: Tone = ((20, 32), (18, 30), (15, 21));
const UMBER: Tone = ((20, 28), (32, 42), (26, 35));
const BAY: Tone = ((19, 25), (48, 56), (28, 36));
/// Sombre et franc : clair, un roux tombe dans les teintes du danger, ou vire au saumon s'il pâlit.
const RUFOUS: Tone = ((22, 28), (47, 54), (36, 42));
const FAWN: Tone = ((29, 35), (40, 48), (46, 57));
const SAND: Tone = ((34, 41), (30, 40), (57, 67));
const CREAM: Tone = ((37, 44), (18, 27), (67, 74));
const TAUPE: Tone = ((24, 34), (19, 29), (37, 50));
const ASH: Tone = ((28, 44), (4, 8), (38, 56));
const SILVER: Tone = ((36, 46), (5, 10), (58, 68));
const WHITE: Tone = ((40, 46), (5, 9), (73, 79));

/// Les poils et les plumes d'un milieu ; une teinte plus fréquente y revient. Milieu clair, robe claire ;
/// sous-bois, robe sombre ou rousse.
fn pelts(habitat: Habitat) -> &'static [Tone] {
    match habitat {
        Habitat::Ice => &[WHITE, WHITE, SILVER, CREAM, ASH, UMBER],
        Habitat::Tundra => &[SILVER, ASH, TAUPE, UMBER, SAND, CREAM, BAY],
        Habitat::Taiga => &[UMBER, BAY, ASH, TAUPE, RUFOUS, BLACK, SAND],
        Habitat::TemperateForest => &[BAY, RUFOUS, UMBER, TAUPE, FAWN, BLACK, SAND],
        Habitat::Rainforest => &[UMBER, BAY, BLACK, RUFOUS, FAWN],
        Habitat::Grassland => &[FAWN, SAND, BAY, RUFOUS, UMBER, TAUPE, CREAM],
        Habitat::Maquis => &[TAUPE, FAWN, SAND, BAY, UMBER, RUFOUS],
        Habitat::Savanna => &[FAWN, SAND, FAWN, RUFOUS, BAY, TAUPE, CREAM, UMBER],
        Habitat::Desert => &[SAND, CREAM, SAND, FAWN, TAUPE, UMBER],
        Habitat::Marsh => &[UMBER, BAY, RUFOUS, FAWN, TAUPE, BLACK],
        Habitat::Littoral => &[ASH, UMBER, SILVER, BAY, TAUPE, SAND],
        Habitat::Volcanic => &[BLACK, ASH, UMBER, TAUPE, BAY],
        Habitat::Amphibious => &[UMBER, BAY, BLACK, FAWN, ASH],
    }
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

    /// Avant que le milieu n'ait choisi : une bête qui peut porter du poil est teinte comme un poil,
    /// même les jours où elle va nue.
    pub(crate) fn of_kin(covers: &[Cover]) -> Self {
        match covers.first() {
            _ if covers.contains(&Cover::Down) => Self::Pelt,
            Some(first) => Self::of(*first),
            None => Self::Pelt,
        }
    }
}

/// Vert et bleu d'une peau : une nuance, pas une peinture. Le poil n'en a pas du tout.
fn muted(hue: i32) -> i32 {
    match hue {
        50..=115 => 26,
        116..=340 => 17,
        _ => 46,
    }
}

fn within(rng: &mut SplitMix64, (low, high): (i32, i32)) -> i32 {
    rng.range(low, high)
}

/// Teinte, saturation et valeur d'un fond.
fn tone(matter: Matter, habitat: Habitat, rng: &mut SplitMix64) -> (i32, i32, i32) {
    let of = match matter {
        Matter::Pelt | Matter::Bare => pick(rng, pelts(habitat)),
        Matter::Skin | Matter::Shell => pick(rng, habitat.milieu().grounds),
    };
    let found = (within(rng, of.0), within(rng, of.1), within(rng, of.2));
    match matter {
        Matter::Pelt => found,
        // Le cuir nu est un gris brun : le poil d'à côté, délavé.
        Matter::Bare => (found.0, found.1 * 45 / 100, found.2.clamp(26, 56)),
        Matter::Skin | Matter::Shell => (found.0, found.1.min(muted(found.0)), found.2),
    }
}

/// Le fond de la robe, dû à la graine, à la matière, au milieu et au niveau seuls : le tirage écarte une
/// robe déjà prise avant de bâtir le corps. Une petite proie a le droit de se fondre dans l'herbe ; une
/// égale ou une plus forte s'y voit.
pub(crate) fn ground(matter: Matter, habitat: Habitat, level: i32, seed: u64) -> (i32, i32, i32) {
    let mut rng = SplitMix64::new(seed ^ 0xD7E5_5000);
    let mut found = tone(matter, habitat, &mut rng);
    for _ in 0..12 {
        let color = rgb(found.0, found.1, found.2);
        if lightness(color) <= LIGHTEST && (level < 0 || !is_grassy(color)) {
            break;
        }
        found = tone(matter, habitat, &mut rng);
    }
    // Une palette toute verte : la même teinte, éclaircie jusqu'à sortir de l'herbe.
    while level >= 0 && found.2 < 90 && is_grassy(rgb(found.0, found.1, found.2)) {
        found.2 += 2;
    }
    while lightness(rgb(found.0, found.1, found.2)) > LIGHTEST {
        found.2 -= 1;
    }
    found
}

/// Une couleur de cette teinte, de cette saturation et de cette clarté (sur 255), sous [`LIGHTEST`].
fn shade(hue: i32, saturation: i32, light: i32) -> [u8; 3] {
    let own = |value: i32| lightness(rgb(hue, saturation, value));
    let allowed = (3..=96).filter(|value| own(*value) <= LIGHTEST);
    let near = |value: &i32| (own(*value) - light).abs();
    rgb(hue, saturation, allowed.min_by_key(near).unwrap_or(50))
}

/// Au-dessous de cette clarté, le motif sombre ne se lirait plus : il est clair, comme chez le bongo.
const DARK_GROUND: i32 = 66;

/// Remplit la robe et la matière de la fiche. `motif` : la famille de la graine, que l'aperçu et les
/// cuticules lisent encore.
pub(crate) fn dress(s: &mut Species, rng: &mut SplitMix64, motif: Motif) {
    let matter = Matter::of(s.cover);
    let milieu = s.climate.habitat.milieu();
    let (hue, saturation, value) = ground(matter, s.climate.habitat, s.level, s.seed);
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
        seed: part((1, i32::MAX)),
        relief_pm: part(relief),
        down: s.cover == Cover::Down,
    };
    s.grain = Grain {
        grain_pm: part((0, 1_000)),
        depth_pm: part((0, 1_000)),
        gloss_pm: part((0, 1_000)),
        density_pm: part(density),
    };

    // La marque : la teinte du fond, un cran plus sombre ; plus claire si le motif est de ceux qui
    // éclairent, ou si le fond est déjà presque noir.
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
            Matter::Pelt => within(rng, (52, 90)),
            Matter::Bare => within(rng, (24, 40)),
            _ => within(rng, milieu.contrast),
        };
        let pale = marks.plan.is_pale() || light < DARK_GROUND;
        if pale && light + 24 <= LIGHTEST {
            // Un poil blanchit en perdant sa couleur.
            shade(turn, (rich * 6 / 10).max(4), (light + far).min(LIGHTEST))
        } else {
            shade(turn, rich.max(5), (light - far).max(16))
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
    while s.level >= 0 && lit < LIGHTEST && is_hidden(base, accent) {
        lit += 6;
        accent = shade(hue, saturation / 2, lit);
    }
    s.hide.accent = accent;

    // Le dessous, plus clair que le dos, sauf sous une carapace : presque blanc chez les bêtes d'eau.
    let lighter = match matter {
        Matter::Pelt if light < DARK_GROUND => 24,
        Matter::Pelt => 48,
        Matter::Bare => 18,
        Matter::Skin => 34,
        Matter::Shell => 14,
    };
    let lit = (light + lighter.max(milieu.belly)).min(LIGHTEST);
    s.belly = shade(hue, saturation / 2, lit);
}

/// Une chasseuse : la part de chair de son régime, comme au tirage de sa tête.
fn hunts(s: &Species) -> bool {
    s.traits.flesh >= 24
}

/// Un couvert où les robes rompues sont courantes ; à découvert, l'uni domine.
fn is_wooded(habitat: Habitat) -> bool {
    matches!(
        habitat,
        Habitat::Taiga | Habitat::TemperateForest | Habitat::Rainforest | Habitat::Marsh
    )
}

/// Une bête à plumes : elle porte le duvet sans être de celles qui ont du poil.
fn is_feathered(s: &Species) -> bool {
    let bird = matches!(s.stature, Stature::Winged | Stature::Wader | Stature::Biped);
    s.cover == Cover::Down && bird
}

/// Parts des familles de motif, sur 100.
type Shares = &'static [(Plan, i32)];

/// Poil : brouteurs puis chasseuses, à découvert puis sous les arbres.
const MARKED: [Shares; 4] = [
    &[
        (Plan::Plain, 56),
        (Plan::Saddle, 14),
        (Plan::Lines, 9),
        (Plan::Stripes, 9),
        (Plan::Flecks, 6),
        (Plan::Patches, 6),
    ],
    &[
        (Plan::Plain, 44),
        (Plan::Flecks, 18),
        (Plan::Lines, 14),
        (Plan::Saddle, 13),
        (Plan::Stripes, 11),
    ],
    &[
        (Plan::Plain, 50),
        (Plan::Spots, 20),
        (Plan::Saddle, 18),
        (Plan::Rosettes, 6),
        (Plan::Stripes, 6),
    ],
    &[
        (Plan::Plain, 38),
        (Plan::Rosettes, 20),
        (Plan::Spots, 15),
        (Plan::Stripes, 15),
        (Plan::Saddle, 12),
    ],
];
const FEATHERED: Shares = &[
    (Plan::Plain, 58),
    (Plan::Stripes, 16),
    (Plan::Flecks, 14),
    (Plan::Saddle, 12),
];
const SCALED: Shares = &[
    (Plan::Raw, 34),
    (Plan::Stripes, 24),
    (Plan::Plain, 22),
    (Plan::Spots, 20),
];
/// Lourdes, bossues, fouisseuses et sauteuses : presque toutes unies.
const SOBER: Shares = &[(Plan::Plain, 80), (Plan::Saddle, 20)];

fn drawn(shares: Shares, rng: &mut SplitMix64) -> Plan {
    let mut left = rng.range(1, shares.iter().map(|(_, share)| share).sum());
    for (plan, share) in shares {
        left -= share;
        if left <= 0 {
            return *plan;
        }
    }
    Plan::Plain
}

/// Le motif d'une espèce, dû à sa fiche seule.
fn marks(s: &Species) -> Marks {
    let matter = Matter::of(s.cover);
    if matter == Matter::Shell {
        // Leur dessin suit les plaques et les segments, dans le shader.
        return Marks::default();
    }
    let mut rng = SplitMix64::new(u64::from(s.hide.seed) ^ 0x4D61_726B_0000);
    let sober = matches!(
        s.stature,
        Stature::Massive | Stature::Hump | Stature::Digger | Stature::Hopper
    );
    let shares = match matter {
        Matter::Skin => SCALED,
        Matter::Bare => SOBER,
        _ if is_feathered(s) => FEATHERED,
        _ if sober => SOBER,
        _ => MARKED[usize::from(hunts(s)) * 2 + usize::from(is_wooded(s.climate.habitat))],
    };
    let kilos = s.mass_g / 1_000;
    let plan = match drawn(shares, &mut rng) {
        // Une rosace demande de la place : petite, elle se referme en tache.
        Plan::Rosettes if kilos < 25 => Plan::Spots,
        Plan::Patches if kilos < 60 => Plan::Plain,
        plan => plan,
    };
    // Plus la bête est grosse, plus son motif a d'éléments, sans jamais devenir un semis.
    let more = (kilos.max(1).ilog2() as i32).min(9);
    let across = match plan {
        Plan::Lines => 7 + more * 4 / 9,
        Plan::Stripes => 8 + more * 6 / 9,
        Plan::Spots => 10 + more * 6 / 9,
        Plan::Flecks => 12 + more * 5 / 9,
        Plan::Rosettes => 8 + more * 3 / 9,
        Plan::Patches => 5 + more * 3 / 9,
        _ => 8,
    };
    let scale_pm = (1_000 / across * rng.range(86, 116) / 100) as u32;
    let ringed = matches!(plan, Plan::Stripes | Plan::Spots | Plan::Rosettes);
    let pelt = matter == Matter::Pelt;
    let mut also = |percent: i32| rng.chance(percent);
    let rings = also(14);
    let (socks, face, line) = (also(42), also(16), also(24));
    Marks {
        plan,
        scale_pm,
        rings: ringed || (pelt && rings),
        socks: pelt && !ringed && socks,
        face: pelt && face,
        line: pelt && !ringed && plan != Plan::Patches && line,
    }
}

/// Ce que la fiche ne dit pas de la robe, et qu'elle suffit à retrouver.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Robe {
    pub marks: Marks,
    /// De combien le dos est plus sombre que le flanc, en millièmes.
    pub back_pm: u32,
    /// La touche vive de la gorge, chez quelques bêtes à plumes ou à peau nue.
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
        let mut rng = SplitMix64::new(u64::from(s.hide.seed) ^ 0x526F_6265_0000);
        let matter = Matter::of(s.cover);
        let back = match matter {
            Matter::Pelt => (330, 520),
            Matter::Bare => (100, 200),
            Matter::Skin => (180, 340),
            Matter::Shell => (0, 0),
        };
        let back_pm = within(&mut rng, back) as u32;
        let vivid = rng.chance(20);
        // Ocre, brique ou ardoise : la gorge d'un oiseau ou d'un lézard, sous les teintes du danger.
        let tones: [Tone; 3] = [
            ((34, 44), (46, 48), (58, 70)),
            ((12, 18), (46, 48), (42, 50)),
            ((202, 214), (26, 34), (42, 54)),
        ];
        let tone = pick(&mut rng, &tones);
        let throat = rgb(
            within(&mut rng, tone.0),
            within(&mut rng, tone.1),
            within(&mut rng, tone.2),
        );
        let bright = matter == Matter::Skin || is_feathered(s);
        Self {
            marks: marks(s),
            back_pm,
            throat: (vivid && bright).then_some(throat),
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
    let wide = within(rng, (44, 52)) as u32 * 10;
    let pupil_pm = match matter {
        Matter::Shell => [wide, wide],
        Matter::Skin if hunts => [190, 580],
        Matter::Skin if s.cover == Cover::Slick => [520, 340],
        _ if is_feathered(s) => [wide, wide],
        _ if hunts && small => [240, 560],
        _ if !hunts && grazes => [560, 310],
        _ => [wide - 40, wide - 40],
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
    use crate::species::{species, Climate, Reference};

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

    /// Le fond et l'œil ne demandent aucun corps : toutes les graines, tous les milieux.
    #[test]
    fn no_pelt_ground_leaves_the_range_of_hair() {
        for seed in 0..2_000 {
            for code in ALL {
                let habitat = Habitat::from_code(code).unwrap();
                for level in -1..=1 {
                    let (h, s, v) = ground(Matter::Pelt, habitat, level, seed);
                    let color = rgb(h, s, v);
                    assert!(is_hair(color), "{seed} {habitat:?}: {color:?}");
                }
            }
        }
    }

    /// Toutes les espèces de 2 000 graines, un milieu après l'autre.
    #[test]
    fn a_robe_is_one_an_animal_wears() {
        let player = Reference::of(&families::stilts().unwrap());
        let (mut met, mut plain, mut worn) = (0, 0, std::collections::BTreeSet::new());
        for seed in 0..2_000u64 {
            let habitat = Habitat::from_code((seed % 13) as u8).unwrap();
            let climate = Climate::draw(habitat, &mut SplitMix64::new(seed));
            let level = (seed / 13 % 3) as i32 - 1;
            let Some(s) = species(seed, climate, level, &player) else {
                continue;
            };
            let (told, robe) = (format!("{seed} {} {:?}", s.breed, s.hide), Robe::of(&s));
            if s.cover == Cover::Down {
                met += 1;
                plain += i32::from(robe.marks.plan == Plan::Plain);
                for color in [s.hide.base, s.hide.accent, s.belly] {
                    assert!(is_hair(color), "{told}: {color:?}");
                }
            }
            if s.cover != Cover::Plates {
                let (back, under) = (lightness(s.hide.base), lightness(s.belly));
                assert!(under > back || back > LIGHTEST - 24, "{told}: {under}");
                assert!(robe.back_pm > 0, "{told}");
            }
            // Brun, ambre, jaune ou noir.
            let (turn, rich, light) = read(robe.eye.iris);
            assert!((15..=52).contains(&turn) || light <= 25, "{told}: {robe:?}");
            assert!(rich >= 25 && light <= 190, "{told}: {robe:?}");
            let [wide, high] = robe.eye.pupil_pm;
            assert!(wide * high >= 100_000, "{told}: a pupil too small");
            // Même graine, même robe ; et la fiche seule la rend.
            let again = species(seed, climate, level, &player).unwrap();
            assert!(again.hide == s.hide && Robe::of(&again) == robe, "{told}");
            worn.insert(robe.marks.plan as u8);
        }
        assert!(met > 700, "{met}");
        // Uni : le cas courant, sans être le seul.
        assert!((35..=70).contains(&(plain * 100 / met)), "{plain} of {met}");
        assert!(worn.len() >= 9, "{worn:?}");
    }
}
