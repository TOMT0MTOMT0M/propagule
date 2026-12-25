//! La faune d'une partie (spec 012) : des corps tirés d'une graine, en entiers.
//!
//! Une **esquisse** ([`Sketch`]) tire chaque trait du corps à part : tronc, paires de membres et
//! leur rôle, port, avant du corps ([`Front`]), queue, pièces, organes. Un seul trait est exagéré
//! ([`Accent`]). Le tronc, l'avant et le gréement des voiles ([`Rig`]) tournent avec la graine :
//! deux graines qui se suivent n'ont ni le même tronc ni le même avant.
//! L'esquisse se déplie en recette, puis [`Capabilities`] juge : ce qui ne tient pas debout, ne
//! va nulle part ou ne remplit pas son rôle est rejeté, et l'on retire ([`TRIES`] fois au plus).
//!
//! Fonctions pures : même graine, mêmes octets. Toutes les constantes sont à régler.

use crate::families;
pub use crate::fronts::Front;
use crate::fronts::{sprouts, MAST, MAST_EYES, STALK};
use crate::samples::{muscle, rebuilt, Build, Draft};
use creature_core::capabilities::Flight;
use creature_core::tissue::{Claws, Foot, Joint, Organ, OrganKind, Tissue, Veil, VeilKind};
use creature_core::{
    Body, Capabilities, Diet, Layout, Part, PartKind, PlacedSegment, Recipe, RecipeError, Segment,
    SegmentKind, SplitMix64,
};

/// Essais avant le repli sur un plan sûr.
pub const TRIES: u32 = 32;
/// Premiers essais, qui gardent le tronc et l'avant dus à la graine ; ensuite, tout se tire.
const HELD: u32 = 24;
/// Écart de masse permis autour de la cible, en %.
const MASS_SWING_PC: u64 = 20;
/// Rayon de référence du tronc, en mm, avant la mise à l'échelle : ordinaire, puis porté par des
/// voiles, dont les rayons ont une épaisseur fixe.
const GIRTH: i32 = 120;
const WINGED_GIRTH: i32 = 64;
/// L'Aplomb est bien plus massif sous ses voiles que le corps volant du joueur.
const SKY_GIRTH: i32 = 84;
/// Au-delà, des voiles ne portent plus rien de crédible.
const WINGED_MASS_G: u64 = 30_000;
/// Une bête va quelque part si elle court ou nage au moins à cette vitesse.
const LEAST_RUN: u64 = 500;
const LEAST_SWIM: u64 = 400;
/// Largeur des bornes de pointe ramenées dans la plage atteignable, en mm/s.
const LEAST_WINDOW: u64 = 1_500;
/// La même pour la Coureuse, plus serrée : elle ne doit pas passer la pointe que la règle lui accorde.
const RUNNER_WINDOW: u64 = 900;
/// Finesse d'un Aplomb, corps compris, en millièmes.
const LEAST_SOAR_PM: u64 = 5_000;
/// Envergure d'un Aplomb : il doit passer entre les arbres de la rive.
const WIDEST_SKY_MM: i32 = 5_600;

/// Corne d'une pointe, en mm : elle dit aussi qu'un lobe est une pointe ([`crate::species`]).
pub(crate) const SPIKE_HORN_MM: u8 = 3;

const AXIS: SegmentKind = SegmentKind::Axis;
const LIMB: SegmentKind = SegmentKind::Limb;

/// Genres de chasseurs ; mêmes codes que `core_sim::shore::Kind`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum HunterKind {
    /// La Coureuse : haute sur pattes.
    Runner = 0,
    /// L'Affût : bas et large.
    Ambush = 1,
    /// L'Aplomb : vient d'en haut, porté par des voiles.
    Sky = 2,
}

impl HunterKind {
    pub const ALL: [Self; 3] = [Self::Runner, Self::Ambush, Self::Sky];

    pub fn from_code(code: u8) -> Option<Self> {
        Self::ALL.get(usize::from(code)).copied()
    }

    /// Masse autour de laquelle on tire : celle du chasseur fixe de [`families`].
    fn mass_g(self) -> u64 {
        match self {
            Self::Runner => 37_700,
            Self::Ambush => 51_400,
            Self::Sky => 37_000,
        }
    }

    /// Pointes qu'un corps tiré de ce genre atteint, en mm/s.
    pub fn pace(self) -> (u64, u64) {
        match self {
            Self::Runner => (5_000, 13_000),
            Self::Ambush => (4_500, 8_500),
            Self::Sky => (4_500, 10_000),
        }
    }

    /// Des bornes qui débordent de [`Self::pace`] y sont ramenées, larges d'au moins
    /// [`LEAST_WINDOW`] ([`RUNNER_WINDOW`] pour la Coureuse) ; les autres ne bougent pas.
    fn within_reach(self, min: u64, max: u64) -> (u64, u64) {
        let (low, high) = self.pace();
        let max = max.max(min);
        if low <= min && max <= high {
            return (min, max);
        }
        let (min, max) = (min.clamp(low, high), max.clamp(low, high));
        let window = match self {
            Self::Runner => RUNNER_WINDOW,
            Self::Ambush | Self::Sky => LEAST_WINDOW,
        };
        let missing = window.saturating_sub(max - min);
        let min = min.saturating_sub(missing).max(low);
        (min, max.max(min + window))
    }

    /// Le trait de genre : une propriété du corps, pas un corps.
    pub fn suits(self, recipe: &Recipe) -> bool {
        self.fits(recipe, &Body::of(recipe), &Capabilities::of(recipe))
    }

    fn fits(self, recipe: &Recipe, body: &Body, c: &Capabilities) -> bool {
        let s = Silhouette::of(recipe);
        let hip = hip_height(body);
        let girth = body.girth_mm;
        match self {
            Self::Runner => c.ground.legs >= 2 && hip * 10 >= girth * 32,
            Self::Ambush => {
                c.ground.legs >= 2
                    && s.height * 100 <= s.width * 70
                    && s.height * 100 <= s.length * 70
                    && hip * 10 <= girth * 26
            }
            // À cette masse, même l'éventail agrandi ne bat pas assez fort pour monter : planer
            // loin suffit, la ronde et le piqué sont écrits dans la règle.
            Self::Sky => {
                c.ground.legs >= 2
                    && s.width <= WIDEST_SKY_MM
                    && c.flight.mode >= Flight::Glide
                    && c.wings.soar_ratio_pm >= LEAST_SOAR_PM
            }
        }
    }
}

/// Hauteur moyenne de l'attache des pattes au-dessus du sol, en mm.
fn hip_height(body: &Body) -> u64 {
    body.leg_length_mm * body.upright_pm / 1_000
}

/// Encombrement au repos, en mm. Les voiles ne comptent que par leurs os.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Silhouette {
    pub length: i32,
    pub width: i32,
    pub height: i32,
}

impl Silhouette {
    pub fn of(recipe: &Recipe) -> Self {
        let (lo, hi) = Layout::of(recipe).bounds();
        Self {
            width: hi[0] - lo[0],
            height: hi[1] - lo[1],
            length: hi[2] - lo[2],
        }
    }
}

/// Muscles d'une antenne : un fil, pas de la chair.
const FEELER_BULK: u8 = 8;

/// Une pointe : un lobe soudé, cuirassé et effilé, posé sur l'axe.
pub(crate) fn is_spike(s: &Segment) -> bool {
    s.kind == LIMB
        && s.tissue.joint == Joint::Fused
        && s.tissue.armor_mm >= SPIKE_HORN_MM
        && s.radius_end * 4 <= s.radius_start
}

/// La taille qu'on voit : ce que la chair occupe de profil, sans voile, queue, pointe ni antenne.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Presence {
    /// Du sol au point haut du dos, du cou, de la tête ou du mât, en mm.
    pub height_mm: u64,
    /// Carrure : aire de profil, sans compter deux fois ce qui se recouvre.
    pub bulk_cm2: u64,
}

impl Presence {
    /// Cases de la grille de mesure, le long de la plus grande dimension.
    const CELLS: i32 = 72;

    pub fn of(recipe: &Recipe) -> Self {
        let layout = Layout::of(recipe);
        let placed = layout.segments();
        let up = |i: &usize| placed[*i].parent;
        let spine: Vec<usize> = std::iter::successors(Some(layout.head()), up).collect();
        let root = spine.last().copied();
        let mut tail = vec![false; placed.len()];
        let mut flesh: Vec<&PlacedSegment> = Vec::new();
        for (i, s) in placed.iter().enumerate() {
            // La queue part de la racine, à l'opposé de la tête.
            let from_rump = s.parent == root && s.end[2] < s.start[2];
            let on_tail = s.parent.is_some_and(|p| tail[p]);
            tail[i] = s.kind == AXIS && !spine.contains(&i) && (from_rump || on_tail);
            let gene = &recipe.segments()[s.source];
            // Un pied palmé reste un pied.
            let sail = gene.tissue.veil.is_some() && gene.tissue.claws.is_none();
            let feeler = s.kind == LIMB && gene.tissue.push.bulk == FEELER_BULK;
            if !(tail[i] || sail || feeler || is_spike(gene)) {
                flesh.push(s);
            }
        }
        let ends = |s: &PlacedSegment| [(s.start, s.radius_start), (s.end, s.radius_end)];
        let edge = |axis: usize, sign: i32| {
            let all = flesh.iter().flat_map(|s| ends(s));
            all.map(|(p, r)| p[axis] * sign + r).max().unwrap_or(0) * sign
        };
        let (floor, top, back, front) = (edge(1, -1), edge(1, 1), edge(2, -1), edge(2, 1));
        let spinal = flesh.iter().filter(|s| s.kind == AXIS);
        let crest = spinal.flat_map(|s| ends(s)).map(|(p, r)| p[1] + r).max();
        let cell = ((top - floor).max(front - back) / Self::CELLS).max(1);
        let (wide, tall) = ((front - back) / cell + 1, (top - floor) / cell + 1);
        let mut filled = vec![false; (wide * tall) as usize];
        for s in &flesh {
            let [(a, ra), (b, rb)] = ends(s).map(|(p, r)| ([p[2] - back, p[1] - floor], r));
            let d = [b[0] - a[0], b[1] - a[1]].map(i64::from);
            let norm = (d[0] * d[0] + d[1] * d[1]).max(1);
            let r = ra.max(rb);
            let span = |k: usize, most: i32| {
                let (low, high) = (a[k].min(b[k]) - r, a[k].max(b[k]) + r);
                (low / cell).max(0)..=(high / cell).min(most - 1)
            };
            for y in span(1, tall) {
                for z in span(0, wide) {
                    if filled[(y * wide + z) as usize] {
                        continue;
                    }
                    let p = [z, y].map(|c| c * cell + cell / 2);
                    let from = [p[0] - a[0], p[1] - a[1]].map(i64::from);
                    let t = (from[0] * d[0] + from[1] * d[1]).clamp(0, norm);
                    let radius = i64::from(ra) + i64::from(rb - ra) * t / norm;
                    let off = [0, 1].map(|k| from[k] - d[k] * t / norm);
                    if off[0] * off[0] + off[1] * off[1] <= radius * radius {
                        filled[(y * wide + z) as usize] = true;
                    }
                }
            }
        }
        let count = filled.iter().filter(|f| **f).count() as u64;
        Self {
            height_mm: (crest.unwrap_or(floor) - floor).max(0) as u64,
            bulk_cm2: count * (cell * cell) as u64 / 100,
        }
    }
}

