//! Les espèces du monde (spec 018, sections 3 et 4) : vingt corps qu'on ne confond pas.
//!
//! Une espèce part de sa graine, qui donne d'abord sa stature ([`crate::fauna::Stature`]) : [`draw`]
//! distribue les statures par niveau et saute les graines d'une autre. Cette graine mélange par le
//! PRNG celle du monde et le numéro ; deux mondes voisins n'en ont aucune en commun. L'espèce en
//! tire ses traits, son corps ([`crate::fauna`]) et sa robe. Le niveau face au joueur (−1, 0 ou +1) et le milieu
//! viennent de paquets battus par la graine du monde : le numéro ne fixe rien à lui seul. Trop
//! proche d'une espèce déjà retenue ([`gap`]), elle retire sur une graine dérivée ; après
//! [`TRIES`] refus, sur une autre lignée de graines. Jamais une espèce trop proche n'est gardée.
//!
//! Le milieu ([`Climate`]) transforme ce plan sans le changer : volume du tronc, longueur de ce qui
//! dépasse, pieds, matière et robe se tirent dans les plages de [`crate::habitat`].
//!
//! Le niveau se lit dans le corps : masse, bras armés, pointes, cuirasse, antennes, sacs à air.
//! [`menace`] ne lit que la recette et [`Capabilities`] ; elle range les trois niveaux sans
//! chevauchement. Aucun bonus caché.
//!
//! Tout en entiers : même graine, mêmes octets. Toutes les constantes sont à régler.

use crate::fauna::{
    cube_scale, first_plan, identity, is_spike, kin_of, pick, rgb, Extra, Front, Gear, Hide, Motif,
    Posture, Presence, Quirk, Silhouette, SpeciesTraits, Stature, Tail, Trunk, Window, MOST_SIZE,
};
use crate::habitat::Milieu;
pub use crate::habitat::{Climate, Habitat};
use creature_core::capabilities::Flight;
use creature_core::{Body, Capabilities, PartKind, Recipe, Segment, SegmentKind, SplitMix64};

/// À incrémenter dès que [`species_from`] rend un autre corps ou une autre robe pour les mêmes
/// entrées. Une partie garde les bêtes déjà bâties ([`crate::sheet`]) : les autres seules changent. 1 : jusqu'au 26/12/2026.
/// 2 : arthropodes, salamandre et tortue basse. 3 : arthropodes à leur vraie masse, et hors du
/// tirage. 4 : la matière de la peau vient du bâti.
pub const SPECIES_VERSION: u32 = 4;
/// Corps trop proches d'un autre avant de changer de lignée de graines.
pub const TRIES: u32 = 32;
/// Graines d'une recherche. Avec les échanges de cartes ([`SWAPS`]), une espèce en essaie quatre fois
/// plus au pire : 192 000 dans le premier paquet, 144 000 ensuite. Le double d'avant la fermeture des
/// arthropodes : à −1, moins de plans, donc plus de graines pour cinquante espèces.
const SEEDS: u32 = 48_000;
/// Cartes qu'une espèce sans place essaie d'échanger.
const SWAPS: usize = 4;
/// Espèces d'un paquet : les niveaux et les statures s'y répartissent.
const DECK: u32 = 20;
/// Espèces d'un paquet qui portent le même trait franc, au plus.
const MOST_KIN: u32 = 3;
/// Espèces d'un paquet qui portent un avant rare (trompe, bouclier, étoile, mât, tiges), au plus.
/// Quatorze sur vingt gardent un crâne, même quand les têtes nues des arthropodes s'y ajoutent.
const MOST_ODD: u32 = 2;
/// Couples d'un tronc et d'un avant que l'on obtient sans peine, parmi ceux que les bâtis portent.
pub const PLANS: usize = 38;
/// Distance minimale entre deux espèces ([`gap`]).
pub const LEAST_GAP: u32 = 90;
/// Sous cette distance, deux robes sont proches : le tronc et les proportions doivent différer.
pub const CLOSE_HIDES: u32 = 26;
/// Écart de proportions « net » ([`Species::shape_gap`]).
pub const LEAST_SHAPE_GAP: u32 = 45;

/// Dans un même milieu : écart de teinte en degrés, ou de clarté sur 255.
pub const LEAST_TURN: i32 = 40;
pub const LEAST_LIGHT: i32 = 40;
/// Teinte, clarté (sur 255) et couleur de l'herbe d'une prairie en plein jour, mesurées sur la rive :
/// un fond dans ces plages s'y perd à quinze mètres.
const GRASS: ((i32, i32), (i32, i32), i32) = ((48, 125), (44, 116), 14);
/// Un vert plus sombre que l'herbe est l'ombre entre ses touffes : on ne le voit pas davantage. Teintes,
/// et couleur en % de sa clarté.
const SHADE: ((i32, i32), i32) = ((48, 170), 18);
/// Cuirasse qui se voit, en mm. En dessous, on n'en dit rien.
const SEEN_ARMOUR_MM: u8 = 3;
/// Écart entre canaux sous lequel une couleur est un gris.
const LEAST_CHROMA: i32 = 12;

/// Carrure visée ([`Presence`]) en % de celle du joueur, par niveau : la place d'une espèce dans
/// cette plage vient de ses traits et de son milieu.
const WANTED_PC: [(u64, u64); 3] = [(30, 56), (100, 126), (205, 310)];
/// Carrure, hauteur et masse permises en % de celles du joueur, par niveau : la première fenêtre
/// où le corps tient. Une bête plus forte domine le joueur, ou bien elle est énorme.
const LOW: [Bounds; 1] = [Bounds::new((25, 60), (0, 90), 70, MASS_PC[0])];
const EVEN: [Bounds; 2] = [
    Bounds::new((95, 130), (86, 128), 98, MASS_PC[1]),
    Bounds::new((116, 130), (71, 128), 98, MASS_PC[1]),
];
const HIGH: [Bounds; 2] = [
    Bounds::new((185, 400), (132, 400), 145, MASS_PC[2]),
    Bounds::new((242, 400), (102, 400), 115, MASS_PC[2]),
];
/// Bande de masse d'un niveau, en % de celle du joueur : ce que les traits disent de la taille s'y
/// lit, puis donne la carrure. La masse du corps en est la conséquence.
const MASS_PC: [(u64, u64); 3] = [(20, 60), (70, 180), (250, 800)];
/// Menace permise en % de [`Reference::met_menace`], par niveau. Les trous séparent les niveaux. Un
/// arthropode, qui a sa propre masse, peut être plus faible que la plus basse.
pub const MENACE_PC: [(u64, u64); 3] = [(5, 72), (76, 160), (175, 1_200)];

/// Une fenêtre de taille, en % du joueur.
struct Bounds {
    bulk: (u64, u64),
    height: (u64, u64),
    /// Hauteur cherchée quand la première venue sort des bornes.
    aim: u64,
    mass: (u64, u64),
}

impl Bounds {
    const fn new(bulk: (u64, u64), height: (u64, u64), aim: u64, mass: (u64, u64)) -> Self {
        Self {
            bulk,
            height,
            aim,
            mass,
        }
    }

