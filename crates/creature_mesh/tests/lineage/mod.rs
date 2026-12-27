//! Les mères d'où partent les essais de portées : `tests/brood.rs` et `examples/litter_board.rs`.

use creature_core::cell::{presets, random_cell, CellRecipe};
use creature_core::{Capabilities, Recipe};
use creature_mesh::samples::{rebuilt, Build};
use creature_mesh::shape::shaped;
use creature_mesh::{compose, families, Shape, Size, Supports, TrameChoices};

pub const FAMILIES: [&str; 4] = ["éventail", "dalle", "échasses", "chapelet"];

/// Une héritière d'une vingtaine de kilos par famille.
pub fn heirs() -> Vec<Recipe> {
    let sizes = [1_000, 440, 420, 620];
    let plans = families::all().unwrap();
    (plans.iter().zip(sizes))
        .map(|(plan, size)| rebuilt(plan, &Build::uniform(size)).unwrap())
        .collect()
}

/// Un corps de lignée : la famille, le nombre de pattes, la taille au départ.
pub struct Founder {
    pub family: usize,
    pub legs: u32,
    pub size: Option<Size>,
    pub body: Recipe,
}

impl Founder {
    /// « dalle, 4 pattes, petite ».
    pub fn name(&self) -> String {
        let size = match self.size {
            Some(Size::Small) => "petite",
            Some(Size::Large) => "grande",
            _ => "moyenne",
        };
        format!("{}, {} pattes, {size}", FAMILIES[self.family], self.legs)
    }
}

/// Une cellule étirée, comme le hasard n'en donne presque jamais : elle mène au chapelet.
fn slender() -> CellRecipe {
    let half = [
        255, 250, 236, 215, 190, 165, 144, 130, 126, 130, 144, 165, 190, 215, 236, 250, 255,
    ];
    let rim = std::array::from_fn(|i: usize| half[i.min(32 - i)]);
    CellRecipe::new(rim, presets::player().organelles().to_vec()).unwrap()
}

/// Vingt-quatre corps comme le jeu les donne, d'une vraie cellule : quatre familles, sur leurs pattes
/// d'origine puis sur deux, en trois tailles.
pub fn founders() -> Vec<Founder> {
    let cells = std::iter::once(presets::player()).chain((0..60).map(random_cell));
    let cells: Vec<CellRecipe> = cells.chain([slender()]).collect();
    let mut out = Vec::new();
    for family in 0..4 {
        let own = |c: &&CellRecipe| families::heir(c).unwrap().0 == family;
        let cell = cells.iter().find(own);
        let cell = cell.unwrap_or_else(|| panic!("no cell leads to family {family}"));
        for supports in [None, Some(Supports::Biped)] {
            let choices = TrameChoices {
                supports,
                ..Default::default()
            };
            let stood = compose(cell, &choices).unwrap();
            for size in [None, Some(Size::Small), Some(Size::Large)] {
                let shape = Shape {
                    size,
                    ..Shape::default()
                };
                let body = shaped(&stood, &shape).unwrap();
                let legs = Capabilities::of(&body).ground.legs;
                assert!(supports.is_none() || legs == 2, "family {family}: {legs}");
                out.push(Founder {
                    family,
                    legs,
                    size,
                    body,
                });
            }
        }
    }
    out
}
