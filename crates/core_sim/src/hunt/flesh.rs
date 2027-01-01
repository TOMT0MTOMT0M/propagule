//! Ce qu'une bouchée fait à une carcasse (spec 054, annexe) : sa place, son empreinte, la lanière, la liste
//! des 24, les grammes de chaque os et sa maigreur.
//!
//! Arithmétique seule, en entiers : ni horloge, ni corps vivant. La prise est dans [`super::grip`].
//! Distances lues sur la peau au repos, dans le repère de [`creature_core::carrion`].

use creature_core::carrion::{self, flank, BoneFlesh, FleshTable, Mouth, MouthShape, Spot, Strip};
use creature_core::carrion::{PLACES, SECTORS};
use std::sync::Arc;

/// Bouchées gardées par carcasse.
pub const MOST_MOUTHFULS: usize = 24;

// ---------------------------------------------------------------- à régler

/// En travers d'un os, l'empreinte fait au plus cette part de l'épaisseur du corps, en millièmes.
const ACROSS_PM: i64 = 800;
/// Un point est sur la peau à tant de mm près, ou à cette part de l'épaisseur du corps, le plus grand.
const OFF_SKIN_MM: i64 = 100;
const OFF_SKIN_PART: i64 = 3;
/// Empreinte et lanière ensemble, en millièmes de la longueur de la bouche. Mille : pas de lanière.
const STRIP_PM: [i64; 5] = [2_000, 2_000, 2_000, 1_500, 1_000];
/// Et jamais plus de tant de largeurs du creux, déjà bornées par l'os.
const STRIP_WIDES: i64 = 5;
/// Un creux s'élargit jusqu'à tant de mâchoires, en millièmes, et jusqu'à cette part du tour de l'os.
const WIDEST_JAW_PM: i64 = 1_000;
const WIDEST_TURN_PM: i64 = 250;
/// Un creux qui montre déjà cette part de ce qu'il pourrait montrer est une place vidée, en millièmes : ce
/// qui lui manque ne se verrait pas.
const FULL_PM: u64 = 950;
/// Le facteur de bouche : ses bornes, et le volume de l'empreinte par kilo de mangeur qui vaut 1 (mm³).
/// La médiane des 21 mangeurs de chair, sur la table du 1/01/2027 de `dir-creatures`.
pub const FACTOR_PM: [u64; 2] = [500, 2_000];
pub const MEDIAN_MM3: u64 = 3_000;
/// Deux bouchées se fondent d'abord à moins de ce tour l'une de l'autre, en millièmes.
const FUSE_TURN: u16 = 250;
/// À-coups : peau ouverte, intacte, épaisse ; un de plus si la bouchée est sous cette part de la carcasse.
const TUGS: [u8; 3] = [1, 2, 3];
const SLIGHT: u64 = 200;
const MOST_TUGS: u8 = 4;

/// Volume d'un creux : `large × long × profond × facteur`, `long` sans la lanière. Le facteur, en millièmes,
/// par forme de bouche, pour une empreinte et sa lanière longues ensemble de 1 à 2 empreintes, par dixième ;
/// entre deux, tout droit ; au-delà, rien de plus. Provisoire : `dir-creatures` les mesure sur son shader,
/// et l'image lit les mêmes.
pub const FILL_PM: [[u64; TENTHS + 1]; 5] = [
    [478, 540, 567, 592, 617, 645, 674, 704, 735, 767, 799],
    [531, 542, 568, 599, 625, 653, 682, 712, 743, 774, 806],
    [371, 378, 394, 414, 430, 447, 465, 484, 503, 522, 542],
    [234, 241, 255, 272, 286, 301, 301, 301, 301, 301, 301],
    [558; TENTHS + 1],
];
const TENTHS: usize = 10;

/// Longueur de [`Place::way`].
const WAY: i128 = 127;
/// π, en millièmes.
const PI_PM: i64 = 3_142;

// ---------------------------------------------------------------- les types

/// Où la gueule touche, corps au repos (annexe, § 1).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Place {
    pub bone: u8,
    pub along_pm: i16,
    /// 0 à 999.
    pub turn_pm: u16,
    /// Centre de l'empreinte.
    pub at_mm: [i16; 3],
    /// Direction de la gueule, à plat sur la peau, longueur 127. Nulle : la règle suit l'os.
    pub way: [i8; 3],
}

/// Ce que l'on trouve sous les dents.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord)]
pub enum Layer {
    #[default]
    Skin = 0,
    Flesh = 1,
    /// Plus de chair ici, même sans os dessous, comme à la paroi du ventre.
    Bone = 2,
}

/// Une bouchée, ou une marque de dents si `deep_mm` est nul.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Mouthful {
    pub place: Place,
    pub wide_mm: u16,
    pub long_mm: u16,
    /// La lanière, au-delà de l'empreinte, à l'opposé de `way`.
    pub tear_mm: u16,
    pub deep_mm: u16,
    pub mouth: MouthShape,
    /// Le fond atteint, qui se voit : [`Layer::Bone`] dès que `deep_mm` vaut la chair de la table ici.
    pub layer: Layer,
    /// La prise qui l'a faite ou agrandie en dernier.
    pub grip_no: u32,
    /// Chair de la table à cette place, corps intact.
    flesh_mm: u16,
    /// Jusqu'où va sa lanière : ce que sa première prise pouvait tirer, et ce que la peau porte dans ce sens.
    most_tear_mm: u16,
}

impl Mouthful {
    pub fn is_mark(&self) -> bool {
        self.deep_mm == 0
    }

    /// Le volume du creux, en mm³.
    pub fn mm3(&self) -> u64 {
        let fill = FILL_PM[usize::from(self.mouth.code())];
        let sizes = [self.wide_mm, self.deep_mm, self.long_mm, self.tear_mm];
        let [wide, deep, long, tear] = sizes.map(u64::from);
        wide * deep * run(fill, long, tear) / 1_000
    }

    /// Ce point est dans l'empreinte ou dans la lanière.
    fn holds(&self, at: [i16; 3]) -> bool {
        let way = self.place.way.map(i64::from);
        let long = square(way).isqrt().max(1);
        let off = between(self.place.at_mm, at);
        let ahead = dot(off, way) / long;
        let aside = square(off) - ahead * ahead;
        let half = i64::from(self.long_mm) / 2;
        (-half - i64::from(self.tear_mm)..=half).contains(&ahead)
            && 4 * aside <= i64::from(self.wide_mm).pow(2)
    }
}

/// Jusqu'où un creux peut aller, en mm.
#[derive(Clone, Copy, Debug)]
struct Bounds {
    deep: i64,
    tear: i64,
    wide: i64,
}