/// Ce que l'écosystème dit d'une espèce, dans les échelles d'`eco_sim::Genome`. Une valeur hors
/// bornes est ramenée.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct SpeciesTraits {
    /// Quarts d'octave de masse, 0 à 40 : +4 double la masse.
    pub size: u8,
    /// 0 à 63.
    pub speed: u8,
    /// 0 à 63.
    pub defence: u8,
    /// Rythme du métabolisme, 0 à 31.
    pub tempo: u8,
    /// Part de chair dans la nourriture (prédation et charogne), 0 à 64.
    pub flesh: u8,
    /// Lumière où l'espèce vit, 0 à 100.
    pub light: u8,
}

impl SpeciesTraits {
    /// De 0,6 à 614 kg.
    pub fn mass_g(&self) -> u64 {
        let size = u32::from(self.size.min(40));
        (600 << (size / 4)) * [1_000, 1_189, 1_414, 1_682][size as usize % 4] / 1_000
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Trunk {
    /// Goutte, ventre devant ou derrière.
    Drop,
    /// Dalle à lobes.
    Slab,
    Beads,
    /// Colonne dressée sur une couronne de pattes.
    Column,
    /// Arche : les deux bouts plongent.
    Arch,
    /// Joug : plus large que long, les pattes au bout des lobes.
    Yoke,
}

/// Le trait exagéré, un seul par espèce.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Accent {
    Legs,
    Veil,
    Front,
    Count,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Posture {
    // Port dressé.
    Zigzag,
    Pillar,
    Stilt,
    // Port écarté.
    Arched,
    Low,
    Bowed,
}

impl Posture {
    /// Os de la patte après la hanche : direction, part de la longueur. `flip` vaut 1 ou -1.
    fn bones(self, way: i32, flip: i32) -> Vec<([i32; 3], i32)> {
        let f = |v: i32| v * flip;
        match self {
            Self::Zigzag => vec![
                ([60, -1_000, way + f(650)], 36),
                ([0, -1_000, way - f(780)], 40),
                ([-20, -1_000, way + f(100)], 24),
            ],
            Self::Pillar => vec![([140, -1_000, way], 52), ([-20, -1_000, way / 2], 48)],
            Self::Stilt => vec![
                ([380, -1_000, way + f(300)], 34),
                ([40, -1_000, way - f(380)], 44),
                ([-60, -1_000, way], 22),
            ],
            Self::Arched => vec![([1_000, 950, way], 34), ([420, -1_000, way / 2], 90)],
            Self::Low => vec![
                ([1_000, -100, way], 46),
                ([900, 260, way], 28),
                ([260, -1_000, way / 3], 62),
            ],
            Self::Bowed => vec![
                ([800, 420, way], 26),
                ([520, -1_000, way], 60),
                ([-420, -1_000, -way / 2], 40),
            ],
        }
    }

    pub fn is_upright(self) -> bool {
        matches!(self, Self::Zigzag | Self::Pillar | Self::Stilt)
    }
}

const FRONTS: [Front; 7] = [
    Front::Dome,
    Front::Siphon,
    Front::Shield,
    Front::Turret,
    Front::Stalks,
    Front::Bare,
    Front::Star,
];

/// Ce qui porte un œil.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Host {
    /// Place le long de la tête, de 0 à 200 : avant l'arrondi du bout.
    Head(i32),
    /// Place le long du tronc, de 0 (arrière) à 1000 (avant).
    Trunk(i32),
    /// Le mât de [`Front::Turret`].
    Mast,
}

/// Un œil, ou une paire.
#[derive(Clone, Copy, Debug)]
struct Look {
    on: Host,
    /// 0 : le dessus ; 64 : le flanc. Sur ce qui se dresse, compté depuis l'avant.
    angle: u8,
    /// Diamètre, en % du rayon de ce qui le porte.
    big: i32,
    paired: bool,
}

/// L'avant du corps, chiffré. Longueurs en % du rayon de référence, ou de la tête quand c'est dit.
#[derive(Clone, Debug)]
struct Face {
    front: Front,
    /// Segments de cou, épais.
    neck: i32,
    neck_rise: i32,
    /// Rayon de la tête ; sa longueur, en % de ce rayon.
    radius: i32,
    long: i32,
    rise: i32,
    /// Pédoncules : angle depuis le dessus, portée en % du rayon de la tête.
    stalk: (u8, i32),
    /// Rayons de l'étoile (paires), ou maillons de la trompe.
    count: i32,
    looks: Vec<Look>,
    /// Attache, et longueur de la fente en % du rayon de la tête.
    mouth: (i32, i32),
}

impl Face {
    fn draw(rng: &mut SplitMix64, front: Front, grown: bool, flesh: bool, dark: bool) -> Self {
        let radius = match front {
            Front::Star => rng.range(48, 66),
            Front::Shield => rng.range(62, 84),
            _ => rng.range(58, 88),
        };
        let stalk = (pick(rng, &[56, 48, 32, 20]), rng.range(145, 185));
        // Un chasseur regarde devant lui, une proie autour d'elle.
        let ahead = if flesh {
            rng.range(130, 190)
        } else {
            rng.range(40, 110)
        };
        let big = rng.range(30, 50) + if dark { 18 } else { 0 };
        let look = |paired| {
            move |on, angle, big| Look {
                on,
                angle,
                big,
                paired,
            }
        };
        let (one, pair, head) = (look(false), look(true), Host::Head);
        let looks = match front {
            Front::Dome => match rng.range(0, 3) {
                // Un seul grand œil.
                0 => vec![one(head(ahead), 0, big * 9 / 5)],
                1 => vec![one(head(ahead), 0, big), pair(head(ahead), 40, big)],
                2 => vec![
                    one(head(ahead + 30), 0, big * 3 / 4),
                    pair(head(ahead), 28, big * 3 / 4),
                    pair(head(ahead - 60), 56, big * 3 / 4),
                ],
                _ => vec![
                    pair(head(ahead + 40), 22, big * 2 / 3),
                    pair(head(ahead), 42, big * 2 / 3),
                    pair(head(ahead - 40), 62, big * 2 / 3),
                ],
            },
            // En face des pédoncules, où qu'ils soient.
            Front::Stalks => {
                let mut looks = vec![pair(head(0), stalk.0, 50)];
                if rng.chance(50) {
                    looks.push(one(head(ahead), 0, big * 3 / 4));
                }
                looks
            }
            Front::Siphon => vec![
                pair(Host::Trunk(960), 30, big * 2 / 3),
                pair(Host::Trunk(if flesh { 880 } else { 700 }), 46, big * 2 / 3),
            ],
            Front::Shield => vec![
                one(head(ahead), 0, big),
                pair(head(ahead - 30), 24, big * 2 / 3),
                pair(head(ahead - 40), 44, big * 2 / 3),
            ],
            Front::Bare => (0..rng.range(3, 4))
                .map(|k| {
                    let step = if flesh { 90 } else { 160 };
                    pair(Host::Trunk(960 - step * k), 40, big * (13 - 2 * k) / 13)
                })
                .collect(),
            Front::Turret => vec![one(Host::Mast, 0, 96), pair(Host::Mast, 84, 84)],
            Front::Star => vec![
                pair(head(ahead / 2), 24, big * 4 / 5),
                pair(head(ahead / 3), 56, big * 3 / 5),
            ],
        };
        Self {
            front,
            neck: rng.range(0, 1),
            neck_rise: rng.range(-300, 900),
            radius: radius * if grown { 145 } else { 100 } / 100,
            long: rng.range(55, 100),
            rise: rng.range(-250, 350),
            stalk,
            count: rng.range(3, 5),
            looks,
            mouth: match front {
                Front::Star => (255, rng.range(50, 80)),
                _ => (rng.range(95, 175), rng.range(60, 105)),
            },
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Tail {
    None,
    Short,
    Long,
    Blade,
}

/// Contour d'une voile.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Sail {
    /// Longue et étroite.
    Long,
    Round,
    /// Les rayons de l'arrière traînent loin derrière le corps.
    Train,
}

/// Une paire de voiles.
#[derive(Clone, Copy, Debug)]
struct Pair {
    /// Attache le long du tronc, de 0 (arrière) à 1000 (avant).
    along: i32,
    /// Part de l'envergure de référence, en %.
    span: i32,
    rays: i32,
    /// Ouverture de l'éventail, en millièmes de quart de carré : 2 000 va du flanc à la queue, 600
    /// donne une lame.
    open: i32,
    sail: Sail,
    /// Bord d'attaque tiré vers l'avant ou l'arrière, et relevé, en millièmes.
    sweep: i32,
    lift: i32,
}

/// Gréement : combien de paires de voiles, où, et sur quel tronc. Aucun n'est celui de
/// [`families::fan_wing`], le corps volant du joueur : une grande paire devant, une petite
/// derrière, une fine queue en lame.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Rig {
    /// Une seule paire, large et ronde, sur un corps court et sans queue.
    Cape,
    /// Deux paires étroites et égales, une à chaque bout.
    Tandem,
    /// Une paire en flèche tout à l'arrière, un long avant.
    Aft,
    /// Trois paires courtes le long d'un corps en perles.
    Ladder,
    /// Une colonne pendue sous des voiles qui traînent.
    Train,
    /// Des voiles dressées, tirées vers l'avant.
    Crest,
}

const RIGS: [Rig; 6] = [
    Rig::Cape,
    Rig::Tandem,
    Rig::Train,
    Rig::Ladder,
    Rig::Aft,
    Rig::Crest,
];

impl Rig {
    fn trunk(self) -> Trunk {
        match self {
            Self::Cape | Self::Aft => Trunk::Drop,
            Self::Tandem | Self::Ladder => Trunk::Beads,
            Self::Train => Trunk::Column,
            Self::Crest => Trunk::Arch,
        }
    }

    /// Longueur du tronc, en % de l'ordinaire.
    fn stretch(self) -> i32 {
        match self {
            Self::Cape => 75,
            Self::Aft => 160,
            Self::Tandem => 135,
            _ => 100,
        }
    }

    fn tail(self) -> Tail {
        match self {
            Self::Aft => Tail::Short,
            Self::Train => Tail::Long,
            _ => Tail::None,
        }
    }