    /// Arrondie vers l'intérieur : le pourcentage relu reste dans les bornes. La masse suit la
    /// carrure : un joueur plein ou creux n'impose pas sa densité à toute la faune.
    fn beside(&self, player: &Reference) -> Window {
        let of = |whole: u64| {
            move |(low, high): (u64, u64)| ((whole * low).div_ceil(100), whole * high / 100)
        };
        let (lean, dense) = (
            player.mass_g.min(player.built_g()),
            player.mass_g.max(player.built_g()),
        );
        Window {
            bulk_cm2: of(player.bulk_cm2)(self.bulk),
            height_mm: of(player.height_mm)(self.height),
            aim_mm: player.height_mm * self.aim / 100,
            mass_g: (of(lean)(self.mass).0, of(dense)(self.mass).1),
        }
    }
}

/// Matière de la peau.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Cover {
    Leather,
    Scales,
    Down,
    Slick,
    Plates,
    Warts,
}

impl Cover {
    pub fn name(self) -> &'static str {
        match self {
            Self::Leather => "leather",
            Self::Scales => "scales",
            Self::Down => "down",
            Self::Slick => "slick",
            Self::Plates => "plates",
            Self::Warts => "warts",
        }
    }
}

/// Réglages fins de la peau, de 0 à 1 000 : la part de la plage que la matière permet.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Grain {
    /// Taille d'une écaille, d'un pli, d'une verrue.
    pub grain_pm: u32,
    /// Profondeur des plis.
    pub depth_pm: u32,
    pub gloss_pm: u32,
    /// Densité du duvet, des verrues, des écailles.
    pub density_pm: u32,
}

/// Ce qui se voit et qui rend l'espèce plus (`sign` = 1) ou moins (−1) dangereuse que le joueur.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Fact {
    pub key: &'static str,
    pub value: i64,
    pub sign: i32,
}

#[derive(Clone, Debug)]
pub struct Species {
    /// De 1 à `count` dans une faune ; 0 pour une espèce seule.
    pub number: u32,
    /// Avec les traits, le climat, le niveau et la référence, elle suffit à refaire l'espèce
    /// ([`species_from`]). Celle d'une espèce bâtie par son nom ([`species_of`]) ne se refait qu'avec ce nom,
    /// gardé dans `breed`.
    pub seed: u64,
    /// Corps écartés avant elle, trop proches d'une autre espèce. Les graines dont le plan est déjà
    /// pris, ou qui ne tiennent pas ici, ne comptent pas.
    pub tries: u32,
    pub level: i32,
    pub climate: Climate,
    pub traits: SpeciesTraits,
    pub recipe: Recipe,
    pub mass_g: u64,
    pub size: Silhouette,
    pub presence: Presence,
    pub stature: Stature,
    /// Nom du bâti dont elle part ([`crate::fauna`]).
    pub breed: &'static str,
    pub quirk: Quirk,
    pub trunk: Trunk,
    pub front: Front,
    pub posture: Posture,
    pub legs: u32,
    pub tail: Tail,
    /// Paires de voiles.
    pub veils: u32,
    pub cover: Cover,
    pub hide: Hide,
    pub grain: Grain,
    /// Le dessous du corps.
    pub belly: [u8; 3],
    pub menace: u64,
    pub facts: Vec<Fact>,
}

impl Trunk {
    pub fn name(self) -> &'static str {
        match self {
            Self::Drop => "drop",
            Self::Slab => "slab",
            Self::Beads => "beads",
            Self::Column => "column",
            Self::Arch => "arch",
            Self::Yoke => "yoke",
            Self::Barrel => "barrel",
            Self::Keel => "keel",
        }
    }
}

impl Tail {
    pub fn name(self) -> &'static str {
        match self {
            Self::None => "none",
            Self::Short => "short",
            Self::Long => "long",
            Self::Blade => "fin",
        }
    }
}

impl Front {
    pub fn name(self) -> &'static str {
        match self {
            Self::Dome => "dome",
            Self::Siphon => "siphon",
            Self::Shield => "shield",
            Self::Turret => "turret",
            Self::Stalks => "stalks",
            Self::Bare => "bare",
            Self::Star => "star",
            Self::Wedge => "wedge",
            Self::Snout => "snout",
            Self::Short => "short",
            Self::Gnaw => "gnaw",
            Self::Broad => "broad",
            Self::Taper => "taper",
        }
    }
}

impl Motif {
    pub fn name(self) -> &'static str {
        match self {
            Self::Spots => "spots",
            Self::Bands => "bands",
            Self::Mesh => "mesh",
        }
    }
}

/// Force d'un muscle, d'un os ou d'une mâchoire : une surface, donc la masse puissance 2/3, × 10.
fn section(mass_g: u64) -> u64 {
    u64::from(cube_scale(mass_g.max(1), 1)).pow(2) / 100_000
}

/// Danger d'un corps au contact, en entier : sa force, sa mâchoire, ses griffes et ses pointes,
/// puis sa cuirasse et sa pointe de vitesse en facteurs. Rien que de la chair et des capacités.
pub fn menace(recipe: &Recipe) -> u64 {
    menace_of(recipe, &Body::of(recipe), &Capabilities::of(recipe))
}

fn menace_of(recipe: &Recipe, body: &Body, c: &Capabilities) -> u64 {
    let force = section(c.mass_g);
    let jaw = section(c.senses.bite_pm * c.mass_g / 1_000) / 2;
    // Chaque membre est dédoublé. Une griffe et une pointe valent leur surface de profil.
    let claws = (recipe.segments().iter())
        .filter_map(|s| s.tissue.claws)
        .map(|c| 2 * u64::from(c.count) * u64::from(c.length_mm) * u64::from(c.width_mm))
        .sum::<u64>()
        / 5;
    let horns = (recipe.segments().iter())
        .filter(|s| is_spike(s))
        .map(|s| 2 * u64::from(s.length) * u64::from(s.radius_start))
        .sum::<u64>()
        / 20;
    let armour = 1_000 + (body.armor_g * 1_000 / c.mass_g).min(400);
    // De 0,9 à l'arrêt à 1,1 à partir de 12 m/s.
    let pace = 900 + c.ground.sprint_mm_s.min(12_000) / 60;
    (force + jaw + claws + horns) * armour * pace / 1_000_000
}

/// Le joueur, mesuré une fois : la seule chose de lui que lit le tirage. L'appelant la fige et la
/// sauvegarde avec l'espèce ; le joueur peut ensuite changer de corps, l'espèce reste la même.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Reference {
    pub mass_g: u64,
    pub menace: u64,
    pub sprint_mm_s: u64,
    /// Taille qu'on voit ([`Presence`]).
    pub height_mm: u64,
    pub bulk_cm2: u64,
    pub mouth_mm: u64,
    /// Il vole, au moins par à-coups.
    pub flies: bool,
}

impl Reference {
    pub fn of(recipe: &Recipe) -> Self {
        let c = Capabilities::of(recipe);
        let Presence {
            height_mm,
            bulk_cm2,
        } = Presence::of(recipe);
        Self {
            mass_g: c.mass_g,
            menace: menace(recipe),
            sprint_mm_s: c.ground.sprint_mm_s,
            height_mm,
            bulk_cm2,
            mouth_mm: mouth(recipe),
            flies: c.flight.mode >= Flight::Burst,
        }
    }
}

/// Masse, hauteur et carrure d'un corps ordinaire : celles du premier voilier, sur lequel les
/// statures sont réglées.
const ORDINARY: (u64, u64, u64) = (15_086, 498, 1_116);