impl Bounds {
    /// Il ne peut plus rien prendre, ou presque ([`FULL_PM`]).
    fn are_met(&self, bite: &Mouthful) -> bool {
        let most = AGAIN.iter().fold(*bite, |most, step| {
            let to = step.most(&most, self);
            step.with(&most, to)
        });
        most.mm3() * FULL_PM <= bite.mm3() * 1_000
    }
}

#[derive(Clone, Copy)]
enum Grow {
    Deep,
    Long,
    Wide,
}

impl Grow {
    fn with(self, bite: &Mouthful, to: u16) -> Mouthful {
        let mut bite = *bite;
        *self.size(&mut bite) = to;
        bite
    }

    fn size(self, bite: &mut Mouthful) -> &mut u16 {
        match self {
            Self::Deep => &mut bite.deep_mm,
            Self::Long => &mut bite.tear_mm,
            Self::Wide => &mut bite.wide_mm,
        }
    }

    /// Jusqu'où : jamais moins que ce qui est déjà fait.
    fn most(self, bite: &Mouthful, to: &Bounds) -> u16 {
        let now = *self.size(&mut bite.clone());
        let most = match self {
            Self::Deep => to.deep,
            Self::Long => to.tear,
            Self::Wide => to.wide,
        };
        most.clamp(now.into(), u16::MAX.into()) as u16
    }
}

/// Une bouchée neuve montre d'abord sa lanière ; remordue ou fondue, elle descend d'abord.
const FRESH: [Grow; 3] = [Grow::Long, Grow::Deep, Grow::Wide];
const AGAIN: [Grow; 3] = [Grow::Deep, Grow::Long, Grow::Wide];

/// La longueur d'empreinte pleine que vaut un creux, en millièmes de mm. **Le seul endroit qui lise les
/// facteurs.** Ne diminue jamais quand la lanière s'allonge. Le même fond partout, qu'il atteigne l'os ou
/// non : les cinq pour cent d'écart ne se voient pas, un saut de volume au contact de l'os se verrait.
fn run(fill: [u64; TENTHS + 1], long_mm: u64, tear_mm: u64) -> u64 {
    let (long, far) = (long_mm.max(1), TENTHS as u64 * tear_mm);
    let part = (far / long).min(TENTHS as u64);
    let low = fill[part as usize];
    let next = fill.get(part as usize + 1).copied().unwrap_or(low);
    let rest = if next > low { far - part * long } else { 0 };
    low * long + (next.max(low) - low) * rest
}

/// Le plus petit de `from` à `most` qui suffise, si `enough` ne se dédit jamais ; sinon `most`.
fn least([from, most]: [u16; 2], enough: impl Fn(u16) -> bool) -> u16 {
    let (mut low, mut high) = (from, most.max(from));
    while low < high {
        let half = low + (high - low) / 2;
        if enough(half) {
            high = half;
        } else {
            low = half + 1;
        }
    }
    low
}

/// Seule façon de grandir, pour une bouchée neuve, remordue ou fondue. À chaque étape, la plus petite taille
/// qui donne le volume demandé ; si aucune ne suffit, la plus petite de celles qui donnent le plus, et l'on
/// passe à la suivante. Un palier est donc sauté, jamais arpenté.
fn grow(bite: &mut Mouthful, add_mm3: u64, to: &Bounds, order: [Grow; 3]) {
    let target = bite.mm3() + add_mm3;
    for step in order {
        if bite.mm3() >= target {
            return;
        }
        let (now, most) = (*step.size(bite), step.most(bite, to));
        let worth = |size: u16| step.with(bite, size).mm3();
        let wanted = target.min(worth(most));
        let found = least([now, most], |size| worth(size) >= wanted);
        // Un creux ou une largeur d'un millimètre de trop se voit dans les grammes : celui du dessous, et le
        // reste va à la maigreur.
        let over = worth(found) > target && found > now && !matches!(step, Grow::Long);
        let met = worth(found) >= target;
        *step.size(bite) = found - u16::from(over);
        if met {
            return;
        }
    }
}

// ---------------------------------------------------------------- lire la table

/// Un corps intact, à une place et dans un sens.
#[derive(Clone, Copy, Debug)]
struct Room {
    across_mm: i64,
    flesh_mm: i64,
    /// Part de la gueule le long de l'os, et en travers, en millièmes.
    along: i64,
    cross: i64,
}

impl Room {
    fn of(bone: &BoneFlesh, place: &Place) -> Self {
        let flesh = bone.near(place.along_pm, place.turn_pm);
        let across = bone.across_mm(place.along_pm, place.turn_pm);
        let (way, axis) = (place.way.map(i64::from), axis(bone, place.turn_pm));
        let long = (square(way) * square(axis)).isqrt();
        let (along, cross) = if long == 0 {
            (1_000, 1_000)
        } else {
            let along = (dot(way, axis).abs() * 1_000 / long).min(1_000);
            (along, (1_000_000 - along * along).isqrt())
        };
        Self {
            across_mm: i64::from(across.unwrap_or(1)).max(1),
            flesh_mm: flesh.map_or(0, |near| i64::from(near.flesh_mm)),
            along,
            cross,
        }
    }

    /// Largeur et longueur de l'empreinte. Le long de l'os, rien ne la borne.
    fn print(&self, mouth: &Mouth) -> [i64; 2] {
        let most = (self.across_mm * ACROSS_PM / 1_000).max(1);
        let alone = |size: u16, part: i64| {
            let size = i64::from(size).max(1);
            (most * 1_000)
                .checked_div(part)
                .map_or(size, |m| m.min(size))
        };
        let [wide, long] = [
            alone(mouth.jaw_mm, self.along),
            alone(mouth.mouth_mm, self.cross),
        ];
        // De biais, les deux prennent de la place en travers.
        let spread = (wide * self.along).pow(2) + (long * self.cross).pow(2);
        if spread <= (most * 1_000).pow(2) {
            return [wide, long];
        }
        let spread = spread.isqrt() + 1;
        [wide, long].map(|v| (v * most * 1_000 / spread).max(1))
    }

    /// Jusqu'où un creux s'élargit, mordu par une mâchoire de `jaw`.
    fn widest(&self, jaw: i64) -> i64 {
        let round = self.across_mm * PI_PM / 1_000 * WIDEST_TURN_PM / 1_000;
        let round = (round * 1_000).checked_div(self.along).unwrap_or(jaw);
        (jaw * WIDEST_JAW_PM / 1_000).min(round)
    }
}