    fn pairs(self, rng: &mut SplitMix64) -> Vec<Pair> {
        let mut pair = |along, span: (i32, i32), (rays, open), sail, (sweep, lift)| Pair {
            along,
            span: rng.range(span.0, span.1),
            rays,
            open,
            sail,
            sweep: sweep + rng.range(-60, 60),
            lift: lift + rng.range(-100, 100),
        };
        match self {
            Self::Cape => vec![pair(500, (74, 86), (7, 2_000), Sail::Round, (420, 160))],
            Self::Tandem => vec![
                pair(880, (84, 96), (3, 620), Sail::Long, (300, 420)),
                pair(110, (84, 96), (3, 620), Sail::Long, (-300, 60)),
            ],
            Self::Aft => vec![pair(90, (100, 116), (4, 900), Sail::Long, (-700, 60))],
            Self::Ladder => vec![
                pair(940, (62, 70), (2, 480), Sail::Long, (420, 900)),
                pair(540, (62, 70), (2, 480), Sail::Long, (0, 420)),
                pair(140, (62, 70), (2, 480), Sail::Long, (-420, -40)),
            ],
            Self::Train => vec![pair(700, (62, 72), (4, 2_000), Sail::Train, (0, 500))],
            Self::Crest => vec![pair(880, (88, 100), (4, 1_000), Sail::Long, (420, 1_900))],
        }
    }
}

/// Bras armés d'une espèce du monde : ils ne portent pas le corps.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Arms {
    /// Une main à trois doigts griffus.
    Hands,
    /// Un seul long crochet, replié devant le corps.
    Hooks,
}

/// L'organe de plus d'une espèce plus avancée.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Extra {
    /// Deux longues antennes.
    Feelers,
    /// Deux sacs à air gonflés sur le dos.
    Sacs,
}

/// Ce qu'une espèce du monde porte et qui se voit de loin ([`crate::species`]). La faune de la
/// rive n'en a pas.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Gear {
    pub arms: Option<Arms>,
    /// Paires de pointes de corne sur le dos, et leur longueur en % du rayon de référence.
    pub spikes: i32,
    pub spike_long: i32,
    pub extra: Option<Extra>,
}

/// Ce que le milieu change au même plan de corps ([`crate::species`]), en % de l'ordinaire.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) struct Fit {
    /// Rayon du tronc, à membres égaux.
    pub fat: i32,
    pub stretch: i32,
    /// Pattes, cou, trompe, pédoncules, queue, antennes, bras.
    pub limbs: i32,
    /// Bornes de la garde au sol, en % du rayon de référence.
    pub clearance: (i32, i32),
    /// Largeur des pieds.
    pub sole: i32,
    /// Palmure des pieds, en % du rayon de référence. 0 : aucune.
    pub web: i32,
    /// Queue en lame, ou nageoires de côté si le corps ne porte pas de queue.
    pub swims: bool,
    /// Épaisseur des cuisses, de la nuque et des bras armés.
    pub brawn: i32,
    /// Rayon du tronc à l'arrière et à l'avant.
    pub trunk: (i32, i32),
    /// Portée des lobes d'une dalle ou d'un joug.
    pub lobes: i32,
    /// Épaisseur de la queue et des rames, qui pèsent sans donner de carrure.
    pub trail: i32,
}

impl Default for Fit {
    fn default() -> Self {
        Self {
            fat: 100,
            stretch: 100,
            limbs: 100,
            clearance: (16, 1_000),
            sole: 100,
            web: 0,
            swims: false,
            brawn: 100,
            trunk: (100, 100),
            lobes: 100,
            trail: 100,
        }
    }
}

impl Fit {
    /// La force se lit dans les proportions : os et cuisses épais, poitrail et nuque lourds d'une
    /// bête plus forte que le joueur ; une plus faible est gracile. Un corps à voiles garde son
    /// tronc, sans quoi il ne volerait plus.
    pub(crate) fn at_level(self, level: i32, winged: bool) -> Self {
        let (brawn, trunk) = match level {
            ..=-1 => (72, (92, 84)),
            0 => (100, (100, 100)),
            _ => (138, (92, 124)),
        };
        Self {
            brawn,
            trunk: if winged { (100, 100) } else { trunk },
            ..self
        }
    }

    /// Muscles d'un axe qui pousse le corps. Une bête des eaux, plus lourde, en a davantage, et de
    /// ceux qui durent : la nage de fond est lente.
    fn drive(&self, tissue: &mut Tissue) {
        for m in [&mut tissue.push, &mut tissue.pull] {
            m.bulk = if self.swims { 90 } else { 60 };
            if self.swims {
                m.fast = 30;
            }
        }
    }

    /// Une longueur qui ne suit le milieu qu'à moitié.
    fn half(&self) -> i32 {
        (100 + self.limbs) / 2
    }
}

/// Rôle d'une paire de membres qui ne porte pas le corps.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Limbs {
    Veil,
    Oar,
    Feeler,
}

/// Longueurs en % du rayon de référence.
#[derive(Clone, Debug)]
struct Sketch {
    trunk: Trunk,
    /// Nombre de perles, et sens de la goutte.
    beads: i32,
    reversed: bool,
    rise: i32,
    girth: i32,
    /// Longueur du tronc, en % de l'ordinaire.
    stretch: i32,
    /// Paires d'appui, de l'arrière vers l'avant.
    stance: i32,
    posture: Posture,
    mirrored_knees: bool,
    spread: i32,
    clearance: i32,
    thigh: i32,
    foot: Foot,
    others: Vec<Limbs>,
    face: Face,
    tail: Tail,
    tail_rise: i32,
    tail_curl: i32,
    /// Segments d'une queue en lame, et sa hauteur.
    fin: (i32, i32),
    veils: Vec<Pair>,
    diet: Diet,
    organs: Vec<OrganKind>,
    organ_size: i32,
    fast: i32,
    gear: Gear,
    fit: Fit,
}

/// Ce que l'on demande au corps.
#[derive(Clone, Copy, Debug)]
enum Role {
    Hunter(HunterKind),
    Species(SpeciesTraits),
}

pub(crate) fn pick<T: Copy>(rng: &mut SplitMix64, from: &[T]) -> T {
    from[rng.range(0, from.len() as i32 - 1) as usize]
}

impl Sketch {
    /// `long` : correction de la hauteur des pattes, en %, d'un essai à l'autre. `turn` : ce qui
    /// choisit le tronc, l'avant et le gréement, chacun à son tour.
    fn draw(rng: &mut SplitMix64, role: Role, long: i32, turn: u64) -> Self {
        let due = |count: usize| (turn % count as u64) as usize;
        use HunterKind::{Ambush, Runner, Sky};
        let light = matches!(role, Role::Species(t) if t.mass_g() <= WINGED_MASS_G);
        let winged = match role {
            Role::Hunter(kind) => kind == Sky,
            Role::Species(_) => light && rng.chance(28),
        };
        let accent = match role {
            _ if winged => pick(rng, &[Accent::Veil, Accent::Front]),
            Role::Hunter(Ambush) => pick(rng, &[Accent::Front, Accent::Count]),
            _ => pick(rng, &[Accent::Legs, Accent::Front, Accent::Count]),
        };
        let rig = RIGS[due(RIGS.len())];
        let trunk = match role {
            _ if winged => rig.trunk(),
            Role::Hunter(Ambush) => [Trunk::Slab, Trunk::Beads, Trunk::Yoke, Trunk::Drop][due(4)],
            Role::Hunter(_) => [
                Trunk::Drop,
                Trunk::Column,
                Trunk::Beads,
                Trunk::Yoke,
                Trunk::Arch,
            ][due(5)],
            Role::Species(_) => [
                Trunk::Drop,
                Trunk::Column,
                Trunk::Slab,
                Trunk::Arch,
                Trunk::Yoke,
                Trunk::Beads,
            ][due(6)],
        };
        let hunts = matches!(role, Role::Hunter(_));
        let stance = match accent {
            Accent::Count => rng.range(4, 5),
            _ if winged => rng.range(2, 3),
            _ if !hunts && rng.chance(10) => 0,
            _ => rng.range(1, 3),
        };
        let posture = match role {
            Role::Hunter(Ambush) => pick(
                rng,
                &[Posture::Low, Posture::Low, Posture::Arched, Posture::Bowed],
            ),
            Role::Hunter(Runner) => pick(
                rng,
                &[
                    Posture::Zigzag,
                    Posture::Stilt,
                    Posture::Pillar,
                    Posture::Bowed,
                ],
            ),
            _ => pick(
                rng,
                &[
                    Posture::Zigzag,
                    Posture::Pillar,
                    Posture::Stilt,
                    Posture::Arched,
                    Posture::Low,
                    Posture::Bowed,
                ],
            ),
        };
        let clearance = match role {
            Role::Hunter(Runner) => rng.range(260, 400),
            Role::Hunter(Ambush) => rng.range(15, 60),
            Role::Hunter(Sky) => rng.range(120, 280),
            Role::Species(t) => {
                let speed = i32::from(t.speed.min(63));
                (35 + speed * 5) * rng.range(75, 130) / 100
            }
        };
        let clearance = if accent == Accent::Legs {
            clearance * 3 / 2 + 80
        } else {
            clearance
        };
        let mut others = Vec::new();
        if winged {
            others.push(Limbs::Veil);
        }
        let swims = matches!(role, Role::Hunter(Ambush)) || !hunts;
        if stance < 5 && swims && !winged && (stance == 0 || rng.chance(25)) {
            others.push(Limbs::Oar);
        }
        if stance < 4 && !winged && rng.chance(25) {
            others.push(Limbs::Feeler);
        }
        let tail = if winged {
            rig.tail()
        } else {
            pick(
                rng,
                &[Tail::None, Tail::None, Tail::Short, Tail::Long, Tail::Blade],
            )
        };
        // Une longue queue se dresse et se recourbe : jamais un balancier.
        let (tail_rise, tail_curl) = if tail == Tail::Long {
            (rng.range(700, 1_500), rng.range(150, 420))
        } else {
            (rng.range(-250, 900), rng.range(-120, 260))
        };
        let (flesh, dark, tempo) = match role {
            Role::Hunter(_) => (true, false, 14),
            Role::Species(t) => (t.flesh >= 24, t.light <= 35, i32::from(t.tempo.min(31))),
        };
        let front = FRONTS[due(FRONTS.len())];
        let mut face = Face::draw(rng, front, accent == Accent::Front, flesh, dark);
        if trunk == Trunk::Column && front == Front::Siphon {
            // Deux yeux au-dessus d'une trompe font un visage et son nez : ils passent aux flancs.
            for (look, (along, angle)) in face.looks.iter_mut().zip([(600, 58), (380, 78)]) {
                (look.on, look.angle) = (Host::Trunk(along), angle);
            }
        }
        if winged && rig == Rig::Aft {
            face.neck = 3;
        }
        // Au ras du sol, la tête se porte haute.
        if clearance < 80 {
            face.rise = face.rise.max(0);
            face.neck_rise = face.neck_rise.max(200);
        }
        let mut veils = if winged { rig.pairs(rng) } else { Vec::new() };
        if accent == Accent::Veil {
            veils.iter_mut().for_each(|v| v.span += 8);
        }
        let mut pool = [
            OrganKind::GasSac,
            OrganKind::Gills,
            OrganKind::JetPouch,
            OrganKind::Lantern,
            OrganKind::WindSail,
            OrganKind::PlasticGut,
            OrganKind::ElectricFlank,
            OrganKind::Pads,
        ];
        for i in (1..pool.len()).rev() {
            pool.swap(i, rng.range(0, i as i32) as usize);
        }
        let count = rng.range(0, 3) as usize;
        let mut organs = pool[..count].to_vec();
        if dark && !organs.contains(&OrganKind::Lantern) {
            organs.truncate(2);
            organs.push(OrganKind::Lantern);
        }
        if winged && !organs.contains(&OrganKind::GasSac) {
            organs.truncate(2);
            organs.insert(0, OrganKind::GasSac);
        }
        Self {
            trunk,
            beads: rng.range(3, 5).max(stance),
            reversed: rng.chance(50),
            rise: rng.range(-120, 320),
            girth: match role {
                Role::Hunter(Sky) => SKY_GIRTH,
                _ if winged => WINGED_GIRTH,
                _ => GIRTH,
            },
            stretch: if winged {
                rig.stretch()
            } else {
                rng.range(80, 125)
            },
            stance,
            posture,
            mirrored_knees: rng.chance(60),
            spread: rng.range(180, 420),
            clearance: clearance * long / 100,
            thigh: rng.range(36, 52),
            foot: pick(
                rng,
                &[Foot::Plantigrade, Foot::Digitigrade, Foot::Unguligrade],
            ),
            others,
            face,
            tail,
            tail_rise,
            tail_curl,
            fin: (rng.range(2, 4), rng.range(22, 62)),
            veils,
            diet: if flesh { Diet::Omnivore } else { Diet::Grazer },
            organs,
            organ_size: rng.range(28, 72),
            fast: 60 + tempo * 5,
            gear: Gear::default(),
            fit: Fit::default(),
        }
    }