impl Reference {
    /// Côté d'un corps ordinaire de la même carrure, en millièmes de [`ORDINARY`].
    fn side_pm(&self) -> u64 {
        (self.bulk_cm2 * 1_000_000 / ORDINARY.2).isqrt()
    }

    /// Ce que pèserait un corps ordinaire de la même carrure.
    fn built_g(&self) -> u64 {
        ORDINARY.0 * self.side_pm().pow(3) / 1_000_000_000
    }

    /// Hauteur à laquelle se mesurent les statures : à mi-chemin (moyenne géométrique) entre celle du
    /// joueur et celle d'un corps ordinaire de sa carrure. Un joueur plat ou perché ne tasse ni
    /// n'étire toute la faune à sa façon.
    pub fn stature_mm(&self) -> u64 {
        (self.height_mm * ORDINARY.1 * self.side_pm() / 1_000).isqrt()
    }

    /// Menace à laquelle se mesurent celles de la faune : la sienne, moins une part de ce qu'il doit à
    /// une chair plus dense qu'un corps ordinaire de sa carrure. Une bête de même carrure est moins
    /// lourde que lui, donc un peu moins forte.
    pub fn met_menace(&self) -> u64 {
        self.menace * u64::from(cube_scale(self.built_g(), self.mass_g)) / 1_000
    }

    /// Ses proportions sont loin de l'ordinaire.
    fn is_odd(&self) -> bool {
        self.stature_mm().abs_diff(self.height_mm) * 100 > self.height_mm * 3
    }
}

/// Longueur de la bouche, en mm. Sans bouche écrite, celle que la tête impose n'est pas mesurée.
fn mouth(recipe: &Recipe) -> u64 {
    let found = recipe.parts().iter().find(|p| p.kind == PartKind::Mouth);
    found.map_or(1, |p| p.size.into())
}

/// Longueur, largeur et hauteur en millièmes du côté d'un cube d'eau de la même masse.
fn proportions(size: &Silhouette, mass_g: u64) -> [u32; 3] {
    let side = cube_scale(mass_g.max(1), 1) / 100;
    [size.length, size.width, size.height].map(|v| v.max(0) as u32 * 1_000 / side.max(1))
}

/// Teinte en degrés, écart entre le canal le plus fort et le plus faible, clarté : de 0 à 255.
fn tint([r, g, b]: [u8; 3]) -> (i32, i32, i32) {
    let [r, g, b] = [r, g, b].map(i32::from);
    let (hi, lo) = (r.max(g).max(b), r.min(g).min(b));
    let span = (hi - lo).max(1);
    let turn = if hi == r {
        60 * (g - b) / span
    } else if hi == g {
        120 + 60 * (b - r) / span
    } else {
        240 + 60 * (r - g) / span
    };
    let light = (299 * r + 587 * g + 114 * b) / 1_000;
    (turn.rem_euclid(360), hi - lo, light)
}

/// Rouge orangé vif (danger) ou jaune d'or vif (objectif).
pub fn is_reserved(color: [u8; 3]) -> bool {
    let (hue, chroma, _) = tint(color);
    let bright = color.into_iter().max().unwrap_or(0);
    let vivid = i32::from(bright) >= 110 && chroma * 2 > i32::from(bright);
    vivid && !(58..340).contains(&hue)
}

/// Écart entre deux couleurs de fond, de 0 à 80 : la clarté, puis la teinte à proportion de ce
/// qu'elles ont de couleur (deux gris n'ont pas de teinte).
fn tint_gap(a: [u8; 3], b: [u8; 3]) -> u32 {
    let ((ha, ca, la), (hb, cb, lb)) = (tint(a), tint(b));
    let turn = (ha - hb).rem_euclid(360);
    let turn = turn.min(360 - turn).min(90);
    let light = (la - lb).abs().min(120) / 3;
    let hue = turn * ca.min(cb).min(45) / 100;
    let chroma = (ca - cb).abs().min(60) / 3;
    (light + (hue + chroma).min(40)) as u32
}

/// Deux fonds que l'on distingue dans un même milieu ([`Species::ground_apart`]).
fn apart(a: [u8; 3], b: [u8; 3]) -> bool {
    let ((ha, ca, la), (hb, cb, lb)) = (tint(a), tint(b));
    let turn = (ha - hb).rem_euclid(360);
    let tinted = ca.min(cb) >= LEAST_CHROMA;
    (tinted && turn.min(360 - turn) >= LEAST_TURN) || (la - lb).abs() >= LEAST_LIGHT
}

impl Species {
    /// Somme des écarts de longueur, largeur et hauteur à masse égale, en %.
    pub fn shape_gap(&self, other: &Self) -> u32 {
        let own = proportions(&self.size, self.mass_g);
        let theirs = proportions(&other.size, other.mass_g);
        let part = |(a, b): (u32, u32)| a.abs_diff(b) * 100 / a.max(b).max(1);
        own.into_iter().zip(theirs).map(part).sum()
    }

    /// Volume du tronc, tête et queue comprises, en mm³ : les os d'axe, sans leurs bouts ronds.
    pub fn trunk_mm3(&self) -> u64 {
        let axis = self.recipe.segments().iter();
        axis.filter(|s| s.kind == SegmentKind::Axis)
            .map(|s| {
                let (a, b) = (u64::from(s.radius_start), u64::from(s.radius_end));
                // π / 3, en 355/339.
                u64::from(s.length) * (a * a + a * b + b * b) * 355 / 339
            })
            .sum()
    }

    /// Longueur d'une patte, en millièmes du côté d'un cube d'eau de la même masse.
    pub fn reach_pm(&self) -> u64 {
        let side = u64::from(cube_scale(self.mass_g.max(1), 1)) / 100;
        Body::of(&self.recipe).leg_length_mm * 1_000 / side.max(1)
    }

    /// Écart entre deux robes : fond, motif, matière.
    pub fn hide_gap(&self, other: &Self) -> u32 {
        tint_gap(self.hide.base, other.hide.base)
            + 6 * u32::from(self.hide.motif != other.hide.motif)
            + 6 * u32::from(self.cover != other.cover)
    }

    /// Même bâti, même tronc et même avant : deux variantes d'une bête, jamais deux espèces.
    pub fn same_plan(&self, other: &Self) -> bool {
        (self.breed, self.trunk, self.front) == (other.breed, other.trunk, other.front)
    }

    /// Même stature et même façon de se tenir : autant de pattes, aussi dressées, et une queue ou aucune.
    pub fn same_carriage(&self, other: &Self) -> bool {
        let carriage = |s: &Self| (s.legs, s.posture.is_upright(), s.tail == Tail::None);
        self.stature == other.stature && carriage(self) == carriage(other)
    }

    /// Teintes de fond à [`LEAST_TURN`] l'une de l'autre, ou clartés nettement différentes. Un gris
    /// n'a pas de teinte : seule sa clarté compte.
    pub fn ground_apart(&self, other: &Self) -> bool {
        apart(self.hide.base, other.hide.base)
    }