/// La peau à ce tour, de la première place de l'os à la dernière.
fn line(bone: &BoneFlesh, turn_pm: u16) -> Option<[i64; 3]> {
    let skin = |place: usize| bone.near(bone.along_of(place), turn_pm);
    let first = (0..PLACES).find_map(skin)?;
    let last = (0..PLACES).rev().find_map(skin)?;
    let way = between(first.at_mm, last.at_mm);
    (way != [0; 3]).then_some(way)
}

/// La direction de l'os, lue sur sa peau à ce tour ou, à défaut, à un autre.
fn axis(bone: &BoneFlesh, turn_pm: u16) -> [i64; 3] {
    let all = std::iter::once(turn_pm).chain((0..SECTORS).map(turn_of));
    all.into_iter()
        .find_map(|turn| line(bone, turn))
        .unwrap_or_default()
}

fn turn_of(sector: usize) -> u16 {
    (sector * 1_000 / SECTORS) as u16
}

/// Ce qui sort de la peau au point `at`, longueur mille ; nul si la table n'en dit rien. Du milieu du corps vers
/// la table, d'équerre avec la pente de l'os. Un point rentré sous la table est au bout d'un os, où la peau
/// s'arrondit : il penche la direction vers lui, peu à peu. Un point au ras du tube ne la penche pas.
fn outward(bone: &BoneFlesh, along_pm: i16, turn_pm: u16, at: [i16; 3]) -> [i64; 3] {
    /// Le point compte en entier quand il est rentré d'un tiers de son écart.
    const SUNK: i64 = 3;
    let Some(here) = bone.near(along_pm, turn_pm) else {
        return [0; 3];
    };
    let ring: Vec<_> = (0..SECTORS)
        .filter_map(|sector| bone.near(along_pm, turn_of(sector)))
        .collect();
    let count = ring.len().max(1) as i64;
    let from_middle: [i64; 3] = std::array::from_fn(|i| {
        let sum: i64 = ring.iter().map(|near| i64::from(near.at_mm[i])).sum();
        i64::from(here.at_mm[i]) - sum / count
    });
    let slope = line(bone, turn_pm).unwrap_or_default();
    let out = scaled(aside(from_middle, slope), 1_000);
    let off = between(here.at_mm, at);
    // En millièmes de mm.
    let far = (square(off) * 1_000_000).isqrt().max(1);
    let sunk = (-dot(off, out) * SUNK).clamp(0, far);
    let thick = dot(from_middle, out) / 1_000;
    let round = |i: usize| i128::from(out[i] * thick * far + off[i] * 1_000 * sunk);
    scaled(std::array::from_fn(round), 1_000)
}

/// Ce qui reste de `v` d'équerre avec `from`, à un facteur près.
fn aside(v: [i64; 3], from: [i64; 3]) -> [i128; 3] {
    let (along, whole) = (i128::from(dot(v, from)), i128::from(square(from)).max(1));
    std::array::from_fn(|i| i128::from(v[i]) * whole - i128::from(from[i]) * along)
}

/// `dir` à plat sur la peau au point `at`, longueur 127. Droit dans la peau ou nul : le sens de l'os, à plat lui
/// aussi. Ce qui est déjà à plat, à l'arrondi près, ne bouge plus : la règle peut repasser sans rien tourner.
fn flat(bone: &BoneFlesh, along_pm: i16, turn_pm: u16, at: [i16; 3], dir: [i64; 3]) -> [i8; 3] {
    let out = outward(bone, along_pm, turn_pm, at);
    let long = (126 * 126..=128 * 128).contains(&square(dir));
    if long && dot(dir, out).pow(2) <= square(out) {
        return dir.map(|v| v.clamp(-127, 127) as i8);
    }
    // Au bout d'un os, son sens peut aussi être droit dans la peau : l'un des trois derniers ne l'est jamais.
    let ways = [dir, axis(bone, turn_pm), [0, 0, 1], [0, 1, 0], [1, 0, 0]];
    let on_skin = ways.into_iter().find_map(|dir| {
        let way = aside(dir, out);
        let size = way.iter().map(|v| v * v).sum::<i128>().isqrt();
        let whole = i128::from(square(dir).isqrt()) * i128::from(square(out)).max(1);
        (size > whole / 10).then_some(way)
    });
    scaled(on_skin.unwrap_or([0, 0, 1]), WAY).map(|v| v as i8)
}

/// Le même sens, à cette longueur, au plus proche.
fn scaled(way: [i128; 3], to: i128) -> [i64; 3] {
    // Le carré d'une longueur : mille fois plus fin, pour qu'un vecteur court garde son sens.
    let long = (way.iter().map(|v| v * v).sum::<i128>() * 1_000_000).isqrt();
    way.map(|v| {
        let twice = 2 * v * to * 1_000 + v.signum() * long;
        (twice / (2 * long.max(1))).clamp(-to, to) as i64
    })
}

/// Écart toléré à la peau ici, au carré.
fn slack(bone: &BoneFlesh, along_pm: i16, turn_pm: u16) -> i64 {
    let across = bone.across_mm(along_pm, turn_pm).map_or(0, i64::from);
    OFF_SKIN_MM.max(across / OFF_SKIN_PART).pow(2)
}

/// Le point de la table le plus proche.
fn spot_at(bone: &BoneFlesh, along_pm: i16, turn_pm: u16) -> &Spot {
    let place =
        (0..PLACES).min_by_key(|p| (i32::from(bone.along_of(*p)) - i32::from(along_pm)).abs());
    let wide = 1_000 / SECTORS as u32;
    let sector = (u32::from(turn_pm) + wide / 2) / wide;
    &bone.spots[place.unwrap_or(0)][sector as usize % SECTORS]
}

/// Les 40 points d'un os, dans l'ordre : place, secteur.
fn spots_of(bone: &BoneFlesh) -> impl Iterator<Item = (usize, usize, &Spot)> {
    let rows = bone.spots.iter().enumerate();
    rows.flat_map(|(p, row)| row.iter().enumerate().map(move |(s, spot)| (p, s, spot)))
}

fn between(from: [i16; 3], to: [i16; 3]) -> [i64; 3] {
    std::array::from_fn(|i| i64::from(to[i]) - i64::from(from[i]))
}

fn dot(a: [i64; 3], b: [i64; 3]) -> i64 {
    a.iter().zip(b).map(|(a, b)| a * b).sum()
}

fn square(a: [i64; 3]) -> i64 {
    dot(a, a)
}