    /// Proportions qu'on a déjà vues dans un musée ou un pré, ou illisibles.
    fn familiar(&self) -> bool {
        let standing = self.posture.is_upright();
        // Un corps qu'aucun animal ne porte : lui seul garde le droit au petit nombre de pattes.
        let odd = matches!(self.trunk, Trunk::Column | Trunk::Yoke);
        // Au bout d'un lobe, plus de trois pattes font une grappe.
        if self.trunk == Trunk::Yoke && self.stance > 3 {
            return true;
        }
        let level = matches!(self.tail, Tail::Blade | Tail::Short) && self.tail_rise < 350;
        // Deux jambes ou moins et deux bras : trop près de nous.
        if self.stance < 2 && self.gear.arms.is_some() {
            return true;
        }
        match self.stance {
            // Sans patte et dressé : un oiseau de banquise.
            0 => self.trunk == Trunk::Column,
            // Un bipède à bras, à queue en balancier, ou droit comme un homme.
            1 => {
                self.trunk != Trunk::Yoke
                    || self.others.contains(&Limbs::Feeler)
                    || self.tail != Tail::None
            }
            // Un quadrupède ordinaire.
            2 => self.tail == Tail::Long || (!odd && (standing || level)),
            // L'insecte et l'araignée.
            3 | 4 => self.posture == Posture::Arched && self.trunk == Trunk::Drop,
            _ => false,
        }
    }

    /// Le corps réglé d'une espèce, s'il tient debout et sert à quelque chose.
    fn settled(&self, t: &Tuning) -> Option<Recipe> {
        if self.familiar() {
            return None;
        }
        let recipe = self.body()?.finish(t).ok()?;
        self.stands(&recipe, t.mass_g).then_some(recipe)
    }

    /// Debout à cette masse, et rien de dessiné qui ne serve.
    fn stands(&self, recipe: &Recipe, mass_g: u64) -> bool {
        let (body, c) = (Body::of(recipe), Capabilities::of(recipe));
        // Les pattes dessinées portent toutes, et des voiles servent à quelque chose.
        let steady = c.ground.legs == 2 * self.stance as u32;
        let veils = self.others.contains(&Limbs::Veil);
        let lifts = c.flight.mode != Flight::None;
        steady && (lifts || !veils) && viable(&body, &c, mass_g)
    }

    fn body(&self) -> Option<Model> {
        Builder::new(self).build()
    }

    /// Le corps mis à la taille demandée : l'échelle donne la carrure, la longueur des pattes donne
    /// la hauteur, la masse suit. Pour tenir la hauteur de son niveau, une patte peut sortir de la
    /// plage du milieu, dans une limite. `None` s'il sort de la fenêtre ou ne tient pas debout.
    fn sized(&mut self, t: &Tuning, wanted_cm2: u64, window: &Window) -> Option<Recipe> {
        let reach = (self.clearance * 35 / 100, self.clearance * 2 + 120);
        for _ in 0..SIZINGS {
            let Some(model) = self.body() else {
                // Le ventre, la tête ou la queue traîne : plus haut sur pattes.
                self.clearance = self.clearance * 5 / 4 + 15;
                if self.clearance > reach.1 {
                    return None;
                }
                continue;
            };
            let plain = model.scaled(1_000, t).ok()?;
            let own = Presence::of(&plain);
            let scale = window.scale(own, Body::of(&plain).mass_g, wanted_cm2);
            let (low, high) = window.height_mm;
            let tall = own.height_mm * scale / 1_000;
            // Trop ramassé : à la masse permise, il ne se voit pas assez. On l'affine, pattes, queue
            // et rames comprises, et on l'étire.
            if own.bulk_cm2 * scale * scale / 1_000_000 < window.bulk_cm2.0 {
                self.fit.fat = self.fit.fat * 90 / 100;
                self.fit.lobes = self.fit.lobes * 90 / 100;
                self.fit.trail = (self.fit.trail * 85 / 100).max(40);
                self.thigh = self.thigh * 94 / 100;
                self.stretch = self.stretch * 107 / 100;
                if tall < low {
                    self.clearance = (self.clearance * 5 / 4).min(reach.1);
                }
                continue;
            }
            if (low..=high).contains(&tall) {
                let recipe = model.scaled(scale as u32, t).ok()?;
                let mass_g = Body::of(&recipe).mass_g;
                let fits = window.holds(Presence::of(&recipe), mass_g);
                return (fits && self.stands(&recipe, mass_g)).then_some(recipe);
            }
            let short = (window.aim_mm as i64 - tall as i64) * 1_000 / scale as i64;
            let step = short as i32 * 100 / self.girth;
            let next = (self.clearance + step).clamp(reach.0.max(12), reach.1);
            if next == self.clearance {
                if tall < low {
                    return None;
                }
                // Un tronc dressé, déjà sur ses plus courtes pattes.
                self.stretch = self.stretch * 88 / 100;
            }
            self.clearance = next;
        }
        None
    }
}

/// Un corps déplié, à la taille de référence. Les places renvoient à `segments`.
struct Model {
    recipe: Recipe,
    /// Segments moteurs des pattes, dans l'ordre canonique.
    legs: Vec<bool>,
}

struct Builder<'a> {
    s: &'a Sketch,
    d: Draft,
    trunk: Vec<usize>,
    /// Lobes du joug, qui portent les pattes.
    lobe: Option<usize>,
    parts: Vec<Part>,
}

/// Retouches d'un corps pour entrer dans une fenêtre de taille ([`Sketch::sized`]).
const SIZINGS: u32 = 16;
/// Descente d'une patte de bête forte, en rayons de sa cuisse, au plus.
const STOUT: i32 = 7;
/// Marque provisoire des muscles d'une patte : [`Model::finish`] règle leur vraie masse.
const LEG_BULK: u8 = 101;

impl<'a> Builder<'a> {
    fn new(s: &'a Sketch) -> Self {
        let fast = s.fast.clamp(0, 255) as u8;
        let d = Draft::new(muscle(LEG_BULK, 60, fast, 90), muscle(40, 60, 128, 60), 165);
        Self {
            s,
            d,
            trunk: Vec::new(),
            lobe: None,
            parts: Vec::new(),
        }
    }

    /// Un pourcentage du rayon de référence, en mm.
    fn mm(&self, percent: i32) -> u16 {
        (self.s.girth * percent / 100).clamp(20, 4_000) as u16
    }

    fn radius(&self, percent: i32) -> u16 {
        (self.s.girth * percent / 100).clamp(3, 1_500) as u16
    }

    fn axis(&mut self, on: (usize, u8), way: [i32; 3], length: i32, radii: (i32, i32)) -> usize {
        let radii = (self.radius(radii.0), self.radius(radii.1));
        let length = self.mm(length);
        self.d.add(AXIS, on, way, length, radii)
    }

    /// Point d'un segment dans le repère de la créature, côté gauche, en mm.
    fn point(&self, (i, attach): (usize, u8)) -> [i32; 3] {
        let s = &self.d.segments[i];
        let from = match s.parent {
            Some(p) => self.point((usize::from(p), s.attach)),
            None => [0; 3],
        };
        let way = s.direction.components().map(i64::from);
        let norm = (way.iter().map(|c| c * c).sum::<i64>() << 20).isqrt();
        let along = i64::from(s.length) * i64::from(attach) / 255;
        std::array::from_fn(|k| from[k] + ((way[k] * along) << 10).div_euclid(norm) as i32)
    }

    /// Place le long du tronc, de 0 (arrière) à 1000 (avant).
    fn slot(&self, along: i32) -> (usize, u8) {
        let count = self.trunk.len() as i32;
        let at = along.clamp(0, 999) * count;
        (
            self.trunk[(at / 1_000) as usize],
            (at % 1_000 * 255 / 1_000) as u8,
        )
    }

    fn build(mut self) -> Option<Model> {
        self.trunk();
        let head = self.head();
        self.tail();
        for limbs in &self.s.others {
            match limbs {
                Limbs::Veil => self.veils(),
                Limbs::Oar => self.oars(),
                Limbs::Feeler if self.s.face.front == Front::Siphon => {
                    self.feelers(self.trunk[self.trunk.len() - 1]);
                }
                Limbs::Feeler => self.feelers(head),
            }
        }
        self.organs();
        self.gear();
        self.legs()?;
        let recipe = Recipe::with_parts(self.d.segments, self.parts, Some(self.s.diet)).ok()?;
        // La tête que la peau et les sens choisiraient doit être la nôtre.
        let layout = Layout::of(&recipe);
        let own = recipe.parts().iter().find(|p| p.kind == PartKind::Mouth)?;
        if layout.segments()[layout.head()].source != usize::from(own.place.segment) {
            return None;
        }
        let genes = recipe.segments().iter();
        let legs = genes
            .map(|s| s.kind == LIMB && s.tissue.push.bulk == LEG_BULK)
            .collect();
        Some(Model { recipe, legs })
    }

