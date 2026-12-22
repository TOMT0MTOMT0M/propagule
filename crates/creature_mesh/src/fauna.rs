//! La faune d'une partie (spec 012) : des corps tirés d'une graine, en entiers.
//!
//! Une **esquisse** ([`Sketch`]) tire chaque trait du corps à part : tronc, paires de membres et
//! leur rôle, port, cou, tête, queue, pièces, organes. Un seul trait est exagéré ([`Accent`]).
//! L'esquisse se déplie en recette, puis [`Capabilities`] juge : ce qui ne tient pas debout, ne
//! va nulle part ou ne remplit pas son rôle est rejeté, et l'on retire ([`TRIES`] fois au plus).
//!
//! Fonctions pures : même graine, mêmes octets. Toutes les constantes sont à régler.

use crate::families;
use crate::samples::{muscle, rebuilt, Build, Draft};
use creature_core::capabilities::Flight;
use creature_core::part::{PART_SIZE_RANGE, UNDER};
use creature_core::tissue::{Claws, Foot, Joint, Organ, OrganKind, Veil, VeilKind};
use creature_core::{
    Body, Capabilities, Diet, Layout, Part, PartKind, Place, Recipe, RecipeError, SegmentKind,
    SplitMix64,
};

/// Essais avant le repli sur un plan sûr.
pub const TRIES: u32 = 32;
/// Écart de masse permis autour de la cible, en %.
const MASS_SWING_PC: u64 = 20;
/// Rayon de référence du tronc, en mm, avant la mise à l'échelle : ordinaire, puis porté par des
/// voiles, dont les rayons ont une épaisseur fixe.
const GIRTH: i32 = 120;
const WINGED_GIRTH: i32 = 64;
/// Au-delà, des voiles ne portent plus rien de crédible.
const WINGED_MASS_G: u64 = 30_000;
/// Une bête va quelque part si elle court ou nage au moins à cette vitesse.
const LEAST_RUN: u64 = 500;
const LEAST_SWIM: u64 = 400;
/// Finesse d'un Aplomb, corps compris, en millièmes.
const LEAST_SOAR_PM: u64 = 5_000;
/// Envergure d'un Aplomb : il doit passer entre les arbres de la rive.
const WIDEST_SKY_MM: i32 = 5_600;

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
enum Trunk {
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
    Neck,
    Veil,
    Head,
    Count,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Posture {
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

    fn upright(self) -> bool {
        matches!(self, Self::Zigzag | Self::Pillar | Self::Stilt)
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Reach {
    None,
    Short,
    Long,
}

/// Où le cou mène la tête.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Bearing {
    Ahead,
    /// Au bout d'un mât.
    Mast,
    /// Monte puis retombe.
    Crook,
    Under,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Skull {
    Wedge,
    /// Plus gros au bout qu'à la nuque.
    Bulb,
    /// Des lobes de part et d'autre.
    Hammer,
    /// Une boule sans museau.
    Ball,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Tail {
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
    /// Paires d'appui, de l'arrière vers l'avant.
    stance: i32,
    posture: Posture,
    mirrored_knees: bool,
    spread: i32,
    clearance: i32,
    thigh: i32,
    foot: Foot,
    others: Vec<Limbs>,
    neck: Reach,
    bearing: Bearing,
    skull: Skull,
    head: (i32, i32),
    head_rise: i32,
    tail: Tail,
    tail_rise: i32,
    tail_curl: i32,
    /// Segments d'une queue en lame, et sa hauteur.
    fin: (i32, i32),
    /// Part de l'envergure de référence.
    span: i32,
    rays: usize,
    sail: Sail,
    /// Bord d'attaque tiré vers l'avant ou l'arrière, et relevé, en millièmes.
    sweep: i32,
    lift: i32,
    /// Longueur des rayons d'une seconde paire, en mm ; 0 : pas de seconde paire.
    second_veil: i32,
    eyes: Vec<(i32, u8, i32)>,
    mouth: (u8, i32),
    diet: Diet,
    organs: Vec<OrganKind>,
    organ_size: i32,
    fast: i32,
}

/// Ce que l'on demande au corps.
#[derive(Clone, Copy, Debug)]
enum Role {
    Hunter(HunterKind),
    Species(SpeciesTraits),
}

fn pick<T: Copy>(rng: &mut SplitMix64, from: &[T]) -> T {
    from[rng.range(0, from.len() as i32 - 1) as usize]
}

impl Sketch {
    /// `long` : correction de la hauteur des pattes, en %, d'un essai à l'autre.
    fn draw(rng: &mut SplitMix64, role: Role, long: i32) -> Self {
        use HunterKind::{Ambush, Runner, Sky};
        let light = matches!(role, Role::Species(t) if t.mass_g() <= WINGED_MASS_G);
        let winged = match role {
            Role::Hunter(kind) => kind == Sky,
            Role::Species(_) => light && rng.chance(28),
        };
        let accent = match role {
            _ if winged => pick(rng, &[Accent::Veil, Accent::Neck, Accent::Head]),
            Role::Hunter(Ambush) => pick(rng, &[Accent::Head, Accent::Count]),
            _ => pick(
                rng,
                &[Accent::Legs, Accent::Neck, Accent::Head, Accent::Count],
            ),
        };
        let trunk = match role {
            _ if winged => pick(rng, &[Trunk::Drop, Trunk::Drop, Trunk::Column, Trunk::Arch]),
            Role::Hunter(Ambush) => pick(
                rng,
                &[
                    Trunk::Slab,
                    Trunk::Slab,
                    Trunk::Yoke,
                    Trunk::Beads,
                    Trunk::Drop,
                ],
            ),
            Role::Hunter(_) => pick(
                rng,
                &[
                    Trunk::Drop,
                    Trunk::Beads,
                    Trunk::Arch,
                    Trunk::Yoke,
                    Trunk::Column,
                ],
            ),
            Role::Species(_) => pick(
                rng,
                &[
                    Trunk::Drop,
                    Trunk::Slab,
                    Trunk::Beads,
                    Trunk::Column,
                    Trunk::Arch,
                    Trunk::Yoke,
                ],
            ),
        };
        let hunts = matches!(role, Role::Hunter(_));
        let stance = match accent {
            Accent::Count => rng.range(4, 5),
            _ if winged => rng.range(1, 3),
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
        let neck = match accent {
            Accent::Neck => Reach::Long,
            _ if rng.chance(45) => Reach::None,
            _ => Reach::Short,
        };
        // Le museau effilé est rare : en nombre, il donne une faune de reptiles.
        let skull = pick(
            rng,
            &[
                Skull::Wedge,
                Skull::Bulb,
                Skull::Bulb,
                Skull::Hammer,
                Skull::Hammer,
                Skull::Ball,
                Skull::Ball,
            ],
        );
        let head = if accent == Accent::Head {
            (rng.range(85, 125), rng.range(170, 260))
        } else {
            (rng.range(42, 66), rng.range(90, 170))
        };
        let head = if skull == Skull::Ball {
            (head.0, head.0 * 7 / 10)
        } else {
            head
        };
        let tail = pick(
            rng,
            &[Tail::None, Tail::None, Tail::Short, Tail::Long, Tail::Blade],
        );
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
        // Un chasseur regarde devant lui, une proie autour d'elle.
        let first = if flesh {
            (rng.range(130, 190), rng.range(30, 56) as u8)
        } else {
            (rng.range(40, 110), rng.range(36, 64) as u8)
        };
        let big = rng.range(34, 62) + if dark { 26 } else { 0 };
        let mut eyes = vec![(first.0, first.1, big)];
        if rng.chance(35) {
            eyes.push((250 - first.0, first.1, big * 6 / 10));
        }
        let mouth = if rng.chance(65) {
            255
        } else {
            rng.range(130, 200) as u8
        };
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
            girth: if winged { WINGED_GIRTH } else { GIRTH },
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
            neck,
            bearing: pick(
                rng,
                &[
                    Bearing::Ahead,
                    Bearing::Mast,
                    Bearing::Crook,
                    Bearing::Under,
                ],
            ),
            skull,
            head,
            head_rise: rng.range(-420, 120),
            tail,
            tail_rise,
            tail_curl,
            fin: (rng.range(2, 4), rng.range(22, 62)),
            span: rng.range(64, 84) + if accent == Accent::Veil { 16 } else { 0 },
            sail: pick(rng, &[Sail::Long, Sail::Round, Sail::Train]),
            sweep: rng.range(-420, 420),
            lift: rng.range(-60, 620),
            rays: rng.range(3, 6) as usize,
            second_veil: match rng.range(0, 3) {
                0 => 420,
                1 => 860,
                _ => 0,
            },
            eyes,
            mouth: (mouth, rng.range(50, 85)),
            diet: if flesh { Diet::Omnivore } else { Diet::Grazer },
            organs,
            organ_size: rng.range(28, 72),
            fast: 60 + tempo * 5,
        }
    }

    /// Proportions qu'on a déjà vues dans un musée ou un pré, ou illisibles.
    fn familiar(&self) -> bool {
        let standing = self.posture.upright();
        // Un corps qu'aucun animal ne porte : lui seul garde le droit au petit nombre de pattes.
        let odd = matches!(self.trunk, Trunk::Column | Trunk::Yoke);
        // Au bout d'un lobe, plus de trois pattes font une grappe.
        if self.trunk == Trunk::Yoke && self.stance > 3 {
            return true;
        }
        let level = matches!(self.tail, Tail::Blade | Tail::Short) && self.tail_rise < 350;
        match self.stance {
            // Un bipède à bras, à queue en balancier, à long cou, ou droit comme un homme.
            1 => {
                self.trunk != Trunk::Yoke
                    || self.others.contains(&Limbs::Feeler)
                    || self.tail != Tail::None
                    || self.neck == Reach::Long
            }
            // Un quadrupède à long cou et à queue ; un quadrupède ordinaire.
            2 => {
                (self.neck == Reach::Long && self.tail != Tail::None)
                    || self.tail == Tail::Long
                    || (!odd && (standing || level))
            }
            // L'insecte et l'araignée.
            3 | 4 => {
                self.posture == Posture::Arched
                    && self.trunk == Trunk::Drop
                    && self.neck == Reach::None
            }
            _ => false,
        }
    }

    fn body(&self) -> Option<Model> {
        Builder::new(self).build()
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
                Limbs::Feeler => self.feelers(head),
            }
        }
        self.organs();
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
        for (way, length, radii) in bones {
            let on = (self.trunk.last().copied()).map_or((0, 0), |last| (last, 255));
            let i = self.axis(on, way, length, radii);
            // Sans patte, ou avec une queue en lame, l'axe est le moteur.
            let drives = self.s.stance == 0 || self.s.tail == Tail::Blade;
            let bulk = if drives { 60 } else { 18 };
            let tissue = &mut self.d.segments[i].tissue;
            (tissue.push.bulk, tissue.pull.bulk) = (bulk, bulk);
            self.trunk.push(i);
        }
        match self.s.trunk {
            Trunk::Slab => {
                for along in [180, 500, 800] {
                    let reach = 130 - (along - 500i32).abs() / 10;
                    self.lobe(self.slot(along), [1_000, 40, 0], reach, (70, 34));
                }
            }
            Trunk::Yoke => {
                let up = 60 + self.s.rise.max(0);
                let reach = 190 + self.s.spread / 5;
                self.lobe = Some(self.lobe(self.slot(500), [1_000, up, 0], reach, (78, 46)));
            }
            _ => {}
        }
    }

    /// De la chair portée par l'axe, sans articulation. Jamais vers le bas : ce n'est pas un appui.
    fn lobe(&mut self, on: (usize, u8), way: [i32; 3], reach: i32, radii: (i32, i32)) -> usize {
        let (length, radii) = (self.mm(reach), (self.radius(radii.0), self.radius(radii.1)));
        let i = self.d.add(LIMB, on, way, length, radii);
        self.d.segments[i].mirrored = true;
        self.d.segments[i].tissue.joint = Joint::Fused;
        self.d.segments[i].tissue.push.bulk = 0;
        i
    }

    /// Cou puis tête, avec ses pièces. Rend la tête.
    fn head(&mut self) -> usize {
        let front = self.trunk[self.trunk.len() - 1];
        let mut at = (front, 255);
        let mut girth = 52;
        let ways: Vec<[i32; 3]> = match (self.s.neck, self.s.bearing) {
            (Reach::None, _) => vec![],
            (Reach::Short, Bearing::Under) => vec![[0, -700, 1_000]],
            (Reach::Short, Bearing::Ahead) => vec![[0, 100, 1_000]],
            (Reach::Short, _) => vec![[0, 900, 1_000]],
            (Reach::Long, Bearing::Ahead) => vec![[0, 60, 1_000]; 4],
            (Reach::Long, Bearing::Mast) => {
                vec![
                    [0, 600, 1_000],
                    [0, 1_000, 160],
                    [0, 1_000, 40],
                    [0, 1_000, 40],
                ]
            }
            (Reach::Long, Bearing::Crook) => vec![
                [0, 1_000, 500],
                [0, 1_000, 260],
                [0, 500, 1_000],
                [0, -700, 1_000],
                [0, -1_000, 400],
            ],
            (Reach::Long, Bearing::Under) => {
                vec![[0, 200, 1_000], [0, -300, 1_000], [0, -700, 1_000]]
            }
        };
        for way in ways {
            let next = (girth * 9 / 10).max(30);
            at = (self.axis(at, way, 78, (girth, next)), 255);
            girth = next;
        }
        let (r, long) = self.s.head;
        let radii = match self.s.skull {
            Skull::Wedge => (r, r * 55 / 100),
            Skull::Bulb => (r * 62 / 100, r),
            Skull::Hammer => (r * 80 / 100, r * 58 / 100),
            Skull::Ball => (r * 90 / 100, r),
        };
        let rise = match self.s.bearing {
            Bearing::Under | Bearing::Crook => self.s.head_rise - 500,
            _ => self.s.head_rise,
        };
        let head = self.axis(at, [0, rise, 1_000], long, radii);
        if self.s.skull == Skull::Hammer {
            self.lobe(
                (head, 200),
                [1_000, 60, 120],
                r * 13 / 10,
                (r * 52 / 100, r * 34 / 100),
            );
        }
        let size = |mm: i32| (mm as u16).clamp(PART_SIZE_RANGE.0, PART_SIZE_RANGE.1);
        let (length, start, end) = {
            let s = &self.d.segments[head];
            let mm = [s.length, s.radius_start, s.radius_end].map(i32::from);
            (mm[0], mm[1], mm[2])
        };
        // Une paire d'yeux s'arrête avant l'arrondi du museau.
        let bridge = length * 255 / (length + end);
        for (attach, angle, big) in &self.s.eyes {
            let attach = attach * bridge / 200;
            let attach = attach.clamp(20, bridge);
            let here = start + (end - start) * attach / 255;
            self.parts.push(Part {
                kind: PartKind::Eye,
                place: Place {
                    segment: head as u8,
                    attach: attach as u8,
                    angle: *angle,
                },
                size: size(here * big / 100),
                mirrored: true,
            });
        }
        self.parts.push(Part {
            kind: PartKind::Mouth,
            place: Place {
                segment: head as u8,
                attach: self.s.mouth.0,
                angle: UNDER,
            },
            size: size(length * self.s.mouth.1 / 100),
            mirrored: false,
        });
        head
    }

    fn tail(&mut self) {
        let (count, length, thick) = match self.s.tail {
            Tail::None => return,
            Tail::Short => (2, 55, 44),
            Tail::Long => (7, 82, 42),
            Tail::Blade => (self.s.fin.0, 95, 46),
        };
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
                (tissue.push.bulk, tissue.pull.bulk) = (60, 60);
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
        let span = |mm: i32| (mm * self.s.span / 100) as u16;
        let count = self.s.rays;
        let (sweep, lift) = (self.s.sweep, self.s.lift);
        let rays = |long: i32| -> Vec<([i32; 3], u16)> {
            let last = count as i32 - 1;
            (0..=last)
                .map(|k| {
                    // Du bord d'attaque vers l'arrière, le long des côtés d'un carré.
                    let turn = 2_000 * k / last;
                    let x = (2_000 - turn).clamp(130, 1_000);
                    let z = (160 + sweep - turn * (1_160 + sweep) / 1_000).max(-1_000);
                    let length = match self.s.sail {
                        _ if k == 0 => 72,
                        Sail::Long => 104 - 52 * k / last,
                        Sail::Round => 92 - 10 * k / last,
                        Sail::Train => 62 + 58 * k / last,
                    };
                    // La toile se relève vers le bout et retombe le long du corps.
                    let rise = lift * (last - k) / (2 * last);
                    ([x, rise, z], span(long * length / 100))
                })
                .collect()
        };
        // Les voiles s'attachent là où la chair est la plus épaisse : leurs muscles y logent.
        let host = (self.trunk.iter().copied())
            .max_by_key(|i| {
                let s = &self.d.segments[*i];
                (s.radius_start + s.radius_end, *i)
            })
            .unwrap_or(0);
        self.d.fan(
            (host, 110),
            &[
                ([1_000, 300 + lift, -80], span(230), (30, 18), span(330)),
                ([1_000, 100 + lift / 2, 330], span(300), (18, 11), span(480)),
            ],
            &rays(1_080),
            (span(600), span(400)),
            255,
        );
        if self.s.second_veil > 0 {
            let rays = rays(self.s.second_veil);
            self.d.fan(
                self.slot(100),
                &[([1_000, 420, -260], span(130), (18, 10), span(170))],
                &rays,
                (0, span(150)),
                60,
            );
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
            let radii = (self.radius(radii.0), self.radius(radii.1));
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
            let length = self.mm(105);
            let i = self.d.add(LIMB, at, *way, length, radii);
            let s = &mut self.d.segments[i];
            s.mirrored = k == 0;
            s.tissue.joint = Joint::Ball;
            (s.tissue.push.bulk, s.tissue.pull.bulk) = (8, 8);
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
        let sole = self.radius(thigh * 3 / 10);
        let drop = self.point(at)[1] - ground - i32::from(sole);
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
        let taper = |k: i32| thigh - (thigh * 62 / 100) * k / last;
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
        let out = if self.s.posture.upright() { 80 } else { 600 };
        let radii = (self.radius(taper(last) * 11 / 10), sole);
        let foot = self
            .d
            .add(LIMB, at, [out, -60, 1_000], toe.max(20) as u16, radii);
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

/// Plus petite racine cubique entière de `value · 10^9 / by`, soit l'échelle en millièmes.
fn cube_scale(value: u64, by: u64) -> u32 {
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
/// Si aucun essai ne tient, rend le chasseur fixe de [`families`] réglé au plus près des bornes ;
/// des bornes hors de portée d'un corps de cette masse (moins de 6 m/s, plus de 16) y mènent.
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
    let span = (sprint_min, sprint_max.max(sprint_min));
    let mut long = 100;
    for failed in 0..TRIES {
        let sketch = Sketch::draw(&mut rng, Role::Hunter(kind), long);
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
    for legs in [1_000, 850, 720, 610, 520, 1_150, 1_300] {
        let shape = Build {
            legs,
            ..Build::uniform(1_000)
        };
        let Ok(shaped) = rebuilt(&plan, &shape) else {
            continue;
        };
        let model = Model::of(shaped);
        if let Ok((recipe, _)) = drive(&model, kind.mass_g(), (min, max)) {
            return recipe;
        }
        for drive in [0, 1_000] {
            let t = Tuning {
                mass_g: kind.mass_g(),
                drive,
                armor_pm: 0,
            };
            if let Ok(recipe) = model.finish(&t) {
                if gap(&recipe) < gap(&best) {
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
pub fn species_body(traits: &SpeciesTraits, seed: u64) -> Recipe {
    species_drawn(traits, seed).0
}

/// Comme [`species_body`], avec le nombre d'essais rejetés ; [`TRIES`] : c'est le repli.
pub fn species_drawn(traits: &SpeciesTraits, seed: u64) -> (Recipe, u32) {
    let mut rng = SplitMix64::new(seed ^ 0x5BEC_1E50);
    let t = Tuning {
        mass_g: traits.mass_g(),
        drive: 120 + i32::from(traits.speed.min(63)) * 13,
        armor_pm: u32::from(traits.defence.min(63)).saturating_sub(16) * 3,
    };
    for failed in 0..TRIES {
        let sketch = Sketch::draw(&mut rng, Role::Species(*traits), 100);
        if sketch.familiar() {
            continue;
        }
        let Some(recipe) = sketch.body().and_then(|m| m.finish(&t).ok()) else {
            continue;
        };
        let (body, c) = (Body::of(&recipe), Capabilities::of(&recipe));
        // Les pattes dessinées portent toutes, et des voiles servent à quelque chose.
        let steady = c.ground.legs == 2 * sketch.stance as u32;
        let veils = sketch.others.contains(&Limbs::Veil);
        let lifts = c.flight.mode != Flight::None;
        if steady && (lifts || !veils) && viable(&body, &c, t.mass_g) {
            return (recipe, failed);
        }
    }
    // Repli : le chapelet, qui tient debout à toutes les tailles.
    let plan = Model::of(families::beads().expect("fixed plan"));
    let recipe = plan.finish(&t).unwrap_or(plan.recipe);
    (recipe, TRIES)
}

/// Dessin de la robe.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Motif {
    Spots,
    Bands,
    Mesh,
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
    /// En millièmes ; plus de 1 000 : le motif s'allonge en travers du corps.
    pub axis_pm: u32,
    /// Graine du motif, assez petite pour un entier signé de Godot.
    pub seed: u32,
    /// Relief de la peau, en millièmes.
    pub relief_pm: u32,
    pub down: bool,
}

/// Teintes de fond, en degrés : ocres, verts, bleus, violets. Ni rouge ni orangé vif, réservés à
/// la marque des chasseurs.
const HUES: [(i32, i32); 5] = [(42, 62), (75, 130), (165, 200), (205, 240), (262, 300)];

/// Teinte en degrés, saturation et valeur en %.
fn rgb(hue: i32, saturation: i32, value: i32) -> [u8; 3] {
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
    let (feed, kill, axis) = match motif {
        Motif::Spots => ((34_000, 36_500), (62_600, 63_400), (900, 1_200)),
        Motif::Bands => ((34_000, 38_000), (60_600, 61_500), (2_000, 2_700)),
        Motif::Mesh => ((30_000, 36_000), (59_000, 60_000), (900, 1_200)),
    };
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
