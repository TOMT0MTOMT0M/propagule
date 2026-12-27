//! Ce que chaque milieu autorise au corps et à la robe d'une espèce (spec 018, règles 47 et 48).
//!
//! Des plages en entiers, à régler. La graine tire dedans, jamais en dehors ; le niveau garde ses
//! bandes de masse, le milieu ne choisit que la place dans la bande.

use crate::fauna::{pick, Fit};
use crate::species::Cover;
use creature_core::SplitMix64;

/// Codes fixes : 0 à 11 dans l'ordre de la spec 017, puis le bord d'eau.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum Habitat {
    Ice = 0,
    Tundra = 1,
    Taiga = 2,
    TemperateForest = 3,
    Rainforest = 4,
    Grassland = 5,
    Maquis = 6,
    Savanna = 7,
    Desert = 8,
    Marsh = 9,
    Littoral = 10,
    Volcanic = 11,
    Amphibious = 12,
}

impl Habitat {
    pub const LAND: [Self; 12] = [
        Self::Ice,
        Self::Tundra,
        Self::Taiga,
        Self::TemperateForest,
        Self::Rainforest,
        Self::Grassland,
        Self::Maquis,
        Self::Savanna,
        Self::Desert,
        Self::Marsh,
        Self::Littoral,
        Self::Volcanic,
    ];

    pub fn code(self) -> u8 {
        self as u8
    }

    pub fn from_code(code: u8) -> Option<Self> {
        let all = Self::LAND.into_iter().chain([Self::Amphibious]);
        all.into_iter().find(|h| h.code() == code)
    }

    pub fn name(self) -> &'static str {
        match self {
            Self::Ice => "ice",
            Self::Tundra => "tundra",
            Self::Taiga => "taiga",
            Self::TemperateForest => "temperate_forest",
            Self::Rainforest => "rainforest",
            Self::Grassland => "grassland",
            Self::Maquis => "maquis",
            Self::Savanna => "savanna",
            Self::Desert => "desert",
            Self::Marsh => "marsh",
            Self::Littoral => "littoral",
            Self::Volcanic => "volcanic",
            Self::Amphibious => "amphibious",
        }
    }

    /// Milieux qui se touchent : on y croise les mêmes bêtes d'une heure de marche à l'autre.
    pub fn is_near(self, other: Self) -> bool {
        use Habitat::{
            Amphibious, Desert, Grassland, Ice, Littoral, Maquis, Marsh, Rainforest, Savanna,
            Taiga, TemperateForest, Tundra, Volcanic,
        };
        const NEAR: [(Habitat, Habitat); 14] = [
            (Ice, Tundra),
            (Tundra, Taiga),
            (Taiga, TemperateForest),
            (TemperateForest, Grassland),
            (TemperateForest, Marsh),
            (Rainforest, Marsh),
            (Rainforest, Savanna),
            (Grassland, Marsh),
            (Grassland, Savanna),
            (Grassland, Maquis),
            (Savanna, Desert),
            (Maquis, Desert),
            (Maquis, Volcanic),
            (Littoral, Amphibious),
        ];
        let pair = |(a, b): &(Self, Self)| (*a, *b) == (self, other) || (*b, *a) == (self, other);
        self == other || NEAR.iter().any(pair)
    }

    pub(crate) fn milieu(self) -> &'static Milieu {
        &MILIEUX[usize::from(self.code())]
    }
}

/// Ce que le climat du foyer demande au corps, chacun de 0 à 3 ; au-delà, ramené à 3.
/// Les bornes par milieu sont celles des règles de `core_sim`, pas d'ici : une valeur hors de la
/// plage du milieu est prise telle quelle.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Climate {
    pub habitat: Habitat,
    pub fat: u8,
    /// Longueur et densité du poil ; sans effet sur une bête qui n'en porte pas.
    pub fur: u8,
    /// Longueur des pattes et de tout ce qui dépasse.
    pub limbs: u8,
}

impl Climate {
    /// Source **provisoire**, pour les planches : les vraies bornes de `fat`, `fur` et `limbs`
    /// viendront des règles (spec 018, règle 37).
    pub fn draw(habitat: Habitat, rng: &mut SplitMix64) -> Self {
        let m = habitat.milieu();
        let mut within = |(low, high): (i32, i32)| rng.range(low, high) as u8;
        Self {
            habitat,
            fat: within(m.fat),
            fur: within(m.fur),
            limbs: within(m.limbs),
        }
    }