/// Racine cubique entière, par défaut. Jamais `f64::cbrt` : les mêmes grammes partout.
pub fn cube_root(of: u128) -> u64 {
    let (mut low, mut high) = (0u128, 1u128 << 42);
    while high - low > 1 {
        let half = (low + high) / 2;
        if half * half * half <= of {
            low = half;
        } else {
            high = half;
        }
    }
    low as u64
}

// ---------------------------------------------------------------- la chair d'une carcasse

/// Ce que `Hunt` garde à côté d'une carcasse.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Flesh {
    /// Pas écoulés depuis la mort.
    pub(super) age: u32,
    /// Grammes à la mort.
    start_g: u64,
    /// Change à chaque fois que la liste ou la maigreur change.
    pub(super) count: u32,
    /// Flanc posé : rang dans la table.
    side: usize,
    mouthfuls: Vec<Mouthful>,
    meat: Option<Meat>,
}

/// La chair, os par os.
#[derive(Clone, Debug, PartialEq, Eq)]
struct Meat {
    table: Arc<FleshTable>,
    whole_g: Vec<u64>,
    left_g: Vec<u64>,
    lean_pm: Vec<u16>,
}

/// Ce qu'une prise qui cède a pris.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) struct Taken {
    pub grams: u64,
    /// La bouchée sous la gueule, s'il y en a une.
    pub rank: Option<u8>,
    /// Sa lanière.
    pub torn_mm: u16,
}

impl Meat {
    /// Les grammes répartis au prorata de la chair ; leur somme tombe juste.
    fn new(table: Arc<FleshTable>, grams: u64) -> Self {
        let total = u128::from(table.flesh_cm3()).max(1);
        let (mut seen, mut given) = (0, 0);
        let whole_g: Vec<u64> = (table.bones.iter())
            .map(|bone| {
                seen += u128::from(bone.flesh_cm3);
                let until = (u128::from(grams) * seen / total) as u64;
                let own = until - given;
                given = until;
                own
            })
            .collect();
        let lean = if grams == 0 { 1_000 } else { 0 };
        Self {
            left_g: whole_g.clone(),
            lean_pm: vec![lean; whole_g.len()],
            whole_g,
            table,
        }
    }

    fn touch(&self, a: usize, b: usize) -> bool {
        let parent =
            |one: usize, two: usize| self.table.bones[one].parent.map(usize::from) == Some(two);
        parent(a, b) || parent(b, a)
    }

    /// Tous les os, du plus proche de celui-ci au plus lointain, de proche en proche.
    fn spread_from(&self, bone: usize) -> Vec<usize> {
        let mut order = vec![bone];
        let mut next = 0;
        while let Some(&here) = order.get(next) {
            let more = (0..self.left_g.len()).filter(|b| self.touch(here, *b));
            let more: Vec<_> = more.filter(|b| !order.contains(b)).collect();
            order.extend(more);
            next += 1;
        }
        order
    }

    /// Cet os et ses voisins, à travers ceux qui n'ont pas de chair.
    fn beside(&self, bone: usize) -> Vec<bool> {
        let mut near = vec![false; self.left_g.len()];
        let mut open = vec![bone];
        near[bone] = true;
        while let Some(here) = open.pop() {
            for other in 0..near.len() {
                if !near[other] && self.touch(here, other) {
                    near[other] = true;
                    if self.table.bones[other].flesh_cm3 == 0 {
                        open.push(other);
                    }
                }
            }
        }
        near
    }

    /// Retire des grammes à cet os, puis de proche en proche. Rend ce qui vient de lui, et le tout.
    fn take(&mut self, bone: usize, grams: u64) -> [u64; 2] {
        let (mut wanted, mut own) = (grams, 0);
        for other in self.spread_from(bone) {
            let part = self.left_g[other].min(wanted);
            self.left_g[other] -= part;
            wanted -= part;
            if other == bone {
                own = part;
            }
        }
        [own, grams - wanted]
    }

    fn left(&self) -> u64 {
        self.left_g.iter().sum()
    }

    /// Le volume que valent ces grammes : un seul rapport par carcasse.
    fn mm3(&self, grams: u64, start_g: u64) -> u64 {
        let whole = u128::from(self.table.flesh_cm3()) * 1_000;
        (u128::from(grams) * whole / u128::from(start_g.max(1))) as u64
    }

    /// La part de la chair hors des creux qui est partie. Jamais en arrière.
    fn thin(&mut self, mouthfuls: &[Mouthful], start_g: u64) {
        let left = self.left();
        for (rank, bone) in self.table.bones.iter().enumerate() {
            let (whole_g, left_g) = (self.whole_g[rank], self.left_g[rank]);
            let lean = if left == 0 || (whole_g > 0 && left_g == 0) {
                1_000
            } else if whole_g == 0 {
                // Aucun gramme à lui : il suit la carcasse entière.
                (u128::from(start_g - left) * 1_000 / u128::from(start_g.max(1))) as u64
            } else {
                let whole = u64::from(bone.flesh_cm3) * 1_000;
                let here = mouthfuls
                    .iter()
                    .filter(|m| usize::from(m.place.bone) == rank);
                let dug = here.map(Mouthful::mm3).sum::<u64>().min(whole);
                let gone = self.mm3(whole_g - left_g, start_g).saturating_sub(dug);
                (gone * 1_000).checked_div(whole - dug).unwrap_or(0)
            };
            let lean = lean.min(1_000) as u16;
            self.lean_pm[rank] = self.lean_pm[rank].max(lean);
        }
    }
}

impl Flesh {
    pub(super) fn new(side: i8, grams: u64, table: Option<Arc<FleshTable>>) -> Self {
        Self {
            age: 0,
            start_g: grams,
            count: 0,
            side: flank(side),
            mouthfuls: Vec::new(),
            meat: table.map(|table| Meat::new(table, grams)),
        }
    }

    /// La table est arrivée après la mort. Vrai si elle sert.
    pub(super) fn learn(&mut self, table: &Arc<FleshTable>) -> bool {
        let new = self.meat.is_none();
        if new {
            self.meat = Some(Meat::new(table.clone(), self.start_g));
        }
        new
    }

    /// Les bouchées, chacune à son rang, de 0 à 23.
    pub fn mouthfuls(&self) -> &[Mouthful] {
        &self.mouthfuls
    }

    /// Par os, de 0 à 1000 ; vide tant que l'espèce n'a pas de table.
    pub fn lean_pm(&self) -> &[u16] {
        self.meat.as_ref().map_or(&[], |meat| &meat.lean_pm)
    }

    /// Par os, ce qui reste et ce qu'il avait à la mort.
    pub fn bone_g(&self, bone: usize) -> Option<[u64; 2]> {
        let meat = self.meat.as_ref()?;
        Some([*meat.left_g.get(bone)?, *meat.whole_g.get(bone)?])
    }