    fn trunk(&mut self) {
        let rise = self.s.rise;
        let bones: Vec<([i32; 3], i32, (i32, i32))> = match self.s.trunk {
            Trunk::Drop => {
                let radii = if self.s.reversed {
                    [70, 100, 82, 55]
                } else {
                    [50, 80, 100, 78]
                };
                (0..3)
                    .map(|k| {
                        let way = [0, rise - 90 * k as i32, 1_000];
                        (way, 100, (radii[k], radii[k + 1]))
                    })
                    .collect()
            }
            Trunk::Slab => vec![
                ([0, 30, 1_000], 130, (62, 92)),
                ([0, 10, 1_000], 140, (92, 95)),
                ([0, -20, 1_000], 120, (95, 72)),
            ],
            Trunk::Beads => {
                let count = self.s.beads;
                let mut bones = Vec::new();
                for k in 0..count {
                    // Perles plus grosses au milieu ; le dos fait l'arche.
                    let middle = (2 * k - (count - 1)).abs() * 32 / count;
                    let (size, neck) = (100 - middle, 48);
                    let way = [0, 260 - 520 * k / (count - 1), 1_000];
                    bones.push((way, 66, (neck, size)));
                    bones.push((way, 66, (size, neck)));
                }
                bones
            }
            Trunk::Column => {
                let radii = if self.s.reversed {
                    [100, 84, 62, 52]
                } else {
                    [70, 72, 88, 100]
                };
                (0..3)
                    .map(|k| {
                        let way = [0, 1_000, rise / 2 + 120 * k as i32];
                        (way, 105, (radii[k], radii[k + 1]))
                    })
                    .collect()
            }
            Trunk::Arch => vec![
                ([0, 900, 1_000], 115, (62, 88)),
                ([0, 260, 1_000], 95, (88, 100)),
                ([0, -300, 1_000], 95, (100, 88)),
                ([0, -950, 1_000], 115, (88, 62)),
            ],
            Trunk::Yoke => vec![
                ([0, rise / 2, 1_000], 90, (66, 90)),
                ([0, rise / 2, 1_000], 90, (90, 70)),
            ],
        };
        let front = bones.len() - 1;
        let fat = self.s.fit.fat;
        let (rump, chest) = self.s.fit.trunk;
        let heavy = |k: usize| rump + (chest - rump) * k as i32 / (front as i32 + 1);
        for (k, (way, length, radii)) in bones.into_iter().enumerate() {
            let radii = (
                radii.0 * fat / 100 * heavy(k) / 100,
                radii.1 * fat / 100 * heavy(k + 1) / 100,
            );
            // Le bout avant reste trapu : une tête longue prendrait une mâchoire.
            let length = if k == front {
                length
            } else {
                length * self.s.stretch / 100
            };
            let on = (self.trunk.last().copied()).map_or((0, 0), |last| (last, 255));
            let i = self.axis(on, way, length, radii);
            // Sans patte, ou avec une queue en lame, l'axe est le moteur.
            let drives = self.s.stance == 0 || self.s.tail == Tail::Blade;
            let tissue = &mut self.d.segments[i].tissue;
            if drives {
                self.s.fit.drive(tissue);
            } else {
                (tissue.push.bulk, tissue.pull.bulk) = (18, 18);
            }
            self.trunk.push(i);
        }
        match self.s.trunk {
            Trunk::Slab => {
                for along in [180, 500, 800] {
                    let reach = (130 - (along - 500i32).abs() / 10) * self.s.fit.lobes / 100;
                    self.lobe(
                        self.slot(along),
                        [1_000, 40, 0],
                        reach,
                        (70 * fat / 100, 34 * fat / 100),
                    );
                }
            }
            Trunk::Yoke => {
                let up = 60 + self.s.rise.max(0);
                let reach = (190 + self.s.spread / 5) * self.s.fit.lobes / 100;
                self.lobe = Some(self.lobe(
                    self.slot(500),
                    [1_000, up, 0],
                    reach,
                    (78 * fat / 100, 46 * fat / 100),
                ));
            }
            _ => {}
        }
    }

    /// De la chair portée par l'axe, sans articulation. Jamais vers le bas : ce n'est pas un appui.
    fn lobe(&mut self, on: (usize, u8), way: [i32; 3], reach: i32, radii: (i32, i32)) -> usize {
        let (length, radii) = (self.mm(reach), (self.radius(radii.0), self.radius(radii.1)));
        self.d.lobe(on, way, length, radii)
    }

    /// L'avant du corps et ses pièces. Rend le segment qui porte la bouche.
    fn head(&mut self) -> usize {
        let front = self.trunk[self.trunk.len() - 1];
        let face = self.s.face.clone();
        let head = match face.front {
            Front::Bare | Front::Turret => front,
            Front::Siphon => self.siphon(front, face.count),
            _ => self.dome(front, &face),
        };
        let mast = (face.front == Front::Turret).then(|| {
            let arch = self.s.trunk == Trunk::Arch;
            let on = self.slot(if arch { 500 } else { 780 });
            let (way, length, radii) = MAST;
            self.axis(on, way, length, radii)
        });
        for look in &face.looks {
            self.eye(look, head, mast);
        }
        let attach = match face.front {
            Front::Siphon => 255,
            _ => face.mouth.0,
        };
        let mouth = self.d.mouth(head, attach as u8, face.mouth.1);
        self.parts.push(mouth);
        head
    }

    fn eye(&mut self, look: &Look, head: usize, mast: Option<usize>) {
        // Une paire s'arrête avant l'arrondi du bout.
        let bridge = {
            let s = &self.d.segments[head];
            i32::from(s.length) * 255 / i32::from(s.length + s.radius_end)
        };
        let (segment, attach) = match look.on {
            Host::Head(_) if self.s.face.front == Front::Stalks && look.paired => {
                (head, STALK * bridge / 255)
            }
            Host::Head(along) => (head, (along * bridge / 200).clamp(12, bridge)),
            Host::Trunk(along) => {
                let (segment, attach) = self.slot(along);
                (segment, i32::from(attach))
            }
            Host::Mast => (mast.unwrap_or(head), MAST_EYES),
        };
        let eye = (self.d).eye((segment, attach), look.angle, look.big, look.paired);
        self.parts.push(eye);
    }

    /// Un cou épais, puis une tête aussi courte que large, avec ce qui pousse dessus.
    fn dome(&mut self, front: usize, face: &Face) -> usize {
        let mut at = (front, 255);
        let girth = (face.radius * 80 / 100).min(70) * self.s.fit.brawn / 100;
        for k in 0..face.neck {
            let way = [0, face.neck_rise * (3 - k) / 3, 1_000];
            at = (
                self.axis(at, way, 62 * self.s.fit.limbs / 100, (girth, girth)),
                255,
            );
        }
        let r = face.radius;
        let way = [0, face.rise, 1_000];
        let head = self.axis(at, way, r * face.long / 100, (r * 9 / 10, r));
        let mut last = head;
        for s in sprouts(face.front, r, face.rise, face.stalk, face.count) {
            let on = s.on.map_or((last, 255), |attach| (head, attach));
            last = self.lobe(on, s.way, s.length, s.radii);
        }
        head
    }

    /// Une trompe qui pend d'autant plus que le corps est haut, évasée au bout.
    fn siphon(&mut self, front: usize, links: i32) -> usize {
        let base = i32::from(self.d.segments[front].radius_end) * 100 / self.s.girth;
        let drop = (self.s.clearance * 5).clamp(60, 1_100);
        let mut at = (front, 255);
        let mut girth = base * 62 / 100;
        for k in 0..links {
            let next = (girth * 78 / 100).max(16);
            let way = [0, -drop * (k + 1) / links, 1_000 - 500 * k / links];
            at = (
                self.axis(at, way, 52 * self.s.fit.limbs / 100, (girth, next)),
                255,
            );
            girth = next;
        }
        let flare = girth * 150 / 100;
        self.axis(at, [0, -drop / 3, 1_000], flare, (girth, flare))
    }

    fn tail(&mut self) {
        let (count, length, thick) = match self.s.tail {
            Tail::None => return,
            Tail::Short => (2, 55 * self.s.fit.limbs / 100, 44),
            Tail::Long => (7, 82 * self.s.fit.limbs / 100, 42),
            // Le muscle de la nage loge dans la queue.
            Tail::Blade if self.s.fit.swims => (self.s.fin.0, 95, 62),
            Tail::Blade => (self.s.fin.0, 95, 46),
        };
        let thick = (thick * self.s.fit.trail / 100).max(12);
        let mut at = (
            self.trunk[0],
            if self.s.trunk == Trunk::Column { 90 } else { 0 },
        );
        for k in 0..count {
            let radii = (
                thick - (thick - 7) * k / count,
                thick - (thick - 7) * (k + 1) / count,
            );
            let way = [0, self.s.tail_rise + self.s.tail_curl * k, -1_000];
            let i = self.axis(at, way, length, radii);
            if self.s.tail == Tail::Blade {
                let tissue = &mut self.d.segments[i].tissue;
                self.s.fit.drive(tissue);
                if k > 0 {
                    tissue.veil = Some(Veil {
                        kind: VeilKind::Fin,
                        width_start: (self.s.girth * k * self.s.fin.1 / 100) as u16,
                        width_end: (self.s.girth * (k + 1) * self.s.fin.1 / 100) as u16,
                    });
                }
            }
            at = (i, 255);
        }
    }

    fn veils(&mut self) {
        let lone = self.s.veils.len() == 1;
        for pair in &self.s.veils {
            let span = |mm: i32| (mm * pair.span / 100) as u16;
            let last = pair.rays - 1;
            let (sweep, lift) = (pair.sweep, pair.lift);
            let rays: Vec<([i32; 3], u16)> = (0..=last)
                .map(|k| {
                    // Du bord d'attaque vers l'arrière, le long des côtés d'un carré.
                    let turn = pair.open * k / last;
                    let x = (2_000 - turn).clamp(130, 1_000);
                    let z = (160 + sweep - turn * (1_160 + sweep) / 1_000).max(-1_000);
                    let length = match pair.sail {
                        _ if k == 0 => 72,
                        Sail::Long => 104 - 52 * k / last,
                        Sail::Round => 92 - 10 * k / last,
                        Sail::Train => 50 + 110 * k / last,
                    };
                    // La toile se relève vers le bout et retombe le long du corps.
                    let rise = lift * (last - k) / (2 * last);
                    ([x, rise, z], span(1_080 * length / 100))
                })
                .collect();
            let arm = [
                (
                    [1_000, 300 + lift, sweep / 2 - 80],
                    span(230),
                    (30, 18),
                    span(330),
                ),
                (
                    [1_000, 100 + lift / 2, 330 + sweep / 2],
                    span(300),
                    (18, 11),
                    span(480),
                ),
            ];
            let bulk = if lone { 255 } else { 120 };
            let on = self.slot(pair.along);
            self.d.fan(on, &arm, &rays, (span(600), span(400)), bulk);
        }
    }

    /// Des rames portées au-dessus du sol, le long du corps.
    fn oars(&mut self) {
        let on = self.slot(if self.s.stance > 1 { 500 } else { 700 });
        let kind = if self.s.reversed {
            VeilKind::Fin
        } else {
            VeilKind::Web
        };
        let wide = self.mm(95);
        let mut at = on;
        for (k, (way, length, radii)) in [
            ([1_000, 60, -100], 110, (46, 30)),
            ([1_000, 120, -500], 110, (30, 17)),
            ([700, 60, -1_000], 120, (17, 8)),
        ]
        .into_iter()
        .enumerate()
        {
            let trail = self.s.fit.trail;
            let radii = (
                self.radius(radii.0 * trail / 100),
                self.radius(radii.1 * trail / 100),
            );
            let length = self.mm(length);
            let i = self.d.add(LIMB, at, way, length, radii);
            let s = &mut self.d.segments[i];
            s.mirrored = k == 0;
            s.tissue.joint = if k == 0 { Joint::Ball } else { Joint::Hinge };
            s.tissue.push = muscle(90, 90, 90, 40);
            s.tissue.pull = muscle(40, 90, 90, 40);
            if k > 0 {
                s.tissue.veil = Some(Veil {
                    kind,
                    width_start: wide * k as u16 / 3,
                    width_end: wide * (k as u16 + 1) / 3,
                });
            }
            at = (i, 255);
        }
    }