    /// On ne prend jamais l'une pour l'autre (règles 3 et 4).
    pub fn is_apart(&self, other: &Self) -> bool {
        let robes = if self.climate.habitat == other.climate.habitat {
            !self.same_plan(other) && self.ground_apart(other)
        } else {
            let own_shape = self.trunk != other.trunk && self.shape_gap(other) >= LEAST_SHAPE_GAP;
            // Entre milieux qui se touchent, jamais le même port sous une robe voisine.
            let near = self.climate.habitat.is_near(other.climate.habitat);
            let met = near && self.same_carriage(other) && !self.ground_apart(other);
            !met && (self.hide_gap(other) >= CLOSE_HIDES || own_shape)
        };
        robes && gap(self, other) >= LEAST_GAP
    }
}

/// Poids de la queue et du trait franc dans [`gap`] : de loin, ils font la moitié de la silhouette.
const TAIL_GAP: u32 = 14;

/// Poids du bâti dans [`gap`] : ce qui sépare le plus deux silhouettes à quatre pattes.
const BREED_GAP: u32 = 30;

/// Distance entre deux espèces (règle 3).
pub fn gap(a: &Species, b: &Species) -> u32 {
    let differs = |yes: bool, weight: u32| if yes { weight } else { 0 };
    differs(a.trunk != b.trunk, 30)
        + differs(a.stature != b.stature, 10)
        + differs(a.breed != b.breed, BREED_GAP)
        + differs(a.front != b.front, 22)
        + (a.legs.abs_diff(b.legs) * 3).min(18)
        + differs(a.posture.is_upright() != b.posture.is_upright(), 8)
        // Ce qui fait contrepoids : la queue, ou le trait franc qui la remplace.
        + differs((a.tail, a.quirk) != (b.tail, b.quirk), TAIL_GAP)
        + differs((a.veils > 0) != (b.veils > 0), 16)
        + (a.shape_gap(b) / 3).min(40)
        + a.hide_gap(b)
}

/// Ce qu'on sait d'une espèce avant de bâtir son corps à sa taille.
struct Glimpse {
    stature: Stature,
    breed: &'static str,
    plan: (Trunk, Front),
    /// Le fond de sa robe.
    base: [u8; 3],
    veils: bool,
    /// Pattes, port debout, queue et trait franc, une fois le plan complet.
    rest: Option<(u32, bool, (Tail, Quirk))>,
}

impl Glimpse {
    /// Quoi que devienne le reste du corps et de la robe, [`Species::is_apart`] la refuserait. Les
    /// poids sont ceux de [`gap`], pris au plus haut pour ce qu'on ignore encore.
    fn is_doomed(&self, k: &Species, habitat: Habitat) -> bool {
        let differs = |yes: bool, weight: u32| if yes { weight } else { 0 };
        let hide = tint_gap(self.base, k.hide.base) + 12;
        let (legs, posture, tail) = match self.rest {
            Some((legs, upright, tail)) => (
                (legs.abs_diff(k.legs) * 3).min(18),
                differs(upright != k.posture.is_upright(), 8),
                differs(tail != (k.tail, k.quirk), TAIL_GAP),
            ),
            None => (18, 8, TAIL_GAP),
        };
        let most = differs(self.plan.0 != k.trunk, 30)
            + differs(self.stature != k.stature, 10)
            + differs(self.breed != k.breed, BREED_GAP)
            + differs(self.plan.1 != k.front, 22)
            + legs
            + posture
            + tail
            + differs(self.veils != (k.veils > 0), 16)
            + 40
            + hide;
        let twin = habitat != k.climate.habitat && self.plan.0 == k.trunk && hide < CLOSE_HIDES;
        let met = self.rest.is_some_and(|(legs, upright, (tail, _))| {
            let carriage = (legs, upright, tail == Tail::None);
            self.stature == k.stature
                && carriage == (k.legs, k.posture.is_upright(), k.tail == Tail::None)
                && habitat != k.climate.habitat
                && habitat.is_near(k.climate.habitat)
                && !apart(self.base, k.hide.base)
        });
        most < LEAST_GAP || twin || met
    }
}

/// `count` espèces du monde `world_seed`, face à ce joueur, réparties entre les milieux de terre.
/// Une espèce qui ne trouve pas sa place manque : jamais deux trop proches.
///
/// Une faune courte n'est pas toujours le début d'une plus longue : une espèce sans place échange sa carte
/// avec une suivante de son paquet, et `count` coupe le dernier.
pub fn draw(world_seed: u64, count: u32, player: &Reference) -> Vec<Species> {
    let mut kept: Vec<Species> = Vec::new();
    let mut cards: Vec<Stature> = (1..=count).map(|n| stature(world_seed, n)).collect();
    for number in 1..=count {
        let (level, habitat) = (level(world_seed, number), home(world_seed, number));
        let taken = |turn: u32, new: &Glimpse| {
            let near = |k: &&Species| k.climate.habitat == habitat;
            if kept
                .iter()
                .filter(near)
                .any(|k| !apart(k.hide.base, new.base))
            {
                return true;
            }
            if let Some((_, _, (_, quirk))) = new.rest {
                let kin = kept.iter().filter(|k| k.quirk == quirk).count();
                let most = number.div_ceil(DECK) * MOST_KIN;
                // Faute de mieux, plutôt un trait de trop qu'une espèce en moins.
                if quirk != Quirk::Plain && kin as u32 >= most && turn < SEEDS / 4 {
                    return true;
                }
            }
            // Le même bâti ou trop d'avants étranges, seulement faute de mieux.
            if turn < SEEDS / 4 {
                let deck = number.div_ceil(DECK);
                let plain = |front: Front| matches!(front, Front::Bare | Front::Dome);
                let rare = |front: Front| !front.is_skull() && !plain(front);
                let odd = kept.iter().filter(|k| rare(k.front)).count() as u32;
                let kin = kept.iter().filter(|k| k.breed == new.breed).count() as u32;
                if kin >= deck || (odd >= deck * MOST_ODD && rare(new.plan.1)) {
                    return true;
                }
            }
            // Passé tous les couples, ou faute de mieux, un tronc et un avant ne reviennent que dans
            // un autre milieu.
            let strict = kept.len() < PLANS && turn < SEEDS / 2;
            let mut same = kept
                .iter()
                .filter(|k| k.breed == new.breed && (k.trunk, k.front) == new.plan);
            same.any(|k| strict || k.climate.habitat == habitat)
                || kept.iter().any(|k| new.is_doomed(k, habitat))
        };
        let mut tries = 0;
        let at = number as usize - 1;
        let dealt = cards[at];
        // `card` : la stature voulue ; sans elle, toute stature du niveau, sauf le plan étrange d'une
        // autre, qui ne revient pas deux fois.
        let mut seek = |card: Option<Stature>, mut turns: std::ops::Range<u32>| {
            turns.find_map(|turn| {
                // Après [`TRIES`] corps trop proches, une autre lignée de graines.
                let line = tries / TRIES;
                let seed = derived(mixed(world_seed, line.into(), number), turn);
                let own = Stature::of(seed, level);
                let spare = own == dealt || !Stature::STRANGE.contains(&own);
                if !card.map_or(spare, |card| card == own) {
                    return None;
                }
                let climate = Climate::draw(habitat, &mut SplitMix64::new(seed ^ 0xC11A_7E00));
                // Un plan pris ou un corps qui ne tient pas ici n'est pas une espèce : graine
                // suivante.
                let traits = traits(seed, climate, level, player);
                let mut made = born(None, seed, &traits, climate, level, player, |new| {
                    taken(turn, new)
                })?;
                (made.number, made.tries) = (number, tries);
                if kept.iter().all(|k| made.is_apart(k)) {
                    return Some(made);
                }
                tries += 1;
                None
            })
        };
        // Une espèce qui ne trouve pas sa place échange sa carte avec une suivante de son paquet,
        // puis prend une autre stature de son niveau : tout à la fin dans le premier paquet, dont
        // les quotas sont tenus.
        let free = if number > DECK {
            SEEDS / 2
        } else {
            SEEDS * 3 / 4
        };
        let mut found = seek(Some(dealt), 0..free);
        if found.is_none() {
            let last = (number.div_ceil(DECK) * DECK).min(count);
            let swaps = (number + 1..=last).filter(|other| {
                let theirs = cards[*other as usize - 1];
                theirs != cards[at]
                    && Stature::is_drawn_at(theirs, level)
                    && Stature::is_drawn_at(cards[at], self::level(world_seed, *other))
            });
            let swap = swaps.take(SWAPS).find_map(|other| {
                let made = seek(Some(cards[other as usize - 1]), 0..free)?;
                Some((other, made))
            });
            if let Some((other, made)) = swap {
                cards.swap(at, other as usize - 1);
                found = Some(made);
            }
        }
        let found = found.or_else(|| seek(None, free..SEEDS));
        kept.extend(found);
    }
    kept
}

