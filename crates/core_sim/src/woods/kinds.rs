//! Les essences, et ce que chaque biome porte (spec 022, règle 2).

use crate::planet::Biome;

/// Ordre figé : il entre dans [`super::Plant::kind`].
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
#[repr(u8)]
pub enum Species {
    Spruce,
    ScotsPine,
    Birch,
    Beech,
    Oak,
    HolmOak,
    AleppoPine,
    Juniper,
    Bilberry,
    Hazel,
    Holly,
    Lentisk,
    Cistus,
    Arbutus,
    TreeHeath,
    Lavender,
}

use Species::*;

impl Species {
    pub const ALL: [Species; 16] = [
        Spruce, ScotsPine, Birch, Beech, Oak, HolmOak, AleppoPine, Juniper, Bilberry, Hazel, Holly,
        Lentisk, Cistus, Arbutus, TreeHeath, Lavender,
    ];

    pub fn is_tree(self) -> bool {
        self <= AleppoPine
    }

    /// Distance au plus proche voisin de la même strate et rayon du tronc à 1 m (mm) : `gap` et
    /// `trunk` de `godot/landscape/trees/species.gd`.
    pub const fn girth_mm(self) -> (i64, i64) {
        match self {
            Spruce => (2_600, 240),
            ScotsPine => (2_800, 230),
            Birch => (2_000, 150),
            Beech => (3_600, 310),
            Oak => (4_000, 360),
            HolmOak => (3_200, 190),
            AleppoPine => (3_600, 160),
            Juniper => (1_200, 50),
            Bilberry => (700, 12),
            Hazel => (1_800, 45),
            Holly => (1_600, 50),
            Lentisk => (1_600, 35),
            Arbutus => (1_800, 50),
            TreeHeath => (1_500, 30),
            Cistus => (1_000, 15),
            Lavender => (800, 10),
        }
    }
}

/// Le port choisit le maillage. Ordre figé.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(u8)]
pub enum Port {
    /// Au cœur du bois : tronc nu, houppier haut.
    Forest,
    /// En lisière ou seul : branches basses.
    Edge,
    Young,
    /// Mort, debout. Les arbustes n'en ont pas.
    Dead,
}

impl Port {
    pub const ALL: [Port; 4] = [Port::Forest, Port::Edge, Port::Young, Port::Dead];
}

/// Une strate d'un biome.
pub struct Layer {
    /// Plantes à l'hectare, en centièmes, au cœur du bois : au-dessus du plancher de la spec, que
    /// lisières, limite froide et bords d'eau ramènent vers lui.
    pub per_ha: i64,
    /// Essences et parts, en centièmes ; leur somme fait 100.
    pub mix: &'static [(Species, i64)],
    /// Écart gardé entre voisines, en centièmes de celui des essences : les buissons d'un fourré se
    /// touchent.
    pub pack: i64,
}

pub struct Flora {
    pub trees: Layer,
    pub shrubs: Layer,
    /// Bosquets, en centièmes : part du terrain, et part des arbres qui s'y tient. (100, 100) : un
    /// bois fermé, percé de clairières.
    pub groves: (i64, i64),
    /// Ce que gagnent les arbustes là où la pente fait reculer l'arbre, en centièmes.
    pub climb: i64,
}

impl Flora {
    /// Bois fermé, donc à clairières.
    pub fn is_wood(&self) -> bool {
        self.groves.0 == 100
    }

    pub fn layer(&self, shrub: bool) -> &Layer {
        if shrub {
            &self.shrubs
        } else {
            &self.trees
        }
    }

    /// Densité que rien ne dépasse, en centièmes de plante à l'hectare : ourlet au bord d'une
    /// rivière dans un bois, bosquet au bord de l'eau ailleurs. Une graine que ce plafond écarte se
    /// rejette sans rien lire d'autre.
    pub fn most(&self, shrub: bool) -> i64 {
        let (ground, share) = self.groves;
        let percent = match (self.is_wood(), shrub) {
            (true, true) => 320,
            (true, false) => 150,
            // Le maquis : le fourré tient presque tout le terrain.
            (_, true) if self.shrubs.pack < 100 => 165,
            (_, true) => 250 * (100 + share / 3 * 100 / ground) / 100,
            (_, false) => 365 * (100 - share + share * 100 / ground) / 100,
        };
        self.layer(shrub).per_ha * percent / 100
    }
}