    pub fn age(&self) -> u32 {
        self.age
    }

    pub fn start_g(&self) -> u64 {
        self.start_g
    }

    /// Le compteur : la liste a changé quand il a bougé. Unique pour tout `Hunt`, il ne fait que croître.
    pub fn count(&self) -> u32 {
        self.count
    }

    pub(super) fn table(&self) -> Option<&FleshTable> {
        self.meat.as_ref().map(|meat| &*meat.table)
    }

    fn bone(&self, rank: u8) -> Option<&BoneFlesh> {
        self.table()?.bones.get(usize::from(rank))
    }

    /// Cette place tient-elle, sur la peau que donne la table ? La rend avec un sens à plat sur cette peau.
    pub(super) fn checked(&self, place: Place) -> Option<Place> {
        let bone = self.bone(place.bone)?;
        let [low, high] = bone.along_pm;
        if !(low..=high).contains(&place.along_pm) || place.turn_pm >= 1_000 {
            return None;
        }
        let near = bone.near(place.along_pm, place.turn_pm)?;
        let far = square(between(near.at_mm, place.at_mm));
        if far > slack(bone, place.along_pm, place.turn_pm) {
            return None;
        }
        let way = place.way.map(i64::from);
        let way = flat(bone, place.along_pm, place.turn_pm, place.at_mm, way);
        Some(Place { way, ..place })
    }

    /// L'empreinte que pose cette gueule ici, bornée par l'os (règle 5), au creux que donne l'ouverture, sans
    /// lanière ni numéro de prise. **Le seul endroit qui la mesure** : la prise la dit, la bouchée neuve et la
    /// marque la laissent, les grammes la pèsent.
    pub(super) fn print(&self, place: &Place, mouth: &Mouth) -> Option<Mouthful> {
        let room = Room::of(self.bone(place.bone)?, place);
        let [wide, long] = room.print(mouth);
        Some(Mouthful {
            place: *place,
            wide_mm: wide as u16,
            long_mm: long as u16,
            tear_mm: 0,
            deep_mm: room.flesh_mm.min(mouth.gape_mm.into()) as u16,
            mouth: mouth.shape,
            layer: Layer::Skin,
            grip_no: 0,
            flesh_mm: room.flesh_mm as u16,
            most_tear_mm: 0,
        })
    }

    /// Le sens où la tête tire de cette empreinte neuve une lanière de `tear_mm`, et ce que la peau en porte.
    /// Une à deux millisecondes : jamais pendant la recherche d'une place. Rien sans lanière voulue.
    fn strip(&self, print: &Mouthful, tear_mm: u16) -> Option<Strip> {
        let table = self.table().filter(|_| tear_mm > 0)?;
        let grip = carrion::Grip {
            bone: print.place.bone.into(),
            at_mm: print.place.at_mm,
            way: print.place.way,
            long_mm: print.long_mm,
            tear_mm,
        };
        Some(table.strip(grip, if self.side == 0 { -1 } else { 1 }))
    }

    /// Cette place, une fois choisie : sur de la peau neuve, la tête cède vers l'os, de 40° au plus, pour que sa
    /// lanière tienne sur le corps. Dans un creux ouvert, la gueule garde son sens, et le creux le sien. Le sens
    /// rendu est à plat comme celui de [`Flesh::checked`], qui n'y change donc plus rien.
    pub(super) fn yielded(&self, place: Place, mouth: &Mouth) -> Place {
        if self.under(place.at_mm, |_| false).is_some() {
            return place;
        }
        let print = self.print(&place, mouth);
        let strip = print.and_then(|print| self.strip(&print, wanted_mm(&print, mouth)));
        let (Some(strip), Some(bone)) = (strip, self.bone(place.bone)) else {
            return place;
        };
        let way = strip.way.map(i64::from);
        let way = flat(bone, place.along_pm, place.turn_pm, place.at_mm, way);
        Place { way, ..place }
    }

    /// La lanière que la peau porte dans le sens de cette empreinte neuve, sans plus tourner : la tête a déjà
    /// cédé, et elle tire. La table, elle, peut vouloir tourner encore, et ne dit alors pas ce que porte ce
    /// sens-ci : on lui en demande moins, par moitiés, et l'on garde la plus longue qu'elle laisse droite.
    fn torn_mm(&self, print: &Mouthful, mouth: &Mouth) -> u16 {
        /// À un huitième près.
        const HALVES: u32 = 3;
        let Some(first) = self.strip(print, wanted_mm(print, mouth)) else {
            return 0;
        };
        if first.way == print.place.way {
            return first.tear_mm;
        }
        let (mut low, mut high) = (0, first.tear_mm);
        for _ in 0..HALVES {
            let half = low + (high - low) / 2;
            match self.strip(print, half) {
                Some(strip) if strip.way == print.place.way => low = strip.tear_mm.max(low),
                _ => high = half,
            }
        }
        low
    }

    /// Les bornes de ce creux, mordu par une mâchoire de `jaw`. Sa lanière garde celle de sa première prise.
    fn bounds(&self, bite: &Mouthful, jaw: u16) -> Option<Bounds> {
        let room = Room::of(self.bone(bite.place.bone)?, &bite.place);
        Some(Bounds {
            deep: room.flesh_mm,
            tear: bite.most_tear_mm.into(),
            wide: room.widest(jaw.max(bite.wide_mm).into()),
        })
    }

    fn is_full(&self, bite: &Mouthful, mouth: &Mouth) -> bool {
        self.bounds(bite, mouth.jaw_mm)
            .is_none_or(|to| to.are_met(bite))
    }

    /// Les creux où tombe ce point.
    fn open_at(&self, at: [i16; 3]) -> impl Iterator<Item = (usize, &Mouthful)> {
        let all = self.mouthfuls.iter().enumerate();
        all.filter(move |(_, bite)| !bite.is_mark() && bite.holds(at))
    }

    /// Celui où l'on mordrait : d'abord un qui peut encore grandir, puis le plus proche. Jamais celui d'un os
    /// vidé, que plus aucun gramme ne peut creuser.
    fn under(&self, at: [i16; 3], full: impl Fn(usize) -> bool) -> Option<usize> {
        let fed = |bite: &Mouthful| {
            let meat = self.meat.as_ref();
            meat.is_some_and(|meat| meat.left_g[usize::from(bite.place.bone)] > 0)
        };
        let here = self.open_at(at).filter(|(_, bite)| fed(bite));
        here.map(|(rank, bite)| (full(rank), square(between(bite.place.at_mm, at)), rank))
            .min()
            .map(|(.., rank)| rank)
    }