    /// Deux longs fils souples sur la tête.
    fn feelers(&mut self, head: usize) {
        let mut at = (head, 90);
        for (k, way) in [[500, 1_000, 200], [600, 700, 900], [500, -100, 1_000]]
            .iter()
            .enumerate()
        {
            let k = k as i32;
            let radii = (self.radius(13 - 3 * k), self.radius(10 - 3 * k));
            let length = self.mm(105 * self.s.fit.limbs / 100);
            let i = self.d.add(LIMB, at, *way, length, radii);
            let s = &mut self.d.segments[i];
            s.mirrored = k == 0;
            s.tissue.joint = Joint::Ball;
            (s.tissue.push.bulk, s.tissue.pull.bulk) = (FEELER_BULK, FEELER_BULK);
            at = (i, 255);
        }
    }

    fn organs(&mut self) {
        let mut hosts = self.trunk.clone();
        for kind in &self.s.organs {
            if *kind == OrganKind::Pads {
                continue;
            }
            let Some(host) = (!hosts.is_empty()).then(|| hosts.remove(hosts.len() / 2)) else {
                return;
            };
            self.d.segments[host].tissue.organ = Some(Organ {
                kind: *kind,
                size: self.s.organ_size as u8,
            });
        }
    }

    fn gear(&mut self) {
        let gear = self.s.gear;
        let column = self.s.trunk == Trunk::Column;
        // Un tronc gras ne noie ni les pointes ni les sacs.
        let fat = self.s.fit.fat;
        for k in 0..gear.spikes {
            let on = self.slot(140 + 700 * k / (gear.spikes - 1).max(1));
            // Dressées sur le dos ; sur une colonne, le dos est derrière.
            let way = if column {
                [480, 300, -1_000]
            } else {
                [420, 1_000, -380]
            };
            // Plus longues au milieu.
            let middle = (2 * k - (gear.spikes - 1)).abs() * 30 / gear.spikes;
            let i = self.lobe(
                on,
                way,
                92 * fat / 100 + gear.spike_long * (100 - middle) / 100,
                (24, 3),
            );
            self.d.segments[i].tissue.armor_mm = SPIKE_HORN_MM;
        }
        if gear.extra == Some(Extra::Sacs) {
            let on = self.slot(if column { 620 } else { 420 });
            let way = if column {
                [800, 250, -1_000]
            } else {
                [800, 1_000, -200]
            };
            let i = self.lobe(on, way, 105 * fat / 100, (44, 62));
            self.d.segments[i].tissue.organ = Some(Organ {
                kind: OrganKind::GasSac,
                size: 190,
            });
        }
        if let Some(arms) = gear.arms {
            self.arms(arms);
        }
    }

    /// Une paire de bras portés devant le corps, au-dessus du sol.
    fn arms(&mut self, arms: Arms) {
        let on = self.slot(if self.s.trunk == Trunk::Arch {
            760
        } else {
            860
        });
        let hands: &[([i32; 3], i32, (i32, i32))] = &[
            ([1_000, 150, 250], 88, (46, 40)),
            ([760, 420, 1_000], 105, (40, 29)),
            ([-120, -260, 1_000], 105, (30, 24)),
            ([-160, 60, 1_000], 44, (27, 30)),
        ];
        let hooks: &[([i32; 3], i32, (i32, i32))] = &[
            ([1_000, 150, 250], 88, (46, 38)),
            ([700, 900, 700], 110, (38, 28)),
            ([-60, 250, 1_000], 120, (28, 20)),
            ([-160, -900, 760], 130, (21, 3)),
        ];
        let bones = match arms {
            Arms::Hands => hands,
            Arms::Hooks => hooks,
        };
        let mut at = on;
        for (k, (way, length, radii)) in bones.iter().enumerate() {
            let thick = self.s.fit.brawn;
            let radii = (radii.0 * thick / 100, radii.1 * thick / 100);
            let radii = (self.radius(radii.0), self.radius(radii.1));
            let part = if k == 0 {
                self.s.fit.fat
            } else {
                self.s.fit.half()
            };
            let length = self.mm(*length * part / 100);
            let i = self.d.add(LIMB, at, *way, length, radii);
            let s = &mut self.d.segments[i];
            s.mirrored = k == 0;
            s.tissue.joint = [Joint::Fused, Joint::Ball, Joint::Hinge, Joint::Hinge][k];
            s.tissue.push = muscle(70, 90, 150, 60);
            s.tissue.pull = muscle(60, 90, 150, 60);
            at = (i, 255);
        }
        // Les longueurs du gène sont celles que la peau dessine au bout du bras.
        let (count, length, width) = match arms {
            Arms::Hands => (3, 24, 12),
            Arms::Hooks => (1, 120, 30),
        };
        self.d.segments[at.0].tissue.claws = Some(Claws {
            count,
            length_mm: (self.s.girth * length / 100).min(255) as u8,
            width_mm: (self.s.girth * width / 100).max(2) as u8,
            curve: 130,
        });
    }

    /// Centre de masse approché, en Z : l'axe et les lobes.
    fn balance(&self) -> i32 {
        let (mut sum, mut total) = (0i64, 1i64);
        for (i, s) in self.d.segments.iter().enumerate() {
            if s.tissue.veil.is_some_and(|v| v.kind != VeilKind::Fin) {
                continue;
            }
            let r = i64::from(s.radius_start + s.radius_end) / 2;
            let copies = if s.kind == LIMB { 2 } else { 1 };
            let weight = r * r * i64::from(s.length) * copies;
            sum += weight * i64::from(self.point((i, 128))[2]);
            total += weight;
        }
        (sum / total) as i32
    }

    /// Toutes les pattes descendent au même sol, réparties de part et d'autre du poids.
    fn legs(&mut self) -> Option<()> {
        let pairs = self.s.stance;
        if pairs == 0 {
            return Some(());
        }
        let bottom = |b: &Self, i: usize| {
            let s = &b.d.segments[i];
            let low = b.point((i, 0))[1] - i32::from(s.radius_start);
            low.min(b.point((i, 255))[1] - i32::from(s.radius_end))
        };
        let clearance = self.s.girth * self.s.clearance / 100;
        let belly = self.trunk.iter().map(|i| bottom(self, *i)).min()?;
        let ground = belly - clearance;
        // Ni la tête ni la queue ne touchent le sol.
        let spare = self.s.girth / 10;
        let axes = (0..self.d.segments.len()).filter(|i| self.d.segments[*i].kind == AXIS);
        if axes.map(|i| bottom(self, i)).min()? < ground + spare {
            return None;
        }
        let target = self.balance();
        let mut slots: Vec<(usize, u8)> = Vec::new();
        for k in 0..pairs {
            let along = match self.s.trunk {
                Trunk::Column => 60 + 90 * k,
                _ if pairs == 1 => 0,
                Trunk::Beads => (1_000 * k + 500) / pairs,
                _ => 90 + 820 * k / (pairs - 1),
            };
            slots.push(match self.lobe {
                Some(lobe) if pairs == 1 => (lobe, 235),
                Some(lobe) => (lobe, (235 - 35 * (k % 3)) as u8),
                None => self.slot(along),
            });
        }
        if pairs == 1 && self.lobe.is_none() {
            // Deux pattes : sous le poids.
            let near = (1..20).map(|t| self.slot(t * 50));
            slots[0] = near.min_by_key(|s| (self.point(*s)[2] - target).abs())?;
        }
        let spread = match self.s.trunk {
            Trunk::Column | Trunk::Yoke => self.s.spread * 2,
            _ => self.s.spread,
        };
        let way = |k: i32| (2 * k - (pairs - 1)) * spread / (pairs - 1).max(1);
        // Écart entre le milieu des appuis et le poids, corrigé en penchant toutes les pattes.
        let middle = {
            let of = |k: i32| {
                let hip = self.point(slots[k as usize]);
                let drop = hip[1] - ground;
                hip[2] + drop * way(k) / 1_000
            };
            (of(0) + of(pairs - 1)) / 2
        };
        let drop = (self.point(slots[0])[1] - ground).max(1);
        let lean = ((target - middle) * 1_000 / drop).clamp(-420, 420);
        for k in 0..pairs {
            let front = 2 * k >= pairs;
            let flip = if front && self.s.mirrored_knees {
                -1
            } else {
                1
            };
            self.leg(slots[k as usize], way(k) + lean, flip, ground)?;
        }
        Some(())
    }

    fn leg(&mut self, on: (usize, u8), way: i32, flip: i32, ground: i32) -> Option<()> {
        // Plus il y a de pattes, plus chacune est fine.
        let thigh = self.s.thigh * 10 / [10, 10, 11, 13, 14][self.s.stance as usize - 1];
        let mut at = on;
        if self.lobe.is_none() {
            // La hanche sort du flanc et loge les muscles de la cuisse.
            let host = &self.d.segments[on.0];
            let (a, b) = (i32::from(host.radius_start), i32::from(host.radius_end));
            let flank = a + (b - a) * i32::from(on.1) / 255;
            let reach = (flank * 9 / 10).max(20) as u16;
            let radii = (self.radius(thigh * 14 / 10), self.radius(thigh * 125 / 100));
            let i = self.d.add(LIMB, on, [1_000, -140, way], reach, radii);
            self.d.segments[i].mirrored = true;
            self.d.segments[i].tissue.joint = Joint::Fused;
            at = (i, 255);
        }
        let bones = self.s.posture.bones(way, flip);
        let sole = self.radius(thigh * 3 * self.s.fit.sole / 1_000);
        let drop = self.point(at)[1] - ground - i32::from(sole);
        // Une bête forte n'a pas de pattes grêles, si longues soient-elles.
        let strong = self.s.fit.brawn > 100;
        let stout = if strong {
            drop * 100 / self.s.girth / STOUT
        } else {
            0
        };
        let thigh = thigh.max(stout);
        // Descente de la patte pour une longueur de 100, en 1/1024.
        let fall: i64 = (bones.iter())
            .map(|(way, share)| {
                let norm = way
                    .iter()
                    .map(|c| i64::from(*c).pow(2))
                    .sum::<i64>()
                    .isqrt();
                -i64::from(way[1]) * i64::from(*share) * 1_024 / norm
            })
            .sum();
        if drop < self.s.girth / 4 || fall <= 0 {
            return None;
        }
        let last = bones.len() as i32;
        let thin = if strong { 48 } else { 62 };
        let taper = |k: i32| thigh - (thigh * thin / 100) * k / last;
        for (k, (way, share)) in bones.iter().enumerate() {
            let k = k as i32;
            let length = i64::from(drop) * i64::from(*share) * 1_024 / fall;
            let radii = (self.radius(taper(k)), self.radius(taper(k + 1)));
            let i = self
                .d
                .add(LIMB, at, *way, length.clamp(20, 4_000) as u16, radii);
            self.d.segments[i].tissue.joint = if k == 0 { Joint::Ball } else { Joint::Hinge };
            // Une patte sur un lobe : le lobe est déjà dédoublé.
            at = (i, 255);
        }
        let toe = (drop / 8).clamp(self.s.girth * 30 / 100, self.s.girth * 90 / 100);
        let out = if self.s.posture.is_upright() { 80 } else { 600 };
        let radii = (self.radius(taper(last) * 11 / 10), sole);
        let foot = self
            .d
            .add(LIMB, at, [out, -60, 1_000], toe.max(20) as u16, radii);
        if self.s.fit.web > 0 {
            let wide = self.s.girth * self.s.fit.web / 100;
            self.d.segments[foot].tissue.veil = Some(Veil {
                kind: VeilKind::Web,
                width_start: (wide / 3) as u16,
                width_end: wide as u16,
            });
        }
        let grown = self.s.girth;
        self.d.segments[foot].tissue.claws = Some(Claws {
            count: 2 + (self.s.thigh % 3) as u8,
            length_mm: (grown * 22 / 100) as u8,
            width_mm: (grown * 9 / 100).max(2) as u8,
            curve: 35,
        });
        if self.s.organs.contains(&OrganKind::Pads) {
            self.d.segments[foot].tissue.organ = Some(Organ {
                kind: OrganKind::Pads,
                size: self.s.organ_size as u8,
            });
        }
        let (push, pull) = (self.d.push, self.d.pull);
        let hip = if self.lobe.is_none() {
            at.0 - bones.len()
        } else {
            at.0 + 1 - bones.len()
        };
        for i in hip..=foot {
            let tissue = &mut self.d.segments[i].tissue;
            (tissue.push, tissue.pull, tissue.foot) = (push, pull, self.s.foot);
        }
        Some(())
    }
}