const fn flora(
    trees: (i64, &'static [(Species, i64)]),
    shrubs: (i64, &'static [(Species, i64)]),
    groves: (i64, i64),
    climb: i64,
) -> Flora {
    Flora {
        trees: Layer {
            per_ha: trees.0,
            mix: trees.1,
            pack: 100,
        },
        shrubs: Layer {
            per_ha: shrubs.0,
            mix: shrubs.1,
            pack: 100,
        },
        groves,
        climb,
    }
}

/// Un fourré : les buissons s'y touchent.
const fn packed(mut flora: Flora, percent: i64) -> Flora {
    flora.shrubs.pack = percent;
    flora
}

const BROADLEAF: &[(Species, i64)] = &[(Beech, 62), (Oak, 38)];
const UNDERWOOD: &[(Species, i64)] = &[(Hazel, 70), (Holly, 30)];
/// Les trois hauts d'abord : le maquis les sépare des deux bas.
const MAQUIS: &[(Species, i64)] = &[
    (Lentisk, 34),
    (Arbutus, 20),
    (TreeHeath, 18),
    (Cistus, 17),
    (Lavender, 11),
];
/// Rang de la première essence basse de `MAQUIS`.
pub const LOW_FROM: usize = 3;

const TAIGA: Flora = flora(
    (27_500, &[(Spruce, 55), (ScotsPine, 30), (Birch, 15)]),
    (18_000, &[(Juniper, 35), (Bilberry, 65)]),
    (100, 100),
    150,
);
const TEMPERATE: Flora = flora((24_000, BROADLEAF), (18_000, UNDERWOOD), (100, 100), 150);
const MARSH: Flora = flora(
    (6_500, &[(Birch, 100)]),
    (28_000, &[(Hazel, 100)]),
    (45, 80),
    150,
);
const SCRUB: Flora = packed(
    flora(
        (5_800, &[(HolmOak, 74), (AleppoPine, 26)]),
        (190_000, MAQUIS),
        (30, 80),
        100,
    ),
    75,
);
const SAVANNA: Flora = flora(
    (1_000, &[(AleppoPine, 40), (HolmOak, 60)]),
    (7_500, &[(Lentisk, 45), (Cistus, 55)]),
    (12, 60),
    150,
);
const GRASSLAND: Flora = flora((190, &[(Oak, 100)]), (3_800, &[(Holly, 100)]), (4, 85), 150);
const WARM_COAST: Flora = flora(
    (65, &[(AleppoPine, 100)]),
    (2_600, &[(Lentisk, 50), (Cistus, 50)]),
    (10, 60),
    150,
);
const COLD_COAST: Flora = flora(
    (65, &[(Juniper, 100)]),
    (2_600, &[(Juniper, 100)]),
    (10, 60),
    150,
);
const TUNDRA: Flora = flora(
    (26, &[(Birch, 100)]),
    (2_600, &[(Juniper, 35), (Bilberry, 65)]),
    (10, 70),
    150,
);
const VOLCANIC: Flora = flora(
    (26, &[(Juniper, 100)]),
    (2_600, &[(Cistus, 100)]),
    (10, 50),
    150,
);
const DESERT: Flora = flora(
    (40, &[(Juniper, 100)]),
    (380, &[(Cistus, 100)]),
    (10, 50),
    150,
);

pub static FLORAS: [Flora; 11] = [
    TUNDRA, TAIGA, TEMPERATE, GRASSLAND, SCRUB, SAVANNA, DESERT, MARSH, COLD_COAST, WARM_COAST,
    VOLCANIC,
];

/// Rang dans `FLORAS` de ce que porte un biome ; `warm` : plus de 11,5 °C. `None` : rien, la glace.
pub fn flora_of(biome: Biome, warm: bool) -> Option<usize> {
    Some(match biome {
        Biome::Ice => return None,
        Biome::Tundra => 0,
        Biome::Taiga => 1,
        Biome::TemperateForest | Biome::Rainforest => 2,
        Biome::Grassland => 3,
        Biome::Maquis => 4,
        Biome::Savanna => 5,
        Biome::Desert => 6,
        Biome::Marsh => 7,
        Biome::Coast => 8 + usize::from(warm),
        Biome::Volcanic => 10,
    })
}