    /// Ce qu'il y a sous les dents ici, même au fond du creux d'un os vidé, et si c'est de la peau épaisse.
    pub(super) fn cover(&self, place: &Place) -> (Layer, bool) {
        let near = |bite: &Mouthful| square(between(bite.place.at_mm, place.at_mm));
        let open = self.open_at(place.at_mm);
        let open = open.min_by_key(|(rank, bite)| (near(bite), *rank));
        let layer = open.map_or(Layer::Skin, |(_, bite)| bite.layer);
        let thick = self.bone(place.bone).is_some_and(|bone| bone.thick);
        (layer, layer == Layer::Skin && thick)
    }

    /// Règle 8.
    pub(super) fn tugs(&self, layer: Layer, thick: bool, mouthful_g: u64) -> u8 {
        let skin = match (layer, thick) {
            (Layer::Flesh | Layer::Bone, _) => TUGS[0],
            (Layer::Skin, false) => TUGS[1],
            (Layer::Skin, true) => TUGS[2],
        };
        let slight = mouthful_g.saturating_mul(SLIGHT) < self.start_g;
        (skin + u8::from(slight)).min(MOST_TUGS)
    }

    /// De la peau quelque part : une gueule y trouve toujours une place.
    pub(super) fn has_skin(&self) -> bool {
        let bones = self.table().into_iter().flat_map(|table| &table.bones);
        bones.flat_map(spots_of).any(|(.., spot)| spot.has_skin)
    }

    /// La place que la gueule peut prendre, la plus proche de celle-ci (annexe, § 3, point 1).
    pub(super) fn slide(&self, place: Place, mouth: &Mouth) -> Option<Place> {
        let place = self.checked(place)?;
        let meat = self.meat.as_ref()?;
        let full = self.full(mouth);
        let free = |at: [i16; 3]| self.is_free(at, &full);
        let (own, bone) = (usize::from(place.bone), self.bone(place.bone)?);
        let down = spot_at(bone, place.along_pm, place.turn_pm).grounded[self.side];
        let here = meat.left_g[own] > 0 && !down;
        let flesh = bone.near(place.along_pm, place.turn_pm)?.flesh_mm;
        if here && flesh > 0 && free(place.at_mm) {
            return Some(place);
        }
        let beside = meat.beside(own);
        let up = |spot: &Spot| !spot.grounded[self.side];
        let bare = |b: usize, spot: &Spot| meat.left_g[b] > 0 && up(spot) && spot.flesh_mm > 0;
        let near = |ok: &dyn Fn(usize, &Spot) -> bool| {
            self.pick(ok, |_, spot| square(between(place.at_mm, spot.at_mm)))
        };
        // Un os qui a encore des grammes se mord toujours, même couvert de creux. À la fin, il peut n'en
        // rester qu'à un os sans point libre : ses voisins les donnent.
        let found = near(&|b, spot| beside[b] && bare(b, spot) && free(spot.at_mm));
        if found.is_none() && here {
            return Some(place);
        }
        let (b, p, s) = found
            .or_else(|| near(&|b, spot| b == own && bare(b, spot)))
            .or_else(|| near(&|b, spot| beside[b] && bare(b, spot)))
            .or_else(|| near(&|b, spot| bare(b, spot) && free(spot.at_mm)))
            .or_else(|| near(&|b, spot| bare(b, spot)))
            .or_else(|| near(&|_, spot| up(spot)))
            .or_else(|| near(&|_, _| true))?;
        Some(self.spot_place(b, p, s, place.way.map(i64::from)))
    }

    /// La plus charnue du côté de `toward`, direction du mangeur dans le repère du repos (annexe, § 5).
    pub(super) fn fattest(&self, toward: [i64; 3], mouth: &Mouth) -> Option<Place> {
        let meat = self.meat.as_ref()?;
        let full = self.full(mouth);
        let all = || meat.table.bones.iter().flat_map(spots_of);
        let skin = || all().filter(|(.., spot)| spot.has_skin);
        let count = skin().count().max(1) as i64;
        let mid: [i64; 3] = std::array::from_fn(|i| {
            skin()
                .map(|(.., spot)| i64::from(spot.at_mm[i]))
                .sum::<i64>()
                / count
        });
        let sided = |spot: &Spot| {
            let off = std::array::from_fn(|i| i64::from(spot.at_mm[i]) - mid[i]);
            dot(off, toward) >= 0
        };
        let up = |spot: &Spot| !spot.grounded[self.side];
        let bare = |b: usize, spot: &Spot| meat.left_g[b] > 0 && up(spot) && spot.flesh_mm > 0;
        let fat =
            |ok: &dyn Fn(usize, &Spot) -> bool| self.pick(ok, |_, spot| -i64::from(spot.flesh_mm));
        let free = |spot: &Spot| self.is_free(spot.at_mm, &full);
        let (b, p, s) = fat(&|b, spot| bare(b, spot) && sided(spot) && free(spot))
            .or_else(|| fat(&|b, spot| bare(b, spot) && free(spot)))
            .or_else(|| fat(&|b, spot| bare(b, spot) && sided(spot)))
            .or_else(|| fat(&|b, spot| bare(b, spot)))
            .or_else(|| fat(&|_, spot| up(spot)))
            .or_else(|| fat(&|_, _| true))?;
        Some(self.spot_place(b, p, s, toward.map(|v| -v)))
    }

    fn full(&self, mouth: &Mouth) -> Vec<bool> {
        let all = self.mouthfuls.iter();
        all.map(|bite| !bite.is_mark() && self.is_full(bite, mouth))
            .collect()
    }

    /// Une prise ici changerait un creux, ou en ferait un.
    fn is_free(&self, at: [i16; 3], full: &[bool]) -> bool {
        let here = self.under(at, |rank| full[rank]);
        here.is_none_or(|rank| !full[rank])
    }

    /// Le point de la table qui convient et vaut le moins ; à égalité, le plus petit os, puis le plus petit
    /// point.
    fn pick(
        &self,
        ok: &dyn Fn(usize, &Spot) -> bool,
        cost: impl Fn(usize, &Spot) -> i64,
    ) -> Option<(usize, usize, usize)> {
        let bones = self.table()?.bones.iter().enumerate();
        let all =
            bones.flat_map(|(b, bone)| spots_of(bone).map(move |(p, s, spot)| (b, p, s, spot)));
        all.filter(|(b, .., spot)| spot.has_skin && ok(*b, spot))
            .map(|(b, p, s, spot)| (cost(b, spot), b, p, s))
            .min()
            .map(|(_, b, p, s)| (b, p, s))
    }