/// Réglage d'un corps sur ses cibles : masse, puis effort des pattes.
#[derive(Clone, Copy, Debug)]
struct Tuning {
    mass_g: u64,
    /// Millièmes, de pattes faibles à leviers longs jusqu'aux pattes de sprinteuse.
    drive: i32,
    /// Épaisseur de cuirasse, en millièmes du rayon du corps.
    armor_pm: u32,
}

impl Tuning {
    fn of(traits: &SpeciesTraits) -> Self {
        Self {
            mass_g: traits.mass_g(),
            drive: 120 + i32::from(traits.speed.min(63)) * 13,
            armor_pm: u32::from(traits.defence.min(63)).saturating_sub(16) * 3,
        }
    }
}

/// Plus petite racine cubique entière de `value · 10^9 / by`, soit l'échelle en millièmes.
pub(crate) fn cube_scale(value: u64, by: u64) -> u32 {
    let wanted = u128::from(value) * 1_000_000_000 / u128::from(by.max(1));
    let (mut lo, mut hi) = (1u32, 100_000u32);
    while lo < hi {
        let mid = (lo + hi) / 2;
        if u128::from(mid).pow(3) < wanted {
            lo = mid + 1;
        } else {
            hi = mid;
        }
    }
    lo
}

/// Bornes de taille d'un corps : carrure, hauteur et masse, extrêmes compris.
#[derive(Clone, Copy, Debug)]
pub(crate) struct Window {
    pub bulk_cm2: (u64, u64),
    pub height_mm: (u64, u64),
    /// Hauteur que cherchent les pattes d'un corps hors des bornes.
    pub aim_mm: u64,
    pub mass_g: (u64, u64),
}

impl Window {
    /// L'échelle, en millièmes, qui donne à ce corps la carrure voulue sans sortir des bornes de
    /// masse. Au pied de la lettre, elles ne laissent parfois rien : [`Window::holds`] tranche.
    fn scale(&self, own: Presence, mass_g: u64, wanted_cm2: u64) -> u64 {
        let wide = |cm2: u64| (cm2 * 1_000_000 / own.bulk_cm2.max(1)).isqrt();
        let heavy = |g: u64| u64::from(cube_scale(g, mass_g));
        let low = wide(self.bulk_cm2.0 * 102 / 100).max(heavy(self.mass_g.0 * 102 / 100));
        let high = wide(self.bulk_cm2.1 * 98 / 100).min(heavy(self.mass_g.1 * 98 / 100));
        wide(wanted_cm2).max(low).min(high).clamp(20, 20_000)
    }

    fn holds(&self, own: Presence, mass_g: u64) -> bool {
        let within = |(low, high): (u64, u64), v: u64| (low..=high).contains(&v);
        within(self.bulk_cm2, own.bulk_cm2)
            && within(self.height_mm, own.height_mm)
            && within(self.mass_g, mass_g)
    }
}

impl Model {
    /// Pattes d'un plan de [`families`].
    fn of(recipe: Recipe) -> Self {
        let genes = recipe.segments().iter();
        let legs = genes.map(|s| {
            let sail = s.tissue.veil.is_some_and(|v| v.kind == VeilKind::Membrane);
            s.kind == LIMB && s.tissue.joint != Joint::Fused && !sail
        });
        Self {
            legs: legs.collect(),
            recipe,
        }
    }

    fn finish(&self, t: &Tuning) -> Result<Recipe, RecipeError> {
        let mut scale = 1_000;
        let mut made = self.scaled(scale, t)?;
        for _ in 0..3 {
            let mass = Body::of(&made).mass_g;
            if mass.abs_diff(t.mass_g) * 100 <= t.mass_g * 2 {
                break;
            }
            scale = (u64::from(scale) * u64::from(cube_scale(t.mass_g, mass)) / 1_000) as u32;
            made = self.scaled(scale.clamp(20, 20_000), t)?;
        }
        Ok(made)
    }

    fn scaled(&self, scale: u32, t: &Tuning) -> Result<Recipe, RecipeError> {
        let mut segments = self.recipe.segments().to_vec();
        for (s, leg) in segments.iter_mut().zip(&self.legs) {
            if *leg {
                s.tissue.push.bulk = (25 + 225 * t.drive / 1_000) as u8;
                s.tissue.push.lever = (170 - 160 * t.drive / 1_000) as u8;
            }
            if s.kind == AXIS && t.armor_pm > 0 {
                let radius = u32::from(s.radius_start.max(s.radius_end)) * scale / 1_000;
                s.tissue.armor_mm = (radius * t.armor_pm / 1_000).clamp(1, 120) as u8;
            }
        }
        let parts = self.recipe.parts().to_vec();
        let model = Recipe::with_parts(segments, parts, self.recipe.diet())?;
        rebuilt(&model, &Build::uniform(scale))
    }
}

/// Debout sans tomber, solide, et capable d'aller quelque part.
fn viable(body: &Body, c: &Capabilities, target_g: u64) -> bool {
    let (rear, front) = body.stance_z_mm;
    let weight = body.center_of_mass_mm[2];
    let stands = match c.ground.legs {
        0 => true,
        // Deux pattes : le poids au-dessus des pieds, à un rattrapage près.
        1 | 2 => {
            let slack = (body.leg_length_mm / 12) as i32;
            (rear - slack..=front + slack).contains(&weight)
        }
        _ => {
            let edge = (front - rear) / 12;
            (rear + edge..=front - edge).contains(&weight)
        }
    };
    stands
        && !c.ground.fragile
        && c.mass_g.abs_diff(target_g) * 100 <= target_g * MASS_SWING_PC
        && (c.ground.sprint_mm_s >= LEAST_RUN || c.swim.surface_mm_s >= LEAST_SWIM)
}

/// Un chasseur de ce genre dont la pointe tombe entre `sprint_min` et `sprint_max` (mm/s). La
/// masse, la forme et tout ce qui n'est pas le trait de genre viennent de la graine.
///
/// Des bornes hors de [`HunterKind::pace`] y sont ramenées. Si aucun essai ne tient, rend le
/// chasseur fixe de [`families`] réglé au plus près.
pub fn hunter_body(kind: HunterKind, seed: u64, sprint_min: u64, sprint_max: u64) -> Recipe {
    hunter_drawn(kind, seed, sprint_min, sprint_max).0
}

/// Comme [`hunter_body`], avec le nombre d'essais rejetés ; [`TRIES`] : c'est le repli.
pub fn hunter_drawn(
    kind: HunterKind,
    seed: u64,
    sprint_min: u64,
    sprint_max: u64,
) -> (Recipe, u32) {
    let mut rng = SplitMix64::new(seed ^ (0x4A17_E500 + kind as u64));
    let span = kind.within_reach(sprint_min, sprint_max);
    let mut long = 100;
    for failed in 0..TRIES {
        // Chaque genre part d'un autre avant : les trois chasseurs d'une graine diffèrent.
        let turn = if failed < HELD {
            seed.wrapping_add(3 * kind as u64)
        } else {
            rng.next_u64()
        };
        let sketch = Sketch::draw(&mut rng, Role::Hunter(kind), long, turn);
        let mass_g = kind.mass_g() * rng.range(84, 116) as u64 / 100;
        if sketch.familiar() {
            continue;
        }
        let Some(model) = sketch.body() else {
            continue;
        };
        match drive(&model, mass_g, span) {
            Ok((recipe, c)) => {
                let body = Body::of(&recipe);
                if viable(&body, &c, mass_g)
                    && c.mass_g.abs_diff(kind.mass_g()) * 100 <= kind.mass_g() * MASS_SWING_PC
                    && kind.fits(&recipe, &body, &c)
                {
                    return (recipe, failed);
                }
            }
            // Trop vite ou trop lent de naissance : l'essai suivant change de pattes.
            Err(Miss::Fast) => long = (long * 88 / 100).max(40),
            Err(Miss::Slow) => long = (long * 114 / 100).min(260),
            Err(Miss::Broken) => {}
        }
    }
    (safe_hunter(kind, span), TRIES)
}

enum Miss {
    Fast,
    Slow,
    Broken,
}

/// Cherche l'effort des pattes qui met la pointe dans les bornes.
fn drive(
    model: &Model,
    mass_g: u64,
    (min, max): (u64, u64),
) -> Result<(Recipe, Capabilities), Miss> {
    let (mut lo, mut hi) = (0, 1_000);
    let mut miss = Miss::Broken;
    for _ in 0..8 {
        let t = Tuning {
            mass_g,
            drive: (lo + hi) / 2,
            armor_pm: 0,
        };
        let recipe = model.finish(&t).map_err(|_| Miss::Broken)?;
        let c = Capabilities::of(&recipe);
        if c.ground.sprint_mm_s > max {
            (hi, miss) = (t.drive, Miss::Fast);
        } else if c.ground.sprint_mm_s < min {
            (lo, miss) = (t.drive, Miss::Slow);
        } else {
            return Ok((recipe, c));
        }
    }
    Err(miss)
}