/// Comme [`species_from`], avec des traits tirés de la graine dans les plages du milieu : pour les
/// planches. En jeu, les traits viennent des règles.
pub fn species(seed: u64, climate: Climate, level: i32, player: &Reference) -> Option<Species> {
    let traits = traits(seed, climate, level, player);
    species_from(seed, &traits, climate, level, player)
}

/// Le corps et la robe de l'espèce de cette graine, qui a ces traits et vit dans ce milieu, à ce
/// niveau (−1, 0 ou +1) face au joueur.
///
/// Le tronc, l'avant, le port, le motif et les armes viennent de la graine ; le milieu transforme ce
/// plan. Une taille hors de la bande du niveau y est ramenée. Du joueur, seule compte la référence, à
/// figer avec la graine et les traits. `None` si ce plan ne tient pas debout ou ne porte pas son
/// niveau dans ce milieu : prendre une autre graine.
pub fn species_from(
    seed: u64,
    traits: &SpeciesTraits,
    climate: Climate,
    level: i32,
    player: &Reference,
) -> Option<Species> {
    let level = level.clamp(-1, 1);
    born(None, seed, traits, climate, level, player, |_| false)
}

/// Comme [`species_from`], pour un bâti nommé, même fermé au tirage : les bancs, les tests et les prises.
/// `traits` : `None` les tire de la graine, comme [`species`]. Un arthropode est toujours sous le joueur, à la
/// masse de son bâti. `None` si le nom est inconnu ou si cette graine ne tient pas.
pub fn species_of(
    breed: &str,
    seed: u64,
    traits: Option<&SpeciesTraits>,
    climate: Climate,
    level: i32,
    player: &Reference,
) -> Option<Species> {
    let own_mass = kin_of(Some(breed), seed, level).first()?.mass_g().is_some();
    let level = if own_mass { -1 } else { level.clamp(-1, 1) };
    let traits = traits.map_or_else(|| self::traits(seed, climate, level, player), |t| *t);
    let anyone = |_: &Glimpse| false;
    born(Some(breed), seed, &traits, climate, level, player, anyone)
}

/// La graine du tirage `turn` d'une espèce, sur 48 bits : exacte dans un nombre JSON.
fn derived(first: u64, turn: u32) -> u64 {
    SplitMix64::new(first ^ (u64::from(turn) << 40)).next_u64() >> 16
}

/// Une graine par monde, par usage et par numéro.
fn mixed(world_seed: u64, usage: u64, number: u32) -> u64 {
    let world = SplitMix64::new(world_seed ^ (usage << 48)).next_u64();
    SplitMix64::new(world ^ u64::from(number)).next_u64()
}

/// Mélange de Fisher-Yates.
fn shuffle<T>(rng: &mut SplitMix64, cards: &mut [T]) {
    for i in (1..cards.len()).rev() {
        cards.swap(i, rng.range(0, i as i32) as usize);
    }
}

/// Le niveau d'une espèce : une carte d'un paquet de vingt, battu par la graine du monde. Six de
/// chaque niveau ; les deux derniers se tirent.
fn level(world_seed: u64, number: u32) -> i32 {
    let (deck, place) = ((number - 1) / 20, (number - 1) % 20);
    let mut rng = SplitMix64::new(mixed(world_seed, 0x1E7E, deck));
    let mut cards: [i32; 20] = std::array::from_fn(|i| i as i32 % 3 - 1);
    let mut spare = [-1, 0, 1];
    shuffle(&mut rng, &mut spare);
    cards[18..].copy_from_slice(&spare[..2]);
    shuffle(&mut rng, &mut cards);
    cards[place as usize]
}

/// La stature d'une espèce : dans son paquet de vingt, les cartes de son niveau sont celles que
/// [`Stature::pool`] assure, puis d'autres tirées sans remise, battues par la graine du monde.
fn stature(world_seed: u64, number: u32) -> Stature {
    let first = (number - 1) / 20 * 20 + 1;
    let own = level(world_seed, number);
    let kin = |n: &u32| level(world_seed, *n) == own;
    let held = (first..first + 20).filter(kin).count();
    let rank = (first..number).filter(kin).count();
    let usage = 0x57A7 + (own + 1) as u64;
    let mut rng = SplitMix64::new(mixed(world_seed, usage, first));
    // Des plans de corps ni mammifère ni oiseau, tous différents, parmi ceux qui sont ouverts : la
    // cuirassée à 0 ou à +1, seule à y tenir, et jusqu'à trois à −1.
    let mut strange = Stature::STRANGE.to_vec();
    let mut order = SplitMix64::new(mixed(world_seed, 0x57A6, first));
    shuffle(&mut order, &mut strange);
    let (upper, other) = if order.chance(50) { (1, 0) } else { (0, 1) };
    let (core, rest) = Stature::pool(own);
    let mut own_strange = Vec::new();
    for (level, most) in [(upper, 1), (other, 0), (-1, 3)] {
        let (_, fit) = Stature::pool(level);
        let (mut given, mut left) = (Vec::new(), Vec::new());
        for s in strange {
            let takes = given.len() < most && fit.contains(&s);
            if takes { &mut given } else { &mut left }.push(s);
        }
        strange = left;
        if level == own.clamp(-1, 1) {
            own_strange = given;
        }
    }
    let mut rest = rest.to_vec();
    rest.retain(|s| !Stature::STRANGE.contains(s));
    shuffle(&mut rng, &mut rest);
    let mut cards: Vec<Stature> = (core.iter().chain(&own_strange).copied())
        .chain(rest)
        .take(held)
        .collect();
    shuffle(&mut rng, &mut cards);
    cards[rank]
}

/// Le milieu de terre d'une espèce : une carte d'un paquet des douze, battu par la graine du monde.
fn home(world_seed: u64, number: u32) -> Habitat {
    let size = Habitat::LAND.len() as u32;
    let (deck, place) = ((number - 1) / size, (number - 1) % size);
    let mut cards = Habitat::LAND;
    shuffle(
        &mut SplitMix64::new(mixed(world_seed, 0x40E5, deck)),
        &mut cards,
    );
    cards[place as usize]
}

