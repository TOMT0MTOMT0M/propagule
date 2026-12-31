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
    between, breed_named as named, breed_of, cube_scale, first_plan, identity, is_spike, pick, rgb,
    shared, Extra, Front, Gear, Hide, Motif, Niche, Posture, Presence, Quirk, Silhouette,
    SpeciesTraits, Stature, Tail, Trunk, Weight, MOST_SIZE,
};
use crate::habitat::Milieu;
pub use crate::habitat::{Climate, Habitat};
use creature_core::capabilities::Flight;
use creature_core::{Body, Capabilities, PartKind, Recipe, Segment, SegmentKind, SplitMix64};

/// À incrémenter dès que [`species_from`] rend un autre corps ou une autre robe pour les mêmes
/// entrées. Une partie garde les bêtes déjà bâties ([`crate::sheet`]) : les autres seules changent. 1 : jusqu'au 26/12/2026.
/// 2 : arthropodes, salamandre et tortue basse. 3 : arthropodes à leur vraie masse, et hors du
/// tirage. 4 : la matière de la peau vient du bâti. 5 : bâti choisi par la niche, hauteur libre, corps
/// refusés loin de leur animal (spec 045).
pub const SPECIES_VERSION: u32 = 5;
/// Corps trop proches d'un autre avant de changer de lignée de graines.
pub const TRIES: u32 = 32;
/// Graines d'une recherche. Avec les échanges de cartes ([`SWAPS`]), une espèce en essaie quatre fois
/// plus au pire : 288 000 dans le premier paquet, 216 000 ensuite. Le double d'avant la fermeture des
/// arthropodes : à −1, moins de plans, donc plus de graines pour cinquante espèces. Encore moitié plus depuis que
/// la masse borne les bâtis de chaque niveau et que le planeur est fermé.
const SEEDS: u32 = 72_000;
/// Cartes qu'une espèce sans place essaie d'échanger.
const SWAPS: usize = 4;
/// Espèces d'un paquet : les niveaux et les statures s'y répartissent.
const DECK: u32 = 20;
/// Espèces d'un paquet qui portent le même trait franc, au plus.
const MOST_KIN: u32 = 3;
/// Bêtes à pointes, au plus, dans un paquet.
const MOST_SPIKED: u32 = 4;
/// Espèces d'un paquet qui portent un avant rare (trompe, bouclier, étoile, mât, tiges), au plus.
const MOST_ODD: u32 = 2;
/// Espèces d'un paquet sans crâne, têtes nues comprises, au plus.
const MOST_BARE: u32 = 6;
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

/// Bande de masse d'un niveau, en % de celle du joueur. Elle seule dit le danger ; la hauteur et la carrure
/// viennent du bâti (décision 298).
const MASS_PC: [(u64, u64); 3] = [(20, 60), (70, 180), (250, 800)];
/// Menace permise en % de [`Reference::met_menace`], par niveau. Les trous séparent les niveaux. Un
/// arthropode, qui a sa propre masse, peut être plus faible que la plus basse.
pub const MENACE_PC: [(u64, u64); 3] = [(5, 72), (76, 160), (175, 1_200)];