    /// `winged` : la toile est de longueur fixe, un tronc trop gros ne volerait plus.
    pub(crate) fn fit(&self, winged: bool) -> Fit {
        let m = self.habitat.milieu();
        let step = |by: u8| usize::from(by.min(3));
        let fat = [82, 100, 126, 152][step(self.fat)];
        let slim = if m.swims { 122 } else { 100 };
        Fit {
            fat: if winged { (200 + fat) / 3 } else { fat },
            stretch: [114, 100, 92, 86][step(self.fat)] * slim / 100,
            limbs: [52, 78, 112, 150][step(self.limbs)],
            clearance: [(16, 95), (30, 170), (75, 400), (140, 1_000)][step(self.limbs)],
            sole: m.sole,
            web: m.web,
            swims: m.swims,
            ..Fit::default()
        }
    }
}

/// Bornes de teinte (degrés), de saturation et de valeur (%) d'un fond de robe.
type Ground = ((i32, i32), (i32, i32), (i32, i32));

/// Les plages d'un milieu.
pub(crate) struct Milieu {
    /// Place dans la bande de masse du niveau, en %.
    pub mass: (i32, i32),
    fat: (i32, i32),
    fur: (i32, i32),
    limbs: (i32, i32),
    /// Largeur du pied, en % de l'ordinaire, et palmure, en % du rayon du corps.
    sole: i32,
    web: i32,
    swims: bool,
    /// Au sec, la peau d'un amphibien est à verrues plutôt que lisse.
    dry: bool,
    /// Cuirasse que tous y portent, sauf sous le poil ou le mucus, en millièmes du rayon du corps.
    pub shell_pm: u32,
    covers: &'static [Cover],
    /// Ni rouge orangé vif ni jaune d'or vif.
    pub grounds: &'static [Ground],
    /// Écart de clarté entre le fond et le motif, sur 255.
    pub contrast: (i32, i32),
    /// De combien le dessous est plus clair que le dos, sur 255.
    pub belly: i32,
}

impl Milieu {
    fn wears(&self, cover: Cover) -> bool {
        self.covers.contains(&cover)
    }

    /// La matière de la peau : une de celles du bâti (`worn`), que ce milieu porte aussi. Le poil dès que
    /// la fourrure le demande. Si aucune ne va, l'animal garde sa matière ordinaire : une tortue des glaces
    /// a ses écussons, dans les couleurs de la glace. Deux nuances : une peau nue (le cuir d'abord) ne se
    /// couvre de poil qu'au froid, et un triton au sec a des verrues.
    pub(crate) fn cover(&self, rng: &mut SplitMix64, worn: &[Cover], fur: u8) -> Cover {
        if fur >= 2 && worn.contains(&Cover::Down) {
            return Cover::Down;
        }
        let furry = fur > 0 && worn[0] != Cover::Leather;
        let fits = |c: &&Cover| self.wears(**c) && (**c != Cover::Down || furry);
        let some: Vec<Cover> = worn.iter().filter(fits).copied().collect();
        if some.is_empty() && self.dry && worn.contains(&Cover::Warts) {
            Cover::Warts
        } else if some.is_empty() {
            worn[0]
        } else {
            pick(rng, &some)
        }
    }

    /// Des bêtes à plaques ou à écailles y vivent : la défense y épaissit la cuirasse.
    pub(crate) fn hardens(&self) -> bool {
        self.wears(Cover::Plates) || self.wears(Cover::Scales)
    }
}

const PLAIN: Milieu = Milieu {
    mass: (30, 65),
    fat: (1, 2),
    fur: (0, 0),
    limbs: (1, 2),
    sole: 100,
    web: 0,
    swims: false,
    dry: false,
    shell_pm: 0,
    covers: &[Cover::Leather],
    grounds: &[],
    contrast: (60, 95),
    belly: 14,
};