/// La plus grande taille ([`SpeciesTraits::size`]) dont la masse ne dépasse pas celle-ci de plus de
/// la moitié d'un pas.
fn size_of(mass_g: u64) -> u8 {
    let fits = |size: &u8| {
        let grown = SpeciesTraits {
            size: *size,
            ..SpeciesTraits::default()
        };
        grown.mass_g() * 1_000 <= mass_g * 1_090
    };
    (0..=MOST_SIZE).rev().find(fits).unwrap_or(0)
}

/// Source **provisoire** des traits, pour les planches : la masse dans la plage du milieu et la bande
/// du niveau, le reste de la graine seule.
fn traits(seed: u64, climate: Climate, level: i32, player: &Reference) -> SpeciesTraits {
    let mut rng = SplitMix64::new(seed ^ 0x7EA1_7500);
    let mut gene = |low: i32, high: i32| rng.range(low, high) as u8;
    let traits = SpeciesTraits {
        size: 0,
        speed: gene(8, 63),
        defence: gene(0, 63),
        tempo: gene(0, 31),
        flesh: gene(
            if level > 0 { 16 } else { 0 },
            if level < 0 { 32 } else { 64 },
        ),
        light: gene(0, 100),
    };
    let (low, high) = MASS_PC[(level.clamp(-1, 1) + 1) as usize];
    let (from, to) = climate.habitat.milieu().mass;
    // En dixièmes de %.
    let share = low * 10 + (high - low) * rng.range(from, to) as u64 / 10;
    SpeciesTraits {
        size: size_of(player.built_g() * share / 1_000),
        ..traits
    }
}

/// Les armes : la force se lit d'abord dans la masse, l'encolure, le poitrail et la gueule ; quelques
/// fortes seulement ont des pointes.
fn gear(rng: &mut SplitMix64, stature: Stature, level: i32) -> Gear {
    let mut gear = Gear {
        arms: level > 0 && stature.takes_arms(),
        ..Gear::default()
    };
    // Une antilope ou un échassier hérissé ne se croit pas.
    let bristles = matches!(
        stature,
        Stature::Massive | Stature::Hump | Stature::Armoured | Stature::Sprawled | Stature::Digger
    );
    let armed = rng.range(0, 99);
    let (long, wild) = (rng.range(20, 45), rng.range(50, 110));
    match level {
        0 if bristles && armed < 20 => {
            (gear.spikes, gear.spike_long) = (rng.range(2, 3), long);
        }
        1 if bristles && armed < 45 => {
            (gear.spikes, gear.spike_long) = (rng.range(3, 5), wild);
        }
        _ => {}
    }
    if level > 0 && rng.chance(40) {
        gear.extra = Some(Extra::Sacs);
    }
    gear
}

/// Les fenêtres de taille d'une stature à ce niveau, dans l'ordre où on les essaie.
///
/// D'abord celles du niveau, resserrées par la stature. Face à un joueur aux proportions hors de
/// l'ordinaire, une longue ne peut pas être aussi haute que des échasses, ni une haute aussi plate
/// qu'une dalle : à défaut, la stature garde alors sa hauteur propre, à la carrure de son niveau.
fn windows(bounds: &[Bounds], stature: Stature, level: i32, player: &Reference) -> Vec<Window> {
    let (least, aim, most) = stature.height(level);
    let of = |percent: u64| player.stature_mm() * percent / 100;
    let own = (of(least), of(most));
    let odd = player.is_odd();
    let mut found: Vec<Window> = Vec::new();
    for bound in bounds {
        let mut w = bound.beside(player);
        w.height_mm = (w.height_mm.0.max(own.0), w.height_mm.1.min(own.1));
        w.aim_mm = of(aim).max(w.height_mm.0).min(w.height_mm.1);
        found.push(w);
    }
    if stature.is_low() {
        found.reverse();
    } else if !odd {
        // Une seule fenêtre : la seconde n'est faite que pour les corps larges.
        found.truncate(1);
    }
    if odd {
        // Un pas de plus vers la hauteur d'un corps ordinaire.
        let (flat, perched) = if player.height_mm < player.stature_mm() {
            (100, 120)
        } else {
            (88, 100)
        };
        found.push(Window {
            height_mm: (own.0 * flat / 100, own.1 * perched / 100),
            aim_mm: of(aim),
            ..bounds[0].beside(player)
        });
        if player.height_mm < player.stature_mm() && stature.is_lofty() {
            // Face à un joueur plat, une haute garde d'abord ses pattes et son cou : tassée à sa
            // hauteur à lui, elle ferait une barque sur des moignons.
            found.reverse();
        }
    }
    // Trop étroite, une fenêtre ne ferait que perdre du temps.
    found.retain(|w| w.height_mm.0 + player.stature_mm() / 25 <= w.height_mm.1);
    found
}

/// Essais d'un plan dans son milieu, chacun avec un petit écart de port et de masse.
const FITTINGS: u32 = 12;
/// Essais sans aucune taille qui aille, avant d'abandonner la graine : la suite n'y change presque rien
/// et coûte cher.
const MISFITS: u32 = 3;