/// Les masses d'un niveau face à ce joueur, en grammes. Un joueur plein ou creux n'impose pas sa densité à
/// toute la faune : la bande va de sa masse à celle d'un corps ordinaire de sa carrure.
pub fn band(player: &Reference, level: i32) -> (u64, u64) {
    let (low, high) = MASS_PC[(level.clamp(-1, 1) + 1) as usize];
    let (lean, dense) = (
        player.mass_g.min(player.built_g()),
        player.mass_g.max(player.built_g()),
    );
    let least = (lean * low).div_ceil(100).max(1);
    (least, (dense * high / 100).max(least))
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

/// Masse et carrure d'un corps ordinaire : celles du premier voilier.
const ORDINARY: (u64, u64) = (15_086, 1_116);

impl Reference {
    /// Côté d'un corps ordinaire de la même carrure, en millièmes de [`ORDINARY`].
    fn side_pm(&self) -> u64 {
        (self.bulk_cm2 * 1_000_000 / ORDINARY.1).isqrt()
    }

    /// Ce que pèserait un corps ordinaire de la même carrure.
    fn built_g(&self) -> u64 {
        ORDINARY.0 * self.side_pm().pow(3) / 1_000_000_000
    }

    /// Menace à laquelle se mesurent celles de la faune : la sienne, moins une part de ce qu'il doit à
    /// une chair plus dense qu'un corps ordinaire de sa carrure. Une bête de même carrure est moins
    /// lourde que lui, donc un peu moins forte.
    pub fn met_menace(&self) -> u64 {
        self.menace * u64::from(cube_scale(self.built_g(), self.mass_g)) / 1_000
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
    let mut cards: Vec<Stature> = (1..=count)
        .map(|n| stature(world_seed, n, player))
        .collect();
    // Une carte dont aucun bâti ne vit dans le milieu de l'espèce s'échange d'abord, de préférence dans le même
    // niveau : pas de sanglier au désert, et la donne garde ses statures.
    for number in 1..=count {
        let at = number as usize - 1;
        let place = |n: u32| (band(player, level(world_seed, n)), home(world_seed, n));
        let lives = |s: Stature, n: u32| Niche::houses(s, place(n));
        if lives(cards[at], number) {
            continue;
        }
        let first = at as u32 / DECK * DECK + 1;
        let deck = first..=(first + DECK - 1).min(count);
        let mine = level(world_seed, number);
        let fits = |other: &u32| {
            let theirs = cards[*other as usize - 1];
            lives(theirs, number) && lives(cards[at], *other)
        };
        let other = deck.filter(|n| level(world_seed, *n) == mine).find(fits);
        if let Some(other) = other {
            cards.swap(at, other as usize - 1);
        }
    }
    for number in 1..=count {
        let (level, habitat) = (level(world_seed, number), home(world_seed, number));
        let band_g = band(player, level);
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
            // Le même bâti, seulement faute de mieux ; trop d'avants étranges, en tout dernier.
            let deck = number.div_ceil(DECK);
            let kin = kept.iter().filter(|k| k.breed == new.breed).count() as u32;
            if turn < SEEDS / 4 && kin >= deck {
                return true;
            }
            if turn < SEEDS / 2 && !new.plan.1.is_skull() {
                let plain = |front: Front| matches!(front, Front::Bare | Front::Dome);
                let odd = kept.iter().filter(|k| !k.front.is_skull());
                let (nude, rare): (Vec<_>, Vec<_>) = odd.partition(|k| plain(k.front));
                let all = (nude.len() + rare.len()) as u32;
                let more = !plain(new.plan.1) && rare.len() as u32 >= deck * MOST_ODD;
                if more || all >= deck * MOST_BARE {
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
                let climate = Climate::draw(habitat, &mut SplitMix64::new(seed ^ 0xC11A_7E00));
                let traits = traits(seed, climate, level, player);
                let own = Niche::of(&traits, habitat, band_g).breed(seed).stature;
                let spare = own == dealt || !Stature::STRANGE.contains(&own);
                if !card.map_or(spare, |card| card == own) {
                    return None;
                }
                // Un plan pris ou un corps qui ne tient pas ici n'est pas une espèce : graine
                // suivante.
                let mut made = born(None, seed, &traits, climate, level, player, |new| {
                    taken(turn, new)
                })?;
                (made.number, made.tries) = (number, tries);
                // Les pointes restent l'exception.
                let spiked = |s: &Species| s.facts.iter().any(|f| f.key == "spikes");
                let most = (number.div_ceil(DECK) * MOST_SPIKED) as usize;
                if spiked(&made) && kept.iter().filter(|k| spiked(k)).count() >= most {
                    return None;
                }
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
                let their_level = self::level(world_seed, *other);
                // Un plan étrange reste sous le joueur, ou pas, comme la donne l'a voulu.
                let across = (their_level < 0) != (level < 0);
                let settled = |s: Stature| across && Stature::STRANGE.contains(&s);
                theirs != cards[at]
                    && !settled(theirs)
                    && !settled(cards[at])
                    && theirs.is_drawn_at(level, band_g)
                    && cards[at].is_drawn_at(their_level, band(player, their_level))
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
    let level = if named(breed)?.mass_g().is_some() {
        -1
    } else {
        level.clamp(-1, 1)
    };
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
fn stature(world_seed: u64, number: u32, player: &Reference) -> Stature {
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
    let (core, rest) = Stature::pool(own, band(player, own));
    let mut own_strange = Vec::new();
    for (level, most) in [(upper, 1), (other, 0), (-1, 3)] {
        let (_, fit) = Stature::pool(level, band(player, level));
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
    let mut rest = rest;
    rest.retain(|s| !Stature::STRANGE.contains(s));
    shuffle(&mut rng, &mut rest);
    let mut cards: Vec<Stature> = (core.iter().chain(&own_strange).copied())
        .chain(rest)
        .collect();
    // Un joueur très lourd ou très léger a peu de statures à ce niveau : elles reviennent.
    cards = cards.iter().copied().cycle().take(held).collect();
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

/// Essais d'un plan dans son milieu, chacun avec un petit écart de port et de masse.
const FITTINGS: u32 = 12;
/// Essais sans aucune taille qui aille, avant d'abandonner la graine : la suite n'y change presque rien
/// et coûte cher.
const MISFITS: u32 = 3;
/// De combien un essai peut peser sur la masse visée, en millièmes.
const PRESS_PM: (u64, u64) = (50, 20_000);
/// De combien un corps refusé se rapproche de son bâti d'un essai à l'autre, en %.
const CALMER: i32 = 50;

/// La poussée sur la masse visée, en millièmes, pour aller de cette part de la menace du joueur à une autre : la
/// menace croît comme la masse puissance 2/3. Bornée : face à un joueur redoutable, elle doublerait sans fin.
fn pressed(press: u64, share_pc: u64, wanted_pc: u64) -> u64 {
    let by = (wanted_pc * 1_000 / share_pc.max(1)).min(100_000);
    (press * (by * by * by / 1_000).isqrt() / 1_000).clamp(PRESS_PM.0, PRESS_PM.1)
}

/// Une visée déjà au bord ne peut plus aller du côté que la menace demande : l'essai ne mène à rien.
fn is_stuck(share_pc: u64, menace_pc: (u64, u64), aim_g: u64, aims_g: (u64, u64)) -> bool {
    (share_pc < menace_pc.0 && aim_g >= aims_g.1) || (share_pc > menace_pc.1 && aim_g <= aims_g.0)
}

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
    let band_g = band(player, level);
    let breed = breed_of(named, seed, &Niche::of(traits, climate.habitat, band_g))?;
    let stature = breed.stature;
    let gear = gear(&mut rng, stature, level);
    // Le plan ne dépend ni du joueur, ni de la masse que le milieu donne.
    let middle = ORDINARY.0 * u64::from([38u16, 120, 450][rank]) / 100;
    let plain = SpeciesTraits {
        size: size_of(middle),
        ..*traits
    };
    let ground = ground(climate.habitat.milieu(), level, seed);
    let base = rgb(ground.0, ground.1, ground.2);
    let first = first_plan(breed, seed, traits.flesh >= 24);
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
    let plan = identity(breed, &plain, middle, gear, level, seed)?;
    let (name, trunk, front) = plan.plan();
    (glimpse.breed, glimpse.plan) = (name, (trunk, front));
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
    let own_mass = plan.own_mass_g(seed, player.mass_g);
    // Hors de la plage de ses animaux, le niveau seul commande : un bâti nommé, ou offert faute de mieux.
    let (least_g, most_g) = shared(&breed.life, band_g).unwrap_or(band_g);
    // Les visées permises : un peu à l'intérieur des bornes, jamais croisées, même pour un joueur d'un gramme.
    let lowest = least_g * 104 / 100;
    let highest = (most_g * 96 / 100).max(lowest);
    // Une taille demandée hors de cette part : la graine y choisit une place, plutôt que de tout poser au bord.
    let place = SplitMix64::new(seed ^ 0x3A55_0045).range(0, 1_023) as u32;
    let asked = traits.mass_g();
    let own_place = (!(least_g..=most_g).contains(&asked)).then(|| between(lowest, highest, place));
    // Trop fort ou trop faible pour son niveau : l'essai suivant est un peu plus petit ou plus grand.
    let mut press = 1_000;
    let mut misfits = 0;
    // Mal proportionné, il se rapproche de son bâti, puis laisse la place à la graine suivante.
    let mut calm = 0;
    let drawn = (0..FITTINGS).find_map(|k| {
        if misfits >= MISFITS {
            return None;
        }
        let loose = 4 * k as i32;
        let mut near = || rng.range(100 - loose, 100 + loose);
        let nudge = [near(), near(), near().max(94)];
        // La masse des traits va par pas de 19 % : la graine remplit l'intervalle.
        let near_pc = rng.range(92, 108) as u64;
        let wanted_g = own_place.unwrap_or(asked * near_pc / 100);
        let weight = match own_mass {
            Some((least_g, mass_g)) => {
                // Trop fort, il maigrit, jamais sous le bas de sa plage.
                let most_g = (mass_g * press / 1_000).max(least_g * 106 / 100);
                let most_g = most_g.min(mass_g);
                Weight {
                    least_g,
                    aim_g: most_g * 98 / 100,
                    most_g,
                }
            }
            None => Weight {
                least_g,
                aim_g: (wanted_g.clamp(least_g, most_g) * press / 1_000).clamp(lowest, highest),
                most_g,
            },
        };
        let made = plan.adapted(traits, (&weight, armor_pm), gear, fit, (nudge, calm));
        let Some(drawn) = made else {
            misfits += 1;
            calm = (calm + CALMER).min(100);
            return None;
        };
        let (low, high) = MENACE_PC[rank];
        let made = &drawn.made;
        let share =
            menace_of(&made.recipe, &made.body, &made.able) * 100 / player.met_menace().max(1);
        // On vise 3 % à l'intérieur de la borne.
        let toward = |share_pc: u64| pressed(press, share, share_pc);
        let stuck =
            own_mass.is_none() && is_stuck(share, (low, high), weight.aim_g, (lowest, highest));
        misfits += u32::from(stuck);
        press = match share {
            _ if share < low && own_mass.is_none() => toward(low * 103 / 100),
            _ if share > high => toward(high * 97 / 100),
            _ if drawn.fault.is_none() => return Some(drawn),
            _ => {
                misfits += u32::from(calm == 100);
                calm = (calm + CALMER).min(100);
                press
            }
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
        breed: name,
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
    use crate::fauna::{Fault, Fit, Identity};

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

    /// Le plan d'une graine à ce bâti, et sa masse au milieu de la bande de ce niveau.
    fn planned(
        breed: &str,
        seed: u64,
        level: i32,
        player: &Reference,
    ) -> Option<(Identity, Weight)> {
        let climate = Climate::draw(Habitat::Savanna, &mut SplitMix64::new(seed));
        let traits = traits(seed, climate, level, player);
        let breed = named(breed)?;
        let (least_g, most_g) = shared(&breed.life, band(player, level))?;
        let aim_g = (least_g + most_g) / 2;
        let weight = Weight {
            least_g,
            aim_g,
            most_g,
        };
        let plan = identity(breed, &traits, aim_g, Gear::default(), level, seed)?;
        Some((plan, weight))
    }

    /// Spec 045, règle 6 : un corps étiré est refusé pour ce qui l'étire, le même à ses proportions passe.
    #[test]
    fn a_stretched_body_is_refused() {
        let player = Reference::of(&families::fan_wing().unwrap());
        let (mut seen, mut refused) = (0, 0);
        for breed in ["courser", "hound", "stalker", "camelid", "ratite", "tatou"] {
            for (seed, level) in (0..12).flat_map(|seed| [(seed, 0), (seed, 1)]) {
                let Some((plan, weight)) = planned(breed, seed, level, &player) else {
                    continue;
                };
                let traits = SpeciesTraits::default();
                let made = |fit: Fit, calm| {
                    let gear = Gear::default();
                    plan.adapted(&traits, (&weight, 0), gear, fit, ([100; 3], calm))
                };
                let long = Fit {
                    stretch: 175,
                    ..Fit::default()
                };
                let fault = made(long, 0).map(|d| d.fault);
                assert!(fault != Some(None), "{breed} {seed}: stretched and kept");
                // Refusé pour ce qui l'étire, et non faute de corps.
                let drawn_out = [Fault::Leg, Fault::Trunk, Fault::Thigh, Fault::LegOnTrunk];
                refused += u32::from(matches!(fault, Some(Some(f)) if drawn_out.contains(&f)));
                // Règle 7 : rapproché de son bâti, le trait poussé s'en va, et le même étirement passe.
                let Some(calm) = made(long, 100) else {
                    continue;
                };
                assert_eq!(calm.quirk, crate::fauna::Quirk::Plain, "{breed} {seed}");
                assert_eq!(calm.fault, None, "{breed} {seed}");
                seen += 1;
            }
        }
        assert!(seen > 60 && refused > 60, "{seen} {refused}");
    }

    /// Un joueur bien plus fort que sa masse ne le dit : la masse visée va jusqu'à son bord, puis la graine
    /// s'arrête, et ce qui naît reste dans la menace de son niveau.
    #[test]
    fn a_dreadful_player_never_drives_the_mass_away() {
        assert_eq!(pressed(1_000, 100, 100), 1_000);
        assert_eq!(pressed(20_000, 1, 230), PRESS_PM.1);
        assert_eq!(
            pressed(u64::from(u16::MAX), 0, u64::from(u16::MAX)),
            PRESS_PM.1
        );
        assert_eq!(pressed(50, 60_000, 1), PRESS_PM.0);
        assert!(is_stuck(10, (60, 150), 900, (100, 900)));
        assert!(!is_stuck(10, (60, 150), 899, (100, 900)));
        assert!(is_stuck(200, (60, 150), 100, (100, 900)));
        assert!(!is_stuck(100, (60, 150), 900, (100, 900)));

        let own = Reference::of(&families::fan_wing().unwrap());
        // Trois fois trop fort, un tiers des graines donnent encore une bête (26 sur 78) ; quarante fois, plus
        // aucune, et le tirage s'arrête quand même.
        for (by, least) in [(3, 20), (40, 0), (2_000, 0)] {
            let mut born = 0;
            let player = Reference {
                menace: own.menace * by,
                ..own
            };
            for (level, seed) in (-1..=1).flat_map(|level| (0..26).map(move |seed| (level, seed))) {
                let habitat = Habitat::from_code((seed % 13) as u8).unwrap();
                let climate = Climate::draw(habitat, &mut SplitMix64::new(seed));
                let Some(s) = species(seed, climate, level, &player) else {
                    continue;
                };
                born += 1;
                let share = s.menace * 100 / player.met_menace();
                let (low, high) = MENACE_PC[(level + 1) as usize];
                assert!(
                    (low..=high).contains(&share),
                    "{seed} {level} {by}: {share}"
                );
            }
            assert!(born >= least, "{by}: {born} born");
        }
    }

    /// Un joueur d'un gramme, puis de trois : les bornes de masse ne se croisent pas, et rien ne tombe.
    #[test]
    fn a_tiny_player_has_a_fauna_or_none() {
        let own = Reference::of(&families::fan_wing().unwrap());
        for (mass_g, bulk_cm2) in [(1, 1), (3, 1), (1, own.bulk_cm2), (3, 4)] {
            let player = Reference {
                mass_g,
                bulk_cm2,
                ..own
            };
            for (level, seed) in (-1..=1).flat_map(|level| (0..26).map(move |seed| (level, seed))) {
                let (low, high) = band(&player, level);
                assert!(0 < low && low <= high, "{mass_g} g {level}: {low} {high}");
                let habitat = Habitat::from_code((seed % 13) as u8).unwrap();
                let climate = Climate::draw(habitat, &mut SplitMix64::new(seed));
                species(seed, climate, level, &player);
            }
        }
    }
}