/// Dans l'ordre des codes de [`Habitat`].
const MILIEUX: [Milieu; 13] = [
    // Glace : ivoire, gris pâle, quelques dos sombres, peu de motif.
    Milieu {
        mass: (75, 100),
        fat: (3, 3),
        fur: (3, 3),
        limbs: (0, 0),
        sole: 190,
        covers: &[Cover::Down],
        grounds: &[
            ((42, 54), (7, 14), (84, 92)),
            ((200, 220), (4, 9), (74, 84)),
            ((195, 215), (12, 20), (80, 88)),
            ((42, 54), (12, 18), (62, 70)),
            ((205, 220), (15, 23), (58, 66)),
            ((205, 225), (8, 16), (24, 32)),
            ((22, 32), (24, 34), (34, 42)),
        ],
        contrast: (22, 42),
        ..PLAIN
    },
    // Toundra : pâle ou brun de terre, taches brunes.
    Milieu {
        mass: (65, 100),
        fat: (2, 3),
        fur: (2, 3),
        limbs: (0, 1),
        sole: 160,
        covers: &[Cover::Down],
        grounds: &[
            ((34, 46), (14, 24), (66, 78)),
            ((26, 34), (24, 34), (52, 62)),
            ((80, 105), (10, 18), (60, 70)),
            ((205, 225), (12, 20), (44, 54)),
            ((18, 28), (30, 42), (24, 32)),
            ((42, 54), (6, 12), (84, 92)),
            ((95, 125), (16, 26), (34, 42)),
        ],
        contrast: (60, 90),
        ..PLAIN
    },
    // Taïga : gris et bruns froids.
    Milieu {
        mass: (65, 95),
        fat: (2, 3),
        fur: (2, 3),
        limbs: (0, 1),
        sole: 160,
        covers: &[Cover::Down],
        grounds: &[
            ((205, 228), (10, 22), (34, 48)),
            ((16, 26), (22, 34), (28, 38)),
            ((190, 215), (4, 10), (52, 64)),
            ((120, 150), (16, 26), (34, 44)),
            ((36, 46), (14, 22), (72, 82)),
            ((205, 225), (10, 20), (14, 20)),
            ((60, 78), (20, 30), (46, 56)),
        ],
        contrast: (45, 80),
        ..PLAIN
    },
    // Forêt tempérée : bruns, verts sourds, taches.
    Milieu {
        fur: (0, 2),
        covers: &[Cover::Down, Cover::Leather],
        grounds: &[
            ((22, 32), (34, 46), (34, 48)),
            ((78, 104), (26, 40), (32, 46)),
            ((36, 46), (26, 38), (46, 58)),
            ((150, 172), (18, 30), (30, 44)),
            ((40, 50), (18, 28), (72, 82)),
            ((16, 26), (32, 44), (17, 24)),
        ],
        ..PLAIN
    },
    // Forêt humide : verts et bruns, tous sombres.
    Milieu {
        mass: (8, 50),
        fat: (0, 1),
        covers: &[Cover::Slick, Cover::Scales, Cover::Leather],
        grounds: &[
            ((100, 135), (34, 46), (16, 28)),
            ((70, 90), (36, 48), (18, 30)),
            ((24, 36), (38, 47), (16, 28)),
            ((145, 165), (28, 42), (16, 26)),
            ((30, 60), (8, 18), (8, 11)),
            ((108, 122), (36, 48), (30, 36)),
            ((160, 172), (36, 48), (28, 34)),
            ((18, 26), (40, 48), (32, 38)),
        ],
        contrast: (55, 90),
        ..PLAIN
    },
    // Prairie : paille, bruns, longues pattes, petits pieds durs.
    Milieu {
        dry: true,
        fat: (0, 1),
        fur: (0, 1),
        limbs: (2, 3),
        sole: 72,
        covers: &[Cover::Down, Cover::Leather],
        grounds: &[
            ((44, 54), (30, 42), (66, 78)),
            ((28, 36), (32, 44), (46, 58)),
            ((62, 78), (24, 36), (56, 68)),
            ((16, 24), (36, 46), (30, 40)),
            ((86, 104), (24, 36), (40, 50)),
            ((20, 30), (30, 42), (17, 24)),
            ((42, 52), (12, 22), (84, 92)),
        ],
        ..PLAIN
    },
    // Maquis : ocre gris, sauge.
    Milieu {
        mass: (8, 50),
        fat: (0, 1),
        sole: 80,
        covers: &[Cover::Leather, Cover::Scales],
        grounds: &[
            ((34, 44), (22, 34), (46, 58)),
            ((90, 125), (12, 22), (46, 58)),
            ((14, 24), (26, 38), (40, 50)),
            ((200, 220), (12, 20), (36, 46)),
            ((38, 48), (18, 28), (72, 82)),
            ((22, 34), (24, 36), (18, 26)),
        ],
        ..PLAIN
    },
    // Savane : sable, bruns.
    Milieu {
        dry: true,
        mass: (15, 60),
        fat: (0, 1),
        fur: (0, 1),
        limbs: (2, 3),
        covers: &[Cover::Leather, Cover::Down],
        grounds: &[
            ((32, 42), (32, 44), (58, 70)),
            ((20, 28), (36, 47), (36, 48)),
            ((200, 225), (4, 10), (40, 52)),
            ((80, 95), (20, 30), (50, 60)),
            ((40, 50), (16, 26), (80, 88)),
            ((18, 28), (28, 40), (17, 24)),
        ],
        contrast: (75, 115),
        ..PLAIN
    },
    // Désert : sable, ocre pâle, quelques bêtes de roche sombre, peu de motif.
    Milieu {
        dry: true,
        mass: (0, 22),
        fat: (0, 0),
        limbs: (3, 3),
        sole: 170,
        covers: &[Cover::Leather, Cover::Scales],
        grounds: &[
            ((36, 46), (22, 32), (76, 86)),
            ((26, 34), (28, 40), (66, 76)),
            ((12, 22), (20, 30), (66, 76)),
            ((30, 40), (30, 42), (44, 54)),
            ((88, 112), (12, 20), (64, 74)),
            ((20, 30), (28, 40), (24, 32)),
            ((205, 225), (10, 18), (46, 56)),
        ],
        contrast: (22, 42),
        belly: 20,
        ..PLAIN
    },
    // Marais : sombre, olive, vase sèche.
    Milieu {
        sole: 170,
        web: 60,
        covers: &[Cover::Slick, Cover::Warts],
        grounds: &[
            ((66, 84), (38, 54), (20, 32)),
            ((28, 38), (36, 48), (18, 28)),
            ((150, 175), (26, 40), (18, 28)),
            ((205, 225), (26, 38), (22, 32)),
            ((46, 56), (20, 30), (56, 66)),
            ((96, 118), (24, 36), (40, 50)),
            ((24, 34), (24, 36), (9, 13)),
        ],
        contrast: (45, 75),
        belly: 40,
        ..PLAIN
    },
    // Littoral : gris, ardoise, dessous clair.
    Milieu {
        limbs: (0, 1),
        sole: 115,
        covers: &[Cover::Slick, Cover::Plates],
        grounds: &[
            ((205, 222), (24, 36), (32, 44)),
            ((195, 220), (5, 12), (48, 62)),
            ((172, 190), (22, 34), (38, 50)),
            ((36, 46), (14, 24), (62, 72)),
            ((215, 235), (20, 30), (14, 20)),
            ((200, 220), (4, 9), (82, 90)),
            ((22, 32), (34, 46), (30, 40)),
        ],
        contrast: (45, 80),
        belly: 80,
        ..PLAIN
    },
    // Terre volcanique : charbon, cendre, cuirassé, peu de motif.
    Milieu {
        mass: (40, 75),
        fat: (2, 3),
        limbs: (0, 1),
        sole: 90,
        shell_pm: 40,
        covers: &[Cover::Plates, Cover::Scales],
        grounds: &[
            ((215, 240), (5, 13), (11, 18)),
            ((10, 20), (36, 46), (18, 27)),
            ((262, 285), (28, 40), (18, 27)),
            ((130, 160), (28, 40), (18, 27)),
            ((200, 225), (4, 10), (40, 50)),
            ((30, 45), (6, 12), (60, 70)),
            ((62, 76), (28, 40), (42, 52)),
        ],
        contrast: (22, 45),
        belly: 6,
        ..PLAIN
    },
    // Bord d'eau : fuselé, palmé, lisse, dessus sombre et dessous clair.
    Milieu {
        mass: (35, 70),
        limbs: (0, 0),
        sole: 130,
        web: 95,
        swims: true,
        covers: &[Cover::Slick],
        grounds: &[
            ((205, 222), (36, 50), (22, 32)),
            ((176, 194), (36, 50), (20, 30)),
            ((60, 80), (34, 48), (22, 32)),
        ],
        contrast: (40, 70),
        belly: 125,
        ..PLAIN
    },
];