    fn spot_place(&self, rank: usize, place: usize, sector: usize, way: [i64; 3]) -> Place {
        let bones = self.table().map(|table| &table.bones);
        let Some(bone) = bones.and_then(|bones| bones.get(rank)) else {
            return Place::default();
        };
        let (along_pm, turn_pm) = (bone.along_of(place), turn_of(sector));
        let at_mm = bone.spots[place][sector].at_mm;
        Place {
            bone: rank as u8,
            along_pm,
            turn_pm,
            at_mm,
            way: flat(bone, along_pm, turn_pm, at_mm, way),
        }
    }

    /// La prise cède : les grammes partent, un creux grandit, les os maigrissent.
    pub(super) fn yield_to(
        &mut self,
        place: &Place,
        mouth: &Mouth,
        grams: u64,
        grip_no: u32,
    ) -> Option<Taken> {
        let full = self.full(mouth);
        let under = self.under(place.at_mm, |rank| full[rank]);
        // Le creux d'un os voisin peut passer sous les dents : c'est à cet os que l'on mange.
        let bone = under.map_or(place.bone, |rank| self.mouthfuls[rank].place.bone);
        let meat = self.meat.as_mut()?;
        let [own, grams] = meat.take(usize::from(bone), grams);
        let mm3 = meat.mm3(own, self.start_g);
        let rank = match under {
            Some(rank) => {
                let mut bite = self.mouthfuls[rank];
                let to = self.bounds(&bite, mouth.jaw_mm)?;
                grow(&mut bite, mm3, &to, AGAIN);
                if bite != self.mouthfuls[rank] {
                    bite.grip_no = grip_no;
                    self.mouthfuls[rank] = Self::layered(bite);
                }
                Some(rank)
            }
            None => self
                .fresh(place, mouth, mm3, grip_no)
                .and_then(|bite| self.keep(bite)),
        };
        if let Some(meat) = &mut self.meat {
            meat.thin(&self.mouthfuls, self.start_g);
        }
        // Un autre a pu passer avant, avec une plus longue lanière.
        let own = [mouth.jaw_mm, mouth.mouth_mm].map(i64::from);
        let torn = |bite: &Mouthful| strip_mm(bite, mouth.shape, own).min(bite.tear_mm.into());
        Some(Taken {
            grams,
            rank: rank.map(|rank| rank as u8),
            torn_mm: rank.map_or(0, |rank| torn(&self.mouthfuls[rank]) as u16),
        })
    }

    /// Une bouchée neuve ; rien s'il n'y a pas de chair sous la peau.
    fn fresh(&self, place: &Place, mouth: &Mouth, mm3: u64, grip_no: u32) -> Option<Mouthful> {
        let mut bite = self.print(place, mouth)?;
        if bite.deep_mm == 0 || mm3 == 0 {
            return None;
        }
        bite.grip_no = grip_no;
        bite.most_tear_mm = self.torn_mm(&bite, mouth);
        if bite.mm3() > mm3 {
            let whole = u64::from(bite.deep_mm);
            bite.deep_mm = (whole * mm3 / bite.mm3()).max(1) as u16;
        } else {
            let to = self.bounds(&bite, mouth.jaw_mm)?;
            let add = mm3 - bite.mm3();
            grow(&mut bite, add, &to, FRESH);
        }
        Some(Self::layered(bite))
    }

    fn layered(bite: Mouthful) -> Mouthful {
        let layer = match bite.deep_mm {
            0 => Layer::Skin,
            deep if deep >= bite.flesh_mm => Layer::Bone,
            _ => Layer::Flesh,
        };
        Mouthful { layer, ..bite }
    }

    /// Lui trouve une case, et rend son rang. Pleine, la liste perd sa plus ancienne marque de dents ; sans
    /// marque, deux vraies bouchées se fondent.
    fn keep(&mut self, bite: Mouthful) -> Option<usize> {
        if self.mouthfuls.len() < MOST_MOUTHFULS {
            self.mouthfuls.push(bite);
            return Some(self.mouthfuls.len() - 1);
        }
        let marks = self.mouthfuls.iter().enumerate();
        let oldest = marks.filter(|(_, m)| m.is_mark());
        let oldest = oldest.min_by_key(|(_, m)| m.grip_no).map(|(rank, _)| rank);
        let rank = oldest.or_else(|| self.fuse())?;
        self.mouthfuls[rank] = bite;
        Some(rank)
    }

    /// Fond les deux bouchées les plus proches, sur le même os et à moins d'un quart de tour si l'on peut.
    /// Rend la case libérée.
    fn fuse(&mut self) -> Option<usize> {
        let all = &self.mouthfuls;
        let pairs = (0..all.len()).flat_map(|i| (i + 1..all.len()).map(move |j| (i, j)));
        let nearest = pairs.min_by_key(|(i, j)| {
            let [a, b] = [all[*i].place, all[*j].place];
            let turn = a.turn_pm.abs_diff(b.turn_pm);
            let alike = a.bone == b.bone && turn.min(1_000 - turn) < FUSE_TURN;
            (!alike, square(between(a.at_mm, b.at_mm)), *i, *j)
        });
        let (i, j) = nearest?;
        let (one, two) = (all[i], all[j]);
        let (mut heavy, light) = if two.mm3() > one.mm3() {
            (two, one)
        } else {
            (one, two)
        };
        if let Some(to) = self.bounds(&heavy, light.wide_mm) {
            grow(&mut heavy, light.mm3(), &to, AGAIN);
        }
        heavy.grip_no = one.grip_no.max(two.grip_no);
        self.mouthfuls[i] = Self::layered(heavy);
        Some(j)
    }

    /// La prise a lâché : les dents seules. Liste pleine, la marque n'est pas gardée.
    pub(super) fn mark(&mut self, place: &Place, mouth: &Mouth, grip_no: u32) -> Option<u8> {
        if self.mouthfuls.len() >= MOST_MOUTHFULS {
            return None;
        }
        let print = self.print(place, mouth)?;
        self.mouthfuls.push(Mouthful {
            deep_mm: 0,
            grip_no,
            ..print
        });
        Some((self.mouthfuls.len() - 1) as u8)
    }
}

/// La plus longue lanière qu'une gueule de cette forme, cette mâchoire et cette longueur tire de ce creux. Un
/// creux plus grand qu'elle n'allonge pas la sienne. Le trou n'en a pas, même remordu par une autre gueule.
fn strip_mm(bite: &Mouthful, shape: MouthShape, [jaw, long]: [i64; 2]) -> i64 {
    if MouthShape::Hole == shape || MouthShape::Hole == bite.mouth {
        return 0;
    }
    let whole = long * STRIP_PM[usize::from(shape.code())] / 1_000;
    let whole = whole.min(STRIP_WIDES * jaw.min(bite.wide_mm.into()));
    (whole - long.min(bite.long_mm.into())).max(0)
}