/// `named` : le bâti voulu ; sans lui, la graine choisit parmi ceux qui sont admis au tirage.
fn born(
    named: Option<&str>,
    seed: u64,
    traits: &SpeciesTraits,
    climate: Climate,
    level: i32,
    player: &Reference,
    taken: impl Fn(&Glimpse) -> bool,
) -> Option<Species> {
    let rank = (level + 1) as usize;
    let mut rng = SplitMix64::new(seed ^ 0x5EC1_E500);
    let kin = kin_of(named, seed, level);
    let stature = kin.first()?.stature;
    let gear = gear(&mut rng, stature, level);
    // Le plan ne dépend ni du joueur, ni de la masse que le milieu donne.
    let middle = ORDINARY.0 * u64::from([38u16, 120, 450][rank]) / 100;
    let plain = SpeciesTraits {
        size: size_of(middle),
        ..*traits
    };
    let ground = ground(climate.habitat.milieu(), level, seed);
    let base = rgb(ground.0, ground.1, ground.2);
    let first = first_plan(&kin, seed, traits.flesh >= 24);
    let mut glimpse = Glimpse {
        stature,
        breed: first.breed.name,
        plan: (first.trunk, first.front),
        base,
        veils: stature == Stature::Winged,
        rest: None,
    };
    if taken(&glimpse) {
        return None;
    }
    let plan = identity(&kin, &plain, middle, gear, level, seed)?;
    let (breed, trunk, front) = plan.plan();
    (glimpse.breed, glimpse.plan) = (breed, (trunk, front));
    glimpse.rest = Some(plan.outline(climate.fit(plan.is_winged()).swims));
    if taken(&glimpse) {
        return None;
    }
    let motif = pick(&mut rng, &[Motif::Spots, Motif::Bands, Motif::Mesh]);

    let milieu = climate.habitat.milieu();
    let cover = milieu.cover(&mut rng, plan.covers(), climate.fur);
    // Ni le poil ni le mucus ne cachent une cuirasse qu'on ne verrait pas. Sous un cuir, elle en est
    // l'épaisseur : celui d'un rhinocéros, plissé, est sa cuirasse.
    let tough = !matches!(cover, Cover::Down | Cover::Slick);
    let shelled = tough && milieu.hardens();
    let defence = i32::from(traits.defence.min(63));
    let own = if tough { milieu.shell_pm as i32 } else { 0 };
    let mut armor_pm = own + rng.range(0, 12) * i32::from(own > 0);
    if level > 0 && gear.spikes > 0 && shelled {
        armor_pm += 42 + defence * 3 / 4;
    } else if level == 0 && shelled {
        armor_pm += (defence - 40).max(0);
    }
    let armor_pm = armor_pm as u32 + plan.shell_pm();
    let winged = plan.is_winged();
    let fit = climate.fit(winged).at_level(level, winged);
    let bounds: &[Bounds] = [&LOW[..], &EVEN, &HIGH][rank];
    let own_mass = plan.own_mass_g(seed, player.mass_g);
    let windows = windows(bounds, stature, level, player);
    let (low, high) = MASS_PC[rank];
    // Trop fort ou trop faible pour son niveau : l'essai suivant est un peu plus petit ou plus grand.
    let mut press = 100;
    let mut misfits = 0;
    let drawn = (0..FITTINGS).find_map(|k| {
        if misfits == MISFITS {
            return None;
        }
        // La masse des traits va par pas de 19 % : la graine remplit l'intervalle.
        let wanted = traits.mass_g() * rng.range(92, 108) as u64 / 100;
        let bound = |percent: u64| player.built_g() * percent / 100;
        let place = wanted.clamp(bound(low), bound(high)) - bound(low);
        let (slight, broad) = WANTED_PC[rank];
        // Place dans la bande de masse, reportée dans celle de carrure, en dixièmes de %.
        let span = (bound(high) - bound(low)).max(1);
        let place = stature.fullness(place * 1_000 / span);
        let share = slight * 10 + (broad - slight) * place / 100;
        let wanted_cm2 = player.bulk_cm2 * share / 1_000 * press / 100;
        let loose = 4 * k as i32;
        let mut near = || rng.range(100 - loose, 100 + loose);
        let nudge = [near(), near(), near().max(94)];
        let made = match own_mass {
            Some((least_g, mass_g)) => {
                // Trop fort, il maigrit, jamais sous le bas de sa plage.
                let slimmer = (mass_g * press / 100).max(least_g * 106 / 100);
                let window = Window::weighing(least_g, slimmer.min(mass_g));
                let target = (window.bulk_cm2.1, armor_pm);
                plan.adapted(traits, target, &[window], gear, fit, nudge)
            }
            None => plan.adapted(traits, (wanted_cm2, armor_pm), &windows, gear, fit, nudge),
        };
        let Some(drawn) = made else {
            misfits += 1;
            return None;
        };
        let (low, high) = MENACE_PC[rank];
        let made = &drawn.made;
        let share =
            menace_of(&made.recipe, &made.body, &made.able) * 100 / player.met_menace().max(1);
        press = match share {
            _ if share < low && own_mass.is_none() => press * 107 / 100,
            _ if share > high => press * 93 / 100,
            _ => return Some(drawn),
        };
        None
    });
    let drawn = drawn?;
    let crate::fauna::Measured {
        recipe,
        body: flesh,
        able: c,
    } = drawn.made;
    // Une cuirasse forte se voit, si le bâti sait la porter.
    let hard = |c: &Cover| matches!(c, Cover::Plates | Cover::Scales);
    let heavy = flesh.armor_g * 100 > c.mass_g * 4;
    let cover = match plan.covers().iter().copied().find(hard) {
        Some(shell) if heavy && !hard(&cover) => shell,
        _ => cover,
    };
    let mut made = Species {
        number: 0,
        seed,
        tries: 0,
        level,
        climate,
        traits: *traits,
        mass_g: c.mass_g,
        size: Silhouette::of(&recipe),
        presence: Presence::of(&recipe),
        stature,
        breed,
        quirk: drawn.quirk,
        trunk: drawn.trunk,
        front: drawn.front,
        posture: drawn.posture,
        legs: c.ground.legs,
        tail: drawn.tail,
        veils: drawn.veils,
        cover,
        hide: crate::fauna::hide(seed),
        grain: Grain::default(),
        belly: [0; 3],
        menace: menace_of(&recipe, &flesh, &c),
        facts: Vec::new(),
        recipe,
    };
    made.facts = facts(&made, &gear, &c, player);
    dress(&mut made, &mut rng, milieu, ground, motif);
    Some(made)
}

/// Au plus quatre faits, du plus parlant au moins parlant.
fn facts(s: &Species, gear: &Gear, c: &Capabilities, player: &Reference) -> Vec<Fact> {
    let mut found: Vec<(i64, Fact)> = Vec::new();
    let mut tell = |weight: i64, key, value: i64, sign: i32| {
        found.push((weight, Fact { key, value, sign }));
    };
    let share = |own: u64, theirs: u64| (own * 100 / theirs.max(1)) as i64;
    let side = |percent: i64| if percent >= 100 { 1 } else { -1 };
    let mass = share(s.mass_g, player.mass_g);
    tell(1_000, "mass", mass, side(mass));
    if gear.arms {
        tell(900, "claws", 6, 1);
    }
    if gear.spikes > 0 {
        let weight = 300 + 5 * i64::from(gear.spike_long);
        tell(weight, "spikes", i64::from(2 * gear.spikes), 1);
    }
    let shell = |s: &&Segment| s.kind == SegmentKind::Axis;
    let segments = s.recipe.segments().iter();
    let armour = segments.filter(shell).map(|s| s.tissue.armor_mm).max();
    if let Some(mm) = armour.filter(|mm| *mm >= SEEN_ARMOUR_MM) {
        tell(500 + 10 * i64::from(mm), "armour", mm.into(), 1);
    }
    match gear.extra {
        Some(Extra::Feelers) => tell(450, "feelers", 2, 1),
        // Les poches gonflent le flanc : on ne les compte pas à l'œil.
        Some(Extra::Sacs) | None => {}
    }
    let height = share(s.presence.height_mm, player.height_mm);
    let sprint = share(c.ground.sprint_mm_s, player.sprint_mm_s);
    let jaw = share(mouth(&s.recipe), player.mouth_mm);
    for (key, percent, least, weight) in [
        ("sprint", sprint, 20, 260),
        ("height", height, 30, 200),
        ("jaw", jaw, 40, 180),
    ] {
        let off = (percent - 100).abs();
        if off >= least {
            tell(weight + off.min(200), key, percent, side(percent));
        }
    }
    let flies = c.flight.mode >= Flight::Burst;
    if flies {
        tell(600, "flight", 1, 1);
    } else if player.flies && s.veils == 0 {
        // Pas de voiles : il suffit de s'envoler.
        tell(240, "flight", 0, -1);
    }
    found.sort_by_key(|(weight, _)| -weight);
    found.into_iter().take(4).map(|(_, fact)| fact).collect()
}

/// Clarté la plus forte d'une robe, sur 255 : au-delà, en plein soleil, la bête est blanche et sa peau
/// ne se lit plus. Réglage provisoire, choisi à l'œil.
pub const LIGHTEST: i32 = 205;

/// Une couleur de cette teinte, de cette saturation et de cette clarté (sur 255), sous [`LIGHTEST`].
fn shade(hue: i32, saturation: i32, light: i32) -> [u8; 3] {
    let own = |value: i32| lightness(rgb(hue, saturation, value));
    let allowed = (3..=96).filter(|value| own(*value) <= LIGHTEST);
    let near = |value: &i32| (own(*value) - light).abs();
    rgb(hue, saturation, allowed.min_by_key(near).unwrap_or(50))
}