/// Le chasseur fixe, pattes raccourcies ou allongées jusqu'à tenir dans les bornes.
fn safe_hunter(kind: HunterKind, (min, max): (u64, u64)) -> Recipe {
    let plan = match kind {
        HunterKind::Runner => families::hunter(),
        HunterKind::Ambush => families::ambusher(),
        HunterKind::Sky => families::plunger(),
    }
    .expect("fixed plan");
    let gap = |r: &Recipe| {
        let v = Capabilities::of(r).ground.sprint_mm_s;
        min.saturating_sub(v) + v.saturating_sub(max)
    };
    let mut best = plan.clone();
    for legs in [1_000, 850, 720, 610, 520, 440, 370, 1_150, 1_300] {
        let shape = Build {
            legs,
            ..Build::uniform(1_000)
        };
        let Ok(shaped) = rebuilt(&plan, &shape) else {
            continue;
        };
        let model = Model::of(shaped);
        if let Ok((recipe, _)) = drive(&model, kind.mass_g(), (min, max)) {
            if kind.suits(&recipe) {
                return recipe;
            }
        }
        for drive in [0, 1_000] {
            let t = Tuning {
                mass_g: kind.mass_g(),
                drive,
                armor_pm: 0,
            };
            if let Ok(recipe) = model.finish(&t) {
                if gap(&recipe) < gap(&best) && kind.suits(&recipe) {
                    best = recipe;
                }
            }
        }
    }
    best
}

/// Le corps d'une espèce du site : la taille fait la masse, la vitesse les pattes et leurs
/// muscles, la défense la cuirasse, la chair le régime et le regard, l'obscurité de grands yeux
/// et une lanterne ; le reste vient de la graine.
///
/// Pour les espèces d'une même faune, donner des graines qui se suivent : le tronc change à chaque
/// graine (cycle de 6), l'avant du corps aussi (cycle de 7).
pub fn species_body(traits: &SpeciesTraits, seed: u64) -> Recipe {
    species_drawn(traits, seed).0
}

/// Comme [`species_body`], avec le nombre d'essais rejetés ; [`TRIES`] : c'est le repli.
pub fn species_drawn(traits: &SpeciesTraits, seed: u64) -> (Recipe, u32) {
    let mut rng = SplitMix64::new(seed ^ 0x5BEC_1E50);
    let t = Tuning::of(traits);
    for failed in 0..TRIES {
        let turn = if failed < HELD { seed } else { rng.next_u64() };
        let sketch = Sketch::draw(&mut rng, Role::Species(*traits), 100, turn);
        if let Some(recipe) = sketch.settled(&t) {
            return (recipe, failed);
        }
    }
    // Repli : le chapelet, qui tient debout à toutes les tailles.
    let plan = Model::of(families::beads().expect("fixed plan"));
    let recipe = plan.finish(&t).unwrap_or(plan.recipe);
    (recipe, TRIES)
}

/// Un corps d'espèce du monde, et le plan dont il sort.
#[derive(Clone, Debug)]
pub(crate) struct Drawn {
    pub recipe: Recipe,
    pub trunk: Trunk,
    pub front: Front,
    pub posture: Posture,
    pub tail: Tail,
    /// Paires de voiles.
    pub veils: u32,
}

/// Le plan d'une espèce du monde, dû à sa graine seule : le milieu le transforme ensuite.
#[derive(Clone, Debug)]
pub(crate) struct Identity(Sketch);

/// Le plan que cette graine essaie en premier, et garde presque toujours : bien moins cher que
/// [`identity`], pour sauter une graine dont le plan est déjà pris.
pub(crate) fn first_plan(traits: &SpeciesTraits, seed: u64) -> (Trunk, Front) {
    let mut rng = SplitMix64::new(seed ^ 0x5BEC_1E50);
    let sketch = Sketch::draw(&mut rng, Role::Species(*traits), 100, seed);
    (sketch.trunk, sketch.face.front)
}

/// Le plan de cette graine ; `mass_g` : masse d'essai. Sous le joueur : peu d'yeux, une petite bouche.
/// Aucun repli : `None` si aucun essai ne tient.
pub(crate) fn identity(
    traits: &SpeciesTraits,
    mass_g: u64,
    gear: Gear,
    level: i32,
    seed: u64,
) -> Option<Identity> {
    let mut rng = SplitMix64::new(seed ^ 0x5BEC_1E50);
    let t = Tuning {
        mass_g,
        armor_pm: 0,
        ..Tuning::of(traits)
    };
    (0..TRIES).find_map(|failed| {
        let turn = if failed < HELD { seed } else { rng.next_u64() };
        let mut sketch = Sketch::draw(&mut rng, Role::Species(*traits), 100, turn);
        sketch.gear = gear;
        // Les antennes et les sacs sont la marque d'une espèce plus avancée.
        sketch.others.retain(|l| *l != Limbs::Feeler);
        if gear.extra == Some(Extra::Feelers) {
            sketch.others.push(Limbs::Feeler);
        }
        sketch.fit = sketch.fit.at_level(level, !sketch.veils.is_empty());
        // Une bête sans patte reste au ras du sol : jamais l'égale du joueur en hauteur.
        if level >= 0 && sketch.stance == 0 {
            return None;
        }
        if level < 0 {
            sketch.face.looks.truncate(2);
            sketch.organs.truncate(1);
            sketch.face.mouth.1 = sketch.face.mouth.1 * 3 / 4;
        }
        sketch.settled(&t)?;
        Some(Identity(sketch))
    })
}

impl Identity {
    pub(crate) fn plan(&self) -> (Trunk, Front) {
        (self.0.trunk, self.0.face.front)
    }

    /// Deux pattes ou moins et deux bras : trop près de nous ([`Sketch::familiar`]).
    pub(crate) fn takes_arms(&self) -> bool {
        self.0.stance >= 2
    }

    pub(crate) fn is_winged(&self) -> bool {
        !self.0.veils.is_empty()
    }

    /// Garde au sol dans ce milieu, en % du rayon de référence : jamais hors de sa plage.
    pub(crate) fn clearance(&self, fit: &Fit, nudge: i32) -> i32 {
        let (low, high) = fit.clearance;
        (self.0.clearance * fit.limbs / 100 * nudge / 100).clamp(low, high)
    }

    /// Le même plan dans son milieu, à cette carrure, dans la première des fenêtres qui lui va.
    /// `nudge` : petit écart de port, en %, d'un essai à l'autre. `None` si le corps ne tient pas.
    pub(crate) fn adapted(
        &self,
        traits: &SpeciesTraits,
        (wanted_cm2, armor_pm): (u64, u32),
        windows: &[Window],
        gear: Gear,
        fit: Fit,
        nudge: [i32; 3],
    ) -> Option<Drawn> {
        let mut sketch = self.0.clone();
        (sketch.gear, sketch.fit) = (gear, fit);
        sketch.clearance = self.clearance(&fit, nudge[0]);
        sketch.spread = sketch.spread * nudge[1] / 100;
        // Une patte longue est fine, une patte courte est forte.
        sketch.thigh = sketch.thigh * (400 - fit.limbs) / 300 * nudge[2] / 100 * fit.brawn / 100;
        sketch.stretch = sketch.stretch * fit.stretch / 100;
        sketch.face.stalk.1 = sketch.face.stalk.1 * fit.half() / 100;
        if fit.sole >= 150 {
            sketch.foot = Foot::Plantigrade;
        }
        if fit.swims {
            if sketch.stance == 1 {
                sketch.reversed = true;
                sketch.others.retain(|l| *l != Limbs::Oar);
                sketch.others.push(Limbs::Oar);
            } else {
                sketch.tail = Tail::Blade;
                sketch.fin = (4, sketch.fin.1.max(58));
                sketch.tail_rise = sketch.tail_rise.clamp(350, 500);
                sketch.tail_curl = -90;
            }
        }
        if sketch.familiar() {
            return None;
        }
        let t = Tuning {
            armor_pm,
            ..Tuning::of(traits)
        };
        let fitted = |w: &Window| sketch.clone().sized(&t, wanted_cm2, w);
        Some(Drawn {
            recipe: windows.iter().find_map(fitted)?,
            trunk: sketch.trunk,
            front: sketch.face.front,
            posture: sketch.posture,
            tail: sketch.tail,
            veils: sketch.veils.len() as u32,
        })
    }
}

/// Dessin de la robe.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Motif {
    Spots,
    Bands,
    Mesh,
}

impl Motif {
    /// Bornes de `feed_ppm`, `kill_ppm` et `axis_pm` qui donnent ce dessin.
    pub(crate) fn ranges(self) -> [(i32, i32); 3] {
        match self {
            Self::Spots => [(34_000, 36_500), (62_600, 63_400), (1_000, 1_200)],
            Self::Bands => [(34_000, 38_000), (60_600, 61_500), (2_000, 2_700)],
            Self::Mesh => [(30_000, 36_000), (59_000, 60_000), (1_000, 1_200)],
        }
    }
}

/// La peau d'une espèce, en entiers : à traduire en `Pattern` et en préréglage de peau.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Hide {
    /// Rouge, vert, bleu (sRGB) : le fond, puis le motif.
    pub base: [u8; 3],
    pub accent: [u8; 3],
    pub motif: Motif,
    /// Réaction-diffusion, en millionièmes.
    pub feed_ppm: u32,
    pub kill_ppm: u32,
    /// En millièmes, jamais sous 1 000 (perdu côté Godot) ; au-delà, le motif s'allonge en travers
    /// du corps.
    pub axis_pm: u32,
    /// Graine du motif, assez petite pour un entier signé de Godot.
    pub seed: u32,
    /// Relief de la peau, en millièmes.
    pub relief_pm: u32,
    pub down: bool,
}

/// Teintes de fond, en degrés : ocres, verts, bleus, violets. Ni rouge ni orangé vif, réservés à
/// la marque des chasseurs.
const HUES: [(i32, i32); 5] = [(48, 62), (75, 130), (165, 200), (205, 240), (262, 300)];

/// Teinte en degrés, saturation et valeur en %.
pub(crate) fn rgb(hue: i32, saturation: i32, value: i32) -> [u8; 3] {
    let channel = |shift: i32| {
        let k = (shift * 60 + hue) % 360;
        let dip = k.min(240 - k).clamp(0, 60);
        ((value * 6_000 - value * saturation * dip) * 255 / 600_000) as u8
    };
    [channel(5), channel(3), channel(1)]
}

/// La robe d'une espèce : même graine, même peau.
pub fn hide(seed: u64) -> Hide {
    let mut rng = SplitMix64::new(seed ^ 0x0C0A_7000);
    let (lo, hi) = pick(&mut rng, &HUES);
    let hue = rng.range(lo, hi);
    let value = rng.range(22, 62);
    let base = rgb(hue, rng.range(14, 46), value);
    // Le motif tranche : bien plus sombre ou bien plus clair, parfois d'une autre famille.
    let (lo, hi) = if rng.chance(40) {
        pick(&mut rng, &HUES)
    } else {
        (hue, hue)
    };
    let far = if value > 42 { value - 30 } else { value + 34 };
    let accent = rgb(rng.range(lo, hi), rng.range(20, 60), far);
    let motif = pick(&mut rng, &[Motif::Spots, Motif::Bands, Motif::Mesh]);
    let [feed, kill, axis] = motif.ranges();
    let mut within = |(lo, hi): (i32, i32)| rng.range(lo, hi) as u32;
    Hide {
        base,
        accent,
        motif,
        feed_ppm: within(feed),
        kill_ppm: within(kill),
        axis_pm: within(axis),
        seed: within((1, i32::MAX)),
        relief_pm: within((150, 900)),
        down: within((0, 99)) < 35,
    }
}