/// Celle que cette gueule voudrait tirer de sa propre empreinte, neuve, avant que la peau la borne.
fn wanted_mm(print: &Mouthful, mouth: &Mouth) -> u16 {
    let own = [mouth.jaw_mm, mouth.mouth_mm].map(i64::from);
    strip_mm(print, mouth.shape, own).min(u16::MAX.into()) as u16
}

/// Le facteur d'une empreinte de ce volume, pour un mangeur de cette masse, en millièmes : rapporté à la
/// médiane, puis racine cubique, puis bornes.
pub fn factor_pm(mm3: u64, mass_g: u64) -> u64 {
    let over = u128::from(mass_g.max(1)) * u128::from(MEDIAN_MM3);
    let ratio = u128::from(mm3) * 1_000 * 1_000_000_000 / over;
    cube_root(ratio).clamp(FACTOR_PM[0], FACTOR_PM[1])
}

/// Le facteur d'une bouche que le corps ne borne pas : celui dont la médiane des mangeurs de chair vaut 1.
pub fn bare_factor_pm(mouth: &Mouth, mass_g: u64) -> u64 {
    let print = FILL_PM[usize::from(mouth.shape.code())][0];
    let [jaw, long, gape] = [mouth.jaw_mm, mouth.mouth_mm, mouth.gape_mm].map(u64::from);
    factor_pm(jaw * gape * long * print / 1_000, mass_g)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::Rng;

    const SHAPES: [MouthShape; 5] = [
        MouthShape::Crescent,
        MouthShape::Furrow,
        MouthShape::Incisors,
        MouthShape::Notch,
        MouthShape::Hole,
    ];

    #[test]
    fn a_cube_root_is_whole_and_exact() {
        for root in [0u128, 1, 2, 999, 1_000, 2_097_151, 4_000_000_000] {
            let cube = root.pow(3);
            assert_eq!(u128::from(cube_root(cube)), root);
            assert_eq!(
                u128::from(cube_root(cube + 1)),
                root + u128::from(root == 0)
            );
            if root > 1 {
                assert_eq!(u128::from(cube_root(cube - 1)), root - 1);
            }
        }
    }

    /// Un creux qui montre plus que ses grammes ne regonfle pas l'os.
    #[test]
    fn leanness_never_goes_back() {
        let table = Arc::new(creature_core::carrion::three_bones());
        let mut meat = Meat::new(table, 69_600);
        meat.take(0, 31_000);
        meat.thin(&[], 69_600);
        assert_eq!(meat.lean_pm[0], 500);
        let big = Mouthful {
            wide_mm: 900,
            long_mm: 900,
            deep_mm: 76,
            ..bite(MouthShape::Crescent)
        };
        meat.thin(&[big], 69_600);
        assert_eq!(meat.lean_pm[0], 500);
    }

    fn bite(mouth: MouthShape) -> Mouthful {
        Mouthful {
            place: Place::default(),
            wide_mm: 90,
            long_mm: 160,
            tear_mm: 0,
            deep_mm: 30,
            mouth,
            layer: Layer::Flesh,
            grip_no: 1,
            flesh_mm: 76,
            most_tear_mm: 0,
        }
    }

    /// Pour toute table qui ne descend pas, paliers compris : une lanière plus longue ne vaut jamais moins, et
    /// celle que l'on trouve est la plus courte qui suffise, ou qui vaille le plus.
    #[test]
    fn a_strip_never_loses_by_growing_nor_stops_on_a_step() {
        let mut rng = Rng::new(54);
        let mut steps = 0;
        let drawn = (0..400).map(|_| {
            let mut last = 100;
            // Une fois sur trois, un palier.
            std::array::from_fn(|_| {
                last += u64::from(rng.below(3).min(1) * rng.below(80));
                last
            })
        });
        let tables: Vec<[u64; TENTHS + 1]> = drawn.chain(FILL_PM).collect();
        for fill in tables {
            steps += u32::from(fill.windows(2).any(|two| two[0] == two[1]));
            let long = 1 + rng.below(400) as u16;
            let most = 3 * long;
            let run = |tear: u16| run(fill, long.into(), tear.into());
            let worth: Vec<u64> = (0..=most).map(run).collect();
            assert!(worth.is_sorted(), "{fill:?}");
            assert_eq!(worth[0], fill[0] * u64::from(long));
            assert_eq!(worth[usize::from(2 * long)], fill[TENTHS] * u64::from(long));
            for _ in 0..40 {
                let from = rng.below(u32::from(long) + 1) as u16;
                let cap = from + rng.below(u32::from(most - from) + 1) as u16;
                let wanted = u64::from(rng.below(900)) * u64::from(long);
                let wanted = wanted.min(worth[usize::from(cap)]);
                let found = least([from, cap], |tear| run(tear) >= wanted);
                let first = (from..=cap).find(|t| worth[usize::from(*t)] >= wanted);
                assert_eq!(Some(found), first, "{fill:?} {long} {from} {cap}");
            }
        }
        assert!(steps > 100);
    }

    /// Chaque forme, mordue et remordue au même endroit, va au bout de ce qu'elle peut et n'attend jamais sur
    /// un palier : tant qu'il reste de la place, son volume grandit.
    #[test]
    fn no_mouthful_is_stuck_before_it_is_full() {
        for mouth in SHAPES {
            for order in [FRESH, AGAIN] {
                let mut bite = bite(mouth);
                let strip = STRIP_PM[usize::from(mouth.code())] - 1_000;
                let to = Bounds {
                    deep: 76,
                    tear: 160 * strip / 1_000,
                    wide: 120,
                };
                let mut grips = 0;
                while !to.are_met(&bite) {
                    let before = bite.mm3();
                    grow(&mut bite, 200_000, &to, order);
                    assert!(bite.mm3() > before, "{mouth:?} {bite:?}");
                    // Au plus un millimètre de lanière de trop, au plus raide de la table.
                    let slab = u64::from(bite.wide_mm) * u64::from(bite.deep_mm);
                    assert!(bite.mm3() <= before + 200_000 + 2 * slab);
                    grips += 1;
                }
                assert!(grips < 20 && bite.deep_mm == 76);
                assert!(i64::from(bite.tear_mm) <= to.tear && bite.wide_mm <= 120);
            }
        }
    }
}