/// Teinte, saturation et valeur d'un fond de la palette du milieu.
fn tone(milieu: &Milieu, rng: &mut SplitMix64) -> (i32, i32, i32) {
    let mut within = |(low, high): (i32, i32)| rng.range(low, high);
    let last = milieu.grounds.len() as i32 - 1;
    let (hue, saturation, value) = milieu.grounds[within((0, last)) as usize];
    (within(hue), within(saturation), within(value))
}

/// Cette couleur se perd dans l'herbe, ou dans son ombre.
pub fn is_grassy(color: [u8; 3]) -> bool {
    let (hue, chroma, light) = tint(color);
    let within = |value: i32, (low, high): (i32, i32)| (low..=high).contains(&value);
    let shaded = light < GRASS.1 .0 && chroma * 100 >= light * SHADE.1 && within(hue, SHADE.0);
    shaded || (chroma >= GRASS.2 && within(hue, GRASS.0) && within(light, GRASS.1))
}

/// À quinze mètres, le motif et le fond se fondent en une couleur.
pub fn from_afar(base: [u8; 3], accent: [u8; 3]) -> [u8; 3] {
    std::array::from_fn(|k| ((u16::from(base[k]) + u16::from(accent[k])) / 2) as u8)
}

/// Une robe que l'herbe cache : par son fond, ou par ce que son motif en fait de loin.
pub fn is_hidden(base: [u8; 3], accent: [u8; 3]) -> bool {
    is_grassy(base) || is_grassy(from_afar(base, accent))
}

/// Le fond de la robe, dû à la graine, au milieu et au niveau seuls : [`draw`] écarte une robe déjà
/// prise avant de bâtir le corps. Une petite proie a le droit de se fondre dans l'herbe ; une égale ou
/// une plus forte s'y voit.
fn ground(milieu: &Milieu, level: i32, seed: u64) -> (i32, i32, i32) {
    let mut rng = SplitMix64::new(seed ^ 0xD7E5_5000);
    let mut found = tone(milieu, &mut rng);
    for _ in 0..12 {
        let color = rgb(found.0, found.1, found.2);
        // Trop clair : un autre fond de la palette, plutôt que tous les pâles au même plafond.
        if lightness(color) <= LIGHTEST && (level < 0 || !is_grassy(color)) {
            break;
        }
        found = tone(milieu, &mut rng);
    }
    // Une palette toute verte : le même vert, éclairci jusqu'à sortir de l'herbe.
    while level >= 0 && found.2 < 90 && is_grassy(rgb(found.0, found.1, found.2)) {
        found.2 += 2;
    }
    while lightness(rgb(found.0, found.1, found.2)) > LIGHTEST {
        found.2 -= 1;
    }
    found
}

/// Motifs tirés avant de garder celui que l'herbe cache.
const MARKS: u32 = 16;

/// La robe du milieu : un fond de sa palette, le motif de la graine au contraste du milieu, et les
/// réglages fins de la peau.
fn dress(
    s: &mut Species,
    rng: &mut SplitMix64,
    milieu: &Milieu,
    (hue, saturation, value): (i32, i32, i32),
    motif: Motif,
) {
    let base = rgb(hue, saturation, value);
    let light = lightness(base);
    let mut mark = |k: u32| {
        let (other, vivid, _) = tone(milieu, rng);
        let far = rng.range(milieu.contrast.0, milieu.contrast.1);
        // Vers le sombre si le fond le permet, sinon vers le clair : le plafond peut l'y retenir tant
        // que le motif se lit encore.
        let (dark, pale) = (light - far, (light + far).min(LIGHTEST));
        let shows = pale - light >= milieu.contrast.0.min(LEAST_LIGHT);
        let target = if dark >= 12 && (k < MARKS / 2 || !shows) {
            dark
        } else {
            pale
        };
        shade(other, vivid, target)
    };
    let mut accent = mark(0);
    for k in 1..MARKS {
        if s.level < 0 || !is_hidden(base, accent) {
            break;
        }
        accent = mark(k);
    }
    // Dessous clair des bêtes d'eau ; ailleurs, à peine plus clair que le dos.
    let belly = shade(hue, saturation / 2, light + milieu.belly);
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
    let mut within = |(low, high): (i32, i32)| rng.range(low, high) as u32;
    s.hide = Hide {
        base,
        accent,
        motif,
        feed_ppm: within(feed),
        kill_ppm: within(kill),
        axis_pm: within(axis),
        seed: within((1, i32::MAX)),
        relief_pm: within(relief),
        down: s.cover == Cover::Down,
    };
    s.belly = belly;
    s.grain = Grain {
        grain_pm: within((0, 1_000)),
        depth_pm: within((0, 1_000)),
        gloss_pm: within((0, 1_000)),
        density_pm: within(density),
    };
}

/// Clarté d'une couleur, de 0 à 255.
pub fn lightness(color: [u8; 3]) -> i32 {
    tint(color).2
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::families;

    /// Écarter une graine avant de bâtir son corps ne perd jamais une espèce que l'on garderait.
    #[test]
    fn a_doomed_glimpse_is_never_apart() {
        let player = Reference::of(&families::fan_wing().unwrap());
        let mut doomed = 0;
        let all: Vec<_> = (0..3).flat_map(|w| draw(w, 20, &player)).collect();
        for s in &all {
            for k in &all {
                let mut glimpse = Glimpse {
                    stature: s.stature,
                    breed: s.breed,
                    plan: (s.trunk, s.front),
                    base: s.hide.base,
                    veils: s.veils > 0,
                    rest: None,
                };
                for rest in [
                    None,
                    Some((s.legs, s.posture.is_upright(), (s.tail, s.quirk))),
                ] {
                    glimpse.rest = rest;
                    let lost = glimpse.is_doomed(k, s.climate.habitat);
                    assert!(!(lost && s.is_apart(k)), "{} {}", s.seed, k.seed);
                    doomed += u32::from(lost);
                }
            }
        }
        assert!(doomed > 0);
    }

    /// Le petit écart d'un essai à l'autre ne sort pas les pattes de la plage de la banquise ; seule la
    /// hauteur due au niveau peut les en sortir ensuite.
    #[test]
    fn a_nudge_stays_within_the_ice_range() {
        let player = Reference::of(&families::fan_wing().unwrap());
        let mut clamped = 0;
        for seed in 0..200 {
            let mut rng = SplitMix64::new(seed);
            let climate = Climate::draw(Habitat::Ice, &mut rng);
            let (traits, gear) = (
                traits(seed, climate, 0, &player),
                gear(&mut rng, Stature::of(seed, 0), 0),
            );
            let Some(plan) = identity(
                &kin_of(None, seed, 0),
                &traits,
                player.mass_g,
                gear,
                0,
                seed,
            ) else {
                continue;
            };
            let fit = climate.fit(plan.is_winged());
            let (low, high) = fit.clearance;
            for nudge in 100 - 4 * FITTINGS as i32..=100 + 4 * FITTINGS as i32 {
                let own = plan.clearance(&fit, nudge);
                assert!((low..=high).contains(&own), "{seed}: {own}");
                clamped += u32::from(own == high);
            }
        }
        assert!(clamped > 0, "the range never binds");
    }
}
